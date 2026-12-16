#!/usr/bin/env python3
"""Download optional Kenney CC0 models and inspect GLB/glTF metadata.

Run from the repository root:
    python tools/download_assets.py

The script never fabricates missing models. Slots without a real matching source
remain on the game's procedural fallback. Original glTF sidecar buffers/textures
are copied beside the destination glTF.
"""
from __future__ import annotations

import json
import shutil
import struct
import tempfile
import urllib.request
import zipfile
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
MODEL_ROOT = ROOT / "assets" / "models"
REPORT_PATH = ROOT / "tools" / "asset_inspection.json"

PACKS = [
    {
        "name": "Kenney Blaster Kit",
        "url": "https://kenney.nl/media/pages/assets/blaster-kit/261d80a716-1753959510/kenney_blaster-kit_2.1.zip",
        "page": "https://kenney.nl/assets/blaster-kit",
        "license": "CC0-1.0",
        "slots": {
            "weapons": {
                "lmg": ["rifle", "blaster"],
                "minigun": ["minigun"],
                "cannon": ["cannon"],
                "bazooka": ["rocket-launcher", "launcher", "bazooka"],
                "missile": ["missile", "rocket"],
                "mortar": ["mortar"],
                "pda": ["pda", "tablet", "device"],
            },
            "props": {
                "crate": ["crate", "box"],
                "supply_crate": ["supply-crate", "supplybox", "crate"],
                "explosive_barrel": ["barrel", "explosive"],
            },
        },
    },
]

ALL_SLOTS = {
    "weapons": ["lmg", "minigun", "cannon", "bazooka", "missile", "mortar", "pda"],
    "enemies": ["infantry", "paratrooper", "jeep", "tank", "helicopter", "boss_jet", "boss_tank"],
    "props": ["sandbag", "watchtower", "hangar", "crate", "explosive_barrel", "supply_crate"],
}


def read_gltf_document(path: Path) -> dict:
    if path.suffix.lower() == ".gltf":
        return json.loads(path.read_text(encoding="utf-8"))
    data = path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        raise ValueError(f"Invalid GLB header: {path}")
    version, total = struct.unpack_from("<II", data, 4)
    if version != 2 or total != len(data):
        raise ValueError(f"Unsupported/corrupt GLB: {path}")
    offset = 12
    while offset + 8 <= len(data):
        length, chunk_type = struct.unpack_from("<II", data, offset)
        offset += 8
        chunk = data[offset:offset + length]
        offset += length
        if chunk_type == 0x4E4F534A:
            return json.loads(chunk.decode("utf-8").rstrip(" \x00"))
    raise ValueError(f"GLB has no JSON chunk: {path}")


def inspect_model(path: Path) -> dict:
    doc = read_gltf_document(path)
    if path.suffix.lower() == ".glb":
        data = path.read_bytes()
        if data[:4] != b"glTF":
            raise ValueError(f"Invalid GLB magic: {path}")
        version, total = struct.unpack_from("<II", data, 4)
        if version != 2 or total != len(data):
            raise ValueError(f"Invalid GLB version/length: {path}")
    else:
        version = 2
    return {
        "file": str(path.relative_to(ROOT)),
        "bytes": path.stat().st_size,
        "container_version": version,
        "accessor_bounds": [
            {"min": a["min"], "max": a["max"]}
            for a in doc.get("accessors", [])
            if "min" in a and "max" in a
        ],
        "nodes": [n.get("name", "") for n in doc.get("nodes", [])],
        "animations": [a.get("name", "") for a in doc.get("animations", [])],
    }


def copy_gltf_dependencies(source: Path, destination: Path) -> None:
    doc = read_gltf_document(source)
    for section in ("buffers", "images"):
        for entry in doc.get(section, []):
            uri = entry.get("uri", "")
            if not uri or uri.startswith("data:"):
                continue
            source_sidecar = (source.parent / unquote(uri)).resolve()
            if not source_sidecar.is_file():
                raise FileNotFoundError(f"Missing glTF dependency: {uri}")
            target_name = source_sidecar.name
            shutil.copy2(source_sidecar, destination.parent / target_name)
            entry["uri"] = target_name
    destination.write_text(json.dumps(doc, indent=2), encoding="utf-8")


def find_candidate(models: list[Path], hints: list[str]) -> Path | None:
    ranked: list[tuple[int, Path]] = []
    for model in models:
        stem = model.stem.lower().replace("_", "-").replace(" ", "-")
        for hint in hints:
            key = hint.lower().replace("_", "-")
            if stem == key:
                ranked.append((100 + len(key), model))
            elif key in stem:
                ranked.append((50 + len(key), model))
    ranked.sort(key=lambda item: item[0], reverse=True)
    return ranked[0][1] if ranked else None


def safe_extract(zip_file: zipfile.ZipFile, destination: Path) -> None:
    root = destination.resolve()
    for member in zip_file.infolist():
        target = (destination / member.filename).resolve()
        if target != root and root not in target.parents:
            raise RuntimeError(f"Unsafe ZIP path: {member.filename}")
    zip_file.extractall(destination)


def main() -> None:
    report: dict[str, dict] = {
        category + "/" + slot: {"status": "fallback", "reason": "No verified matching model downloaded"}
        for category, slots in ALL_SLOTS.items()
        for slot in slots
    }
    with tempfile.TemporaryDirectory(prefix="last_defender_assets_") as temp:
        temp_root = Path(temp)
        for pack_index, pack in enumerate(PACKS):
            archive = temp_root / f"pack_{pack_index}.zip"
            try:
                request = urllib.request.Request(
                    pack["url"],
                    headers={"User-Agent": "TheLastDefenderAssetFetcher/1.0"},
                )
                with urllib.request.urlopen(request, timeout=90) as response, archive.open("wb") as output:
                    shutil.copyfileobj(response, output)
                with zipfile.ZipFile(archive) as zf:
                    bad_member = zf.testzip()
                    if bad_member:
                        raise RuntimeError(f"ZIP integrity error: {bad_member}")
                    extracted = temp_root / f"pack_{pack_index}"
                    extracted.mkdir(parents=True, exist_ok=True)
                    safe_extract(zf, extracted)
                models = sorted(
                    p for p in extracted.rglob("*")
                    if p.is_file() and p.suffix.lower() in (".glb", ".gltf")
                )
                for category, slot_map in pack["slots"].items():
                    for slot, hints in slot_map.items():
                        key = f"{category}/{slot}"
                        destination_dir = MODEL_ROOT / category
                        destination_dir.mkdir(parents=True, exist_ok=True)
                        if any((destination_dir / f"{slot}{ext}").exists() for ext in (".glb", ".gltf")):
                            continue
                        candidate = find_candidate(models, hints)
                        if candidate is None:
                            continue
                        destination = destination_dir / f"{slot}{candidate.suffix.lower()}"
                        if candidate.suffix.lower() == ".gltf":
                            copy_gltf_dependencies(candidate, destination)
                        else:
                            shutil.copy2(candidate, destination)
                        inspection = inspect_model(destination)
                        report[key] = {
                            "status": "downloaded",
                            "source_pack": pack["name"],
                            "source_page": pack["page"],
                            "license": pack["license"],
                            "inspection": inspection,
                        }
            except Exception as exc:
                print(f"[WARN] {pack['name']}: {exc}")
                for category, slot_map in pack["slots"].items():
                    for slot in slot_map:
                        key = f"{category}/{slot}"
                        if report[key]["status"] == "fallback":
                            report[key]["reason"] = f"Download/inspection failed: {exc}"

    REPORT_PATH.parent.mkdir(parents=True, exist_ok=True)
    REPORT_PATH.write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report, indent=2))
    print("\nUnresolved slots keep their procedural fallbacks. ZIP files are temporary and are removed automatically.")


if __name__ == "__main__":
    main()
