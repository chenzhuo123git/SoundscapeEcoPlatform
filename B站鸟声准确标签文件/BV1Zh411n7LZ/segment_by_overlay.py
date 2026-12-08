#!/usr/bin/env python3
"""Write reviewed 50-shot manifest, then extract audio from this video."""
from __future__ import annotations

import csv
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parent
VIDEO_END = 222.293
EDGE_MARGIN = 0.12
# Number, literal label shown in the shot, first frame of that shot.
ITEMS = [
    (1, "中华鹧鸪", 0.000), (2, "竹鸡", 1.880),
    (3, "噪鹃", 4.720), (4, "画眉鸟", 5.680),
    (5, "褐翅鸦鹃", 9.000), (6, "小鸦鹃", 10.840),
    (7, "四声杜鹃", 12.640), (8, "鹰鹃", 19.000),
    (9, "珠颈斑鸠", 22.000), (10, "鹊鸲", 26.000),
    (11, "绣眼鸟", 29.120), (12, "黄腹山鹪莺", 32.640),
    (13, "白面水鸡", 36.680), (14, "董鸡", 38.600),
    (15, "白鹡鸰", 41.120), (16, "麻雀", 44.000),
    (17, "红耳鹎", 45.840), (18, "白头鹎", 49.440),
    (19, "家燕", 51.760), (20, "牛背鹭", 55.960),
    (21, "布谷鸟", 59.680), (22, "乌鸫", 61.320),
    (23, "黑领椋鸟", 63.960), (24, "八哥鸟", 67.440),
    (25, "海南八哥", 73.160), (26, "翠鸟", 77.120),
    (27, "白胸翡翠", 79.600), (28, "白鹇", 82.320),
    (29, "赤红山椒鸟", 91.320), (30, "蓝喉蜂虎", 94.200),
    (31, "彩鹬", 96.400), (32, "黑鸢", 101.120),
    (33, "戴胜鸟", 105.720), (34, "黑喉噪鹛", 109.160),
    (35, "相思鸟", 116.640), (36, "叉尾太阳鸟", 126.400),
    (37, "黄苇鳽", 132.800), (38, "大拟啄木鸟", 138.040),
    (39, "普通夜鹰", 141.240), (40, "棕颈钩嘴鹛", 147.760),
    (41, "白腰文鸟", 153.600), (42, "八声杜鹃", 156.880),
    (43, "夜鹭", 160.760), (44, "棕背伯劳鸟", 171.680),
    (45, "黑卷尾鸟", 183.120), (46, "仓鸮", 195.960),
    (47, "斑头鸺鹠", 198.560), (48, "黄嘴角鸮", 206.360),
    (49, "水雉", 212.600), (50, "强脚树莺", 215.080),
]


def main() -> None:
    if [number for number, _, _ in ITEMS] != list(range(1, 51)):
        raise ValueError("Expected all 50 consecutive overlay numbers")
    boundaries = [start for _, _, start in ITEMS] + [VIDEO_END]
    with (ROOT / "segments.tsv").open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle, delimiter="\t")
        writer.writerow(["index", "label", "start", "end", "basis"])
        for (number, label, raw_start), raw_end in zip(ITEMS, boundaries[1:]):
            start, end = raw_start + EDGE_MARGIN, raw_end - EDGE_MARGIN
            if end <= start:
                raise ValueError(f"No usable audio for number {number}")
            writer.writerow([number, label, f"{start:.3f}", f"{end:.3f}",
                             "numbered on-screen label within bird shot"])
    subprocess.run([sys.executable, str(ROOT.parent / "extract_labeled_segments.py"), str(ROOT)],
                   check=True)


if __name__ == "__main__":
    main()
