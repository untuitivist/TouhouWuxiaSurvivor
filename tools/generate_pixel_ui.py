#!/usr/bin/env python3
"""Generate crisp 2x integer-scaled Touhou Fantastic / Wuxia pixel 9-slice UI textures.

Outputs under assets/ui/pixel/*.png. Any generated PNG can be replaced 1-for-1
with hand-drawn Aseprite pixel art without changing GDScript code.
"""

from __future__ import annotations

from pathlib import Path
from PIL import Image

OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "ui" / "pixel"
SCALE = 2

# Fantastic Danmaku x Wuxia Ink-Lacquer Pixel Palette
TRANS = (0, 0, 0, 0)
INK_OUTLINE = (8, 11, 18, 255)
LACQUER_DARK = (16, 22, 34, 245)
LACQUER_MID = (23, 31, 46, 245)
LACQUER_CARD = (20, 27, 41, 242)
LACQUER_LIGHT = (34, 46, 66, 248)
LACQUER_DIS = (18, 22, 30, 210)

GOLD_DARK = (112, 82, 36, 255)
GOLD_MID = (212, 166, 78, 255)
GOLD_BRIGHT = (247, 224, 152, 255)
MUTED_BORDER = (88, 102, 122, 255)
MUTED_HIGH = (138, 154, 174, 255)

CRIMSON_DARK = (86, 22, 26, 255)
CRIMSON_MID = (156, 40, 42, 255)
CRIMSON_HIGH = (214, 78, 68, 255)

JADE_DARK = (21, 56, 52, 255)
JADE_MID = (38, 102, 92, 255)
JADE_HIGH = (88, 182, 158, 255)

PAPER_WARM = (238, 228, 210, 255)


def new_px(w: int, h: int) -> Image.Image:
    return Image.new("RGBA", (w, h), TRANS)


def save_2x(img: Image.Image, name: str) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    up = img.resize((img.width * SCALE, img.height * SCALE), Image.NEAREST)
    up.save(OUT_DIR / name)


def fill_rect(img: Image.Image, x0: int, y0: int, x1: int, y1: int, col: tuple) -> None:
    px = img.load()
    for y in range(max(0, y0), min(img.height, y1)):
        for x in range(max(0, x0), min(img.width, x1)):
            px[x, y] = col


def draw_panel_lacquer(
    name: str,
    size: int,
    bg: tuple,
    border_outer: tuple,
    border_inner: tuple,
    corner_gold: tuple,
    ornate_corners: bool = True,
) -> None:
    img = new_px(size, size)
    px = img.load()
    w = h = size

    # Solid lacquer interior (avoids 9-slice center stretch artifacts)
    fill_rect(img, 2, 2, w - 2, h - 2, bg)

    # Stepped 1px cut corners + dark ink outline
    for x in range(2, w - 2):
        px[x, 0] = INK_OUTLINE
        px[x, h - 1] = INK_OUTLINE
    for y in range(2, h - 2):
        px[0, y] = INK_OUTLINE
        px[w - 1, y] = INK_OUTLINE
    for cx, cy in [(1, 1), (w - 2, 1), (1, h - 2), (w - 2, h - 2)]:
        px[cx, cy] = INK_OUTLINE

    # Main metallic/gold rim
    for x in range(2, w - 2):
        px[x, 1] = border_outer
        px[x, h - 2] = border_inner
    for y in range(2, h - 2):
        px[1, y] = border_outer
        px[w - 2, y] = border_inner

    # Inner recessed hairline
    for x in range(3, w - 3):
        px[x, 2] = border_inner
        px[x, h - 3] = INK_OUTLINE
    for y in range(3, h - 3):
        px[2, y] = border_inner
        px[w - 3, y] = INK_OUTLINE

    # Ornate Fantastic-style gold corner brackets
    if ornate_corners:
        corners = [
            (2, 2, 1, 1),
            (w - 3, 2, -1, 1),
            (2, h - 3, 1, -1),
            (w - 3, h - 3, -1, -1),
        ]
        for sx, sy, dx, dy in corners:
            for k in range(4):
                px[sx + dx * k, sy] = corner_gold
                px[sx, sy + dy * k] = corner_gold
            px[sx + dx * 2, sy + dy * 2] = GOLD_BRIGHT
            px[sx + dx * 1, sy + dy * 1] = GOLD_DARK
            px[sx + dx * 3, sy + dy * 1] = GOLD_DARK
            px[sx + dx * 1, sy + dy * 3] = GOLD_DARK
    else:
        for sx, sy in [(2, 2), (w - 3, 2), (2, h - 3), (w - 3, h - 3)]:
            px[sx, sy] = corner_gold

    save_2x(img, name)


def draw_pixel_button(
    name: str,
    fill: tuple,
    top_hi: tuple,
    bottom_sh: tuple,
    rim: tuple,
    stud: tuple,
    focus_ring: bool = False,
) -> None:
    w, h = 16, 16
    img = new_px(w, h)
    px = img.load()

    fill_rect(img, 2, 2, w - 2, h - 2, fill)
    # Bevel lighting (1px crisp pixel top highlight, 2px lacquer thickness at bottom)
    for x in range(2, w - 2):
        px[x, 2] = top_hi
        px[x, h - 3] = bottom_sh
        px[x, h - 4] = bottom_sh
    for y in range(3, h - 3):
        px[2, y] = top_hi
        px[w - 3, y] = bottom_sh

    # Outer ink outline with 1px stepped pixel corners
    for x in range(2, w - 2):
        px[x, 0] = INK_OUTLINE
        px[x, h - 1] = INK_OUTLINE
    for y in range(2, h - 2):
        px[0, y] = INK_OUTLINE
        px[w - 1, y] = INK_OUTLINE
    for cx, cy in [(1, 1), (w - 2, 1), (1, h - 2), (w - 2, h - 2)]:
        px[cx, cy] = INK_OUTLINE

    # Rim
    for x in range(2, w - 2):
        px[x, 1] = rim
        px[x, h - 2] = rim
    for y in range(2, h - 2):
        px[1, y] = rim
        px[w - 2, y] = rim

    # Side gold studs (Fantastic/Wuxia nameplate detail)
    px[3, h // 2] = stud
    px[w - 4, h // 2] = stud

    if focus_ring:
        # Bold double-bright gold corner brackets for unmistakable gamepad/keyboard focus
        for sx, sy, dx, dy in [(1, 1, 1, 1), (w - 2, 1, -1, 1), (1, h - 2, 1, -1), (w - 2, h - 2, -1, -1)]:
            px[sx, sy] = GOLD_BRIGHT
            px[sx + dx, sy] = GOLD_BRIGHT
            px[sx + dx * 2, sy] = GOLD_MID
            px[sx, sy + dy] = GOLD_BRIGHT
            px[sx, sy + dy * 2] = GOLD_MID
            px[sx + dx, sy + dy] = GOLD_BRIGHT

    save_2x(img, name)


def draw_seal_badge() -> None:
    w, h = 16, 12
    img = new_px(w, h)
    px = img.load()
    fill_rect(img, 1, 1, w - 1, h - 1, CRIMSON_MID)
    for x in range(w):
        px[x, 0] = CRIMSON_DARK
        px[x, h - 1] = CRIMSON_DARK
    for y in range(h):
        px[0, y] = CRIMSON_DARK
        px[w - 1, y] = CRIMSON_DARK
    # Inner pale vermilion stamp frame with subtle distressed pixel notches
    for x in range(1, w - 1):
        px[x, 1] = PAPER_WARM if x not in (4, 11) else CRIMSON_HIGH
        px[x, h - 2] = PAPER_WARM if x not in (6, 13) else CRIMSON_HIGH
    for y in range(1, h - 1):
        px[1, y] = PAPER_WARM if y != 5 else CRIMSON_HIGH
        px[w - 2, y] = PAPER_WARM if y != 7 else CRIMSON_HIGH
    save_2x(img, "seal_vermilion.png")


def draw_sliders_and_scrollbars() -> None:
    # Slider track (12x6 -> 24x12)
    tr = new_px(12, 6)
    fill_rect(tr, 1, 1, 11, 5, (14, 19, 30, 255))
    fill_rect(tr, 1, 0, 11, 1, INK_OUTLINE)
    fill_rect(tr, 1, 5, 11, 6, GOLD_DARK)
    fill_rect(tr, 0, 1, 1, 5, INK_OUTLINE)
    fill_rect(tr, 11, 1, 12, 5, INK_OUTLINE)
    save_2x(tr, "slider_track.png")

    # Slider fill (jade + gold top edge)
    fl = new_px(12, 6)
    fill_rect(fl, 1, 1, 11, 5, JADE_MID)
    fill_rect(fl, 1, 1, 11, 2, JADE_HIGH)
    fill_rect(fl, 1, 4, 11, 5, JADE_DARK)
    fill_rect(fl, 1, 0, 11, 1, INK_OUTLINE)
    fill_rect(fl, 1, 5, 11, 6, INK_OUTLINE)
    fill_rect(fl, 0, 1, 1, 5, INK_OUTLINE)
    fill_rect(fl, 11, 1, 12, 5, INK_OUTLINE)
    save_2x(fl, "slider_fill.png")

    # Slider fill highlight (gold)
    fh = new_px(12, 6)
    fill_rect(fh, 1, 1, 11, 5, GOLD_MID)
    fill_rect(fh, 1, 1, 11, 2, GOLD_BRIGHT)
    fill_rect(fh, 1, 4, 11, 5, GOLD_DARK)
    fill_rect(fh, 1, 0, 11, 1, INK_OUTLINE)
    fill_rect(fh, 1, 5, 11, 6, INK_OUTLINE)
    fill_rect(fh, 0, 1, 1, 5, INK_OUTLINE)
    fill_rect(fh, 11, 1, 12, 5, INK_OUTLINE)
    save_2x(fh, "slider_fill_hl.png")

    # Diamond pixel slider grabber (9x9 -> 18x18)
    for fname, core, rim in [
        ("slider_grabber.png", PAPER_WARM, GOLD_MID),
        ("slider_grabber_hl.png", GOLD_BRIGHT, CRIMSON_HIGH),
    ]:
        g = new_px(9, 9)
        px = g.load()
        for y in range(9):
            for x in range(9):
                d = abs(x - 4) + abs(y - 4)
                if d == 4:
                    px[x, y] = INK_OUTLINE
                elif d == 3:
                    px[x, y] = rim
                elif d <= 2:
                    px[x, y] = core
        px[4, 3] = (255, 255, 255, 255)
        save_2x(g, fname)

    # Scrollbar track & grabbers (6x12 -> 12x24)
    st = new_px(6, 12)
    fill_rect(st, 1, 0, 5, 12, (12, 16, 26, 220))
    fill_rect(st, 0, 0, 1, 12, INK_OUTLINE)
    fill_rect(st, 5, 0, 6, 12, INK_OUTLINE)
    save_2x(st, "scroll_track.png")

    for fname, body, hi in [
        ("scroll_grabber.png", (62, 74, 94, 255), GOLD_DARK),
        ("scroll_grabber_hl.png", JADE_MID, GOLD_BRIGHT),
    ]:
        sg = new_px(6, 12)
        fill_rect(sg, 1, 1, 5, 11, body)
        fill_rect(sg, 1, 1, 5, 2, hi)
        fill_rect(sg, 1, 10, 5, 11, hi)
        fill_rect(sg, 0, 1, 1, 11, INK_OUTLINE)
        fill_rect(sg, 5, 1, 6, 11, INK_OUTLINE)
        fill_rect(sg, 1, 0, 5, 1, INK_OUTLINE)
        fill_rect(sg, 1, 11, 5, 12, INK_OUTLINE)
        save_2x(sg, fname)


def draw_pixel_icons() -> None:
    # 10x10 -> 20x20 crisp pixel counter-clockwise reset arrow
    pattern = [
        "....XXXX..",
        "..XX....X.",
        ".X.......X",
        "XXXX.....X",
        ".XX......X",
        ".........X",
        ".X......X.",
        "..XX..XX..",
        "....XX....",
        "..........",
    ]
    ico = new_px(10, 10)
    px = ico.load()
    for y, row in enumerate(pattern):
        for x, ch in enumerate(row):
            if ch == "X":
                px[x, y] = PAPER_WARM
    save_2x(ico, "reset_arrow_px.png")

    # 24x4 -> 48x8 ornamental gold pixel divider
    div = new_px(24, 4)
    dpx = div.load()
    for x in range(3, 21):
        dpx[x, 1] = GOLD_MID
        dpx[x, 2] = GOLD_DARK
    for cx in (1, 22):
        dpx[cx, 1] = GOLD_BRIGHT
        dpx[cx, 2] = GOLD_BRIGHT
        dpx[cx + 1, 1] = GOLD_MID
        dpx[cx - 1, 1] = GOLD_MID
    save_2x(div, "divider_px.png")


def main() -> None:
    draw_panel_lacquer("panel_lacquer.png", 24, LACQUER_DARK, GOLD_MID, GOLD_DARK, GOLD_BRIGHT, ornate_corners=True)
    draw_panel_lacquer("card_lacquer.png", 16, LACQUER_CARD, MUTED_BORDER, INK_OUTLINE, GOLD_MID, ornate_corners=False)
    draw_panel_lacquer("tooltip_box.png", 12, LACQUER_DARK, GOLD_MID, GOLD_DARK, GOLD_BRIGHT, ornate_corners=False)
    draw_panel_lacquer("confirm_banner.png", 16, (58, 22, 24, 248), GOLD_BRIGHT, CRIMSON_DARK, GOLD_BRIGHT, ornate_corners=False)

    draw_pixel_button("btn_normal.png", LACQUER_MID, LACQUER_LIGHT, LACQUER_DARK, MUTED_BORDER, GOLD_DARK)
    draw_pixel_button("btn_hover.png", LACQUER_LIGHT, (52, 68, 94, 255), LACQUER_MID, GOLD_MID, GOLD_BRIGHT)
    draw_pixel_button("btn_focus.png", LACQUER_LIGHT, (58, 74, 100, 255), LACQUER_MID, GOLD_BRIGHT, GOLD_BRIGHT, focus_ring=True)
    draw_pixel_button("btn_disabled.png", LACQUER_DIS, (24, 29, 38, 210), (12, 15, 22, 210), (54, 62, 74, 200), (54, 62, 74, 200))

    draw_pixel_button("btn_accent.png", CRIMSON_MID, CRIMSON_HIGH, CRIMSON_DARK, GOLD_MID, GOLD_BRIGHT)
    draw_pixel_button("btn_accent_hover.png", (178, 52, 50, 255), (234, 102, 86, 255), CRIMSON_DARK, GOLD_BRIGHT, GOLD_BRIGHT)
    draw_pixel_button("btn_accent_focus.png", (184, 54, 52, 255), (238, 108, 92, 255), CRIMSON_DARK, GOLD_BRIGHT, GOLD_BRIGHT, focus_ring=True)

    draw_pixel_button("btn_active.png", JADE_MID, JADE_HIGH, JADE_DARK, GOLD_MID, GOLD_BRIGHT)
    draw_pixel_button("btn_active_hover.png", (48, 122, 110, 255), (108, 204, 178, 255), JADE_DARK, GOLD_BRIGHT, GOLD_BRIGHT)
    draw_pixel_button("btn_active_focus.png", (52, 128, 115, 255), (114, 210, 184, 255), JADE_DARK, GOLD_BRIGHT, GOLD_BRIGHT, focus_ring=True)

    draw_seal_badge()
    draw_sliders_and_scrollbars()
    draw_pixel_icons()
    print(f"[OK] Generated {len(list(OUT_DIR.glob('*.png')))} pixel UI assets in {OUT_DIR}")


if __name__ == "__main__":
    main()
