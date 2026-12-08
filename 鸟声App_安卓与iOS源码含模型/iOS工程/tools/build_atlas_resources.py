#!/usr/bin/env python3
"""Build the bundled bird atlas and local list thumbnails for the iOS app."""

from __future__ import annotations

import argparse
import io
import json
import os
import shutil
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from typing import Any

import requests
from PIL import Image, ImageOps


DEFAULT_ATLAS_URL = "https://webird.icu/china-bird-atlas.json"
DEFAULT_STATIC_BASE = "https://webird.icu/"
THREAD_LOCAL = threading.local()


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--atlas", required=True, type=Path)
    parser.add_argument("--resources", required=True, type=Path)
    parser.add_argument("--workers", type=int, default=12)
    parser.add_argument("--max-pixels", type=int, default=240)
    parser.add_argument("--quality", type=int, default=76)
    return parser.parse_args()


def session() -> requests.Session:
    value = getattr(THREAD_LOCAL, "session", None)
    if value is None:
        value = requests.Session()
        value.headers.update({"User-Agent": "SoundscapeEcoPlatform-AtlasBuilder/1.0"})
        THREAD_LOCAL.session = value
    return value


def source_url(image: str) -> str:
    if image.startswith("http://") or image.startswith("https://"):
        if "cdn.download.ams.birds.cornell.edu/api/v1/asset/" in image:
            head, _, tail = image.rpartition("/")
            if tail.isdigit():
                return f"{head}/320"
        return image
    return f"{DEFAULT_STATIC_BASE}{image.lstrip('/')}"


def is_valid_jpeg(path: Path) -> bool:
    if not path.is_file() or path.stat().st_size < 500:
        return False
    try:
        with Image.open(path) as image:
            image.verify()
        return True
    except Exception:
        return False


def download_thumbnail(
    bird: dict[str, Any],
    output_dir: Path,
    max_pixels: int,
    quality: int,
) -> dict[str, Any]:
    code = str(bird["code"])
    image_value = str(bird.get("image") or "").strip()
    output = output_dir / f"{code}.jpg"

    if is_valid_jpeg(output):
        return {"code": code, "status": "existing", "bytes": output.stat().st_size}
    if not image_value:
        return {"code": code, "status": "missing_source", "bytes": 0}

    url = source_url(image_value)
    error = ""
    for attempt in range(1, 4):
        temporary = output.with_suffix(".jpg.part")
        try:
            response = session().get(url, timeout=(10, 40))
            response.raise_for_status()
            if len(response.content) < 500:
                raise ValueError(f"response too small: {len(response.content)} bytes")

            with Image.open(io.BytesIO(response.content)) as source:
                image = ImageOps.exif_transpose(source).convert("RGB")
                image.thumbnail((max_pixels, max_pixels), Image.Resampling.LANCZOS)
                image.save(
                    temporary,
                    format="JPEG",
                    quality=quality,
                    optimize=True,
                    progressive=True,
                )

            if not is_valid_jpeg(temporary):
                raise ValueError("generated thumbnail failed JPEG validation")
            os.replace(temporary, output)
            return {
                "code": code,
                "status": "downloaded",
                "bytes": output.stat().st_size,
                "source": url,
            }
        except Exception as exc:
            error = f"{type(exc).__name__}: {exc}"
            temporary.unlink(missing_ok=True)
            if attempt < 3:
                time.sleep(0.6 * attempt)

    return {"code": code, "status": "failed", "bytes": 0, "source": url, "error": error}


def remote_metadata() -> dict[str, str]:
    try:
        response = requests.head(
            DEFAULT_ATLAS_URL,
            timeout=(10, 20),
            headers={
                "Accept-Encoding": "gzip",
                "User-Agent": "SoundscapeEcoPlatform-AtlasBuilder/1.0",
            },
        )
        response.raise_for_status()
        return {
            "etag": response.headers.get("ETag", ""),
            "last_modified": response.headers.get("Last-Modified", ""),
        }
    except Exception as exc:
        return {"etag": "", "last_modified": "", "metadata_error": str(exc)}


def main() -> int:
    args = parse_args()
    atlas_path = args.atlas.resolve()
    resources = args.resources.resolve()
    thumbnails = resources / "BirdThumbnails"
    resources.mkdir(parents=True, exist_ok=True)
    thumbnails.mkdir(parents=True, exist_ok=True)

    atlas_data = json.loads(atlas_path.read_text(encoding="utf-8"))
    birds = atlas_data.get("birds") or []
    if len(birds) != 1840:
        raise SystemExit(f"Expected 1840 birds, found {len(birds)}")

    codes = [str(item.get("code") or "") for item in birds]
    if any(not code for code in codes) or len(set(codes)) != len(codes):
        raise SystemExit("Bird codes must be non-empty and unique")

    shutil.copy2(atlas_path, resources / "china-bird-atlas.json")

    results: list[dict[str, Any]] = []
    completed = 0
    with ThreadPoolExecutor(max_workers=args.workers) as executor:
        futures = {
            executor.submit(
                download_thumbnail,
                bird,
                thumbnails,
                args.max_pixels,
                args.quality,
            ): bird["code"]
            for bird in birds
        }
        for future in as_completed(futures):
            results.append(future.result())
            completed += 1
            if completed % 100 == 0 or completed == len(futures):
                counts: dict[str, int] = {}
                for item in results:
                    counts[item["status"]] = counts.get(item["status"], 0) + 1
                print(f"completed={completed}/{len(futures)} status={counts}", flush=True)

    results.sort(key=lambda item: item["code"])
    counts: dict[str, int] = {}
    for item in results:
        counts[item["status"]] = counts.get(item["status"], 0) + 1

    failures = [item for item in results if item["status"] == "failed"]
    missing_sources = [item["code"] for item in results if item["status"] == "missing_source"]
    available = sum(1 for item in results if item["status"] in {"existing", "downloaded"})
    total_bytes = sum(item["bytes"] for item in results)

    metadata = remote_metadata()
    manifest = {
        "schema_version": 1,
        "atlas_generated_at": atlas_data.get("generated_at"),
        "atlas_count": len(birds),
        "atlas_etag": metadata.get("etag", ""),
        "atlas_last_modified": metadata.get("last_modified", ""),
        "thumbnail_format": "jpeg",
        "thumbnail_max_pixels": args.max_pixels,
        "thumbnail_quality": args.quality,
        "thumbnail_available": available,
        "thumbnail_missing_source": missing_sources,
        "thumbnail_failed": failures,
        "thumbnail_total_bytes": total_bytes,
        "status_counts": counts,
    }
    if metadata.get("metadata_error"):
        manifest["metadata_error"] = metadata["metadata_error"]

    manifest_path = resources / "atlas-resource-manifest.json"
    manifest_path.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )

    print(json.dumps(manifest, ensure_ascii=False, indent=2), flush=True)
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
