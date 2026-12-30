extends SceneTree
## 无人值守整局模拟：60 FPS 固定步长 + 3 倍速，约 25 秒跑完 6 分钟流程。
## 用法（在项目根目录）：
##   HOME=/tmp/mingyue_test MINGYUE_SAVE_PATH=/tmp/mingyue_test/progress.cfg \
##     godot --headless --path . --fixed-fps 60 --script tests/sim_full_run.gd
## 必须使用独立的 HOME / MINGYUE_SAVE_PATH，避免覆盖自己的存档。
## 注意：不要用更高的 time_scale 跑这个模拟（弹道会穿透目标）。

var game
var frame := 0
var rng := RandomNumberGenerator.new()
var last_report := -999.0

func _initialize() -> void:
	call_deferred("_run")

func _set_move(dir: Vector2) -> void:
	for a in ["move_left", "move_right", "move_forward", "move_backward"]:
		Input.action_release(a)
	if dir.x < -0.1:
		Input.action_press("move_left")
	if dir.x > 0.1:
		Input.action_press("move_right")
	if dir.y < -0.1:
		Input.action_press("move_forward")
	if dir.y > 0.1:
		Input.action_press("move_backward")

func _choose() -> void:
	var choices: Array = game._active_choices
	if choices.is_empty():
		return
	# 简单但接近正常玩家的取舍：优先升满已有武器、尽早凑齐 4 把武器，再补被动；
	# 池子快空时才会大量出现调息。
	var weapons_owned: int = game.player.weapons.size()
	var pick: Dictionary = choices[0]
	var best_score: int = -1
	for c in choices:
		var kind: String = str(c.get("kind", ""))
		var is_new: bool = bool(c.get("is_new", false))
		var score: int = 0
		if kind == "rest":
			score = 1
		elif kind == "passive":
			score = 60 if is_new else 56
		elif kind == "weapon":
			score = (90 if weapons_owned < 4 else 40) if is_new else 100
		if score > best_score:
			best_score = score
			pick = c
	print("CHOOSE t=%.1f lvl=%d choice=%s/%s" % [game.elapsed, game.player.level, str(pick.get("kind", "")), str(pick.get("name", ""))])
	game._on_upgrade_chosen(pick)
	game._process(0.0)

func _run() -> void:
	rng.seed = 20261230
	# 这是固定路线的“自动风筝”机器人，不是智能 AI：换种子可能提前阵亡。
	# 对局内所有战斗与掉落随机现在都走 game.rng，固定种子即可逐帧复现；
	# 默认种子 1 可跑通整局，仍可通过 MINGYUE_SEED 覆盖来试其它随机路线。
	if OS.get_environment("MINGYUE_SEED").is_empty():
		OS.set_environment("MINGYUE_SEED", "1")
	print("SIM_SEED=" + OS.get_environment("MINGYUE_SEED"))
	Engine.time_scale = 3.0
	game = load("res://scenes/game/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var dir_idx := 0
	var dirs := [Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1)]
	_set_move(dirs[0])
	while frame < 9000:
		await process_frame
		frame += 1
		if game.state == game.State.RESULT:
			break
		if game.state == game.State.LEVEL_UP:
			_set_move(Vector2.ZERO)
			_choose()
			continue
		if game.state == game.State.RUNNING:
			# 不停步地绕圈风筝，避免被怪群从外圈合围。
			if frame % 55 == 0:
				dir_idx = (dir_idx + 1) % dirs.size()
				_set_move(dirs[dir_idx])
		if game.elapsed - last_report >= 10.0 or game.elapsed < last_report:
			last_report = game.elapsed
			print("T %.1f hp %.0f/%.0f lvl %d kills %d enemies %d proj %d pickups %d pools %d boss %s phase_hud=[%s]" % [game.elapsed, game.player.hp, game.player.max_hp(), game.player.level, game.kills, game.enemies.size(), game.projectiles.size(), game.pickups.size(), game.pools.size(), (str(game._boss.display_name) + ":" + str(int(game._boss.hp)) if game._boss != null else "-"), game._phase_label.text])
		if frame > 8000:
			print("TIMEOUT")
			break
	_set_move(Vector2.ZERO)
	var ok: bool = game.state == game.State.RESULT and bool(game._result_victory)
	print("RESULT state=%d victory=%s elapsed=%.2f kills=%d level=%d weapons=%s passives=%s" % [game.state, str(game._result_victory), game.elapsed, game.kills, game.player.level, str(game.player.weapons), str(game.player.passives)])
	if not ok:
		print("FAILED: full run did not reach the victory result within the simulation window")
	quit(0 if ok else 1)
