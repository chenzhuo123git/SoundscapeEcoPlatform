#!/usr/bin/env python3
"""Turn a reviewed per-video segments.tsv into labeled mono FLAC clips."""
from __future__ import annotations

import argparse
import csv
import subprocess
from pathlib import Path


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("video_dir", type=Path)
    args = parser.parse_args()
    root = args.video_dir.resolve()
    source = root / "source.mp4"
    manifest = root / "segments.tsv"
    if not source.is_file() or not manifest.is_file():
        raise FileNotFoundError("Both source.mp4 and segments.tsv are required")

    with manifest.open(encoding="utf-8-sig", newline="") as handle:
        items = list(csv.DictReader(handle, delimiter="\t"))
    if not items or [int(row["index"]) for row in items] != list(range(1, len(items) + 1)):
        raise ValueError("Segment indices must be consecutive, starting at 1")

    duration = float(subprocess.check_output([
        "ffprobe", "-v", "error", "-show_entries", "format=duration",
        "-of", "default=nw=1:nk=1", str(source),
    ], text=True).strip())
    segments = root / "audio_segments"
    segments.mkdir(exist_ok=True)
    output = []
    previous_end = 0.0
    for row in items:
        number = int(row["index"])
        label = row["label"].strip()
        start, end = float(row["start"]), float(row["end"])
        if not label or any(character in label for character in "/\\\n\r"):
            raise ValueError(f"Invalid label for item {number}")
        if not 0 <= previous_end <= start < end <= duration + 0.10:
            raise ValueError(f"Invalid or overlapping interval for item {number}: {start}, {end}")
        previous_end = end
        filename = f"{number:03d}_{label}.flac"
        subprocess.run([
            "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
            "-ss", f"{start:.3f}", "-t", f"{end-start:.3f}", "-i", str(source),
            "-vn", "-ac", "1", "-ar", "48000", "-c:a", "flac",
            "-compression_level", "5", str(segments / filename),
        ], check=True)
        output.append({
            "index": number,
            "video_label": label,
            "audio_start": f"{start:.3f}",
            "audio_end": f"{end:.3f}",
            "duration": f"{end-start:.3f}",
            "audio_file": f"audio_segments/{filename}",
            "label_basis": row.get("basis", "on-screen label"),
            "quality_note": ("shorter_than_3_seconds" if end-start < 3 else ""),
            "taxonomy_status": "video label transcribed; bird sound and species not independently verified",
        })
    with (root / "labels.csv").open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(output[0]))
        writer.writeheader()
        writer.writerows(output)
    print(f"{root.name}: {len(output)} labeled FLAC segments")


if __name__ == "__main__":
    main()
