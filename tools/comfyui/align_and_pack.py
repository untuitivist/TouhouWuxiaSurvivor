#!/usr/bin/env python3
"""Deterministic All-Pixel alignment, quantization, seamless-tile verification, and composite board tool.

Turns raw ComfyUI pixel renders into true grid-locked, baseline-aligned Godot 2D pixel assets:
  - sprite: chroma cutout -> true native pixel grid downsample (e.g. 64x64 / 96x96) -> crisp 1px dark outline -> baseline align
  - tile:   seamless wrap-blend -> true native pixel grid (64x64) -> low-contrast dark-indigo value clamp for bullet readability
  - board:  renders a live 2x-scaled verification stage pasting sprites/props onto the tiled ground so visual cohesion is verified at a glance.
"""
from __future__ import annotations

import argparse
from pathlib import Path
import cv2
import numpy as np
from PIL import Image, ImageDraw


def _chroma_cutout(im: Image.Image, chroma_tol: float = 48.0, fringe_tol: float = 82.0) -> Image.Image:
    arr = np.array(im.convert("RGBA"), dtype=np.uint8)
    rgb = arr[:, :, :3].astype(np.float32)
    h, w = rgb.shape[:2]

    # Sample median background from 4 corner patches
    patches = np.concatenate([
        rgb[:18, :18].reshape(-1, 3),
        rgb[:18, -18:].reshape(-1, 3),
        rgb[-18:, :18].reshape(-1, 3),
        rgb[-18:, -18:].reshape(-1, 3),
    ], axis=0)
    bg_rgb = np.median(patches, axis=0)
    dist = np.linalg.norm(rgb - bg_rgb[None, None, :], axis=2)

    # Border-connected flood fill first (protects interior colors) + strong exact chroma removal
    near_bg = (dist < chroma_tol).astype(np.uint8)
    bg_mask = np.zeros((h, w), dtype=np.uint8)
    # Seed floodfill from all 4 border strips where near_bg == 1
    num_cc, labels = cv2.connectedComponents(near_bg, connectivity=4)
    border_labels = set(np.unique(labels[0, :]).tolist() + np.unique(labels[-1, :]).tolist() +
                        np.unique(labels[:, 0]).tolist() + np.unique(labels[:, -1]).tolist())
    border_labels.discard(0)
    for lbl in border_labels:
        bg_mask[labels == lbl] = 1
    # Also clear tight interior chroma pockets (e.g. between arms/legs)
    bg_mask[dist < (chroma_tol * 0.72)] = 1

    kernel3 = np.ones((3, 3), np.uint8)
    dil = cv2.dilate(bg_mask, kernel3, iterations=1)
    bg_mask[(dil == 1) & (bg_mask == 0) & (dist < fringe_tol)] = 1

    fg_mask = (1 - bg_mask).astype(np.uint8)
    # Drop tiny noise specks (< 0.04% of canvas)
    min_area = max(20, int(h * w * 0.00035))
    n_fg, fg_labels, stats, _ = cv2.connectedComponentsWithStats(fg_mask, connectivity=8)
    clean_fg = np.zeros_like(fg_mask)
    for lbl in range(1, n_fg):
        if int(stats[lbl, cv2.CC_STAT_AREA]) >= min_area:
            clean_fg[fg_labels == lbl] = 1

    arr[:, :, 3] = (clean_fg * 255).astype(np.uint8)
    ys, xs = np.where(clean_fg > 0)
    if ys.size == 0:
        raise RuntimeError("Cutout produced empty foreground; check chroma background color.")
    return Image.fromarray(arr[int(ys.min()):int(ys.max()) + 1, int(xs.min()):int(xs.max()) + 1])


def process_sprite(src: Path, dst: Path, native_size: int = 64, export_scale: int = 2,
                   outline_hex: str = "#1E161A", pad_bottom: int = 2) -> Path:
    im = Image.open(src).convert("RGBA")
    fg = _chroma_cutout(im)

    # Fit foreground cleanly into (native_size - 4) box preserving aspect ratio
    max_dim = native_size - 4
    scale = min(max_dim / float(fg.width), max_dim / float(fg.height))
    tw = max(8, int(round(fg.width * scale)))
    th = max(8, int(round(fg.height * scale)))

    # Crisp pixel-grid quantization: downsample RGB with BOX (clean color average per pixel cell),
    # alpha with hard threshold, then restore crisp 1px dark outline so every sprite shares identical outline weight.
    small_rgba = fg.resize((tw, th), Image.Resampling.BOX)
    s_arr = np.array(small_rgba, dtype=np.uint8)
    alpha_bin = (s_arr[:, :, 3] >= 120).astype(np.uint8)

    # Drop any 1px isolated alpha specks after quantization
    n_c, c_lbl, c_stats, _ = cv2.connectedComponentsWithStats(alpha_bin, connectivity=8)
    clean_a = np.zeros_like(alpha_bin)
    for lbl in range(1, n_c):
        if int(c_stats[lbl, cv2.CC_STAT_AREA]) >= 4:
            clean_a[c_lbl == lbl] = 1

    # Reduce subtle color noise via mild k-means / median-cut quantization to 28 colors (authentic 16/32-bit palette feel)
    rgb_im = Image.fromarray(s_arr[:, :, :3]).quantize(colors=28, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGB")
    q_rgb = np.array(rgb_im, dtype=np.uint8)

    # Place centered horizontally with fixed feet baseline inside native_size x native_size canvas
    canvas = np.zeros((native_size, native_size, 4), dtype=np.uint8)
    ox = (native_size - tw) // 2
    oy = max(1, native_size - pad_bottom - th)
    canvas[oy:oy + th, ox:ox + tw, :3] = q_rgb
    canvas[oy:oy + th, ox:ox + tw, 3] = clean_a * 255

    # Ensure crisp continuous 1px dark espresso outline (#1E161A) around silhouette
    a_mask = (canvas[:, :, 3] > 0).astype(np.uint8)
    cross = np.array([[0, 1, 0], [1, 1, 1], [0, 1, 0]], dtype=np.uint8)
    outline_ring = (cv2.dilate(a_mask, cross, iterations=1) == 1) & (a_mask == 0)
    or_c = tuple(int(outline_hex.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4))
    canvas[outline_ring, 0] = or_c[0]
    canvas[outline_ring, 1] = or_c[1]
    canvas[outline_ring, 2] = or_c[2]
    canvas[outline_ring, 3] = 255

    out_im = Image.fromarray(canvas)
    if export_scale > 1:
        out_im = out_im.resize((native_size * export_scale, native_size * export_scale), Image.Resampling.NEAREST)
    dst.parent.mkdir(parents=True, exist_ok=True)
    out_im.save(dst, optimize=True)
    print(f"[SPRITE] {src.name} -> {dst} (native {native_size}px, exported {out_im.width}x{out_im.height})")
    return dst


def process_seamless_tile(src: Path, dst: Path, native_size: int = 64, export_scale: int = 2) -> Path:
    im = Image.open(src).convert("RGB")
    # Downsample cleanly to native pixel tile grid first
    tile = np.array(im.resize((native_size, native_size), Image.Resampling.BOX), dtype=np.float32)

    # Offset-and-crossfade mirror seam removal (guarantees 100% seamless tiling on all 4 edges!)
    rolled = np.roll(np.roll(tile, native_size // 2, axis=0), native_size // 2, axis=1)
    yy, xx = np.mgrid[0:native_size, 0:native_size]
    # Smooth diamond weight: 1 near center of tile, 0 near seams
    wx = 1.0 - np.abs((xx / float(native_size - 1)) * 2.0 - 1.0)
    wy = 1.0 - np.abs((yy / float(native_size - 1)) * 2.0 - 1.0)
    w = np.clip((wx * wy) ** 0.65, 0.0, 1.0)[:, :, None]
    w_r = np.roll(np.roll(w, native_size // 2, axis=0), native_size // 2, axis=1)
    blended = (tile * w + rolled * w_r) / np.maximum(w + w_r, 1e-5)

    # Enforce low-contrast dark indigo-moss night value ceiling so foreground bullets & sprites always pop
    blended = np.clip(blended, 0, 255)
    # Softly compress brightness into [16..58] dark indigo night band while keeping natural stone/moss hue
    lum = 0.299 * blended[:, :, 0] + 0.587 * blended[:, :, 1] + 0.114 * blended[:, :, 2]
    mean_lum = float(np.mean(lum))
    if mean_lum > 42.0:
        gain = 36.0 / max(mean_lum, 1.0)
        blended = blended * gain
    # Subtle indigo-night tint bias
    blended[:, :, 0] = np.clip(blended[:, :, 0] * 0.88 + 3.0, 14, 62)
    blended[:, :, 1] = np.clip(blended[:, :, 1] * 0.96 + 5.0, 18, 72)
    blended[:, :, 2] = np.clip(blended[:, :, 2] * 1.08 + 8.0, 22, 84)

    # Quantize to 12 restrained night-stone colors for crisp pixel-art tile feel
    q_tile = Image.fromarray(blended.astype(np.uint8)).quantize(
        colors=12, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE
    ).convert("RGBA")

    if export_scale > 1:
        q_tile = q_tile.resize((native_size * export_scale, native_size * export_scale), Image.Resampling.NEAREST)
    dst.parent.mkdir(parents=True, exist_ok=True)
    q_tile.save(dst, optimize=True)
    print(f"[TILE] {src.name} -> {dst} (native {native_size}px seamless, exported {q_tile.width}x{q_tile.height})")
    return dst


def build_verification_board(tile_path: Path, sprite_items: list[tuple[str, Path]], out_path: Path) -> Path:
    tile = Image.open(tile_path).convert("RGBA")
    tw, th = tile.size
    bw, bh = tw * 6, th * 4
    board = Image.new("RGBA", (bw, bh), (16, 22, 30, 255))
    for gy in range(4):
        for gx in range(6):
            board.alpha_composite(tile, (gx * tw, gy * th))

    draw = ImageDraw.Draw(board)
    # Draw subtle simulated bright Touhou danmaku bullets to verify foreground readability!
    bullet_coords = [
        (bw * 0.22, bh * 0.24, (235, 76, 68)),
        (bw * 0.28, bh * 0.20, (235, 76, 68)),
        (bw * 0.34, bh * 0.26, (108, 198, 240)),
        (bw * 0.68, bh * 0.22, (245, 200, 96)),
        (bw * 0.75, bh * 0.27, (235, 76, 68)),
    ]
    for bx, by, col in bullet_coords:
        ix, iy = int(bx), int(by)
        draw.ellipse([ix - 8, iy - 8, ix + 8, iy + 8], fill=(*col, 255), outline=(255, 250, 240, 255), width=2)
        draw.ellipse([ix - 4, iy - 4, ix + 4, iy + 4], fill=(255, 252, 245, 255))

    # Place sprites along a shared baseline row so scale & pixel density alignment are visually obvious
    baseline_y = int(bh * 0.80)
    count = max(1, len(sprite_items))
    step_x = bw // (count + 1)
    for idx, (label, sp_path) in enumerate(sprite_items):
        if not sp_path.exists():
            continue
        sp = Image.open(sp_path).convert("RGBA")
        px = step_x * (idx + 1) - sp.width // 2
        py = baseline_y - sp.height
        # Subtle pixel ground contact ellipse
        draw.ellipse([px + sp.width // 5, baseline_y - 8, px + sp.width * 4 // 5, baseline_y + 4], fill=(8, 10, 14, 150))
        board.alpha_composite(sp, (px, py))
        draw.text((px + 4, baseline_y + 10), label, fill=(240, 230, 210, 255))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    board.save(out_path, optimize=True)
    print(f"[BOARD] Saved verification stage board -> {out_path} ({bw}x{bh})")
    return out_path


def main() -> None:
    ap = argparse.ArgumentParser(description="All-pixel alignment & verification pipeline for ComfyUI outputs")
    sub = ap.add_subparsers(dest="cmd", required=True)

    sp = sub.add_parser("sprite")
    sp.add_argument("--src", required=True)
    sp.add_argument("--dst", required=True)
    sp.add_argument("--native", type=int, default=64)
    sp.add_argument("--scale", type=int, default=2)

    tl = sub.add_parser("tile")
    tl.add_argument("--src", required=True)
    tl.add_argument("--dst", required=True)
    tl.add_argument("--native", type=int, default=64)
    tl.add_argument("--scale", type=int, default=2)

    bd = sub.add_parser("board")
    bd.add_argument("--tile", required=True)
    bd.add_argument("--out", required=True)
    bd.add_argument("--item", action="append", default=[], help="label=path")

    args = ap.parse_args()
    if args.cmd == "sprite":
        process_sprite(Path(args.src), Path(args.dst), native_size=args.native, export_scale=args.scale)
    elif args.cmd == "tile":
        process_seamless_tile(Path(args.src), Path(args.dst), native_size=args.native, export_scale=args.scale)
    elif args.cmd == "board":
        items = []
        for raw in args.item:
            lbl, p = raw.split("=", 1)
            items.append((lbl, Path(p)))
        build_verification_board(Path(args.tile), items, Path(args.out))


if __name__ == "__main__":
    main()
