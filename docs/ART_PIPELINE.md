# 全像素统一画风资产生产管线（All-Pixel ComfyUI Pipeline）

> 目标：通过「设计锁（Style Bible）+ 原生 ComfyUI 工作流锁 + 确定性像素对齐后处理」，让本机 RTX 4070 Ti（12 GB）通过 `comfy-mcp` 稳定产出风格、颗粒、色温、基线完全统一的全像素游戏素材。

---

## 一、统一像素铁律（摘自 `tools/comfyui/style_bible.json`）

全游戏基准逻辑分辨率 `1280×720`，世界内统一采用 **`2×` 逻辑像素显示**（`Nearest` 采样 + `2D Pixel Snap`）：

| 资产类型 | 原生像素网格 | 导出尺寸（2×） | 视觉红线 |
| :--- | :--- | :--- | :--- |
| **战场无缝地面砖** | `64×64` | `128×128` | 极低对比冷青墨（`#101820 ~ #253440`），四边无缝循环，绝不抢弹幕视线 |
| **自机小人 / 普通杂兵** | `64×64` | `128×128` | `1px` 深玄褐描边（`#1E161A`），高辨识武侠服设色块，统一脚底基线 |
| **精英 / Boss / 古碑** | `96×96` | `192×192` | 同 `1px` 描边厚度，更大剪影体量 |
| **掉落物 / 招式与残卷图标** | `32×32` | `64×64` | 轮廓干脆、高亮色点 |
| **选人界面立绘** | `~144×208` | `845×1221` | 门派服设严格区隔（白玉剑宗短打武裤 vs 博丽古观仙带马面裙） |

---

## 二、3 套纯原生本地 ComfyUI 工作流（`tools/comfyui/workflows/`）

全部使用 ComfyUI 内置节点（零第三方 `custom_nodes` 依赖），底模固定 `animagine-xl-4.0-opt.safetensors` + 风格 LoRA `pixel-art-xl.safetensors`（权重 `0.9`）：

1. **[`01_pixel_design.json`](../tools/comfyui/workflows/01_pixel_design.json)**（新设计探索）
   - 用途：小怪、精英、古碑、道具、图标的纯色底设计稿。
   - 可改槽位：`3.text`（主体描述）、`6.seed`、`8.filename_prefix`。
2. **[`02_pixel_align_ref.json`](../tools/comfyui/workflows/02_pixel_align_ref.json)**（参考图结构对齐重绘）
   - 用途：直接喂入**已定稿的新武侠立绘**（如 `youmu_select.png` / `reimu_select.png`）或 **`TH10.5` 动作帧**，按门派服设锁重绘成动作精灵，继承姿势重心与像素密度。
   - 可改槽位：`3.image`（`upload_file` 上传的参考图）、`6.text`、`8.seed`、`8.denoise`（`0.52 ~ 0.68`）。
3. **[`03_pixel_tile_bg.json`](../tools/comfyui/workflows/03_pixel_tile_bg.json)**（夜境无缝像素地砖）
   - 用途：生成低对比度夜境青石板/竹林地面底图，配合后处理四边无缝混合。

---

## 三、确定性像素对齐与场景验收（`tools/comfyui/align_and_pack.py`）

所有 ComfyUI 产出的原始 PNG 必须经过统一后处理，杜绝“半像素 / 大小不一 / 基线抖动”：

```bash
# 1. 前景精灵/古碑去底 + 真实像素网格量化 + 1px 深玄褐描边 + 统一脚底基线
python tools/comfyui/align_and_pack.py sprite --src raw.png --dst assets/sprites/enemy_lantern.png --native 64 --scale 2

# 2. 夜境无缝地面砖（四边无缝循环混合 + 低对比冷青墨压暗锁）
python tools/comfyui/align_and_pack.py tile --src raw_tile.png --dst assets/tiles/bamboo_courtyard.png --native 64 --scale 2

# 3. 合成「场景叠加验收图」（将地面、小怪、古碑、自机与模拟高对比弹幕拼在同一张图上验可读性）
python tools/comfyui/align_and_pack.py board --tile assets/tiles/bamboo_courtyard.png --out artifacts/comfy_verify_board.png \
  --item "youmu=assets/sprites/youmu_wuxia_test.png" \
  --item "lantern=assets/sprites/enemy_lantern.png" \
  --item "stele=assets/sprites/stele_hakurei.png"
```
