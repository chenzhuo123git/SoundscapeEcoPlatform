#!/usr/bin/env python3
"""Split BV1pP4y1n7jF using the numbered bird labels shown in the video."""
from __future__ import annotations

import csv
import json
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "source.mp4"
SCENE_FILE = ROOT / "scene_all_frames.txt"
SEGMENTS = ROOT / "audio_segments"

# First whole-second contact-sheet frame on which each overlay label is visible.
# Exact cut points are selected from per-frame scene scores around these anchors.
ITEMS = [
    (1, "画眉鸟", 0), (2, "云雀", 4), (3, "绣眼鸟", 6), (4, "珠颈斑鸠", 10),
    (5, "中华鹧鸪", 14), (6, "灰胸竹鸡", 16), (7, "红喉歌鸲", 19), (8, "蓝喉歌鸲", 23),
    (9, "黄胸鹀", 27), (10, "戴菊", 31), (11, "鹌鹑", 35), (12, "大山雀", 39),
    (13, "渡鸦", 42), (14, "八哥鸟", 45), (15, "布谷鸟", 49), (16, "红翅凤头鹃", 53),
    (17, "小鸦鹃", 57), (18, "褐翅鸦鹃", 59), (19, "鹰鹃", 64), (20, "小杜鹃", 71),
    (21, "中杜鹃", 76), (22, "四声杜鹃", 80), (23, "八声杜鹃", 85), (24, "普通夜鹰", 92),
    (25, "林夜鹰", 97), (26, "毛腿夜鹰", 98), (27, "缝叶莺", 101), (28, "红隼", 103),
    (29, "伯劳鸟", 104), (30, "麻雀", 106), (31, "麻料鸟", 109), (32, "强脚树莺", 112),
    (33, "彩鹬", 116), (34, "鹗", 121), (35, "林雕", 125), (36, "金雕", 134),
    (37, "红尾鵟", 138), (38, "白面水鸡", 142), (39, "黄鹂鸟", 145), (40, "雉鸡", 150),
    (41, "红嘴相思鸟", 152), (42, "斑头鸺鹠", 155), (43, "东方角鸮", 159), (44, "黄腹山鹪莺", 164),
    (45, "纯色山鹪莺", 175), (46, "棕三趾鹑", 178), (47, "噪鹃", 184), (48, "褐林鸮", 191),
    (49, "黄嘴角鸮", 195), (50, "草鸮", 199), (51, "纵纹腹小鸮", 202), (52, "鬼鸮", 203),
    (53, "灰林鸮", 205), (54, "雕鸮", 209), (55, "乌雕鸮", 212), (56, "百灵鸟", 215),
    (57, "四喜鸟", 227), (58, "冠羽眼斑雉", 232), (59, "石鸡", 235), (60, "黑鹧鸪", 242),
    (61, "红喉山鹧鸪", 245), (62, "花彩鹧鸪", 249), (63, "栗胸山鹧鸪", 252), (64, "马来山鹧鸪", 253),
    (65, "蚁鴷", 257), (66, "山斑鸠", 260), (67, "灰斑鸠", 267), (68, "欧斑鸠", 276),
    (69, "红顶绿鸠", 281), (70, "绿翅金鸠", 285), (71, "八色鸫", 287), (72, "白腹蓝姬鹟", 290),
    (73, "东方大苇莺", 292), (74, "戴胜鸟", 305), (75, "董鸡", 309), (76, "黑眉苇莺", 311),
    (77, "黄喉鹀", 314), (78, "黄眉姬鹟", 319), (79, "黄雀", 322), (80, "鹪鹩鸟", 327),
    (81, "蓝歌鸲", 334), (82, "绿雉", 339), (83, "绿啄木鸟", 341), (84, "煤山雀", 345),
    (85, "蛇雕", 349), (86, "树鹨", 352), (87, "树莺", 356), (88, "乌鸫", 362),
    (89, "乌灰鸫", 366), (90, "燕子", 370), (91, "小䴙䴘", 379), (92, "红额金翅雀", 387),
    (93, "红耳鹎", 390), (94, "白头鹎", 395), (95, "黑喉噪鹛", 404), (96, "黑尾蜡嘴雀", 408),
    (97, "新疆歌鸲", 411), (98, "河蝉莺", 415), (99, "长腿秧鸡", 427), (100, "大公鸡", 434),
]

VIDEO_END = 442.56
EDGE_MARGIN = 0.18


def scene_candidates() -> list[tuple[float, float]]:
    text = SCENE_FILE.read_text(encoding="utf-8")
    return [(float(t), float(score)) for t, score in re.findall(
        r"pts_time:([0-9.]+).*?\nlavfi.scene_score=([0-9.]+)", text
    )]


def exact_boundaries() -> list[float]:
    candidates = scene_candidates()
    boundaries = [0.0]
    for _, _, anchor in ITEMS[1:]:
        local = [row for row in candidates if anchor - 1.0 <= row[0] <= anchor + 0.5]
        if not local:
            raise RuntimeError(f"No per-frame scene score near {anchor}")
        boundaries.append(max(local, key=lambda row: row[1])[0])
    if any(b <= a for a, b in zip(boundaries, boundaries[1:])):
        raise RuntimeError("Detected boundaries are not strictly increasing")
    return boundaries + [VIDEO_END]


def main() -> None:
    if not SOURCE.is_file() or not SCENE_FILE.is_file():
        raise FileNotFoundError("source.mp4 or scene_all_frames.txt is missing")
    SEGMENTS.mkdir(exist_ok=True)
    boundaries = exact_boundaries()
    rows = []
    for pos, (number, label, anchor) in enumerate(ITEMS):
        raw_start, raw_end = boundaries[pos], boundaries[pos + 1]
        start = raw_start + (EDGE_MARGIN if pos else 0.08)
        end = raw_end - (EDGE_MARGIN if pos < len(ITEMS) - 1 else 0.08)
        if end <= start:
            raise RuntimeError(f"Non-positive segment duration for {number}: {label}")
        filename = f"{number:03d}_{label}.flac"
        destination = SEGMENTS / filename
        subprocess.run([
            "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
            "-ss", f"{start:.3f}", "-to", f"{end:.3f}", "-i", str(SOURCE),
            "-vn", "-ac", "1", "-ar", "48000", "-c:a", "flac",
            "-compression_level", "5", str(destination),
        ], check=True)
        rows.append({
            "index": number, "video_overlay_label": label,
            "anchor_second": anchor, "detected_shot_start": f"{raw_start:.3f}",
            "detected_shot_end": f"{raw_end:.3f}", "audio_start": f"{start:.3f}",
            "audio_end": f"{end:.3f}", "duration": f"{end-start:.3f}",
            "audio_file": f"audio_segments/{filename}",
            "label_basis": "numbered on-screen label paired with this audio shot",
            "taxonomy_status": "video label transcribed; scientific-name mapping not yet independently verified",
        })
    with (ROOT / "labels.csv").open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader(); writer.writerows(rows)
    (ROOT / "boundaries.json").write_text(json.dumps({
        "source": "https://www.bilibili.com/video/BV1pP4y1n7jF/",
        "method": "manual overlay transcription plus per-frame maximum scene score near each label change",
        "edge_margin_seconds": EDGE_MARGIN, "video_end": VIDEO_END,
        "segments": rows,
    }, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Wrote {len(rows)} labelled FLAC segments to {SEGMENTS}")


if __name__ == "__main__":
    main()
