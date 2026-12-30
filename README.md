# 孤刃长夜

一款以 **Maaack/Godot-Game-Template** 为基座、按 **agent-sprite-forge** 的精灵规格与帧校验工作流制作月夜武侠像素美术的 2D 俯视角割草肉鸽原型（Godot 4.8，GL Compatibility，1280×720）。

你是一名孤刃客：只管走位，刀会自己出鞘。在竹影、月色与石灯之间撑过六分钟长夜，从每次“破境”的三张牌里选兵器与心法，击破三位血衣 Boss，等一场天明。

**网页版（无需安装 Godot）：<https://wujiansy.top/roguelike/>** —— 桌面浏览器直接打开；首次加载约 20 MB（gzip 后），加载页会自动跳入主菜单。构建、Nginx 配置、发布与回滚步骤见 **[docs/WEB_DEPLOY.md](docs/WEB_DEPLOY.md)**。

![主菜单](docs/screenshots/main_menu.png)

| 对局 | 破境三选一 | Boss 战 |
| :---: | :---: | :---: |
| ![游玩](docs/screenshots/gameplay.png) | ![升级](docs/screenshots/levelup.png) | ![Boss](docs/screenshots/boss.png) |

> 以上均为当前版本的真实游戏截图（1280×720）。采集方式与测试局限见 [tests/README.md](tests/README.md)。

## 当前已经能玩什么

- **完整一局流程**：主菜单 → 开场淡入 → 对局 → 升级三选一 → 暂停 / 重开 → 失败或胜利结算 → 再战 / 返回山门。
- **自动攻击 + 手动走位**：WASD / 方向键移动，四把兵器自动索敌开火；`ESC` 或 `P` 暂停。
- **六分钟波次与三位 Boss**：02:00 血衣护法、04:00 血衣长老、05:00 最终 Boss 血衣宗主；Boss 有蓄力预警 + 冲锋、半血召唤援军，宗主在 06:00 仍存活会狂暴。击杀宗主并撑到 06:00 即“天明 • 凯旋”。
- **构筑**：1 把初始兵器 + 3 把可解锁兵器（各 5 重），7 种心法（各 5 重）；升级面板三选一，支持鼠标、`↑/↓ + Enter`、数字键 `1/2/3`。
- **敌人**：近战山匪、高速疾影刺客、保持距离施放血刃的邪教武僧；击杀掉魂火经验球、概率掉回春葫芦。
- **菜单与设置**：设置面板可调主音量 / 音乐 / 音效并自动保存；另有暂停菜单、带背景的升级与结算面板、带淡入与烛光装饰的标题页。
- **局外记录**：`MetaProgression` 自动把魂火、对局次数、胜场、最长存活与最高斩敌写入 `user://mingyue_progress.cfg`，主菜单展示“魂火 / 最长存活 / 最高斩敌”（当前不消费魂火）。
- **界面**：接入三款 OFL 中文字体（马善政、站酷小薇、缝合像素）与统一月夜主题；当前版本为纯视觉，无音频资源（总线与音量设置已预留）。站酷小薇的 `回` 字形有缺陷，正文以“恢复”、心法“长春诀”避开，分隔符统一用 `•`；改 UI 文案前请看 [docs/WEB_DEPLOY.md](docs/WEB_DEPLOY.md) 的“字体注意”。

详细的数值、状态机、敌人与兵器表见 **[docs/DESIGN.md](docs/DESIGN.md)**。

## 快速开始

1. 安装 **Godot 4.8**（标准版即可，无需 .NET）。本项目实际使用 macOS 版 4.8.stable 验证，语言为 GDScript，渲染器为 GL Compatibility。
2. 在 Godot 项目管理器导入本目录的 `project.godot`，按 `F5`；或命令行：

   ```bash
   godot --path /path/to/Roguelike-game
   ```

主场景是 `res://scenes/menus/main_menu/main_menu.tscn`。首次打开时 Godot 会导入 `assets/art` 下的像素画与字体。

不想装引擎也可以直接玩网页版：<https://wujiansy.top/roguelike/>（Godot 4.8 Web 导出，桌面浏览器 + 键盘）。

### 操作

| 操作 | 按键 |
| :--- | :--- |
| 移动 | `W A S D` 或方向键（输入动作 `move_forward / move_backward / move_left / move_right`） |
| 暂停 / 恢复 | `ESC` 或 `P` |
| 升级选择 | 鼠标点击卡片；`↑ / ↓` 选择，`Enter` 确认；`1 / 2 / 3` 快速抉择 |
| 菜单 | 鼠标点击；升级面板也支持数字键；其余界面可用方向键 + Enter 聚焦操作 |

> 输入映射以 `project.godot` 的 `[input]` 为准；四个移动动作除 WASD / 方向键外还留有手柄左摇杆轴向绑定，但手柄未实测。

## 验证情况

本地（macOS，Godot 4.8.stable）已实际运行：

| 检查 | 结果 |
| :--- | :--- |
| 无窗口冷启动主菜单（120 帧自动退出） | 退出码 0，无 ERROR / WARNING |
| 整局无窗口模拟（`tests/sim_full_run.gd`，默认种子 1） | 自动走位机器人到达胜利结算：`elapsed=360.02`，`kills=912`，`level=85`，四兵器与七心法全部满重。对局随机已全部收口到种子化 RNG，可复现；种子 4 / 15 / 17 / 20 / 22 也可通关，其余试过的种子会中途阵亡 |
| 真实窗口 GUI 冒烟（`tests/gui_smoke.gd`，合成鼠标键盘事件） | **25 项 PASS，0 FAIL**：设置打开 / 自动保存 / 关闭、开局、ESC 与 P 暂停恢复、升级卡片鼠标点击与属性变化、暂停重开、失败 / 胜利结算、存档累计 |
| Web 导出与线上站点 | 单线程 Web 构建 9 个文件、41.3 MB（gzip 后约 20 MB）；<https://wujiansy.top/roguelike/> 已实测：冷加载 → 主菜单 → 开场 → 对局 → 暂停恢复；`/`、`/blog/`、`/api/` 原站点行为未变 |
| 美术与文档一致性 | `tools/art/verify_art.py` 校验规格目录与实际资源；`verify_art.py --check-docs` 校验 AI 生图接入文档中的路径 |

**边界请知悉**：自动整局模拟使用固定折线风筝走位的机器人，不是会躲避的智能 AI；换种子或改动数值后默认种子 1 也可能不再通关，它验证的是“完整流程可完成且无报错”，不是平衡性证明。当前没有任何音频文件，手柄、触屏与移动端均未适配；Web 版只承诺桌面键盘浏览器，Cold load 视网络状况可能需要几十秒（本次验证线路约 61 秒）。

复现命令、隔离存档方法与截图采集脚本说明见 [tests/README.md](tests/README.md)。

## 美术：当前是代码生成的像素画，AI 生图位已预留

- 现有角色、敌人、Boss、兵器弹道、拾取物、技能图标、地面与菜单背景，全部通过 `tools/art/generate_specs.py` + `generate_backdrop.py` + `generate_vfx.py` 以 Pillow **代码生成**；规格组织与逐帧校验遵循 agent-sprite-forge 的精灵规格方法（尺寸、帧网格、方向、锚点、调色板）；没有调用任何 AI 生图模型。
- 想之后用 AI 生图补强？见 **[docs/ART_PIPELINE_AI_HANDOFF.md](docs/ART_PIPELINE_AI_HANDOFF.md)**：文档给出逐项规格、提示词方向、输出尺寸 / 透明背景 / 对齐要求，以及 `assets/art/ai_generated/` 覆盖协议（把同名 PNG 放进去、重启项目即可生效，无需改代码）。
- 重新生成或校验现有像素画：

  ```bash
  python3 -m pip install pillow     # 需要 Python 3 与 Pillow；macOS 若报 _imaging 架构不匹配，请在当前架构的 venv 中重装
  python3 tools/art/generate_specs.py      # 需要 Python 3 与 Pillow
  python3 tools/art/verify_art.py --check-docs
  ```

  > 本次验证通过一个 arm64 的 Python 3.12 + Pillow 13.0.0 独立环境执行（`exit 0`，无 AI 覆盖图，游戏使用全部原素材）；系统自带的 Python 3.11 因 Pillow 是 x86_64 构建而无法加载 `_imaging`，属于本机解释器环境问题，不是项目代码或素材问题。

## 项目结构

```text
project.godot                    Godot 项目设置、输入映射、MetaProgression 自动加载、全局主题
scenes/
  menus/main_menu/               主菜单（当前主场景）
  game/game.tscn                 对局场景（根节点 + 脚本，实体与 HUD 运行时构建）
  opening/opening.tscn           备用开场场景（未作为主场景）
  menus/options_menu/, windows/  保留自模板的选项菜单场景与复用窗口（当前主流程未直接实例化）
scripts/
  autoload/meta_progression.gd   存档、累计数据、设置读写
  game/                          game_data、game、player、enemy、projectile、pickup、poison_pool、fx、damage_number、arena_ground
  art/art_registry.gd            纹理 / SpriteFrames 统一入口，支持 ai_generated 覆盖
resources/themes/moonlit_blade.tres   统一 UI 主题
assets/
  art/                           像素画、背景、图标、ai_generated/ 覆盖目录
  fonts/                         三款 OFL 字体及许可证
  audio/                         空目录（music/、sfx/），待接入
tools/art/                       像素画规格、生成脚本与校验脚本
addons/                          来自 Maaack/Godot-Game-Template 的四个插件源码（当前未在项目设置中启用）
docs/                            设计与 AI 生图交接文档、展示截图
tests/                           整局模拟、GUI 冒烟、截图采集脚本与说明
```

`scenes/menus/options_menu/` 与 `scenes/windows/` 以及 `addons/maaack*` 是模板残留；当前运行时使用的是 `main_menu.gd` 内自建的设置面板与 `game.gd` 内的暂停 / 结算面板。是否清理由后续二次开发决定。

## 已知限制与下一步

- 无音效 / 音乐；音量滑块已保存但接入资源前不会听到变化。
- 三位 Boss 共用同一套角色帧与动作（仅体型、名称、数值、颜色提示不同）；升级卡片没有独立大图，兵器图标有 4 枚主线图标。
- 只有一张无限无缝平地、一个角色、一个模式；没有精英怪、磁铁道具、局外商店、装备或成就系统。
- 没有设置分辨率缩放 / 键位重绑定界面、没有手柄实测；HUD 坐标按 1280×720 编写。
- 整局随机种子通过 `game.rng` 管理（对局内战斗、掉落、毒池与特效随机已统一收拢到它），只通过 `MINGYUE_SEED` 环境变量注入供测试复现，菜单里尚无种子输入。

建议的下一步：接入音频 → 补 AI 生图（按交接文档）→ 做局外天赋 / 商店消费魂火 → 增加角色、兵器、精英怪与新地图 → 最后再抽离难度 / 关卡配置，并按需制作桌面端发行包。

## 来源、致谢与许可

- 项目基座：[Maaack/Godot-Game-Template](https://github.com/Maaack/Godot-Game-Template)（MIT），详见 [ATTRIBUTION.md](ATTRIBUTION.md) 与 [LICENSE.txt](LICENSE.txt)。
- 像素美术当前由本仓库脚本生成；制作时按 agent-sprite-forge 的精灵规格、帧网格、锚点与可重复校验方法组织规格与校验脚本（未复制其任何美术文件）。
- 字体：Ma Shan Zheng、ZCOOL XiaoWei、缝合像素字体 Fusion Pixel，均为 SIL OFL 1.1 或附带 OFL 授权；许可证文件位于 `assets/fonts/`。
- 游戏灵感来自《吸血鬼幸存者》与《土豆兄弟》等幸存者类作品；本项目没有使用这些游戏的任何素材、名称或代码。

本项目当前自有的代码、像素画与文档建议沿用 MIT 许可发布（见 `LICENSE.txt`，其上为模板原始版权声明）；引入第三方资源前请自行核对并更新 [ATTRIBUTION.md](ATTRIBUTION.md)。
