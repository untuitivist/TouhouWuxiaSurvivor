# 全像素美术管线规范（All-Pixel v2：128px · 3/4 斜俯视 · 八方向）

本管线基于本机 ComfyUI（`http://127.0.0.1:8188`，RTX 4070 Ti）+ `comfy-mcp` 构建，**全部本地免费出图**，目标是把选人立绘、局内 8 方向战斗精灵、敌人、古碑物件与暗夜庭院地砖锁定在同一套 **3/4 斜俯视像素语法**下。

## 1. 核心透视与尺度锁（v2 规范）

所有参数单一真相源位于 [style_bible.json](file:///z:/games/touhou-wuxia-survivor/tools/comfyui/style_bible.json)：

- **镜头视角**：正交 **3/4 斜俯视（约 35° 俯角，无透视消失点）**
  - **角色 / 敌人**：3.5–4 头身修长武侠比例（方案 B），微俯 3/4 视角，脚底统一由程序叠加 `#0A0D14` 椭圆接地影（严禁 AI 自己画影子）。
  - **八方向规则（5 基准 + 3 镜像）**：仅绘制 **5 个基准朝向** `[S, SE, E, NE, N]`，运行时由 Godot 自动水平镜像得到 `[SW, W, NW]`，兼顾 8 方向手感与资产体量。
  - **地砖**：横宽竖略扁的 **4:3 斜俯石板**（每块 `128×128` 铺 3×4 宽古院石板，南侧带微暗厚边，低对比暗靛蓝 `#101820 ~ #2A3B48`）。
  - **高大场景物件（古碑 / 鸟居 / 石灯）**：严格正交 3/4，**同时可见顶面厚度（20–30%）+ 正面立面（70–80%）**。
- **原生分辨率（相对 v1 全面翻倍，1280×720 视口下 1:1 原生显示）**：
  - 地面无缝地砖：`128×128`
  - 角色 / 常规敌人：`128×128`（`baseline_pad_bottom = 8`，`1px #1E161A` 描边，36 色量化）
  - 精英 / Boss / 古碑：`192×192`（`baseline_pad_bottom = 10`，`1px #1E161A` 描边，40 色量化）
  - 技能 / 掉落图标：`64×64`

## 2. 本地模型栈与采样甜点

- 底模：`animagine-xl-4.0-opt.safetensors`（通过 `extra_model_paths.yaml` 挂载共享目录）
- 像素 LoRA：`pixel-art-xl.safetensors`（角色/物件 `0.72`，大物件 `0.62–0.72`，地砖 `0.68`）
- 采样器：`euler_ancestral` / `normal` / `steps = 24–28` / **`cfg = 5.0`**（实测 5.0 色彩最稳，不烧色）

## 3. 四条专用 ComfyUI 工作流

| 工作流 | 用途 | 关键参数 |
| --- | --- | --- |
| [01_pixel_design.json](file:///z:/games/touhou-wuxia-survivor/tools/comfyui/workflows/01_pixel_design.json) | 新敌人 / 古碑 / 3/4 场景物件单图设计 | 纯蓝/纯品红抠图底，`1024×1024`，`denoise 1.0` |
| [02_pixel_align_ref.json](file:///z:/games/touhou-wuxia-survivor/tools/comfyui/workflows/02_pixel_align_ref.json) | 喂入新立绘或动作/朝向参考图做对齐重绘 | `LoadImage` + `denoise 0.45–0.58`，锁门派服设与 3.5–4 头身 |
| [03_pixel_tile_bg.json](file:///z:/games/touhou-wuxia-survivor/tools/comfyui/workflows/03_pixel_tile_bg.json) | 4:3 斜俯暗夜庭院青石地砖（结构引导 `img2img`） | 先跑 `seed-tile` 生成斜俯石板底图，`denoise 0.54` |
| [04_pixel_5dir_sheet.json](file:///z:/games/touhou-wuxia-survivor/tools/comfyui/workflows/04_pixel_5dir_sheet.json) | 单次出图锁定同一角色的多朝向三视图/转面表 | `1344×768` 宽画幅，保证正/侧/背发饰、衣摆、比例一致 |

## 4. 确定性后处理与同框验收（`align_and_pack.py`）

使用 [align_and_pack.py](file:///z:/games/touhou-wuxia-survivor/tools/comfyui/align_and_pack.py)：

```powershell
# 1) 生成 4:3 斜俯古院石板结构底图（上传给 03_pixel_tile_bg.json）
python tools/comfyui/align_and_pack.py seed-tile --dst artifacts/_comfy_test/tile_seed_oblique.png

# 2) 地砖无缝环绕拼接 + 暗靛蓝明度压制（输出 128x128）
python tools/comfyui/align_and_pack.py tile --src <raw.png> --dst <tile_128.png> --native 128 --scale 1

# 3) 精灵抠图 + 真像素网格对齐 + 1px #1E161A 描边 + 统一脚底基线
python tools/comfyui/align_and_pack.py sprite --src <raw.png> --dst <unit_128.png> --native 128 --scale 1

# 4) 5 基准朝向打包 + 8 方向罗盘预览
python tools/comfyui/align_and_pack.py pack-8dir --S s.png --SE se.png --E e.png --NE ne.png --N n.png --out-strip unit_5dir.png --out-preview unit_8dir_preview.png

# 5) 合成同框验收板（地砖 + 接地椭圆影 + 角色/敌人/古碑 + 测试弹幕）
python tools/comfyui/align_and_pack.py board --tile <tile_128.png> --out <board.png> --item "Youmu=<youmu.png>" --item "Stele=<stele.png>"
```
