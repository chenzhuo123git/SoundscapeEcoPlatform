#!/usr/bin/env python3
"""Extract P1 audio shots using the numbered labels visible in the video."""
from __future__ import annotations

import csv
import json
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "source.mp4"
SEGMENTS = ROOT / "audio_segments"
VIDEO_END = 986.112
EDGE_MARGIN = 0.12

# (on-screen number, literal on-screen Chinese label, beginning of video shot).
# Boundaries were reviewed against contact sheets and short, rapid transitions
# (especially numbers 1 and 54–58) were checked separately.
ITEMS = [
    (1, "画眉鸟", 4.900),
    (2, "竹鸡", 6.233),
    (3, "布谷鸟", 11.400),
    (4, "小杜鹃", 16.600),
    (5, "夜莺", 23.500),
    (6, "黄鹂鸟", 38.867),
    (7, "凤头百灵鸟", 51.367),
    (8, "蓝喉歌鸲", 65.267),
    (9, "红喉歌鸲", 75.867),
    (10, "蓝歌鸲", 84.067),
    (11, "四声杜鹃", 92.900),
    (12, "麻料鸟", 109.367),
    (13, "白头鹎", 120.833),
    (14, "红耳鹎", 125.100),
    (15, "银喉长尾山雀", 129.400),
    (16, "鹰鹃", 136.433),
    (17, "伯劳鸟", 154.667),
    (18, "花尾榛鸡", 175.433),
    (19, "喜鹊", 190.100),
    (20, "云雀", 192.733),
    (21, "鹳嘴翡翠", 213.667),
    (22, "白胸翡翠", 226.933),
    (23, "蓝翡翠", 231.267),
    (24, "白领翡翠", 234.933),
    (25, "普通翠鸟", 242.800),
    (26, "长尾缝叶莺", 247.600),
    (27, "冠鱼狗", 256.900),
    (28, "赤须夜蜂虎", 266.167),
    (29, "戴胜鸟", 269.000),
    (30, "大拟啄木鸟", 276.067),
    (31, "蚁鴷", 281.367),
    (32, "仙八色鸫", 287.167),
    (33, "黑翅雀鹎", 288.933),
    (34, "黑卷尾鸟", 296.067),
    (35, "古铜色卷尾鸟", 301.267),
    (36, "灰卷尾鸟", 317.600),
    (37, "大盘尾鸟", 322.700),
    (38, "黑枕王鹟", 331.367),
    (39, "方尾鹟", 342.400),
    (40, "黄山雀", 348.967),
    (41, "领雀嘴鹎", 361.767),
    (42, "燕子", 369.867),
    (43, "金头缝叶莺", 380.433),
    (44, "强脚树莺", 386.500),
    (45, "林柳莺", 393.167),
    (46, "绿篱莺", 401.067),
    (47, "极北柳莺", 415.467),
    (48, "东方大苇莺", 419.467),
    (49, "沼泽大尾莺", 429.900),
    (50, "黑眉苇莺", 459.033),
    (51, "金头扇尾莺", 474.267),
    (52, "黄腹山鹪莺", 493.567),
    (53, "纯色山鹪莺", 503.500),
    (54, "斑胸钩嘴鹛", 510.900),
    (55, "棕颈钩嘴鹛", 515.033),
    (56, "锈脸钩嘴鹛", 523.067),
    (57, "剑嘴鹛", 524.667),
    (58, "红顶鹛", 527.800),
    (59, "珠颈斑鸠", 539.467),
    (60, "矛纹草鹛", 549.733),
    (61, "黑喉噪鹛", 555.467),
    (62, "红翅薮鹛", 565.367),
    (63, "绣眼鸟", 572.767),
    (64, "鹪鹩鸟", 585.800),
    (65, "橙头地鸫", 615.567),
    (66, "白眉地鸫", 625.867),
    (67, "灰背鸫", 636.833),
    (68, "乌鸫", 648.633),
    (69, "黄眉姬鹟", 655.333),
    (70, "红喉姬鹟", 664.733),
    (71, "白腹蓝鹟", 676.133),
    (72, "蓝翅叶鹎", 688.667),
    (73, "绿喉太阳鸟", 696.233),
    (74, "红梅花雀", 706.733),
    (75, "树鹨", 720.933),
    (76, "苍头燕雀", 739.900),
    (77, "乌灰鸫", 754.900),
    (78, "红额金翅雀", 762.900),
    (79, "三道眉草鹀", 771.000),
    (80, "芦鹀", 784.300),
    (81, "煤山雀", 796.533),
    (82, "杂色山雀", 805.033),
    (83, "远东山雀", 810.033),
    (84, "黄颊山雀", 815.867),
    (85, "文须雀", 826.267),
    (86, "角百灵", 832.300),
    (87, "黑头蜡嘴雀", 847.733),
    (88, "黄鹡鸰", 863.167),
    (89, "乌鹃", 876.633),
    (90, "红翅绿鸠", 883.900),
    (91, "小鸦鹃", 895.133),
    (92, "树莺", 901.267),
    (93, "红胁蓝尾鸲", 906.967),
    (94, "白腹文鸟", 914.200),
    (95, "北红尾鸲", 924.067),
    (96, "相思鸟", 931.767),
    (97, "绿啄木鸟", 938.567),
    (98, "大斑啄木鸟", 942.933),
    (99, "灰头鹀", 953.300),
    (100, "黄胸鹀", 967.633),
]


def main() -> None:
    if not SOURCE.is_file():
        raise FileNotFoundError(SOURCE)
    if len(ITEMS) != 100 or [item[0] for item in ITEMS] != list(range(1, 101)):
        raise ValueError("Expected the 100 numbered video labels in order")
    boundaries = [item[2] for item in ITEMS] + [VIDEO_END]
    if any(end <= start for start, end in zip(boundaries, boundaries[1:])):
        raise ValueError("Shot boundaries must be increasing")

    SEGMENTS.mkdir(exist_ok=True)
    rows = []
    for position, (number, label, raw_start) in enumerate(ITEMS):
        raw_end = boundaries[position + 1]
        start = raw_start + EDGE_MARGIN
        end = raw_end - EDGE_MARGIN
        duration = end - start
        if duration < 0.75:
            raise ValueError(f"Segment {number} would be too short: {duration:.3f}s")
        filename = f"{number:03d}_{label}.flac"
        subprocess.run([
            "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
            "-ss", f"{start:.3f}", "-t", f"{duration:.3f}", "-i", str(SOURCE),
            "-vn", "-ac", "1", "-ar", "48000", "-c:a", "flac",
            "-compression_level", "5", str(SEGMENTS / filename),
        ], check=True)
        rows.append({
            "index": number,
            "video_overlay_label": label,
            "detected_shot_start": f"{raw_start:.3f}",
            "detected_shot_end": f"{raw_end:.3f}",
            "audio_start": f"{start:.3f}",
            "audio_end": f"{end:.3f}",
            "duration": f"{duration:.3f}",
            "audio_file": f"audio_segments/{filename}",
            "quality_note": "shorter_than_3_seconds" if duration < 3 else "",
            "label_basis": "numbered on-screen label paired with this audio shot",
            "taxonomy_status": "video label transcribed; species identity not independently verified",
        })

    with (ROOT / "labels.csv").open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    (ROOT / "boundaries.json").write_text(
        json.dumps({"source": "source.mp4", "video_end": VIDEO_END,
                    "edge_margin": EDGE_MARGIN, "items": [
                        {"index": number, "label": label, "start": start,
                         "end": boundaries[position + 1]}
                        for position, (number, label, start) in enumerate(ITEMS)
                    ]}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
