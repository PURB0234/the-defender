#!/usr/bin/env python3
"""Fetch optional Kenney CC0 GLB assets and inspect actual GLB metadata.

Run from repository root: python tools/download_assets.py
Network access is required. Unresolved slots keep their procedural fallbacks.
"""
from __future__ import annotations
import json, struct, urllib.request, zipfile, tempfile, shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODEL_ROOT = ROOT / "assets" / "models"
PACKS = [{
    "name": "Kenney Blaster Kit",
    "url": "https://kenney.nl/media/pages/assets/blaster-kit/261d80a716-1753959510/kenney_blaster-kit_2.1.zip",
    "category": "weapons",
    "license": "CC0-1.0",
    "page": "https://kenney.nl/assets/blaster-kit",
    "map": {
        "lmg": ["rifle", "blaster", "gun"], "minigun": ["minigun"],
        "cannon": ["cannon"], "bazooka": ["rocket", "launcher"],
        "missile": ["missile"], "mortar": ["mortar"], "pda": ["pda", "tablet"]
    }
}]

def inspect_glb(path: Path) -> dict:
    data = path.read_bytes()
    if len(data) < 20 or data[:4] != b"glTF":
        raise ValueError(f"Invalid GLB header: {path}")
    version, total = struct.unpack_from("<II", data, 4)
    if version != 2 or total != len(data):
        raise ValueError(f"Unsupported/corrupt GLB: {path}")
    offset, document = 12, {}
    while offset + 8 <= len(data):
        length, chunk_type = struct.unpack_from("<II", data, offset)
        offset += 8
        chunk = data[offset:offset + length]
        offset += length
        if chunk_type == 0x4E4F534A:
            document = json.loads(chunk.decode("utf-8"))
            break
    bounds = [a for a in document.get("accessors", []) if "min" in a and "max" in a]
    return {"file": str(path.relative_to(ROOT)), "bytes": len(data), "version": version,
            "accessor_bounds": [{"min": a["min"], "max": a["max"]} for a in bounds],
            "nodes": [n.get("name", "") for n in document.get("nodes", [])],
            "animations": [a.get("name", "") for a in document.get("animations", [])]}

def main() -> None:
    report = []
    with tempfile.TemporaryDirectory(prefix="last_defender_assets_") as temp:
        temp_dir = Path(temp)
        for pack in PACKS:
            archive = temp_dir / "pack.zip"
            request = urllib.request.Request(pack["url"], headers={"User-Agent": "TheLastDefenderAssetFetcher/1.0"})
            with urllib.request.urlopen(request, timeout=90) as response, archive.open("wb") as output:
                shutil.copyfileobj(response, output)
            with zipfile.ZipFile(archive) as zf:
                bad = zf.testzip()
                if bad:
                    raise RuntimeError(f"ZIP integrity error: {bad}")
                extracted = temp_dir / "extracted"
                zf.extractall(extracted)
                model_files = [extracted / n for n in zf.namelist() if n.lower().endswith(".glb")]
                for target, hints in pack["map"].items():
                    destination = MODEL_ROOT / pack["category"] / f"{target}.glb"
                    if destination.exists():
                        continue
                    candidates = [p for p in model_files if any(h in p.stem.lower() for h in hints)]
                    if candidates:
                        destination.parent.mkdir(parents=True, exist_ok=True)
                        shutil.copy2(candidates[0], destination)
                        report.append({"slot": f"{pack['category']}/{target}", "status": "downloaded",
                                       "source": pack["page"], "license": pack["license"],
                                       "inspection": inspect_glb(destination)})
    (ROOT / "tools" / "asset_inspection.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report, indent=2))
    print("No match means the procedural fallback remains active.")

if __name__ == "__main__":
    main()
