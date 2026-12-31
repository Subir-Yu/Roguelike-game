extends SceneTree
## Boss 招式与地面预警自测：验证六位 Boss 的数据驱动招式、预警几何与实际伤害判定一致，
## 先出预警后结算、可走位躲避、暂停时冻结，以及处决技的门槛与取消。
## 运行：Godot --headless --path . --script tests/test_boss_telegraph.gd

const BOSS_KINDS: Array = ["boss_guardian", "boss_elder", "boss_lord", "boss_furnace", "boss_core", "boss_overseer"]

var _passes: int = 0
var _fails: int = 0
var _game: Node
var _anchor: Vector2 = Vector2.ZERO


func _ok(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS  " + label)
	else:
		_fails += 1
		print("FAIL  " + label)


func _initialize() -> void:
	_run.call_deferred()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _clear_enemies() -> void:
	for e in _game.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	_game.enemies.clear()
	if "_bosses" in _game:
		_game._bosses.clear()
	_game._boss = null
	_game._spawn_accum = -100000.0
	_game.elapsed = 0.0


func _make_boss(kind: String) -> Node:
	var conf: Dictionary = GameData.ENEMIES[kind]
	var e = load("res://scripts/game/enemy.gd").new()
	_game._entity_root.add_child(e)
	e.setup(_game, kind, 1.0, 1.0, conf)
	e._move_cd = 999.0
	_game.enemies.append(e)
	_game._boss = e
	return e


func _drop_boss(e: Node) -> void:
	_game.enemies.erase(e)
	if _game._boss == e:
		_game._boss = null
	if is_instance_valid(e):
		e.queue_free()
	await process_frame


func _find_move(conf: Dictionary, id: String) -> Dictionary:
	for m in conf.get("moves", []):
		if str(m.get("id", "")) == id:
			return m
	return {}


func _reset_player() -> void:
	_game.player.hp = _game.player.max_hp()
	_game.player.invuln = 0.0
	_game.player.alive = true


func _open_dir(span: float) -> Vector2:
	# 选一条出生点附近没有实体障碍的方向，避免冲锋测试被场景物挡住而误判。
	for ang in [0.0, PI, PI / 2.0, -PI / 2.0, PI / 4.0, -PI / 4.0, 3.0 * PI / 4.0, -3.0 * PI / 4.0]:
		var dir: Vector2 = Vector2.RIGHT.rotated(ang)
		var clear: bool = true
		for ob in _game.obstacles:
			if not is_instance_valid(ob):
				continue
			var off: Vector2 = ob.global_position - _anchor
			if off.length() < span + 80.0 and absf(off.cross(dir)) < 90.0 and off.dot(dir) > -60.0:
				clear = false
				break
		if clear:
			return dir
	return Vector2.RIGHT


func _telegraph_matches(boss: Node, mv: Dictionary) -> bool:
	var wt: float = maxf(0.05, float(mv.get("windup", 0.7)))
	if boss._enraged:
		wt *= 0.86
	var mtype: String = str(mv.get("type", "circle"))
	var target: Vector2 = _game.player.global_position
	var t: Telegraph = boss._move_telegraph
	match mtype:
		"dash":
			return t != null and t.shape == "line" \
				and t.center.distance_to(boss.global_position) < 0.01 \
				and absf(t.length - float(mv.get("length", 300.0))) < 0.01 \
				and absf(t.width - float(mv.get("width", 78.0))) < 0.01 \
				and absf(t.duration - wt) < 0.001
		"cone":
			return t != null and t.shape == "cone" \
				and t.center.distance_to(boss.global_position) < 0.01 \
				and absf(t.half_angle - deg_to_rad(float(mv.get("half_angle", 55.0)))) < 0.001 \
				and absf(t.length - float(mv.get("length", 160.0))) < 0.01 \
				and absf(t.duration - wt) < 0.001
		"circle":
			return t != null and t.shape == "circle" \
				and t.center.distance_to(target) < 0.01 \
				and absf(t.radius - float(mv.get("radius", 90.0))) < 0.01 \
				and absf(t.duration - wt) < 0.001
		"self_aoe":
			return t != null and t.shape == "circle" \
				and t.center.distance_to(boss.global_position) < 0.01 \
				and absf(t.radius - float(mv.get("radius", 150.0))) < 0.01 \
				and absf(t.duration - wt) < 0.001
		"zones":
			var zones: Array = mv.get("zones", [])
			if boss._move_telegraph != null or boss._move_strikes.size() != zones.size():
				return false
			for i in range(zones.size()):
				var z: Dictionary = zones[i]
				var s = boss._move_strikes[i]
				if not is_instance_valid(s) or s.shape != "circle":
					return false
				if s.center.distance_to(target + (z.get("offset", Vector2.ZERO) as Vector2)) > 0.01:
					return false
				if absf(s.radius - float(z.get("radius", 80.0))) > 0.01:
					return false
				if absf(s.duration - (wt + float(z.get("delay", 0.6)))) > 0.001:
					return false
			return true
		"ring_shot":
			return t != null and t.shape == "circle" \
				and t.center.distance_to(boss.global_position) < 0.01 \
				and absf(t.radius - float(mv.get("warn_radius", 58.0))) < 0.01 \
				and absf(t.duration - wt) < 0.001
		_:
			return t != null and t.shape == "circle" \
				and t.center.distance_to(boss.global_position) < 0.01 \
				and absf(t.radius - float(mv.get("warn_radius", 54.0))) < 0.01 \
				and absf(t.duration - wt) < 0.001


func _run() -> void:
	var packed: PackedScene = load("res://scenes/game/game.tscn")
	_game = packed.instantiate()
	root.add_child(_game)
	await process_frame
	await process_frame
	_ok(_game.state == _game.State.RUNNING, "game boots in RUNNING state")
	_game.rng.seed = 20261231
	_clear_enemies()
	await process_frame
	var p = _game.player
	_anchor = p.global_position

	# ================================================== 1. 数据：六位 Boss 与血量
	_ok(is_equal_approx(float(GameData.BOSS_SCHEDULE[0]["hp"]), 2400.0)
		and is_equal_approx(float(GameData.BOSS_SCHEDULE[1]["hp"]), 10000.0)
		and is_equal_approx(float(GameData.BOSS_SCHEDULE[2]["hp"]), 42000.0),
		"竹林三位 Boss 血量按 30 分钟长局调整为 2400 / 10000 / 42000")
	_ok(is_equal_approx(float(GameData.BOSS_SCHEDULE_FOUNDRY[0]["hp"]), 2400.0)
		and is_equal_approx(float(GameData.BOSS_SCHEDULE_FOUNDRY[1]["hp"]), 10000.0)
		and is_equal_approx(float(GameData.BOSS_SCHEDULE_FOUNDRY[2]["hp"]), 42000.0),
		"机坊三位 Boss 血量与竹林对齐（2400 / 10000 / 42000）")
	_ok(is_equal_approx(float(GameData.BOSS_SCHEDULE[0]["time"]), 420.0)
		and is_equal_approx(float(GameData.BOSS_SCHEDULE[1]["time"]), 960.0)
		and is_equal_approx(float(GameData.BOSS_SCHEDULE[2]["time"]), GameData.FINAL_BOSS_TIME),
		"竹林 Boss 排期为 07:00 / 16:00 / 27:00")
	var hp_match: bool = true
	for kind in BOSS_KINDS:
		var c: Dictionary = GameData.ENEMIES.get(kind, {})
		if c.is_empty() or c.has("pattern") or c.has("cast_anims") or int((c.get("moves", []) as Array).size()) < 5:
			hp_match = false
	_ok(hp_match, "六位 Boss 均改为数据驱动招式（≥5 招，移除旧 pattern / cast_anims）")

	# ================================================== 2. 每招的预警几何
	for kind in BOSS_KINDS:
		var conf: Dictionary = GameData.ENEMIES[kind]
		var boss = _make_boss(kind)
		p.global_position = _anchor
		_reset_player()
		boss.global_position = _anchor + Vector2(0, 210)
		var all_ok: bool = true
		for mv in conf["moves"]:
			boss._casting = false
			boss._dash_timer = 0.0
			boss._move_telegraph = null
			boss._move_strikes.clear()
			var dir: Vector2 = (p.global_position - boss.global_position).normalized()
			boss._begin_boss_move(mv, dir)
			var wt: float = maxf(0.05, float(mv.get("windup", 0.7)))
			if not boss._casting or absf(boss._cast_timer - wt) > 0.001 or not _telegraph_matches(boss, mv):
				all_ok = false
				print("  telegraph mismatch: %s/%s(%s)" % [kind, str(mv.get("id", "?")), str(mv.get("type", "?"))])
			boss._cancel_boss_move()
			if boss._casting or boss._move_telegraph != null or not boss._move_strikes.is_empty():
				all_ok = false
		_ok(all_ok, "%s 的 %d 招均按招式数据生成同几何预警（圆/扇形/直线/连锁/弹幕提示）" % [kind, (conf["moves"] as Array).size()])

		# 处决技门槛：半血前不进入候选，半血后才会出现
		var exec_ids: Array = []
		for mv2 in conf["moves"]:
			if bool(mv2.get("execution_only", false)):
				exec_ids.append(str(mv2.get("id", "")))
		boss.hp = boss.max_hp
		var early_exec: bool = false
		for i in range(120):
			var pick: Dictionary = boss._pick_boss_move(200.0)
			if exec_ids.has(str(pick.get("id", ""))):
				early_exec = true
		var gate_ok: bool = not early_exec
		if not exec_ids.is_empty():
			boss.hp = boss.max_hp * 0.4
			var late_exec: bool = false
			for i in range(200):
				var pick2: Dictionary = boss._pick_boss_move(200.0)
				if exec_ids.has(str(pick2.get("id", ""))):
					late_exec = true
			gate_ok = gate_ok and late_exec
		var far_pick: Dictionary = boss._pick_boss_move(100000.0)
		_ok(gate_ok and far_pick.is_empty(), "%s 处决技仅半血后进入候选（%d 个处决技），超远距离无招可放" % [kind, exec_ids.size()])
		await process_frame
		await process_frame
		await _drop_boss(boss)

	# ================================================== 3. 圆形 AOE：先预警后伤害，可走位躲开
	_clear_enemies()
	await process_frame
	p.global_position = _anchor
	_reset_player()
	var hp0: float = p.hp
	var tg: Telegraph = _game.spawn_boss_aoe(_anchor + Vector2(40, 0), 80.0, 0.32, 8.0)
	_ok(tg != null and tg.shape == "circle" and is_equal_approx(tg.radius, 80.0), "spawn_boss_aoe 生成 80 半径圆形预警")
	await _wait(0.15)
	_ok(is_equal_approx(p.hp, hp0), "预警期间（0.15s < 0.32s）尚未结算伤害")
	await _wait(0.32)
	_ok(p.hp < hp0 - 0.001, "预警到时后范围伤害才结算（%.1f → %.1f）" % [hp0, p.hp])
	await process_frame
	await process_frame
	_ok(not is_instance_valid(tg), "预警到期后自动释放")

	_reset_player()
	hp0 = p.hp
	_game.spawn_boss_aoe(_anchor + Vector2(160, 0), 60.0, 0.25, 8.0)
	await _wait(0.45)
	_ok(is_equal_approx(p.hp, hp0), "站在预警圈外不受伤害（160 > 60 + 4）")

	# 暂停 / 升级选牌时预警冻结
	_reset_player()
	hp0 = p.hp
	_game.state = _game.State.LEVEL_UP
	var frozen: Telegraph = _game.spawn_boss_aoe(_anchor, 80.0, 0.22, 8.0)
	await _wait(0.45)
	_ok(is_equal_approx(p.hp, hp0) and frozen.elapsed < 0.02, "LEVEL_UP 状态下预警计时冻结、不结算伤害")
	_game.state = _game.State.RUNNING
	await _wait(0.45)
	_ok(p.hp < hp0 - 0.001, "恢复 RUNNING 后预警继续计时并结算")

	# ================================================== 4. 近身 self_aoe（Boss 旋风斩）
	_clear_enemies()
	await process_frame
	p.global_position = _anchor
	_reset_player()
	var guardian = _make_boss("boss_guardian")
	guardian.global_position = _anchor + Vector2(70, 0)
	var whirl: Dictionary = _find_move(guardian.cfg, "whirl_blades")
	guardian._begin_boss_move(whirl, Vector2.LEFT)
	hp0 = p.hp
	await _wait(0.2)
	_ok(p.hp >= hp0 - 0.001, "旋风斩前摇 0.9s 内站在红圈里暂时不受伤")
	await _wait(0.95)
	_ok(p.hp < hp0 - 0.001, "旋风斩前摇结束后命中圈内玩家（%.1f → %.1f）" % [hp0, p.hp])
	guardian._cancel_boss_move()
	guardian._move_cd = 999.0
	_reset_player()
	hp0 = p.hp
	guardian.global_position = _anchor + Vector2(230, 0)
	guardian._begin_boss_move(whirl, Vector2.LEFT)
	await _wait(1.15)
	_ok(is_equal_approx(p.hp, hp0), "旋风斩范围外（230 > 150 + 4）可躲过")

	# ================================================== 5. 扇形斩（lord cleave）真实命中
	await _drop_boss(guardian)
	_clear_enemies()
	await process_frame
	var lord = _make_boss("boss_lord")
	var dir_open: Vector2 = _open_dir(260.0)
	p.global_position = _anchor
	_reset_player()
	lord.global_position = _anchor - dir_open * 120.0
	var cleave: Dictionary = _find_move(lord.cfg, "cleave")
	lord._begin_boss_move(cleave, dir_open)
	hp0 = p.hp
	await _wait(0.2)
	_ok(is_equal_approx(p.hp, hp0), "扇形斩前摇期间玩家不受伤")
	await _wait(0.75)
	_ok(p.hp < hp0 - 0.001, "扇形斩前摇结束命中刀锋范围内的玩家（%.1f → %.1f）" % [hp0, p.hp])
	lord._cancel_boss_move()
	_reset_player()
	p.global_position = _anchor + dir_open * 100.0
	_ok(lord._player_in_cone(_anchor, dir_open, deg_to_rad(68.0), 195.0), "扇形判定：正前方近距离命中")
	p.global_position = _anchor - dir_open * 100.0
	_ok(not lord._player_in_cone(_anchor, dir_open, deg_to_rad(68.0), 195.0), "扇形判定：背后不命中")
	p.global_position = _anchor + dir_open.orthogonal() * 100.0
	_ok(not lord._player_in_cone(_anchor, dir_open, deg_to_rad(68.0), 195.0), "扇形判定：正侧面超出半角不命中")
	await _drop_boss(lord)

	# ================================================== 6. 冲锋：边长预警 = 实际冲刺距离，可侧移躲开
	_clear_enemies()
	await process_frame
	p.global_position = _anchor
	_reset_player()
	guardian = _make_boss("boss_guardian")
	dir_open = _open_dir(420.0)
	guardian.global_position = _anchor - dir_open * 150.0
	var dash_mv: Dictionary = _find_move(guardian.cfg, "shadow_dash")
	guardian._begin_boss_move(dash_mv, dir_open)
	var t_dash: Telegraph = guardian._move_telegraph
	hp0 = p.hp
	var gpos: Vector2 = guardian.global_position
	await _wait(0.25)
	_ok(is_equal_approx(p.hp, hp0) and guardian.global_position.distance_to(gpos) < 2.0 and t_dash != null,
		"冲锋预警期间 Boss 原地蓄力、玩家不受伤")
	await _wait(0.78)
	_ok(p.hp < hp0 - 0.001, "冲锋冲刺阶段命中路径上的玩家（%.1f → %.1f）" % [hp0, p.hp])
	# 冲锋全程 0.4s：等冲刺完整走完再量位移（前摇 0.78s 结束才开始位移）。
	await _wait(0.22)
	var moved: float = guardian.global_position.distance_to(gpos)
	_ok(moved > 300.0 and moved <= 345.0, "冲锋实际位移与预警线长一致（配置 330，实测 %.0f px）" % moved)
	guardian._cancel_boss_move()
	await _drop_boss(guardian)

	_clear_enemies()
	await process_frame
	p.global_position = _anchor
	_reset_player()
	guardian = _make_boss("boss_guardian")
	guardian.global_position = _anchor - dir_open * 150.0
	guardian._begin_boss_move(dash_mv, dir_open)
	await _wait(0.25)
	p.global_position = _anchor + dir_open.orthogonal() * 120.0
	await _wait(0.85)
	_ok(is_equal_approx(p.hp, hp0), "看到直线预警后横向移出路径可躲过冲锋")
	guardian._cancel_boss_move()
	await _drop_boss(guardian)

	# ================================================== 7. 连锁地裂 zones：分段延迟 + 可走位躲开
	_clear_enemies()
	await process_frame
	p.global_position = _anchor
	_reset_player()
	guardian = _make_boss("boss_guardian")
	guardian.global_position = _anchor + Vector2(0, 215)
	var rush: Dictionary = _find_move(guardian.cfg, "blood_rush")
	guardian._begin_boss_move(rush, Vector2.DOWN)
	hp0 = p.hp
	await _wait(0.3)
	_ok(is_equal_approx(p.hp, hp0), "连锁地裂前摇期间玩家不受伤")
	await _wait(0.45)
	_ok(is_equal_approx(p.hp, hp0), "连锁地裂前摇刚结束、第一段尚未到时（0.75s < 1.1s）不受伤")
	await _wait(0.55)
	_ok(p.hp < hp0 - 0.001, "连锁地裂第一段延迟到时命中站在原地不动的玩家（%.1f → %.1f）" % [hp0, p.hp])
	guardian._cancel_boss_move()
	guardian._move_cd = 999.0
	_reset_player()
	hp0 = p.hp
	p.global_position = _anchor
	guardian.global_position = _anchor + Vector2(0, 215)
	guardian._begin_boss_move(rush, Vector2.DOWN)
	await _wait(0.1)
	p.global_position = _anchor + _open_dir(460.0) * 430.0
	await _wait(1.3)
	_ok(is_equal_approx(p.hp, hp0), "连锁地裂生成后立刻走出所有红圈可躲过")
	guardian._cancel_boss_move()
	await _drop_boss(guardian)

	# ================================================== 8. 真实 _spawn_boss 与开场出手
	_clear_enemies()
	await process_frame
	p.global_position = _anchor
	_reset_player()
	_game._spawn_boss(GameData.BOSS_SCHEDULE[0])
	await process_frame
	var spawned = _game._boss
	_ok(spawned != null and spawned.is_boss and is_equal_approx(spawned.max_hp, 2400.0),
		"真实 _spawn_boss 生成竹林首位 Boss（2400 血）")
	var saw_telegraph: bool = false
	var waited: float = 0.0
	while waited < 2.4 and is_instance_valid(spawned):
		await _wait(0.05)
		waited += 0.05
		if spawned._casting and (spawned._move_telegraph != null or not spawned._move_strikes.is_empty()):
			saw_telegraph = true
			break
	_ok(saw_telegraph, "Boss 实战开场 2.4s 内出手并生成地面预警（耗时 %.2fs）" % waited)
	if is_instance_valid(spawned):
		spawned._cancel_boss_move()
	_clear_enemies()
	await process_frame
	await process_frame
	_ok(_game._telegraph_root.get_child_count() == 0 or _game._telegraph_root.get_children().all(func(c): return c.is_queued_for_deletion()),
		"Boss 招式取消后地面预警节点全部清理")

	print("=== boss_telegraph: %d passed, %d failed ===" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
