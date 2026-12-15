#!/usr/bin/env python3
"""Скачивает бесплатные ассеты из assets/manifest.json в assets/external/.

Источник — Poly Haven (лицензия CC0). Уже скачанные файлы с верной MD5 пропускаются,
поэтому скрипт можно запускать сколько угодно раз.

    python3 tools/fetch_assets.py          # скачать всё из манифеста
    python3 tools/fetch_assets.py --check  # только проверить, всё ли на месте
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "assets" / "manifest.json"
OUT = ROOT / "assets" / "external"
API = "https://api.polyhaven.com"
UA = {"User-Agent": "arximag-asset-fetcher/1.0"}

# Карты текстур, нужные для PBR-материала в Godot:
# цвет, нормали (OpenGL), AO+шероховатость+металл в одной текстуре, высота.
TEXTURE_MAPS = {"Diffuse": "diff", "nor_gl": "nor_gl", "arm": "arm", "Displacement": "disp"}


def get_json(url: str) -> dict:
    for attempt in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
                return json.load(r)
        except Exception as e:  # noqa: BLE001
            if attempt == 3:
                raise
            print(f"  повтор ({e})")
            time.sleep(2 ** attempt)
    raise RuntimeError("unreachable")


def md5(path: Path) -> str:
    h = hashlib.md5()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def fetch(url: str, dest: Path, expected_md5: str | None, check_only: bool) -> bool:
    if dest.exists() and (expected_md5 is None or md5(dest) == expected_md5):
        return True
    if check_only:
        print(f"  нет файла: {dest.relative_to(ROOT)}")
        return False
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp = dest.with_suffix(dest.suffix + ".part")
    for attempt in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=300) as r, tmp.open("wb") as f:
                while chunk := r.read(1 << 20):
                    f.write(chunk)
            if expected_md5 and md5(tmp) != expected_md5:
                raise IOError("MD5 не совпадает")
            tmp.replace(dest)
            print(f"  ✓ {dest.relative_to(ROOT)}")
            return True
        except Exception as e:  # noqa: BLE001
            if attempt == 3:
                raise
            print(f"  повтор {dest.name} ({e})")
            time.sleep(2 ** attempt)
    return False


def texture(entry: dict, check: bool) -> bool:
    tid, res = entry["id"], entry.get("res", "2k")
    files = get_json(f"{API}/files/{tid}")
    ok = True
    for key, short in TEXTURE_MAPS.items():
        if key not in files:
            continue
        f = files[key][res]["jpg" if key != "Displacement" else "png"]
        ext = "jpg" if key != "Displacement" else "png"
        ok &= fetch(f["url"], OUT / "textures" / tid / f"{tid}_{short}_{res}.{ext}", f["md5"], check)
    return ok


def hdri(entry: dict, check: bool) -> bool:
    hid, res = entry["id"], entry.get("res", "2k")
    f = get_json(f"{API}/files/{hid}")["hdri"][res]["hdr"]
    return fetch(f["url"], OUT / "hdris" / f"{hid}_{res}.hdr", f["md5"], check)


def model(entry: dict, check: bool) -> bool:
    mid, res = entry["id"], entry.get("res", "2k")
    g = get_json(f"{API}/files/{mid}")["gltf"][res]["gltf"]
    base = OUT / "models" / mid
    ok = fetch(g["url"], base / Path(g["url"]).name, g["md5"], check)
    for rel, inc in g.get("include", {}).items():
        ok &= fetch(inc["url"], base / rel, inc["md5"], check)
    return ok


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="только проверить наличие")
    args = ap.parse_args()
    ph = json.loads(MANIFEST.read_text(encoding="utf-8"))["polyhaven"]
    ok = True
    for kind, fn in (("textures", texture), ("hdris", hdri), ("models", model)):
        for entry in ph.get(kind, []):
            print(f"{kind}: {entry['id']}")
            ok &= fn(entry, args.check)
    print("Готово." if ok else "Не хватает файлов.")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
