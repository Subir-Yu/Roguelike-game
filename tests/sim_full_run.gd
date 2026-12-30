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
var _choosing: bool = false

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
	# 接近正常玩家的取舍：见“神兵合成”必拿；前期先集中培养 2 把主兵器，
	# 血量与催化剂到位后再补新兵器，最后补心法。池子快空时才会出现调息。
	var weapons_owned: int = game.player.weapons.size()
	var pick: Dictionary = choices[0]
	var best_score: int = -1
	for c in choices:
		var kind: String = str(c.get("kind", ""))
		var is_new: bool = bool(c.get("is_new", false))
		var cid: String = str(c.get("id", ""))
		var score: int = 0
		var hp_ratio: float = game.player.hp / maxf(1.0, game.player.max_hp())
		if bool(c.get("is_evolution", false)):
			score = 220
		elif kind == "rest":
			score = 150 if hp_ratio < 0.45 else 1
		elif kind == "passive":
			score = 54
			var cat_state: Dictionary = _catalyst_state(cid)
			if bool(cat_state.get("owned", false)) and int(cat_state.get("have", 0)) < int(cat_state.get("need", 3)):
				score = 164 if bool(cat_state.get("maxed", false)) else 112
			if hp_ratio < 0.5 and cid in ["qi_blood", "breath", "iron_robe", "light_step"]:
				score += 26
		elif kind == "weapon":
			if is_new:
				score = 108 if weapons_owned < 2 else (74 if weapons_owned < 4 else (48 if weapons_owned < int(GameData.MAX_WEAPONS) else -1))
			else:
				score = 118
				var pid: String = str(GameData.WEAPONS[cid].get("evolve_passive", ""))
				if pid != "" and int(game.player.weapons.get(cid, 0)) >= 3 and int(game.player.passives.get(pid, 0)) < int(GameData.WEAPONS[cid].get("evolve_passive_level", 3)):
					score = 92
				if score < 0:
					continue
		if score > best_score:
			best_score = score
			pick = c
	print("CHOOSE t=%.1f lvl=%d choice=%s/%s" % [game.elapsed, game.player.level, str(pick.get("kind", "")), str(pick.get("name", ""))])
	game._on_upgrade_chosen(pick)
	game._process(0.0)


func _catalyst_state(pid: String) -> Dictionary:
	var have: int = int(game.player.passives.get(pid, 0))
	var any_owned: bool = false
	var any_maxed: bool = false
	var need: int = 3
	for base_id in game.player.weapons.keys():
		var w: Dictionary = GameData.WEAPONS.get(base_id, {})
		var evo_id: String = str(w.get("evolves_to", ""))
		if evo_id == "" or game.player.weapons.has(evo_id):
			continue
		if str(w.get("evolve_passive", "")) != pid:
			continue
		any_owned = true
		need = int(w.get("evolve_passive_level", 3))
		if int(game.player.weapons.get(base_id, 0)) >= int(w.get("max_level", 5)):
			any_maxed = true
	return {"owned": any_owned, "maxed": any_maxed, "have": have, "need": need}


func _total_xp(level: int, remainder: float) -> float:
	var total: float = remainder
	for l in range(1, level):
		total += 8.0 + 2.0 * float(l) + float(l * l) + 0.015 * pow(float(l), 3) + 0.008 * pow(float(l), 4)
	return total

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
			# 不停步地绕圈风筝，并被太近的怪推着走，模拟普通玩家边跑边回头清怪。
			if frame % 55 == 0:
				dir_idx = (dir_idx + 1) % dirs.size()
			var move_dir: Vector2 = dirs[dir_idx]
			var ppos: Vector2 = game.player.global_position
			var danger: Vector2 = Vector2.ZERO
			for e in game.enemies:
				if not is_instance_valid(e) or not e.alive:
					continue
				var away: Vector2 = ppos - e.global_position
				var d: float = away.length()
				if d < 150.0 and d > 0.5:
					danger += away / d * (1.0 - d / 150.0)
			if danger.length() > 0.35:
				move_dir = (move_dir * 0.55 + danger.normalized() * 1.6).normalized()
			_set_move(move_dir)
		if game.elapsed - last_report >= 10.0 or game.elapsed < last_report:
			last_report = game.elapsed
			print("T %.1f hp %.0f/%.0f lvl %d xp_total %.0f kills %d enemies %d proj %d pickups %d pools %d boss %s phase_hud=[%s]" % [game.elapsed, game.player.hp, game.player.max_hp(), game.player.level, _total_xp(game.player.level, game.player.xp), game.kills, game.enemies.size(), game.projectiles.size(), game.pickups.size(), game.pools.size(), (str(game._boss.display_name) + ":" + str(int(game._boss.hp)) if game._boss != null else "-"), game._phase_label.text])
		if frame > 8000:
			print("TIMEOUT")
			break
	_set_move(Vector2.ZERO)
	var ok: bool = game.state == game.State.RESULT and bool(game._result_victory)
	print("RESULT state=%d victory=%s elapsed=%.2f kills=%d level=%d weapons=%s passives=%s" % [game.state, str(game._result_victory), game.elapsed, game.kills, game.player.level, str(game.player.weapons), str(game.player.passives)])
	if not ok:
		print("FAILED: full run did not reach the victory result within the simulation window")
	quit(0 if ok else 1)
