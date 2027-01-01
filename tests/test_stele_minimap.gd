extends SceneTree
## 招募令石碑与迷你地图回归测试（无头）。
## 运行：MINGYUE_SAVE_PATH=/tmp/xxx/progress.cfg godot --headless --path . --script tests/test_stele_minimap.gd

var passes: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		passes += 1
		print("PASS " + label)
	else:
		failures += 1
		print("FAIL " + label)


func _count_pickups_by_type(game, ptype: String) -> int:
	var n: int = 0
	for p in game.pickups:
		if is_instance_valid(p) and p.alive and p.pickup_type == ptype:
			n += 1
	return n


func _run() -> void:
	var gd = load("res://scripts/game/game_data.gd")
	# 1) 关卡数据：石碑名、招募令、远处坐标
	for sid in ["bamboo_night", "iron_foundry"]:
		var cfg: Dictionary = gd.STAGES[sid]
		var tp: Vector2 = cfg.get("tomb_pos", Vector2.ZERO)
		_check(tp.length() > 1800.0, "%s 石碑远离出生点 (>1800, 实际 %.0f)" % [sid, tp.length()])
		_check(str(cfg.get("tomb_name", "")).contains("碑"), "%s 石碑名称为武侠风「%s」" % [sid, str(cfg.get("tomb_name", ""))])
		var rel_id: String = str(cfg.get("relic", ""))
		_check(rel_id != "" and not gd.RELICS.has(rel_id) == false, "%s 支配置有效" % sid)
		var rel: Dictionary = gd.RELICS.get(rel_id, {})
		_check(str(rel.get("name", "")).contains("招募令"), "%s 招募令名称「%s」符合新设定" % [sid, str(rel.get("name", ""))])
		_check(str(rel.get("glyph", "")) == "令", "%s 招募令图标字为「令」" % sid)
		_check(not cfg.has("coffin_pos") and not cfg.has("coffin_name"), "%s 不再残留 coffin 字段" % sid)
	_check(gd.STAGES.size() >= 2 and gd.STAGES.has("bamboo_night") and gd.STAGES.has("iron_foundry"), "两张关卡仍存在")
	# 角色解锁条件仍绑定原信物 id（存档兼容）
	_check(gd.CHARACTERS["hammerer"].get("unlock_item", "") == "iron_edict", "铁山客解锁条件沿用 iron_edict（存档兼容）")
	_check(str(gd.CHARACTERS["hammerer"].get("desc", "")).contains("石碑"), "铁山客介绍改为石碑招募令")
	_check(str(gd.CHARACTERS["assassin"].get("desc", "")).contains("石碑"), "夜枭介绍改为石碑招募令")

	# 2) 第一关实机：石碑生成在远处，无 coffin 障碍，迷你地图存在且不遮挡
	OS.set_environment("MINGYUE_STAGE", "bamboo_night")
	var game = load("res://scenes/game/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var stele = null
	var coffin_count: int = 0
	for ob in game.obstacles:
		if not is_instance_valid(ob):
			continue
		if ob.kind == "stele":
			stele = ob
		if ob.kind == "coffin":
			coffin_count += 1
	_check(stele != null, "竹影血夜生成石碑障碍")
	_check(coffin_count == 0, "竹影血夜不再生成棺匣障碍")
	if stele != null:
		_check(stele.global_position.length() > 1800.0, "石碑远离出生点 (实际 %.0f)" % stele.global_position.length())
		_check(stele.display_name == gd.STAGES["bamboo_night"]["tomb_name"], "石碑使用配置名称「%s」" % stele.display_name)
		_check(stele.solid and stele.destructible and stele.alive, "石碑为实体、可破坏、存活")
		_check(stele.max_hp >= 100.0, "石碑耐久较高 (%d)" % int(stele.max_hp))
		_check(game.is_spot_free(stele.global_position, 10.0) == false, "石碑位置被实体阻挡，不可站立")
		_check(game.block_projectile_at(stele.global_position + Vector2(-30, 0), stele.global_position + Vector2(30, 0), 4.0, 10.0, "player") == true, "弹幕无法穿透石碑（实心阻挡）")
	# 玩家出生点附近无障碍堆叠（可通行）
	_check(game.is_spot_free(Vector2(0, 80), 22.0), "出生点旁留有走位空间")
	var mm = game._minimap
	_check(mm != null and mm.is_inside_tree(), "HUD 内创建迷你地图")
	if mm != null:
		_check(mm.size.x <= 200.0 and mm.size.y <= 240.0, "迷你地图尺寸适中 (%dx%d)" % [int(mm.size.x), int(mm.size.y)])
		var screen := Rect2(Vector2.ZERO, Vector2(1280, 720))
		_check(screen.encloses(mm.get_global_rect()), "迷你地图完整位于画面内")
		var kills_rect: Rect2 = Rect2(Vector2(1086, 18), Vector2(172, 106))
		_check(not mm.get_global_rect().intersects(kills_rect), "迷你地图不压击杀面板")
		_check(not mm.get_global_rect().intersects(Rect2(Vector2(1048, 132), Vector2(100, 44))), "迷你地图不压对话/暂停按钮")
		# 方位文字
		_check(mm._dir_text(Vector2(-1, -1)) == "西北", "_dir_text 西北正确")
		_check(mm._dir_text(Vector2(1, 0)) == "东", "_dir_text 东正确")
		_check(mm._dir_text(Vector2(0, 1)) == "南", "_dir_text 南正确")
		_check(mm._dir_text(Vector2(1, -1)) == "东北", "_dir_text 东北正确")
		_check(mm._dir_text(Vector2(0, 0)) == "东", "_dir_text 零向量回退东")
		# 雷达只保留玩家 / 敌人 / 石碑指引，不再绘制河流、木桥与障碍点位
		var mm_src: String = FileAccess.get_file_as_string("res://scripts/game/minimap.gd")
		_check(mm_src.find("RIVER_VISUAL_HALF") == -1 and mm_src.find("bridges_in_range") == -1, "迷你地图不绘制河流与木桥")
		_check(mm_src.find("draw_rect(hr") == -1 and mm_src.find("draw_circle(c + sp") == -1 and mm_src.find("destructible") == -1, "迷你地图不绘制障碍与可破坏物点位")
		_check(mm_src.find("stele_pos") != -1 and mm_src.find("招募令") != -1, "迷你地图保留石碑与招募令方位指引")

	# 3) 击碎石碑 → 掉落招募令 → 拾取写入存档
	var meta: Node = root.get_node("MetaProgression")
	var before_relics: int = meta.relics.size()
	if stele != null:
		stele.take_damage(99999.0)
		await process_frame
		await process_frame
		_check(not is_instance_valid(stele) or not stele.alive, "石碑被击碎后消失")
	var relic_pickup = null
	for p in game.pickups:
		if is_instance_valid(p) and p.alive and p.pickup_type == "relic":
			relic_pickup = p
	if relic_pickup == null:
		var kinds: Array = []
		for p in game.pickups:
			if is_instance_valid(p):
				kinds.append(p.pickup_type)
	_check(relic_pickup != null, "击碎石碑掉落招募令拾取物")
	if relic_pickup != null:
		_check(relic_pickup.relic_id == gd.STAGES["bamboo_night"]["relic"], "掉落对应关卡的招募令 id")
		game._collect_relic(relic_pickup)
		await process_frame
		_check(meta.has_relic(gd.STAGES["bamboo_night"]["relic"]), "拾取后招募令写入局外存档")
		_check(meta.relics.size() >= before_relics + 1 or before_relics > 0, "存档招募令数量增加")
		_check(meta.character_requirement_met("hammerer") == true, "持有对应招募令后满足铁山客的非金币解锁条件")
		_check(meta.can_unlock_character("hammerer") == false, "仅有招募令、金币不足时仍不能解锁（金币+招募令双门槛）")
	# 等待显示设置清理后退出
	game.queue_free()
	await process_frame
	# 4) 第二关：石碑同样生成且主题正确
	OS.set_environment("MINGYUE_STAGE", "iron_foundry")
	var game2 = load("res://scenes/game/game.tscn").instantiate()
	root.add_child(game2)
	await process_frame
	await process_frame
	var stele2 = null
	for ob in game2.obstacles:
		if is_instance_valid(ob) and ob.kind == "stele":
			stele2 = ob
	_check(stele2 != null, "赤炉机坊生成石碑")
	if stele2 != null:
		_check(stele2.display_name == gd.STAGES["iron_foundry"]["tomb_name"], "赤炉石碑名称「%s」" % stele2.display_name)
		_check(stele2.global_position.length() > 1800.0, "赤炉石碑远离出生点 (实际 %.0f)" % stele2.global_position.length())
	game2.queue_free()
	await process_frame
	print("RESULT stele_minimap passes=%d failures=%d" % [passes, failures])
	quit(1 if failures > 0 else 0)
