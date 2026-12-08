#!/usr/bin/env python3
"""Split all three parts using the numbered black title cards as labels."""
from __future__ import annotations

import csv
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent
START_MARGIN = 0.30
END_MARGIN = 0.20

LABELS = {
    "P01": [
        "（树）麻雀", "白头鹎", "白鹡鸰", "苍背山雀", "乌鸫", "白颊噪鹛",
        "金翅雀", "红头穗鹛", "黑尾蜡嘴雀", "鹊鸲", "八哥", "黑脸噪鹛",
        "棕背伯劳", "灰喜鹊", "喜鹊", "红嘴蓝鹊", "北红尾鸲", "池鹭",
        "（小）白鹭", "噪鹃", "红尾水鸲", "红头长尾山雀", "黄腰柳莺",
        "棕脸鹟莺", "普通翠鸟", "小鸊鷉", "黄腹山雀", "鹰鹃", "黄臀鹎",
        "家燕", "金腰燕", "黑水鸡", "白骨顶", "棕头鸦雀", "珠颈斑鸠",
        "山斑鸠", "白腰文鸟",
    ],
    "P02": [
        "丝光椋鸟", "黑领椋鸟", "灰椋鸟", "红耳鹎", "领雀嘴鹎", "戴胜",
        "大杜鹃", "四声杜鹃", "暗绿绣眼鸟", "黑卷尾", "白胸苦恶鸟",
        "灰胸竹鸡", "环颈雉", "绿头鸭", "斑嘴鸭", "红隼",
    ],
    "P03": [
        "强脚树莺", "黄眉柳莺", "东方大苇莺", "灰眶雀鹛", "纯色山鹪莺",
        "叉尾太阳鸟", "普通楼燕", "赤红山椒鸟", "金眶鸻", "凤头鸊鷉",
        "夜鹭", "大斑啄木鸟", "斑姬啄木鸟", "蚁鴷", "普通夜鹰",
        "领角鸮", "领鸺鹠", "斑头鸺鹠", "黑冠鹃隼",
    ],
}
FIRST_NUMBER = {"P01": 1, "P02": 38, "P03": 54}


def read_dark_runs(path: Path) -> list[tuple[float, float]]:
    samples: list[tuple[float, float]] = []
    timestamp = None
    for line in path.read_text(encoding="utf-8").splitlines():
        if "pts_time:" in line:
            timestamp = float(line.rsplit("pts_time:", 1)[1])
        elif "YAVG=" in line and timestamp is not None:
            samples.append((timestamp, float(line.split("=", 1)[1])))
    runs: list[tuple[float, float]] = []
    current: list[tuple[float, float]] = []
    for sample in samples:
        if sample[1] < 30:
            current.append(sample)
        else:
            if len(current) >= 15:
                runs.append((current[0][0], current[-1][0]))
            current = []
    if len(current) >= 15:
        runs.append((current[0][0], current[-1][0]))
    return runs


def video_duration(path: Path) -> float:
    result = subprocess.run([
        "ffprobe", "-v", "error", "-show_entries", "format=duration",
        "-of", "default=nw=1:nk=1", str(path),
    ], check=True, capture_output=True, text=True)
    return float(result.stdout.strip())


def main() -> None:
    all_rows = []
    for part, labels in LABELS.items():
        part_root = ROOT / part
        source = part_root / "source.mp4"
        all_runs = read_dark_runs(part_root / "luma_10fps.txt")
        title_runs = all_runs[:len(labels)]
        if len(title_runs) != len(labels):
            raise RuntimeError(f"{part}: expected {len(labels)} title cards, found {len(title_runs)}")
        terminal = all_runs[len(labels)][0] if len(all_runs) > len(labels) else video_duration(source)
        segments = part_root / "audio_segments"
        segments.mkdir(exist_ok=True)
        rows = []
        for offset, (label, (card_start, card_end)) in enumerate(zip(labels, title_runs)):
            number = FIRST_NUMBER[part] + offset
            next_boundary = title_runs[offset + 1][0] if offset + 1 < len(title_runs) else terminal
            audio_start = card_end + START_MARGIN
            audio_end = next_boundary - END_MARGIN
            filename = f"{number:02d}_{label}.flac"
            destination = segments / filename
            subprocess.run([
                "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
                "-ss", f"{audio_start:.3f}", "-to", f"{audio_end:.3f}", "-i", str(source),
                "-vn", "-ac", "1", "-ar", "48000", "-c:a", "flac",
                "-compression_level", "5", str(destination),
            ], check=True)
            row = {
                "part": part,
                "index": number,
                "video_title_card_label": label,
                "title_card_start": f"{card_start:.3f}",
                "title_card_end": f"{card_end:.3f}",
                "audio_start": f"{audio_start:.3f}",
                "audio_end": f"{audio_end:.3f}",
                "duration": f"{audio_end-audio_start:.3f}",
                "audio_file": f"{part}/audio_segments/{filename}",
                "title_card_image": f"{part}/title_cards/{number:02d}.jpg",
                "label_basis": "numbered black title card immediately preceding this bird-audio block",
                "taxonomy_status": "video label transcribed; scientific-name mapping not yet independently verified",
            }
            rows.append(row)
            all_rows.append(row)
        with (part_root / "labels.csv").open("w", encoding="utf-8-sig", newline="") as handle:
            writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
            writer.writeheader()
            writer.writerows(rows)
        (part_root / "boundaries.json").write_text(json.dumps({
            "source": f"https://www.bilibili.com/video/BV1sa4y1x7m4/?p={int(part[1:])}",
            "method": "numbered black-title-card detection at 10 fps plus manual label transcription",
            "start_margin_seconds": START_MARGIN,
            "end_margin_seconds": END_MARGIN,
            "segments": rows,
        }, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"{part}: wrote {len(rows)} labelled FLAC segments")
    with (ROOT / "all_labels.csv").open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(all_rows[0]))
        writer.writeheader()
        writer.writerows(all_rows)
    (ROOT / "boundaries.json").write_text(json.dumps({
        "source": "https://www.bilibili.com/video/BV1sa4y1x7m4/",
        "parts": 3,
        "segments": all_rows,
    }, ensure_ascii=False, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
