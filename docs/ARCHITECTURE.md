# 纯 GDScript 三端技术架构与开发契约（Architecture Spec）

> 引擎基线：**Godot 4.7.1** · 语言：**纯 GDScript（零 C# 依赖）** · 渲染器：**GL Compatibility**  
> 目标平台：**Windows / Mobile (Android & iOS) / Web (WebGL 2.0)**

---

## 一、三端同源技术红线（从第一天防翻车）

1. **纯 GDScript + `GL Compatibility`**
   - 彻底避免 C# Web 导出体量爆炸与自编译模板泥潭；一套工程原生一键导出 Windows / Mobile / Web。
   - 所有 2D Shader 必须遵守 **OpenGL ES 3.0 / WebGL 2.0** 语法限制（不使用仅 Vulkan/Forward+ 支持的特性，循环必须有常量上限）。
2. **屏幕与安全区适配**
   - 基准逻辑分辨率：`1280×720`（横屏 Landscape），`stretch/mode = "canvas_items"`，`stretch/aspect = "expand"`。
   - 战斗世界靠 Camera2D 自动扩展视野（无黑边）；所有 HUD 与触屏控件使用 `Anchor` 布局并预留移动端安全区（Safe Area）边距。
   - 像素点阵纹理统一采用 `Nearest` 采样并开启 2D 像素吸附，中文正文字体保留清晰抗锯齿。
3. **统一输入抽象层（`InputRig`）**
   - 战斗逻辑**严禁**直接读取 `Input.is_key_pressed()` 或硬编码键位，统一向 `InputRig` 请求每帧输入快照（极简 3 玩法操作；绝学不止一种且与真气槽解耦，按真气满槽/劈弹计数/惊鸿闪身/凝神蓄势/节拍/危境等条件触发）：
     - `move_vec: Vector2`（归一化方向，支持摇杆/手柄模拟量）
     - `is_focusing: bool`（凝神慢移 / 显露判定点，支持按住或点按切换）
     - `consume_dash_pressed() -> bool`（轻功闪身，带 0.12s 输入缓冲）
   - 移动端 / 触屏设备（或检测到触摸事件时）自动显现左半屏**浮动虚拟摇杆** + 右下角大号**闪身 / 凝神**双键（支持左右手互换）；桌面键盘按键时自动淡隐触屏按钮。
- **自机通性骨架（Character-Agnostic Core）**：所有可玩角色共享同一套 3C 控制器、双圈判定（内受击核心 + 外擦弹环）、数值 HP 条（受击 `0.6s` 无敌帧 + 小圈微清弹震退）、统一 `can_clear_bullet` 消弹回调事件总线，以及 4～5 主动招式 + 4～5 江湖心法 + 2～3 解耦绝学槽位；角色差异通过 `CharacterDef` 数据表注入。
4. **高性能弹幕与敌群架构（Web & 手机稳 60 FPS）**
   - **禁止**为每颗弹幕、每颗经验灵珠或每个飘字创建独立 `Area2D / RigidBody2D` 节点。
   - 高频实体（敌方弹幕、己方弹体、经验灵珠、伤害飘字、水墨刀光残影）采用**数据数组（SOA/紧凑对象池）+ 空间哈希网格（Spatial Hash Grid）+ 单节点自定义 `_draw()` / `MultiMeshInstance2D` 批量绘制**。
   - 固定模拟步长 `60 Hz`（`_physics_process` 驱动核心模拟，渲染插值与视觉粒子解耦）。
   - 性能基准目标（Stage 2 过门线）：同屏 **300 敌人 + 1000 弹幕 + 300 掉落物**，桌面与主流 Web 浏览器稳 60 FPS，中端移动浏览器不卡顿。

---

## 二、目录结构与多人/多助手文件所有权边界

为确保「主程」与「另一位助手」高度并行且**零 Git 合并冲突**，仓库按目录严格划分所有权：

```text
touhou-wuxia-survivor/
├── project.godot               # [主程] Godot 工程配置（纯 GDScript + GL Compatibility + Autoload）
├── run_game.cmd                # [主程] Windows 一键启动脚本
├── docs/
│   ├── GAME_PILLARS.md         # [制作人审核 / 主程维护] 设计支柱与魂系圣经
│   ├── ARCHITECTURE.md         # [主程] 本技术架构文档
│   ├── WORK_PACKAGES.md        # [共用看板] 分工任务包与验收状态
│   └── lore/                   # [助手领地] 世界观设定草稿、对话与碑文文案设计
├── data/                       # [助手领地 - 纯数据，程序只读加载]
│   ├── lore/
│   │   └── fragments.json      # 魂系残卷、古碑、敌妖低语、Boss 裂隙真名对照
│   ├── abilities/              # 招式、破境节点、心法、奇门绝学配置表
│   ├── enemies/                # 小怪、精英、Boss 阶段与弹幕参数配置
│   ├── waves/                  # 15 分钟慢热波次时间线与古碑地标事件表（支持胜后无尽）
│   └── text/                   # UI 与系统本地化文本
├── tools/
│   ├── feishu_config.json      # 飞书知识库与多维表格绑定配置（无密钥）
│   ├── sync_feishu.py          # 仓库 ↔ 飞书一键同步脚本（文档/文案/Git 日志）
│   ├── manifests/              # [助手领地] 原作素材挑选清单（JSON + Schema）
│   ├── extract_assets.py       # [主程 Stage 1.5] 按 manifest 打包紧凑图集
│   └── validate_data.py        # [助手可写 WP-D] 静态数据与引用完整性校验脚本
├── assets/                     # 精简图标、图集、立绘、轻量音频、字体
│   ├── icons/                  # 矢量界面图标（如 reset_arrow.svg）
│   ├── sprites/                # 紧凑 SpriteSheet
│   ├── portraits/              # Cut-in 立绘
│   ├── audio/                  # 轻量 OGG BGM 与音效
│   └── fonts/                  # 字体资产
├── shaders/                    # [主程] GL Compatibility 兼容 2D Shader（水墨刀光、裂隙、宣纸）
├── scenes/                     # [主程] Godot .tscn 场景（按模块拆分）
│   ├── main/                   # 入口场景（Main.tscn）
│   ├── battle/                 # [Stage 1] 战场、水墨夜境地图、Boss 演出舞台
│   └── ui/                     # 独立 UI 场景
├── scripts/                    # [主程] 纯 GDScript 源码（按领域高内聚拆分）
│   ├── main/                   # 入口与场景流转（main.gd）
│   ├── core/                   # 引擎基础工具（platform_info.gd；后续空间哈希/事件总线）
│   ├── input/                  # 三端输入域（controls_catalog.gd、Autoload input_rig.gd）
│   ├── settings/               # 设置与存档域（Autoload settings_manager.gd、profile_serializer.gd、video_applier.gd）
│   ├── ui/                     # 界面层（ink_theme.gd、touch_overlay.gd）
│   │   └── settings/           # 设置弹窗模块（settings_overlay.gd、settings_widgets.gd、tab_gameplay/audio/video/controls.gd）
│   ├── combat/                 # [Stage 1] 3C 控制、弹幕池、劈弹/擦弹、招式与心法触发器
│   ├── actors/                 # [Stage 1-2] 玩家表现层、敌群渲染、Boss 符卡状态机
│   └── vfx/                    # [Stage 1-2] 刀光、残影、Hitstop、震屏、Cut-in 与裂隙演出
└── tests/                      # 自动化验收测试
    ├── unit/                   # 无头逻辑回归（test_controls_and_settings.gd）
    └── visual/                 # 真渲染 UI 截图采集（capture_ui_screenshots.tscn/.gd）
```

---

## 三、核心模块解耦原则

| 层级 | 职责 | 严禁越界 |
| :--- | :--- | :--- |
| **Data (`data/`)** | 静态 JSON 配置（招式数值、心法描述、残卷文案、波次表） | 严禁写入运行时状态；字段变更须同步 Schema |
| **Core (`scripts/core/`)** | `RunState`、`DataLoader`、`SpatialHash`、`SaveManager`、`EventBus` | 不直接操控具体 Sprite 动画或 Shader 参数 |
| **Combat (`scripts/combat/`)** | 玩家 3C、擦弹/劈弹判定、弹幕池更新、心法事件钩子 | 不耦合 UI 节点树路径 |
| **VFX & Actors (`scripts/vfx/`, `scripts/actors/`)** | 格斗动作播放、水墨刀光、Hitstop、Cut-in、认知裂隙 | 不反向修改伤害数值或胜负状态 |
| **UI (`scripts/ui/`)** | 读状态渲染 HUD、收集三选一结果、移动端触控覆盖层 | 不直接修改敌人/弹幕数组 |

---

## 四、Web 包体与素材提取管线规范

- **原素材库位置**（仓库外，绝不整包拷贝进 Git）：`z:\游戏素材\东方Project游戏解包内容`
- **按需提取机制**：
  1. 助手在 `tools/manifests/asset_manifest.json` 中登记需要提取的具体 PNG 帧路径、裁剪区域与目标动画名。
  2. 主程运行 `tools/extract_assets.py`，自动将散帧拼合为紧凑 SpriteSheet（PNG）并导出帧元数据 JSON，将立绘缩放到合适分辨率，音频按需压缩为轻量 OGG。
  3. **Web 首载包体预算**：垂直切片阶段总资源包严格控制在 **8 MB 以内**（对比旧版 21MB+），实现公网秒开。
- **素材合规说明**：仓库内按需提取的原作素材仅用于个人学习与内部开发验证，不视为获得原作权利方公开发行或再分发授权；资源引用全部通过 manifest 隔离，未来可一键替换为原创美术资产。
