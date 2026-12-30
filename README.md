# 孤刃长夜

一款以 **Maaack/Godot-Game-Template** 为基座、按 **agent-sprite-forge** 的精灵规格与帧校验工作流制作月夜武侠像素美术的 2D 俯视角割草肉鸽原型（Godot 4.8，GL Compatibility，1280×720）。

你是一名孤刃客：只管走位，刀会自己出鞘。在竹影、月色与石灯之间撑过六分钟长夜，从每次“破境”的三张牌里选兵器与心法，凑齐配方合成神兵，击破三位血衣 Boss，等一场天明。

**网页版（无需安装 Godot）：<https://wujiansy.top/roguelike/>** —— 桌面浏览器直接打开。仓库仍保留 Web 导出预设与发布说明，但 **本次扩展尚未重新导出或上传网页版**；线上站点仍是上一轮发布的版本，不包含本轮的 16 兵器、神兵合成、三位新 Boss 与音频更新。本地游玩请按下方“快速开始”运行 Godot 4.8。

![主菜单](docs/screenshots/main_menu.png)

| 对局（上一轮截图） | 破境三选一（本轮，含独立卡图与图标） | Boss 战（本轮，血衣宗主） |
| :---: | :---: | :---: |
| ![游玩](docs/screenshots/gameplay.png) | ![升级](docs/screenshots/levelup.png) | ![Boss](docs/screenshots/boss.png) |

> 以上均为真实游戏截图（1280×720）。`levelup.png` 与 `boss.png` 由本轮的 `tests/visual_capture.gd` 采集；主菜单与 `gameplay.png` 保留上一轮基线。采集方式与测试局限见 [tests/README.md](tests/README.md)。

## 当前已经能玩什么

- **完整一局流程**：主菜单 → 开局 → 升级三选一 → 暂停 / 重开 → 对话 → 失败或胜利结算 → 再战 / 返回山门。
- **自动攻击 + 手动走位**：WASD / 方向键移动；初始「明月斩」与后续兵器自动索敌开火；`空格` 满能量释放大招「孤月斩」，`E` 开启 / 推进对话，`ESC` 或 `P` 暂停。
- **先快后慢的升级曲线**：每级所需修为按四次曲线增长（开局 16 修为，L10→11 要 223，L20→21 要 1848，L30→31 约 7853）；前期几只小怪就能连升数级，后期升一级需要清掉大波敌人。升级同时提供“境界淬体”：每级 +2 气血上限、+0.8% 移速、+3% 伤害倍率，配合心法避免后期只见等级不涨、角色却不成长。
- **越来越多的后期怪潮**：刷怪间隔随对局进度缩短，越到后期额外出怪的概率越高，同时在场上限提高到 180；总时长仍为 6 分钟。
- **16 把兵器 + 8 种心法**：8 把基础兵器（各 5 重）均可与对应满重条件的心法合成 1 把神兵（共 8 把合成兵器），8 种心法各 5 重。升级面板三选一，支持鼠标、`W / S` 或 `↑ / ↓` 切换、`Enter` 确认、数字键 `1/2/3` 快速抉择；合成牌会标出配方与替换关系。
  - 明月斩 → 月蚀天斩（剑心通明 3 重）
  - 梨花针 → 千锋暴雨（疾风诀 3 重）
  - 月华环 → 太阴星环（聚灵诀 3 重）
  - 葫芦瘴 → 无涯瘴海（长春诀 3 重）
  - 惊雷令 → 九霄雷罚（玄铁护体 3 重）
  - 烈阳符 → 赤日焚天（养气诀 3 重）
  - 青竹剑阵 → 万竹剑域（踏月步 3 重）
  - 桃花回风镖 → 落樱风暴（福缘 3 重）
- **幸运值「福缘」**：基础幸运 5，每重福缘 +8（最高 45）。幸运越高：(1) 材料齐备时合成牌出现概率越高（42.5% → 95%）；(2) 已持有对应心法时，能与其合成的新基础兵器更容易被刷出；(3) 掉落品质更好（天品经验球与回春葫芦概率提高）。
- **三位 Boss 独立外观与招式**：02:00 血衣护法（双刀冲刺）、04:00 血衣长老（法杖点地引导血符弹幕）、05:00 最终 Boss 血衣宗主（大刀冲刺 + 落地血环）；三人各有独立 4 帧像素美术与血条名牌，不再共用一套帧。宗主在 06:00 仍存活会狂暴。击杀宗主并撑到 06:00 即“天明 • 凯旋”。
- **敌人与掉落**：近战山匪、高速疾影刺客、保持距离施放血刃的邪教武僧；击杀掉魂火经验球，概率掉天品魂火与回春葫芦。
- **独立卡图与图标**：16 枚兵器图标（含 8 枚合成神兵）与 25 张升级卡插画（16 兵器 + 8 心法 + 调息）全部为独立生成的像素素材；升级面板同时显示兵器图标、卡图、配方和数值说明。
- **音乐与音效（全部代码合成，无外部音频文件）**：16 把兵器各有独立攻击音色，另含脚步、命中、受击、死亡、施法、升级、拾取、对话、UI 等共 39 个 SFX；音效池单音效最多 4 通道、50ms 冷却，每次播放 ±10% 随机变速并微调音高。配乐为六层同步循环音轨：无 Boss 时不播放配乐，只保留音效；Boss 出现后分层淡入鼓点与主奏；大招与对话时配乐压低 6 dB。音量滑块控制主音量 / 音乐 / 音效。
- **局外记录**：`MetaProgression` 自动把魂火、对局次数、胜场、最长存活、最高斩敌与设置写入用户目录；主菜单展示“魂火 / 最长存活 / 最高斩敌”（当前不消费魂火）。
- **界面**：三款 OFL 中文字体（马善政、站酷小薇、缝合像素）与统一月夜主题；设置、暂停、升级、对话与结算面板均为游戏内自建。站酷小薇的 `回` 字形有缺陷，正文以“恢复”、心法“长春诀”避开，分隔符统一用 `•`；改 UI 文案前请看 [docs/WEB_DEPLOY.md](docs/WEB_DEPLOY.md) 的“字体注意”。

详细的数值、成长公式、兵器表、状态机与已知边界见 **[docs/DESIGN.md](docs/DESIGN.md)**。

## 快速开始

1. 安装 **Godot 4.8**（标准版即可，无需 .NET）。本轮在 Windows + Godot 4.8.stable 上完成桌面回归；项目语言为 GDScript，渲染器为 GL Compatibility。
2. 在 Godot 项目管理器导入本目录的 `project.godot`，按 `F5`；或命令行：

   ```powershell
   Godot_v4.8-stable_win64_console.exe --path C:\path\to\Roguelike-game
   ```

3. 主场景是 `res://scenes/menus/main_menu/main_menu.tscn`。首次打开时 Godot 会导入 `assets/art` 下的像素画与字体；音频在运行时合成，不需要导入外部音频。

### 操作

| 操作 | 按键 |
| :--- | :--- |
| 移动 | `W A S D` 或方向键（输入动作 `move_forward / move_backward / move_left / move_right`） |
| 大招「孤月斩」 | `空格`（能量满时释放；未满只播放提示音） |
| 对话 | `E` 开启；`E / 空格 / Enter` 推进，`ESC` 关闭 |
| 暂停 / 恢复 | `ESC` 或 `P` |
| 升级选择 | 鼠标点击卡片；`W / S` 或 `↑ / ↓` 切换，`Enter` 确认；`1 / 2 / 3` 快速抉择 |
| 菜单 | 鼠标点击；升级面板也支持数字键；其余界面可用方向键 + Enter 聚焦操作 |

> 输入映射以 `project.godot` 的 `[input]` 为准；移动动作还留有手柄左摇杆轴向绑定，但手柄未实测。空格 / E / 数字键为 `game.gd` 直接读取。

## 验证情况

本轮在 **Windows 桌面（Godot 4.8.stable，GL Compatibility，1280×720）** 上实际运行：

| 检查 | 结果 |
| :--- | :--- |
| 无窗口冷启动主菜单（120 帧自动退出） | 退出码 0，日志无 ERROR / WARNING |
| 离线成长回归（`tests/test_progression_fusion.gd`） | **33 项 PASS，0 FAIL，退出码 0**：覆盖经验需求严格递增且凸性、前快后慢的门槛、开局真实经验流（11 只山匪连升两级到第 3 重、12 只连升三级到第 4 重）、境界淬体、16 兵器 / 8 心法的唯一合成关系、幸运 5→45 时合成率 42.5%→95% 及实验统计、幸运对新基础兵器曝光与合成牌出现率的加权、三位 Boss 独立帧与招式、16 图标 / 24 卡图 / 3 组新弹道可加载 |
| 音频导演与合成回归（`tests/test_audio_director.gd`） | `AUDIO_TEST_SUMMARY failures=0`：覆盖 39 个 SFX 目录、4 通道 / 50ms 池、随机变速与音高、6 轨对齐循环、Boss 前无配乐、Boss 分层淡入、击杀后归零、压低 6 dB 与并发压低恢复 |
| 音频实景集成（`tests/test_audio_integration.gd`） | **64 项 PASS，0 FAIL**：真实 `game.tscn` 中脚步 / 兵器攻击 / 大招与对话压低 / Boss 淡入与狂暴 / 击杀后恢复等 |
| 整局无窗口模拟（`tests/sim_full_run.gd`，默认种子 1） | 机器人到达胜利结算：`elapsed=360.02`，`kills=3739`，`level=34`；成型为 4 把神兵（`flame_talisman` 2、`venom_abyss` 1、`blossom_gale` 1、`moon_eclipse` 1）与 6 种心法（`lucky_star` 3、`keen_eye` 3、`breath` 3、`qi_blood` 3、`spirit_gather` 1、`iron_robe` 1） |
| 真实窗口 GUI 冒烟（`tests/gui_smoke.gd`，合成鼠标键盘事件） | **29 项 PASS，0 FAIL，退出码 0**：设置打开 / 自动保存 / 关闭、开局、ESC 与 P 暂停恢复、升级卡片鼠标点击与属性变化、W/S 切换焦点并用 Enter 确认、暂停重开、失败 / 胜利结算、再战、返回主菜单、存档累计 |
| 真实窗口视觉采集（`tests/visual_capture.gd`） | 退出码 0，输出 8 张 1280×720 截图：HUD、满能量提示、合成三选一（独立卡图 + 图标 + 长文案）、三位 Boss 立绘、对话、结算；人工查看无溢出 / 叠字 |
| 美术覆盖校验（`tools/art/verify_art.py`） | 退出码 0；当前无 `assets/art/ai_generated/` 覆盖目录，游戏使用仓库内全部原素材 |

**边界请知悉**：

- 自动整局模拟使用固定折线风筝走位的机器人，本轮只跑了默认种子 1；它验证的是“流程完整可完成且无脚本错误”。难度曲线、合成节奏与后期压力已按需求写入公式和数值断言，但**尚未经过真人长局试玩与多随机种子的大样本平衡验证**，后续仍可基于实际手感微调。
- 音频自动化测试与视觉采集脚本退出时会出现引擎既有的 `ObjectDB instances were leaked at exit` 警告（`test_audio_director` 12、`test_audio_integration` 26、整局模拟 57、视觉采集 20）；这是测试脚本 `SceneTree` 生命周期遗留，不是对局脚本错误，退出码均为 0。`gui_smoke` 与冷启动日志无此警告。
- 当前没有外部音频文件；音频全部运行时合成，不包含人声 / 配音或管弦乐录音。
- 美术全部为 Pillow 代码生成的像素画，没有调用 AI 生图模型；升级卡插画为 256×128、兵器图标为 64×64、Boss 帧为 56×72，不是高分辨率手绘。
- 网页版与线上站点未在本轮重新构建 / 上传，仍为上一轮版本；手柄、触屏、移动端与 Linux / macOS 本轮未重新实测。

复现命令、隔离存档方法、各项脚本说明与已知警告见 [tests/README.md](tests/README.md)。

## 美术：代码生成的像素画，AI 生图位已预留

- 主角、普通敌人、三位独立 Boss、兵器弹道、拾取物、技能特效、地面与菜单背景由 `tools/art/generate_specs.py`、`generate_backdrop.py`、`generate_vfx.py` 生成；本轮新增的 **三套 Boss 帧（每套 4 帧）、3 组新弹道（各 2 帧）、16 枚兵器图标、25 张升级卡插画** 由 `tools/art/generate_expansion_art.py` 生成（共 59 个新 PNG + 4 张对照表）。规格组织与逐帧校验遵循 agent-sprite-forge 的精灵规格方法（尺寸、帧网格、方向、锚点、调色板），没有调用任何 AI 生图模型。
- 想之后用 AI 生图补强？见 **[docs/ART_PIPELINE_AI_HANDOFF.md](docs/ART_PIPELINE_AI_HANDOFF.md)**：文档给出逐项规格、提示词方向、输出尺寸 / 透明背景 / 对齐要求，以及 `assets/art/ai_generated/` 覆盖协议。注意：覆盖协议当前作用于角色 / 弹道 / 拾取物 / 特效 / 菜单背景 / 应用图标；**兵器图标与升级卡插画没有覆盖层**，要替换需直接替换 `assets/art/ui/weapon_icons/` 与 `assets/art/ui/card_art/` 下的同名 PNG（保持尺寸与透明通道）。
- 重新生成或校验现有像素画：

  ```powershell
  python -m pip install pillow
  python tools/art/generate_specs.py
  python tools/art/generate_expansion_art.py
  python tools/art/verify_art.py
  ```

  > `verify_art.py` 只校验 `assets/art/ai_generated/` 覆盖图；当前无覆盖目录时直接以 0 退出。`generate_expansion_art.py` 支持 `--only bosses|icons|cards|projectiles|sheets` 单独重生成某类素材。

## 项目结构

```text
project.godot                    Godot 项目设置、输入映射、MetaProgression / AudioDirector / AudioUI 自动加载、全局主题
scenes/
  menus/main_menu/               主菜单（当前主场景）
  game/game.tscn                 对局场景（根节点 + 脚本，实体与 HUD 运行时构建）
  opening/opening.tscn           备用开场场景（未作为主场景）
  menus/options_menu/, windows/  保留自模板的选项菜单场景与复用窗口（当前主流程未直接实例化）
scripts/
  autoload/meta_progression.gd   存档、累计数据、设置读写
  audio/                         音频合成与调度：audio_synth、audio_sfx_library、audio_music_library、audio_director、audio_ui
  game/                          game_data、game、player、enemy、projectile、pickup、poison_pool、fx、damage_number、arena_ground
  art/art_registry.gd            纹理 / SpriteFrames 统一入口，支持 ai_generated 覆盖
resources/themes/moonlit_blade.tres   统一 UI 主题
assets/
  art/                           角色 / 敌人 / 三位 Boss / 弹道 / 特效 / 拾取物 / 地面 / 菜单背景
  art/ui/weapon_icons/           16 枚兵器图标（64×64）
  art/ui/card_art/               25 张升级卡插画（256×128：16 兵器 + 8 心法 + rest）
  fonts/                         三款 OFL 字体及许可证
  audio/                         空目录（音频为运行时合成，不从此处读取）
tools/art/                       像素画规格、生成脚本与校验脚本（含 generate_expansion_art.py）
addons/                          来自 Maaack/Godot-Game-Template 的四个插件源码（当前未在项目设置中启用）
docs/                            设计、AI 生图交接、网页部署文档与展示截图
tests/                           成长 / 音频 / 整局模拟 / GUI 冒烟 / 视觉采集脚本与说明
```

`scenes/menus/options_menu/` 与 `scenes/windows/` 以及 `addons/maaack*` 是模板残留；当前运行时使用的是 `main_menu.gd` 内自建的设置面板与 `game.gd` 内的暂停 / 结算面板。是否清理由后续二次开发决定。

## 已知限制与下一步

- **美术精度与动画深度**：三位 Boss 已有独立帧集、独立血条名牌与独立招式逻辑，但仍是 2 帧待机 + 2 帧施法的代码像素画；没有八向行走、受击 / 死亡独立动画或半身立绘。升级卡与图标也是代码生成的像素插画，不是 AI 或手绘大图。
- **只有一个角色、一张无缝平地、一个六分钟模式**：没有精英怪、磁铁道具、局外商店、装备、角色切换或成就系统；局外魂火只记录不消费。
- **难度只做了公式与自动冒烟**：后期曲线和刷怪压力已有明确数值实现，但目前没有真人长局与多随机种子的胜率 / 时长分布数据；如果继续打磨，应优先做真人试玩并据此微调 `player.gd` 与 `game_data.gd` 中的公式常量。
- **输入与显示**：没有分辨率缩放 / 键位重绑定界面，没有手柄实测；HUD 坐标按 1280×720 编写；没有触屏与移动端适配。
- **随机种子**：对局随机已统一收拢到 `game.rng`，只通过 `MINGYUE_SEED` 环境变量注入供测试复现，菜单里尚无种子输入。
- **发布物**：本轮未重新导出 Web / 桌面发行包，也未对线上网页版做回归。

建议的下一步：真人试玩并微调难度与幸运收益 → 按交接文档用 AI 生图替换主角 / Boss / 升级卡以提升精度 → 做局外天赋 / 商店消费魂火 → 增加角色、精英怪与新地图 → 再重新导出 Web / 桌面发行包。

## 来源、致谢与许可

- 项目基座：[Maaack/Godot-Game-Template](https://github.com/Maaack/Godot-Game-Template)（MIT），详见 [ATTRIBUTION.md](ATTRIBUTION.md) 与 [LICENSE.txt](LICENSE.txt)。
- 像素美术当前由本仓库脚本生成；制作时按 agent-sprite-forge 的精灵规格、帧网格、锚点与可重复校验方法组织规格与校验脚本（未复制其任何美术文件）。
- 音乐与音效由 `scripts/audio/` 下的 GDScript 在运行时合成，无第三方音频素材。
- 字体：Ma Shan Zheng、ZCOOL XiaoWei、缝合像素字体 Fusion Pixel，均为 SIL OFL 1.1 或附带 OFL 授权；许可证文件位于 `assets/fonts/`。
- 游戏灵感来自《吸血鬼幸存者》与《土豆兄弟》等幸存者类作品；本项目没有使用这些游戏的任何素材、名称或代码。

本项目当前自有的代码、像素画与文档建议沿用 MIT 许可发布（见 `LICENSE.txt`，其上为模板原始版权声明）；引入第三方资源前请自行核对并更新 [ATTRIBUTION.md](ATTRIBUTION.md)。
