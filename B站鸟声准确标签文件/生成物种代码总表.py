#!/usr/bin/env python3
"""Merge exact-alias labels with separately reviewed, provisional species IDs.

Original source labels and the strict evaluation outputs remain unchanged.
"""

import csv
from pathlib import Path


BASE = Path(__file__).resolve().parent
ROOT = BASE.parent
STRICT = ROOT / "模型测试" / "accurate_bilibili_results"
TAXONOMY = ROOT / "b站test" / "species_testset" / "taxonomy.csv"
INFERRED = BASE / "推定物种代码.csv"
OUTPUT = BASE / "物种代码总表.csv"


def read_csv(path: Path) -> list[dict[str, str]]:
    with path.open(encoding="utf-8-sig", newline="") as handle:
        return list(csv.DictReader(handle))


def main() -> None:
    exact = read_csv(STRICT / "manifest.csv")
    excluded = read_csv(STRICT / "excluded_labels.csv")
    inferred = read_csv(INFERRED)
    taxonomy = {r["species_code"]: r for r in read_csv(TAXONOMY)}
    by_id = {r["sample_id"]: r for r in inferred}
    if len(by_id) != len(inferred) or len(by_id) != len(excluded):
        raise ValueError("Inferred rows must uniquely cover all excluded clips")
    if set(by_id) != {r["sample_id"] for r in excluded}:
        raise ValueError("Inferred sample IDs differ from excluded sample IDs")

    rows = []
    for row in exact + excluded:
        review = by_id.get(row["sample_id"])
        if review and review["video_label"] != row["video_label"]:
            raise ValueError(f"Video label mismatch: {row['sample_id']}")
        code = review["inferred_species_code"] if review else row["species_code"]
        if code not in taxonomy:
            raise ValueError(f"Unknown species code: {code}")
        taxon = taxonomy[code]
        rows.append({
            "sample_id": row["sample_id"],
            "bvid": row["bvid"],
            "part": row["part"],
            "original_video_label": row["video_label"],
            "species_code": code,
            "scientific_name": taxon["scientific_name"],
            "english_name": taxon["english_name"],
            "code_source": "visual_or_name_inference" if review else "exact_unique_taxonomy_alias",
            "inference_confidence": review["confidence"] if review else "not_applicable",
            "evidence": review["evidence"] if review else "视频原标签与本地名录中文别名唯一精确对应",
            "audio_test_status": review["audio_test_status"] if review else "candidate",
            "note": review["note"] if review else "原视频标签未独立核验声源",
            "audio_path": row["audio_path"],
            "offset_samples": row["offset_samples"],
            "num_samples": row["num_samples"],
            "window_seconds": row["window_seconds"],
        })
    if len(rows) != 369 or len({r["sample_id"] for r in rows}) != 369:
        raise ValueError("Expected 369 unique audio clips")
    rows.sort(key=lambda r: r["sample_id"])
    with OUTPUT.open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    print(f"Wrote {len(rows)} rows to {OUTPUT}")


if __name__ == "__main__":
    main()
