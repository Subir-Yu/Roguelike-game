extends SceneTree
## 真实渲染窗口抓取赤炉机坊六种新怪的待机姿态，供人工核对像素美术与同屏效果。
## 运行：HOME=/tmp/mg_capture/home MINGYUE_SAVE_PATH=/tmp/mg_capture/progress.cfg \
##   Godot --path . --resolution 1280x720 --script tests/capture_foundry_roster.gd

const OUT := "res://tests/shots/foundry_roster.png"
const LAYOUT := [
	["patrol_bot", Vector2(-215.0, -145.0)],
	["saber_android", Vector2(-35.0, -145.0)],
	["arc_weaver", Vector2(155.0, -150.0)],
	["bulwark_frame", Vector2(-215.0, 105.0)],
	["magma_hound", Vector2(-35.0, 110.0)],
	["magma_crawler", Vector2(155.0, 105.0)],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	OS.set_environment("MINGYUE_STAGE", "iron_foundry")
	OS.set_environment("MINGYUE_CHARACTER", "swordsman")
	var isolated_save := ProjectSettings.globalize_path("user://qa/capture_foundry_roster.cfg")
	DirAccess.make_dir_recursive_absolute(isolated_save.get_base_dir())
	OS.set_environment("MINGYUE_SAVE_PATH", isolated_save)
	var game: Node = load("res://scenes/game/game.tscn").instantiate()
	root.add_child(game)
	for i in range(6):
		await process_frame
	for e in game.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	game.enemies.clear()
	game._boss = null
	game._spawn_accum = -100000.0
	game.elapsed = 0.0
	game._hud.visible = false
	game.player.set_process(false)
	await process_frame
	for entry in LAYOUT:
		var kind: String = str(entry[0])
		var e = game._spawn_enemy(kind, game.player.global_position + Vector2(entry[1]))
		e.set_process(false)
		e.sprite.speed_scale = 1.0
		e.sprite.play("idle")
	# 让每个 sprite 的 idle 动画推进到不同帧便于观察（同一怪的两帧都可用）。
	await create_timer(0.32).timeout
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path: String = ProjectSettings.globalize_path(OUT)
	var err := img.save_png(path)
	print("FOUNDRY_ROSTER_SHOT %s err=%d size=%dx%d enemies=%d" % [path, err, img.get_width(), img.get_height(), game.enemies.size()])
	quit(0 if err == OK else 1)
