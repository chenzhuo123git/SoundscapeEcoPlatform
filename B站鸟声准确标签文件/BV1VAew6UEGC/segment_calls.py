#!/usr/bin/env python3
"""Extract the 24 narrated-and-labelled bird-call blocks from BV1VAew6UEGC."""
from __future__ import annotations

import csv
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "source.mp4"
SEGMENTS = ROOT / "audio_segments"

# question_start and call_start were located from frame-level scene changes.
# call_start/call_end were then tightened to the silence separating the AI
# narration from the call.  Item 5 has no detectable silent gap at its end, so
# its next visual question boundary is used directly.  Item 24 runs to EOF.
# Labels are literal transcriptions of the video's answer subtitles.
ITEMS = [
    # no., answer label, question start, bird-call start, bird-call end
    (1, "竹鸡",       0.100,   3.895,   7.731),
    (2, "鹌鹑",       8.000,  11.694,  14.937),
    (3, "布谷鸟",    14.967,  18.761,  22.669),
    (4, "燕子",      22.667,  26.452,  30.390),
    (5, "珠颈斑鸠",  30.400,  34.389,  38.567),
    (6, "四声杜鹃",  38.567,  43.035,  47.464),
    (7, "麻雀",      47.467,  51.536,  55.103),
    (8, "白头鹎",    55.500,  58.978,  62.175),
    (9, "鹰鹃",      62.200,  65.807,  70.928),
    (10, "黄鹂鸟",   70.933,  74.738,  78.973),
    (11, "戴胜鸟",   79.000,  82.704,  86.178),
    (12, "喜鹊",     86.200,  89.961,  93.550),
    (13, "噪鹃",     93.567,  97.355, 101.732),
    (14, "褐翅鸦鹃", 101.733, 105.589, 108.881),
    (15, "普通夜鹰", 108.900, 112.749, 116.789),
    (16, "大嘴乌鸦", 116.800, 121.166, 125.896),
    (17, "百灵鸟",   126.600, 130.338, 134.630),
    (18, "斑头鸺鹠", 134.633, 138.532, 142.381),
    (19, "白面水鸡", 142.400, 146.464, 150.259),
    (20, "画眉鸟",   150.267, 154.035, 157.843),
    (21, "普通朱雀", 157.867, 161.749, 165.841),
    (22, "灰林鸮",   165.867, 169.721, 173.875),
    (23, "知更鸟",   173.900, 177.812, 182.606),
    (24, "夜莺",     182.633, 186.281, 192.260),
]


def main() -> None:
    if not SOURCE.is_file():
        raise FileNotFoundError(SOURCE)
    SEGMENTS.mkdir(exist_ok=True)
    rows: list[dict[str, object]] = []
    for number, label, question_start, call_start, call_end in ITEMS:
        filename = f"{number:02d}_{label}.flac"
        destination = SEGMENTS / filename
        subprocess.run([
            "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
            "-ss", f"{call_start:.3f}", "-to", f"{call_end:.3f}",
            "-i", str(SOURCE), "-vn", "-ac", "1", "-ar", "48000",
            "-c:a", "flac", "-compression_level", "5", str(destination),
        ], check=True)
        rows.append({
            "index": number,
            "video_answer_label": label,
            "question_start": f"{question_start:.3f}",
            "bird_call_start": f"{call_start:.3f}",
            "bird_call_end": f"{call_end:.3f}",
            "duration": f"{call_end - call_start:.3f}",
            "audio_file": f"audio_segments/{filename}",
            "label_basis": "AI voice answer subtitle immediately preceding this bird-call interval",
            "boundary_basis": "frame-level visual transition plus -40 dB narration/call silence boundary",
            "taxonomy_status": "video label transcribed; scientific-name mapping not independently verified",
        })

    with (ROOT / "labels.csv").open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    (ROOT / "boundaries.json").write_text(json.dumps({
        "source": "https://www.bilibili.com/video/BV1VAew6UEGC/",
        "method": "manual answer-subtitle transcription; scene cuts and -40 dB silence boundaries exclude AI narration",
        "output_audio": {"codec": "FLAC", "sample_rate_hz": 48000, "channels": 1},
        "segments": rows,
    }, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Wrote {len(rows)} labelled bird-call-only FLAC segments to {SEGMENTS}")


if __name__ == "__main__":
    main()
