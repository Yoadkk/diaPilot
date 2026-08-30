#!/usr/bin/env python3
"""Copy the approved Phase 3 manifest and PNGs into DiaPilot resources unchanged."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import shutil
import sys


EXPECTED_ASSET_COUNT = 102
SUPPORTED_STATUSES = {"GENERATED", "REUSED", "HELD"}


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as file:
        for block in iter(lambda: file.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def fail(message: str) -> None:
    raise SystemExit(f"Phase 3 asset sync failed: {message}")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("phase3_directory", type=Path)
    parser.add_argument(
        "--repository-root",
        type=Path,
        default=Path(__file__).resolve().parents[1],
    )
    args = parser.parse_args()

    phase3 = args.phase3_directory.resolve()
    repository_root = args.repository_root.resolve()
    source_manifest = phase3 / "manifests" / "device_asset_manifest.json"
    source_production = phase3 / "production"
    if not source_manifest.is_file():
        fail(f"manifest not found: {source_manifest}")
    if not source_production.is_dir():
        fail(f"production directory not found: {source_production}")

    manifest = json.loads(source_manifest.read_text(encoding="utf-8"))
    mappings = manifest.get("presentation_assets")
    if not isinstance(mappings, list):
        fail("presentation_assets is not an array")

    statuses = [mapping.get("status") for mapping in mappings]
    unsupported = sorted(set(statuses) - SUPPORTED_STATUSES)
    if unsupported:
        fail(f"unsupported mapping statuses: {unsupported}")

    expected_names = {
        mapping["asset_filename"]
        for mapping in mappings
        if mapping.get("status") in {"GENERATED", "REUSED"}
    }
    if None in expected_names or "" in expected_names:
        fail("GENERATED/REUSED mapping is missing asset_filename")
    if len(expected_names) != EXPECTED_ASSET_COUNT:
        fail(f"expected {EXPECTED_ASSET_COUNT} unique approved assets, found {len(expected_names)}")

    source_files = list(source_production.rglob("*.png"))
    source_by_name: dict[str, Path] = {}
    for path in source_files:
        if path.name in source_by_name:
            fail(f"duplicate production filename: {path.name}")
        source_by_name[path.name] = path

    if set(source_by_name) != expected_names:
        missing = sorted(expected_names - set(source_by_name))
        orphaned = sorted(set(source_by_name) - expected_names)
        fail(f"production/manifest mismatch; missing={missing}, orphaned={orphaned}")

    for mapping in mappings:
        status = mapping["status"]
        asset_filename = mapping.get("asset_filename")
        if status == "HELD" and asset_filename is not None:
            fail(f"HELD mapping unexpectedly has an asset: {mapping.get('requested_filename')}")
        if status == "REUSED" and mapping.get("canonical_asset") != asset_filename:
            fail(f"REUSED mapping has an invalid canonical reference: {mapping.get('requested_filename')}")

    resources = repository_root / "DiaPilot" / "Resources"
    target_manifest = resources / "device_asset_manifest.json"
    asset_catalog = resources / "DeviceAssets.xcassets"
    resources.mkdir(parents=True, exist_ok=True)

    if asset_catalog.exists():
        shutil.rmtree(asset_catalog)
    asset_catalog.mkdir()
    (asset_catalog / "Contents.json").write_text(
        json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n",
        encoding="utf-8",
    )

    copied_hashes: dict[str, str] = {}
    for filename in sorted(expected_names):
        source = source_by_name[filename]
        asset_name = Path(filename).stem
        imageset = asset_catalog / f"{asset_name}.imageset"
        imageset.mkdir()
        target = imageset / filename
        shutil.copyfile(source, target)
        if sha256(source) != sha256(target):
            fail(f"copy hash mismatch: {filename}")
        copied_hashes[filename] = sha256(target)
        contents = {
            "images": [
                {"filename": filename, "idiom": "universal", "scale": "1x"},
                {"idiom": "universal", "scale": "2x"},
                {"idiom": "universal", "scale": "3x"},
            ],
            "info": {"author": "xcode", "version": 1},
            "properties": {"preserves-vector-representation": False},
        }
        (imageset / "Contents.json").write_text(
            json.dumps(contents, indent=2) + "\n",
            encoding="utf-8",
        )

    shutil.copyfile(source_manifest, target_manifest)
    if sha256(source_manifest) != sha256(target_manifest):
        fail("manifest copy hash mismatch")

    status_counts = {status: statuses.count(status) for status in sorted(SUPPORTED_STATUSES)}
    summary = {
        "manifest": str(target_manifest.relative_to(repository_root)),
        "asset_catalog": str(asset_catalog.relative_to(repository_root)),
        "assets_copied": len(copied_hashes),
        "presentation_mappings": len(mappings),
        "status_counts": status_counts,
        "manifest_sha256": sha256(target_manifest),
    }
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    try:
        main()
    except (OSError, json.JSONDecodeError, KeyError) as error:
        print(f"Phase 3 asset sync failed: {error}", file=sys.stderr)
        raise SystemExit(1) from error
