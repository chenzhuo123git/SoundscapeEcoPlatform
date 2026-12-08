#!/usr/bin/env python3
"""Audit the 12 videos processed in the September 2026 batch."""
from __future__ import annotations

import csv
import hashlib
import json
import subprocess
from collections import defaultdict
from pathlib import Path


ROOT = Path(__file__).resolve().parent
VIDEO_IDS = [
    "BV1Zh411n7LZ", "BV149eu6oE3T", "BV1g64y1a7xG",
    "BV17y411q7SD", "BV1iM4m1S7cW", "BV1xw4m1v7nf",
    "BV1B1421k7on", "BV1HD421u7E5", "BV1Qf421D7fb",
    "BV1Ny411z7vU", "BV1uZ421T7Vo", "BV1SCUUYmEqf",
]


def probe(path: Path) -> dict:
    result = subprocess.check_output([
        "ffprobe", "-v", "error", "-select_streams", "a:0",
        "-show_entries", "stream=codec_name,sample_rate,channels,duration",
        "-of", "json", str(path),
    ], text=True)
    return json.loads(result)["streams"][0]


def main() -> None:
    total = 0
    short = 0
    hashes: dict[str, list[str]] = defaultdict(list)
    for video_id in VIDEO_IDS:
        folder = ROOT / video_id
        with (folder / "labels.csv").open(encoding="utf-8-sig", newline="") as handle:
            rows = list(csv.DictReader(handle))
        files = sorted((folder / "audio_segments").glob("*.flac"))
        assert len(rows) == len(files), (video_id, len(rows), len(files))
        for i, row in enumerate(rows, 1):
            assert int(row["index"]) == i, (video_id, i)
            path = folder / row["audio_file"]
            assert path.is_file() and path.stat().st_size > 1000, path
            metadata = probe(path)
            assert metadata["codec_name"] == "flac", path
            assert metadata["sample_rate"] == "48000" and metadata["channels"] == 1, path
            expected = float(row["duration"])
            actual = float(metadata["duration"])
            assert abs(expected - actual) < 0.10, (path, expected, actual)
            short += expected < 3.0
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            hashes[digest].append(f"{video_id}/{path.name}")
        total += len(rows)
        print(f"{video_id}: {len(rows)} clips, verified")
    duplicates = [items for items in hashes.values() if len(items) > 1]
    print(f"TOTAL: {total} clips, {short} shorter than 3 s, {len(duplicates)} exact duplicate groups")
    for items in duplicates:
        print("DUPLICATE: " + " | ".join(items))


if __name__ == "__main__":
    main()
