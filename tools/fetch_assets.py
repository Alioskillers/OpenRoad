#!/usr/bin/env python3
"""Download every third-party asset OpenRoad uses. Safe to re-run.

Run from anywhere: python3 -I tools/fetch_assets.py
Sources and licences are listed in assets/LICENSES.md.
"""
import io
import json
import shutil
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOWNLOADS = ROOT / "assets" / "downloads"  # raw archives, not in git or Godot
THIRD_PARTY = ROOT / "assets" / "third_party"  # imported by Godot

AGENT = {"User-Agent": "OpenRoad-asset-fetch"}

AMBIENTCG = ["Asphalt026C", "PavingStones128", "Concrete034", "Bricks090", "PaintedPlaster017"]
AMBIENTCG_MAPS = ("Color", "NormalGL", "Roughness", "AmbientOcclusion")
POLYHAVEN_MODELS = [
    "fire_hydrant", "concrete_road_barrier", "metal_trash_can", "street_lamp_01",
    "wooden_crate_01", "Barrel_01", "painted_wooden_bench", "planter_box_01",
]
POLYHAVEN_HDRI = "kloofendal_48d_partly_cloudy_puresky"
ARCHIVES = {
    "makehuman_system_assets_cc0.zip":
        "https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip",
    "universal_animation_library.zip":
        "https://opengameart.org/sites/default/files/universal_animation_librarystandard.zip",
}


def fetch(url: str, dest: Path) -> Path:
    if dest.exists() and dest.stat().st_size > 0:
        return dest
    dest.parent.mkdir(parents=True, exist_ok=True)
    partial = dest.with_name(dest.name + ".part")
    print(f"get {url}")
    with urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=600) as src:
        with open(partial, "wb") as out:
            shutil.copyfileobj(src, out)
    partial.rename(dest)
    return dest


def fetch_json(url: str) -> dict:
    with urllib.request.urlopen(urllib.request.Request(url, headers=AGENT), timeout=60) as src:
        return json.load(src)


def ambientcg(name: str) -> None:
    archive = fetch(f"https://ambientcg.com/get?file={name}_2K-JPG.zip", DOWNLOADS / f"{name}.zip")
    out = THIRD_PARTY / "materials" / name
    out.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as z:
        for member in z.namelist():
            for kind in AMBIENTCG_MAPS:
                if member.endswith(f"_{kind}.jpg"):
                    (out / f"{kind}.jpg").write_bytes(z.read(member))


def polyhaven_model(name: str) -> None:
    entry = fetch_json(f"https://api.polyhaven.com/files/{name}")["gltf"]["1k"]["gltf"]
    out = THIRD_PARTY / "props" / name
    fetch(entry["url"], out / f"{name}.gltf")
    for relative, info in entry["include"].items():
        target = (out / relative).resolve()
        if out.resolve() not in target.parents:
            raise ValueError(f"unsafe path in {name}: {relative}")
        fetch(info["url"], target)


def polyhaven_hdri(name: str) -> None:
    url = fetch_json(f"https://api.polyhaven.com/files/{name}")["hdri"]["2k"]["hdr"]["url"]
    fetch(url, THIRD_PARTY / "sky" / "day.hdr")


def main() -> None:
    DOWNLOADS.mkdir(parents=True, exist_ok=True)
    (DOWNLOADS / ".gdignore").touch()
    for name in AMBIENTCG:
        ambientcg(name)
    for name in POLYHAVEN_MODELS:
        polyhaven_model(name)
    polyhaven_hdri(POLYHAVEN_HDRI)
    for filename, url in ARCHIVES.items():
        fetch(url, DOWNLOADS / filename)
    print("assets ready")


if __name__ == "__main__":
    main()
