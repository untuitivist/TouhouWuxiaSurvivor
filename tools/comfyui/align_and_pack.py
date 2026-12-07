#!/usr/bin/env python3
"""Deterministic All-Pixel (v3: Portrait-Style-Locked Cel -> PixelOE + Clean Clusters + SelOut)
alignment, quantization, oblique tile seed generation, 8-dir packing, and verification board tool.

Follows authentic Japanese pixel-art craft (Lospec / Saint11 + KohakuBlueleaf PixelOE):
  - sprite:      high-res chroma cutout -> PixelOE contrast-aware outline expansion & downscale
                 -> clean cel-cluster quantization (zero dithering) -> orphan speckle denoise
                 -> true Selective Outline (SelOut, hue-shifted dark tone per material) -> baseline align
  - tile:        PixelOE contrast downscale -> seamless wrap-blend -> calm dark-indigo value clamp
  - seed-tile:   generates a deterministic 4:3 wide oblique temple courtyard flagstone seed (3x4 slabs)
  - pack-8dir:   packs 5 authored base directions (S, SE, E, NE, N) + optional 8-dir compass preview
  - board:       renders 1:1 verification stage (optional portrait style-anchor strip + oblique ground + sprites + shadows + danmaku)
"""
from __future__ import annotations

import argparse
from pathlib import Path
import cv2
import numpy as np
from PIL import Image, ImageDraw
from pixeloe.legacy.pixelize import pixelize as pixeloe_pixelize


def _chroma_cutout_mask(arr_rgba: np.ndarray, chroma_tol: float = 30.0, fringe_tol: float = 52.0) -> np.ndarray:
    rgb = arr_rgba[:, :, :3].astype(np.float32)
    h, w = rgb.shape[:2]

    patches = np.concatenate([
        rgb[:18, :18].reshape(-1, 3),
        rgb[:18, -18:].reshape(-1, 3),
        rgb[-18:, :18].reshape(-1, 3),
        rgb[-18:, -18:].reshape(-1, 3),
    ], axis=0)
    bg_rgb = np.median(patches, axis=0)
    dist = np.linalg.norm(rgb - bg_rgb[None, None, :], axis=2)

    # Border-connected flood fill ONLY protects white hair/sleeves/skin/Myon on cream/white backgrounds!
    near_bg = (dist < chroma_tol).astype(np.uint8)
    bg_mask = np.zeros((h, w), dtype=np.uint8)
    _, labels = cv2.connectedComponents(near_bg, connectivity=4)
    border_labels = set(
        np.unique(labels[0, :]).tolist()
        + np.unique(labels[-1, :]).tolist()
        + np.unique(labels[:, 0]).tolist()
        + np.unique(labels[:, -1]).tolist()
    )
    border_labels.discard(0)
    for lbl in border_labels:
        bg_mask[labels == lbl] = 1

    # Only clear interior enclosed chroma pockets if the background itself is saturated chroma (not white/cream!)
    bg_sat = float(np.max(bg_rgb) - np.min(bg_rgb))
    if bg_sat > 45.0:
        bg_mask[dist < (chroma_tol * 0.75)] = 1

    kernel3 = np.ones((3, 3), np.uint8)
    dil = cv2.dilate(bg_mask, kernel3, iterations=1)
    bg_mask[(dil == 1) & (bg_mask == 0) & (dist < fringe_tol)] = 1

    fg_mask = (1 - bg_mask).astype(np.uint8)
    min_area = max(24, int(h * w * 0.00025))
    n_fg, fg_labels, stats, _ = cv2.connectedComponentsWithStats(fg_mask, connectivity=8)
    clean_fg = np.zeros_like(fg_mask)
    for lbl in range(1, n_fg):
        if int(stats[lbl, cv2.CC_STAT_AREA]) >= min_area:
            clean_fg[fg_labels == lbl] = 1
    return clean_fg


def _clean_orphan_pixels(rgb: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """Remove isolated 1px noise speckles inside foreground clusters (Clean Clusters rule)."""
    out = rgb.copy()
    h, w = mask.shape
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if mask[y, x] == 0:
                continue
            n4 = [
                (y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)
            ]
            if not all(mask[ny, nx] > 0 for ny, nx in n4):
                continue
            c = out[y, x]
            nbrs = [out[ny, nx] for ny, nx in n4]
            # If current pixel differs significantly from all 4 cardinal neighbors,
            # and at least 3 neighbors agree closely, replace orphan noise pixel.
            if all(np.abs(c.astype(np.int16) - nb.astype(np.int16)).sum() > 24 for nb in nbrs):
                # Check if 3+ neighbors share exact or near-exact color
                for ref in nbrs[:2]:
                    matches = sum(1 for nb in nbrs if np.abs(ref.astype(np.int16) - nb.astype(np.int16)).sum() <= 12)
                    if matches >= 3:
                        out[y, x] = ref
                        break
    return out


def _apply_selective_outline(canvas: np.ndarray) -> np.ndarray:
    """Apply authentic Japanese pixel-art Selective Outline (SelOut):
    each 1px outer border pixel takes a darkened, subtly cool/warm-brown hue-shifted tone
    derived from its adjacent interior foreground pixels (never a harsh uniform pure-black cage).
    """
    h, w = canvas.shape[:2]
    a_mask = (canvas[:, :, 3] > 0).astype(np.uint8)
    cross = np.array([[0, 1, 0], [1, 1, 1], [0, 1, 0]], dtype=np.uint8)
    outline_ring = (cv2.dilate(a_mask, cross, iterations=1) == 1) & (a_mask == 0)

    ys, xs = np.where(outline_ring)
    for y, x in zip(ys, xs):
        samples = []
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                ny, nx = y + dy, x + dx
                if 0 <= ny < h and 0 <= nx < w and a_mask[ny, nx] > 0:
                    samples.append(canvas[ny, nx, :3].astype(np.float32))
        if not samples:
            continue
        mean_c = np.mean(samples, axis=0)
        # Hue-shifted deep warm-plum/espresso SelOut matching youmu_select & reimu_select:
        # Keeps material hue tint while staying crisp dark espresso-ink (#201822 .. #483238)
        r = int(np.clip(mean_c[0] * 0.24 + 22.0, 22, 74))
        g = int(np.clip(mean_c[1] * 0.20 + 16.0, 16, 62))
        b = int(np.clip(mean_c[2] * 0.25 + 22.0, 22, 78))
        canvas[y, x, 0] = r
        canvas[y, x, 1] = g
        canvas[y, x, 2] = b
        canvas[y, x, 3] = 255
    return canvas


def process_sprite(
    src: Path,
    dst: Path,
    native_size: int = 128,
    export_scale: int = 1,
    pad_bottom: int = 8,
    colors: int = 32,
    thickness: int = 0,
    mode: str = "k-centroid",
) -> Path:
    im = Image.open(src).convert("RGBA")
    arr = np.array(im, dtype=np.uint8)
    fg_mask = _chroma_cutout_mask(arr)

    ys, xs = np.where(fg_mask > 0)
    if ys.size == 0:
        raise RuntimeError("Cutout produced empty foreground; check chroma background color.")
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    x0, x1 = int(xs.min()), int(xs.max()) + 1

    fg_rgb = arr[y0:y1, x0:x1, :3].copy()
    fg_m = fg_mask[y0:y1, x0:x1]
    fh, fw = fg_m.shape

    max_w = native_size - 8
    max_h = native_size - pad_bottom - 4
    scale = min(max_w / float(fw), max_h / float(fh))
    tw = max(12, int(round(fw * scale)))
    th = max(12, int(round(fh * scale)))

    # Composite foreground onto neutral bright-rice-paper backing for PixelOE k-centroid pixelization
    pad = max(8, int(round(max(fw, fh) * 0.04)))
    work_rgb = np.full((fh + pad * 2, fw + pad * 2, 3), (242, 238, 232), dtype=np.uint8)
    work_m = np.zeros((fh + pad * 2, fw + pad * 2), dtype=np.uint8)
    work_rgb[pad:pad + fh, pad:pad + fw] = np.where(fg_m[:, :, None] > 0, fg_rgb, work_rgb[pad:pad + fh, pad:pad + fw])
    work_m[pad:pad + fh, pad:pad + fw] = fg_m

    target_long = max(tw, th)
    work_bgr = cv2.cvtColor(work_rgb, cv2.COLOR_RGB2BGR)
    pix_bgr = pixeloe_pixelize(
        work_bgr,
        mode=mode,
        target_size=int(round(target_long * (max(work_rgb.shape[:2]) / float(max(fw, fh))))),
        patch_size=8,
        thickness=thickness,
        color_matching=False,
        contrast=1.0,
        saturation=1.0,
        colors=None,
        no_upscale=True,
    )
    pix_rgb = cv2.cvtColor(pix_bgr, cv2.COLOR_BGR2RGB)
    ph, pw = pix_rgb.shape[:2]
    m_small = cv2.resize(work_m * 255, (pw, ph), interpolation=cv2.INTER_AREA)
    alpha_small = (m_small >= 115).astype(np.uint8)

    pys, pxs = np.where(alpha_small > 0)
    if pys.size == 0:
        raise RuntimeError("PixelOE foreground mask became empty.")
    crop_rgb = pix_rgb[int(pys.min()):int(pys.max()) + 1, int(pxs.min()):int(pxs.max()) + 1]
    crop_a = alpha_small[int(pys.min()):int(pys.max()) + 1, int(pxs.min()):int(pxs.max()) + 1]

    if crop_rgb.shape[1] != tw or crop_rgb.shape[0] != th:
        crop_rgb = cv2.resize(crop_rgb, (tw, th), interpolation=cv2.INTER_NEAREST)
        crop_a = cv2.resize(crop_a, (tw, th), interpolation=cv2.INTER_NEAREST)

    n_c, c_lbl, c_stats, _ = cv2.connectedComponentsWithStats(crop_a, connectivity=8)
    clean_a = np.zeros_like(crop_a)
    for lbl in range(1, n_c):
        if int(c_stats[lbl, cv2.CC_STAT_AREA]) >= 4:
            clean_a[c_lbl == lbl] = 1

    # OpenCV k-means quantization strictly on foreground pixels (exact, zero-dither clean cel clusters)
    fg_pixels = crop_rgb[clean_a > 0]
    q_rgb = crop_rgb.copy()
    if fg_pixels.shape[0] > colors:
        data = fg_pixels.astype(np.float32)
        criteria = (cv2.TERM_CRITERIA_EPS + cv2.TERM_CRITERIA_MAX_ITER, 16, 1.0)
        _, lbls, centers = cv2.kmeans(data, colors, None, criteria, 3, cv2.KMEANS_PP_CENTERS)
        q_fg = np.clip(centers[lbls.flatten()], 0, 255).astype(np.uint8)
        q_rgb[clean_a > 0] = q_fg

    q_rgb = _clean_orphan_pixels(q_rgb, clean_a)

    canvas = np.zeros((native_size, native_size, 4), dtype=np.uint8)
    ox = (native_size - tw) // 2
    oy = max(2, native_size - pad_bottom - th)
    canvas[oy:oy + th, ox:ox + tw, :3] = q_rgb
    canvas[oy:oy + th, ox:ox + tw, 3] = clean_a * 255

    canvas = _apply_selective_outline(canvas)

    out_im = Image.fromarray(canvas)
    if export_scale > 1:
        out_im = out_im.resize((native_size * export_scale, native_size * export_scale), Image.Resampling.NEAREST)
    dst.parent.mkdir(parents=True, exist_ok=True)
    out_im.save(dst, optimize=True)
    print(f"[SPRITE-PixelOE] {src.name} -> {dst} (native {native_size}px, mode={mode}, SelOut, exported {out_im.width}x{out_im.height})")
    return dst


def generate_oblique_tile_seed(dst: Path, size: int = 1024, seed: int = 42) -> Path:
    """Create a 4:3 oblique wide temple courtyard flagstone layout seed (3x4 slabs)."""
    rng = np.random.default_rng(seed)
    base = np.zeros((size, size, 3), dtype=np.uint8)
    base[:, :] = (16, 23, 32)

    im = Image.fromarray(base)
    draw = ImageDraw.Draw(im)

    rows = 4
    cols = 3
    row_h = size // rows
    col_w = size // cols

    for r in range(rows):
        offset_x = (col_w // 2) if (r % 2 == 1) else 0
        for c in range(-1, cols + 1):
            x0 = c * col_w + offset_x + int(rng.integers(-8, 9))
            y0 = r * row_h + int(rng.integers(-6, 7))
            x1 = x0 + col_w - 14 + int(rng.integers(-8, 9))
            y1 = y0 + row_h - 14 + int(rng.integers(-6, 7))
            tone = int(rng.integers(28, 44))
            stone_col = (tone - 3, tone + 4, tone + 14)
            top_hl = (tone + 5, tone + 12, tone + 22)
            south_lip = (max(10, tone - 14), max(14, tone - 8), max(18, tone - 2))

            for dx in (0, -size, size):
                for dy in (0, -size, size):
                    rx0, ry0, rx1, ry1 = x0 + dx, y0 + dy, x1 + dx, y1 + dy
                    if rx1 < 0 or rx0 >= size or ry1 < 0 or ry0 >= size:
                        continue
                    draw.rounded_rectangle([rx0, ry0, rx1, ry1 - 8], radius=12, fill=stone_col)
                    draw.line([(rx0 + 12, ry0 + 4), (rx1 - 12, ry0 + 4)], fill=top_hl, width=5)
                    draw.rounded_rectangle([rx0 + 2, ry1 - 16, rx1 - 2, ry1], radius=5, fill=south_lip)

    for _ in range(55):
        mx = int(rng.integers(0, size))
        my = int(rng.integers(0, size))
        rad = int(rng.integers(6, 16))
        moss_col = (22, int(rng.integers(40, 56)), 44)
        draw.ellipse([mx - rad, my - rad * 0.7, mx + rad, my + rad * 0.7], fill=moss_col)

    dst.parent.mkdir(parents=True, exist_ok=True)
    im.save(dst, optimize=True)
    print(f"[SEED-TILE] Generated 4:3 wide oblique courtyard seed -> {dst} ({size}x{size})")
    return dst


def process_seamless_tile(src: Path, dst: Path, native_size: int = 128, export_scale: int = 1) -> Path:
    im = Image.open(src).convert("RGB")
    bgr = cv2.cvtColor(np.array(im, dtype=np.uint8), cv2.COLOR_RGB2BGR)
    # Use PixelOE contrast-aware downscale to preserve clean cel-shaded stone joints
    pix_bgr = pixeloe_pixelize(
        bgr,
        mode="contrast",
        target_size=native_size,
        patch_size=8,
        thickness=1,
        color_matching=True,
        no_upscale=True,
    )
    pix_rgb = cv2.cvtColor(pix_bgr, cv2.COLOR_BGR2RGB)
    if pix_rgb.shape[0] != native_size or pix_rgb.shape[1] != native_size:
        pix_rgb = cv2.resize(pix_rgb, (native_size, native_size), interpolation=cv2.INTER_NEAREST)
    tile = pix_rgb.astype(np.float32)

    rolled = np.roll(np.roll(tile, native_size // 2, axis=0), native_size // 2, axis=1)
    yy, xx = np.mgrid[0:native_size, 0:native_size]
    wx = 1.0 - np.abs((xx / float(native_size - 1)) * 2.0 - 1.0)
    wy = 1.0 - np.abs((yy / float(native_size - 1)) * 2.0 - 1.0)
    w = np.clip((wx * wy) ** 0.65, 0.0, 1.0)[:, :, None]
    w_r = np.roll(np.roll(w, native_size // 2, axis=0), native_size // 2, axis=1)
    blended = (tile * w + rolled * w_r) / np.maximum(w + w_r, 1e-5)

    blended = np.clip(blended, 0, 255)
    lum = 0.299 * blended[:, :, 0] + 0.587 * blended[:, :, 1] + 0.114 * blended[:, :, 2]
    mean_lum = float(np.mean(lum))
    if mean_lum > 42.0:
        gain = 36.0 / max(mean_lum, 1.0)
        blended = blended * gain

    # Calm cool-indigo hue-shifted night courtyard stone palette
    blended[:, :, 0] = np.clip(blended[:, :, 0] * 0.88 + 4.0, 15, 62)
    blended[:, :, 1] = np.clip(blended[:, :, 1] * 0.96 + 6.0, 19, 72)
    blended[:, :, 2] = np.clip(blended[:, :, 2] * 1.10 + 10.0, 24, 86)

    q_tile = (
        Image.fromarray(blended.astype(np.uint8))
        .quantize(colors=12, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
        .convert("RGBA")
    )
    q_arr = np.array(q_tile, dtype=np.uint8)
    q_arr[:, :, :3] = _clean_orphan_pixels(q_arr[:, :, :3], np.ones((native_size, native_size), dtype=np.uint8))
    q_tile = Image.fromarray(q_arr)

    if export_scale > 1:
        q_tile = q_tile.resize((native_size * export_scale, native_size * export_scale), Image.Resampling.NEAREST)
    dst.parent.mkdir(parents=True, exist_ok=True)
    q_tile.save(dst, optimize=True)
    print(f"[TILE-PixelOE] {src.name} -> {dst} (native {native_size}px seamless oblique, exported {q_tile.width}x{q_tile.height})")
    return dst


def pack_8dir_strip(dir_paths: dict[str, Path], out_5dir: Path, out_8dir_preview: Path | None = None) -> None:
    order5 = ["S", "SE", "E", "NE", "N"]
    frames5 = {d: Image.open(dir_paths[d]).convert("RGBA") for d in order5}
    fw, fh = frames5["S"].size

    strip5 = Image.new("RGBA", (fw * 5, fh), (0, 0, 0, 0))
    for i, d in enumerate(order5):
        strip5.paste(frames5[d], (i * fw, 0))
    out_5dir.parent.mkdir(parents=True, exist_ok=True)
    strip5.save(out_5dir, optimize=True)
    print(f"[8DIR] Packed 5-base strip -> {out_5dir} ({strip5.width}x{strip5.height})")

    if out_8dir_preview is not None:
        order8 = [
            ("S", frames5["S"]),
            ("SE", frames5["SE"]),
            ("E", frames5["E"]),
            ("NE", frames5["NE"]),
            ("N", frames5["N"]),
            ("NW", frames5["NE"].transpose(Image.Transpose.FLIP_LEFT_RIGHT)),
            ("W", frames5["E"].transpose(Image.Transpose.FLIP_LEFT_RIGHT)),
            ("SW", frames5["SE"].transpose(Image.Transpose.FLIP_LEFT_RIGHT)),
        ]
        strip8 = Image.new("RGBA", (fw * 8, fh + 22), (18, 25, 34, 255))
        draw = ImageDraw.Draw(strip8)
        for i, (lbl, fr) in enumerate(order8):
            draw.ellipse([i * fw + fw // 4, fh - 16, i * fw + fw * 3 // 4, fh - 4], fill=(10, 13, 20, 170))
            strip8.alpha_composite(fr, (i * fw, 0))
            draw.text((i * fw + fw // 2 - 8, fh + 4), lbl, fill=(240, 230, 210, 255))
        out_8dir_preview.parent.mkdir(parents=True, exist_ok=True)
        strip8.save(out_8dir_preview, optimize=True)
        print(f"[8DIR] Saved 8-dir compass preview -> {out_8dir_preview} ({strip8.width}x{strip8.height})")


def build_verification_board(
    tile_path: Path,
    sprite_items: list[tuple[str, Path]],
    out_path: Path,
    anchor_path: Path | None = None,
) -> Path:
    tile = Image.open(tile_path).convert("RGBA")
    tw, th = tile.size
    cols = max(6, int(round(1024 / max(tw, 1))))
    rows = max(4, int(round(512 / max(th, 1))))
    stage_w, bh = tw * cols, th * rows
    anchor_w = 240 if (anchor_path and anchor_path.exists()) else 0
    bw = stage_w + anchor_w

    board = Image.new("RGBA", (bw, bh), (242, 236, 226, 255))
    draw = ImageDraw.Draw(board)

    # Optional left panel: Ground-Truth Select Portrait Style Anchor for direct side-by-side parity check!
    if anchor_w > 0 and anchor_path is not None:
        anc = Image.open(anchor_path).convert("RGBA")
        scale = min((anchor_w - 24) / float(anc.width), (bh - 54) / float(anc.height))
        aw, ah = int(round(anc.width * scale)), int(round(anc.height * scale))
        anc_s = anc.resize((aw, ah), Image.Resampling.NEAREST)
        board.alpha_composite(anc_s, ((anchor_w - aw) // 2, (bh - ah) // 2 - 8))
        draw.text((16, bh - 26), "Style Anchor Portrait", fill=(45, 32, 28, 255))
        draw.line([(anchor_w - 1, 0), (anchor_w - 1, bh)], fill=(90, 68, 56, 255), width=2)

    for gy in range(rows):
        for gx in range(cols):
            board.alpha_composite(tile, (anchor_w + gx * tw, gy * th))

    bullet_coords = [
        (anchor_w + stage_w * 0.16, bh * 0.22, (235, 76, 68), 9),
        (anchor_w + stage_w * 0.22, bh * 0.17, (235, 76, 68), 9),
        (anchor_w + stage_w * 0.28, bh * 0.24, (108, 198, 240), 11),
        (anchor_w + stage_w * 0.72, bh * 0.19, (245, 200, 96), 11),
        (anchor_w + stage_w * 0.79, bh * 0.25, (235, 76, 68), 9),
        (anchor_w + stage_w * 0.85, bh * 0.20, (108, 198, 240), 9),
    ]
    for bx, by, col, rad in bullet_coords:
        ix, iy = int(bx), int(by)
        draw.ellipse([ix - rad, iy - rad, ix + rad, iy + rad], fill=(*col, 255), outline=(255, 250, 240, 255), width=2)
        draw.ellipse([ix - rad // 2, iy - rad // 2, ix + rad // 2, iy + rad // 2], fill=(255, 252, 245, 255))

    baseline_y = int(bh * 0.84)
    count = max(1, len(sprite_items))
    step_x = stage_w // (count + 1)
    for idx, (label, sp_path) in enumerate(sprite_items):
        if not sp_path.exists():
            continue
        sp = Image.open(sp_path).convert("RGBA")
        cx = anchor_w + step_x * (idx + 1)
        px = cx - sp.width // 2
        py = baseline_y - sp.height
        sw = int(sp.width * 0.56)
        sh = max(10, int(sp.width * 0.16))
        cy = baseline_y - 8
        shadow_layer = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
        sdraw = ImageDraw.Draw(shadow_layer)
        sdraw.ellipse([cx - sw // 2, cy - sh // 2, cx + sw // 2, cy + sh // 2], fill=(10, 13, 20, 165))
        board.alpha_composite(shadow_layer)
        board.alpha_composite(sp, (px, py))
        draw.text((cx - len(label) * 3, baseline_y + 6), label, fill=(240, 230, 210, 255))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    board.save(out_path, optimize=True)
    print(f"[BOARD] Saved v3 verification stage board -> {out_path} ({bw}x{bh})")
    return out_path


def main() -> None:
    ap = argparse.ArgumentParser(description="All-pixel v3 (IP-Adapter Cel + PixelOE + SelOut) pipeline tool")
    sub = ap.add_subparsers(dest="cmd", required=True)

    sp = sub.add_parser("sprite")
    sp.add_argument("--src", required=True)
    sp.add_argument("--dst", required=True)
    sp.add_argument("--native", type=int, default=128)
    sp.add_argument("--scale", type=int, default=1)
    sp.add_argument("--pad-bottom", type=int, default=8)
    sp.add_argument("--colors", type=int, default=32)
    sp.add_argument("--thickness", type=int, default=0)
    sp.add_argument("--mode", default="k-centroid", choices=["k-centroid", "contrast", "center", "bicubic"])

    tl = sub.add_parser("tile")
    tl.add_argument("--src", required=True)
    tl.add_argument("--dst", required=True)
    tl.add_argument("--native", type=int, default=128)
    tl.add_argument("--scale", type=int, default=1)

    st = sub.add_parser("seed-tile")
    st.add_argument("--dst", required=True)
    st.add_argument("--size", type=int, default=1024)
    st.add_argument("--seed", type=int, default=42)

    p8 = sub.add_parser("pack-8dir")
    p8.add_argument("--S", required=True)
    p8.add_argument("--SE", required=True)
    p8.add_argument("--E", required=True)
    p8.add_argument("--NE", required=True)
    p8.add_argument("--N", required=True)
    p8.add_argument("--out-strip", required=True)
    p8.add_argument("--out-preview", default="")

    bd = sub.add_parser("board")
    bd.add_argument("--tile", required=True)
    bd.add_argument("--out", required=True)
    bd.add_argument("--anchor", default="")
    bd.add_argument("--item", action="append", default=[], help="label=path")

    args = ap.parse_args()
    if args.cmd == "sprite":
        process_sprite(
            Path(args.src),
            Path(args.dst),
            native_size=args.native,
            export_scale=args.scale,
            pad_bottom=args.pad_bottom,
            colors=args.colors,
            thickness=args.thickness,
            mode=args.mode,
        )
    elif args.cmd == "tile":
        process_seamless_tile(Path(args.src), Path(args.dst), native_size=args.native, export_scale=args.scale)
    elif args.cmd == "seed-tile":
        generate_oblique_tile_seed(Path(args.dst), size=args.size, seed=args.seed)
    elif args.cmd == "pack-8dir":
        paths = {"S": Path(args.S), "SE": Path(args.SE), "E": Path(args.E), "NE": Path(args.NE), "N": Path(args.N)}
        pack_8dir_strip(paths, Path(args.out_strip), Path(args.out_preview) if args.out_preview else None)
    elif args.cmd == "board":
        items = []
        for raw in args.item:
            lbl, p = raw.split("=", 1)
            items.append((lbl, Path(p)))
        build_verification_board(
            Path(args.tile),
            items,
            Path(args.out),
            anchor_path=Path(args.anchor) if args.anchor else None,
        )


if __name__ == "__main__":
    main()
