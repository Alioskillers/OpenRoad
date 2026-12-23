"""Downloads the car models listed in data/cars.json from Sketchfab.

Sketchfab only hands out downloads to a logged-in account, so this needs your
API token (sketchfab.com > Settings > Password & API). Put it in .env (never
committed) as API_TOKEN=..., or in the SKETCHFAB_TOKEN environment variable.
The token is only ever sent to api.sketchfab.com.

    python3 -I tools/fetch_cars.py
"""
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ENV_FILE = ROOT / ".env"
OUT = ROOT / "assets" / "incoming" / "cars"
API = "https://api.sketchfab.com/v3/models/"
ALLOWED = ("CC Attribution", "CC0 Public Domain")


def token() -> str:
    value = os.environ.get("SKETCHFAB_TOKEN", "")
    if not value and ENV_FILE.exists():
        for line in ENV_FILE.read_text().splitlines():
            name, _, rest = line.partition("=")
            if name.strip() in ("API_TOKEN", "SKETCHFAB_TOKEN"):
                value = rest.strip().strip("\"'")
    value = value.strip()
    if not value:
        sys.exit(f"No Sketchfab token. Add API_TOKEN=... to {ENV_FILE} and run this again.")
    return value


def read_json(url: str, key: str = "") -> dict:
    request = urllib.request.Request(url, headers={"Authorization": f"Token {key}"} if key else {})
    with urllib.request.urlopen(request, timeout=60) as response:
        return json.load(response)


def save(url: str, target: Path) -> None:
    """The download link is pre-signed, so it is fetched without the token."""
    if not url.startswith("https://"):
        raise ValueError("download link is not https")
    part = target.with_suffix(".part")
    with urllib.request.urlopen(url, timeout=120) as response, part.open("wb") as out:
        while chunk := response.read(1 << 20):
            out.write(chunk)
    part.rename(target)


def main() -> None:
    key = token()
    cars = json.loads((ROOT / "data" / "cars.json").read_text())
    OUT.mkdir(parents=True, exist_ok=True)
    failed = []
    for name, car in cars.items():
        if any((OUT / f"{name}{end}").exists() for end in (".glb", ".zip")):
            print(f"have    {name}")
            continue
        try:
            licence = read_json(API + car["uid"])["license"]["label"]
            if licence not in ALLOWED:
                raise ValueError(f"licence is now '{licence}'")
            links = read_json(API + car["uid"] + "/download", key)
            kind = "glb" if "glb" in links else "gltf"
            save(links[kind]["url"], OUT / f"{name}{'.glb' if kind == 'glb' else '.zip'}")
            print(f"fetched {name}  ({links[kind].get('size', 0) / 1e6:.0f} MB)")
        except urllib.error.HTTPError as error:
            if error.code == 401:
                sys.exit("Sketchfab rejected the token. Copy it again from Settings > Password & API.")
            if error.code == 429:
                sys.exit("Sketchfab's download limit was reached. Run this again later; it will carry on.")
            failed.append(f"{name}: HTTP {error.code}")
        except (OSError, ValueError, KeyError) as error:
            failed.append(f"{name}: {error}")
    print(f"{len(cars) - len(failed)} of {len(cars)} cars in {OUT}")
    if failed:
        sys.exit("Failed:\n  " + "\n  ".join(failed))


if __name__ == "__main__":
    main()
