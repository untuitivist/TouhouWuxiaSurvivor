#!/usr/bin/env python3
"""Extract spotless transparent RGBA pixel-art Character Select portraits from chroma-keyed Nanobanana renders.
Removes both outer background and enclosed chroma pockets (between arms/sleeves/legs),
definges 1px boundary chroma spill, removes tiny stray specks, and trims cleanly.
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


def cutout_chroma_pixel_art(src_path: Path, dst_path: Path, chroma_tol: float = 42.0, fringe_tol: float = 72.0) -> None:
    im = Image.open(src_path).convert("RGBA")
    arr = np.array(im, dtype=np.uint8)
    rgb = arr[:, :, :3].astype(np.float32)
    h, w = rgb.shape[:2]

    # Estimate exact background RGB from median of 4 corner patches (16x16)
    patches = np.concatenate([
        rgb[:16, :16].reshape(-1, 3),
        rgb[:16, -16:].reshape(-1, 3),
        rgb[-16:, :16].reshape(-1, 3),
        rgb[-16:, -16:].reshape(-1, 3),
    ], axis=0)
    bg_rgb = np.median(patches, axis=0)

    # Euclidean RGB distance from chroma background
    dist = np.linalg.norm(rgb - bg_rgb[None, None, :], axis=2)

    # Initial background mask: pixels close to exact chroma color (clears outer AND enclosed gaps!)
    bg_mask = (dist < chroma_tol).astype(np.uint8)

    # Expand 1px into anti-aliased fringe where pixel is still strongly chroma-tinted
    kernel3 = np.ones((3, 3), np.uint8)
    dilated_bg = cv2.dilate(bg_mask, kernel3, iterations=1)
    fringe = (dilated_bg == 1) & (bg_mask == 0) & (dist < fringe_tol)
    bg_mask[fringe] = 1

    fg_mask = (1 - bg_mask).astype(np.uint8)

    # Remove tiny disconnected orphan specks (< 25 px) while keeping main body + Myon + Yin-Yang orb
    num_labels, labels, stats, _ = cv2.connectedComponentsWithStats(fg_mask, connectivity=8)
    clean_fg = np.zeros_like(fg_mask)
    for lbl in range(1, num_labels):
        area = int(stats[lbl, cv2.CC_STAT_AREA])
        if area >= 25:
            clean_fg[labels == lbl] = 1

    # Subtle 1px chroma-spill neutralization on remaining outer edge pixels touching transparent bg
    eroded_fg = cv2.erode(clean_fg, kernel3, iterations=1)
    edge = (clean_fg == 1) & (eroded_fg == 0)
    # If an edge pixel is bright and still leans toward bg_rgb, gently darken it toward warm dark pixel outline
    edge_dist = dist[edge]
    spill_idx = edge.copy()
    spill_idx[edge] = edge_dist < 105.0
    if np.any(spill_idx):
        # Pull spilled fringe pixels cleanly toward deep dark outline color (34, 24, 28)
        arr[spill_idx, 0] = (arr[spill_idx, 0].astype(np.float32) * 0.45 + 34.0 * 0.55).astype(np.uint8)
        arr[spill_idx, 1] = (arr[spill_idx, 1].astype(np.float32) * 0.45 + 24.0 * 0.55).astype(np.uint8)
        arr[spill_idx, 2] = (arr[spill_idx, 2].astype(np.float32) * 0.45 + 28.0 * 0.55).astype(np.uint8)

    arr[:, :, 3] = (clean_fg * 255).astype(np.uint8)

    # Trim to tight non-transparent bounding box with 8px transparent breathing margin
    ys, xs = np.where(clean_fg > 0)
    if ys.size == 0:
        raise RuntimeError(f"Empty foreground after cutout: {src_path}")
    y0, y1 = max(0, int(ys.min()) - 8), min(h, int(ys.max()) + 9)
    x0, x1 = max(0, int(xs.min()) - 8), min(w, int(xs.max()) + 9)
    cropped = Image.fromarray(arr[y0:y1, x0:x1], mode="RGBA")
    cropped.save(dst_path, optimize=True)
    print(f"[OK] Cutout {dst_path.relative_to(ROOT)} ({cropped.width}x{cropped.height}, bg={bg_rgb.astype(int).tolist()})")


if __name__ == "__main__":
    cutout_chroma_pixel_art(REF_DIR / "youmu_pixel_raw.png", OUT_DIR / "youmu_select.png")
    cutout_chroma_pixel_art(REF_DIR / "reimu_pixel_raw.png", OUT_DIR / "reimu_select.png")
