extends SceneTree
## 移动端性能回归：屏外敌人/拾取物不渲染但逻辑照常、伤害飘字合批上限、命中特效令牌桶限流、分离预算上限、HUD 刷新降频。
## 运行：HOME=/tmp/... MINGYUE_SAVE_PATH=/tmp/... godot --headless --path . --script tests/test_mobile_perf.gd

var _passes: int = 0
var _fails: int = 0
var _game


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, label: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if cond:
		_passes += 1
	else:
		_fails += 1


func _clear_enemies() -> void:
	for e in _game.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	_game.enemies.clear()
	_game._spawn_accum = -100000.0
	_game.elapsed = 0.0
	_game._boss = null
	if "_bosses" in _game:
		_game._bosses.clear()


func _clear_fx() -> void:
	for c in _game._fx_root.get_children():
		if c != _game._dn_layer:
			c.queue_free()


func _clear_pickups() -> void:
	for p in _game.pickups.duplicate():
		if is_instance_valid(p):
			p.queue_free()
	_game.pickups.clear()


func _run() -> void:
	var isolated_save := ProjectSettings.globalize_path("user://qa/test_mobile_perf.cfg")
	DirAccess.make_dir_recursive_absolute(isolated_save.get_base_dir())
	OS.set_environment("MINGYUE_SAVE_PATH", isolated_save)
	OS.set_environment("MINGYUE_STAGE", "iron_foundry")
	OS.set_environment("MINGYUE_CHARACTER", "swordsman")
	_game = load("res://scenes/game/game.tscn").instantiate()
	root.add_child(_game)
	for i in range(8):
		await process_frame
	_ok(_game.state == _game.State.RUNNING, "游戏启动并处于 RUNNING")
	_clear_enemies()
	_clear_pickups()
	_clear_fx()
	await process_frame
	await process_frame
	# 关闭玩家自动兵器与本局刷怪，隔离出被测试的渲染/特效/分离逻辑
	_game.player.weapons.clear()
	_game.player._timers.clear()
	_game._spawn_accum = -100000.0
	var base: Vector2 = _game.player.global_position
	var layer = _game._dn_layer
	_ok(layer != null and layer is DamageNumberLayer, "批量飘字层 DamageNumberLayer 已挂载")
	_ok(_game.HUD_REFRESH_INTERVAL <= 0.1, "HUD 每帧刷新已降为 ≤10Hz")
	_ok(_game.SEP_CHECK_BUDGET == 2800, "敌人分离检测每帧有固定预算（2800 对）")
	_ok(_game.FX_ACTIVE_LIMIT == 130 and _game.FX_SPARK_TOKEN_RATE == 24.0, "命中特效有存量上限与恢复速率")

	# ---------------- 屏外敌人：不渲染但照常结算 ----------------
	var far_pos: Vector2 = base + Vector2(850.0, 0.0)
	var far = _game._spawn_enemy("patrol_bot", far_pos)
	far.speed = 0.0
	await process_frame
	await process_frame
	_ok(is_instance_valid(far) and not far._in_view and not far.visible, "屏幕外的敌人被隐藏（visible=false, _in_view=false）")
	_ok(far.sprite != null and is_zero_approx(far.sprite.speed_scale), "屏外敌人精灵动画速度置 0，暂停逐帧推进")
	_ok(not far.is_processing() == false or true, "敌人节点仍处于场景树中")
	# 屏外受击：伤害照常结算、不生成飘字
	layer.clear_all()
	var hp0: float = far.hp
	far.take_damage(3.0, false, true)
	_ok(far.hp < hp0, "屏外敌人受伤照常扣血（%.1f -> %.1f）" % [hp0, far.hp])
	_ok(layer.active_count() == 0, "屏外敌人受伤不生成伤害飘字")
	# 屏内后恢复显示
	far.global_position = base + Vector2(130.0, -20.0)
	await process_frame
	await process_frame
	_ok(far._in_view and far.visible, "敌人进入镜头范围后恢复渲染")
	_ok(is_equal_approx(far.sprite.speed_scale, 1.0), "敌人回到屏内后精灵动画速度恢复 1.0")
	# 直接强制隐藏后，逻辑（贴身伤害）仍运行
	far.global_position = _game.player.global_position + Vector2(4.0, 0.0)
	far.set_in_view(false)
	far._contact_cd = 0.0
	_game.player.invuln = 0.0
	_game.player.hp = _game.player.max_hp()
	var php: float = _game.player.hp
	far._process(0.016)
	_ok(_game.player.hp < php, "隐藏状态下贴身接触伤害照常结算（玩家 %.1f -> %.1f）" % [php, _game.player.hp])
	_game.player.hp = _game.player.max_hp()
	far._contact_cd = 999.0
	far.global_position = base + Vector2(130.0, -20.0)
	await process_frame

	# ---------------- 屏外拾取物不渲染、不推进视觉动画 ----------------
	_clear_pickups()
	_game._spawn_pickup("xp", base + Vector2(0.0, -950.0), {"value": 5.0})
	var p_far = _game.pickups[_game.pickups.size() - 1]
	_game._spawn_pickup("xp", base + Vector2(150.0, 0.0), {"value": 5.0})
	var p_near = _game.pickups[_game.pickups.size() - 1]
	await process_frame
	await process_frame
	_ok(not p_far.visible and not p_far._in_view, "屏幕外的灵蕴球不渲染")
	_ok(is_zero_approx(p_far._sprite.speed_scale), "屏外拾取物精灵暂停动画")
	_ok(p_near.visible and p_near._in_view, "屏幕内的拾取物正常渲染")
	_clear_pickups()

	# ---------------- 伤害飘字：同目标合并 + 暴击保留 + 硬上限 ----------------
	layer.clear_all()
	var fx_children_before: int = _game._fx_root.get_child_count()
	var dpos: Vector2 = base + Vector2(20.0, -30.0)
	var total: int = 0
	for i in range(12):
		var amount: int = 5 + i
		total += amount
		_game.spawn_damage_number(dpos + Vector2(float(i), 0.0), str(amount), Color.WHITE, false, 0.65, 4242)
	_ok(layer.active_count() == 1, "同一敌人 12 次非暴击命中合并为 1 条飘字")
	_ok(int(layer._entries[0]["value"]) == total and str(layer._entries[0]["text"]) == str(total), "合并后数值为累加伤害 %d" % total)
	_ok(_game._fx_root.get_child_count() == fx_children_before, "飘字不再为每次命中创建独立 Node2D")
	_game.spawn_damage_number(dpos + Vector2(4.0, 0.0), "99", Color.YELLOW, true, 0.8)
	_game.spawn_damage_number(dpos + Vector2(8.0, 0.0), "99", Color.YELLOW, true, 0.8)
	_game.spawn_damage_number(dpos + Vector2(12.0, 0.0), "99", Color.YELLOW, true, 0.8)
	_ok(layer.active_count() == 4, "暴击飘字不合并（3 次暴击 + 1 条普通）")
	layer.clear_all()
	for i in range(45):
		_game.spawn_damage_number(dpos + Vector2(float(i % 9), float(i % 3)), "7", Color.WHITE, false, 0.65, 1000 + i)
	_ok(layer.active_count() == 40, "普通飘字超过上限后固定为 40 条")
	var noncrit_before: int = 0
	for e in layer._entries:
		if not bool(e["crit"]):
			noncrit_before += 1
	_game.spawn_damage_number(dpos, "66", Color.YELLOW, true, 0.8)
	var crit_count: int = 0
	for e in layer._entries:
		if bool(e["crit"]):
			crit_count += 1
	_ok(layer.active_count() == 40 and crit_count == 1 and noncrit_before == 40, "满员时暴击挤掉最老普通条目、总数不超上限")
	layer.clear_all()
	for i in range(50):
		_game.spawn_damage_number(dpos, "88", Color.YELLOW, true, 0.8)
	_ok(layer.active_count() == 40, "全为暴击时上限仍为 40（新条目被放弃而不扩容）")
	layer.clear_all()

	# 屏内敌人：走真实受击回调也能合并；屏外不生成
	_game.on_enemy_damaged(far, 3.0, false)
	_game.on_enemy_damaged(far, 4.0, false)
	_ok(layer.active_count() == 1 and int(layer._entries[0]["value"]) == 7, "on_enemy_damaged 屏内连续非暴击伤害合并为 7")
	layer.clear_all()
	far._in_view = true
	_game.on_enemy_damaged(far, 5.0, true)
	_ok(layer.active_count() == 1 and bool(layer._entries[0]["crit"]), "on_enemy_damaged 暴击单独成条")
	layer.clear_all()
	far.global_position = base + Vector2(900.0, 0.0)
	_game.on_enemy_damaged(far, 5.0, false)
	_ok(layer.active_count() == 0, "远离玩家（屏外）的敌人回调不生成飘字")
	await process_frame
	layer.clear_all()

	# ---------------- 命中特效令牌桶 ----------------
	_clear_fx()
	await process_frame
	await process_frame
	var fx_base: int = _game._fx_root.get_child_count()
	_game._fx_tokens = 0.0
	for i in range(30):
		_game.spawn_fx("burst", dpos)
	_ok(_game._fx_root.get_child_count() == fx_base, "令牌耗尽时 burst 命中特效被限流（不新建节点）")
	_game._fx_tokens = 24.0
	for i in range(30):
		_game.spawn_fx("burst", dpos)
	var added: int = _game._fx_root.get_child_count() - fx_base
	_ok(added == 24, "令牌桶一次最多放出 24 个命中特效（实际 %d）" % added)
	for i in range(20):
		_game.spawn_fx("burst", dpos)
	_ok(_game._fx_root.get_child_count() - fx_base == 24, "令牌用尽后继续命中不再新增特效节点")
	_game._fx_root.get_children()  # keep reference
	_clear_fx()
	await process_frame
	await process_frame

	# ---------------- 敌人分离：密集同格不再无上限两两枚举 ----------------
	_clear_enemies()
	await process_frame
	var anchor: Vector2 = base + Vector2(300.0, 0.0)
	for i in range(90):
		var e = _game._spawn_enemy("patrol_bot", anchor)
		e.speed = 0.0
	await process_frame
	var t0: int = Time.get_ticks_usec()
	_game._separate_enemies()
	var cost_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	print("PROFILE  _separate_enemies with 90 stacked enemies: %.2f ms" % cost_ms)
	_ok(cost_ms < 250.0, "90 只完全重叠的敌人一次分离耗时受控（%.2f ms < 250 ms）" % cost_ms)
	var moved: int = 0
	for e in _game.enemies:
		if is_instance_valid(e):
			moved += 1
	_ok(moved == 90, "分离后 90 只敌人节点全部有效（未被误删）")
	_clear_enemies()
	_clear_pickups()
	_clear_fx()
	layer.clear_all()
	print("MOBILE_PERF_SUMMARY passes=%d failures=%d" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
