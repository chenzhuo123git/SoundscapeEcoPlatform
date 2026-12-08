#!/usr/bin/env python3
"""Split BV1DS4y1o7S8 using the numbered bird names shown at upper left."""
from __future__ import annotations

import csv
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "source.mp4"
SEGMENTS = ROOT / "audio_segments"
MARGIN = 0.20

# Boundaries were located from per-frame scene changes and checked against the
# persistent upper-left number/name overlay. The final boundary is the start
# of the outro fade/black screen, not the physical end of the downloaded file.
ITEMS = [
    (1, "白头海雕", 0.000, 10.311),
    (2, "雪鸮", 10.311, 23.423),
    (3, "雕鸮", 23.423, 33.899),
    (4, "东美角鸮", 33.899, 43.343),
    (5, "鹗", 43.343, 52.985),
    (6, "游隼", 52.985, 60.192),
    (7, "库氏鹰", 60.192, 67.800),
    (8, "横斑林鸮", 67.800, 75.040),
    (9, "虎头海雕", 75.040, 83.614),
    (10, "雀鹰", 83.614, 92.323),
    (11, "苍鹰", 92.323, 103.801),
    (12, "矛隼", 103.801, 113.877),
    (13, "红隼", 113.877, 125.556),
    (14, "角雕", 125.556, 140.569),
    (15, "笑隼", 140.569, 149.111),
    (16, "黑巨隼", 149.111, 156.985),
    (17, "红脚隼", 156.985, 167.763),
    (18, "栗翅鹰", 167.763, 178.172),
    (19, "金雕", 178.172, 195.790),
    (20, "红尾鵟", 195.790, 207.834),
]


def main() -> None:
    if not SOURCE.is_file():
        raise FileNotFoundError(SOURCE)
    SEGMENTS.mkdir(exist_ok=True)
    rows = []
    for position, (number, label, shot_start, shot_end) in enumerate(ITEMS):
        start = shot_start + (MARGIN if position else 0.08)
        end = shot_end - MARGIN
        filename = f"{number:02d}_{label}.flac"
        destination = SEGMENTS / filename
        subprocess.run([
            "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
            "-ss", f"{start:.3f}", "-to", f"{end:.3f}", "-i", str(SOURCE),
            "-vn", "-ac", "1", "-ar", "48000", "-c:a", "flac",
            "-compression_level", "5", str(destination),
        ], check=True)
        rows.append({
            "index": number,
            "video_overlay_label": label,
            "detected_shot_start": f"{shot_start:.3f}",
            "detected_shot_end": f"{shot_end:.3f}",
            "audio_start": f"{start:.3f}",
            "audio_end": f"{end:.3f}",
            "duration": f"{end-start:.3f}",
            "audio_file": f"audio_segments/{filename}",
            "label_basis": "upper-left numbered bird name paired with this audio interval",
            "taxonomy_status": "video label transcribed; scientific-name mapping not yet independently verified",
        })
    with (ROOT / "labels.csv").open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    (ROOT / "boundaries.json").write_text(json.dumps({
        "source": "https://www.bilibili.com/video/BV1DS4y1o7S8/",
        "method": "manual upper-left label transcription plus per-frame scene-cut verification",
        "edge_margin_seconds": MARGIN,
        "segments": rows,
    }, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Wrote {len(rows)} labelled FLAC segments to {SEGMENTS}")


if __name__ == "__main__":
    main()
