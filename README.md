# 幻想武林 · 残卷异闻（Touhou Wuxia Survivor）

**东方 × 武侠 × 弹幕幸存者** · 基于 **Godot 4.7.1（纯 GDScript + GL Compatibility）**，一套工程原生适配 **Windows / Mobile / Web** 三端。

> **旧版归档说明**：重启前的 C# 版本（《幻想乡 · 夜境异闻》`alpha-0.1.11`，原 `main` 节点 `8f5639b`）已完整保留在分支 **`legacy/csharp-alpha-0.1.11`**，如需查阅或回滚请执行：
> ```bash
> git checkout legacy/csharp-alpha-0.1.11
> ```

---

## 核心特色

- **见招拆招的武侠弹幕手感**：保留东方弹幕与符卡规则，引入轻功闪身、惊鸿擦弹、凝神判定点，以及妖梦「楼观劈弹」与灵梦「阴阳玉/封魔阵化劲」等主动拆招交互。
- **表层古武 × 魂系异变暗线**：初见是苍凉克制的自古武林，随着残卷物语、战场古碑、敌妖低语与 Boss 破防瞬间的「认知裂隙」演出，逐步拼出整座江湖本身正是幻想乡大异变的真相。
- **自由质变构筑 & 自机即 Boss**：首发**魂魄妖梦**与**博丽灵梦**（双身份互为关底 Boss，排除当前自机），自由构筑不硬锁互斥，每次升级追求招式形态质变与心法联动。
- **纯 GDScript 轻量化三端架构**：告别旧版 C# Web 重包袱，全套键鼠（一主一副 + 鼠标键）/ 手柄（左摇杆 + 全按键 + 主机级 UI 导航）/ 触控屏（浮动摇杆 + 左右手互换 + 安全区适配）统一底座。

---

## 飞书研发知识库与协同中台

本项目采用 **Git 仓库 + 飞书知识库** 双轨同步协同（Profile: `GAME_MAKING`）：

- **知识库首页（项目总览）**：https://tcnk7hvflmo2.feishu.cn/wiki/UatOwwyxmibyn7kw5vVcoOeDnPf
- **研发协作中台（多维表格）**：https://tcnk7hvflmo2.feishu.cn/wiki/Lw5gwlhnHijJ7lkty6Rc9ZyinHi
  - 含 6 张核心表：`研发任务看板`、`系统设置与键位规格表`、`魂系碎片叙事表`、`武学构筑与数值表`、`试玩手感与 Bug 追踪`、`Git 提交与同步日志`
- **同步核心文档**：
  - [核心设计支柱与魂系圣经](https://tcnk7hvflmo2.feishu.cn/wiki/RnMCw8nWhiSPvGkNpSRceUopnDn)（本地：[docs/GAME_PILLARS.md](docs/GAME_PILLARS.md)）
  - [纯 GDScript 三端架构契约](https://tcnk7hvflmo2.feishu.cn/wiki/O9Z5wEzIPimFaFkESVRccZeFnLh)（本地：[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)）
  - [协作分工与任务包看板](https://tcnk7hvflmo2.feishu.cn/wiki/M2lrwAUbRiNpAIklsLRcdlAHnPb)（本地：[docs/WORK_PACKAGES.md](docs/WORK_PACKAGES.md)）

### 仓库 ↔ 飞书同步命令

```bash
python tools/sync_feishu.py all         # 一键全量同步（核心文档 + 魂系文案 + Git 提交日志）
python tools/sync_feishu.py push-docs   # 仅同步 README 与 docs/*.md 到飞书知识库
python tools/sync_feishu.py push-git    # 增量同步最新 Git Commit 到同步日志表
python tools/sync_feishu.py push-lore   # 将 data/lore/fragments.json 推送到魂系碎片表
python tools/sync_feishu.py pull-lore   # 将飞书审核后的魂系碎片表拉回仓库 JSON
```

---

## 当前开发进度

| 阶段 | 内容 | 状态 |
| :--- | :--- | :---: |
| **Stage 0** | 纯 GDScript 工程骨架、三大设计支柱、魂系圣经、分工任务包与飞书知识库协同 | 已完成 |
| **Stage 0.5** | 全输入底座（键鼠双槽/鼠标键/手柄 UI 导航/多点触控摇杆）与成熟 4 页签设置系统（含 15 秒画面回退、后台静音/暂停） | 已完成 |
| **Stage 1** | 妖梦 3C 白盒与水墨刀光劈弹手感原型 | 即将启动 |
| **Stage 2** | 垂直切片 M1（双自机互为 Boss + 自由构筑 + Cut-in 与破防裂隙 + 三端 60 FPS） | 规划中 |

---

## 快速启动与验证

### 本地运行（Windows）

双击根目录脚本或在终端运行（默认使用本机 Godot 4.7.1，可通过 `GODOT_EXE` 环境变量覆盖）：

```bat
run_game.cmd
```

### 自动化测试与 UI 截图验收

```powershell
# 1. 无头逻辑回归测试（控制映射、冲突检测、持久化、15 秒回退、手柄 UI 导航）
& $env:GODOT_EXE --headless --path . --script res://tests/unit/test_controls_and_settings.gd

# 2. 真渲染 UI 截图采集（输出 8 张主界面 / 触控预览 / 设置页截图至 artifacts/ui_screenshots/）
& $env:GODOT_EXE --path . --windowed --resolution 1280x720 res://tests/visual/capture_ui_screenshots.tscn
```

---

## 目录结构

```text
├── project.godot               # Godot 4.7.1 纯 GDScript + GL Compatibility 配置
├── docs/                       # 设计支柱、架构契约、协作任务包
├── data/                       # 纯 JSON 静态数据（魂系碎片文案、招式/波次表）
├── scripts/
│   ├── main/                   # 入口与场景流转（main.gd）
│   ├── core/                   # 平台探测与底层通用工具（platform_info.gd）
│   ├── input/                  # 键鼠/手柄目录与统一三端输入中枢（controls_catalog.gd、input_rig.gd）
│   ├── settings/               # 设置单例、JSON 序列化、画面窗口应用器
│   ├── ui/                     # 水墨主题、触控 HUD 与拆分的 settings/* 页签模块
│   ├── combat/                 # [Stage 1] 3C、弹幕池、劈弹/擦弹与心法系统
│   ├── actors/                 # [Stage 1-2] 角色、敌群、Boss 状态机
│   └── vfx/                    # [Stage 1-2] 水墨刀光、残影、Cut-in 与裂隙演出
├── scenes/                     # Godot 场景文件（main / battle / ui）
├── shaders/                    # GL Compatibility 兼容 2D 水墨/裂隙 Shader
├── assets/                     # 矢量图标与按需提取的精简素材
├── tests/
│   ├── unit/                   # 无头核心逻辑回归测试
│   └── visual/                 # 真渲染 UI 截图验收脚本
└── tools/                      # 素材清单 Schema、飞书知识库同步脚本
```

---

## 素材边界

本项目后续按需提取的东方原作点阵/音效素材仅用于个人学习与内部开发验证，不构成原作权利方的公开发行或再分发授权；全部资产引用均通过 `tools/manifests/asset_manifest.json` 隔离管理。
