extends SceneTree
## Boss 招式地面预警视觉采集（真实渲染窗口）：每个 Boss 展示两种代表性招式的红色预警区。
## 运行：Godot --path . --resolution 1280x720 --audio-driver Dummy --script tests/capture_boss_moves.gd

const OUT_DIR := "res://tests/shots"
const CASES: Array = [
	["bamboo_night", 0, "blood_rush"],
	["bamboo_night", 0, "shadow_dash"],
	["bamboo_night", 1, "curse_bloom"],
	["bamboo_night", 1, "blood_array"],
	["bamboo_night", 2, "cleave"],
	["bamboo_night", 2, "blood_moon_ring"],
	["iron_foundry", 0, "hammer_sweep"],
	["iron_foundry", 0, "molten_eruption"],
	["iron_foundry", 1, "thunder_strike"],
	["iron_foundry", 1, "thunder_field"],
	["iron_foundry", 2, "edict_dash"],
	["iron_foundry", 2, "golden_wheel"],
]

var _game: Node
var _anchor: Vector2 = Vector2.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("%s/%s.png" % [OUT_DIR, tag])
	var err := img.save_png(path)
	print("SHOT %s -> %s err=%d" % [tag, path, err])


func _clear_round() -> void:
	for e in _game.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	_game.enemies.clear()
	_game._bosses.clear()
	_game._boss = null
	for t in _game._telegraph_root.get_children():
		if is_instance_valid(t) and t.has_method("cancel"):
			t.cancel()
	for pr in _game.projectiles.duplicate():
		if is_instance_valid(pr):
			pr.queue_free()
	_game.projectiles.clear()
	_game._spawn_accum = -100000.0


func _find_move(conf: Dictionary, id: String) -> Dictionary:
	for mv in conf.get("moves", []):
		if str(mv.get("id", "")) == id:
			return mv
	return {}


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var isolated_save := ProjectSettings.globalize_path("user://qa/capture_boss_moves_progress.cfg")
	DirAccess.make_dir_recursive_absolute(isolated_save.get_base_dir())
	if FileAccess.file_exists(isolated_save):
		DirAccess.remove_absolute(isolated_save)
	OS.set_environment("MINGYUE_SAVE_PATH", isolated_save)
	_game = load("res://scenes/game/game.tscn").instantiate()
	root.add_child(_game)
	await process_frame
	await process_frame
	_anchor = _game.player.global_position
	_clear_round()
	_game.player.invuln = 99.0

	for c in CASES:
		_game.state = _game.State.RUNNING
		_clear_round()
		_game.elapsed = 0.0
		_game.player.global_position = _anchor
		_game.player.hp = _game.player.max_hp()
		_game.player.invuln = 99.0
		var stage_id: String = str(c[0])
		var sched: Array = GameData.stage_boss_schedule(stage_id)
		_game._spawn_boss(sched[int(c[1])])
		# 预警区截图不需要全屏登场演出遮挡画面。
		if _game._boss_intro != null:
			_game._boss_intro.stop()
		await process_frame
		var boss = _game._boss
		if boss == null:
			continue
		boss.position = _anchor + Vector2(190, -24)
		boss._move_cd = 999.0
		var mv: Dictionary = _find_move(GameData.ENEMIES[boss.kind], str(c[2]))
		if mv.is_empty():
			continue
		var dir: Vector2 = (_anchor - boss.global_position).normalized()
		boss._begin_boss_move(mv, dir)
		await create_timer(0.26).timeout
		await _save("telegraph_%s_%s" % [str(boss.kind), str(c[2])])
		boss._cancel_boss_move()

	print("CAPTURE_BOSS_MOVES_DONE")
	if FileAccess.file_exists(isolated_save):
		DirAccess.remove_absolute(isolated_save)
	quit(0)
