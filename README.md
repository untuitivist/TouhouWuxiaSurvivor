# 幻想武林 · 残卷异闻（Touhou Wuxia Survivor）

**东方 × 武侠 × 弹幕幸存者** · 基于 **Godot 4.7.1（纯 GDScript + GL Compatibility）**，原生适配 **Windows / Mobile / Web** 三端。

## 核心愿景

- **表层世界**：自古流传的古武秘境与苍凉江湖，讲究招式节奏、轻功身法、劈弹拆招与自由构筑。
- **暗线真相（魂系碎片化叙事）**：随着拾取残卷、触碰古碑、击破 Boss 符卡阶段，细思极恐的违和线索逐渐浮现——整座江湖本身，正是席卷幻想乡的认知大异变。
- **首发双自机（互为 Boss）**：**魂魄妖梦**（楼观劈弹剑客）与 **博丽灵梦**（阵法游斗巫女）。

## 快速启动

Windows 直接双击或运行：

```bat
run_game.cmd
```

若 Godot 路径不同，先设置环境变量 `GODOT_EXE` 指向你的 Godot 4.7+ 可执行文件。

## 飞书知识库与协同中台（Profile: `GAME_MAKING`）

- 知识库首页（项目总览）：https://tcnk7hvflmo2.feishu.cn/wiki/UatOwwyxmibyn7kw5vVcoOeDnPf
- 研发协作中台（多维表格：任务看板 / 魂系碎片叙事 / 武学构筑 / 试玩追踪 / Git 同步日志）：https://tcnk7hvflmo2.feishu.cn/wiki/Lw5gwlhnHijJ7lkty6Rc9ZyinHi

### 仓库 ↔ 飞书一键同步

```bash
python tools/sync_feishu.py all         # 全量同步：核心文档 + 魂系文案 + Git 提交日志
python tools/sync_feishu.py push-docs   # 仅同步 README 与 docs/*.md 到飞书知识库
python tools/sync_feishu.py push-git    # 增量同步最新 Git Commit 到同步日志表
python tools/sync_feishu.py push-lore   # 将 data/lore/fragments.json 推送到魂系碎片表
python tools/sync_feishu.py pull-lore   # 将飞书审核后的魂系碎片表拉回仓库 JSON
```

## 文档导航

- [核心设计支柱与魂系世界观圣经](docs/GAME_PILLARS.md)
- [纯 GDScript 三端技术架构与契约](docs/ARCHITECTURE.md)
- [协作分工与任务包看板](docs/WORK_PACKAGES.md)
