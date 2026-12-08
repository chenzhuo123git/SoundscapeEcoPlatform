#!/usr/bin/env python3
"""Split the three-part Bilibili bird-call video by its lower-left labels.

The coarse timestamps and names were transcribed from the on-screen labels.
Each boundary is refined against 30-fps frames of the label box before audio
is cut.  This preserves the uploader's attribution, not an independent
ornithological identification of every audible sound.
"""
from __future__ import annotations

import csv
import json
import subprocess
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent
URL = "https://www.bilibili.com/video/BV1z64y1c77A/"
FPS = 30
WIDTH, HEIGHT = 320, 70
EDGE_MARGIN = 0.20
ENDING = {"P01": 589.50, "P02": 594.70, "P03": 672.00}

# (approximate new-label onset, exact lower-left label)
ITEMS = {
    "P01": [
        (8.5, "中华鹧鸪"), (15, "灰胸竹鸡"), (31, "雉鸡"),
        (37.5, "小䴙䴘"), (45.5, "夜鹭"), (52.5, "普通翠鸟"),
        (61.5, "黑冠鹃隼"), (79, "蛇雕"), (90.5, "黑鸢"),
        (109, "白胸苦恶鸟"), (131, "黑水鸡"), (147, "骨顶鸡"),
        (159, "金眶鸻"), (187, "灰头麦鸡"), (198.5, "彩鹬"),
        (222, "扇尾沙锥"), (232.5, "红嘴鸥"), (246, "山斑鸠"),
        (260, "珠颈斑鸠"), (278.5, "小鸦鹃"), (291.5, "褐翅鸦鹃"),
        (303, "噪鹃"), (342.5, "八声杜鹃"), (349.5, "鹰鹃"),
        (363, "大杜鹃"), (392, "四声杜鹃"), (409.5, "中杜鹃"),
        (431, "领角鸮"), (437, "斑头鸺鹠"), (444, "纵纹腹小鸮"),
        (471, "长耳鸮"), (482, "普通夜鹰"), (501.5, "小白腰雨燕"),
        (523, "戴胜"), (534, "蚁鴷"), (552, "大斑啄木鸟"),
        (562.5, "灰头绿啄木鸟"), (568, "红隼"), (581.5, "游隼"),
    ],
    "P02": [
        (3, "黑枕黄鹂"), (20, "赤红山椒鸟"), (31.5, "红尾伯劳"),
        (44, "棕背伯劳"), (65, "黑卷尾"), (78.5, "发冠卷尾"),
        (106, "寿带"), (131, "松鸦"), (150, "灰喜鹊"),
        (167.5, "红嘴蓝鹊"), (196, "喜鹊"), (205.5, "小嘴乌鸦"),
        (218, "大嘴乌鸦"), (225.5, "煤山雀"), (239.5, "灰蓝山雀"),
        (253.5, "远东山雀"), (267, "小云雀"), (279, "领雀嘴鹎"),
        (293.5, "红耳鹎"), (306.5, "黄臀鹎"), (322, "白头鹎"),
        (337.5, "家燕"), (353.5, "金腰燕"), (367.5, "红头长尾山雀"),
        (378, "银喉长尾山雀"), (397, "棕脸鹟莺"), (407.5, "褐柳莺"),
        (419.5, "黄腰柳莺"), (433.5, "巨嘴柳莺"), (449, "黄眉柳莺"),
        (463.5, "极北柳莺"), (480.5, "东方大苇莺"),
        (495.5, "纯色山鹪莺"), (509, "棕颈钩嘴鹛"),
        (518, "红头穗鹛"), (533, "灰眶雀鹛"),
        (540, "红嘴相思鸟"), (553, "白颊噪鹛"),
        (562, "黑脸噪鹛"), (575.5, "画眉"),
    ],
    "P03": [
        (3, "强脚树莺"), (17.5, "棕头鸦雀"), (30.5, "暗绿绣眼鸟"),
        (42.5, "戴菊"), (55, "鹪鹩"), (74, "普通䴓"),
        (86.5, "八哥"), (100.5, "黑领椋鸟"), (116.5, "丝光椋鸟"),
        (131.5, "乌灰鸫"), (143.5, "乌鸫"), (155, "蓝喉歌鸲"),
        (181, "红喉歌鸲"), (194.5, "蓝歌鸲"), (208, "鹊鸲"),
        (226.5, "红胁蓝尾鸲"), (245.5, "北红尾鸲"),
        (264.5, "红尾水鸲"), (281.5, "白冠燕尾"),
        (303, "黑喉石䳭"), (318, "蓝矶鸫"),
        (339, "白眉姬鹟"), (356, "红喉姬鹟"),
        (377, "橙腹叶鹎"), (392.5, "红胸啄花鸟"),
        (406.5, "叉尾太阳鸟"), (420, "山麻雀"),
        (434.5, "麻雀"), (448.5, "白腰文鸟"),
        (459, "斑文鸟"), (473, "白鹡鸰"),
        (489.5, "黄头鹡鸰"), (505.5, "灰鹡鸰"),
        (522.5, "理氏鹨"), (534.5, "树鹨"),
        (547, "黑头蜡嘴雀"), (558.5, "黑尾蜡嘴雀"),
        (573.5, "普通朱雀"),
        (584.5, "金翅雀"), (601.5, "黄雀"),
        (623.5, "三道眉草鹀"), (639, "小鹀"), (653, "灰头鹀"),
    ],
}


def frames_near(source: Path, coarse: float) -> np.ndarray:
    start = max(0, coarse - 0.9)
    command = [
        "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error",
        "-ss", f"{start:.3f}", "-t", "1.8", "-i", str(source),
        "-vf", f"fps={FPS},crop={WIDTH}:{HEIGHT}:70:850,format=gray",
        "-an", "-f", "rawvideo", "-",
    ]
    raw = subprocess.run(command, check=True, stdout=subprocess.PIPE).stdout
    frames = np.frombuffer(raw, dtype=np.uint8).reshape(-1, HEIGHT, WIDTH)
    if len(frames) < 12:
        raise ValueError(f"Too few frames near {source}: {coarse}")
    return frames


def refine(source: Path, coarse: float) -> tuple[float, int]:
    frames = frames_near(source, coarse)
    # Only the dark text within the white name-pill matters. Ignore the moving
    # background and most of the fixed pill edge.
    ink = frames[:, 15:60, 50:280] < 145
    old = np.mean(ink[2:7], axis=0) >= 0.5
    new = np.mean(ink[-7:-2], axis=0) >= 0.5
    change = int(np.count_nonzero(old != new))
    if change < 30:
        raise ValueError(f"No label change near {source}: {coarse}, score={change}")
    d_old = np.count_nonzero(ink != old, axis=(1, 2))
    d_new = np.count_nonzero(ink != new, axis=(1, 2))
    crossings = np.flatnonzero(d_new < d_old)
    if not len(crossings):
        raise ValueError(f"No transition near {source}: {coarse}")
    # The earliest frame closer to the new label is the frame-accurate edge.
    boundary = max(0, coarse - 0.9) + int(crossings[0]) / FPS
    return round(boundary, 3), change


def run_ffmpeg(command: list[str]) -> None:
    subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y", *command], check=True)


def main() -> None:
    rows: list[dict[str, object]] = []
    boundaries: dict[str, list[dict[str, object]]] = {}
    global_index = 0
    for part, items in ITEMS.items():
        source = ROOT / part / "source.mp4"
        if not source.is_file():
            raise FileNotFoundError(source)
        part_edges = []
        for coarse, label in items:
            edge, score = refine(source, coarse)
            part_edges.append({"label": label, "coarse": coarse, "edge": edge, "ink_change_pixels": score})
        boundaries[part] = part_edges
        segment_dir = ROOT / part / "audio_segments"
        evidence_dir = ROOT / part / "label_evidence"
        segment_dir.mkdir(exist_ok=True)
        evidence_dir.mkdir(exist_ok=True)
        for i, item in enumerate(part_edges):
            global_index += 1
            shot_start = float(item["edge"])
            shot_end = float(part_edges[i + 1]["edge"]) if i + 1 < len(part_edges) else ENDING[part]
            audio_start = shot_start + EDGE_MARGIN
            audio_end = shot_end - EDGE_MARGIN
            if audio_end <= audio_start:
                raise ValueError(f"Invalid interval: {part} {item['label']}")
            label = str(item["label"])
            stem = f"{i + 1:02d}_{label}"
            audio_file = segment_dir / f"{stem}.flac"
            evidence_file = evidence_dir / f"{stem}.png"
            run_ffmpeg([
                "-ss", f"{audio_start:.3f}", "-to", f"{audio_end:.3f}",
                "-i", str(source), "-vn", "-ac", "1", "-ar", "48000",
                "-c:a", "flac", "-compression_level", "5", str(audio_file),
            ])
            # Still-frame proof of the displayed label, 0.7 s into the clip.
            proof_time = min(shot_end - 0.3, shot_start + 0.7)
            run_ffmpeg([
                "-ss", f"{proof_time:.3f}", "-i", str(source),
                "-vf", "crop=400:85:25:840", "-frames:v", "1", str(evidence_file),
            ])
            rows.append({
                "global_index": global_index, "part": part, "part_index": i + 1,
                "video_overlay_label": label,
                "detected_label_start": f"{shot_start:.3f}",
                "detected_label_end": f"{shot_end:.3f}",
                "audio_start": f"{audio_start:.3f}",
                "audio_end": f"{audio_end:.3f}",
                "duration": f"{audio_end - audio_start:.3f}",
                "audio_file": str(audio_file.relative_to(ROOT)),
                "label_evidence": str(evidence_file.relative_to(ROOT)),
                "source": f"{URL}?p={int(part[1:])}",
                "label_basis": "lower-left on-screen name; not independent species/audio verification",
            })
        print(f"{part}: {len(part_edges)} labelled clips", flush=True)

    with (ROOT / "labels.csv").open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    (ROOT / "boundaries.json").write_text(json.dumps({
        "source": URL,
        "method": "Manual label transcription; 30-fps dark-ink comparison of lower-left name-pill",
        "edge_margin_seconds": EDGE_MARGIN,
        "parts": boundaries,
    }, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"Total: {len(rows)} clips", flush=True)


if __name__ == "__main__":
    main()
