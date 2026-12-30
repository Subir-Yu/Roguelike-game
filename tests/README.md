# 测试与截图脚本

以下脚本均在 **Godot 4.8.stable**（macOS，GL Compatibility，1280×720）实测通过；`$GODOT` 请替换为你的 Godot 4.8 可执行文件路径。命令都在项目根目录执行。

> 测试会实际写入存档与设置。**务必使用 `/tmp/` 下的隔离 `HOME` 与 `MINGYUE_SAVE_PATH`**；`gui_smoke.gd` 在未检测到隔离环境时会直接拒绝运行，避免覆盖你的真实存档和音量设置。

## 1. 整局流程模拟（无窗口，最快）

```bash
rm -rf /tmp/mingyue_qa_home && mkdir -p /tmp/mingyue_qa_home
HOME=/tmp/mingyue_qa_home MINGYUE_SAVE_PATH=/tmp/mingyue_qa_home/progress.cfg \
  "$GODOT" --headless --path . --fixed-fps 60 --script tests/sim_full_run.gd
```

- 内容：自动走位机器人完整游玩 6 分钟，自动处理升级三选一，直到胜利 / 死亡结算；退出码 `0` 表示到达胜利结算，`1` 表示未通关或超时。
- 随机性：`MINGYUE_SEED` 环境变量会传给游戏作为本局 RNG 种子；脚本默认在未指定时使用 `1`。对局内战斗、暴击、掉落、毒池与特效的随机调用已统一走 `game.rng`（不再散落全局 `randf`），固定种子即可逐帧复现。实测默认种子 `1`：`elapsed=360.02`，击杀 912，等级 85，四把武器与七个被动全部满级，退出码 0；种子 4 / 15 / 17 / 20 / 22 也可通关。
- 局限：机器人只是“每 55 帧顺时针转 45°、优先升武器、其次被动”的固定路线，不会躲弹道或 Boss 冲锋。试过的其它种子（2、3、5–14、16、18、19、21、23、24）都会中途阵亡，因此它 **不是平衡性证明**，而是一个带通关断言的冒烟测试；换种子、改走位或改数值后，默认种子 1 也可能不再通关。
- 为减少弹道穿透，脚本使用 `Engine.time_scale = 3.0` 与 `--fixed-fps 60`；不要随意调到更高倍速。无窗口下约 20–30 秒跑完。

## 2. GUI 冒烟测试（需要图形环境）

```bash
rm -rf /tmp/mingyue_qa_home /tmp/mingyue_qa_shots && mkdir -p /tmp/mingyue_qa_home /tmp/mingyue_qa_shots
HOME=/tmp/mingyue_qa_home MINGYUE_SAVE_PATH=/tmp/mingyue_qa_home/progress.cfg \
  MINGYUE_QA_OUT=/tmp/mingyue_qa_shots \
  "$GODOT" --path . --script tests/gui_smoke.gd
```

- 内容：真实窗口、真实合成鼠标 / 键盘事件，依次验证：主菜单加载 → 打开设置 → 调主音量并自动保存到 `mingyue_settings.cfg` → 关闭设置 → 点击“踏入长夜”进入对局 → ESC 暂停 / 恢复 → P 暂停 / 恢复 → 升级面板出现三张卡 → 鼠标点击第二张卡且角色属性实际改变 → ESC 暂停菜单点“重新开始”回到全新对局 → 失败结算与存档写入 → “再战一场” → 胜利结算 → “返回山门”回到菜单且累计记录为 2 局 / 1 胜。
- 退出码 `0` 表示全部通过，`1` 表示有失败项，`2` 表示未使用隔离环境。最近一次：**25 项 PASS，0 FAIL**，无 ERROR / WARNING。
- 注意：每次重跑前必须清空 `/tmp/mingyue_qa_home`，因为脚本断言累计局数为 2。脚本内另有 130 秒看门狗，防止断言协程异常后进程挂起。
- 截图默认写入 `user://qa/`；设置 `MINGYUE_QA_OUT` 可指定输出目录。合成测试首次点击设置按钮时若窗口未激活会自动重试一次，这是 OS 窗口激活行为，不是游戏点击失效。
- 系统要求：macOS / Linux 的桌面会话。无桌面环境请只跑第 1 项。

## 3. 展示截图采集（需要图形环境）

```bash
rm -rf /tmp/mingyue_qa_home && mkdir -p /tmp/mingyue_qa_home docs/screenshots
HOME=/tmp/mingyue_qa_home MINGYUE_SAVE_PATH=/tmp/mingyue_qa_home/progress.cfg \
  MINGYUE_QA_OUT="$PWD/docs/screenshots" \
  "$GODOT" --path . --resolution 1280x720 --script tests/capture_showcase.gd
```

- 输出 `gameplay.png`、`levelup.png`、`boss.png`。Boss 出现时机与站位、升级触发都是脚本为展示画面而安排的，不代表自然游玩到该时刻一定出现同样画面。
- 仓库内 `docs/screenshots/` 里的 `main_menu.png`、`settings.png`、`pause.png`、`result_defeat.png`、`result_victory.png` 由 `tests/gui_smoke.gd` 输出重命名而来。

## 4. 冷启动检查

```bash
rm -rf /tmp/mingyue_qa_home && mkdir -p /tmp/mingyue_qa_home
HOME=/tmp/mingyue_qa_home MINGYUE_SAVE_PATH=/tmp/mingyue_qa_home/progress.cfg \
  "$GODOT" --headless --path . --quit-after 120
```

主场景（主菜单）无窗口运行 120 帧后自动退出；退出码应为 `0`，日志除引擎版本横幅外无 ERROR / WARNING。

## 5. 音频自动化验证

```bash
"$GODOT" --headless --path . --script tests/test_audio_director.gd
"$GODOT" --headless --path . --script tests/test_audio_integration.gd
"$GODOT" --path . --script tests/visual_capture.gd
```

- `test_audio_director.gd`：离线构建合成音频表与 6 轨配乐，断言 SFX 池 4 通道 / 50ms 冷却、随机变速 ±10% + 音高微调、配乐无缝循环、各层增益、Boss 出现前整首配乐静音、Boss 出现后六轨淡入与击杀后归零、以及压低（duck）独立计时的行为。末行 `AUDIO_TEST_SUMMARY failures=0` 为通过。
- `test_audio_integration.gd`：加载真实 `game.tscn`，覆盖脚步 / 四武器攻击 / Boss 前探索与杂兵战仅留音效 / 大招与对话压低 6dB / Boss 配乐淡入与狂暴 / 击杀后恢复静音 / 结算回到菜单氛围等 64 项断言；末行 `AUDIO_INTEGRATION_SUMMARY passes=64 failures=0` 为通过。两个脚本都会把 `MINGYUE_SAVE_PATH` 重定向到 `user://qa/` 下的隔离文件并在结束时删除，不会写入真实存档。
- `visual_capture.gd`：需要图形环境，输出 `tests/shots/game_hud.png`、`game_ult_ready.png`、`game_dialogue.png`、`game_result.png` 供人工核对 HUD 与对话框排版（实际窗口验证使用 Windows + OpenGL）。
- 这三个脚本也支持 `MINGYUE_SAVE_PATH` 环境变量；如需完全隔离设置，仍建议按前文方式指定临时 `HOME` / 存档路径。

## 测试钩子说明

- `MINGYUE_SEED`：仅 `scripts/game/game.gd` 开局读取；未设置时正常随机。设置后按字符串哈希固定本局 RNG 种子，用于复现模拟。
- `MINGYUE_SAVE_PATH`：`scripts/autoload/meta_progression.gd` 的存档覆盖路径，仅测试 / 调试使用。
- 项目没有 CI 配置；以上为本地验证脚本，若接入 CI 需自行提供 Godot 4.8 与（GUI 项的）桌面 / 虚拟显示环境。
