#!/usr/bin/env python3
"""Extract spotless transparent RGBA pixel-art Character Select portraits from chroma-keyed Nanobanana renders.
Normalizes both Youmu and Reimu to the exact same canvas size & bottom baseline so switching
characters on the Character Select stage never jumps in height or scale.
"""
from __future__ import annotations

from pathlib import Path
import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
REF_DIR = ROOT / "artifacts" / "_ref"
OUT_DIR = ROOT / "assets" / "portraits"
OUT_DIR.mkdir(parents=True, exist_ok=True)


def extract_foreground(src_path: Path, chroma_tol: float = 42.0, fringe_tol: float = 72.0) -> Image.Image:
    im = Image.open(src_path).convert("RGBA")
    arr = np.array(im, dtype=np.uint8)
    rgb = arr[:, :, :3].astype(np.float32)
    h, w = rgb.shape[:2]

    patches = np.concatenate([
        rgb[:16, :16].reshape(-1, 3),
        rgb[:16, -16:].reshape(-1, 3),
        rgb[-16:, :16].reshape(-1, 3),
        rgb[-16:, -16:].reshape(-1, 3),
    ], axis=0)
    bg_rgb = np.median(patches, axis=0)

    dist = np.linalg.norm(rgb - bg_rgb[None, None, :], axis=2)
    bg_mask = (dist < chroma_tol).astype(np.uint8)

    kernel3 = np.ones((3, 3), np.uint8)
    dilated_bg = cv2.dilate(bg_mask, kernel3, iterations=1)
    fringe = (dilated_bg == 1) & (bg_mask == 0) & (dist < fringe_tol)
    bg_mask[fringe] = 1

    fg_mask = (1 - bg_mask).astype(np.uint8)

    # Keep main character + intentional floating elements (Myon, Yin-Yang orb, fluttering talismans >= 25px)
    num_labels, labels, stats, _ = cv2.connectedComponentsWithStats(fg_mask, connectivity=8)
    clean_fg = np.zeros_like(fg_mask)
    for lbl in range(1, num_labels):
        if int(stats[lbl, cv2.CC_STAT_AREA]) >= 25:
            clean_fg[labels == lbl] = 1

    # Neutralize any 1px chroma spill on outer boundary pixels (skip warm bright glows like Yin-Yang orb)
    eroded_fg = cv2.erode(clean_fg, kernel3, iterations=1)
    edge = (clean_fg == 1) & (eroded_fg == 0)
    is_warm_glow = (rgb[:, :, 0] > 165.0) & (rgb[:, :, 0] > rgb[:, :, 2] + 25.0)
    spill_idx = edge & (dist < 105.0) & (~is_warm_glow)
    if np.any(spill_idx):
        arr[spill_idx, 0] = (arr[spill_idx, 0].astype(np.float32) * 0.45 + 34.0 * 0.55).astype(np.uint8)
        arr[spill_idx, 1] = (arr[spill_idx, 1].astype(np.float32) * 0.45 + 24.0 * 0.55).astype(np.uint8)
        arr[spill_idx, 2] = (arr[spill_idx, 2].astype(np.float32) * 0.45 + 28.0 * 0.55).astype(np.uint8)

    arr[:, :, 3] = (clean_fg * 255).astype(np.uint8)

    ys, xs = np.where(clean_fg > 0)
    if ys.size == 0:
        raise RuntimeError(f"Empty foreground after cutout: {src_path}")
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    print(f"[CUT] {src_path.name} -> tight {x1 - x0}x{y1 - y0} (bg={bg_rgb.astype(int).tolist()})")
    return Image.fromarray(arr[y0:y1, x0:x1])


def normalize_and_save(sprites: dict[str, Image.Image], pad_x: int = 24, pad_top: int = 20, pad_bottom: int = 18) -> None:
    max_w = max(im.width for im in sprites.values())
    max_h = max(im.height for im in sprites.values())
    canvas_w = max_w + pad_x * 2
    canvas_h = max_h + pad_top + pad_bottom

    for out_name, im in sprites.items():
        canvas = Image.new("RGBA", (canvas_w, canvas_h), (0, 0, 0, 0))
        x = (canvas_w - im.width) // 2
        y = canvas_h - pad_bottom - im.height  # exact shared feet baseline
        canvas.alpha_composite(im, (x, y))
        out_path = OUT_DIR / out_name
        canvas.save(out_path, optimize=True)
        print(f"[OK] Saved normalized {out_path.relative_to(ROOT)} ({canvas_w}x{canvas_h}, baseline_y={canvas_h - pad_bottom})")


if __name__ == "__main__":
    youmu_fg = extract_foreground(REF_DIR / "youmu_pixel_raw.png")
    reimu_fg = extract_foreground(REF_DIR / "reimu_shrine_raw.png")
    normalize_and_save({
        "youmu_select.png": youmu_fg,
        "reimu_select.png": reimu_fg,
    })
