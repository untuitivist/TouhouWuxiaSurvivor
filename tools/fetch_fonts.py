#!/usr/bin/env python3
"""Download OFL-1.1 open-source Chinese calligraphy title font + pixel body font into assets/fonts/."""
from __future__ import annotations

import io
import re
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FONTS_DIR = ROOT / "assets" / "fonts"
FONTS_DIR.mkdir(parents=True, exist_ok=True)


def download(url: str) -> bytes:
    req = urllib.request.Request(url, headers={"User-Agent": "touhou-wuxia-survivor-font-fetcher"})
    with urllib.request.urlopen(req, timeout=60) as resp:
        return resp.read()


def fetch_mashanzheng() -> None:
    out = FONTS_DIR / "MaShanZheng-Regular.ttf"
    if out.exists() and out.stat().st_size > 1_000_000:
        print(f"[SKIP] {out.name} already exists ({out.stat().st_size} bytes)")
        return
    url = "https://github.com/google/fonts/raw/main/ofl/mashanzheng/MaShanZheng-Regular.ttf"
    print(f"[DL] {url}")
    data = download(url)
    out.write_bytes(data)
    print(f"[OK] Saved {out.name} ({len(data)} bytes)")


def fetch_fusion_pixel() -> None:
    out = FONTS_DIR / "fusion-pixel-12px-proportional-zh_hans.ttf"
    if out.exists() and out.stat().st_size > 500_000:
        print(f"[SKIP] {out.name} already exists ({out.stat().st_size} bytes)")
        return
    # Resolve latest release tag via HTML redirect (avoids GitHub REST API rate limits)
    req = urllib.request.Request(
        "https://github.com/TakWolf/fusion-pixel-font/releases/latest",
        headers={"User-Agent": "touhou-wuxia-survivor-font-fetcher"},
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        final_url = resp.geturl()
    m = re.search(r"/tag/([^/?#]+)", final_url)
    if not m:
        raise RuntimeError(f"Could not resolve latest fusion-pixel tag from {final_url}")
    tag = m.group(1)
    assets_page = f"https://github.com/TakWolf/fusion-pixel-font/releases/expanded_assets/{tag}"
    html = download(assets_page).decode("utf-8", errors="ignore")
    href_m = re.search(r'href="([^"]*12px-proportional-ttf[^"]*\.zip)"', html)
    if not href_m:
        raise RuntimeError(f"Could not find 12px-proportional-ttf zip in {assets_page}")
    href = href_m.group(1)
    zip_url = href if href.startswith("http") else f"https://github.com{href}"
    print(f"[DL] {zip_url}")
    zbytes = download(zip_url)
    with zipfile.ZipFile(io.BytesIO(zbytes)) as zf:
        picked = None
        for name in zf.namelist():
            if name.endswith("zh_hans.ttf"):
                picked = name
                break
        if not picked:
            raise RuntimeError(f"zh_hans.ttf not found in zip: {zf.namelist()}")
        out.write_bytes(zf.read(picked))
        # Also save OFL license notice
        for name in zf.namelist():
            if "OFL" in name.upper() or "LICENSE" in name.upper():
                (FONTS_DIR / "LICENSE-fusion-pixel.txt").write_bytes(zf.read(name))
                break
    print(f"[OK] Saved {out.name} ({out.stat().st_size} bytes)")


def fetch_chill_bitmap_16() -> None:
    out = FONTS_DIR / "ChillBitmap_16px.ttf"
    if out.exists() and out.stat().st_size > 500_000:
        print(f"[SKIP] {out.name} already exists ({out.stat().st_size} bytes)")
        return
    req = urllib.request.Request(
        "https://github.com/Warren2060/ChillBitmap/releases/latest",
        headers={"User-Agent": "touhou-wuxia-survivor-font-fetcher"},
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        final_url = resp.geturl()
    m = re.search(r"/tag/([^/?#]+)", final_url)
    if not m:
        raise RuntimeError(f"Could not resolve ChillBitmap tag from {final_url}")
    tag = m.group(1)
    assets_page = f"https://github.com/Warren2060/ChillBitmap/releases/expanded_assets/{tag}"
    html = download(assets_page).decode("utf-8", errors="ignore")
    hrefs = re.findall(r'href="([^"]*releases/download[^"]*)"', html)
    picked_url = ""
    for h in hrefs:
        if "16px" in h.lower() and (h.lower().endswith(".ttf") or h.lower().endswith(".zip")):
            picked_url = h if h.startswith("http") else f"https://github.com{h}"
            break
    if not picked_url:
        for h in hrefs:
            if h.lower().endswith(".zip") or h.lower().endswith(".ttf"):
                picked_url = h if h.startswith("http") else f"https://github.com{h}"
                break
    if not picked_url:
        raise RuntimeError(f"No ChillBitmap download asset found in {assets_page}: {hrefs}")
    print(f"[DL] {picked_url}")
    raw = download(picked_url)
    if picked_url.lower().endswith(".ttf"):
        out.write_bytes(raw)
    else:
        with zipfile.ZipFile(io.BytesIO(raw)) as zf:
            ttf_name = None
            for name in zf.namelist():
                if name.lower().endswith(".ttf") and "16" in name:
                    ttf_name = name
                    break
            if not ttf_name:
                for name in zf.namelist():
                    if name.lower().endswith(".ttf"):
                        ttf_name = name
                        break
            if not ttf_name:
                raise RuntimeError(f"No .ttf inside {picked_url}: {zf.namelist()}")
            out.write_bytes(zf.read(ttf_name))
    print(f"[OK] Saved {out.name} ({out.stat().st_size} bytes)")


if __name__ == "__main__":
    fetch_mashanzheng()
    fetch_fusion_pixel()
    fetch_chill_bitmap_16()
