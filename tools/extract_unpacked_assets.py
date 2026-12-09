#!/usr/bin/env python3
"""Extract lightweight, aligned sprite strips & Touhou bullet sheets from unpacked Touhou assets.

Reads strictly read-only from `z:\游戏素材\东方Project游戏解包内容` and writes compact PNG strips
into the canonical `docs/ART_SLOTS.md` paths so the game plays immediately with authentic Touhou
sprites & danmaku and seamlessly hot-swaps when custom pixel art replaces those files later.
"""

from __future__ import annotations

import json
from pathlib import Path
from PIL import Image

UNPACKED_ROOT = Path(r"z:\游戏素材\东方Project游戏解包内容")
REPO_ROOT = Path(__file__).resolve().parent.parent
HEROES_DIR = REPO_ROOT / "assets" / "sprites" / "heroes"
ENEMIES_DIR = REPO_ROOT / "assets" / "sprites" / "enemies"
SPRITES_DIR = REPO_ROOT / "assets" / "sprites"


def pack_sequence(frame_paths: list[Path], out_png: Path, target_h: int = 96) -> dict:
    frames: list[Image.Image] = []
    for fp in frame_paths:
        if not fp.exists():
            raise FileNotFoundError(f"Missing unpacked frame: {fp}")
        im = Image.open(fp).convert("RGBA")
        bbox = im.getbbox()
        if bbox:
            im = im.crop(bbox)
        frames.append(im)

    max_w = max(im.width for im in frames)
    max_h = max(im.height for im in frames)
    scale = min(1.0, float(target_h) / float(max(1, max_h)))
    cell_w = max(16, int(round(max_w * scale)))
    cell_h = max(16, int(round(max_h * scale)))

    sheet = Image.new("RGBA", (cell_w * len(frames), cell_h), (0, 0, 0, 0))
    torso_xs: list[float] = []
    for i, im in enumerate(frames):
        nw = max(1, int(round(im.width * scale)))
        nh = max(1, int(round(im.height * scale)))
        resized = im.resize((nw, nh), Image.Resampling.NEAREST)
        px = i * cell_w + (cell_w - nw) // 2
        py = cell_h - nh  # bottom-aligned feet baseline
        sheet.paste(resized, (px, py), resized)
        # Measure horizontal center-of-mass of upper torso/head (y 15%..55%) so long weapons don't pull hitbox off-center
        alpha = resized.getchannel("A")
        w_sum = 0.0
        wx_sum = 0.0
        y0 = int(nh * 0.12)
        y1 = max(y0 + 1, int(nh * 0.55))
        for yy in range(y0, y1):
            for xx in range(nw):
                a_val = alpha.getpixel((xx, yy))
                if a_val > 32:
                    w_sum += a_val
                    wx_sum += a_val * ((cell_w - nw) * 0.5 + xx)
        if w_sum > 0.0:
            torso_xs.append(wx_sum / w_sum)

    pivot_x = round(sum(torso_xs) / len(torso_xs), 2) if torso_xs else cell_w * 0.5
    pivot_y = round(cell_h * 0.56, 2)
    out_png.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_png, format="PNG", optimize=True)
    return {"frames": len(frames), "frame_w": cell_w, "frame_h": cell_h, "pivot_x": pivot_x, "pivot_y": pivot_y}


def extract_heroes() -> None:
    th105 = UNPACKED_ROOT / "TH10.5 东方绯想天" / "character"
    # Youmu
    y_dir = th105 / "youmu"
    y_meta = {
        "idle": pack_sequence([y_dir / f"stand00{i}.png" for i in range(8)], HEROES_DIR / "youmu_idle.png", 96),
        "walk": pack_sequence([y_dir / f"walkFront00{i}.png" for i in range(8)], HEROES_DIR / "youmu_walk.png", 96),
        "dash": pack_sequence([y_dir / f"dashFront00{i}.png" for i in range(4)], HEROES_DIR / "youmu_dash.png", 96),
    }
    (HEROES_DIR / "youmu_meta.json").write_text(json.dumps(y_meta, indent=2) + "\n", encoding="utf-8")

    # Reimu (note space before .png on stand/walkFront in TH10.5 dump!)
    r_dir = th105 / "reimu"
    r_stand = [r_dir / f"stand00{i} .png" for i in range(8)]
    r_walk = [r_dir / f"walkFront00{i} .png" for i in range(8)]
    r_dash = [r_dir / f"dashFront00{i}.png" for i in range(4)]
    r_meta = {
        "idle": pack_sequence(r_stand, HEROES_DIR / "reimu_idle.png", 96),
        "walk": pack_sequence(r_walk, HEROES_DIR / "reimu_walk.png", 96),
        "dash": pack_sequence(r_dash, HEROES_DIR / "reimu_dash.png", 96),
    }
    (HEROES_DIR / "reimu_meta.json").write_text(json.dumps(r_meta, indent=2) + "\n", encoding="utf-8")
    print("[OK] Heroes extracted: youmu, reimu")


def extract_enemies() -> None:
    stg1 = Image.open(UNPACKED_ROOT / "TH07 东方妖妖梦" / "ANM" / "ANM" / "stgenm" / "stg1enm.png").convert("RGBA")
    ENEMIES_DIR.mkdir(parents=True, exist_ok=True)

    # 1. Lantern spirit: swirling spirit row 0 right half (x=256..384, y=0..32 -> 4 frames of 32x32)
    spirit_strip = stg1.crop((256, 0, 384, 32))
    spirit_strip.save(ENEMIES_DIR / "enemy_lantern_spirit_strip.png", format="PNG", optimize=True)

    # 2. Ice fairy: blue-hat fairy row 0 left half (x=0..128, y=0..32 -> 4 frames of 32x32)
    fairy_strip = stg1.crop((0, 0, 128, 32))
    fairy_strip.save(ENEMIES_DIR / "enemy_ice_fairy_strip.png", format="PNG", optimize=True)

    # 3. Cirno miniboss from TH12.3
    c_dir = UNPACKED_ROOT / "TH12.3 东方非想天则" / "character" / "chirno"
    c_meta = pack_sequence([c_dir / f"stand00{i}.png" for i in range(6)], ENEMIES_DIR / "enemy_cirno_strip.png", 88)

    enemies_meta = {
        "enemy_lantern_spirit": {"strip": "res://assets/sprites/enemies/enemy_lantern_spirit_strip.png", "frames": 4, "frame_w": 32, "frame_h": 32, "scale": 1.35},
        "enemy_ice_fairy": {"strip": "res://assets/sprites/enemies/enemy_ice_fairy_strip.png", "frames": 4, "frame_w": 32, "frame_h": 32, "scale": 1.50},
        "enemy_cirno": {"strip": "res://assets/sprites/enemies/enemy_cirno_strip.png", "frames": c_meta["frames"], "frame_w": c_meta["frame_w"], "frame_h": c_meta["frame_h"], "scale": 0.90},
        "boss_youmu": {"strip": "res://assets/sprites/heroes/youmu_idle.png", "frames": 8, "frame_w": 96, "frame_h": 96, "scale": 1.05},
        "boss_reimu": {"strip": "res://assets/sprites/heroes/reimu_idle.png", "frames": 8, "frame_w": 96, "frame_h": 96, "scale": 1.05},
    }
    # Fill exact hero frame_w/h for boss entries
    y_m = json.loads((HEROES_DIR / "youmu_meta.json").read_text(encoding="utf-8"))["idle"]
    r_m = json.loads((HEROES_DIR / "reimu_meta.json").read_text(encoding="utf-8"))["idle"]
    enemies_meta["boss_youmu"]["frame_w"] = y_m["frame_w"]
    enemies_meta["boss_youmu"]["frame_h"] = y_m["frame_h"]
    enemies_meta["boss_reimu"]["frame_w"] = r_m["frame_w"]
    enemies_meta["boss_reimu"]["frame_h"] = r_m["frame_h"]

    (ENEMIES_DIR / "enemies_meta.json").write_text(json.dumps(enemies_meta, indent=2) + "\n", encoding="utf-8")
    print("[OK] Enemies extracted: lantern_spirit, ice_fairy, cirno, boss_youmu, boss_reimu")


def extract_bullets() -> None:
    etama = Image.open(UNPACKED_ROOT / "TH07 东方妖妖梦" / "ANM" / "ANM" / "etama" / "etama.png").convert("RGBA")
    SPRITES_DIR.mkdir(parents=True, exist_ok=True)
    # Save crisp Touhou etama white-tinted medium orb (col 7, row y=112..144 -> 32x32)
    # and crisp small orb (col 15, row y=48..64 -> 16x16 upscaled 2x Nearest to 32x32)
    # plus throwing knife / talisman (col 7, y=144..176 -> 32x32)
    orb_white = etama.crop((224, 112, 256, 144))
    orb_white.save(SPRITES_DIR / "bullet_orb_white.png", format="PNG", optimize=True)

    knife_white = etama.crop((224, 144, 256, 176))
    knife_white.save(SPRITES_DIR / "bullet_knife_white.png", format="PNG", optimize=True)

    # Also keep full etama.png copy as bullets_sheet.png (only ~18 KB!)
    etama.save(SPRITES_DIR / "bullets_sheet.png", format="PNG", optimize=True)
    print("[OK] Bullets extracted from TH07 etama.png")


if __name__ == "__main__":
    extract_heroes()
    extract_enemies()
    extract_bullets()
