#!/usr/bin/env python3
"""Split BV1Sj411L77R using the bird names shown at lower left."""
from __future__ import annotations

import csv
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "source.mp4"
SEGMENTS = ROOT / "audio_segments"
MARGIN = 0.20

# Boundaries are per-frame scene cuts checked against the lower-left label.
# Same-label internal camera cuts (37.600, 52.200, 63.967 and 114.2 s) are
# deliberately not used as label boundaries.
ITEMS = [
    (1, "大杜鹃", 0.000, 6.400),
    (2, "雉鸡", 6.400, 11.567),
    (3, "戴胜", 11.567, 17.700),
    (4, "家燕", 17.700, 25.367),
    (5, "北红尾鸲", 25.367, 31.967),
    (6, "鹰鹃", 31.967, 39.800),
    (7, "黑枕黄鹂", 39.800, 42.167),
    (8, "乌鸫", 42.167, 47.833),
    (9, "噪鹃", 47.833, 57.733),
    (10, "白头鹎", 57.733, 67.567),
    (11, "四声杜鹃", 67.567, 73.567),
    (12, "日本树莺", 73.567, 77.767),
    (13, "棕背伯劳", 77.767, 83.967),
    (14, "大山雀", 83.967, 89.267),
    (15, "棕头鸦雀", 89.267, 95.267),
    (16, "白鹡鸰", 95.267, 100.900),
    (17, "东方大苇莺", 100.900, 106.167),
    (18, "鹊鸲", 106.167, 111.100),
    (19, "珠颈斑鸠", 111.100, 117.100),
    (20, "金腰燕", 117.100, 121.933),
    (21, "黑头蜡嘴雀", 121.933, 128.383),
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
            "-ss", f"{start:.3f}", "-to", f"{end:.3f}", "-i", str(SOURCE),
            "-vn", "-ac", "1", "-ar", "48000", "-c:a", "flac",
            "-compression_level", "5", str(destination),
        ], check=True)
        rows.append({
            "index": number, "video_overlay_label": label,
            "detected_shot_start": f"{shot_start:.3f}",
            "detected_shot_end": f"{shot_end:.3f}",
            "audio_start": f"{start:.3f}", "audio_end": f"{end:.3f}",
            "duration": f"{end-start:.3f}",
            "audio_file": f"audio_segments/{filename}",
            "label_basis": "lower-left on-screen bird name paired with this audio interval",
            "taxonomy_status": "video label transcribed; scientific-name mapping not yet independently verified",
        })
    with (ROOT / "labels.csv").open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader(); writer.writerows(rows)
    (ROOT / "boundaries.json").write_text(json.dumps({
        "source": "https://www.bilibili.com/video/BV1Sj411L77R/",
        "method": "manual lower-left label transcription plus per-frame scene-cut verification",
        "edge_margin_seconds": MARGIN, "segments": rows,
    }, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Wrote {len(rows)} labelled FLAC segments to {SEGMENTS}")


if __name__ == "__main__":
    main()
