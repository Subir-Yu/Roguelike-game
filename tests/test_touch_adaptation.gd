extends SceneTree
## 触屏适配自测：触屏模式（MINGYUE_TOUCH=1）与桌面模式（MINGYUE_TOUCH=0）各跑一次。
## 运行：
##   MINGYUE_TOUCH=1 Godot --headless --path . --script tests/test_touch_adaptation.gd
##   MINGYUE_TOUCH=0 Godot --headless --path . --script tests/test_touch_adaptation.gd
## 覆盖：触屏识别、提示文案切换、虚拟摇杆注入移动轴、多点触控（摇杆 + 绝技）、
## 大招按钮释放、心绪/暂歇按钮、对话触屏按钮、升级/暂停浮层提示、HUD 与虚拟按键不重叠。

const STICK_CENTER := Vector2(152.0, 560.0)
const ULT_CENTER := Vector2(1134.0, 572.0)
const DIALOGUE_CENTER := Vector2(1098.0, 154.0)
const PAUSE_CENTER := Vector2(1206.0, 154.0)

var _fails: int = 0
var _passes: int = 0
var _game: Node
var _touch: Node
var _expect_touch: bool = false


func _ok(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS  " + label)
	else:
		_fails += 1
		print("FAIL  " + label)


func _initialize() -> void:
	_run.call_deferred()


func _clear_enemies() -> void:
	for e in _game.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	_game.enemies.clear()
	_game._spawn_accum = -600.0


func _touch_event(index: int, logical_pos: Vector2, pressed: bool) -> void:
	# 游戏逻辑坐标（1280x720）→ 窗口坐标；headless 下窗口只有 64x64，需要换算后注入。
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = root.get_final_transform() * logical_pos
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _drag_event(index: int, logical_pos: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = root.get_final_transform() * logical_pos
	Input.parse_input_event(ev)


func _find_label(node: Node, needle: String) -> Label:
	if node is Label and needle in (node as Label).text:
		return node as Label
	for child in node.get_children():
		var found := _find_label(child, needle)
		if found != null:
			return found
	return null


func _finish() -> void:
	print("TOUCH_ADAPTATION_SUMMARY mode=%s passes=%d failures=%d" % ["touch" if _expect_touch else "desktop", _passes, _fails])
	quit(1 if _fails > 0 else 0)


func _run() -> void:
	_expect_touch = OS.get_environment("MINGYUE_TOUCH").strip_edges() == "1"
	var isolated_save := ProjectSettings.globalize_path("user://qa/touch_adaptation_progress.cfg")
	DirAccess.make_dir_recursive_absolute(isolated_save.get_base_dir())
	OS.set_environment("MINGYUE_SAVE_PATH", isolated_save)

	_touch = root.get_node_or_null("TouchMode")
	_ok(_touch != null, "TouchMode autoload exists")
	if _touch == null:
		_finish()
		return
	_ok(bool(_touch.is_touch()) == _expect_touch, "touch detection matches MINGYUE_TOUCH (%s)" % str(_expect_touch))

	# ---- 提示文案：桌面端与改动前逐字一致；触屏端为虚拟按键提示且不含键盘按键名
	if _expect_touch:
		_ok(_touch.hint_move() == "左侧摇杆移动", "touch move hint")
		_ok(_touch.hint_gameplay("孤月斩").contains("「绝技」") and not _touch.hint_gameplay("孤月斩").contains("空格"), "touch gameplay hint mentions 绝技 and no 空格")
		_ok(_touch.hint_levelup() == "点选一张机缘牌继续", "touch levelup hint")
		_ok(_touch.hint_menu().contains("摇杆") and not _touch.hint_menu().contains("WASD"), "touch menu hint")
		_ok(_touch.hint_pause_footer() == "点按「继续前行」返回战斗", "touch pause footer hint")
		_ok(_touch.hint_dialogue() == "点按下方按钮继续，或合上心绪", "touch dialogue hint")
		_ok(_touch.hint_close_overlay() == "点按「返回」关闭", "touch overlay close hint")
	else:
		_ok(_touch.hint_move() == "WASD / 方向键  移动", "desktop move hint unchanged")
		_ok(_touch.hint_gameplay("孤月斩") == "WASD / 方向键  移动    •    空格 孤月斩    •    E 心绪    •    ESC / P  暂停", "desktop gameplay hint unchanged")
		_ok(_touch.hint_levelup() == "W / S 选择   Enter 确认", "desktop levelup hint unchanged")
		_ok(_touch.hint_menu() == "WASD 移动  •  自动出招  •  空格 孤月斩  •  E 对话  •  1–3 择机缘", "desktop menu hint unchanged")
		_ok(_touch.hint_pause_footer() == "WASD / 方向键 移动   •   ESC / P 继续", "desktop pause footer hint unchanged")
		_ok(_touch.hint_dialogue() == "E / 空格 继续    •    Esc 合上心绪", "desktop dialogue hint unchanged")
		_ok(_touch.hint_close_overlay() == "按 ESC 也可关闭", "desktop overlay close hint unchanged")

	var packed: PackedScene = load("res://scenes/game/game.tscn")
	_ok(packed != null, "game.tscn loads")
	if packed == null:
		_finish()
		return
	_game = packed.instantiate()
	root.add_child(_game)
	await process_frame
	await process_frame
	await process_frame
	_clear_enemies()
	_ok(_game.state == _game.State.RUNNING, "game boots in RUNNING state")
	var tc: Control = _game._touch_controls
	_ok(tc != null, "touch controls node exists")

	# ---- HUD 与提示随设备切换
	_ok(tc.visible == _expect_touch, "touch controls visible only on touch devices")
	_ok(_game._ult_label.visible == (not _expect_touch), "desktop ult label hidden on touch / shown on desktop")
	_ok(_game._ult_bar.visible == (not _expect_touch), "desktop ult bar hidden on touch / shown on desktop")
	_ok(_game._hint_label.visible == (not _expect_touch), "keyboard bottom hint hidden on touch / shown on desktop")
	if _expect_touch:
		_ok(_game._hint_label.text.contains("「绝技」") and not _game._hint_label.text.contains("空格"), "hint label uses touch copy")
		_ok(_game._loadout_panel.position == Vector2(12, 54), "loadout panel pinned top-left on touch")
		_ok(_game._dialogue_touch_row.visible, "dialogue touch buttons visible on touch")
	else:
		_ok(_game._loadout_panel.position == Vector2(12, 54), "loadout panel pinned top-left on desktop")
		_ok(not _game._dialogue_touch_row.visible, "dialogue touch buttons hidden on desktop")

	# ---- 浮层提示文案
	_game.state = _game.State.LEVEL_UP
	_game._populate_level_up()
	if _expect_touch:
		_ok(_game._levelup_footer_label.text.contains("点选一张机缘牌继续") and not _game._levelup_footer_label.text.contains("Enter"), "levelup footer uses touch hint")
	else:
		_ok(_game._levelup_footer_label.text.contains("W / S 选择   Enter 确认"), "levelup footer keeps keyboard hint on desktop")
	_game._on_upgrade_chosen(_game._active_choices[0])
	await process_frame
	await process_frame
	_clear_enemies()
	_ok(_game.state == _game.State.RUNNING, "back to RUNNING after choosing a card")

	if _expect_touch:
		var pause_label := _find_label(_game._pause_overlay, "点按「继续前行」")
		_ok(pause_label != null, "pause overlay uses touch footer hint")
	else:
		var pause_label_kb := _find_label(_game._pause_overlay, "ESC / P 继续")
		_ok(pause_label_kb != null, "pause overlay keeps keyboard footer hint on desktop")

	# ---- 虚拟按键布局：全部在 1280x720 内，且不遮挡 HUD / 战斗核心区
	var stick_rect := Rect2(STICK_CENTER - Vector2(91, 91), Vector2(182, 182))
	var ult_rect := Rect2(ULT_CENTER - Vector2(87, 87), Vector2(174, 174))
	var dialogue_rect := Rect2(1048, 132, 100, 44)
	var pause_rect := Rect2(1156, 132, 100, 44)
	var badge: Control = _game._hud.get_node("LevelBadge")
	var level_badge_rect := Rect2(badge.position, badge.size)
	var timer_box: Control = _game._hud.get_node("TimerBox")
	var timer_rect := Rect2(timer_box.position, timer_box.size)
	var toast_rect := Rect2(_game._toast_label.position, _game._toast_label.size)
	var kill_rect := Rect2(1086, 18, 172, 106)
	var loadout_rect := Rect2(_game._loadout_panel.position, _game._loadout_panel.size)
	var screen_rect := Rect2(0, 0, 1280, 720)
	for pair in [["stick", stick_rect], ["ult", ult_rect], ["dialogue", dialogue_rect], ["pause", pause_rect]]:
		var r: Rect2 = pair[1]
		_ok(screen_rect.encloses(r), "%s button inside 1280x720" % pair[0])
	for pair2 in [
		["stick", stick_rect, "loadout", loadout_rect],
		["ult", ult_rect, "loadout", loadout_rect],
		["stick", stick_rect, "level badge", level_badge_rect],
		["loadout", loadout_rect, "level badge", level_badge_rect],
		["loadout", loadout_rect, "toast", toast_rect],
		["dialogue", dialogue_rect, "kill", kill_rect],
		["pause", pause_rect, "kill", kill_rect],
		["dialogue", dialogue_rect, "toast", toast_rect],
		["pause", pause_rect, "toast", toast_rect],
		["dialogue", dialogue_rect, "timer", timer_rect],
		["pause", pause_rect, "timer", timer_rect],
		["ult", ult_rect, "stick", stick_rect],
	]:
		_ok(not (pair2[1] as Rect2).intersects(pair2[3]), "%s does not overlap %s" % [pair2[0], pair2[2]])

	if not _expect_touch:
		# 桌面端：触屏事件与按钮不产生任何作用，移动只来自键盘。
		_touch_event(0, STICK_CENTER + Vector2(60, 0), true)
		await process_frame
		_ok(Input.get_action_strength("move_right") < 0.01, "desktop ignores touch joystick")
		_touch_event(0, STICK_CENTER + Vector2(60, 0), false)
		_touch_event(1, ULT_CENTER, true)
		await process_frame
		_ok(_game.state == _game.State.RUNNING and _game._ultimate_charge < 1.0, "desktop ignores touch ult button")
		_touch_event(1, ULT_CENTER, false)
		_finish()
		return

	# ---- 摇杆：右推 → move_right 注入，角色实际右移
	var p0: Vector2 = _game.player.global_position
	_touch_event(0, STICK_CENTER + Vector2(60, 0), true)
	await process_frame
	var right_strength: float = Input.get_action_strength("move_right")
	_ok(right_strength > 0.5 and right_strength <= 1.0, "stick right injects move_right strength (%.2f)" % right_strength)
	_ok(Input.get_action_strength("move_left") < 0.01, "stick right does not press move_left")
	await create_timer(0.2).timeout
	_ok(_game.player.global_position.x > p0.x + 4.0, "player actually moves right via virtual stick (dx=%.1f)" % (_game.player.global_position.x - p0.x))

	# ---- 拖拽换向：上推 → move_forward
	_drag_event(0, STICK_CENTER + Vector2(0, -68))
	await process_frame
	_ok(Input.get_action_strength("move_forward") > 0.9, "drag up injects move_forward")
	_ok(Input.get_action_strength("move_right") < 0.01, "drag up releases move_right")
	# 死区内 → 全部松开
	_drag_event(0, STICK_CENTER + Vector2(4, 0))
	await process_frame
	_ok(Input.get_action_strength("move_forward") < 0.01 and Input.get_action_strength("move_right") < 0.01, "dead zone stops movement")

	# ---- 多点触控：摇杆按住 + 第二指按大招
	_drag_event(0, STICK_CENTER + Vector2(60, 0))
	await process_frame
	_game._ultimate_charge = _game.ULT_MAX
	_game._ult_cooldown_left = 0.0
	_touch_event(1, ULT_CENTER, true)
	await process_frame
	_ok(_game._ultimate_charge < 1.0 and _game._ult_cooldown_left > 0.0, "touch ult button casts ultimate when charged")
	_ok(Input.get_action_strength("move_right") > 0.5, "stick stays active while second finger casts ult")
	_ok(tc._ult_cooldown_left > 0.0 and not tc._ult_ready, "ult button shows cooldown after cast")
	_touch_event(1, ULT_CENTER, false)
	await process_frame
	_ok(Input.get_action_strength("move_right") > 0.5, "releasing ult finger keeps stick active")
	# 未蓄满时按大招不释放
	_game._ult_cooldown_left = 0.0
	_game._ultimate_charge = 30.0
	_touch_event(2, ULT_CENTER, true)
	await process_frame
	_ok(_game._ultimate_charge > 20.0 and _game._ult_cooldown_left <= 0.0, "touch ult button does nothing when not charged")
	_touch_event(2, ULT_CENTER, false)
	_touch_event(0, STICK_CENTER + Vector2(60, 0), false)
	await process_frame
	_ok(Input.get_action_strength("move_right") < 0.01, "releasing stick resets move axis")

	# ---- 心绪按钮 → 进入对话，触屏按钮接管
	_touch_event(3, DIALOGUE_CENTER, true)
	await process_frame
	_touch_event(3, DIALOGUE_CENTER, false)
	await process_frame
	_ok(_game.state == _game.State.DIALOGUE and _game._dialogue_overlay.visible, "touch 心绪 opens dialogue")
	_ok(not tc.visible, "touch controls hidden during dialogue")
	_ok(not _game._loadout_panel.visible, "loadout panel hidden during dialogue")
	_ok(_game._dialogue_touch_row.visible and _game._dialogue_touch_row.get_child_count() == 2, "dialogue shows two touch buttons")
	var d_next: Button = _game._dialogue_touch_row.get_child(1)
	var d_close: Button = _game._dialogue_touch_row.get_child(0)
	_ok(d_next.text == "继 续" and d_close.text == "合上心绪", "dialogue buttons labelled 继续 / 合上心绪")
	_ok(d_next.get_global_rect().size.y >= 40.0 and d_next.get_global_rect().size.x >= 120.0, "dialogue touch button hit area >= 120x40")
	var panel_rect: Rect2 = _game._dialogue_touch_row.get_global_rect()
	_ok(Rect2(168, 478, 944, 204).encloses(panel_rect), "dialogue buttons stay inside the dialogue panel")
	for i in range(3):
		d_next.pressed.emit()
		await process_frame
	_ok(_game.state == _game.State.RUNNING and not _game._dialogue_overlay.visible, "继续 advances dialogue and closes at the end")
	_ok(_game._loadout_panel.visible, "loadout panel restored after dialogue")
	await process_frame
	_ok(tc.visible, "touch controls restored after dialogue")

	# ---- 暂歇按钮 → 暂停，触控按钮隐藏
	_touch_event(4, PAUSE_CENTER, true)
	await process_frame
	_touch_event(4, PAUSE_CENTER, false)
	await process_frame
	_ok(_game.state == _game.State.PAUSED and _game._pause_overlay.visible, "touch 暂歇 pauses game")
	_ok(not tc.visible, "touch controls hidden during pause")
	_game._resume_game()
	await process_frame
	_await_two_frames()
	_ok(_game.state == _game.State.RUNNING and tc.visible, "resume restores touch controls")

	# ---- 隐藏时松开所有虚拟按键（防止暂停/切后台后移动键卡住）
	_touch_event(5, STICK_CENTER + Vector2(60, 0), true)
	await process_frame
	_ok(Input.get_action_strength("move_right") > 0.5, "stick pressed before hiding")
	tc.visible = false
	await process_frame
	_ok(Input.get_action_strength("move_right") < 0.01, "hiding touch controls releases held stick actions")
	tc.visible = true
	_touch_event(5, STICK_CENTER + Vector2(60, 0), false)
	_finish()


func _await_two_frames() -> void:
	await process_frame
	await process_frame
