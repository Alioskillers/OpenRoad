#!/usr/bin/env python3
"""Download every third-party asset OpenRoad uses. Safe to re-run.

Run from anywhere: python3 -I tools/fetch_assets.py
Sources and licences are listed in assets/LICENSES.md.
"""
import io
import json
import re
import shutil
import urllib.parse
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
    "Sofa_01", "GothicBed_01", "Television_01", "CoffeeTable_01", "potted_plant_01",
    "CashRegister_01",
    "metal_office_desk", "metal_tool_chest", "old_tyre",
]
POLYHAVEN_HDRI = "qwantani_afternoon_puresky"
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
    fetch(url, THIRD_PARTY / "sky" / f"{name}.hdr")


def city_kit() -> None:
    """Quaternius Downtown City MegaKit (free Standard edition) from itch.io."""
    archive = DOWNLOADS / "downtown_city_megakit.zip"
    if not archive.exists():
        itch_download("https://quaternius.itch.io/downtown-city-megakit", "Standard", archive)
    out = THIRD_PARTY / "city"
    out.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as z:
        for member in z.namelist():
            name = member.rsplit("/", 1)[-1]
            is_gltf_folder = "gltf" in member.lower().rsplit("/", 1)[0]
            if name.startswith("License") or (is_gltf_folder and name.endswith((".gltf", ".bin", ".png", ".jpg"))):
                (out / name).write_bytes(z.read(member))


def nature_kit() -> None:
    """Quaternius Stylized Nature MegaKit (free Standard edition): trees, bushes, flowers."""
    archive = DOWNLOADS / "stylized_nature_megakit.zip"
    if not archive.exists():
        itch_download("https://quaternius.itch.io/stylized-nature-megakit", "Standard", archive)
    out = THIRD_PARTY / "nature"
    out.mkdir(parents=True, exist_ok=True)
    wanted = ("CommonTree_", "Bush_Common", "Flower_3_Group", "Flower_4_Group")
    with zipfile.ZipFile(archive) as z:
        models = {m.rsplit("/", 1)[-1]: m for m in z.namelist()
                  if "gltf" in m.lower().rsplit("/", 1)[0] and not m.endswith("/")}
        for name, member in models.items():
            if name.startswith(wanted) and name.endswith((".gltf", ".bin")):
                (out / name).write_bytes(z.read(member))
                if name.endswith(".gltf"):
                    for image in json.loads(z.read(member)).get("images", []):
                        uri = urllib.parse.unquote(image["uri"])
                        (out / uri).write_bytes(z.read(models[uri]))


def itch_download(page_url: str, wanted: str, dest: Path) -> None:
    """The same steps as clicking "No thanks, just take me to the downloads"."""
    opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor())
    opener.addheaders = list(AGENT.items())

    def post(url: str, csrf: str) -> dict:
        data = urllib.parse.urlencode({"csrf_token": csrf}).encode()
        return json.load(opener.open(url, data, timeout=60))

    page = opener.open(page_url, timeout=60).read().decode()
    csrf = re.search(r'csrf_token" value="([^"]+)"', page).group(1)
    listing = opener.open(post(f"{page_url}/download_url", csrf)["url"], timeout=60).read().decode()
    uploads = zip(re.findall(r'data-upload_id="(\d+)"', listing), re.findall(r'title="([^"]+\.zip)"', listing))
    upload = next(i for i, name in uploads if wanted in name)
    url = post(f"{page_url}/file/{upload}?source=view_game&as_props=1", csrf)["url"]
    partial = dest.with_name(dest.name + ".part")
    with opener.open(url, timeout=900) as src, open(partial, "wb") as out:
        shutil.copyfileobj(src, out)
    partial.rename(dest)


def main() -> None:
    DOWNLOADS.mkdir(parents=True, exist_ok=True)
    (DOWNLOADS / ".gdignore").touch()
    for name in AMBIENTCG:
        ambientcg(name)
    for name in POLYHAVEN_MODELS:
        polyhaven_model(name)
    polyhaven_hdri(POLYHAVEN_HDRI)
    city_kit()
    nature_kit()
    for filename, url in ARCHIVES.items():
        fetch(url, DOWNLOADS / filename)
    print("assets ready")


if __name__ == "__main__":
    main()
