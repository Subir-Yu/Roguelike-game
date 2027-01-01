extends SceneTree
## 用真实渲染窗口抓取 HUD / 大招就绪 / 对话三个状态，供人工核对排版。
## 运行：Godot --path . --script tests/visual_capture.gd

const OUT_DIR := "res://tests/shots"


func _initialize() -> void:
	_run.call_deferred()


func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("%s/%s.png" % [OUT_DIR, tag])
	var err := img.save_png(path)
	print("SHOT %s -> %s err=%d" % [tag, path, err])


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var isolated_save := ProjectSettings.globalize_path("user://qa/visual_capture_progress.cfg")
	DirAccess.make_dir_recursive_absolute(isolated_save.get_base_dir())
	OS.set_environment("MINGYUE_SAVE_PATH", isolated_save)
	var game: Node = load("res://scenes/game/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	for e in game.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	game.enemies.clear()
	game._spawn_accum = -600.0

	# 代表性中期配置：检查顶部经验条/等级、左上两行兵器与心法、主角脚下血条。
	game.player.weapons = {
		"moon_slash": 5, "gourd_venom": 4, "thunder_seal": 3,
		"peach_boomerang": 3, "bamboo_swords": 2, "coin_darts": 1,
	}
	game.player.passives = {
		"keen_eye": 3, "breath": 3, "lucky_star": 5,
		"light_step": 2, "swift_blade": 2, "iron_robe": 1,
	}
	game.player.hp = game.player.max_hp() * 0.68
	game.player.stats_changed.emit()
	game._ultimate_charge = 62.0
	await create_timer(0.5).timeout
	await _save("game_hud")

	game._ultimate_charge = 100.0
	await create_timer(0.35).timeout
	await _save("game_ult_ready")

	# 成长三选一：布置成型中的流派，反复抽取直到出现“可合成”卡片，
	# 以真实卡片渲染路径核对独立卡图 + 兵器图标 + 长文案排版。
	game.player.weapons = {
		"moon_slash": 5, "gourd_venom": 4, "thunder_seal": 3,
		"peach_boomerang": 3, "bamboo_swords": 2,
	}
	game.player.passives = {
		"keen_eye": 3, "breath": 3, "lucky_star": 5, "light_step": 2, "swift_blade": 2,
	}
	game.player.hp = game.player.max_hp()
	game.player.stats_changed.emit()
	game.state = game.State.LEVEL_UP
	for i in range(200):
		game.rng.seed = 7000 + i
		game._populate_level_up()
		var has_evolution: bool = false
		for c in game._active_choices:
			if bool(c.get("is_evolution", false)):
				has_evolution = true
		if has_evolution:
			break
	await create_timer(0.35).timeout
	await _save("game_levelup_art")
	for c in game._active_choices:
		if bool(c.get("is_evolution", false)):
			game._on_upgrade_chosen(c)
			break
	if game.state == game.State.LEVEL_UP:
		game._on_upgrade_chosen(game._active_choices[0])
	await create_timer(0.2).timeout

	# 三位 Boss 的独立立绘（暂停 AI，仅展示帧与血条名牌）。
	for i in range(GameData.BOSS_SCHEDULE.size()):
		game.state = game.State.RUNNING
		for e in game.enemies.duplicate():
			if is_instance_valid(e):
				e.queue_free()
		game.enemies.clear()
		game._boss = null
		for pr in game.projectiles.duplicate():
			if is_instance_valid(pr):
				pr.queue_free()
		game.projectiles.clear()
		game._spawn_accum = -600.0
		game._spawn_boss(GameData.BOSS_SCHEDULE[i])
		# 这里的截图只展示 Boss 本体与血条，先关掉全屏登场演出。
		if game._boss_intro != null:
			game._boss_intro.stop()
		game._boss.position = game.player.global_position + Vector2(82, -20)
		game.state = game.State.PAUSED
		game._boss.sprite.play("cast")
		game._boss.sprite.frame = 1
		game._boss.sprite.stop()
		game._refresh_hud()
		await create_timer(0.3).timeout
		await _save("game_boss_%d" % i)
	game.state = game.State.RUNNING
	if is_instance_valid(game._boss):
		game._boss.queue_free()
	game._boss = null

	game._open_dialogue()
	await create_timer(0.35).timeout
	await _save("game_dialogue")

	game._close_dialogue()
	game._finish_run(false)
	await create_timer(0.3).timeout
	await _save("game_result")
	if FileAccess.file_exists(isolated_save):
		DirAccess.remove_absolute(isolated_save)
	print("VISUAL_CAPTURE_DONE")
	quit(0)
