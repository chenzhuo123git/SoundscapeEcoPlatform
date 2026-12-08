#!/usr/bin/env python3
"""Detect the black numbered title cards in P1-P3 and export one frame each."""
from __future__ import annotations

import csv
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent
EXPECTED = {"P01": 37, "P02": 16, "P03": 19}
FIRST_NUMBER = {"P01": 1, "P02": 38, "P03": 54}


def read_dark_runs(path: Path) -> list[list[tuple[float, float]]]:
    samples: list[tuple[float, float]] = []
    timestamp = None
    for line in path.read_text(encoding="utf-8").splitlines():
        if "pts_time:" in line:
            timestamp = float(line.rsplit("pts_time:", 1)[1])
        elif "YAVG=" in line and timestamp is not None:
            samples.append((timestamp, float(line.split("=", 1)[1])))
    runs: list[list[tuple[float, float]]] = []
    current: list[tuple[float, float]] = []
    for sample in samples:
        if sample[1] < 30:
            current.append(sample)
        else:
            if len(current) >= 4:
                runs.append(current)
            current = []
    if len(current) >= 4:
        runs.append(current)
    return runs


def main() -> None:
    all_rows = []
    for part, expected in EXPECTED.items():
        part_root = ROOT / part
        runs = read_dark_runs(part_root / "luma.txt")[:expected]
        if len(runs) != expected:
            raise RuntimeError(f"{part}: expected {expected} title cards, found {len(runs)}")
        cards = part_root / "title_cards"
        cards.mkdir(exist_ok=True)
        rows = []
        for offset, run in enumerate(runs):
            number = FIRST_NUMBER[part] + offset
            start, end = run[0][0], run[-1][0]
            representative = run[len(run) // 2][0]
            target = cards / f"{number:02d}.jpg"
            subprocess.run([
                "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error", "-y",
                "-ss", f"{representative:.3f}", "-i", str(part_root / "source.mp4"),
                "-frames:v", "1", "-q:v", "2", str(target),
            ], check=True)
            row = {
                "part": part,
                "number": number,
                "card_start_coarse": f"{start:.3f}",
                "card_end_coarse": f"{end:.3f}",
                "representative_time": f"{representative:.3f}",
                "title_card": f"{part}/title_cards/{target.name}",
                "video_overlay_label": "",
            }
            rows.append(row)
            all_rows.append(row)
        with (part_root / "title_card_times.csv").open("w", encoding="utf-8-sig", newline="") as handle:
            writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
            writer.writeheader()
            writer.writerows(rows)
        print(f"{part}: exported {len(rows)} title cards")
    with (ROOT / "title_card_times_all.csv").open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(all_rows[0]))
        writer.writeheader()
        writer.writerows(all_rows)


if __name__ == "__main__":
    main()
