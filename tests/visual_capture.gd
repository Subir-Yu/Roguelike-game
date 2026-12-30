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

	game._ultimate_charge = 62.0
	await create_timer(0.5).timeout
	await _save("game_hud")

	game._ultimate_charge = 100.0
	await create_timer(0.35).timeout
	await _save("game_ult_ready")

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
