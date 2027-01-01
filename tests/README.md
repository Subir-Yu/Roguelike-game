# 测试与验证说明

工程使用 Godot 4.8（GDScript，GL Compatibility）。初版所有结果均在 **Windows 桌面、Godot 4.8.stable、1280×720** 下取得（2026-12-30）；2026-12-31 平衡性调整后，无窗口测试与整局模拟在 **macOS、Godot 4.8.stable、headless** 下重跑；同日完成 Boss 受击 / 死亡动画 + 半身立绘、对局镜头 1.5× / 每拨 ×1.3 与主菜单「江湖状态」改造后，在 **macOS（Godot 4.8.stable，headless / 真实窗口）** 再次全量回归；同日稍后接入六位 Boss 的 AI 半身立绘（512×512 RGBA）并强化动作表现（蓄力同色光晕 + 冲锋残影）后再次回归；当日最后一轮接入四名侠客的 AI 半身立绘（512×512 RGBA）、四张 512×512 专属兵器图谱、1920×1080 AI 主菜单背景并改版侠客录卡片（1065×633）后再次全量回归（见各节当前结果）。整局模拟与大部分无窗口测试在约 2–4 分钟内完成；全部脚本不依赖第三方测试框架。

> **重要：先隔离存档再跑测试。** 任何真实对局流程（`_finish_run` → `MetaProgression.record_run`）都会写入存档，GUI 测试还会写音量设置。请始终把 `MINGYUE_SAVE_PATH` / `MINGYUE_SETTINGS_PATH` / `MINGYUE_QA_OUT` 指向一次性临时目录；不要指向 `user://mingyue_progress.cfg`。`gui_smoke.gd` 与 `menu_meta_flow.gd` 在缺少隔离变量时会直接拒绝运行；`sim_full_run.gd` 不会自动拒绝，必须由你传入隔离路径。

## 0. 准备（PowerShell，项目根目录）

```powershell
$godot = 'C:\Users\admin\AppData\Local\Godot48\Godot_v4.8-stable_win64_console.exe'  # 换成本机路径
$qa = Join-Path $env:TEMP ('mingyue_qa_' + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path (Join-Path $qa 'shots') -Force | Out-Null
$env:MINGYUE_SAVE_PATH = Join-Path $qa 'progress.cfg'
$env:MINGYUE_SETTINGS_PATH = Join-Path $qa 'settings.cfg'
$env:MINGYUE_QA_OUT = Join-Path $qa 'shots'
# 可选：指定整局模拟种子（默认 1）
# $env:MINGYUE_SEED = '1'
```

Linux / macOS 下把上述三个环境变量按普通 `VAR=value command` 方式传入即可（`HOME` 也建议指向临时目录）。测试脚本会读取 `MINGYUE_SAVE_PATH` 覆盖 `MetaProgression` 的默认存档路径，读取 `MINGYUE_SETTINGS_PATH` 覆盖主菜单的 `user://mingyue_settings.cfg`。**每次跑 GUI 测试建议使用全新的 `$qa` 目录**；复用同一目录时 `menu_meta_flow` 依赖空档开始（它自己使用该目录作为隔离库）。

## 1. 脚本一览与当前结果

| 脚本 | 类型 | 当前结果（2026-12-31 深夜：30 分钟长局 / 远程怪减量 / 弹幕上限 / 河桥与实体房屋后重跑） |
| :--- | :--- | :--- |
| `tests/test_progression_fusion.gd` | 纯数据 / 逻辑，headless | **49 PASS / 0 FAIL**，退出码 0（30 分钟排期断言已更新） |
| `tests/test_boss_telegraph.gd` | Boss 数据驱动招式 / 地面预警 / 走位躲避，headless | **43 PASS / 0 FAIL**，退出码 0（Boss 气血 2400/10000/42000、排期 420/960/1620 断言已更新） |
| `tests/test_stele_minimap.gd` | 石碑 / 招募令 / 迷你地图，headless | **48 PASS / 0 FAIL**，退出码 0（2027-01-01 迷你地图精简后重跑） |
| `tests/test_roster_art.gd` | 侠客专属美术回归（四名侠客 AI 立绘 / 专属兵器图谱 / 像素帧与图标回退），headless | **38 PASS / 0 FAIL**，退出码 0（2026-12-31 重跑） |
| `tests/test_meta_progression.gd` | 局外逻辑 + 存档读写，headless | **49 PASS / 0 FAIL**，退出码 0（2026-12-31 重跑） |
| `tests/test_audio_director.gd` | 音频合成 / 调度，headless | `AUDIO_TEST_SUMMARY failures=0`，退出码 0（2026-12-31 单独重跑） |
| `tests/test_audio_integration.gd` | 真实 `game.tscn` 音频生命周期，headless | **64 PASS / 0 FAIL**，退出码 0（2026-12-31 隔离存档重跑） |
| `tests/test_touch_adaptation.gd` | 触屏 / 桌面双模式输入与提示适配，headless | `MINGYUE_TOUCH=1`：**65 PASS / 0 FAIL**；`MINGYUE_TOUCH=0`：**39 PASS / 0 FAIL**；退出码 0（2027-01-01 HUD 重排后重跑） |
| `tests/test_hud_layout.gd` | HUD 重排版式与状态回归（经验条 / 境界徽章 / 兵器心法背包 / 世界空间血条 / 浮层显隐 / Boss 全屏演出几何），headless | `MINGYUE_TOUCH=0`：**60 PASS / 0 FAIL**；`MINGYUE_TOUCH=1`：**62 PASS / 0 FAIL**；退出码 0（2027-01-02 Boss 登场演出改版后重跑） |
| `tests/test_boss_intro.gd` | Boss 全屏登场演出回归（时间轴 / 落位震屏 / 中央留白 / 六位立绘与主题色 / 重开重置），headless | **69 PASS / 0 FAIL**，退出码 0（2027-01-02 新增） |
| `tests/test_environment_features.gd` | 环境与节奏新特性回归（30 分钟局、远程权重、弹幕上限、河桥通行、房屋实体、AI 素材），headless | **74 PASS / 0 FAIL**，退出码 0（2027-01-01 土路对齐桥面后重跑；含 `RoadLayer` 挂载 / 着色器代码 / 无位图覆盖、机坊地板与 9 种摆件贴图断言，以及土路与桥心对齐 / 着色器 `u_bridge` 参数断言） |
| `tests/test_mobile_perf.gd` | 手机端性能回归（屏外裁剪、伤害数字合批上限、命中特效令牌桶、分离预算），headless | **31 PASS / 0 FAIL**，退出码 0（2027-01-01 新增） |
| `tests/test_foundry_enemies.gd` | 赤炉机坊新怪（独立帧集、刷怪权重、小队与精英轮换），headless | 全部 PASS，退出码 0（2027-01-01 新增） |
| `tests/capture_foundry_roster.gd` | 真实窗口抓取六种机坊新怪展示图到 `tests/shots/foundry_roster.png` | 退出码 0，1280×720（2027-01-01 新增） |
| `tests/capture_map_art.gd` | 真实窗口两张地图 AI 素材采集（`MINGYUE_STAGE=bamboo_night|iron_foundry`、`MINGYUE_QA_OUT=<dir>`），输出 `map_<stage>.png` | 退出码 0，两张 1280×720 截图已存 `tests/shots/map_art_bamboo_night.png` / `map_art_iron_foundry.png`（2027-01-01 新增） |
| `tests/sim_full_run.gd` | 整局机器人模拟（默认 1800 秒 / 30 分钟），headless 固定步长 | 30 分钟 `bamboo_night / swordsman` seed 1 通关：`victory=true` 1800.02s kills=28614 coins=1244 level=67，6 把神兵全部成型（最后一件约 1191.5s），`COINS_PERSISTED=true`，`SIM_EXIT=0` |
| `tests/gui_smoke.gd` | 真实窗口鼠标 / 键盘 GUI 流程 | `FLOW_FAILURES=0`，退出码 0，6 张流程截图（2026-12-31 重跑） |
| `tests/menu_meta_flow.gd` | 真实窗口主菜单 / 江湖状态 / 修行阁 / 侠客录流程 | **236 PASS / 0 FAIL**，退出码 0，15 张截图（2026-12-31 侠客录 AI 美术改版后重跑） |
| `tests/visual_capture.gd` | 真实窗口对局视觉采集 | 退出码 0，8 张 1280×720 截图到 `tests/shots/`（2027-01-01 HUD 重排后重跑；新 HUD 与满配兵器 / 心法背包无溢出） |
| `tests/capture_boss_moves.gd` | Boss 招式地面预警真实渲染采集 | 退出码 0，12 张 1280×720 截图 `tests/shots/telegraph_<boss>_<move>.png`（2026-12-31 新增） |
| `tests/capture_showcase.gd` | README 展示截图采集（可选） | 2027-01-02 重跑退出码 0，输出 `gameplay` / `levelup` / `boss` 3 张到 `MINGYUE_QA_OUT`（`boss` 在终局 Boss 登场 1.5s 时截取全屏演出；`SHOWCASE_OK`） |
| `tools/art/verify_art.py` | 美术覆盖校验（Python + Pillow） | **29 个覆盖文件全部通过，退出码 0**（6 张 Boss 立绘 + 4 张侠客立绘 + 4 张专属兵器图谱 + 1 张主菜单背景 + 14 张环境覆盖：1 张 256×256 不透明机坊钢板底图 + 13 个透明 RGBA 摆件/可破坏物；竹影土路无位图覆盖，由 `RoadLayer` 程序绘制） |

### `test_progression_fusion.gd` —— 成长 / 合成 / 美术回归

```powershell
& $godot --headless --path . --script tests/test_progression_fusion.gd
```

覆盖：五段阶段与雾起 / 血潮 / 精英 / Boss 时间点、`xp_needed` 四次曲线严格递增、`add_xp` 前快后慢的升级次数、境界淬体（最大气血 / 移速 / 伤害）、20 兵器与 10 心法的顺序与数量、10 组合成关系唯一且材料正确、`evolution_chance`（幸运 5→42.5%、45→95%、65 封顶 95%）、材料齐备时合成牌必占栏位且高幸运更容易出现、高幸运对可合成新兵器与催化心法的权重倾斜、破境馈赠必出合成牌或高阶牌、精英参数（`hp_mult/6.5` 与 `elite` 不双乘）、六位 Boss 各自的 `frames` 目录 / 数据驱动招式（每位 6 招、各有处决技、旧 `pattern` 字段已移除）/ 时间表、20 枚兵器图标与 31 张升级卡图实际存在、绯月剑姬 6 帧与磁铁 2 帧存在。失败时打印 `FAIL ...` 并以非 0 退出。

### Boss 美术与动作表示（2026-12-31 下半场）

- 六位 Boss 的 `assets/art/ai_generated/characters/<kind>/portrait.png` 为 512×512 RGBA AI 半身立绘（`minimax-image-h3` 生成，原图 2048×2048 后 LANCZOS 缩至 512）；原 `assets/art/characters/<kind>/portrait.png`（288×248）保留为回退。`art_registry.gd` 的 `texture("characters/<kind>/portrait", fallback)` 自动优先使用覆盖图，Boss 全屏登场演出（`BossIntro`）与菜单提示卡无需额外改动。
- `tools/art/verify_art.py` 新增立绘规则：`characters/<kind>/portrait` 映射到 `assets/art/characters/<kind>/portrait.png`，仅要求 RGBA、正方形且边长 ≥256，不要求透明底；当时运行输出 `6 个覆盖文件通过校验；失败 0`（2026-12-31 收尾轮扩展侠客立绘 / 兵器图谱 / 背景后累计 15 个覆盖文件，见上表）。
- Boss 蓄力时 `enemy.gd` 的 `_charge_aura` 按该招 `_telegraph_color` 在脚下显示脉动光晕；带冲锋招式的四位 Boss（血衣护法 / 血衣宗主 / 熔炉执法者 / 天工主宰）冲刺阶段每 0.07s 由 `Game.spawn_boss_afterimage` 在 `_fx_root` 生成 z=-1 的动作残影，0.24s 淡出并放大 1.06×。已用临时窗口脚本逐 Boss 验证：6 人蓄力光晕可见（alpha 0.33–0.53）、4 位冲锋 Boss 均生成 3 个残影；截图目视正常（临时脚本不入库）。
- 全量回归（headless + 真实窗口）在本次改动后重跑，结果见上表。

### 侠客 AI 立绘 / 专属兵器图谱 / 主菜单 AI 背景（2026-12-31 收尾）

- 四名可操作侠客的 `assets/art/ai_generated/characters/{swordsman,blade_dancer,hammerer,night_owl}/portrait.png`（`night_owl` 即玩家 id `assassin` 的 `art_key`）与专属兵器图谱 `assets/art/ai_generated/weapons/{moon_slash,peach_boomerang,war_hammer,twin_fangs}.png` 均为 512×512 RGBA AI 图（`minimax-image-h3` 生成 2048×2048 原图后 LANCZOS 缩小，无水印；原图与提示词不存入仓库，成图按上述路径落盘）。旧 `assets/art/characters/<art_key>/frames/idle_0.png`（32×32）与 `assets/art/ui/weapon_icons/<weapon>.png`（64×64）保留回退，局内 HUD / 行走帧仍用像素图。
- 主菜单 `scenes/menus/main_menu/main_menu.gd` 的 `Backdrop` 通过 `ArtRegistry.texture("ui/menu_backdrop", "res://assets/art/ui/menu_backdrop@4x.png")` 读取 `assets/art/ai_generated/ui/menu_backdrop.png`（1920×1080 RGB）。侠客录 `_build_portrait_content` 优先显示 AI 立绘（`PortraitArt` TextureRect，STRETCH_KEEP_ASPECT_COVERED，未拥有 0.65 暗化），无覆盖时回退旧 `frames/idle_0.png`；`_build_roster_card` 武器行改为 `WeaponShowcase`（48×48 `WeaponArt` + 「专属兵器」小标与武器名），覆盖键 `weapons/<start_weapon>`，回退 64px 兵器图标。侠客录面板由 1025×655 调整为 **1065×633 @ (107,43)**。
- `tools/art/verify_art.py` 新增规则并扩展候选遍历：角色立绘 `characters/<folder>/portrait` 先回退 `characters/<folder>/portrait.png`（Boss），否则回退 `characters/<folder>/frames/idle_0.png`（侠客）；`weapons/<id>` 回退 `assets/art/ui/weapon_icons/<id>.png`，要求 RGBA、正方形、≥256；`ui/menu_backdrop.png` 要求 16:9 且宽 ≥1280、高 ≥720。实际运行输出 `15 个覆盖文件通过校验；失败 0`。
- `tests/menu_meta_flow.gd` 新增主菜单背景覆盖、四名侠客立绘 / 专属兵器图谱的覆盖与节点断言，并保留回退路径用例（缺失 art_key / frames 仍回退）；`tests/test_roster_art.gd` 第 5 节由“夜枭 / 铁山客专属帧”扩展为四名侠客 AI 立绘 / 图谱 + 回退校验。
- 本轮回归：headless 全部通过（见上表）；真实窗口 `gui_smoke` `FLOW_FAILURES=0`，`menu_meta_flow` **236 PASS / 0 FAIL**。窗口日志中的 `ObjectDB instances were leaked at exit` 仍为已知退出期警告。

### 地图 AI 素材（2027-01-01）

- 新增 10 张 AI 生图环境素材：竹影血夜/赤炉机坊共用的 `rock_0.png`（56×50）、`rock_1.png`（51×52）、`crate_bamboo.png`（51×52）、`crate_foundry.png`（47×54）、`barrel_bamboo.png`（31×50）、`barrel_foundry.png`（29×50）、`machine_foundry.png`（80×72）、`stele_bamboo.png`（76×100）、`stele_foundry.png`（58×98），以及 1 张 256×256 循环平铺底图 `floor_foundry.png`（深蓝铆接钢板）。它们由 `tools/art/process_map_ai_art.py` 从 `docs/art_sources/environment/*_raw.jpg` 处理生成（边缘连通抠图去背、裁切、硬边化、缩放；底图中心裁方后 LANCZOS 缩到 256）。连同已在仓库的 `hut_0～2.png`、`bridge.png`，`assets/art/ai_generated/environment/` 下现共 14 张 AI 环境覆盖。竹影血夜土路曾试过 AI 位图，但弯弯曲曲的路径沿弧长贴图会产生拉伸条纹且不像路，已改回程序化绘制并删除 `road_bamboo.png` 与原始生图。
- `scripts/game/obstacle.gd` 新增 `_prop_texture(name)`，通过 `ArtRegistry.texture("environment/<name>", path)` 读取并**静态缓存**（早期用局部 `load()` 会在 `_draw` 返回后释放资源，渲染成白色矩形，已修复）；`_draw_rock` / `_draw_crate` / `_draw_barrel` / `_draw_machine` / `_draw_stele` 分别优先画 AI 贴图，再叠加阴影、裂纹、呼吸光效；贴图缺失或加载非 Texture2D 时保留原程序绘制回退。
- `scripts/game/road_layer.gd`（`class_name RoadLayer`）：竹影血夜的土路不再用位图，而是像 `RiverLayer` 一样由独立子层以 `ShaderMaterial` 实时绘制。`arena_ground.gd` 在 `bamboo` 主题的 `setup()` 里创建 `_road_layer` 并 `add_child` / `setup(self)`，`_draw()` 不再调用旧 `_draw_path`；地面 z=-100，`RoadLayer` z=0 在河面 z=1 与木桥 z=2 之下。`RoadLayer` 按 `_path_y` 路心线（`sin(x/260)*90 + sin(x/90+1.3)*20`）生成 `x±420`、半宽 50 的带状多边形，UV 仅携带相对相机中心的局部坐标；片元着色器在量化后的世界坐标上（2px 网格）算路沿起伏、踩实土带、干湿土斑、两条随路弯曲的车辙、抖动网格碎石、土粒噪点、暗土路肩与边缘苔痕。无贴图即无弧长映射，弯道处不会出现横向条纹、拉伸或拼缝。
- `scripts/game/arena_ground.gd`：`setup()` 仅读取 `_foundry_tex`；`_draw_foundry` 在 `_foundry_tex` 可用时按世界坐标 256 对齐 `draw_texture` 平铺，否则画底色并走 `_draw_foundry_plates(center, half)`，两种路径之后都保留原有热流管线 / 霓虹灯带 / 淡墨大字叠加。旧 `_road_tex` / `_draw_path` / `_draw_road_texture` / `_band_polygon_x` 等已移除。
- `tools/art/verify_art.py`：`ENV_TILES = {floor_foundry}` 要求 256×256 RGB/RGBA 且完全不透明；`ENV_PROPS`（13 个，含 `hut_0/1/2` 与 `bridge`）要求 RGBA、同时存在透明（alpha=0）与完全不透明（alpha=255）像素并落在各自尺寸区间。实际运行 `29 个覆盖文件… 全部通过`，退出码 0。`tools/art/process_map_ai_art.py` 的 `TILES` 同步删除 `road_bamboo`。
- `tests/test_environment_features.gd` 现 **74 PASS / 0 FAIL**：`_road_layer` 已挂载、材质为含 `road_cy` 的 `ShaderMaterial`、`environment/road_bamboo.png` 不存在（不再使用位图）、`_foundry_tex` 已加载、机坊底图 256×256 且 `detect_alpha()==ALPHA_NONE`、9 张摆件/可破坏物贴图存在且尺寸正确、四角透明、中心不透明；另断言 `GameData.road_y` 在桥两端（`cx±150`）与桥心 `y=92.9` 同高、`RoadLayer._road_cy` 与 `arena_ground._path_y` 同值、着色器 `u_bridge=(cx, 92.9, 150, 510)` 与几何一致、桥外 `±510px` 处接回 `road_base_y` 原弯道。
- 真实窗口采集 `tests/capture_map_art.gd`（`MINGYUE_STAGE=bamboo_night|iron_foundry`）输出 `tests/shots/map_bamboo_night.png` 与 `map_iron_foundry.png`（各 1280×720）：人工查看确认竹影土路呈像素风世界坐标噪声土路，沿弯道自然弯曲并带两道车辙，无横向贴图条纹；机坊钢板无缝平铺并保留热流灯带；两关的岩石、竹/铁箱、竹/铁桶、机关、招募石碑贴图全部正常渲染，无白块、无洋红边，阴影与受损叠层可见。
- 回归：`test_environment_features.gd` 74 PASS / 0 FAIL；`test_stele_minimap.gd` **48 PASS / 0 FAIL**（隔离 `MINGYUE_SAVE_PATH` 重跑，新增 3 条断言确认迷你地图不绘制河流 / 木桥与障碍 / 可破坏物点位、且保留石碑与招募令指引）；`test_progression_fusion.gd` 49 PASS / 0 FAIL；`tools/art/verify_art.py` 29 个覆盖全部通过（退出码 0）。
- 桥路对齐后的真实窗口截图（`MINGYUE_STAGE=bamboo_night`）已覆盖 `tests/shots/map_bamboo_night.png`（1280×720，333,437 字节），确认土路在木桥跨度内居中并与桥面平齐。

### `test_boss_telegraph.gd` —— Boss 招式与地面预警回归

```bash
MINGYUE_SAVE_PATH=/tmp/qa/progress.cfg path/to/Godot --headless --path . --script tests/test_boss_telegraph.gd
```

实例化真实 `game.tscn` 与逐场布置的 Boss，覆盖：六位 Boss 气血（1150 / 3000 / 8400，两关时间表一致）、`moves` 数据驱动（移除 `pattern` / `cast_anims`，每位 6 招且各有 1 个 `execution_only` 处决技）、每招预警几何与实际伤害范围一致（`dash` 直线长宽、`cone` 半角与长度、`circle` 锁定玩家落点、`self_aoe` 自身半径、`zones` 每段目标 + 偏移 + 半径 + 总时长、`ring_shot` 自身预警圈）、处决技半血前不出现 / 半血后进入候选、超远距离不选招、圆形 AOE 先预警后伤害（倒计时内不结算、到时命中范围内玩家、圈外安全）、`LEVEL_UP` 暂停时预警冻结并在恢复 `RUNNING` 后继续、旋斩（`whirl_blades`）前摇内不受伤 / 到时命中 / 圈外躲避、扇形斩（`cleave`）正前命中 / 背后不中 / 侧面超出半角不中、冲锋（`shadow_dash`）预警期间 Boss 原地且玩家不受伤、冲刺阶段命中并位移等于预警线长（实测 326，断言 300 < 位移 ≤ 345）、看到直线后横向移出可躲、连锁地裂（`blood_rush`）前摇与延迟内不受伤 / 第一段到时命中 / 生成后立刻移出全部红圈可躲、真实 `_spawn_boss(BOSS_SCHEDULE[0])` 生成 1150 血护法并在 2.4s 内出手生成预警、取消后预警节点清空。共 42 项断言。

### `test_meta_progression.gd` —— 局外成长回归

```powershell
& $godot --headless --path . --script tests/test_meta_progression.gd
```

必须传入隔离 `MINGYUE_SAVE_PATH`（脚本开头会检查）。覆盖：初始金币 / 魂火 / 默认大招 / 默认侠客；`record_run` 魂火公式与灵钱累计（旧断言已按「灵钱也入账」的新语义更新，不再把 160 当最终魂火）；同局重复累计 / 几场累加；三家大招价格（0 / 220 / 320）、余额不足拒绝、购买即装、装备 / 卸下、三条线淬炼费用（40 / 55 / 35 × 当前级+1，最高 4 级）与满级拒绝；角色 180 灵钱解锁、自动切换、已拥有才能切换；`load_progress` 往返与旧 / 损坏档回退默认。

### `test_audio_director.gd` —— 音频导演回归

```powershell
& $godot --headless --path . --script tests/test_audio_director.gd
```

覆盖 46 个 SFX（20 个兵器独立音色 + 26 个其他）全部已注册且可合成；每 id 的池上限 4 通道、50ms 冷却（并发触发不超上限，冷却后恢复）；每次播放覆盖 ±10% 速度与微调音高的有效范围；六层同步循环（128 BPM、30.0 秒 / 720000 采样）的循环长度 / 位置对齐；无 Boss 期间配乐保持静默（初始数值）；Boss 出现后鼓点 / 旋律层分层淡入并收敛到激昂增益；Boss 死亡后归零回落；对话 / 大招压低 6 dB，多个压低 token 叠加只压一次、全部释放才恢复。输出 `AUDIO_TEST_SUMMARY failures=<n>`，`failures=0` 为通过。首次运行会合成 / 预热全部流，测试给它约 2 秒等待（实际在 Windows 上约 1–1.5 秒完成，曾因机器冷启动把边距调到 3600 帧）。

### `test_audio_integration.gd` —— 真实对局音频集成

```powershell
& $godot --headless --path . --script tests/test_audio_integration.gd
```

实例化真实 `scenes/game/game.tscn`；脚本自己把 `MINGYUE_SAVE_PATH` 指向 `user://qa/...` 隔离存档并在结束清掉。覆盖：真实移动触发脚步；20 种兵器（通过合法配置）/ 大招 / 对话 / Boss 出生 / 半血施法 / 狂暴 / 击杀恢复的事件接线；对话压低与关闭恢复；大招持续期间压低与结束恢复；Boss 出现配乐淡入、击杀后回落；测试结束不会把 Boss / 压低 token / 配乐状态留在下一次运行。共 64 项。

### `test_roster_art.gd` —— 侠客专属美术回归

```bash
MINGYUE_SAVE_PATH=/tmp/qa/progress.cfg MINGYUE_SETTINGS_PATH=/tmp/qa/settings.cfg \
  path/to/Godot --headless --path . --script tests/test_roster_art.gd
```

无窗口校验：`GameData.CHARACTERS` 中 `hammerer.frames/art_key` 指向 `assets/art/characters/hammerer`（`characters/hammerer`），玩家 `assassin`（夜枭）指向 `assets/art/characters/night_owl`（`characters/night_owl`），两者覆盖键与孤刃客、绯月剑姬不同，且配置里不再有 `tint` 复用补丁；两人各 6 张 32×32 透明底帧（idle_0/1、walk_0..3）可加载、像素非空；四名可玩角色 `idle_0` 的像素哈希两两不同；每名新角色的 6 帧像素哈希互不相同（待机呼吸与四向行走确实在变）；夜枭玩家帧不覆盖敌方疾影刺客的 `characters/assassin/frames`；侠客录头像加载路径（`cfg.frames/idle_0.png`）可用；四名侠客的 AI 半身立绘（`ai_generated/characters/<art_key>/portrait.png`）与专属兵器图谱（`ai_generated/weapons/<start_weapon>.png`）均可由 `ArtRegistry.texture` / `CanvasTexture` 正常加载、为 ≥256 的正方形 RGBA，且原 idle_0 像素帧与 64px 兵器图标回退仍然可用。当前 **38 项 PASS / 0 FAIL**。行走帧源文件由 `tools/art/generate_new_roster_art.py` 生成（逐像素手绘、无水印），对照图见 `tools/art/preview_new_roster.png`；半身立绘与兵器图谱由 `minimax-image-h3` 生成（无水印，见 `assets/art/ai_generated/README.md`）。

### `test_stele_minimap.gd` —— 招募令石碑 / 迷你地图回归

```bash
MINGYUE_SAVE_PATH=/tmp/qa/progress.cfg MINGYUE_SETTINGS_PATH=/tmp/qa/settings.cfg \
  path/to/Godot --headless --path . --script tests/test_stele_minimap.gd
```

无窗口进入真实 `game.tscn`（依次 `MINGYUE_STAGE=bamboo_night` 与 `iron_foundry`），覆盖：两关 `STAGES` 配置的 `tomb_name` / `relic` / `tomb_pos`（距出生点 > 1800，实际约 2548 / 2546）与 `RELICS` 招募令名称、`令` 字图标；角色解锁仍绑定 `iron_edict / wraith_mask`（旧存档兼容）；竹影血夜与赤炉机坊均生成 `kind="stele"` 的实体可破坏障碍、不再生成 coffin、石碑不可站立且弹幕扫描被阻挡、出生点附近可通行；HUD 中 `MiniMap` 存在、尺寸 172×208、位于 1280×720 画面内且不压击杀面板与对话 / 暂停按钮；`_dir_text` 八方位；迷你地图只保留玩家 / 敌人 / 石碑指引（源码断言不再引用河流 `RIVER_VISUAL_HALF`、桥位 `bridges_in_range`、障碍 / 可破坏物点位绘制代码，且保留石碑目标与「招募令」文字）；击碎石碑后掉出对应招募令拾取物、`_collect_relic` 写入局外存档并满足非金币解锁条件、仅持招募令且金币不足不能解锁。运行需隔离 `MINGYUE_SAVE_PATH`，测试会写入招募令。当前 48 项 PASS / 0 FAIL。

### `test_touch_adaptation.gd` —— 触屏 / 移动端适配回归

```bash
MINGYUE_TOUCH=1 MINGYUE_SAVE_PATH=/tmp/qa/progress.cfg path/to/Godot --headless --path . --script tests/test_touch_adaptation.gd
MINGYUE_TOUCH=0 MINGYUE_SAVE_PATH=/tmp/qa/progress.cfg path/to/Godot --headless --path . --script tests/test_touch_adaptation.gd
```

通过 `MINGYUE_TOUCH` 强制触屏模式（`1`）或桌面模式（`0`，默认桌面角色）跑同一份脚本；进入真实 `game.tscn` 实例并注入触屏事件。覆盖：`TouchMode` 的触屏识别与 `hint()` 文案切换（`{space}` / `{escape}` / `{enter}` / `{wasd}` 等记号在触屏显示为虚拟按键名，桌面保留键盘名）、底部 HUD 提示在两种模式下的文案差异、虚拟摇杆按下 / 拖动向 `move_*` 输入动作注入移动轴、多点触控（摇杆与绝技同时按下）、大招按钮（未满 / 满能量释放 / 余韵冷却提示）、心绪按钮开关对话、对话中触屏「继续 / 合上心绪」按钮、暂歇按钮与头像 / 暂停面板的触屏提示、升级面板提示与点按卡牌、暂停 / 继续后虚拟按键的显隐、隐藏触屏层时释放仍按住的摇杆动作、HUD 与虚拟按键矩形不重叠、新 HUD 背包固定在左上 (12,54)、背包 / 境界徽章 / 提示条 / 虚拟摇杆 / 绝技按钮互不重叠；桌面模式下忽略触摸摇杆与触摸大招、不显示虚拟按键，键盘 / 鼠标路径保持原样。触屏模式共 65 项、桌面模式共 39 项断言（2027-01-02 Boss 登场演出改版后重跑：65 / 39 全部 PASS）。

在 Web 构建（`build/web/`，自定义 `web/shell.html`）上还做了 Chromium 实测（本仓库测试不自动启动浏览器）：桌面 1908×934（键盘 `Enter` 开始对局、键盘焦点在 canvas）、手机模拟 390×844 竖屏（页面给出「请横屏游玩 / 将手机横置，即可继续夜行 / 画面已按横屏布局呈现」提示，画面按横屏布局旋转呈现，对局自动暂歇且提示层拦截误触）与 844×390 横屏触屏（摇杆拖动移动走位、点「心绪」开对话、点「继续」推进、点「暂歇」打开暂停面板、点「继续前行」恢复、点「孤月斩 / 绝技」未蓄满时显示蓄势提示；满能量释放与升级卡片点选由本文脚本的触屏模式 headless 断言覆盖）；由竖流转为横屏后对局自动恢复。见 `docs/WEB_DEPLOY.md` 的「触屏 / 移动端适配」一节。

### `test_hud_layout.gd` —— HUD 重排回归

```bash
MINGYUE_TOUCH=0 MINGYUE_SAVE_PATH=/tmp/qa/progress.cfg HOME=/tmp/qa_home path/to/Godot --headless --path . --script tests/test_hud_layout.gd
MINGYUE_TOUCH=1 MINGYUE_SAVE_PATH=/tmp/qa/progress.cfg HOME=/tmp/qa_home path/to/Godot --headless --path . --script tests/test_hud_layout.gd
```

进入真实 `game.tscn`，无需图形环境。覆盖：顶部经验条位于 (0,0) / 全宽 ≥1279 / 高度 ≤16px / 当前经验与升级阈值 / 满级填充；左上境界与福缘徽章位置、不压经验条且福缘文本归属徽章；兵器 / 心法背包固定 (12,54)、尺寸 ≤320×88、兵器在上排心法在下排、心法空态「尚未习得」与完整词条提示、满配 6 兵器（34×34）与 10 心法（24×24）全部留在面板内不溢出；对话期间背包收起与恢复；主角世界空间血条的 46×7 尺寸、抵消 1.5× 镜头缩放后屏幕宽度仍 46px、跟随移动、三段血量颜色（>50% 绿 / >28% 琥珀 / 其余红）、受击同步与死亡隐藏；击杀面板 / 计时 / 提示条 / Boss 全屏登场演出与背包不相交；BossIntro 覆盖 1280×720、不拦鼠标、初始隐藏、中央留白 ≥180px、顶部文字基线在中央带上方、立绘静止位在 y≥420、底部立绘宽 560 且不出屏；触屏模式下背包 / 摇杆 / 绝技按钮矩形不重叠。2027-01-02 实测桌面 60 项、触屏 62 项全部 PASS，退出码 0。

### `sim_full_run.gd` —— 30 分钟整局模拟（支持 `MINGYUE_STAGE` / `MINGYUE_CHARACTER` 指定关卡与角色，仅测试内存不写存档）

```powershell
& $godot --headless --path . --fixed-fps 60 --script tests/sim_full_run.gd
```

**必须**通过 `MINGYUE_SAVE_PATH` 指向临时档（脚本不会替你保护真实存档）；`MINGYUE_SEED` 未设置时使用种子 1；可选 `MINGYUE_STAGE`（`bamboo_night` / `iron_foundry`）与 `MINGYUE_CHARACTER`（`swordsman` / `blade_dancer` / `hammerer` / `assassin`），仅在测试内存中切换关卡与角色，不写存档。以 60 FPS 固定步长 + 3 倍速运行到结算，不渲染。2026-12-31 镜头 1.5× / 每拨 ×1.3 / Boss 受击与死亡动作改造后（seed 1，macOS headless，四组并发）结果为：

```text
=== bamboo_night / swordsman
COINS_PERSISTED=true run_coins=78 total_coins=78
RESULT state=3 victory=false elapsed=274.17 kills=1618 coins=78 level=22 hurt_by=enemy_shot
SIM_EXIT=1

=== iron_foundry / hammerer
COINS_PERSISTED=true run_coins=649 total_coins=649
RESULT state=3 victory=true elapsed=720.02 kills=10223 coins=649 level=43 hurt_by=enemy_shot
SIM_EXIT=0

=== iron_foundry / assassin
COINS_PERSISTED=true run_coins=503 total_coins=503
RESULT state=3 victory=true elapsed=720.02 kills=8191 coins=503 level=41 hurt_by=enemy_shot
SIM_EXIT=0

=== iron_foundry / blade_dancer
COINS_PERSISTED=true run_coins=444 total_coins=444
RESULT state=3 victory=true elapsed=720.02 kills=8137 coins=444 level=42 hurt_by=enemy_shot
SIM_EXIT=0
```

对比：同一批组合在改造前（镜头 2.0× / 每拨未乘 1.3）分别是孤刀客·竹影血夜通关 720.02s/kills 9477/lv44/387 钱、夜枭·赤炉机坊 8029/43/336、绯月剑姬·赤炉机坊 8830/43/364、铁山客·赤炉机坊 401.27s 阵亡 1991/25/88。可见单种子下机器人结果波动很大：镜头缩小后可视范围与节奏改变、每拨 ×1.3 提高压力与经验来源，铁山客由负转胜而孤刀客在 4 分钟被远处弹幕击杀（`hurt_by=enemy_shot`，脚本不会躲弹幕）。`hurt_by` 由 `player.last_damage_source` 提供（仅 QA 诊断）：`contact:<kind>`、`dash:<kind>:<move>`、`cone/zone/circle/self:<kind>:<move>`、`enemy_shot` 等。这不算真人平衡结论；如要据此调难度，应在多个种子 / 角色上做统计后再调 `WAVE_GROUP_MULT`、`CAMERA_ZOOM` 或阶段公式。

脚本在开局记录 `coins_before = MetaProgression.coins`，结束时断言 `MetaProgression.coins == coins_before + game.coins` 并把结果打印为 `COINS_PERSISTED=...`；不一致则退出码非 0。**不要把 `--time_scale` 设得更高来加速**（弹道会穿透目标）。该机器人只会折线风筝，不会躲 Boss 弹幕；一个种子通关只证明流程可完成，不代表真人难度已调好。

### `gui_smoke.gd` —— 真实窗口 GUI 流程冒烟

```powershell
& $godot --path . --resolution 1280x720 --script tests/gui_smoke.gd
```

需要图形环境（**不能加 `--headless`**）。必须设置隔离的 `MINGYUE_SAVE_PATH`，且 `MINGYUE_SETTINGS_PATH` 或临时 `HOME` 至少一个隔离设置路径，否则拒绝运行。流程：设置面板拖动后自动保存 → 开始对局 → ESC 暂停 → 恢复 → 注入经验打开升级面板 → 鼠标点选 / `W S Enter` 选牌并验证属性变化 → P 暂停 / 重开 → 失败结算 → 返回主菜单确认存档与界面统计 → 再开一局布置胜利结算 → 再战 / 返回。截图写入 `MINGYUE_QA_OUT`（未设时写 `user://qa/`），本轮 6 张：`flow_settings / flow_levelup / flow_pause / flow_result_defeat / flow_result_victory / flow_menu_after`。通过标志 `FLOW_FAILURES=0`。

### `menu_meta_flow.gd` —— 主菜单局外成长真实窗口流程

```powershell
& $godot --path . --resolution 1280x720 --script tests/menu_meta_flow.gd
```

必须提供隔离的 `MINGYUE_SAVE_PATH`；`MINGYUE_SETTINGS_PATH` 与 `MINGYUE_QA_OUT` 用于隔离设置与截图，否则脚本会拒绝或写入 `user://qa`（建议全部显式给）。覆盖：空档主菜单布局与新结构（旧 `RecordRow` / `ProfileRow` 不再存在，标题块与按钮网格不重叠）、主菜单 `Backdrop` 使用 `ai_generated/ui/menu_backdrop.png`、打开 **江湖状态** 浮层核对九项空档文案（通关率 `—` 等）与收集进度 1/4、焦点圈定在「返回」、`ESC` 关闭并回到「江湖状态」按钮；注资并写入战绩（魂火 1366 / 金币 80 / 最长存活 73s / 斩敌 57 / 出征 4 / 通关 1）后重开状态浮层核对 9 个数据与 25% 通关率、真实鼠标点击「返回」关闭并回焦；修行阁初始仅孤月斩 / 灵钱不足态、注资后参悟赤霄敕并自动装备、确认扣款 / 按钮文案 / 数值变化、淬炼三条线（扣款 / 升级 / 满级显示）、满级再点无扣款、余额不足提示、侠客录初始锁定态（四名侠客卡片均显示 AI 立绘 `PortraitArt` 与 48×48 专属兵器图谱 `WeaponArt`，缺失美术键 / 帧时回退路径仍通过）、注资 180 后解锁绯月剑姬并自动切换（立绘不再暗化）、返回主菜单后只保留标题与入口（不再平铺战绩卡，也不显示已装备侠客 / 大招）、重载场景与重载 `MetaProgression.load_progress` 后金币 / 已购大招 / 淬炼等级 / 已选侠客 / 当前大招全部保留、重载后再开江湖状态核对金币 320 / 魂火 1366 / 斩敌 57 / 侠客收集 2/4 / 当前关卡，设置兼容（旧配置不崩）、1280×720 版式边界、焦点圈定与 ESC 关闭。共 **236 PASS / 0 FAIL**（2026-12-31 侠客 AI 美术与侠客录改版后在 macOS 真实窗口重跑通过，`MENU_FLOW_FAILURES=0`，新版侠客录面板 1065×633 @ (107,43) 在 1280×720 内无溢出）；15 张截图（`01_menu_fresh`、`02_status_fresh`、`03_study_poor`、`04_study_rich`、`05_study_upgraded`、`06_study_bought`、`07_study_equipped`、`08_study_maxed`、`09_roster_poor`、`10_roster_rich`、`11_roster_unlocked`、`12_menu_after`、`13_menu_reloaded`、`13b_status_reloaded`、`14_study_insufficient_notice`）。`10_roster_rich.png` 的名称已修复为「桃花飞旋镖」。测试须在运行 `godot --headless --path . --import` 导入新 AI 立绘 / 兵器图谱 / 背景后执行。

### `visual_capture.gd` —— 对局视觉采集

```powershell
& $godot --path . --resolution 1280x720 --script tests/visual_capture.gd
```

需要图形环境；脚本自己在实例化游戏前把 `MINGYUE_SAVE_PATH` 设为 `user://qa/visual_capture_progress.cfg`，不碰真实存档。运行时清空杂兵、设 62 / 100 能量、布置能抽到合成牌的兵器 + 心法（HUD 采集使用 6 兵器 + 6 心法、68% 气血的代表性中期配置）并循环挑种子、再显式 spawn 竹林三位 Boss（截图前调用 `_boss_intro.stop()` 收起全屏演出，截图只展示 Boss 本体与血条）并截对话与结算。输出 8 张 1280×720 PNG 到 `tests/shots/`：`game_hud`、`game_ult_ready`、`game_levelup_art`、`game_boss_0/1/2`、`game_dialogue`、`game_result`。`tests/shots/` 为生成物，已列入 `.gitignore`；README 与 docs 展示图从中挑选后复制到受版本管理的 `docs/screenshots/`。2027-01-01 HUD 重排后重跑并人工查看 `game_hud`、`game_boss_0`、`game_dialogue`、`game_levelup_art`、`game_result`，确认新 HUD 正常、代表性图标无溢出、对话时背包收起。

### `test_boss_intro.gd` —— Boss 全屏登场演出（2027-01-02 新增）

```bash
HOME=/tmp/godot_web_home MINGYUE_SAVE_PATH=/tmp/qa/progress.cfg \
  path/to/Godot --headless --path . --script tests/test_boss_intro.gd
```

在真实 `game.tscn` 中冻结时钟后手动推进 `BossIntro.advance(dt)`：断言 3.6s 时间轴、0.80s 时立绘接近顶部但未触发落位、0.94s `impact` 只触发一次并把 `Game._shake` 抬到 ≥0.37、结束信号只触发一次且节点隐藏、立绘顶边全程 ≥426（`get_clear_band()` 把 y 232–412 留给主角、`TOP_BAND_BOTTOM=232`）、`MOUSE_FILTER_IGNORE`、六位 Boss 512×512 AI 立绘与出招主题色、最终 Boss 标签「最 终 决 战」、无立绘回退不崩、重复 `start()` 重置时间与文案。当前 **69 PASS / 0 FAIL**（`BOSS_INTRO_SUMMARY passes=69 failures=0`）。

### `capture_boss_moves.gd` —— Boss 招式地面预警真实渲染采集

```bash
HOME=/tmp/mingyue_qa MINGYUE_SETTINGS_PATH=/tmp/mingyue_qa/settings.cfg MINGYUE_QA_OUT=tests/shots \
  path/to/Godot --path . --resolution 1280x720 --audio-driver Dummy --script tests/capture_boss_moves.gd
```

需要图形环境（真实窗口）。实例化真实 `game.tscn`，清空杂兵 / 弹幕 / 预警，玩家无敌并站在锚点，放置 Boss 后调用 `_begin_boss_move`，等 0.26s 截取「预警已展开、倒计时尚未走完」的瞬间；每个 Boss 取两种代表性招式（圆 / 扇 / 线 / 自爆 / 连锁圈 / 环射），共 12 张 `telegraph_<boss kind>_<move id>.png`：`telegraph_boss_guardian_blood_rush`、`telegraph_boss_guardian_shadow_dash`、`telegraph_boss_elder_curse_bloom`、`telegraph_boss_elder_blood_array`、`telegraph_boss_lord_cleave`、`telegraph_boss_lord_blood_moon_ring`、`telegraph_boss_furnace_hammer_sweep`、`telegraph_boss_furnace_molten_eruption`、`telegraph_boss_core_thunder_strike`、`telegraph_boss_core_thunder_field`、`telegraph_boss_overseer_edict_dash`、`telegraph_boss_overseer_golden_wheel`。使用 `user://qa/capture_boss_moves_progress.cfg` 并在结束时删除，不碰真实存档。人工查看：红圈 / 扇形 / 直线预警清晰、进度弧走向正确、与 Boss 立绘与 HUD 不冲突。

### `capture_showcase.gd`（旧展示采集，可选）

输出 `gameplay.png` / `levelup.png` / `boss.png` 到 `MINGYUE_QA_OUT` 或 `user://qa`。2027-01-02 重跑（退出码 0，`SHOWCASE_OK`），`boss` 在终局 Boss（血衣宗主）登场 1.5s 时截取全屏演出（顶部「最 终 决 战」+ 大字 + 底部 AI 立绘）；README 正式展示图以 `visual_capture` + `menu_meta_flow` 采集的版本为准。

## 2. 冷启动与美术校验

```powershell
# 冷启动主菜单 120 帧后退出，检查启动日志无 ERROR / WARNING
& $godot --path . --headless --quit-after 120

# 仅校验 assets/art/ai_generated 覆盖层；当前 29 个覆盖文件全部通过
python tools/art/verify_art.py
```

## 3. 已知警告与常见坑（不是回归失败）

- **`ObjectDB instances were leaked at exit`**：`test_audio_director`、`test_audio_integration`、`sim_full_run`、`visual_capture`、`menu_meta_flow` 等 `SceneTree` 脚本退出时会出现（本轮：sim 65、menu 12）。来源是脚本 / 采样流 / 节点在引擎退出顺序下的生命周期；均退出码 0。`gui_smoke` 与冷启动主菜单日志无此警告。不要用 grep 到 `WARNING` 就判断测试失败，要看 `AUDIO_TEST_SUMMARY` / `*_FAILURES` / `SIM_EXIT` / 退出码。
- **时序敏感型用例的偶发失败**：`test_audio_director.gd` 里「55ms spacing passes the 50ms cooldown every time」用真实墙钟 `OS.delay_usec` 检查 50ms 冷却，在 CPU 高负载（与整局模拟 / 窗口测试并发）时偶发 `accepted=52/53` 而失败，单独重跑即 `failures=0`（2026-12-31 本轮并发回归时复现 1 次，单独重跑 2 次均通过）；`menu_meta_flow.gd` 的真实窗口点击同样可能在并发负载下丢焦点，单独重跑得到 `MENU_FLOW_FAILURES=0`、236 项全过。两者都是测试脚手架时序问题，不是游戏逻辑错误。
- **没有 `--headless` 的脚本**：`gui_smoke.gd`、`menu_meta_flow.gd`、`visual_capture.gd`、`capture_showcase.gd` 必须用真实窗口运行；`--headless` 下会报显示 / 渲染相关错误或拿不到截图。无窗口脚本不要传分辨率参数。
- **存档隔离**：本轮曾因测试在未设置隔离存档的情况下调用 `_finish_run`，把测试战绩写进真实 `user://mingyue_progress.cfg`（已删除该次污染）。现在 `gui_smoke` / `menu_meta_flow` 强制要求隔离变量，`test_audio_integration` / `visual_capture` 自行指向 `user://qa/`；跑 `sim_full_run`、`test_meta_progression` 或自定义脚本时请自行设置 `MINGYUE_SAVE_PATH`。测试结束后可检查 `$env:USERPROFILE\AppData\Roaming\Godot\app_userdata\<项目名>\mingyue_progress.cfg` 未被本轮测试修改。
- **Windows 控制台编码**：输出含中文日志时若出现乱码，可先执行 `[Console]::OutputEncoding = [System.Text.Encoding]::UTF8`；不影响退出码与断言。
- **截图版本**：`docs/screenshots/` 中的图片由真实窗口采集，2026-12-31 最后一轮侠客 AI 美术更新了 `main_menu.png`、`status.png`、`study.png`（AI 背景叠加）与 `roster.png`（取自新版 `11_roster_unlocked`：四侠客立绘与专属兵器图谱，1065×633 面板）；`gameplay.png`、`boss.png`、`levelup.png` 沿用同日 Boss 美术更新后的版本（当时对局逻辑已与最终版一致）；`tests/shots/` 每次跑会覆盖。
- **整局模拟时间**：约 2 分钟（Godot 内 `time_scale=3` 推进 720 秒），首次执行不要误以为卡死；日志每 10 秒打印一次进度行。实际耗时取决于机器。
- **`verify_art.py` 不校验图标 / 卡图**：它只查 `assets/art/ai_generated/` 覆盖键；图标与卡图的完整性由 `tests/test_progression_fusion.gd` 与 `tools/art/generate_*.py` 的计数断言覆盖。
