# 测试与截图脚本

以下脚本可在 **Godot 4.8.stable**（Windows / macOS / Linux 桌面版；本轮回归环境为 Windows，GL Compatibility，1280×720）运行。`$godot` 请替换为你的 Godot 4.8 可执行文件路径，命令都在项目根目录执行。

> **务必隔离存档和设置。** 所有测试脚本都会实际写入或重置存档；`gui_smoke.gd` 还会改音量并自动保存。`MINGYUE_SAVE_PATH` / `MINGYUE_SETTINGS_PATH` 是在 Godot 启动时由自动加载 `MetaProgression` 读取的，必须在**启动进程前**设置好，而不是只在脚本内部设置。`gui_smoke.gd` 在未检测到隔离环境时直接以退出码 2 拒绝运行。

## 0. 先设置隔离环境

### PowerShell（Windows，本轮验证用法）

```powershell
$godot = 'C:\path\to\Godot_v4.8-stable_win64_console.exe'
$qa = Join-Path $env:TEMP 'mingyue_qa'
if (Test-Path $qa) { Remove-Item -Recurse -Force $qa }
New-Item -ItemType Directory -Force -Path $qa, "$qa\shots" | Out-Null
$env:MINGYUE_SAVE_PATH     = "$qa\progress.cfg"
$env:MINGYUE_SETTINGS_PATH = "$qa\settings.cfg"
$env:MINGYUE_QA_OUT        = "$qa\shots"
```

### Bash（macOS / Linux / Git Bash）

```bash
GODOT=/path/to/godot
QA=/tmp/mingyue_qa
rm -rf "$QA" && mkdir -p "$QA/shots"
export MINGYUE_SAVE_PATH="$QA/progress.cfg"
export MINGYUE_SETTINGS_PATH="$QA/settings.cfg"
export MINGYUE_QA_OUT="$QA/shots"
```

测试结束后可直接删除整个临时目录（Windows 的 `$qa` / Bash 的 `$QA`），不会影响你的真实存档。不要把 `MINGYUE_SAVE_PATH` 指向自己的真实进度文件。

## 1. 无窗口回归（最快，不需要图形环境）

```powershell
# 成长 / 合成 / 幸运 / Boss 独立帧 / 扩展美术（33 项断言）
& $godot --headless --path . --script tests/test_progression_fusion.gd

# 音频合成、音效池、六轨配乐、Boss 分层与压低（failures=0）
& $godot --headless --path . --script tests/test_audio_director.gd

# 真实 game.tscn 音频集成（64 项断言）
& $godot --headless --path . --script tests/test_audio_integration.gd

# 整局自动模拟（默认种子 1）
& $godot --headless --path . --fixed-fps 60 --script tests/sim_full_run.gd

# 冷启动主菜单 120 帧
& $godot --headless --path . --quit-after 120
```

本轮实测结果：

- `test_progression_fusion.gd`：`PROGRESSION_FUSION_SUMMARY passes=33 failures=0`，退出码 0。覆盖：经验需求严格递增且凸（`xp_needed(l)=8+2l+l²+0.015l³+0.008l⁴`）、前便宜后昂贵（L5→6≈49.9、L20→21=1848、L30→31≈7853）、**真实 `add_xp` 流程**（初始门槛 16.0；11 只山匪 55 修为连升两级到第 3 重，12 只 60 修为连升三级到第 4 重）、L31 境界淬体（气血 160、增伤 ×1.9、移速 +24%）、福缘 5 重=幸运 45、16 兵器（8 基础 + 8 神兵）/ 8 心法一一对应、幸运 5 与 45 的合成率（42.5% / 95%）、400 次采样中合成牌出现次数（170 vs 376）、催化剂已持有与未持有的新兵器曝光对照（123 → 240 vs 123 → 131）、三位 Boss 独立 4 帧与招式模式 `dash/barrage/overlord`、16 枚图标 / 24 张升级卡 / 3 组新弹道可加载。
- `test_audio_director.gd`：`AUDIO_TEST_SUMMARY failures=0`。覆盖 39 个 SFX 目录、4 通道 / 50ms 冷却 / 抢占、±10% 变速与音高微调、六层配乐样本对齐、Boss 前无配乐、Boss 出现后分层淡入与狂暴加强、击杀后归零、压低 6 dB 与多请求叠加恢复等。
- `test_audio_integration.gd`：`AUDIO_INTEGRATION_SUMMARY passes=64 failures=0`。真实对局场景中覆盖脚步 / 兵器攻击 / 大招与对话压低 / Boss 淡入与狂暴 / 击杀后恢复等。
- `sim_full_run.gd`：默认种子 1 到达胜利，`RESULT state=3 victory=true elapsed=360.02 kills=3739 level=34`；4 把神兵为 `flame_talisman` 2、`venom_abyss` 1、`blossom_gale` 1、`moon_eclipse` 1，另有 6 种心法。机器人只是固定折线走位、优先升武器再被动；**不是平衡性证明**，本轮只回归了默认种子 1。
- 冷启动：日志仅有引擎版本横幅，退出码 0，无 ERROR / WARNING。
- **已知警告**：`test_audio_director`、`test_audio_integration`、`sim_full_run.gd` 与 `visual_capture.gd` 在退出时会出现引擎的 `ObjectDB instances were leaked at exit` 警告（本轮分别约 12 / 26 / 57 / 20 个实例）；这是 `SceneTree` 测试脚本生命周期遗留，不是对局脚本错误，退出码均为 0。`test_progression_fusion.gd`、冷启动与 `gui_smoke.gd` 本轮无此警告。

## 2. GUI 冒烟测试（需要图形环境）

```powershell
& $godot --path . --script tests/gui_smoke.gd
```

- 必须先用第 0 节设置 `MINGYUE_SAVE_PATH` 与 `MINGYUE_SETTINGS_PATH`（或 POSIX 的 `/tmp/` 隔离 `HOME`）。缺少隔离环境时退出码为 2，并打印 `REFUSED`。
- 内容：真实窗口、合成鼠标 / 键盘事件，依次验证：主菜单加载 → 打开设置 → 调主音量并自动保存 → 关闭设置 → 点击开始进入对局 → `ESC` 暂停 / 恢复 → `P` 暂停 / 恢复 → 升级面板出现三张卡 → 鼠标点击第二张卡且角色属性实际变化 → 再次升级，验证 `S` 将焦点下移、`W` 将焦点上移，再按 `S` 选中第二张卡并用 `Enter` 确认且属性实际变化 → 暂停菜单点“重新开始”回到全新对局 → 失败结算与存档写入 → “再战一场” → 胜利结算 → “返回山门”回主菜单，且累计记录为 2 局 / 1 胜。
- 本轮实测：**29 项 PASS，0 FAIL**，`FLOW_FAILURES=0`，退出码 0，无 ERROR / WARNING。
- 截图输出到 `MINGYUE_QA_OUT`（本轮为 `flow_settings.png`、`flow_pause.png`、`flow_levelup.png`、`flow_result_defeat.png`、`flow_result_victory.png`、`flow_menu_after.png`）；未设置时输出到 `user://qa/`。没有 `MINGYUE_QA_OUT` 时不会写入 `docs/screenshots`。
- 每次重跑前清空临时 QA 目录；脚本断言累计局数为 2。脚本带 130 秒看门狗，超时会打印 `WATCHDOG_TIMEOUT` 并以 1 退出。
- 要求桌面会话（Windows / macOS / Linux 的图形环境）；无桌面环境时只跑第 1 节，或跳过此脚本。

## 3. 真实窗口视觉采集（需要图形环境）

```powershell
& $godot --path . --resolution 1280x720 --script tests/visual_capture.gd
```

- 输出固定写入仓库内 `tests/shots/`（该目录已被 `.gitignore` 忽略），共 8 张 1280×720 PNG：
  - `game_hud.png`、`game_ult_ready.png`：开局 HUD 与满能量提示；
  - `game_levelup_art.png`：布置成型的构筑并反复抽取直到出现可合成牌，用于人工核对独立卡图、兵器图标、配方与长文案；
  - `game_boss_0/1/2.png`：三位 Boss 的独立待机 / 施法帧与血条名牌（脚本暂停 AI 摆位展示，不代表自然出现站位）；
  - `game_dialogue.png`、`game_result.png`：对话与失败结算。
- 本轮实测：退出码 0；人工查看升级卡、Boss 与底部 HUD 无溢出 / 叠字。`docs/screenshots/levelup.png` 与 `docs/screenshots/boss.png` 已用本轮 `game_levelup_art.png` 与 `game_boss_2.png` 更新。
- 脚本内部虽然也会设置隔离存档，但仍建议启动前先设好第 0 节变量。本轮运行后确认真实用户目录下未生成测试存档。
- 退出时有约 20 个 `ObjectDB` 泄漏警告（见第 1 节说明），退出码仍为 0。

### 可选：旧版展示画面采集脚本

```powershell
$env:MINGYUE_QA_OUT = (Join-Path (Get-Location) 'docs\screenshots')
& $godot --path . --resolution 1280x720 --script tests/capture_showcase.gd
```

- 输出 `gameplay.png`、`levelup.png`、`boss.png`，Boss 时机与站位、升级触发均为展示摆拍。注意：运行它会覆盖 `docs/screenshots/` 下的同名三张文件（包括本轮已由 `visual_capture.gd` 刷新的 `levelup.png` / `boss.png`）；它不保证抽到可合成牌，因此卡面展示不如 `game_levelup_art.png` 有代表性，运行前请确认是否确实要覆盖。
- 仓库内 `docs/screenshots/` 的 `main_menu.png`、`settings.png`、`pause.png`、`result_defeat.png`、`result_victory.png` 保留自上一轮 `gui_smoke.gd` 输出；`gameplay.png` 也是上一轮 `capture_showcase.gd` 的截图。本轮只刷新了 `levelup.png` 与 `boss.png`。

## 4. 扩展美术重生成与校验（不需要 Godot）

```powershell
python -m pip install pillow
python tools/art/generate_expansion_art.py
python tools/art/verify_art.py
```

- `generate_expansion_art.py` 使用 Pillow 生成：三位 Boss 的 3×4=12 帧（56×72）、16 枚兵器图标（64×64）、25 张升级卡插画（256×128：16 兵器 + 8 心法 + `rest`）、3 组新弹道（各 2 帧）与 4 张对照表；支持 `--only bosses|icons|cards|projectiles|sheets`。脚本直接写 `assets/art/characters/boss_*`、`assets/art/ui/weapon_icons`、`assets/art/ui/card_art`、`assets/art/projectiles/*` 与 `tests/shots/expansion_art/`。
- 既有角色 / 普通敌人 / 菜单背景 / 特效 / 旧弹道由 `tools/art/generate_specs.py`、`generate_backdrop.py`、`generate_vfx.py` 生成。
- `verify_art.py` 只校验 `assets/art/ai_generated/` 覆盖目录；当前没有该目录，脚本提示后以 0 退出，表示游戏使用仓库内原素材。它**不检查** `ui/weapon_icons/`、`ui/card_art/`，也不提供 `--check-docs` 参数。升级卡与兵器图标的可加载性由 `test_progression_fusion.gd` 断言覆盖。

## 5. 测试钩子说明

- `MINGYUE_SEED`：`game.gd` 开局读取；未设置时正常随机，设置后按字符串哈希固定本局 RNG 种子。`sim_full_run.gd` 未指定时自动设为 `1`。
- `MINGYUE_SAVE_PATH`：`MetaProgression` 的存档覆盖路径，必须进程启动前设置；GUI 冒烟测试要求非空。
- `MINGYUE_SETTINGS_PATH`：设置文件覆盖路径；GUI 冒烟测试在没有 `/tmp/` 隔离 `HOME` 时要求非空。
- `MINGYUE_QA_OUT`：`gui_smoke.gd` 的输出目录；`visual_capture.gd` 暂不支持该变量，固定写 `tests/shots/`。

## 6. 测试局限

- 所有回归都在无窗口或合成输入下完成，不能替代真人长时间试玩；难度曲线、幸运收益与合成节奏仍需真人手感校准。
- 模拟机器人不会躲 Boss 弹幕；它到达胜利只证明完整流程可完成，不证明每个种子或每种构筑都能通关。
- 未做 Web 导出回归、手柄 / 触屏 / 移动端测试或 CI；若接入 CI，需要自行提供 Godot 4.8、Python 3 + Pillow，以及 GUI 项所需的桌面会话 / 虚拟显示。
