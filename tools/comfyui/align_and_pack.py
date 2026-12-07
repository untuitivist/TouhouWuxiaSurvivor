#!/usr/bin/env python3
"""Deterministic All-Pixel (v2: 128px 3/4 Oblique + 8-Direction) alignment, quantization,
oblique tile seed generation, 5-dir turnaround packing, and verification board tool.

Turns raw ComfyUI pixel renders into true grid-locked, baseline-aligned Godot 2D pixel assets:
  - sprite:      chroma cutout -> true native pixel grid (default 128x128) -> palette quantize -> crisp 1px dark outline -> baseline align
  - tile:        seamless wrap-blend -> true native pixel grid (default 128x128) -> low-contrast dark-indigo value clamp
  - seed-tile:   generates a deterministic 4:3 oblique courtyard flagstone seed image for 03_pixel_tile_bg.json
  - pack-8dir:   packs 5 authored base directions (S, SE, E, NE, N) into a 5-col sprite strip AND optional 8-dir preview strip (auto-mirroring SW, W, NW)
  - board:       renders a crisp 1:1 verification stage (128px oblique tile + 128px/192px sprites + grounded pixel ellipses + bright danmaku)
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

    patches = np.concatenate([
        rgb[:18, :18].reshape(-1, 3),
        rgb[:18, -18:].reshape(-1, 3),
        rgb[-18:, :18].reshape(-1, 3),
        rgb[-18:, -18:].reshape(-1, 3),
    ], axis=0)
    bg_rgb = np.median(patches, axis=0)
    dist = np.linalg.norm(rgb - bg_rgb[None, None, :], axis=2)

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
    bg_mask[dist < (chroma_tol * 0.72)] = 1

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

    arr[:, :, 3] = (clean_fg * 255).astype(np.uint8)
    ys, xs = np.where(clean_fg > 0)
    if ys.size == 0:
        raise RuntimeError("Cutout produced empty foreground; check chroma background color.")
    return Image.fromarray(arr[int(ys.min()):int(ys.max()) + 1, int(xs.min()):int(xs.max()) + 1])


def process_sprite(
    src: Path,
    dst: Path,
    native_size: int = 128,
    export_scale: int = 1,
    outline_hex: str = "#1E161A",
    pad_bottom: int = 8,
    colors: int = 36,
) -> Path:
    im = Image.open(src).convert("RGBA")
    fg = _chroma_cutout(im)

    # Leave crisp margin for 1px outline + bottom shadow breathing room
    max_w = native_size - 8
    max_h = native_size - pad_bottom - 4
    scale = min(max_w / float(fg.width), max_h / float(fg.height))
    tw = max(12, int(round(fg.width * scale)))
    th = max(12, int(round(fg.height * scale)))

    small_rgba = fg.resize((tw, th), Image.Resampling.BOX)
    s_arr = np.array(small_rgba, dtype=np.uint8)
    alpha_bin = (s_arr[:, :, 3] >= 120).astype(np.uint8)

    n_c, c_lbl, c_stats, _ = cv2.connectedComponentsWithStats(alpha_bin, connectivity=8)
    clean_a = np.zeros_like(alpha_bin)
    for lbl in range(1, n_c):
        if int(c_stats[lbl, cv2.CC_STAT_AREA]) >= 4:
            clean_a[c_lbl == lbl] = 1

    rgb_im = (
        Image.fromarray(s_arr[:, :, :3])
        .quantize(colors=colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
        .convert("RGB")
    )
    q_rgb = np.array(rgb_im, dtype=np.uint8)

    canvas = np.zeros((native_size, native_size, 4), dtype=np.uint8)
    ox = (native_size - tw) // 2
    oy = max(2, native_size - pad_bottom - th)
    canvas[oy:oy + th, ox:ox + tw, :3] = q_rgb
    canvas[oy:oy + th, ox:ox + tw, 3] = clean_a * 255

    # Crisp continuous 1px dark espresso outline (#1E161A)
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


def generate_oblique_tile_seed(dst: Path, size: int = 1024, seed: int = 42) -> Path:
    """Create a 4:3 oblique dark courtyard flagstone layout seed for 03_pixel_tile_bg.json.
    Stones are wider horizontally than vertically (~4:3) with a subtle south-facing thickness rim
    to match 3/4 oblique top-down camera pitch without introducing any vanishing point.
    """
    rng = np.random.default_rng(seed)
    base = np.zeros((size, size, 3), dtype=np.uint8)
    base[:, :] = (16, 23, 32)  # dark mortar grout

    im = Image.fromarray(base)
    draw = ImageDraw.Draw(im)

    # 4 rows x 3 cols => each courtyard flagstone slab is ~340w x 256h (~4:3 oblique ratio, ~42x32 native px at 128px tile)
    rows = 4
    cols = 3
    row_h = size // rows
    col_w = size // cols

    for r in range(rows):
        offset_x = (col_w // 2) if (r % 2 == 1) else 0
        for c in range(-1, cols + 1):
            x0 = c * col_w + offset_x + int(rng.integers(-6, 7))
            y0 = r * row_h + int(rng.integers(-4, 5))
            x1 = x0 + col_w - 10 + int(rng.integers(-6, 7))
            y1 = y0 + row_h - 10 + int(rng.integers(-4, 5))
            # Vary slate tone subtly
            tone = int(rng.integers(26, 44))
            stone_col = (tone - 4, tone + 4, tone + 14)
            top_hl = (tone + 4, tone + 12, tone + 22)
            south_lip = (max(10, tone - 14), max(14, tone - 8), max(18, tone - 2))

            # Draw wrapped horizontally & vertically for seamlessness
            for dx in (0, -size, size):
                for dy in (0, -size, size):
                    rx0, ry0, rx1, ry1 = x0 + dx, y0 + dy, x1 + dx, y1 + dy
                    if rx1 < 0 or rx0 >= size or ry1 < 0 or ry0 >= size:
                        continue
                    # Main top surface of oblique slab
                    draw.rounded_rectangle([rx0, ry0, rx1, ry1 - 6], radius=10, fill=stone_col)
                    # Subtle top north highlight lip
                    draw.line([(rx0 + 10, ry0 + 3), (rx1 - 10, ry0 + 3)], fill=top_hl, width=4)
                    # Subtle south-facing oblique thickness edge (reads as 35 deg camera pitch!)
                    draw.rounded_rectangle([rx0 + 2, ry1 - 12, rx1 - 2, ry1], radius=4, fill=south_lip)

    # Scatter subtle mossy crevices & dark bamboo leaf flecks
    for _ in range(90):
        mx = int(rng.integers(0, size))
        my = int(rng.integers(0, size))
        rad = int(rng.integers(5, 14))
        moss_col = (20, int(rng.integers(36, 52)), 38)
        draw.ellipse([mx - rad, my - rad * 0.7, mx + rad, my + rad * 0.7], fill=moss_col)

    dst.parent.mkdir(parents=True, exist_ok=True)
    im.save(dst, optimize=True)
    print(f"[SEED-TILE] Generated 4:3 oblique courtyard seed -> {dst} ({size}x{size})")
    return dst


def process_seamless_tile(src: Path, dst: Path, native_size: int = 128, export_scale: int = 1) -> Path:
    im = Image.open(src).convert("RGB")
    tile = np.array(im.resize((native_size, native_size), Image.Resampling.BOX), dtype=np.float32)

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
    if mean_lum > 40.0:
        gain = 34.0 / max(mean_lum, 1.0)
        blended = blended * gain

    blended[:, :, 0] = np.clip(blended[:, :, 0] * 0.88 + 3.0, 14, 58)
    blended[:, :, 1] = np.clip(blended[:, :, 1] * 0.96 + 5.0, 18, 68)
    blended[:, :, 2] = np.clip(blended[:, :, 2] * 1.08 + 8.0, 22, 80)

    q_tile = (
        Image.fromarray(blended.astype(np.uint8))
        .quantize(colors=14, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
        .convert("RGBA")
    )

    if export_scale > 1:
        q_tile = q_tile.resize((native_size * export_scale, native_size * export_scale), Image.Resampling.NEAREST)
    dst.parent.mkdir(parents=True, exist_ok=True)
    q_tile.save(dst, optimize=True)
    print(f"[TILE] {src.name} -> {dst} (native {native_size}px seamless oblique, exported {q_tile.width}x{q_tile.height})")
    return dst


def pack_8dir_strip(dir_paths: dict[str, Path], out_5dir: Path, out_8dir_preview: Path | None = None) -> None:
    """Pack 5 authored directions [S, SE, E, NE, N] into a horizontal strip,
    and optionally output an 8-dir full compass preview [S, SE, E, NE, N, NW, W, SW].
    """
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


def build_verification_board(tile_path: Path, sprite_items: list[tuple[str, Path]], out_path: Path) -> Path:
    tile = Image.open(tile_path).convert("RGBA")
    tw, th = tile.size
    cols = max(6, int(round(1024 / max(tw, 1))))
    rows = max(4, int(round(512 / max(th, 1))))
    bw, bh = tw * cols, th * rows
    board = Image.new("RGBA", (bw, bh), (16, 22, 30, 255))
    for gy in range(rows):
        for gx in range(cols):
            board.alpha_composite(tile, (gx * tw, gy * th))

    draw = ImageDraw.Draw(board)
    # Simulated bright Touhou danmaku (red rice, ice cyan orb, gold star orb)
    bullet_coords = [
        (bw * 0.16, bh * 0.22, (235, 76, 68), 9),
        (bw * 0.22, bh * 0.17, (235, 76, 68), 9),
        (bw * 0.28, bh * 0.24, (108, 198, 240), 11),
        (bw * 0.72, bh * 0.19, (245, 200, 96), 11),
        (bw * 0.79, bh * 0.25, (235, 76, 68), 9),
        (bw * 0.85, bh * 0.20, (108, 198, 240), 9),
    ]
    for bx, by, col, rad in bullet_coords:
        ix, iy = int(bx), int(by)
        draw.ellipse([ix - rad, iy - rad, ix + rad, iy + rad], fill=(*col, 255), outline=(255, 250, 240, 255), width=2)
        draw.ellipse([ix - rad // 2, iy - rad // 2, ix + rad // 2, iy + rad // 2], fill=(255, 252, 245, 255))

    baseline_y = int(bh * 0.84)
    count = max(1, len(sprite_items))
    step_x = bw // (count + 1)
    for idx, (label, sp_path) in enumerate(sprite_items):
        if not sp_path.exists():
            continue
        sp = Image.open(sp_path).convert("RGBA")
        px = step_x * (idx + 1) - sp.width // 2
        py = baseline_y - sp.height
        # Deterministic 3/4 oblique grounded elliptical drop shadow
        sw = int(sp.width * 0.56)
        sh = max(10, int(sp.width * 0.16))
        cx = step_x * (idx + 1)
        cy = baseline_y - 8
        shadow_layer = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
        sdraw = ImageDraw.Draw(shadow_layer)
        sdraw.ellipse([cx - sw // 2, cy - sh // 2, cx + sw // 2, cy + sh // 2], fill=(10, 13, 20, 165))
        board.alpha_composite(shadow_layer)
        board.alpha_composite(sp, (px, py))
        draw.text((cx - len(label) * 3, baseline_y + 6), label, fill=(240, 230, 210, 255))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    board.save(out_path, optimize=True)
    print(f"[BOARD] Saved 3/4 oblique verification stage board -> {out_path} ({bw}x{bh})")
    return out_path


def main() -> None:
    ap = argparse.ArgumentParser(description="All-pixel v2 (128px 3/4 oblique + 8-dir) pipeline tool")
    sub = ap.add_subparsers(dest="cmd", required=True)

    sp = sub.add_parser("sprite")
    sp.add_argument("--src", required=True)
    sp.add_argument("--dst", required=True)
    sp.add_argument("--native", type=int, default=128)
    sp.add_argument("--scale", type=int, default=1)
    sp.add_argument("--pad-bottom", type=int, default=8)
    sp.add_argument("--colors", type=int, default=36)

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
        build_verification_board(Path(args.tile), items, Path(args.out))


if __name__ == "__main__":
    main()
