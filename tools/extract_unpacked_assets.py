#!/usr/bin/env python3
"""Extract official unpacked Touhou portraits, sprite strips, and bullet sheets.

Reads strictly read-only from `z:\游戏素材\东方Project游戏解包内容` and writes compact PNG assets
into canonical `docs/ART_SLOTS.md` paths (portraits, codex, battle sprites, and codex animation
strips) with zero AI-generated artwork remaining.
"""

from __future__ import annotations

import json
import re
from pathlib import Path
from PIL import Image, ImageDraw

UNPACKED_ROOT = Path(r"z:\游戏素材\东方Project游戏解包内容")
REPO_ROOT = Path(__file__).resolve().parent.parent
PORTRAITS_DIR = REPO_ROOT / "assets" / "portraits"
CODEX_DIR = REPO_ROOT / "assets" / "codex"
HEROES_DIR = REPO_ROOT / "assets" / "sprites" / "heroes"
ENEMIES_DIR = REPO_ROOT / "assets" / "sprites" / "enemies"
CODEX_ANIMS_DIR = REPO_ROOT / "assets" / "sprites" / "codex_anims"
SPRITES_DIR = REPO_ROOT / "assets" / "sprites"

TH105_CHAR = UNPACKED_ROOT / "TH10.5 东方绯想天" / "character"
TH123_CHAR = UNPACKED_ROOT / "TH12.3 东方非想天则" / "character"
TH123_STAND = UNPACKED_ROOT / "TH12.3 东方非想天则" / "stand"
TH155_ACTOR = UNPACKED_ROOT / "TH15.5 东方凭依华" / "actor"
TH155_PIC = UNPACKED_ROOT / "TH15.5 东方凭依华" / "event" / "pic"


def load_th06_rgba(rgb_path: Path) -> Image.Image:
    im = Image.open(rgb_path).convert("RGBA")
    alpha_path = rgb_path.with_name(rgb_path.stem + "_a.png")
    if alpha_path.exists():
        im.putalpha(Image.open(alpha_path).convert("L"))
    return im


def fit_portrait(im: Image.Image, max_w: int = 320, max_h: int = 420, pixel_art: bool = False) -> Image.Image:
    im = im.convert("RGBA")
    bbox = im.getbbox()
    if bbox:
        im = im.crop(bbox)
    if pixel_art:
        scale = max(1, min(max_w // max(1, im.width), max_h // max(1, im.height), 4))
        return im.resize((im.width * scale, im.height * scale), Image.Resampling.NEAREST)
    ratio = min(float(max_w) / float(max(1, im.width)), float(max_h) / float(max(1, im.height)), 1.0)
    nw = max(1, int(round(im.width * ratio)))
    nh = max(1, int(round(im.height * ratio)))
    return im.resize((nw, nh), Image.Resampling.LANCZOS)


def natural_sort_key(p: Path) -> tuple:
    parts = re.split(r"(\d+)", p.stem.strip().lower())
    return tuple(int(x) if x.isdigit() else x for x in parts)


def find_action_frames(char_dir: Path, prefixes: list[str], max_frames: int = 8) -> list[Path]:
    if not char_dir.exists():
        return []
    all_pngs = sorted(char_dir.glob("*.png"), key=natural_sort_key)
    for pref in prefixes:
        pl = pref.lower()
        # Match exact prefix followed by digit(s) (optional trailing spaces before .png in TH10.5!)
        matched: list[Path] = []
        for f in all_pngs:
            stem = f.stem.strip()
            sl = stem.lower()
            if sl.startswith(pl):
                rest = sl[len(pl):].strip()
                if rest.isdigit():
                    matched.append(f)
        if matched:
            if len(matched) > max_frames:
                # Evenly sample up to max_frames preserving first & last frame
                idxs = [int(round(i * (len(matched) - 1) / float(max_frames - 1))) for i in range(max_frames)]
                matched = [matched[i] for i in idxs]
            return matched
    return []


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
    rel = "res://" + out_png.relative_to(REPO_ROOT).as_posix()
    return {
        "strip": rel,
        "frames": len(frames),
        "frame_w": cell_w,
        "frame_h": cell_h,
        "pivot_x": pivot_x,
        "pivot_y": pivot_y,
    }


def remove_ai_only_leftovers() -> None:
    # Akyuu has no playable/boss unpacked Touhou sprite; remove AI art so woodblock seal renders cleanly.
    for p in [
        PORTRAITS_DIR / "akyuu_select.png",
        PORTRAITS_DIR / "akyuu_select.png.import",
        CODEX_DIR / "hero_akyuu.png",
        CODEX_DIR / "hero_akyuu.png.import",
    ]:
        if p.exists():
            p.unlink()
            print(f"[DEL] Removed AI placeholder: {p.relative_to(REPO_ROOT)}")


def extract_portraits() -> None:
    PORTRAITS_DIR.mkdir(parents=True, exist_ok=True)
    CODEX_DIR.mkdir(parents=True, exist_ok=True)

    stg1_th07 = Image.open(UNPACKED_ROOT / "TH07 东方妖妖梦/ANM/ANM/stgenm/stg1enm.png").convert("RGBA")
    stg4_th07 = Image.open(UNPACKED_ROOT / "TH07 东方妖妖梦/ANM/ANM/stgenm/stg4enm.png").convert("RGBA")
    stg2_th06 = load_th06_rgba(UNPACKED_ROOT / "TH06 东方红魔乡/ST_DAT/stg2enm.png")

    # Canonical unpacked portrait loaders for all 27 characters + 2 basic enemies
    sources: dict[str, tuple[callable, bool]] = {
        # 14 TH12.3 Alphes/Tasofro standing portraits
        "youmu": (lambda: Image.open(TH123_STAND / "youmu.png"), False),
        "reimu": (lambda: Image.open(TH123_STAND / "reimu.png"), False),
        "marisa": (lambda: Image.open(TH123_STAND / "marisa.png"), False),
        "alice": (lambda: Image.open(TH123_STAND / "alice.png"), False),
        "sakuya": (lambda: Image.open(TH123_STAND / "sakuya.png"), False),
        "meiling": (lambda: Image.open(TH123_STAND / "meirin.png"), False),
        "reisen": (lambda: Image.open(TH123_STAND / "udonge.png"), False),
        "aya": (lambda: Image.open(TH123_STAND / "aya.png"), False),
        "sanae": (lambda: Image.open(TH123_STAND / "sanae.png"), False),
        "cirno": (lambda: Image.open(TH123_STAND / "chirno.png"), False),
        "patchouli": (lambda: Image.open(TH123_STAND / "patchouli.png"), False),
        "remilia": (lambda: Image.open(TH123_STAND / "remilia.png"), False),
        "yuyuko": (lambda: Image.open(TH123_STAND / "yuyuko.png"), False),
        "yukari": (lambda: Image.open(TH123_STAND / "yukari.png"), False),
        # 2 TH15.5 Tasofro standing portraits
        "mokou": (lambda: Image.open(TH155_PIC / "mokou" / "01.png"), False),
        "koishi": (lambda: Image.open(TH155_PIC / "koishi" / "01.png"), False),
        # Mainline Touhou official portraits
        "flandre": (lambda: load_th06_rgba(UNPACKED_ROOT / "TH06 东方红魔乡/ST_DAT/face12a.png"), False),
        "eirin": (lambda: Image.open(UNPACKED_ROOT / "TH08 东方永夜抄/ANM/ANM/face/st06/face_st06a.png"), False),
        "kaguya": (lambda: Image.open(UNPACKED_ROOT / "TH08 东方永夜抄/ANM/ANM/face/st07/face_st07a.png"), False),
        "satori": (lambda: Image.open(UNPACKED_ROOT / "TH11 东方地灵殿/ANM/ANM/face/enemy4/face04no.png"), False),
        "sunny_milk": (lambda: Image.open(UNPACKED_ROOT / "TH12.8 妖精大战争/ANM/ANM/face/face01/face01no.png"), False),
        "luna_child": (lambda: Image.open(UNPACKED_ROOT / "TH12.8 妖精大战争/ANM/ANM/face/face02/face02no.png"), False),
        "star_sapphire": (lambda: Image.open(UNPACKED_ROOT / "TH12.8 妖精大战争/ANM/ANM/face/face03/face03no.png"), False),
        "clownpiece": (lambda: Image.open(UNPACKED_ROOT / "TH15 东方绀珠传/ANM/ANM/face/enemy5/face05ct.png"), False),
        "larva": (lambda: Image.open(UNPACKED_ROOT / "TH16 东方天空璋/ANM/ANM/face/enemy1/face01ct.png"), False),
        # Classic STG pixel fairies (nearest upscale for crisp pixel portraits)
        "daiyousei": (lambda: stg2_th06.crop((0, 192, 48, 256)), True),
        "lily_white": (lambda: stg4_th07.crop((0, 192, 64, 256)), True),
        "lantern_spirit": (lambda: stg1_th07.crop((256, 0, 288, 32)), True),
        "ice_fairy": (lambda: stg1_th07.crop((0, 0, 32, 32)), True),
    }

    # Mapping from character key -> output destinations
    hero_select_keys = [
        "youmu", "reimu", "marisa", "alice", "koishi", "sakuya",
        "mokou", "meiling", "reisen", "aya", "sanae",
    ]
    codex_targets: list[tuple[str, str]] = [
        ("hero_youmu.png", "youmu"),
        ("hero_reimu.png", "reimu"),
        ("hero_marisa.png", "marisa"),
        ("hero_alice.png", "alice"),
        ("hero_koishi.png", "koishi"),
        ("hero_sakuya.png", "sakuya"),
        ("hero_mokou.png", "mokou"),
        ("hero_meiling.png", "meiling"),
        ("hero_reisen.png", "reisen"),
        ("hero_aya.png", "aya"),
        ("hero_sanae.png", "sanae"),
        ("enemy_lantern_spirit.png", "lantern_spirit"),
        ("enemy_ice_fairy.png", "ice_fairy"),
        ("enemy_cirno.png", "cirno"),
        ("enemy_daiyousei.png", "daiyousei"),
        ("enemy_sunny_milk.png", "sunny_milk"),
        ("enemy_luna_child.png", "luna_child"),
        ("enemy_star_sapphire.png", "star_sapphire"),
        ("enemy_lily_white.png", "lily_white"),
        ("boss_clownpiece.png", "clownpiece"),
        ("enemy_larva.png", "larva"),
        ("boss_youmu.png", "youmu"),
        ("boss_reimu.png", "reimu"),
        ("boss_flandre.png", "flandre"),
        ("boss_remilia.png", "remilia"),
        ("boss_satori.png", "satori"),
        ("boss_yuyuko.png", "yuyuko"),
        ("boss_patchouli.png", "patchouli"),
        ("boss_eirin.png", "eirin"),
        ("boss_kaguya.png", "kaguya"),
        ("boss_yukari.png", "yukari"),
    ]

    cached: dict[str, Image.Image] = {}
    for key, (loader, is_px) in sources.items():
        cached[key] = fit_portrait(loader(), 320, 420, pixel_art=is_px)

    for key in hero_select_keys:
        out = PORTRAITS_DIR / f"{key}_select.png"
        cached[key].save(out, format="PNG", optimize=True)

    for fname, key in codex_targets:
        out = CODEX_DIR / fname
        cached[key].save(out, format="PNG", optimize=True)

    # Save visual audit contact sheet in gitignored artifacts/
    items = list(cached.items())
    cols, cw, ch = 6, 150, 190
    rows = (len(items) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * cw, rows * ch), (242, 232, 212, 255))
    draw = ImageDraw.Draw(sheet)
    for idx, (key, im) in enumerate(items):
        r, c = divmod(idx, cols)
        thumb = im.copy()
        thumb.thumbnail((cw - 14, ch - 30), Image.Resampling.LANCZOS)
        sheet.paste(thumb, (c * cw + (cw - thumb.width) // 2, r * ch + 22), thumb)
        draw.text((c * cw + 6, r * ch + 4), key, fill=(38, 28, 22, 255))
    artifacts_dir = REPO_ROOT / "artifacts"
    artifacts_dir.mkdir(exist_ok=True)
    sheet.save(artifacts_dir / "_all_unpacked_portraits_contact.png")
    print(f"[OK] Unpacked portraits written: {len(hero_select_keys)} select + {len(codex_targets)} codex (0 AI art)")


def extract_char_states(char_dir: Path, out_dir: Path, prefix_name: str, target_h: int = 84) -> dict[str, dict]:
    state_candidates = {
        "idle": ["stand"],
        "walk": ["walkFront", "walkBack"],
        "dash": ["dashFront", "dashFrontLoop", "test_dashFront"],
        "attack": ["attackAa", "attackA", "atkFront", "atkMid", "test_atkMid", "attackBa"],
        "shot": ["shotAa", "shotA", "shotAc", "shotNormal", "shotFront", "test_shotLow", "attackBa", "attackB"],
        "spell": ["spellAa", "spellA", "spellB", "spellCall", "attackCa", "attackC"],
        "hit": ["hitUpper", "hitUnder", "damageUpper", "damageBody", "test_damageUpper", "test_damageBody"],
        "death": ["down", "test_down"],
    }
    meta: dict[str, dict] = {}
    for st_name, prefs in state_candidates.items():
        frames = find_action_frames(char_dir, prefs, max_frames=8)
        if not frames:
            continue
        out_png = out_dir / f"{prefix_name}_{st_name}.png"
        meta[st_name] = pack_sequence(frames, out_png, target_h=target_h)
    return meta


def extract_heroes_and_codex_anims() -> dict:
    manifest: dict[str, dict] = {}

    # 1. Playable heroes (Youmu & Reimu) -> full 8-state strips in assets/sprites/heroes/ (96px tall for BattleView)
    y_meta = extract_char_states(TH105_CHAR / "youmu", HEROES_DIR, "youmu", target_h=96)
    (HEROES_DIR / "youmu_meta.json").write_text(json.dumps(y_meta, indent=2) + "\n", encoding="utf-8")
    r_meta = extract_char_states(TH105_CHAR / "reimu", HEROES_DIR, "reimu", target_h=96)
    (HEROES_DIR / "reimu_meta.json").write_text(json.dumps(r_meta, indent=2) + "\n", encoding="utf-8")

    manifest["hero_youmu"] = {"kind": "hero", "states": y_meta}
    manifest["boss_youmu"] = {"kind": "boss", "states": y_meta}
    manifest["hero_reimu"] = {"kind": "hero", "states": r_meta}
    manifest["boss_reimu"] = {"kind": "boss", "states": r_meta}

    # 2. Other fighting-game characters (TH10.5 / TH12.3 / TH15.5) -> compact 76px strips for Codex showcase
    fg_specs: list[tuple[str, str, str, Path]] = [
        ("hero_marisa", "hero", "marisa", TH105_CHAR / "marisa"),
        ("hero_alice", "hero", "alice", TH105_CHAR / "alice"),
        ("hero_sakuya", "hero", "sakuya", TH105_CHAR / "sakuya"),
        ("hero_meiling", "hero", "meiling", TH123_CHAR / "meirin"),
        ("hero_reisen", "hero", "reisen", TH105_CHAR / "udonge"),
        ("hero_aya", "hero", "aya", TH105_CHAR / "aya"),
        ("hero_sanae", "hero", "sanae", TH123_CHAR / "sanae"),
        ("hero_mokou", "hero", "mokou", TH155_ACTOR / "mokou"),
        ("hero_koishi", "hero", "koishi", TH155_ACTOR / "koishi"),
        ("enemy_cirno", "elite", "cirno", TH123_CHAR / "chirno"),
        ("boss_patchouli", "boss", "patchouli", TH105_CHAR / "patchouli"),
        ("boss_remilia", "boss", "remilia", TH105_CHAR / "remilia"),
        ("boss_yuyuko", "boss", "yuyuko", TH105_CHAR / "yuyuko"),
        ("boss_yukari", "boss", "yukari", TH105_CHAR / "yukari"),
    ]
    for entry_id, kind, slug, src_dir in fg_specs:
        st = extract_char_states(src_dir, CODEX_ANIMS_DIR / slug, slug, target_h=76)
        manifest[entry_id] = {"kind": kind, "states": st}

    print(f"[OK] Extracted fighting-game animation sets: {len(manifest)} entries")
    return manifest


def extract_enemies(manifest: dict) -> None:
    stg1 = Image.open(UNPACKED_ROOT / "TH07 东方妖妖梦" / "ANM" / "ANM" / "stgenm" / "stg1enm.png").convert("RGBA")
    stg4 = Image.open(UNPACKED_ROOT / "TH07 东方妖妖梦" / "ANM" / "ANM" / "stgenm" / "stg4enm.png").convert("RGBA")
    stg2_th06 = load_th06_rgba(UNPACKED_ROOT / "TH06 东方红魔乡/ST_DAT/stg2enm.png")
    ENEMIES_DIR.mkdir(parents=True, exist_ok=True)

    # 1. Lantern spirit: swirling spirit row 0 right half (4 frames of 32x32)
    spirit_strip = stg1.crop((256, 0, 384, 32))
    spirit_path = ENEMIES_DIR / "enemy_lantern_spirit_strip.png"
    spirit_strip.save(spirit_path, format="PNG", optimize=True)

    # 2. Ice fairy: winged winter fairy row 0 left half (x=0..128, y=0..32 -> 4 frames of 32x32)
    fairy_strip = stg1.crop((0, 0, 128, 32))
    fairy_path = ENEMIES_DIR / "enemy_ice_fairy_strip.png"
    fairy_strip.save(fairy_path, format="PNG", optimize=True)

    # 3. Daiyousei: TH06 stg2enm bottom-left (2 frames of 48x64)
    dai_strip = stg2_th06.crop((0, 192, 96, 256))
    dai_path = ENEMIES_DIR / "enemy_daiyousei_strip.png"
    dai_strip.save(dai_path, format="PNG", optimize=True)

    # 4. Lily White: TH07 stg4enm bottom-left (1 frame of 64x64)
    lily_strip = stg4.crop((0, 192, 64, 256))
    lily_path = ENEMIES_DIR / "enemy_lily_white_strip.png"
    lily_strip.save(lily_path, format="PNG", optimize=True)

    # 5. Cirno elite: TH12.3 stand 6 frames for battle strip
    c_dir = TH123_CHAR / "chirno"
    c_meta = pack_sequence([c_dir / f"stand00{i}.png" for i in range(6)], ENEMIES_DIR / "enemy_cirno_strip.png", 78)

    y_meta = json.loads((HEROES_DIR / "youmu_meta.json").read_text(encoding="utf-8"))["idle"]
    r_meta = json.loads((HEROES_DIR / "reimu_meta.json").read_text(encoding="utf-8"))["idle"]

    enemies_meta = {
        "enemy_lantern_spirit": {
            "strip": "res://assets/sprites/enemies/enemy_lantern_spirit_strip.png",
            "frames": 4, "frame_w": 32, "frame_h": 32, "scale": 1.35,
        },
        "enemy_ice_fairy": {
            "strip": "res://assets/sprites/enemies/enemy_ice_fairy_strip.png",
            "frames": 4, "frame_w": 32, "frame_h": 32, "scale": 1.5,
        },
        "enemy_daiyousei": {
            "strip": "res://assets/sprites/enemies/enemy_daiyousei_strip.png",
            "frames": 2, "frame_w": 48, "frame_h": 64, "scale": 1.15,
        },
        "enemy_lily_white": {
            "strip": "res://assets/sprites/enemies/enemy_lily_white_strip.png",
            "frames": 1, "frame_w": 64, "frame_h": 64, "scale": 1.15,
        },
        "enemy_cirno": {
            "strip": "res://assets/sprites/enemies/enemy_cirno_strip.png",
            "frames": c_meta["frames"], "frame_w": c_meta["frame_w"], "frame_h": c_meta["frame_h"], "scale": 0.9,
        },
        "boss_youmu": {
            "strip": "res://assets/sprites/heroes/youmu_idle.png",
            "frames": y_meta["frames"], "frame_w": y_meta["frame_w"], "frame_h": y_meta["frame_h"], "scale": 1.05,
        },
        "boss_reimu": {
            "strip": "res://assets/sprites/heroes/reimu_idle.png",
            "frames": r_meta["frames"], "frame_w": r_meta["frame_w"], "frame_h": r_meta["frame_h"], "scale": 1.05,
        },
    }
    (ENEMIES_DIR / "enemies_meta.json").write_text(json.dumps(enemies_meta, indent=2) + "\n", encoding="utf-8")

    # Register STG enemies into codex animation manifest too
    for eid, kind in [
        ("enemy_lantern_spirit", "enemy"),
        ("enemy_ice_fairy", "enemy"),
        ("enemy_daiyousei", "enemy"),
        ("enemy_lily_white", "enemy"),
    ]:
        info = enemies_meta[eid]
        st_entry = {
            "strip": info["strip"],
            "frames": info["frames"],
            "frame_w": info["frame_w"],
            "frame_h": info["frame_h"],
            "pivot_x": info["frame_w"] * 0.5,
            "pivot_y": info["frame_h"] * 0.52,
        }
        manifest[eid] = {"kind": kind, "states": {"idle": st_entry, "walk": st_entry}}

    (SPRITES_DIR / "codex_anims_manifest.json").write_text(
        json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8"
    )
    print(f"[OK] Enemies & codex_anims_manifest.json saved ({len(manifest)} entries)")


def extract_bullets() -> None:
    etama = Image.open(UNPACKED_ROOT / "TH07 东方妖妖梦" / "ANM" / "ANM" / "etama" / "etama.png").convert("RGBA")
    SPRITES_DIR.mkdir(parents=True, exist_ok=True)
    # Verified pixel coordinates on TH07 256x256 etama.png (all white-tintable rightmost columns):
    crops = {
        "bullet_scale_white.png": (240, 16, 256, 32),        # 16x16 arrowhead / wind scale
        "bullet_orb_white.png": (240, 48, 256, 64),          # 16x16 classic Touhou round orb
        "bullet_rice_white.png": (240, 64, 256, 80),         # 16x16 rice / needle / flame pellet
        "bullet_kunai_white.png": (240, 80, 256, 96),        # 16x16 kunai / talisman dart
        "bullet_blade_white.png": (240, 96, 256, 112),       # 16x16 sword-qi / ice crystal blade
        "bullet_big_orb_white.png": (224, 112, 256, 144),    # 32x32 giant glowing orb (Dream Seal / Master Spark)
        "bullet_knife_white.png": (224, 144, 256, 176),      # 32x32 Sakuya throwing knife
        "bullet_butterfly_white.png": (224, 176, 256, 208),  # 32x32 Yuyuko / Yukari ghost butterfly
        "bullet_star_white.png": (224, 208, 256, 240),       # 32x32 Marisa / Koishi / Sanae starlight burst
    }
    extracted: dict[str, Image.Image] = {}
    for fname, box in crops.items():
        im = etama.crop(box)
        im.save(SPRITES_DIR / fname, format="PNG", optimize=True)
        extracted[fname] = im

    # Compact 16x16 reference sheet (orb white, orb green, kunai white, blade white)
    sheet = Image.new("RGBA", (64, 16), (0, 0, 0, 0))
    sheet.paste(extracted["bullet_orb_white.png"], (0, 0), extracted["bullet_orb_white.png"])
    g_orb = etama.crop((160, 48, 176, 64))
    sheet.paste(g_orb, (16, 0), g_orb)
    sheet.paste(extracted["bullet_kunai_white.png"], (32, 0), extracted["bullet_kunai_white.png"])
    sheet.paste(extracted["bullet_blade_white.png"], (48, 0), extracted["bullet_blade_white.png"])
    sheet.save(SPRITES_DIR / "bullets_sheet.png", format="PNG", optimize=True)

    # Authentic signature player projectiles & objects for our two playable heroes (Reimu & Youmu):
    th07_reimu = Image.open(UNPACKED_ROOT / "TH07 东方妖妖梦/ANM/ANM/player/player00.png").convert("RGBA")
    th08_youmu = Image.open(UNPACKED_ROOT / "TH08 东方永夜抄/ANM/ANM/player/player03.png").convert("RGBA")

    def pad_square(im: Image.Image) -> Image.Image:
        s = max(im.width, im.height)
        sq = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        sq.paste(im, ((s - im.width) // 2, (s - im.height) // 2), im)
        return sq

    # 1. Reimu official red-and-white Ofuda talisman (TH10.5 bulletA000, rotated CCW so leading edge points UP)
    r_ofuda_raw = Image.open(TH105_CHAR / "reimu" / "bulletA000.png").convert("RGBA")
    bb = r_ofuda_raw.getbbox()
    if bb:
        r_ofuda_raw = r_ofuda_raw.crop(bb)
    pad_square(r_ofuda_raw.transpose(Image.Transpose.ROTATE_90)).save(HEROES_DIR / "reimu_ofuda.png", format="PNG", optimize=True)

    # 2. Reimu official Yin-Yang orb (TH07 player00.png) & crimson Barrier mandala (TH07 player00.png)
    th07_reimu.crop((128, 16, 144, 32)).save(HEROES_DIR / "reimu_yinyang.png", format="PNG", optimize=True)
    th07_reimu.crop((128, 128, 256, 256)).save(HEROES_DIR / "reimu_barrier.png", format="PNG", optimize=True)

    # 3. Youmu official cyan-white crescent sword-wave (TH08 player03.png, rotated CCW so arc leads UP)
    y_wave_raw = th08_youmu.crop((0, 240, 48, 256))
    bb2 = y_wave_raw.getbbox()
    if bb2:
        y_wave_raw = y_wave_raw.crop(bb2)
    pad_square(y_wave_raw.transpose(Image.Transpose.ROTATE_90)).save(HEROES_DIR / "youmu_sword_wave.png", format="PNG", optimize=True)

    # 4. Youmu official Myon half-phantom (TH08 player03.png)
    th08_youmu.crop((0, 192, 32, 224)).save(HEROES_DIR / "youmu_myon.png", format="PNG", optimize=True)

    print(f"[OK] Bullets extracted: {len(crops)} shapes + Reimu(ofuda/yinyang/barrier) + Youmu(sword_wave/myon)")


if __name__ == "__main__":
    remove_ai_only_leftovers()
    extract_portraits()
    manifest = extract_heroes_and_codex_anims()
    extract_enemies(manifest)
    extract_bullets()
