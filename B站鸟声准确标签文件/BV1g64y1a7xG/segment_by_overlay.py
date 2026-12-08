#!/usr/bin/env python3
"""Write reviewed North-China 50-shot manifest and extract its audio."""
from __future__ import annotations

import csv
import subprocess
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parent
VIDEO_END = 644.821
EDGE_MARGIN = 0.18
# Number, original Chinese overlay label, start of corresponding bird shot.
ITEMS = [
    (1, "麻雀", 0.000), (2, "家燕", 6.039),
    (3, "喜鹊", 12.246), (4, "灰喜鹊", 15.816),
    (5, "乌鸦", 22.289), (6, "雉鸡", 27.661),
    (7, "珠颈斑鸠", 31.832), (8, "山斑鸠", 39.640),
    (9, "灰斑鸠", 48.348), (10, "大杜鹃", 67.968),
    (11, "四声杜鹃", 80.814), (12, "小杜鹃", 99.299),
    (13, "雀鹰", 115.616), (14, "斑嘴鸭", 129.162),
    (15, "鸿雁", 134.935), (16, "戴胜鸟", 144.745),
    (17, "大山雀", 156.123), (18, "灰伯劳", 174.041),
    (19, "翠鸟", 185.486), (20, "白鹭", 198.398),
    (21, "夜鹭", 208.742), (22, "灰鹤", 217.484),
    (23, "白头鹎", 221.455), (24, "灰头绿啄木鸟", 230.864),
    (25, "红隼", 252.119), (26, "凤头百灵", 271.638),
    (27, "麻料鸟", 283.650), (28, "东方大苇莺", 295.829),
    (29, "燕隼", 314.081), (30, "丝光椋鸟", 323.991),
    (31, "黄喉鹀", 330.364), (32, "凤头䴙䴘", 345.879),
    (33, "黄雀", 355.422), (34, "大麻鳽", 367.468),
    (35, "白腰朱顶雀", 383.650), (36, "鸳鸯", 407.541),
    (37, "太平鸟", 426.393), (38, "云雀", 442.743),
    (39, "文须雀", 475.209), (40, "金翅雀", 483.750),
    (41, "黄苇鳽", 499.166), (42, "乌鸫", 514.514),
    (43, "红嘴蓝鹊", 528.195), (44, "三道眉草鹀", 544.077),
    (45, "苍鹰", 569.069), (46, "小䴙䴘", 582.983),
    (47, "雨燕", 596.230), (48, "大斑啄木鸟", 604.671),
    (49, "白骨顶鸡", 615.015), (50, "黑枕黄鹂", 630.264),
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
