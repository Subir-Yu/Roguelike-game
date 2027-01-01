extends SceneTree
## 真实窗口视觉采集：在两张地图里各摆一组 AI 地图素材（土路/地板 + 可破坏物与石碑），
## 冻结对局逻辑后截图，核对实际渲染效果（无白块、贴图清晰、阴影/土路走向正确）。
## 运行：MINGYUE_STAGE=bamboo_night|iron_foundry MINGYUE_QA_OUT=<输出目录> \
##   Godot --path . --resolution 1280x720 --script tests/capture_map_art.gd
## 输出：<输出目录>/map_bamboo_night.png 或 map_iron_foundry.png（1280×720）。

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out_dir := OS.get_environment("MINGYUE_QA_OUT")
	if out_dir.is_empty():
		out_dir = "/tmp/mg_map_art"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var stage := OS.get_environment("MINGYUE_STAGE")
	if stage.is_empty():
		stage = "bamboo_night"
	OS.set_environment("MINGYUE_STAGE", stage)
	var save_path := out_dir.path_join("progress_%s.cfg" % stage)
	OS.set_environment("MINGYUE_SAVE_PATH", save_path)
	OS.set_environment("MINGYUE_SETTINGS_PATH", out_dir.path_join("settings_%s.cfg" % stage))
	var game = load("res://scenes/game/game.tscn").instantiate()
	root.add_child(game)
	for i in range(4):
		await process_frame
	# 清场并冻结对局逻辑，只留地图与布景用于截图。
	for e in game.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	game.enemies.clear()
	for pr in game.projectiles.duplicate():
		if is_instance_valid(pr):
			pr.queue_free()
	game.projectiles.clear()
	game._spawn_accum = -100000.0
	game.set_process(false)
	game.player.set_process(false)
	game._hud.visible = false
	game.player.global_position = Vector2(260.0, 120.0)

	if stage == "bamboo_night":
		var layout := [
			["rock", "cap_rock_a", Vector2(60, 190), 11],
			["crate", "cap_crate", Vector2(130, 178), 1],
			["barrel", "cap_barrel", Vector2(185, 180), 1],
			["rock", "cap_rock_b", Vector2(345, 190), 12],
			["barrel", "cap_barrel2", Vector2(400, 178), 21],
			["crate", "cap_crate2", Vector2(450, 178), 2],
			["stele", "cap_stele", Vector2(545, 185), 3],
		]
		for item in layout:
			var params := {"theme": "bamboo", "seed": int(item[3])}
			if str(item[0]) == "stele":
				params["tomb_name"] = "青竹古碑"
			game.register_obstacle(str(item[0]), Vector2(item[2]), params)
	elif stage == "iron_foundry":
		var layout2 := [
			["crate", "cap_crate", Vector2(110, 185), 1],
			["barrel", "cap_barrel", Vector2(170, 185), 20],
			["machine", "cap_machine", Vector2(270, 195), 3],
			["barrel", "cap_barrel2", Vector2(365, 185), 21],
			["crate", "cap_crate2", Vector2(420, 185), 2],
			["stele", "cap_stele", Vector2(515, 190), 3],
		]
		for item in layout2:
			var params2 := {"theme": "foundry", "seed": int(item[3])}
			if str(item[0]) == "stele":
				params2["tomb_name"] = "赤炉玄碑"
			game.register_obstacle(str(item[0]), Vector2(item[2]), params2)
	# 让相机/区块稳定下来。
	game.player.camera.reset_smoothing()
	await create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	var out_path: String = out_dir.path_join("map_%s.png" % stage)
	var err := img.save_png(out_path)
	print("MAP_CAPTURE %s err=%d size=%dx%d" % [out_path, err, img.get_width(), img.get_height()])
	quit(0 if err == OK else 1)
