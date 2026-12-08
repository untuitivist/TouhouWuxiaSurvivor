#!/usr/bin/env python3
"""Batch character portrait generator & Feishu Base attachment uploader.

Reads OpenAI-compatible image-only credentials from ~/.imagegen.env (NEVER commits
keys to repo, NEVER calls chat/text endpoints — strictly POST /images/edits).

For each character defined in docs/COSTUME_BIBLE.md:
  1. Calls /images/edits with the style-locked anchor portrait
     (assets/portraits/youmu_select.png or assets/portraits/reimu_select.png)
     at 1024x1536 using gpt-image-2.6-sunburst.
  2. Saves raw generation to artifacts/portraits_raw/<entry_id>_raw.png.
  3. Extracts clean transparency (native alpha if returned, else corner flood-fill
     chroma cutout with outline-safe fringe cleanup).
  4. Normalizes to 845x1221 RGBA transparent PNG with unified feet baseline y=1203
     (matching youmu_select.png & reimu_select.png):
       - hero_* -> assets/portraits/<short>_select.png (845x1221)
       - boss_* / enemy_* -> artifacts/portraits_845/<entry_id>.png (845x1221)
  5. Exports 320x400 RGBA transparent codex portrait to assets/codex/<entry_id>.png
     (matching docs/ART_SLOTS.md so CodexCatalog hot-loads it automatically).
  6. Uploads the 845x1221 portrait PNG to Feishu Base `残卷录图鉴总表`
     (`立绘附件` attachment column), serialized with a lock to avoid Base 1254291
     concurrent write conflicts and checking existing cells to prevent duplicates.

Usage:
  python tools/batch_portraits.py --only hero_youmu,hero_reimu,hero_marisa
  python tools/batch_portraits.py --workers 2
  python tools/batch_portraits.py --upload-only
"""

from __future__ import annotations

import argparse
import base64
from collections import deque
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass
from datetime import datetime
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
import uuid

import numpy as np
from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
CONFIG_PATH = REPO_ROOT / "tools" / "feishu_config.json"
ARTIFACTS_DIR = REPO_ROOT / "artifacts"
RAW_DIR = ARTIFACTS_DIR / "portraits_raw"
FULL_845_DIR = ARTIFACTS_DIR / "portraits_845"
UPLOAD_STAGE_DIR = ARTIFACTS_DIR / "feishu_upload_stage"
STATE_PATH = ARTIFACTS_DIR / "batch_portraits_state.json"
LOG_PATH = ARTIFACTS_DIR / "batch_portraits.log"

YOUMU_ANCHOR = REPO_ROOT / "assets" / "portraits" / "youmu_select.png"
REIMU_ANCHOR = REPO_ROOT / "assets" / "portraits" / "reimu_select.png"

ATTACHMENT_FIELD_NAME = "立绘附件"
CANVAS_W = 845
CANVAS_H = 1221
FEET_BASELINE_Y = 1203
TOP_MARGIN_Y = 48
SIDE_MARGIN_X = 36
CODEX_W = 320
CODEX_H = 400

LOG_LOCK = threading.Lock()
STATE_LOCK = threading.Lock()
FEISHU_LOCK = threading.Lock()


@dataclass(frozen=True)
class CharacterSpec:
    entry_id: str
    short_name: str
    cn_name: str
    anchor: str  # "youmu" or "reimu"
    bg_hex: str  # fallback chroma color contrasting the outfit
    bg_name: str
    existing_portrait: str | None = None  # relative path if already finalized
    extra_feishu_ids: tuple[str, ...] = ()
    costume_prompt: str = ""
    must_avoid: str = ""
    target_height_ratio: float = 0.90  # fraction of (FEET_BASELINE_Y - TOP_MARGIN_Y)


# Ordered by 2026 popularity / development priority (Top 10 first, then remaining heroes, bosses, fairies)
CHARACTER_SPECS: list[CharacterSpec] = [
    # --- Already finalized anchors (upload only; never regenerated) ---
    CharacterSpec(
        entry_id="hero_youmu",
        short_name="youmu",
        cn_name="魂魄妖梦",
        anchor="youmu",
        bg_hex="#FF00FF",
        bg_name="magenta",
        existing_portrait="assets/portraits/youmu_select.png",
        extra_feishu_ids=("boss_youmu",),
    ),
    CharacterSpec(
        entry_id="hero_reimu",
        short_name="reimu",
        cn_name="博丽灵梦",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="bright neon green",
        existing_portrait="assets/portraits/reimu_select.png",
        extra_feishu_ids=("boss_reimu",),
    ),
    # --- Priority 1: Remaining 2026 Top 10 & Core Heroes ---
    CharacterSpec(
        entry_id="hero_marisa",
        short_name="marisa",
        cn_name="雾雨魔理沙",
        anchor="youmu",
        bg_hex="#FF00FF",
        bg_name="solid flat magenta",
        costume_prompt=(
            "Kirisame Marisa reimagined as an independent wandering wuxia star-errant. "
            "Golden blonde long hair with a single braid over her left shoulder, cheeky confident smile, "
            "wearing a large wide-brimmed pointed black cloth traveler hat tied with a crisp white ribbon. "
            "Fitted charcoal-black (#26242E) wuxia short waistcoat with warm gold (#F0C652) piping and black-and-gold neck bow "
            "over loose white cotton sleeves rolled to the forearms. Knee-length black martial skirt covered in front by a "
            "white thick-cloth multi-pocket apron (#F4F1E8) with corners of ancient thread-bound martial scrolls peeking from pockets. "
            "Black stockings and sturdy black lace-up short boots. "
            "An octagonal bronze mini-Hakkero furnace (#C48248) engraved with bagua patterns hangs at her waist, "
            "and she rests a long bamboo-wood starfire broomstaff over one shoulder."
        ),
        must_avoid="No court gown, no heavy armor, no green jade tunic, no red shrine bow, no katana.",
        target_height_ratio=0.92,
    ),
    CharacterSpec(
        entry_id="hero_koishi",
        short_name="koishi",
        cn_name="古明地恋",
        anchor="reimu",
        bg_hex="#FF00FF",
        bg_name="solid flat magenta",
        costume_prompt=(
            "Komeiji Koishi reimagined as an ethereal wandering subterranean ink-sect maiden. "
            "Messy short pale-green hair, dreamy serene smile, wearing her iconic dark charcoal (#24232B) "
            "droopy-brimmed round hat wrapped with a bright sunny-yellow (#F0D060) ribbon. "
            "Tender mint-green (#7CC78A) collared wuxia short jacket with two yellow jade diamond frog buttons "
            "and slightly long sleeves covering half her palms. Deep forest-green (#2E4A3E) knee-length skirt with subtle diamond weave, "
            "short white socks and round-toe black cloth shoes. "
            "Crucial signature: a CLOSED slate-blue jade third eye (#5A7FA3) hanging on her chest, with slender red and blue cords "
            "twining gracefully like vine tendrils around her arms and waist."
        ),
        must_avoid="Do not open the third eye, no red shrine maiden outfit, no armor, no katana.",
        target_height_ratio=0.86,
    ),
    CharacterSpec(
        entry_id="boss_flandre",
        short_name="flandre",
        cn_name="芙兰朵露·斯卡蕾特",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Flandre Scarlet reimagined as a dangerous playful crimson-sect hidden prodigy. "
            "Bright golden blonde (#F2D06B) short hair with a playful side ponytail on the left, mischievous glowing red eyes, "
            "wearing a tilted white-lace mob cap with a red ribbon. "
            "Deep berry-crimson (#C43045) fitted short wuxia bodice vest with antique gold buttons and gold cross-lacing "
            "over ivory-white (#F5F0E6) puffed short sleeves and a bright yellow neckerchief. "
            "Deep crimson pleated knee-length short skirt, white socks, red strap shoes. "
            "Crucial signature: her iconic black branching wings studded with SEVEN glowing rainbow diamond crystal pendants "
            "spreading symmetrically behind her, holding the flame-wreathed branching crimson wand/lance Laevateinn."
        ),
        must_avoid="Do not give her bat wings (use crystal wings only), no long floor skirt, no green jade martial outfit.",
        target_height_ratio=0.86,
    ),
    CharacterSpec(
        entry_id="boss_remilia",
        short_name="remilia",
        cn_name="蕾米莉亚·斯卡蕾特",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Remilia Scarlet reimagined as a regal diminutive western-region Scarlet Sect grandmaster. "
            "Pale ice-blue short bob hair, proud crimson eyes, wearing a white lace mob-cap coronet tied with crimson ribbons. "
            "Wearing a short high-collared crimson mantle (#B82936) embroidered with antique gold (#E2B75B) and fastened with a blood-jade brooch "
            "over an ornate misty-pink (#F0D5DC) cross-collar flowing wuxia gown with crimson ribbon bows and delicate white lace underskirt hem. "
            "White socks and crimson laced soft shoes. "
            "Crucial signature: large sleek pitch-black (#241E26) bat wings unfurled behind her, holding the gleaming crimson spear Gungnir diagonally."
        ),
        must_avoid="No rainbow crystal wings, no short modern skirt, no shrine sleeves.",
        target_height_ratio=0.88,
    ),
    CharacterSpec(
        entry_id="hero_sakuya",
        short_name="sakuya",
        cn_name="十六夜咲夜",
        anchor="youmu",
        bg_hex="#FF00FF",
        bg_name="solid flat magenta",
        costume_prompt=(
            "Izayoi Sakuya reimagined as the cool, razor-sharp silver-haired Chief Steward of the Scarlet Sect. "
            "Silver-grey (#DDE3EE) short hair with two slender side braids tied with emerald-green ribbons (#479E7A), "
            "wearing a crisp pleated white headband. "
            "Tailored cool indigo-blue (#3D5B8A) fitted wuxia steward coat with long split coattails, emerald-green neck bow, "
            "layered with a pristine white (#F6F6F8) front steward apron and concealed leather silver-knife straps along the waist and thigh. "
            "Over-the-knee white stockings and dark indigo low-heel lace-up combat boots. "
            "Holds a fan of gleaming silver throwing knives between her fingers, with a silver pocket watch on a chain hanging at her hip."
        ),
        must_avoid="No puffy frilly maid dress without wuxia structure, no katana, no green jade tunic.",
        target_height_ratio=0.92,
    ),
    CharacterSpec(
        entry_id="boss_satori",
        short_name="satori",
        cn_name="古明地觉",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Komeiji Satori reimagined as the quiet, melancholic subterranean Ink-Sect Mistress. "
            "Dusty pink-lavender (#D48CB0) chin-length bob hair with a pale blue hairband, calm observant gaze. "
            "Misty sky-blue (#7DA6D4) cross-collar long-sleeve wuxia blouse with subtle floral embroidery and a deep blue front ribbon bow. "
            "Rich plum-purple (#5C3A70) flowing ankle-length pleated skirt with delicate pale-pink hem trim, simple soft indoor cloth slippers. "
            "Crucial signature: an OPEN vivid crimson third eye (#D63A48) resting on her chest, with crimson arterial cords "
            "looping over her shoulders and wrapping delicately around her wrists."
        ),
        must_avoid="Do not close the third eye, no hat, no aggressive warrior armor, no weapons.",
        target_height_ratio=0.89,
    ),
    CharacterSpec(
        entry_id="hero_mokou",
        short_name="mokou",
        cn_name="藤原妹红",
        anchor="youmu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Fujiwara no Mokou reimagined as a rebellious, laid-back immortal bamboo-sea fire wanderer. "
            "Very long waist-length straight silver-white hair loosely tied at the crown and tips with vermilion paper talisman bows. "
            "Relaxed open-collar white (#F2EFE9) long-sleeve wuxia tunic with slightly singed rolled cuffs and a glowing vermilion talisman charm at her collar. "
            "Signature high-waisted flame-red (#D94432) wide-legged hakama trousers with deep side pockets (hands casually tucked in pockets, cool slouchy stance), "
            "tied with a wide singed red sash, wearing cloth-wrapped straw sandals. Subtle phoenix flame feathers glowing near her cuffs."
        ),
        must_avoid="NEVER draw a skirt or feminine dress — MUST wear wide red trousers with pockets! No hat, no sword.",
        target_height_ratio=0.93,
    ),
    CharacterSpec(
        entry_id="enemy_cirno",
        short_name="cirno",
        cn_name="琪露诺",
        anchor="youmu",
        bg_hex="#FF00FF",
        bg_name="solid flat magenta",
        costume_prompt=(
            "Cirno reimagined as the boastful self-proclaimed Grandmaster of the Ice Sect. "
            "Bright sky-blue short bob hair topped with an oversized crisp blue-and-white cloth ribbon bow, proud grinning expression, energetic hands-on-hips pose. "
            "Sky-blue (#6CC2E8) ice-crystal-trimmed short martial tunic dress over a white short-sleeve blouse, "
            "tied around the waist with a slightly crooked coarse cloth sash with an ice motif, white short socks and blue cloth shoes. "
            "Crucial signature: SIX sharp translucent faceted ice-blue crystal wings arranged symmetrically behind her back, small frost sparkles."
        ),
        must_avoid="No long robes, no adult proportions (keep lively petite fairy silhouette), no butterfly wings.",
        target_height_ratio=0.82,
    ),
    # --- Priority 2: Remaining Planned Heroes ---
    CharacterSpec(
        entry_id="hero_alice",
        short_name="alice",
        cn_name="爱丽丝·玛格特罗伊德",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Alice Margatroid reimagined as an aloof, refined wandering seven-colored puppeteer. "
            "Golden-blonde shoulder-length softly wavy hair with a crisp crimson narrow headband (#C93B42), composed aristocratic expression. "
            "Elegant indigo-blue (#4E74B8) tailored long-tail cross-collar wuxia vest trimmed with antique gold (#E0B860) scrollwork "
            "over a finely pleated white long-sleeve blouse (#F4F2EE). Crisp white knee-length pleated skirt under deep-blue patterned coattails, "
            "white stockings and dark brown lace-up ankle boots. "
            "Faint prismatic threads lace her poised fingers, accompanied by a tiny hovering blonde porcelain doll in a frilly dress (Shanghai) beside her."
        ),
        must_avoid="No heavy carpenter apron, no witch hat, no green outfit.",
        target_height_ratio=0.92,
    ),
    CharacterSpec(
        entry_id="hero_meiling",
        short_name="meiling",
        cn_name="红美铃",
        anchor="youmu",
        bg_hex="#FF00FF",
        bg_name="solid flat magenta",
        costume_prompt=(
            "Hong Meiling reimagined as an authentic, warm-hearted orthodox Chinese martial artist gatekeeper. "
            "Long vivid crimson-red (#C9473E) hair flowing down to her waist, bright confident smile, wearing her iconic turquoise-green (#2F8A63) "
            "beret-style martial cap with a golden star-dragon emblem stitched on the front. "
            "Turquoise-green diagonal frog-button kung-fu long robe with high side slits for kicking, trimmed in crisp ivory-white (#F2EFE6) and gold (#E4B653), "
            "white fingerless hand wraps around both fists. Loose white martial training trousers underneath and black cloth white-soled kung-fu shoes. "
            "Poised in a grounded taiji palm/fist martial stance with subtle rainbow qi wisps around one hand."
        ),
        must_avoid="No western armor, no sword or spear, no maid apron, keep pure authentic Chinese kung-fu silhouette.",
        target_height_ratio=0.94,
    ),
    CharacterSpec(
        entry_id="hero_reisen",
        short_name="reisen",
        cn_name="铃仙·优昙华院·因幡",
        anchor="youmu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Reisen Udongein Inaba reimagined as a sleek, alert Bamboo Pharmacy Valley apothecary disciple. "
            "Long waist-length pale lavender-purple (#B88FD8) hair, intense glowing crimson eyes (#D9383A), "
            "and tall sleek white rabbit ears rising from her head with the right ear tip gently folded. "
            "Tailored dark charcoal-black (#272630) short wuxia apothecary jacket with crisp white stand collar, crimson ribbon tie, "
            "and white-trimmed slightly rolled sleeves; one hand raised in a sharp two-finger illusion-wave gesture. "
            "Muted plum-grey pleated skirt past the knee, white stockings, dark cloth shoes, and a small woven bamboo herb basket slung on her back."
        ),
        must_avoid="Do not remove rabbit ears, no heavy shrine robes, no firearm (use wuxia finger-sword gesture).",
        target_height_ratio=0.94,
    ),
    CharacterSpec(
        entry_id="hero_aya",
        short_name="aya",
        cn_name="射命丸文",
        anchor="youmu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Shameimaru Aya reimagined as a razor-fast Tengu Wind-Sect scout and martial gazette chronicler. "
            "Short jet-black hair, lively shrewd smile, wearing the iconic tiny crimson tengu tokin pillbox cap perched atop her head. "
            "Crisp white (#F4F2EE) stand-collar sleeveless/short-sleeve agile wuxia tunic with a vivid red-maple (#C94132) flowing wind scarf trailing from the collar. "
            "Jet-black (#25242C) pleated short skirt, white socks, and her unmistakable red-lacquered single-tooth high tengu geta sandals. "
            "Right hand holds a crimson maple-leaf feather fan; left hand holds a compact vintage wooden-box camera peeking from her sleeve."
        ),
        must_avoid="Must include single-tooth red geta and tiny red tokin cap; no heavy long gown, no katana.",
        target_height_ratio=0.93,
    ),
    CharacterSpec(
        entry_id="hero_sanae",
        short_name="sanae",
        cn_name="东风谷早苗",
        anchor="reimu",
        bg_hex="#FF00FF",
        bg_name="solid flat magenta",
        costume_prompt=(
            "Kochiya Sanae reimagined as an earnest, radiant Moriya New-Shrine wind priestess. "
            "Long flowing bright emerald-jade green (#58A87E) hair, gentle determined smile, wearing a silver frog hair ornament on her left side "
            "and a white snake hairband wrapped around a side lock on her right. "
            "Clean snow-white (#F5F6F8) fitted wide-sleeve Taoist shrine blouse with sky-blue wave trim at the cuffs (distinctly more structured than Reimu's detached sleeves) "
            "and a five-star jade pendant on her chest. Sky-blue to azure gradient (#4A8AC4) long pleated skirt embroidered with white wave patterns, "
            "white tabi socks and blue-strap straw sandals. Holds a wooden purification wand adorned with folded white paper zigzags."
        ),
        must_avoid="No red ribbons or red skirt (must be green hair + white & sky-blue shrine outfit, clearly distinct from Reimu).",
        target_height_ratio=0.92,
    ),
    CharacterSpec(
        entry_id="hero_akyuu",
        short_name="akyuu",
        cn_name="稗田阿求",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Hieda no Akyuu reimagined as the delicate, scholarly Hieda Study chronicler of the Wuxia Codex. "
            "Short neat deep-violet hair, gentle perceptive dark eyes, adorned on the left temple with a blooming crimson camellia flower (#D44858) and delicate tassels. "
            "Soft lilac-lavender (#B896C9) cross-collar traditional ruqun short blouse with crisp cream-white ink-guard sleeve cuffs and cream chest sash. "
            "Deep grape-burgundy (#8E4E7E) graceful ankle-length pleated skirt, soft traditional indoor embroidered slippers. "
            "Cradles a thread-bound ancient scroll book (Canjuanlu) in her left arm and holds a fine wolf-hair brush dipped in vermilion ink in her right hand."
        ),
        must_avoid="No combat armor, no sword, no aggressive pose; keep gentle scholarly chronicler silhouette.",
        target_height_ratio=0.87,
    ),
    # --- Priority 3: Remaining Faction Bosses ---
    CharacterSpec(
        entry_id="boss_yuyuko",
        short_name="yuyuko",
        cn_name="西行寺幽幽子",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Saigyouji Yuyuko reimagined as the aristocratic, languid Grandmistress of White Jade Sword Sect. "
            "Soft sakura-pink (#D98AA0) wavy short hair, serene enigmatic smile, wearing a sheer white triangular ghost-headband crown "
            "with a subtle dark-ink spirit emblem on the forehead. "
            "Flowing cerulean-water-blue (#7CB6C9) cross-collar chest-high ruqun gown layered with translucent pale misty-white wide-sleeve silk robe "
            "trimmed with silver butterfly motifs, tied with a broad snow-white satin sash (#F2F0F5) and jade butterfly pendant. "
            "Holds an open ornate folding fan painted with falling sakura and ghost butterflies; delicate blue spirit-butterflies drift near her hem."
        ),
        must_avoid="No tight warrior jacket or baggy trousers (must contrast starkly with Youmu); no heavy armor.",
        target_height_ratio=0.93,
    ),
    CharacterSpec(
        entry_id="boss_patchouli",
        short_name="patchouli",
        cn_name="帕秋莉·诺蕾姬",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Patchouli Knowledge reimagined as the frail, erudite Five-Elements Pavilion Keeper of the Scarlet Sect. "
            "Long flowing pale wisteria-purple (#A585C9) hair, quiet composed expression, wearing a wide soft lavender nightcap-style scholar hat "
            "decorated with an antique gold crescent moon ornament and deep plum ribbons (#5A3B7A). "
            "Voluminous floor-length wisteria-purple and blush-white (#F2EBF5) vertically striped wide-sleeve scholar robe with violet ribbon ties "
            "and a sheer pale shawl draped over her shoulders, soft embroidered slippers peeking at the hem. "
            "Hugs a thick ancient Five-Elements grimoire in one arm while small glowing elemental beads orbit gently beside her."
        ),
        must_avoid="No short skirts, no tight fighting gear, no witch broom.",
        target_height_ratio=0.91,
    ),
    CharacterSpec(
        entry_id="boss_eirin",
        short_name="eirin",
        cn_name="八意永琳",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Yagokoro Eirin reimagined as the tall, dignified Silver-Haired Medicine King of Bamboo Pharmacy Valley. "
            "Long silver-white (#E4E8F0) hair braided into a thick single plait resting over her shoulder, adorned with red-and-blue ribbon ties and a traditional scholar cap. "
            "Regal split-color deep-ocean-blue (#324E8C) and vermilion-red (#BD363A) wide-sleeved ancient Taoist robe "
            "embroidered with antique-gold (#E6C260) celestial constellations and bagua diagrams, tied with a white silk waist sash holding a medicine gourd pouch. "
            "Holds a tall elegant ancient wooden star-bow upright in one hand."
        ),
        must_avoid="No short petite build (keep tall stately proportion), no modern lab coat.",
        target_height_ratio=0.96,
    ),
    CharacterSpec(
        entry_id="boss_kaguya",
        short_name="kaguya",
        cn_name="蓬莱山辉夜",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Houraisan Kaguya reimagined as the graceful, unaging Valley Sovereign of Bamboo Pharmacy Valley. "
            "Floor-grazing pitch-black (#1E1C24) hime-cut straight hair with zero cluttered head ornaments, serene noble smile. "
            "Crimson-red (#C93B4A) open-front wide-sleeved short court jacket trimmed with soft cherry-blossom pink (#F2D2DC) cloud ruffles "
            "and five-colored silk frog buttons down the front. "
            "Sweeping pitch-black full-length traditional skirt woven with subtle pale-gold laurel moon, bamboo shadows, and five treasure motifs. "
            "Gently floats a glowing jeweled Hourai branch adorned with five colorful gems above her open palm."
        ),
        must_avoid="No short hair, no hat or bow, no martial boots.",
        target_height_ratio=0.93,
    ),
    CharacterSpec(
        entry_id="boss_yukari",
        short_name="yukari",
        cn_name="八云紫",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Yakumo Yukari reimagined as the opulent, uncanny Boundary Grandmaster behind the Wuxia illusion. "
            "Long wavy golden-blonde hair, knowing enigmatic smile, wearing a wide white-and-purple lace mob cap decorated with crimson ribbons. "
            "Luxurious moon-white (#F2EFF5) wide-sleeved court gown layered with a royal-purple (#6E4499) antique-gold (#E6B85C) Taoist tabard "
            "bearing an ornate embroidered Taiji bagua emblem down the center and crimson ribbon accents. "
            "Holds an open crimson-trimmed white lace parasol resting on her shoulder; a small dark-crimson eye-slit boundary gap tied with red ribbons floats subtly behind her."
        ),
        must_avoid="No short dress, no warrior trousers, keep majestic uncanny elegance.",
        target_height_ratio=0.95,
    ),
    CharacterSpec(
        entry_id="boss_clownpiece",
        short_name="clownpiece",
        cn_name="克劳恩皮丝",
        anchor="youmu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Clownpiece reimagined as an unhinged, gleefully jarring Hell-Fairy intruder whose stars-and-stripes garb resists the wuxia illusion. "
            "Fluffy wavy light-blonde hair, wild laughing grin, wearing a tall pointed red-and-blue star-patterned jester cap. "
            "Daring red-white-and-blue star-and-stripe fairy tunic dress (#E84A5F crimson, deep navy blue, crisp white stars) with ruffled trim and white fairy wings on her back, "
            "red-and-white striped long stockings and cute dark boots. "
            "Raises a blazing crimson-flame brass torch high in one hand with swirling mad ember sparks."
        ),
        must_avoid="Do NOT erase her stars-and-stripes motif (it is the intentional reality-crack centerpiece), no calm expression.",
        target_height_ratio=0.85,
    ),
    # --- Priority 4: Named Fairies ---
    CharacterSpec(
        entry_id="enemy_daiyousei",
        short_name="daiyousei",
        cn_name="大妖精",
        anchor="reimu",
        bg_hex="#FF00FF",
        bg_name="solid flat magenta",
        costume_prompt=(
            "Daiyousei reimagined as the gentle, shy emerald-green support fairy of the Ice Sect. "
            "Soft emerald-green shoulder-length hair tied in a side ponytail on the left with a bright yellow ribbon bow, kind gentle smile. "
            "Pale spring-green (#7AD496) airy gauze short wuxia fairy tunic-skirt tied with a soft butter-yellow sash, white short socks and soft cloth shoes. "
            "Delicate translucent pale-green fairy wings behind her back; cradles a warm glowing golden shield orb in both hands."
        ),
        must_avoid="No ice wings (soft translucent leaf-like fairy wings only), no fierce pose.",
        target_height_ratio=0.83,
    ),
    CharacterSpec(
        entry_id="enemy_sunny_milk",
        short_name="sunny_milk",
        cn_name="桑妮·米尔克",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Sunny Milk reimagined as the mischievous sunlight-prank forest fairy leader. "
            "Warm tangerine-ginger short hair with twin tiny side puffs, cheeky winking grin, wearing a white frilled mob cap with red ribbon. "
            "Warm coral-red, snow-white, and sunny-gold (#F2B84B) ruffled short wuxia fairy tunic dress with crisp white apron-like front trim, "
            "white socks and red cloth shoes. Translucent luminous white fairy wings behind her, sparkling with tiny warm sunlight motes."
        ),
        must_avoid="No gloomy colors, no tall adult build, keep playful petite forest fairy silhouette.",
        target_height_ratio=0.80,
    ),
    CharacterSpec(
        entry_id="enemy_luna_child",
        short_name="luna_child",
        cn_name="露娜·切露德",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Luna Child reimagined as the quiet, slightly clumsy moonlight forest fairy. "
            "Soft pale-gold curly hair with twin ringlets framing her cheeks, gentle curious smile, wearing a small cream-white ribbon cap. "
            "Pale butter-yellow (#E8DC9A) and warm chestnut-brown trimmed caped short fairy dress with crescent-moon motif, white socks and brown cloth shoes. "
            "Translucent silver-white moonlight fairy wings behind her; hugs a plump coarse cloth drawstring pouch bursting with roasted coffee beans."
        ),
        must_avoid="No weapons, no red dress, keep petite fairy silhouette.",
        target_height_ratio=0.80,
    ),
    CharacterSpec(
        entry_id="enemy_star_sapphire",
        short_name="star_sapphire",
        cn_name="斯塔·萨菲雅",
        anchor="reimu",
        bg_hex="#FF00FF",
        bg_name="solid flat magenta",
        costume_prompt=(
            "Star Sapphire reimagined as the calm, perceptive starlight lookout forest fairy. "
            "Long straight jet-black hair tied with a vivid sapphire-blue ribbon bow, clever composed smile. "
            "Sky-blue and sapphire (#76A8E8) sheer star-patterned short fairy tunic dress with crisp white trim and navy sash, "
            "white socks and dark blue shoes. Translucent pale-blue starlight fairy wings behind her, fingertips shimmering with cool blue star sparks."
        ),
        must_avoid="No ice crystals (keep graceful rounded star-fairy wings), no clumsy pose.",
        target_height_ratio=0.81,
    ),
    CharacterSpec(
        entry_id="enemy_lily_white",
        short_name="lily_white",
        cn_name="莉莉白",
        anchor="reimu",
        bg_hex="#00E838",
        bg_name="solid flat bright green",
        costume_prompt=(
            "Lily White reimagined as the joyful spring-herald wandering flower fairy. "
            "Soft pale-blonde bob hair wearing a pristine snow-white flower-bonnet cap trimmed with bright crimson-red ribbon, beaming cheerful smile. "
            "Pure snow-white spring short fairy dress with vivid crimson trim and soft sakura-pink (#F2B6C6) petal hem, white socks and red shoes. "
            "Delicate petal-shaped pure white fairy wings behind her; holds a woven wicker basket overflowing with pink-and-white spring cherry blossoms."
        ),
        must_avoid="No dark armor, no wintry ice motifs, keep bright joyful spring fairy silhouette.",
        target_height_ratio=0.82,
    ),
    CharacterSpec(
        entry_id="enemy_larva",
        short_name="larva",
        cn_name="爱塔妮缇拉尔瓦",
        anchor="reimu",
        bg_hex="#FF00FF",
        bg_name="solid flat magenta",
        costume_prompt=(
            "Eternity Larva reimagined as the mysterious swallowtail-butterfly fairy of eternal scales. "
            "Vibrant emerald-green short hair topped with two delicate black-and-teal butterfly-antennae hairpins, bright lively expression. "
            "Cyan-teal (#66C7A3) and fresh leaf-green layered airy silk short fairy tunic with pale gold trim, white short socks and teal cloth shoes. "
            "Crucial signature: a pair of HUGE, stunning iridescent cyan-and-blue swallowtail butterfly wings unfurled wide behind her, "
            "trailing faint shimmering luminous scale dust."
        ),
        must_avoid="Wings MUST be huge ornate blue-teal swallowtail butterfly wings (not tiny fairy wings).",
        target_height_ratio=0.83,
    ),
]


def log(msg: str) -> None:
    ts = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    line = f"[{ts}] {msg}"
    with LOG_LOCK:
        print(line, flush=True)
        ARTIFACTS_DIR.mkdir(parents=True, exist_ok=True)
        with LOG_PATH.open("a", encoding="utf-8") as fh:
            fh.write(line + "\n")


def load_env_file() -> dict[str, str]:
    env_path = Path.home() / ".imagegen.env"
    if not env_path.exists():
        raise FileNotFoundError(f"Missing imagegen credentials file: {env_path}")
    out: dict[str, str] = {}
    for raw in env_path.read_text(encoding="utf-8").splitlines():
        ln = raw.strip()
        if not ln or ln.startswith("#") or "=" not in ln:
            continue
        k, v = ln.split("=", 1)
        out[k.strip()] = v.strip().strip('"').strip("'")
    for req in ("OPENAI_BASE_URL", "OPENAI_API_KEY", "OPENAI_IMAGE_MODEL"):
        if not out.get(req):
            raise RuntimeError(f"Missing required key {req} in {env_path}")
    return out


def load_feishu_config() -> dict:
    return json.loads(CONFIG_PATH.read_text(encoding="utf-8"))


def load_state() -> dict:
    if STATE_PATH.exists():
        try:
            return json.loads(STATE_PATH.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {"characters": {}, "updated_at": ""}


def save_state(state: dict) -> None:
    with STATE_LOCK:
        state["updated_at"] = datetime.now().isoformat(timespec="seconds")
        ARTIFACTS_DIR.mkdir(parents=True, exist_ok=True)
        tmp = STATE_PATH.with_suffix(".tmp")
        tmp.write_text(json.dumps(state, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        tmp.replace(STATE_PATH)


def build_prompt(spec: CharacterSpec) -> str:
    return (
        "Draw a full-body Japanese 32-bit high-resolution pixel art character portrait in the EXACT same pixel art style, "
        "proportion (~5.5 heads tall anime-wuxia portrait), pixel cluster density, clean cel-shaded 2-3 tone clusters, "
        "cool hue-shifted shadows, and warm dark-brown/burgundy selective outlines (SelOut) as the reference character portrait. "
        "IMPORTANT: Replace the reference character completely with the NEW character described below — do NOT copy the reference character's hair, face, colors, or clothing; "
        "only match the reference image's art style, brushwork, pixel crispness, lighting direction, and full-body vertical standing framing.\n"
        f"NEW CHARACTER: {spec.costume_prompt}\n"
        "COMPOSITION: Single full-body standing character centered vertically, full head and both feet completely visible inside frame with generous breathing room on all four edges (nothing cropped). "
        f"Clean transparent background (or if opaque, a completely flat uniform solid {spec.bg_name} {spec.bg_hex} backdrop with zero gradient, zero floor shadow, zero particles touching edges). "
        "Zero noise, zero dithering, zero text, zero UI frame.\n"
        f"STRICT AVOID: {spec.must_avoid}"
    )


def call_image_edit(
    env: dict[str, str],
    anchor_path: Path,
    prompt: str,
    raw_out_path: Path,
    retries: int = 3,
) -> Path:
    base_url = env["OPENAI_BASE_URL"].rstrip("/")
    api_key = env["OPENAI_API_KEY"]
    model = env["OPENAI_IMAGE_MODEL"]

    last_err: Exception | None = None
    for attempt in range(1, retries + 1):
        boundary = "----WebKitFormBoundary" + uuid.uuid4().hex
        parts: list[bytes] = []

        def add_field(name: str, val: str) -> None:
            parts.append(
                f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{val}\r\n'.encode("utf-8")
            )

        def add_file(name: str, fp: Path) -> None:
            data = fp.read_bytes()
            parts.append(
                f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"; filename="{fp.name}"\r\n'
                f"Content-Type: image/png\r\n\r\n".encode("utf-8") + data + b"\r\n"
            )

        add_field("model", model)
        add_field("prompt", prompt)
        add_field("size", "1024x1536")
        add_field("background", "transparent")
        add_field("output_format", "png")
        add_file("image", anchor_path)
        parts.append(f"--{boundary}--\r\n".encode("utf-8"))
        body = b"".join(parts)

        req = urllib.request.Request(
            f"{base_url}/images/edits",
            data=body,
            method="POST",
            headers={
                "Authorization": f"Bearer {api_key}",
                "Content-Type": f"multipart/form-data; boundary={boundary}",
            },
        )
        t0 = time.time()
        try:
            with urllib.request.urlopen(req, timeout=240) as resp:
                payload = json.loads(resp.read().decode("utf-8"))
            item = payload["data"][0]
            raw_out_path.parent.mkdir(parents=True, exist_ok=True)
            if item.get("b64_json"):
                raw_out_path.write_bytes(base64.b64decode(item["b64_json"]))
            elif item.get("url"):
                urllib.request.urlretrieve(item["url"], raw_out_path)
            else:
                raise RuntimeError(f"Unexpected image API response keys: {list(item.keys())}")
            elapsed = time.time() - t0
            log(f"  [GEN OK] {raw_out_path.name} ({raw_out_path.stat().st_size // 1024} KB, {elapsed:.1f}s)")
            return raw_out_path
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", errors="replace")[:500]
            last_err = RuntimeError(f"HTTP {exc.code}: {err_body}")
            # If gateway rejects optional background/output_format fields on 400, retry once without them
            if exc.code == 400 and ("background" in err_body or "output_format" in err_body):
                return _call_image_edit_minimal(env, anchor_path, prompt, raw_out_path, retries=retries)
            log(f"  [GEN RETRY {attempt}/{retries}] {raw_out_path.name}: {last_err}")
        except Exception as exc:
            last_err = exc
            log(f"  [GEN RETRY {attempt}/{retries}] {raw_out_path.name}: {exc}")
        time.sleep(min(15, 4 * attempt))
    raise RuntimeError(f"Image generation failed after {retries} attempts: {last_err}")


def _call_image_edit_minimal(
    env: dict[str, str],
    anchor_path: Path,
    prompt: str,
    raw_out_path: Path,
    retries: int = 3,
) -> Path:
    base_url = env["OPENAI_BASE_URL"].rstrip("/")
    api_key = env["OPENAI_API_KEY"]
    model = env["OPENAI_IMAGE_MODEL"]
    last_err: Exception | None = None
    for attempt in range(1, retries + 1):
        boundary = "----WebKitFormBoundary" + uuid.uuid4().hex
        parts: list[bytes] = []
        for k, v in (("model", model), ("prompt", prompt), ("size", "1024x1536")):
            parts.append(
                f'--{boundary}\r\nContent-Disposition: form-data; name="{k}"\r\n\r\n{v}\r\n'.encode("utf-8")
            )
        data = anchor_path.read_bytes()
        parts.append(
            f'--{boundary}\r\nContent-Disposition: form-data; name="image"; filename="{anchor_path.name}"\r\n'
            f"Content-Type: image/png\r\n\r\n".encode("utf-8") + data + b"\r\n"
        )
        parts.append(f"--{boundary}--\r\n".encode("utf-8"))
        req = urllib.request.Request(
            f"{base_url}/images/edits",
            data=b"".join(parts),
            method="POST",
            headers={
                "Authorization": f"Bearer {api_key}",
                "Content-Type": f"multipart/form-data; boundary={boundary}",
            },
        )
        t0 = time.time()
        try:
            with urllib.request.urlopen(req, timeout=240) as resp:
                payload = json.loads(resp.read().decode("utf-8"))
            item = payload["data"][0]
            raw_out_path.parent.mkdir(parents=True, exist_ok=True)
            if item.get("b64_json"):
                raw_out_path.write_bytes(base64.b64decode(item["b64_json"]))
            elif item.get("url"):
                urllib.request.urlretrieve(item["url"], raw_out_path)
            else:
                raise RuntimeError(f"Unexpected minimal response keys: {list(item.keys())}")
            log(f"  [GEN OK minimal] {raw_out_path.name} ({raw_out_path.stat().st_size // 1024} KB, {time.time()-t0:.1f}s)")
            return raw_out_path
        except Exception as exc:
            last_err = exc
            log(f"  [GEN MIN RETRY {attempt}/{retries}] {raw_out_path.name}: {exc}")
        time.sleep(min(15, 4 * attempt))
    raise RuntimeError(f"Minimal image generation failed: {last_err}")


def ensure_transparent_rgba(img: Image.Image) -> Image.Image:
    """Preserve native alpha if present; otherwise perform border flood-fill chroma cutout."""
    rgba = img.convert("RGBA")
    arr = np.array(rgba)
    h, w, _ = arr.shape

    # Check 4 corner 12x12 patches for native transparency
    corners = np.concatenate(
        [
            arr[:12, :12, 3].ravel(),
            arr[:12, -12:, 3].ravel(),
            arr[-12:, :12, 3].ravel(),
            arr[-12:, -12:, 3].ravel(),
        ]
    )
    if float(np.mean(corners < 20)) > 0.75:
        # Native transparency returned by model! Clean faint ghost alpha only.
        out = arr.copy()
        out[out[:, :, 3] < 24, 3] = 0
        return Image.fromarray(out)

    # Otherwise detect flat border color from 4 corners and flood-fill ONLY from edges
    corner_rgb = np.concatenate(
        [
            arr[:12, :12, :3].reshape(-1, 3),
            arr[:12, -12:, :3].reshape(-1, 3),
            arr[-12:, :12, :3].reshape(-1, 3),
            arr[-12:, -12:, :3].reshape(-1, 3),
        ],
        axis=0,
    )
    bg_rgb = np.median(corner_rgb, axis=0).astype(np.float32)

    rgb = arr[:, :, :3].astype(np.float32)
    dist = np.sqrt(np.sum((rgb - bg_rgb) ** 2, axis=2))
    # Candidate background pixels within Euclidean color distance <= 58
    cand = dist <= 58.0

    visited = np.zeros((h, w), dtype=bool)
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        if cand[0, x]:
            visited[0, x] = True
            q.append((0, x))
        if cand[h - 1, x]:
            visited[h - 1, x] = True
            q.append((h - 1, x))
    for y in range(h):
        if cand[y, 0] and not visited[y, 0]:
            visited[y, 0] = True
            q.append((y, 0))
        if cand[y, w - 1] and not visited[y, w - 1]:
            visited[y, w - 1] = True
            q.append((y, w - 1))

    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy - 1, cx), (cy + 1, cx), (cy, cx - 1), (cy, cx + 1)):
            if 0 <= ny < h and 0 <= nx < w and not visited[ny, nx] and cand[ny, nx]:
                visited[ny, nx] = True
                q.append((ny, nx))

    out = arr.copy()
    out[visited, 3] = 0

    # Gentle 1-pixel fringe cleanup ONLY on pixels directly adjacent to removed background
    # that still carry heavy chroma spill (dist < 88)
    bg_adj = np.zeros((h, w), dtype=bool)
    bg_adj[1:, :] |= visited[:-1, :]
    bg_adj[:-1, :] |= visited[1:, :]
    bg_adj[:, 1:] |= visited[:, :-1]
    bg_adj[:, :-1] |= visited[:, 1:]
    fringe = bg_adj & (~visited) & (dist < 88.0)
    out[fringe, 3] = 0
    return Image.fromarray(out)


def normalize_to_845x1221(rgba: Image.Image, target_height_ratio: float = 0.90) -> Image.Image:
    """Crop alpha bbox and align onto 845x1221 transparent canvas with feet baseline y=1203."""
    alpha = np.array(rgba)[:, :, 3]
    ys, xs = np.where(alpha > 24)
    if len(xs) == 0 or len(ys) == 0:
        raise RuntimeError("Transparent image has no visible foreground pixels after cutout")
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    cropped = rgba.crop((x0, y0, x1, y1))

    max_h = int((FEET_BASELINE_Y - TOP_MARGIN_Y) * target_height_ratio)
    max_w = CANVAS_W - SIDE_MARGIN_X * 2
    scale = min(max_w / cropped.width, max_h / cropped.height)
    new_w = max(1, int(round(cropped.width * scale)))
    new_h = max(1, int(round(cropped.height * scale)))

    resized = cropped.resize((new_w, new_h), Image.Resampling.LANCZOS)
    # Sharpen alpha edges slightly so pixel portrait stays crisp with no muddy semi-transparent halo
    rarr = np.array(resized)
    rarr[rarr[:, :, 3] < 48, 3] = 0
    rarr[rarr[:, :, 3] > 210, 3] = 255
    resized = Image.fromarray(rarr)

    canvas = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
    paste_x = (CANVAS_W - new_w) // 2
    paste_y = FEET_BASELINE_Y - new_h
    canvas.paste(resized, (paste_x, paste_y), resized)
    return canvas


def export_codex_320x400(full_845: Image.Image, out_path: Path) -> Path:
    """Create 320x400 transparent codex card art (head-centered upper/full framing per ART_SLOTS.md)."""
    alpha = np.array(full_845)[:, :, 3]
    ys, xs = np.where(alpha > 24)
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    cropped = full_845.crop((x0, y0, x1, y1))

    pad_x = 12
    pad_top = 10
    pad_bot = 10
    scale = min((CODEX_W - pad_x * 2) / cropped.width, (CODEX_H - pad_top - pad_bot) / cropped.height)
    nw = max(1, int(round(cropped.width * scale)))
    nh = max(1, int(round(cropped.height * scale)))
    resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)

    canvas = Image.new("RGBA", (CODEX_W, CODEX_H), (0, 0, 0, 0))
    px = (CODEX_W - nw) // 2
    py = CODEX_H - pad_bot - nh
    canvas.paste(resized, (px, py), resized)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, format="PNG", optimize=True)
    return out_path


def run_lark_raw(profile: str, args: list[str]) -> subprocess.CompletedProcess[str]:
    env = os.environ.copy()
    env["LARKSUITE_CLI_NO_UPDATE_NOTIFIER"] = "1"
    env["LARKSUITE_CLI_NO_SKILLS_NOTIFIER"] = "1"
    cli = shutil.which("lark-cli.cmd") or shutil.which("lark-cli")
    if not cli:
        raise RuntimeError("lark-cli not found in PATH")
    cmd = [cli, "--profile", profile] + args + ["--as", "user"]
    return subprocess.run(cmd, cwd=str(REPO_ROOT), env=env, capture_output=True, text=True, encoding="utf-8")


def fetch_codex_record_map(cfg: dict) -> dict[str, dict]:
    """Return {entry_id: {'record_id': ..., 'has_attachment': bool}} from 残卷录图鉴总表."""
    ARTIFACTS_DIR.mkdir(parents=True, exist_ok=True)
    dump_rel = "./artifacts/_codex_records_for_portraits.ndjson"
    res = run_lark_raw(
        cfg["profile"],
        [
            "base",
            "+record-list",
            "--base-token",
            cfg["base_token"],
            "--table-id",
            cfg["tables"]["codex"],
            "--field-id",
            "条目ID",
            "--field-id",
            ATTACHMENT_FIELD_NAME,
            "--format",
            "ndjson",
            "--output",
            dump_rel,
            "--overwrite",
        ],
    )
    if res.returncode != 0:
        raise RuntimeError(f"Failed to list codex records: {res.stdout}\n{res.stderr}")
    mapping: dict[str, dict] = {}
    dump_path = REPO_ROOT / dump_rel
    if dump_path.exists():
        for ln in dump_path.read_text(encoding="utf-8").splitlines():
            if not ln.strip():
                continue
            row = json.loads(ln)
            eid = str(row.get("条目ID") or "").strip()
            if not eid:
                continue
            att = row.get(ATTACHMENT_FIELD_NAME)
            has_att = isinstance(att, list) and len(att) > 0
            mapping[eid] = {"record_id": row["record_id"], "has_attachment": has_att}
    return mapping


def upload_attachment_to_feishu(
    cfg: dict,
    record_id: str,
    file_path: Path,
    retries: int = 3,
) -> dict:
    """Upload PNG to Feishu Base record's 立绘附件 field (must use relative path under REPO_ROOT)."""
    rel = file_path.resolve().relative_to(REPO_ROOT.resolve())
    rel_str = "./" + rel.as_posix()

    last_err: Exception | None = None
    with FEISHU_LOCK:
        for attempt in range(1, retries + 1):
            res = run_lark_raw(
                cfg["profile"],
                [
                    "base",
                    "+record-upload-attachment",
                    "--base-token",
                    cfg["base_token"],
                    "--table-id",
                    cfg["tables"]["codex"],
                    "--record-id",
                    record_id,
                    "--field-id",
                    ATTACHMENT_FIELD_NAME,
                    "--file",
                    rel_str,
                    "--format",
                    "json",
                ],
            )
            if res.returncode == 0:
                try:
                    data = json.loads(res.stdout)
                    if data.get("ok"):
                        return data
                    last_err = RuntimeError(f"API ok=false: {res.stdout[:400]}")
                except Exception as exc:
                    last_err = exc
            else:
                last_err = RuntimeError(f"exit {res.returncode}: {res.stdout[:300]} {res.stderr[:300]}")
            log(f"  [FEISHU RETRY {attempt}/{retries}] record={record_id} file={rel_str}: {last_err}")
            time.sleep(3 * attempt)
    raise RuntimeError(f"Feishu attachment upload failed for {record_id}: {last_err}")


def target_845_path(spec: CharacterSpec) -> Path:
    if spec.existing_portrait:
        return REPO_ROOT / spec.existing_portrait
    if spec.entry_id.startswith("hero_"):
        return REPO_ROOT / "assets" / "portraits" / f"{spec.short_name}_select.png"
    return FULL_845_DIR / f"{spec.entry_id}.png"


def process_one(
    spec: CharacterSpec,
    env: dict[str, str],
    cfg: dict,
    record_map: dict[str, dict],
    state: dict,
    skip_existing: bool,
    upload_only: bool,
    force_upload: bool,
    no_upload: bool,
) -> tuple[str, str]:
    full_path = target_845_path(spec)
    codex_path = REPO_ROOT / "assets" / "codex" / f"{spec.entry_id}.png"
    raw_path = RAW_DIR / f"{spec.entry_id}_raw.png"

    char_state = state.setdefault("characters", {}).setdefault(spec.entry_id, {})
    char_state["cn_name"] = spec.cn_name

    # Step 1 & 2: Generate & normalize (unless finalized anchor or skip_existing)
    if spec.existing_portrait:
        if not full_path.exists():
            raise FileNotFoundError(f"Missing existing anchor portrait: {full_path}")
        log(f"[ANCHOR] {spec.entry_id} ({spec.cn_name}) using finalized {spec.existing_portrait}")
        char_state["status"] = "anchor_ready"
    elif upload_only:
        if not full_path.exists():
            log(f"[SKIP upload-only] {spec.entry_id}: missing {full_path}")
            return spec.entry_id, "skipped_missing"
    else:
        if skip_existing and full_path.exists() and codex_path.exists():
            log(f"[CACHED] {spec.entry_id} ({spec.cn_name}) already generated -> {full_path.name}")
        else:
            anchor_path = YOUMU_ANCHOR if spec.anchor == "youmu" else REIMU_ANCHOR
            prompt = build_prompt(spec)
            log(f"[START] {spec.entry_id} ({spec.cn_name}) anchor={spec.anchor} -> generating 1024x1536...")
            call_image_edit(env, anchor_path, prompt, raw_path)

            raw_img = Image.open(raw_path)
            rgba = ensure_transparent_rgba(raw_img)
            norm = normalize_to_845x1221(rgba, target_height_ratio=spec.target_height_ratio)
            full_path.parent.mkdir(parents=True, exist_ok=True)
            norm.save(full_path, format="PNG", optimize=True)
            export_codex_320x400(norm, codex_path)
            log(
                f"  [NORM OK] {spec.entry_id}: 845x1221 ({full_path.stat().st_size // 1024} KB) "
                f"+ codex 320x400 ({codex_path.stat().st_size // 1024} KB)"
            )
            char_state["full_path"] = full_path.relative_to(REPO_ROOT).as_posix()
            char_state["codex_path"] = codex_path.relative_to(REPO_ROOT).as_posix()
            char_state["generated_at"] = datetime.now().isoformat(timespec="seconds")
            save_state(state)

    # Step 3: Upload to Feishu Base `立绘附件`
    if no_upload:
        char_state["status"] = "generated_no_upload"
        save_state(state)
        return spec.entry_id, "generated_no_upload"

    # Stage a clean friendly filename for Feishu display (e.g., hero_marisa_845x1221.png)
    UPLOAD_STAGE_DIR.mkdir(parents=True, exist_ok=True)
    staged_file = UPLOAD_STAGE_DIR / f"{spec.entry_id}_portrait.png"
    shutil.copy2(full_path, staged_file)

    target_eids = (spec.entry_id,) + spec.extra_feishu_ids
    uploaded_rows: list[str] = []
    for eid in target_eids:
        rec_info = record_map.get(eid)
        if not rec_info:
            log(f"  [WARN] Feishu record not found for 条目ID={eid}")
            continue
        if rec_info["has_attachment"] and not force_upload:
            log(f"  [FEISHU SKIP] {eid} ({rec_info['record_id']}) already has 立绘附件")
            uploaded_rows.append(f"{eid}:existing")
            continue
        upload_attachment_to_feishu(cfg, rec_info["record_id"], staged_file)
        rec_info["has_attachment"] = True
        uploaded_rows.append(f"{eid}:uploaded")
        log(f"  [FEISHU OK] Uploaded {staged_file.name} -> {eid} ({rec_info['record_id']})")

    char_state["status"] = "done"
    char_state["feishu_uploads"] = uploaded_rows
    char_state["uploaded_at"] = datetime.now().isoformat(timespec="seconds")
    save_state(state)
    return spec.entry_id, "done"


def main() -> int:
    parser = argparse.ArgumentParser(description="Batch generate portraits & upload to Feishu Base attachments")
    parser.add_argument("--only", default="", help="Comma-separated entry_ids to process (e.g. hero_youmu,hero_marisa)")
    parser.add_argument("--workers", type=int, default=2, help="Concurrent image generation workers (default: 2)")
    parser.add_argument("--no-skip-existing", action="store_true", help="Regenerate even if output PNG already exists")
    parser.add_argument("--upload-only", action="store_true", help="Skip generation; upload existing portraits only")
    parser.add_argument("--force-upload", action="store_true", help="Upload even if Feishu row already has an attachment")
    parser.add_argument("--no-upload", action="store_true", help="Generate locally without uploading to Feishu")
    args = parser.parse_args()

    only_set = {s.strip() for s in args.only.split(",") if s.strip()}
    specs = [s for s in CHARACTER_SPECS if not only_set or s.entry_id in only_set]
    if not specs:
        log(f"[ERROR] No matching characters for --only={args.only}")
        return 1

    env = {} if args.upload_only else load_env_file()
    cfg = load_feishu_config()
    state = load_state()

    log("=" * 68)
    log(
        f"Batch portrait run started: count={len(specs)}, workers={args.workers}, "
        f"skip_existing={not args.no_skip_existing}, upload_only={args.upload_only}"
    )

    record_map: dict[str, dict] = {}
    if not args.no_upload:
        log("Fetching Feishu Base `残卷录图鉴总表` record IDs & existing attachments...")
        record_map = fetch_codex_record_map(cfg)
        log(f"Loaded {len(record_map)} rows from Feishu Base.")

    ok_count = 0
    err_list: list[tuple[str, str]] = []

    if args.workers <= 1 or len(specs) == 1:
        for spec in specs:
            try:
                eid, status = process_one(
                    spec, env, cfg, record_map, state,
                    skip_existing=not args.no_skip_existing,
                    upload_only=args.upload_only,
                    force_upload=args.force_upload,
                    no_upload=args.no_upload,
                )
                ok_count += 1
                log(f"[DONE] {eid} -> {status} ({ok_count}/{len(specs)})")
            except Exception as exc:
                err_list.append((spec.entry_id, str(exc)))
                state.setdefault("characters", {}).setdefault(spec.entry_id, {})["status"] = f"error: {exc}"
                save_state(state)
                log(f"[FAIL] {spec.entry_id}: {exc}")
    else:
        with ThreadPoolExecutor(max_workers=args.workers) as pool:
            futs = {
                pool.submit(
                    process_one,
                    spec, env, cfg, record_map, state,
                    not args.no_skip_existing,
                    args.upload_only,
                    args.force_upload,
                    args.no_upload,
                ): spec
                for spec in specs
            }
            for fut in as_completed(futs):
                spec = futs[fut]
                try:
                    eid, status = fut.result()
                    ok_count += 1
                    log(f"[DONE] {eid} -> {status} ({ok_count}/{len(specs)})")
                except Exception as exc:
                    err_list.append((spec.entry_id, str(exc)))
                    state.setdefault("characters", {}).setdefault(spec.entry_id, {})["status"] = f"error: {exc}"
                    save_state(state)
                    log(f"[FAIL] {spec.entry_id}: {exc}")

    log(f"Batch run finished: succeeded={ok_count}/{len(specs)}, failed={len(err_list)}")
    if err_list:
        for eid, msg in err_list:
            log(f"  FAILED {eid}: {msg}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
