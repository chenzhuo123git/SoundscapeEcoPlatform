#!/usr/bin/env python3
"""Split BV1bq4y1675g at its ten numbered on-screen bird labels."""
from __future__ import annotations

import csv
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "source.mp4"
SEGMENTS = ROOT / "audio_segments"
MARGIN = 0.25

# Boundaries were found from per-frame scene scores and checked against 4-fps
# transition contact sheets. The final value is the source duration.
ITEMS = [
    (1, "珠颈斑鸠", 0.000, 19.7198),
    (2, "噪鹃", 19.7198, 40.4405),
    (3, "绣眼鸟", 40.4405, 84.1174),
    (4, "白头鹎", 84.1174, 101.034),
    (5, "红耳鹎", 101.034, 117.484),
    (6, "白鹡鸰", 117.484, 135.435),
    (7, "黄腹山鹪莺", 135.435, 147.147),
    (8, "缝叶莺", 147.147, 166.066),
    (9, "四喜鸟", 166.066, 172.306),
    (10, "画眉鸟", 172.306, 184.192),
]


def main() -> None:
    if not SOURCE.is_file():
        raise FileNotFoundError(SOURCE)
    SEGMENTS.mkdir(exist_ok=True)
    rows = []
    for position, (number, label, shot_start, shot_end) in enumerate(ITEMS):
        start = shot_start + (MARGIN if position else 0.08)
        end = shot_end - (MARGIN if position < len(ITEMS) - 1 else 0.08)
        filename = f"{number:02d}_{label}.flac"
        destination = SEGMENTS / filename
        subprocess.run([
            "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
            "-ss", f"{start:.4f}", "-to", f"{end:.4f}", "-i", str(SOURCE),
            "-vn", "-ac", "1", "-ar", "48000", "-c:a", "flac",
            "-compression_level", "5", str(destination),
        ], check=True)
        rows.append({
            "index": number, "video_overlay_label": label,
            "detected_shot_start": f"{shot_start:.4f}",
            "detected_shot_end": f"{shot_end:.4f}",
            "audio_start": f"{start:.4f}", "audio_end": f"{end:.4f}",
            "duration": f"{end-start:.4f}",
            "audio_file": f"audio_segments/{filename}",
            "label_basis": "numbered on-screen label paired with this audio shot",
            "taxonomy_status": "video label transcribed; scientific-name mapping not yet independently verified",
        })
    with (ROOT / "labels.csv").open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader(); writer.writerows(rows)
    (ROOT / "boundaries.json").write_text(json.dumps({
        "source": "https://www.bilibili.com/video/BV1bq4y1675g/",
        "method": "manual overlay transcription; per-frame scene boundaries visually checked at 4 fps",
        "edge_margin_seconds": MARGIN, "segments": rows,
    }, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Wrote {len(rows)} labelled FLAC segments to {SEGMENTS}")


if __name__ == "__main__":
    main()
