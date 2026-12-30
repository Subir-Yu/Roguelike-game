extends SceneTree
## 集成自测：加载真实游戏场景，验证音效触发、配乐分层、压低与大招/对话/ Boss 生命周期。
## 运行：Godot --headless --path . --script tests/test_audio_integration.gd

var _fails: int = 0
var _passes: int = 0
var _game: Node
var _ad: Node
var _isolated_save: String = ""


func _ok(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS  " + label)
	else:
		_fails += 1
		print("FAIL  " + label)


func _initialize() -> void:
	_run.call_deferred()


func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	_game._unhandled_input(ev)


func _clear_enemies() -> void:
	for e in _game.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	_game.enemies.clear()
	_game._boss = null
	_game._spawn_accum = -600.0


func _plays(id: String) -> int:
	return int(_ad.get_sfx_stats(id)["plays"])


func _run() -> void:
	# 本测试会调用 _finish_run 触发结算；把 MetaProgression 的写入重定向到隔离文件，
	# 避免覆盖玩家真实的 mingyue_progress.cfg。
	_isolated_save = ProjectSettings.globalize_path("user://qa/audio_integration_progress.cfg")
	DirAccess.make_dir_recursive_absolute(_isolated_save.get_base_dir())
	OS.set_environment("MINGYUE_SAVE_PATH", _isolated_save)

	_ad = root.get_node_or_null("AudioDirector")
	_ok(_ad != null, "AudioDirector autoload exists")
	if _ad == null:
		_finish()
		return

	var packed: PackedScene = load("res://scenes/game/game.tscn")
	_ok(packed != null, "game.tscn loads")
	if packed == null:
		_finish()
		return
	_game = packed.instantiate()
	root.add_child(_game)
	await process_frame
	await process_frame
	_ok(_game.state == _game.State.RUNNING, "game boots in RUNNING state")
	_clear_enemies()
	await process_frame
	await process_frame

	# ---------------------------------------------------------- 1. 配乐启动
	var waited := 0.0
	while not bool(_ad.get_debug_state()["music_started"]) and waited < 12.0:
		await create_timer(0.05).timeout
		waited += 0.05
	var dbg: Dictionary = _ad.get_debug_state()
	_ok(bool(dbg["music_started"]), "six-layer music starts (waited %.2fs)" % waited)
	_ok(str(dbg["music_context"]) == "run", "music context switches to run")
	_ad._tick_music(3.0)
	dbg = _ad.get_debug_state()
	var gains: Dictionary = dbg["gains"]
	for layer in ["pad", "pluck", "bass", "combat_drums", "boss_drums", "boss_lead"]:
		_ok(float(gains.get(layer, 1.0)) < 0.01, "run before boss: layer '%s' silent (SFX only)" % layer)

	# ---------------------------------------------------------- 2. 脚步音效
	var foot_before := _plays("footstep_a") + _plays("footstep_b")
	Input.action_press("move_right")
	await create_timer(0.85).timeout
	Input.action_release("move_right")
	await create_timer(0.1).timeout
	var foot_after := _plays("footstep_a") + _plays("footstep_b")
	_ok(foot_after > foot_before, "walking triggers footsteps (%d -> %d)" % [foot_before, foot_after])

	# ---------------------------------------------------------- 3. 武器攻击音效
	var slash_before := _plays("weapon_moon_slash")
	_game._spawn_enemy("bandit", _game.player.global_position + Vector2(70.0, 0.0))
	await create_timer(0.6).timeout
	var slash_after := _plays("weapon_moon_slash")
	_ok(slash_after > slash_before, "auto moon_slash attack triggers weapon sfx (%d -> %d)" % [slash_before, slash_after])
	await process_frame
	await process_frame
	_ok(bool(_ad.get_debug_state()["combat_active"]), "enemy present => music combat active")
	_ad._tick_music(3.0)
	gains = _ad.get_debug_state()["gains"]
	for layer in ["pad", "pluck", "bass", "combat_drums", "boss_drums", "boss_lead"]:
		_ok(float(gains.get(layer, 1.0)) < 0.01, "mob combat before boss: layer '%s' stays silent (SFX only)" % layer)

	# ---------------------------------------------------------- 4. 大招 + 压低
	_clear_enemies()
	await process_frame
	await process_frame
	_ok(not bool(_ad.get_debug_state()["combat_active"]), "enemies cleared => combat inactive again")
	var ult_before := _plays("ultimate_cast")
	_game._ultimate_charge = _game.ULT_MAX
	_key(KEY_SPACE)
	_ok(is_equal_approx(_game._ultimate_charge, 0.0), "Space casts 孤月斩 and consumes full charge")
	_ok(_plays("ultimate_cast") == ult_before + 1, "ultimate cast plays its dedicated sfx")
	_ok(float(_ad.get_debug_state()["duck_target_db"]) <= -5.99, "ultimate requests -6dB music duck")
	_ad._tick_duck(0.5)
	_ok(absf(float(_ad.get_music_duck_bus_db()) + 6.0) < 0.01, "music duck bus settles at -6dB (got %.2f)" % float(_ad.get_music_duck_bus_db()))
	_ad._tick_duck(2.0)
	_ok(absf(float(_ad.get_music_duck_bus_db())) < 0.01, "music bus recovers after ultimate duck expires")

	# ---------------------------------------------------------- 5. 对话 + 常驻压低
	_ok(_game._dialogue_overlay != null and not _game._dialogue_overlay.visible, "dialogue overlay starts hidden")
	var dlg_before := _plays("dialogue_open")
	_key(KEY_E)
	_ok(_game.state == _game.State.DIALOGUE, "E opens dialogue state")
	_ok(_game._dialogue_overlay.visible, "E shows dialogue overlay")
	_ok(_plays("dialogue_open") == dlg_before + 1, "opening dialogue plays its sfx")
	_ok(float(_ad.get_debug_state()["duck_target_db"]) <= -5.99, "dialogue requests -6dB music duck")
	_ad._tick_duck(0.5)
	_ok(absf(float(_ad.get_music_duck_bus_db()) + 6.0) < 0.01, "dialogue keeps music bus at -6dB")
	_key(KEY_E)
	_ok(_game._dialogue_index == 1, "E advances to second dialogue line")
	_key(KEY_E)
	_ok(_game._dialogue_index == 2, "E advances to third dialogue line")
	_ok(_game.state == _game.State.DIALOGUE and _game._dialogue_overlay.visible, "dialogue still open on last line")
	var close_before := _plays("dialogue_close")
	_key(KEY_E)
	_ok(_game.state == _game.State.RUNNING, "E on last line closes dialogue")
	_ok(not _game._dialogue_overlay.visible, "closing dialogue hides overlay")
	_ok(_plays("dialogue_close") == close_before + 1, "closing dialogue plays its sfx")
	_ok(float(_ad.get_debug_state()["duck_target_db"]) > -0.01, "closing dialogue releases duck request")
	_ad._tick_duck(0.5)
	_ok(absf(float(_ad.get_music_duck_bus_db())) < 0.01, "music bus returns to 0dB after dialogue")

	# ---------------------------------------------------------- 6. Boss：激昂层 + 狂暴 + 击杀
	var spawn_before := _plays("boss_spawn")
	_game._spawn_boss(GameData.BOSS_SCHEDULE[0])
	await process_frame
	await process_frame
	dbg = _ad.get_debug_state()
	_ok(_plays("boss_spawn") == spawn_before + 1, "boss spawn plays its sfx")
	_ok(bool(dbg["boss_active"]), "boss alive => boss music active")
	_ad._tick_music(3.0)
	gains = _ad.get_debug_state()["gains"]
	_ok(float(gains.get("boss_drums", 0.0)) > 0.99, "boss drums layer fades in")
	_ok(float(gains.get("boss_lead", 0.0)) > 0.99, "boss lead layer fades in")
	_ok(absf(float(gains.get("combat_drums", 0.0)) - 0.55) < 0.02, "combat drums make room for boss layer")
	_ok(float(gains.get("pad", 0.0)) > 0.84, "ambient pad stays under boss arrangement")

	var enrage_before := _plays("boss_enrage")
	_game.announce_boss_enrage()
	_ok(bool(_ad.get_debug_state()["boss_enraged"]), "enrage sets boss_enraged on director")
	_ok(_plays("boss_enrage") == enrage_before + 1, "enrage plays its sfx")
	_ad._tick_music(3.0)
	gains = _ad.get_debug_state()["gains"]
	_ok(float(gains.get("boss_drums", 0.0)) > 1.17, "enraged boss drums push to 1.18 gain")
	_ok(float(gains.get("boss_lead", 0.0)) > 1.14, "enraged boss lead pushes to 1.15 gain")

	var die_before := _plays("boss_die")
	var boss = _game._boss
	boss.take_damage(999999.0, false, false)
	await process_frame
	await process_frame
	dbg = _ad.get_debug_state()
	_ok(_plays("boss_die") > die_before, "boss death plays its sfx")
	_ok(not bool(dbg["boss_active"]), "boss death turns boss music off")
	_ok(not bool(dbg["boss_enraged"]), "boss death clears enrage")
	_ad._tick_music(3.0)
	gains = _ad.get_debug_state()["gains"]
	_ok(float(gains.get("boss_drums", 1.0)) < 0.01, "boss drums fade out after kill")
	_ok(float(gains.get("boss_lead", 1.0)) < 0.01, "boss lead fades out after kill")
	_ok(float(gains.get("combat_drums", 1.0)) < 0.01, "combat drums fade out with no enemies left")
	for layer in ["pad", "pluck", "bass"]:
		_ok(float(gains.get(layer, 1.0)) < 0.01, "after boss dies: ambient layer '%s' returns to silence" % layer)

	# ---------------------------------------------------------- 7. 结束本局
	_game._finish_run(false)
	await process_frame
	dbg = _ad.get_debug_state()
	_ok(str(dbg["music_context"]) == "menu", "finish run returns music to menu/result context")
	_ok(not bool(dbg["ducked"]), "finish run clears outstanding ducks")
	_ok(not bool(dbg["combat_active"]) and not bool(dbg["boss_active"]), "finish run clears combat/boss states")
	_ad._tick_music(3.0)
	gains = _ad.get_debug_state()["gains"]
	_ok(float(gains.get("combat_drums", 1.0)) < 0.01 and float(gains.get("boss_drums", 1.0)) < 0.01, "result screen keeps only ambient layers")
	_ok(float(gains.get("pad", 0.0)) > 0.99, "result screen ambient pad returns to full gain")

	_finish()


func _finish() -> void:
	if not _isolated_save.is_empty():
		OS.set_environment("MINGYUE_SAVE_PATH", "")
		if FileAccess.file_exists(_isolated_save):
			DirAccess.remove_absolute(_isolated_save)
	print("AUDIO_INTEGRATION_SUMMARY passes=%d failures=%d" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
