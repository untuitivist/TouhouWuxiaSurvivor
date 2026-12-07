#!/usr/bin/env python3
"""Build Direction-C handcrafted Touhou x Wuxia assets:
1. Copy generated sumi-e title key art -> assets/title/title_bg.png
2. Extract TH10.5 Youmu/Reimu portraits, animated idle sprite strips, and spell card pixel art
3. Generate crisp 2x pixel-art antiquarian rice-paper thread-bound book spread, protruding
   bookmarks, frameless brush-wash menu strokes, and vermilion crack marginalia textures.
"""
from __future__ import annotations

import json
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
TH105 = Path(r"z:\游戏素材\东方Project游戏解包内容\TH10.5 东方绯想天")
GEN_TITLE_SRC = Path(
    r"C:\Users\untuitivist\.gemini\antigravity\brain\85839783-b141-47a4-b5f2-0e9d858cd562\title_bg_1796630175549.jpg"
)

TITLE_DIR = ROOT / "assets" / "title"
PORTRAIT_DIR = ROOT / "assets" / "portraits"
SPRITE_DIR = ROOT / "assets" / "sprites"
CODEX_DIR = ROOT / "assets" / "codex"
GUFENG_DIR = ROOT / "assets" / "ui" / "gufeng"

for d in (TITLE_DIR, PORTRAIT_DIR, SPRITE_DIR, CODEX_DIR, GUFENG_DIR):
    d.mkdir(parents=True, exist_ok=True)


def install_title_key_art() -> None:
    out = TITLE_DIR / "title_bg.png"
    if not GEN_TITLE_SRC.exists():
        print(f"[WARN] Generated title art not found: {GEN_TITLE_SRC}")
        return
    img = Image.open(GEN_TITLE_SRC).convert("RGB")
    img = img.resize((1920, 1080), Image.Resampling.LANCZOS)
    img.save(out, optimize=True)
    print(f"[OK] Saved {out.relative_to(ROOT)} (1920x1080)")


def extract_portraits_and_sprites() -> None:
    # 1. Trimmed alphes portraits from TH10.5/stand/
    for cid in ("youmu", "reimu"):
        src = TH105 / "stand" / f"{cid}.png"
        if not src.exists():
            print(f"[WARN] Missing portrait: {src}")
            continue
        im = Image.open(src).convert("RGBA")
        bbox = im.getbbox()
        if bbox:
            im = im.crop(bbox)
        out = PORTRAIT_DIR / f"{cid}_portrait.png"
        im.save(out, optimize=True)
        print(f"[OK] Extracted {out.relative_to(ROOT)} ({im.width}x{im.height})")

    # 2. Animated pixel idle strips from TH10.5/character/<id>/stand00*.png
    meta: dict[str, dict[str, int]] = {}
    for cid in ("youmu", "reimu"):
        cdir = TH105 / "character" / cid
        # Handle Reimu's trailing space in filenames ("stand000 .png") cleanly
        frames_paths = sorted(
            [p for p in cdir.glob("stand0*.png") if not p.stem.startswith("standUp")],
            key=lambda p: p.name,
        )
        if not frames_paths:
            print(f"[WARN] Missing idle frames for {cid}")
            continue
        frames = [Image.open(p).convert("RGBA") for p in frames_paths]
        # Compute unified tight bounding box across all frames so sprite feet never jitter
        min_x, min_y = 9999, 9999
        max_x, max_y = 0, 0
        for f in frames:
            bb = f.getbbox()
            if bb:
                min_x = min(min_x, bb[0])
                min_y = min(min_y, bb[1])
                max_x = max(max_x, bb[2])
                max_y = max(max_y, bb[3])
        pad = 4
        fw = (max_x - min_x) + pad * 2
        fh = (max_y - min_y) + pad * 2
        strip = Image.new("RGBA", (fw * len(frames), fh), (0, 0, 0, 0))
        for i, f in enumerate(frames):
            cropped = f.crop((min_x, min_y, max_x, max_y))
            strip.alpha_composite(cropped, (i * fw + pad, pad))
        out = SPRITE_DIR / f"{cid}_idle_strip.png"
        strip.save(out, optimize=True)
        meta[cid] = {"frame_count": len(frames), "frame_w": fw, "frame_h": fh}
        print(f"[OK] Packed {out.relative_to(ROOT)} ({len(frames)} frames, {fw}x{fh})")

    (SPRITE_DIR / "idle_meta.json").write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")


def extract_codex_cards() -> None:
    """Map canonical TH10.5 spell/skill cards into assets/codex/<id>.png (upscaled 2x Nearest for crisp pixels)."""
    card_map = {
        "tech_youmu_louguan": TH105 / "card" / "youmu" / "card104.png",
        "tech_youmu_hakurou": TH105 / "card" / "youmu" / "card106.png",
        "tech_youmu_myon": TH105 / "card" / "youmu" / "card105.png",
        "ult_youmu_eternal": TH105 / "card" / "youmu" / "card200.png",
        "ult_youmu_sakura": TH105 / "card" / "youmu" / "card204.png",
        "ult_youmu_twin": TH105 / "card" / "youmu" / "card202.png",
        "tech_reimu_ofuda": TH105 / "card" / "reimu" / "card104.png",
        "tech_reimu_yinyang": TH105 / "card" / "reimu" / "card208.png",
        "tech_reimu_barrier": TH105 / "card" / "reimu" / "card108.png",
        "ult_reimu_fantasy": TH105 / "card" / "reimu" / "card200.png",
        "ult_reimu_duplex": TH105 / "card" / "reimu" / "card105.png",
        "ult_reimu_dragon": TH105 / "card" / "reimu" / "card206.png",
        "art_counter_breath": TH105 / "card" / "common" / "card002.png",
        "art_afterimage": TH105 / "card" / "common" / "card001.png",
        "art_parry_stance": TH105 / "card" / "common" / "card004.png",
        "art_focus_sutra": TH105 / "card" / "common" / "card005.png",
        "stele_liumen_scroll": TH105 / "card" / "common" / "card003.png",
    }
    count = 0
    for cid, src in card_map.items():
        if not src.exists():
            print(f"[WARN] Missing card art: {src}")
            continue
        im = Image.open(src).convert("RGBA")
        # Crop out the metallic TH10.5 bottom gray card footer slightly or keep clean 2x card illustration
        # TH10.5 cards are ~50x80 with inner artwork in upper ~50x56; keeping full card upscaled 3x looks iconic!
        im_up = im.resize((im.width * 3, im.height * 3), Image.Resampling.NEAREST)
        out = CODEX_DIR / f"{cid}.png"
        im_up.save(out, optimize=True)
        count += 1
    print(f"[OK] Extracted {count} TH10.5 codex pixel cards into assets/codex/")


def _upscale_2x(img: Image.Image) -> Image.Image:
    return img.resize((img.width * 2, img.height * 2), Image.Resampling.NEAREST)


def build_codex_book_spread() -> None:
    """Create a 1120x620 (drawn at 560x310 -> 2x Nearest) antiquarian thread-bound rice-paper book."""
    rng = random.Random(20260715)
    w, h = 560, 310
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()

    # Book outer cover (deep indigo-walnut cloth cover peeking around page edges)
    cover_l, cover_t, cover_r, cover_b = 10, 8, w - 10, h - 8
    # Drop shadow
    for y in range(cover_t + 3, min(h, cover_b + 6)):
        for x in range(cover_l + 3, min(w, cover_r + 6)):
            px[x, y] = (10, 8, 7, 150)

    # Dark cloth cover with subtle woven dither
    for y in range(cover_t, cover_b):
        for x in range(cover_l, cover_r):
            base = (30, 26, 28, 255)
            if (x + y) % 2 == 0:
                base = (35, 30, 32, 255)
            if x in (cover_l, cover_r - 1) or y in (cover_t, cover_b - 1):
                base = (16, 13, 14, 255)
            elif x in (cover_l + 1, cover_r - 2) or y in (cover_t + 1, cover_b - 2):
                base = (76, 61, 44, 255)  # subtle antique brass/thread rim
            px[x, y] = base

    # Stacked page thickness edges (3 stepped parchment layers on left & right)
    for step, col in enumerate(((160, 141, 108), (186, 166, 130), (208, 190, 154))):
        lx = cover_l + 4 + step * 2
        rx = cover_r - 5 - step * 2
        ty = cover_t + 3 + step
        by = cover_b - 4 - step
        for y in range(ty, by + 1):
            px[lx, y] = (*col, 255)
            px[lx + 1, y] = (col[0] - 12, col[1] - 12, col[2] - 10, 255)
            px[rx, y] = (*col, 255)
            px[rx - 1, y] = (col[0] - 12, col[1] - 12, col[2] - 10, 255)
        for x in range(lx, rx + 1):
            px[x, by] = (*col, 255)

    # Main open aged rice-paper spread
    pl, pt, pr, pb = cover_l + 10, cover_t + 6, cover_r - 10, cover_b - 7
    cx = w // 2  # center spine

    for y in range(pt, pb):
        for x in range(pl, pr):
            # Base warm Xuan paper (aged ivory-ochre)
            r, g, b = 234, 223, 198

            # Organic horizontal paper fiber + subtle speckle
            grain = rng.randint(-4, 4)
            if (y % 3 == 0) and rng.random() < 0.28:
                grain -= 3
            if rng.random() < 0.015:
                grain -= 10  # tiny antique paper fleck

            # Edge tea-aging vignette
            edge_dist = min(x - pl, pr - 1 - x, y - pt, pb - 1 - y)
            if edge_dist < 16:
                t = (16 - edge_dist) / 16.0
                r -= int(t * 22)
                g -= int(t * 25)
                b -= int(t * 28)

            # Center spine valley shadow (simulates curved open pages)
            spine_dist = abs(x - cx)
            if spine_dist < 22:
                st = (22 - spine_dist) / 22.0
                shade = int((st * st) * 58)
                r -= shade
                g -= int(shade * 1.04)
                b -= int(shade * 1.08)

            r = max(40, min(246, r + grain))
            g = max(36, min(238, g + grain))
            b = max(30, min(218, b + grain))
            px[x, y] = (r, g, b, 255)

    draw = ImageDraw.Draw(img)

    # Center thread-bound spine line & traditional woodblock "版心" + "鱼尾"
    vermilion_ink = (156, 56, 46, 210)
    dark_ink = (56, 44, 36, 220)
    thread_col = (44, 38, 42, 255)

    draw.line([(cx, pt), (cx, pb - 1)], fill=(78, 62, 48, 255))
    draw.line([(cx - 1, pt), (cx - 1, pb - 1)], fill=(120, 102, 82, 180))
    draw.line([(cx + 1, pt), (cx + 1, pb - 1)], fill=(120, 102, 82, 180))

    # 4 stitched binding thread knots along center crease
    for ky in (pt + 34, pt + 102, pb - 103, pb - 35):
        draw.rectangle([cx - 3, ky - 1, cx + 3, ky + 1], fill=thread_col)
        draw.point((cx - 4, ky), fill=(92, 76, 62, 220))
        draw.point((cx + 4, ky), fill=(92, 76, 62, 220))

    # Traditional double vermilion book borders ("朱丝栏") on Left Page and Right Page
    for (bx0, bx1) in ((pl + 10, cx - 12), (cx + 12, pr - 10)):
        by0, by1 = pt + 10, pb - 11
        draw.rectangle([bx0, by0, bx1, by1], outline=vermilion_ink)
        draw.rectangle([bx0 + 2, by0 + 2, bx1 - 2, by1 - 2], outline=(168, 76, 64, 150))
        # Subtle corner seal brackets
        for (cx0, cy0) in ((bx0 + 4, by0 + 4), (bx1 - 6, by0 + 4), (bx0 + 4, by1 - 6), (bx1 - 6, by1 - 6)):
            draw.rectangle([cx0, cy0, cx0 + 2, cy0 + 2], fill=vermilion_ink)

    # Top & bottom swallowtail fish-tail ("鱼尾") marks flanking center spine
    for fy in (pt + 48, pb - 54):
        draw.polygon([(cx - 10, fy), (cx - 4, fy + 4), (cx - 10, fy + 8)], fill=dark_ink)
        draw.polygon([(cx + 10, fy), (cx + 4, fy + 4), (cx + 10, fy + 8)], fill=dark_ink)

    out = GUFENG_DIR / "codex_book_spread.png"
    _upscale_2x(img).save(out, optimize=True)
    print(f"[OK] Saved {out.relative_to(ROOT)} ({w*2}x{h*2})")


def build_bookmarks_and_strokes() -> None:
    # 1. Protruding right-edge paper/silk bookmark tabs (38x24 -> 76x48 at 2x, 9-slice friendly)
    styles = {
        "bookmark_idle.png": ((196, 178, 144), (168, 149, 114), (112, 92, 68), (138, 118, 88)),
        "bookmark_hover.png": ((222, 204, 168), (194, 174, 134), (148, 82, 56), (168, 142, 102)),
        "bookmark_active.png": ((158, 48, 42), (126, 34, 30), (222, 184, 114), (96, 24, 22)),
    }
    for fname, (fill_c, shade_c, rim_c, fold_c) in styles.items():
        w, h = 44, 24
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        # Paper bookmark sticking out to the right with slight notched swallowtail edge
        d.rectangle([0, 1, w - 3, h - 2], fill=(*fill_c, 255))
        d.rectangle([0, h - 4, w - 3, h - 2], fill=(*shade_c, 255))
        # Left shadow where bookmark tucks under the book page
        d.rectangle([0, 1, 2, h - 2], fill=(*fold_c, 255))
        # Border
        d.line([(0, 0), (w - 2, 0)], fill=(*rim_c, 255))
        d.line([(0, h - 1), (w - 2, h - 1)], fill=(*rim_c, 255))
        d.line([(w - 2, 1), (w - 2, h - 2)], fill=(*rim_c, 255))
        # Tiny gold/vermilion vertical accent thread near right tip
        d.line([(w - 5, 3), (w - 5, h - 4)], fill=(*rim_c, 210))
        _upscale_2x(im).save(GUFENG_DIR / fname, optimize=True)

    # 2. Frameless horizontal feathered ink-brush hover sweep (for Title Screen & Stage Menu)
    for fname, rgb, seal_rgb in (
        ("brush_wash.png", (28, 36, 48), (186, 56, 46)),
        ("brush_wash_accent.png", (76, 26, 24), (232, 194, 116)),
    ):
        w, h = 150, 22
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        px = im.load()
        rng = random.Random(77 if "accent" not in fname else 88)
        for y in range(h):
            # Organic brush top/bottom wave
            v_dist = abs(y - (h - 1) * 0.5) / (h * 0.5)
            for x in range(w):
                # Left edge crisp seal anchor, tapering out to right with dry-brush streaks
                if x < 3 and 4 <= y <= h - 5:
                    px[x, y] = (*seal_rgb, 245)
                    continue
                if x < 6:
                    continue
                t = (x - 6) / float(w - 6)
                alpha_f = (1.0 - t * t) * max(0.0, 1.0 - v_dist * v_dist * 1.15)
                # Dry-brush ("飞白") streaks on right half
                if t > 0.35 and (y % 2 == 0) and rng.random() < t * 0.62:
                    alpha_f *= 0.25
                a = int(max(0.0, min(1.0, alpha_f)) * 215)
                if a > 12:
                    px[x, y] = (*rgb, a)
        _upscale_2x(im).save(GUFENG_DIR / fname, optimize=True)

    # 3. Rice-paper book index row highlight (clean, zero heavy borders!)
    row_styles = {
        "book_row_idle.png": ((0, 0, 0, 0), (156, 56, 46, 55), None),
        "book_row_hover.png": ((218, 204, 174, 185), (156, 56, 46, 120), (156, 56, 46, 180)),
        "book_row_active.png": ((244, 236, 214, 240), (156, 56, 46, 200), (168, 44, 38, 255)),
    }
    for fname, (bg, underline, left_bar) in row_styles.items():
        w, h = 48, 22
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        if bg[3] > 0:
            d.rectangle([0, 0, w - 1, h - 1], fill=bg)
        # Subtle ruled divider line along bottom
        d.line([(2, h - 1), (w - 3, h - 1)], fill=underline)
        if left_bar is not None:
            d.rectangle([0, 1, 2, h - 2], fill=left_bar)
        _upscale_2x(im).save(GUFENG_DIR / fname, optimize=True)

    # 4. Crimson crack marginalia panel on aged rice-paper ("朱砂裂隙批注")
    cw, ch = 48, 48
    cm = Image.new("RGBA", (cw, ch), (240, 218, 208, 235))
    cd = ImageDraw.Draw(cm)
    cd.rectangle([0, 0, cw - 1, ch - 1], outline=(156, 38, 32, 235))
    cd.rectangle([2, 2, cw - 3, ch - 3], outline=(176, 56, 46, 155))
    # Torn ink accent on left edge
    cd.rectangle([0, 0, 3, ch - 1], fill=(148, 32, 28, 255))
    _upscale_2x(cm).save(GUFENG_DIR / "crack_parchment_box.png", optimize=True)

    # 5. Book parchment buttons (for paging / close inside the rice-paper codex)
    for fname, fill_c, rim_c, inner_c in (
        ("paper_btn_idle.png", (218, 204, 174), (112, 88, 66), (232, 220, 194)),
        ("paper_btn_hover.png", (236, 224, 196), (158, 52, 42), (246, 238, 218)),
        ("paper_btn_active.png", (156, 48, 40), (96, 24, 20), (186, 68, 58)),
        ("paper_btn_disabled.png", (212, 200, 176), (168, 154, 132), (218, 208, 186)),
    ):
        w, h = 28, 20
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.rectangle([1, 1, w - 2, h - 2], fill=(*fill_c, 255))
        d.rectangle([0, 0, w - 1, h - 1], outline=(*rim_c, 255))
        d.line([(1, 1), (w - 2, 1)], fill=(*inner_c, 255))
        _upscale_2x(im).save(GUFENG_DIR / fname, optimize=True)

    # 6. Bamboo/lacquer character nameplate slips (for Stage Character Select bottom bar)
    for fname, bg, rim, top_hl in (
        ("bamboo_slip_idle.png", (22, 26, 34), (92, 86, 74), (42, 48, 58)),
        ("bamboo_slip_active.png", (46, 24, 24), (218, 178, 108), (156, 48, 40)),
    ):
        w, h = 36, 20
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(im)
        d.rectangle([1, 1, w - 2, h - 2], fill=(*bg, 235))
        d.rectangle([0, 0, w - 1, h - 1], outline=(*rim, 255))
        d.line([(2, 2), (w - 3, 2)], fill=(*top_hl, 255))
        _upscale_2x(im).save(GUFENG_DIR / fname, optimize=True)

    print("[OK] Generated all gufeng pixel UI textures in assets/ui/gufeng/")


if __name__ == "__main__":
    install_title_key_art()
    extract_portraits_and_sprites()
    extract_codex_cards()
    build_codex_book_spread()
    build_bookmarks_and_strokes()
