extends SceneTree
## 展示截图采集：早期战斗、升级三选一、Boss 战（脚本布置场景，供 README 使用）。
## 需要图形环境（不能加 --headless）。用法（在项目根目录）：
##   mkdir -p /tmp/mingyue_qa_home
##   HOME=/tmp/mingyue_qa_home MINGYUE_SAVE_PATH=/tmp/mingyue_qa_home/progress.cfg \
##     MINGYUE_QA_OUT="$PWD/docs/screenshots" godot --path . --resolution 1280x720 \
##     --script tests/capture_showcase.gd

var out_dir: String = ""

func _initialize() -> void:
	call_deferred("_run")

func _capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join("%s.png" % name))
	print("CAPTURE ", name)

func _run() -> void:
	var qa_out := OS.get_environment("MINGYUE_QA_OUT")
	out_dir = qa_out if not qa_out.is_empty() else ProjectSettings.globalize_path("user://qa")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var game = load("res://scenes/game/game.tscn").instantiate()
	root.add_child(game)
	await create_timer(4.5).timeout
	await _capture("gameplay")
	print("EARLY state=", game.state, " enemies=", game.enemies.size(), " kills=", game.kills, " projectiles=", game.projectiles.size(), " pickups=", game.pickups.size(), " hp=", game.player.hp)
	game.player.add_xp(game.player.xp_to_next - game.player.xp + 1.0)
	await create_timer(0.5).timeout
	print("LEVELUP state=", game.state, " choices=", game._active_choices.size())
	await _capture("levelup")
	if game.state == game.State.LEVEL_UP and game._active_choices.size() > 0:
		game._on_upgrade_chosen(game._active_choices[0])
	await create_timer(0.8).timeout
	# 用终局 Boss（血衣宗主）展示全屏登场演出：顶部「最终决战」+ 大字 + 底部半身立绘。
	game.boss_index = GameData.BOSS_SCHEDULE.size()
	game._spawn_boss(GameData.BOSS_SCHEDULE[GameData.BOSS_SCHEDULE.size() - 1])
	await create_timer(0.6).timeout
	game._boss.position = game.player.global_position + Vector2(115, -88)
	await create_timer(0.9).timeout
	await _capture("boss")
	print("BOSS state=", game.state, " boss_hp=", game._boss.hp if game._boss != null else -1.0, " enemies=", game.enemies.size(), " kills=", game.kills, " hp=", game.player.hp)
	await create_timer(2.5).timeout
	print("SHOWCASE_OK")
	quit(0)
