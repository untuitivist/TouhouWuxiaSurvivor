# 美术资产插槽与生成规格（Art Slots & Pipeline）

> 原则：**程序绘制仅作为当前风格与构图参考**；所有主视觉柄图、角色立绘与残卷插图均支持**「放图即热替换」**，无需改动 GDScript 代码。

## 1. 界面主视觉与立绘插槽清单

| 插槽用途 | 精确路径（放图即生效） | 推荐分辨率 / 比例 | 构图与风格要求 |
| :--- | :--- | :--- | :--- |
| **开始菜单主视觉柄图** | `assets/title/title_bg.png` | `1920×1080`（16:9，Web 压至 ≤400KB） | 深青靛墨夜境、冷月、远山、博丽古观鸟居与竹林；**左 35% 保持深暗简洁**留给标题与菜单，视觉重心放右侧 65% |
| **开始菜单右半屏主立绘（可选）** | `assets/title/title_hero.png` | `1024×1024` 透明底 PNG | 叠加在右半屏（`x: 42% ~ 100%`）的古风双人/单人水墨立绘；不放时保持纯净山水月夜 |
| **开始菜单书法标题图（可选）** | `assets/title/title_logo.png` | `720×240` 透明底 PNG | 苍劲水墨毛笔字「幻想武林」配朱红小印「残卷异闻」；不放时自动使用程序排版 |
| **魂魄妖梦 · 选角与 Cut-in 立绘** | `assets/portraits/youmu_portrait.png` | `640×420`（半身横幅）或 `512×640`（竖立绘） | 白玉剑客双剑拔刀意境，玉青色调，人物视觉重心偏中上（支持 `KEEP_ASPECT_COVERED` 自动裁切） |
| **博丽灵梦 · 选角与 Cut-in 立绘** | `assets/portraits/reimu_portrait.png` | `640×420` 或 `512×640` | 博丽古观巫女执札立姿，朱红与宣纸白主调，人物视觉重心偏中上 |
| **残卷录条目柄图（可选）** | `assets/codex/<id>.png` | `240×216`（或 `512×512` 方形水墨柄图） | 按 `data/codex/entries.json` 的 `id` 放图即热替换（卡片自动裁剪至 `80×80`、详情裁剪至 `240×216`）；`hero_*` / `boss_*` 无图时自动回退至 `assets/portraits/` 立绘，其余回退至水墨印章占位 |

## 2. 战斗与演出资产（WP-A 衔接）

- 角色动作图集：`assets/sprites/youmu_sheet.png`、`assets/sprites/reimu_sheet.png`
- 敌群与弹幕图集：`assets/sprites/enemies_sheet.png`、`assets/sprites/bullets_sheet.png`
- 生成方式：既可用 AI 生图（如 Nano Banana / ImageGen）产出古风水墨柄图与立绘，也可由 `tools/extract_assets.py` 按 `tools/manifests/asset_manifest.json` 提取原作点阵。
