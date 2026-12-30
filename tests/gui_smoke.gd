extends SceneTree
## 真实窗口 GUI 冒烟测试：设置面板、开始游戏、ESC / P 暂停、升级三选一、暂停重开、
## 失败 / 胜利结算、再战一场、返回山门、存档写入。
## 需要图形环境（不能加 --headless）。必须使用独立 HOME 与 MINGYUE_SAVE_PATH：
##   mkdir -p /tmp/mingyue_qa_home
##   HOME=/tmp/mingyue_qa_home MINGYUE_SAVE_PATH=/tmp/mingyue_qa_home/progress.cfg \
##     godot --path . --script tests/gui_smoke.gd
## 截图输出到 MINGYUE_QA_OUT；未设置时写到 user://qa/。

var game
var failures: Array[String] = []
var out_dir: String = ""
var settings_save: String = ""

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures.append(label)

func _capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join("%s.png" % name))
	print("CAPTURE ", name)

func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text.replace(" ", "") == text.replace(" ", "") and (node as Button).is_visible_in_tree():
		return node
	for ch in node.get_children():
		var r := _find_button(ch, text)
		if r != null:
			return r
	return null

func _click(c: Control) -> void:
	var pos: Vector2 = c.get_global_rect().get_center()
	await _move_mouse(pos)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(down)
	await process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	up.global_position = pos
	root.push_input(up)
	await process_frame
	await process_frame

func _move_mouse(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	root.push_input(mm)
	await process_frame

func _focused_card_index(game_ref) -> int:
	for i in range(game_ref._active_cards.size()):
		var card = game_ref._active_cards[i]
		if is_instance_valid(card) and card.has_focus():
			return i
	return -1

func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	root.push_input(ev)
	await process_frame
	var rel := InputEventKey.new()
	rel.physical_keycode = code
	rel.keycode = code
	rel.pressed = false
	root.push_input(rel)
	await process_frame
	await process_frame

func _watchdog() -> void:
	await create_timer(130.0).timeout
	print("WATCHDOG_TIMEOUT")
	quit(1)

func _run() -> void:
	var isolated_save := OS.get_environment("MINGYUE_SAVE_PATH")
	settings_save = OS.get_environment("MINGYUE_SETTINGS_PATH")
	var home_isolated: bool = OS.get_environment("HOME").begins_with("/tmp/") or not settings_save.is_empty()
	if isolated_save.is_empty() or not home_isolated:
		print("REFUSED: run this GUI smoke test with HOME=/tmp/<dir> or MINGYUE_SETTINGS_PATH=<isolated file>, plus MINGYUE_SAVE_PATH=<isolated file>, so it never touches your real saves/settings.")
		quit(2)
		return
	if settings_save.is_empty():
		settings_save = "user://mingyue_settings.cfg"
	var qa_out := OS.get_environment("MINGYUE_QA_OUT")
	out_dir = qa_out if not qa_out.is_empty() else ProjectSettings.globalize_path("user://qa")
	DirAccess.make_dir_recursive_absolute(out_dir)
	_watchdog()
	change_scene_to_file("res://scenes/menus/main_menu/main_menu.tscn")
	await process_frame
	await process_frame
	await create_timer(1.5).timeout
	var menu = current_scene
	_check(menu != null and menu.has_method("_open_settings"), "main menu loaded as current scene")

	# ---- 设置面板：真实点击打开 / 调节 / 自动保存 / 返回
	var opt := _find_button(menu, "江湖设置")
	_check(opt != null, "settings button exists")
	await _click(opt)
	await create_timer(0.3).timeout
	if menu._settings_overlay == null:
		# 新开 OS 窗口的第一次合成点击可能只用于激活窗口，再点一次。
		await _click(opt)
		await create_timer(0.3).timeout
	_check(menu._settings_overlay != null, "settings overlay opens from real click")
	var slider = menu._settings_values.get("master")
	_check(slider != null, "master slider exists")
	if slider == null:
		_finish()
		return
	slider.value = 42.0
	await process_frame
	var cfg := ConfigFile.new()
	_check(cfg.load(settings_save) == OK and int(cfg.get_value("settings", "master", -1)) == 42, "master volume change auto-saves to settings.cfg")
	await _capture("flow_settings")
	var back := _find_button(menu, "返回")
	await _click(back)
	await create_timer(0.2).timeout
	_check(menu._settings_overlay == null, "settings closes from real click")
	menu._settings["master"] = 85
	menu._apply_settings()
	menu._save_settings()

	# ---- 开始游戏
	var start := _find_button(menu, "踏入长夜》")
	_check(start != null, "start button exists")
	await _click(start)
	await create_timer(1.7).timeout
	game = current_scene
	_check(game != null and game.has_method("_finish_run"), "start button transitions to game scene")
	if game == null or not game.has_method("_finish_run"):
		_finish()
		return
	await create_timer(2.2).timeout
	_check(game.state == game.State.RUNNING and game.elapsed > 0.5, "game starts running (elapsed=%.2f)" % game.elapsed)

	# ---- ESC 暂停 / 恢复
	await _key(KEY_ESCAPE)
	_check(game.state == game.State.PAUSED and game._pause_overlay.visible, "ESC pauses game")
	await create_timer(0.25).timeout
	await _capture("flow_pause")
	await _key(KEY_ESCAPE)
	_check(game.state == game.State.RUNNING and not game._pause_overlay.visible, "ESC resumes game")
	# ---- P 暂停 / 恢复
	await _key(KEY_P)
	_check(game.state == game.State.PAUSED, "P pauses game (pause_game action)")
	await _key(KEY_P)
	_check(game.state == game.State.RUNNING, "P resumes game")

	# ---- 升级三选一：真实点击第二张卡并检查角色属性确实变化
	game.player.add_xp(game.player.xp_to_next + 1.0)
	await process_frame
	await create_timer(0.25).timeout
	_check(game.state == game.State.LEVEL_UP and game._active_cards.size() >= 2, "level-up opens with %d cards" % game._active_cards.size())
	await _capture("flow_levelup")
	if game._active_cards.size() >= 2:
		var card = game._active_cards[1]
		var picked: Dictionary = game._active_choices[1]
		var sig_before: String = str(game.player.weapons) + str(game.player.passives) + "hp=%.1f/%.1f,xp=%.1f" % [game.player.hp, game.player.max_hp(), game.player.xp]
		await _click(card)
		await create_timer(0.25).timeout
		var sig_after: String = str(game.player.weapons) + str(game.player.passives) + "hp=%.1f/%.1f,xp=%.1f" % [game.player.hp, game.player.max_hp(), game.player.xp]
		print("PICKED card 2: %s/%s ; state after click=%d" % [str(picked.get("kind", "")), str(picked.get("name", "")), game.state])
		_check(sig_after != sig_before and game.state == game.State.RUNNING, "real mouse click on level-up card applied: %s" % str(picked.get("name", "")))

	# ---- 第二次升级：W/S 切换卡片焦点，Enter 确认当前高亮卡
	await _move_mouse(Vector2(8, 8))
	game._queued_level_ups = 0
	game.player.xp = 0.0
	game.player.add_xp(game.player.xp_to_next + 1.0)
	await process_frame
	await create_timer(0.25).timeout
	_check(game.state == game.State.LEVEL_UP and game._active_cards.size() >= 2, "second level-up opens for W/S keyboard test")
	var focus0: int = _focused_card_index(game)
	await _key(KEY_S)
	var focus_s: int = _focused_card_index(game)
	_check(focus0 == 0 and focus_s == 1, "S moves upgrade card focus down (%d -> %d)" % [focus0, focus_s])
	await _key(KEY_W)
	var focus_w: int = _focused_card_index(game)
	_check(focus_w == 0, "W moves upgrade card focus up (%d -> %d)" % [focus_s, focus_w])
	if focus_w == 0 and game._active_cards.size() >= 2:
		await _key(KEY_S)
		var picked_kb: Dictionary = game._active_choices[1]
		var sig_before_kb: String = str(game.player.weapons) + str(game.player.passives) + "hp=%.1f/%.1f,xp=%.1f" % [game.player.hp, game.player.max_hp(), game.player.xp]
		await _key(KEY_ENTER)
		await create_timer(0.25).timeout
		var sig_after_kb: String = str(game.player.weapons) + str(game.player.passives) + "hp=%.1f/%.1f,xp=%.1f" % [game.player.hp, game.player.max_hp(), game.player.xp]
		print("PICKED keyboard card 2: %s/%s ; state after Enter=%d" % [str(picked_kb.get("kind", "")), str(picked_kb.get("name", "")), game.state])
		_check(sig_after_kb != sig_before_kb and game.state == game.State.RUNNING, "W/S selection + Enter applied card 2: %s" % str(picked_kb.get("name", "")))

	# ---- 暂停菜单 → 重新开始
	await _key(KEY_ESCAPE)
	await create_timer(0.2).timeout
	var restart := _find_button(game, "重新开始")
	_check(restart != null, "pause restart button exists")
	await _click(restart)
	await create_timer(0.7).timeout
	game = current_scene
	_check(game != null and game.has_method("_finish_run") and game.state == game.State.RUNNING and game.elapsed < 2.0, "restart reloads a fresh run from pause menu")

	# ---- 失败结算 + 存档
	await create_timer(1.2).timeout
	game.elapsed = 73.0
	game.kills = 57
	game.player.level = 4
	game._finish_run(false)
	await create_timer(0.3).timeout
	_check(game.state == game.State.RESULT and game._result_overlay.visible and game._result_title.text == "魂归长夜", "defeat result overlay shown")
	await _capture("flow_result_defeat")
	var prog := ConfigFile.new()
	_check(prog.load(isolated_save) == OK, "meta progress file saved")
	print("SAVED total_runs=%s embers=%s best_time=%s best_kills=%s" % [str(prog.get_value("progress", "total_runs", -1)), str(prog.get_value("progress", "embers", -1)), str(prog.get_value("progress", "best_time", -1)), str(prog.get_value("progress", "best_kills", -1))])

	# ---- 再战一场
	var again := _find_button(game, "再战一场")
	_check(again != null, "result primary button exists")
	await _click(again)
	await create_timer(0.8).timeout
	game = current_scene
	_check(game != null and game.has_method("_finish_run") and game.state == game.State.RUNNING and game.elapsed < 1.0, "play-again button reloads fresh run")
	await create_timer(1.0).timeout

	# ---- 胜利结算
	game.elapsed = 360.0
	game.kills = 912
	game.player.level = 38
	game.player.hp = 63.0
	game._finish_run(true)
	await create_timer(0.3).timeout
	_check(game._result_overlay.visible and game._result_title.text == "天明 • 凯旋", "victory result overlay shown")
	await _capture("flow_result_victory")

	# ---- 返回山门
	var home := _find_button(game, "返回山门")
	_check(home != null, "result return-to-menu button exists")
	await _click(home)
	await create_timer(1.3).timeout
	menu = current_scene
	_check(menu != null and menu.has_method("_open_settings"), "return button transitions back to main menu")
	if menu != null and menu.has_method("_open_settings"):
		await _capture("flow_menu_after")
	_check(prog.load(isolated_save) == OK and int(prog.get_value("progress", "total_runs", -1)) == 2 and int(prog.get_value("progress", "victories", -1)) == 1, "run results recorded (runs=2, victories=1)")
	_finish()

func _finish() -> void:
	print("FLOW_FAILURES=%d" % failures.size())
	if failures.size() > 0:
		print("FAILED: " + " | ".join(failures))
	print("QA_OUT=" + out_dir)
	# 给 queue_free 的升级卡与场景节点留出释放帧，避免退出瞬间误报 ObjectDB 泄漏。
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)
