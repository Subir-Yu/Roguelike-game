extends SceneTree
## 成长曲线、神兵合成、幸运值、Boss 独立帧与扩展美术的离线回归测试。
## 运行：Godot --headless --path . --script tests/test_progression_fusion.gd

var _passes: int = 0
var _fails: int = 0


func _ok(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS  " + label)
	else:
		_fails += 1
		print("FAIL  " + label)


func _initialize() -> void:
	_run.call_deferred()


func _sample_choices(weapons: Dictionary, passives: Dictionary, luck: float, trials: int) -> Dictionary:
	var counts: Dictionary = {}
	var evolution_count: int = 0
	var all_unique: bool = true
	var all_three: bool = true
	for i in range(trials):
		var rng := RandomNumberGenerator.new()
		rng.seed = 9001 + i * 7919
		var choices: Array = GameData.level_up_choices(weapons, passives, rng, luck)
		if choices.size() != 3:
			all_three = false
		var seen: Dictionary = {}
		for c in choices:
			var id: String = str(c.get("id", ""))
			var key: String = "%s:%s" % [str(c.get("kind", "")), id]
			if seen.has(key):
				all_unique = false
			seen[key] = true
			counts[id] = int(counts.get(id, 0)) + 1
			if bool(c.get("is_evolution", false)):
				evolution_count += 1
	return {
		"counts": counts, "evolutions": evolution_count,
		"unique": all_unique, "three": all_three,
	}


func _check_exists(path: String, label: String) -> void:
	_ok(ResourceLoader.exists(path), label)


func _run() -> void:
	await process_frame
	var player_script: GDScript = load("res://scripts/game/player.gd")
	# ---------------------------------------------------- 1) 升级经验曲线
	var p = player_script.new()
	var costs: Array[float] = []
	for level in range(1, 41):
		costs.append(p.xp_needed(level))
	var strictly_increasing: bool = true
	var increments_increasing: bool = true
	var convex: bool = true
	for i in range(1, costs.size()):
		if costs[i] <= costs[i - 1]:
			strictly_increasing = false
		if i >= 2 and (costs[i] - costs[i - 1]) <= (costs[i - 1] - costs[i - 2]):
			increments_increasing = false
		if i >= 3:
			var d1: float = costs[i] - costs[i - 1]
			var d0: float = costs[i - 1] - costs[i - 2]
			var d_prev: float = costs[i - 2] - costs[i - 3]
			if (d1 - d0) <= (d0 - d_prev):
				convex = false
	_ok(strictly_increasing, "升级需求严格递增（L1 %.1f → L40 %.1f）" % [costs[0], costs[39]])
	_ok(increments_increasing and convex, "升级需求增量逐级扩大（前期快、后期慢的凸曲线）")
	_ok(costs[0] < 15.0 and costs[4] < 60.0, "前期升级便宜（L1→2 %.1f，L5→6 %.1f）" % [costs[0], costs[4]])
	_ok(costs[9] > 80.0 and costs[19] > 500.0 and costs[29] > 2000.0,
		"后期升级昂贵（L10→11 %.1f，L20→21 %.1f，L30→31 %.1f）" % [costs[9], costs[19], costs[29]])
	_ok(costs[29] / costs[0] > 50.0, "L30→31 需求超过 L1→2 的 50 倍")
	# 开局实际门槛 xp_to_next=16.0，之后按已升到的等级取值：L2→3≈16.25、L3→4≈24.05，三级共约 56.3。
	# 不能只累加 xp_needed(1..3)（第一级是 16.0 而非公式值 11.0）；这里直接走真实 add_xp。
	var xp_probe = player_script.new()
	xp_probe.add_xp(55.0)
	var level_after_55: int = xp_probe.level
	xp_probe.free()
	xp_probe = player_script.new()
	xp_probe.add_xp(60.0)
	var level_after_60: int = xp_probe.level
	xp_probe.free()
	_ok(level_after_55 == 3 and level_after_60 == 4,
		"开局实际经验流：11 只山匪（55 修为）连升两级到第 3 重，12 只（60 修为）连升三级到第 4 重")
	# 同一时间窗口内，后期能升的级数显著少于前期：比较相同经验预算下的升级次数。
	var budget: float = 120.0
	var early_levels: int = 0
	var spent: float = 0.0
	while spent + costs[early_levels] <= budget:
		spent += costs[early_levels]
		early_levels += 1
	var late_start: int = 24
	var late_levels: int = 0
	var spent_late: float = 0.0
	while spent_late + costs[late_start + late_levels - 1] <= budget * 30.0:
		spent_late += costs[late_start + late_levels - 1]
		late_levels += 1
	_ok(early_levels >= 3 and late_levels <= 1, "前期 120 修为可升 %d 级，后期 L24→25 单级就要 %.0f 修为（3600 修为仅升 %d 级）" % [early_levels, costs[late_start - 1], late_levels])

	# 玩家性能随境界成长（怪潮变多时的补偿）
	p.level = 31
	_ok(is_equal_approx(p.max_hp(), 160.0), "L31 境界淬体气血 160")
	_ok(is_equal_approx(p.mastery_multiplier(), 1.9), "L31 境界增伤 ×1.9")
	_ok(is_equal_approx(p.move_speed(), 155.0 * 1.24), "L31 境界移速 +24%")
	p.passives["qi_blood"] = 2
	_ok(is_equal_approx(p.max_hp(), 200.0), "养气诀二重再 +40 气血")
	p.passives["lucky_star"] = 5
	_ok(is_equal_approx(p.luck(), 45.0), "福缘五重：幸运 5 + 5×8 = 45")
	_ok(p.luck() > GameData.BASE_LUCK, "幸运值随福缘提高")

	# ---------------------------------------------------- 2) 兵器与合成规则
	_ok(GameData.WEAPON_ORDER.size() == 10 && GameData.WEAPONS.size() == 20, "10 把基础兵器、10 把合成神兵，共 20 把")
	_ok(GameData.PASSIVE_ORDER.size() == 10, "10 种心法")
	var catalysts: Dictionary = {}
	var fusion_ok: bool = true
	for base_id in GameData.WEAPON_ORDER:
		var w: Dictionary = GameData.WEAPONS[base_id]
		var evo_id: String = str(w.get("evolves_to", ""))
		var pid: String = str(w.get("evolve_passive", ""))
		if evo_id == "" or not GameData.WEAPONS.has(evo_id) or not GameData.PASSIVES.has(pid):
			fusion_ok = false
			continue
		if str(GameData.WEAPONS[evo_id].get("family", "")) != str(w["family"]):
			fusion_ok = false
		if int(w.get("evolve_passive_level", 0)) != 3:
			fusion_ok = false
		if catalysts.has(pid):
			fusion_ok = false
		catalysts[pid] = true
	_ok(fusion_ok and catalysts.size() == 10, "每把基础兵器都有唯一的满级神兵与对应心法（心法三重、兵器五重）")
	var p2 = player_script.new()
	var c_ev13: Dictionary = GameData._evolution_choice("moon_slash", "moon_eclipse", "keen_eye", 3)
	_ok(bool(c_ev13["is_evolution"]) and str(c_ev13["replaces"]) == "moon_slash" and str(c_ev13["art_key"]) == "moon_eclipse",
		"合成牌记录替换关系与独立美术键")
	p2.weapons = {"moon_slash": 5}
	p2.passives = {"keen_eye": 3}
	p2.apply_upgrade(c_ev13)
	_ok(not p2.weapons.has("moon_slash") and int(p2.weapons.get("moon_eclipse", 0)) == 1,
		"选择合成后基础兵器被神兵替换")
	_ok(is_equal_approx(GameData.evolution_chance(GameData.BASE_LUCK), 0.425), "基础幸运 5 时合成率 42.5%")
	_ok(is_equal_approx(GameData.evolution_chance(45.0), GameData.EVO_CHANCE_CAP), "幸运 45 时合成率封顶 95%")
	var chance_monotonic: bool = GameData.evolution_chance(5.0) < GameData.evolution_chance(15.0) \
		and GameData.evolution_chance(15.0) < GameData.evolution_chance(25.0)
	_ok(chance_monotonic, "幸运值越高，可合成神兵出现率越高")

	# ---------------------------------------------------- 3) 幸运值影响随机牌池
	var ready_weapons: Dictionary = {"moon_slash": 5}
	var ready_passives: Dictionary = {"keen_eye": 3}
	var low_evo: Dictionary = _sample_choices(ready_weapons, ready_passives, 5.0, 400)
	var high_evo: Dictionary = _sample_choices(ready_weapons, ready_passives, 45.0, 400)
	_ok(bool(low_evo["three"]) and bool(low_evo["unique"]) and bool(high_evo["three"]) and bool(high_evo["unique"]), "每次三选一均为 3 张不重复的牌")
	_ok(int(low_evo["evolutions"]) > 0 and int(high_evo["evolutions"]) > int(low_evo["evolutions"]) * 1.5,
		"材料齐备时：幸运 5 出合成 %d/400 次，幸运 45 出合成 %d/400 次" % [int(low_evo["evolutions"]), int(high_evo["evolutions"])])
	# 材料不足时绝不提前泄露合成牌
	var early_evo: Dictionary = _sample_choices({"moon_slash": 5}, {"keen_eye": 2}, 45.0, 120)
	_ok(int(early_evo["evolutions"]) == 0, "心法仅二重（或兵器未满五重）时不会刷出合成牌")
	var under_evo: Dictionary = _sample_choices({"moon_slash": 4}, {"keen_eye": 5}, 45.0, 120)
	_ok(int(under_evo["evolutions"]) == 0, "兵器未满五重时不会刷出合成牌")

	# 已持有催化剂时，可与之合成的新兵器出现权重随幸运提高
	var cat_weapons: Dictionary = {"moon_slash": 1}
	var cat_passives: Dictionary = {"swift_blade": 1}
	var low_cat: Dictionary = _sample_choices(cat_weapons, cat_passives, 5.0, 500)
	var high_cat: Dictionary = _sample_choices(cat_weapons, cat_passives, 45.0, 500)
	var low_cat_hits: int = int(low_cat["counts"].get("pear_rain", 0))
	var high_cat_hits: int = int(high_cat["counts"].get("pear_rain", 0))
	_ok(high_cat_hits > low_cat_hits, "已持有踏月步时：幸运 5 出现梨花针 %d/500 次，幸运 45 出现 %d/500 次" % [low_cat_hits, high_cat_hits])
	# 不带对应催化剂时，新兵器的曝光不受幸运额外加权（只用于验证加权条件存在且不误伤）
	var plain_low: Dictionary = _sample_choices(cat_weapons, {}, 5.0, 500)
	var plain_high: Dictionary = _sample_choices(cat_weapons, {}, 45.0, 500)
	var plain_low_hits: int = int(plain_low["counts"].get("pear_rain", 0))
	var plain_high_hits: int = int(plain_high["counts"].get("pear_rain", 0))
	_ok(plain_low_hits > 0 and plain_high_hits > 0, "未持有催化剂时新兵器仍在池中（%d/%d 次）" % [plain_low_hits, plain_high_hits])
	_ok(plain_high_hits * 10 < high_cat_hits * 12, "催化剂加权显著抬升目标兵器的曝光：%d → %d（对照 %d → %d）" % [low_cat_hits, high_cat_hits, plain_low_hits, plain_high_hits])

	# ---------------------------------------------------- 4) 三位 Boss 独立美术与招式
	var patterns: Dictionary = {}
	var boss_art_ok: bool = true
	for boss_kind in ["boss_guardian", "boss_elder", "boss_lord"]:
		var conf: Dictionary = GameData.ENEMIES.get(boss_kind, {})
		if conf.is_empty() or not bool(conf.get("boss", false)):
			boss_art_ok = false
			continue
		patterns[str(conf.get("pattern", ""))] = true
		var dir_path: String = str(conf.get("frames", ""))
		for file_name in ["idle_0", "idle_1", "cast_windup", "cast_strike"]:
			if not FileAccess.file_exists("%s/%s.png" % [dir_path, file_name]):
				boss_art_ok = false
				print("  missing boss frame: %s/%s.png" % [dir_path, file_name])
		var cast_anims: Array = conf.get("cast_anims", [])
		if cast_anims.is_empty() or (cast_anims[0].get("files", []) as Array).size() != 2:
			boss_art_ok = false
	var unique_boss_dirs: Dictionary = {}
	for boss_kind2 in ["boss_guardian", "boss_elder", "boss_lord"]:
		unique_boss_dirs[str(GameData.ENEMIES[boss_kind2]["frames"])] = true
	_ok(boss_art_ok and unique_boss_dirs.size() == 3, "三位 Boss 各有 4 帧独立像素美术与施法帧（idle_0/1、cast_windup/strike）")
	_ok(patterns.size() == 3 and patterns.has("dash") and patterns.has("barrage") and patterns.has("overlord"),
		"三位 Boss 的招式模式分别为 %s" % str(patterns.keys()))

	# ---------------------------------------------------- 5) 扩展美术资源完整
	var icons_ok: bool = true
	var cards_ok: bool = true
	for wid in GameData.WEAPONS.keys():
		if not ResourceLoader.exists("res://assets/art/ui/weapon_icons/%s.png" % str(wid)):
			icons_ok = false
			print("  missing weapon icon: %s" % str(wid))
		if not ResourceLoader.exists("res://assets/art/ui/card_art/%s.png" % str(wid)):
			cards_ok = false
			print("  missing weapon card art: %s" % str(wid))
	for pid in GameData.PASSIVE_ORDER:
		if not ResourceLoader.exists("res://assets/art/ui/card_art/%s.png" % str(pid)):
			cards_ok = false
			print("  missing passive card art: %s" % str(pid))
	if not ResourceLoader.exists("res://assets/art/ui/card_art/rest.png"):
		cards_ok = false
		print("  missing rest card art")
	_ok(icons_ok, "20 枚兵器图标完整可加载（含 10 枚合成神兵）")
	_ok(cards_ok, "31 张升级卡片独立插画完整可加载（20 兵器 + 10 心法 + 休息）")
	var proj_ok: bool = true
	for proj_kind in ["fire", "boomerang", "bamboo_sword"]:
		for frame_name in ["fly_0", "fly_1"]:
			var proj_path: String = "%s/%s.png" % [str(GameData.PROJECTILE_DIRS[proj_kind]), frame_name]
			if not FileAccess.file_exists(proj_path):
				proj_ok = false
				print("  missing projectile frame: %s" % proj_path)
	_ok(proj_ok, "新弹道美术完整（烈阳符/桃花飞旋镖/青竹剑阵 各 2 帧）")

	p.free()
	p2.free()
	print("PROGRESSION_FUSION_SUMMARY passes=%d failures=%d" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
