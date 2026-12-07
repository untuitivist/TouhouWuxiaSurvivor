# 全像素美术管线规范（All-Pixel v3：立绘风格锁 · IP-Adapter + PixelOE + SelOut）

本管线基于本机 ComfyUI（`http://127.0.0.1:8188`，RTX 4070 Ti）+ `comfy-mcp` 构建，**全部本地免费出图**。核心原则是严格遵循经典日系像素画法则（**干净色块聚类 Clean Clusters + 冷暖色相偏移 Hue Shifting + 选择性描边 SelOut + 零混合像素 No Mixels**），让局内 8 方向精灵、敌人、古碑与庭院地砖和我们的选人立绘 [youmu_select.png](file:///z:/games/touhou-wuxia-survivor/assets/portraits/youmu_select.png) / [reimu_select.png](file:///z:/games/touhou-wuxia-survivor/assets/portraits/reimu_select.png) 保持**同一画师级风格统一**。

## 1. 为什么放弃 `pixel-art-xl` 改用「IP-Adapter 赛璐璐 + PixelOE」？

1. `pixel-art-xl` 偏向欧美复古粗颗粒抖动风，天生带脏噪点和重黑框，与我们清透干净的 32-bit 日系赛璐璐像素立绘风格冲突；
2. 普通 `BOX` 平均缩图会把五官与衣领 1px 细线糊脏；
3. **v3 双段法**：
   - **生图端**：`animagine-xl-4.0-opt` + **`ComfyUI_IPAdapter_plus`（`ip-adapter-plus_sdxl_vit-h` + `CLIP-ViT-H-14`）**，直接喂选人立绘（`style_anchor_portraits.png` / `youmu_style_ref.png` / `reimu_style_ref.png`）做 `style transfer`，源头锁死 2–3 阶清透扁平赛璐璐、冷紫蓝阴影色相和暖棕线稿；
   - **像素化端**：使用 **KohakuBlueleaf PixelOE 1.0.0（`k-centroid` 中心色块下采样）** 精确保护眼睛/衣纹细线，再做 **前景 OpenCV k-means 零抖动色板量化 + 孤立 1px 噪点清除（Clean Clusters）+ 材质自适应选择性描边（SelOut）**。

## 2. 透视、尺度与八方向契约（v3）

单一真相源位于 [style_bible.json](file:///z:/games/touhou-wuxia-survivor/tools/comfyui/style_bible.json)：

- **镜头视角**：正交 **3/4 斜俯视（约 35°，无消失点）**
  - **角色 / 敌人**：3.5–4 头身修长武侠比例（方案 B），原生 `128×128`（1280×720 视口 1:1 像素显示），脚底由程序统一叠 `#0A0D14` 椭圆接地影；
  - **八方向规则**：仅绘制 **5 个基准朝向** `[S, SE, E, NE, N]`，运行时由 Godot 自动水平镜像 `[SW, W, NW]`；
  - **地面无缝地砖**：`128×128`，4:3 宽古院石板（每砖 `3×4` 块大方石），暗靛蓝低对比 `#101820 ~ #2A3B48`；
  - **高大物件（古碑 / 精英 / Boss）**：`192×192`，正交 3/4 同时露顶面 + 正面立面；
  - **图标 / 掉落**：`64×64`。

## 3. 四条 v3 ComfyUI 工作流

| 工作流 | 用途 | IP-Adapter 权重与模式 |
| --- | --- | --- |
| [01_pixel_design.json](file:///z:/games/touhou-wuxia-survivor/tools/comfyui/workflows/01_pixel_design.json) | 3/4 斜俯场景物件 / 敌人设计 | `style_anchor_portraits.png`，`0.28`，`style transfer precise` |
| [02_pixel_align_ref.json](file:///z:/games/touhou-wuxia-survivor/tools/comfyui/workflows/02_pixel_align_ref.json) | 角色单朝向/动作图（吃立绘锁服设+画风） | `youmu_style_ref.png` / `reimu_style_ref.png`，`0.78`，`style transfer` |
| [03_pixel_tile_bg.json](file:///z:/games/touhou-wuxia-survivor/tools/comfyui/workflows/03_pixel_tile_bg.json) | 4:3 宽石板暗夜庭院地砖（结构引导 `img2img`） | `style_anchor_portraits.png`，`0.25`，`style transfer precise` + `tile_seed_oblique.png` |
| [04_pixel_5dir_sheet.json](file:///z:/games/touhou-wuxia-survivor/tools/comfyui/workflows/04_pixel_5dir_sheet.json) | 单次出图锁定同一角色的多朝向全身转面表 | 角色立绘锚点，`0.80`，`style transfer`，`1344×768` |

## 4. PixelOE + SelOut 后处理与同框验收（`align_and_pack.py`）

```powershell
# 精灵：高分抠图 -> PixelOE k-centroid 像素化 -> 零抖动色板量化 -> 孤立噪点清除 -> SelOut 选择性描边
python tools/comfyui/align_and_pack.py sprite --src <raw.png> --dst <unit_128.png> --native 128 --colors 28

# 地砖：PixelOE 下采样 -> 4 边无缝拼接 -> 暗靛蓝压制 + 噪点清除
python tools/comfyui/align_and_pack.py tile --src <raw.png> --dst <tile_128.png> --native 128

# 同框验收板（左侧直贴选人立绘作为 Style Anchor 对比）
python tools/comfyui/align_and_pack.py board --tile <tile_128.png> --anchor assets/portraits/youmu_select.png --out <board_v3.png> --item "Youmu S=<youmu_S.png>"
```
