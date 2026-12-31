extends SceneTree
## 局外成长（金币、大招解锁/升级/装备、角色解锁/选择、旧存档迁移、持久化）回归测试。
## 运行（务必指定隔离存档）：MINGYUE_SAVE_PATH=<temp>/progress.cfg Godot --headless --path . --script tests/test_meta_progression.gd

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


func _run() -> void:
	await process_frame
	var mp = root.get_node_or_null("MetaProgression")
	_ok(mp != null, "MetaProgression autoload loaded")
	if mp == null:
		_finish()
		return
	var save_path: String = mp.save_path()
	_ok(not save_path.is_empty() and save_path == OS.get_environment("MINGYUE_SAVE_PATH"), "save path uses isolated MINGYUE_SAVE_PATH override")
	if save_path != OS.get_environment("MINGYUE_SAVE_PATH") or save_path.is_empty():
		# 硬性保护：没有隔离路径时绝不碰真实存档。
		_finish()
		return
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)

	# ---- 新档默认值
	mp.load_progress()
	_ok(mp.coins == 0 and mp.embers == 0 and mp.total_runs == 0, "fresh profile starts with zero coins/embers/runs")
	_ok(mp.has_ultimate("lone_moon") and mp.get_equipped_ultimate() == "lone_moon", "starter ultimate 孤月斩 owned and equipped")
	_ok(not mp.has_ultimate("sunfire_edict") and not mp.has_ultimate("myriad_swords"), "赤霄敕 / 万剑归宗 start locked")
	_ok(mp.has_character("swordsman") and mp.get_selected_character() == "swordsman", "starter hero 孤刃客 owned and selected")
	_ok(not mp.has_character("blade_dancer") and mp.character_unlock_cost("blade_dancer") == 180, "绯月剑姬 starts locked at 180 coins")
	_ok(mp.ultimate_stat("lone_moon", "charge") == 1.0 and mp.ultimate_stat("lone_moon", "damage") == 1.0 and mp.ultimate_stat("lone_moon", "range") == 1.0, "starter ultimate stats are 1.0× at level 0")
	_ok(not mp.buy_ultimate("sunfire_edict"), "cannot buy ultimate without coins")
	_ok(not mp.buy_character("blade_dancer"), "cannot unlock hero without coins")

	# ---- 单局结算发金币
	var r1: Dictionary = mp.record_run({"time": 180.0, "kills": 100, "victory": false, "coins": 900})
	_ok(int(r1["coins_earned"]) == 900 and int(r1["coin_total"]) == 900 and mp.coins == 900, "record_run credits run coins (900)")
	_ok(int(r1["embers_gained"]) == 190 and mp.embers == 190 and mp.total_runs == 1, "record_run credits embers (time×0.5 + kills = 190)")
	var r2: Dictionary = mp.record_run({"time": 60.0, "kills": 10, "victory": true, "coins": 100})
	_ok(int(r2["embers_gained"]) == 160 and mp.embers == 350, "victory bonus embers (+120) applied (30 + 10 + 120)")
	_ok(mp.coins == 1000 and mp.total_runs == 2 and mp.victories == 1, "coin balance and counters accumulate across runs")

	# ---- 购买/装备/升级大招
	_ok(mp.buy_ultimate("sunfire_edict") and mp.coins == 780, "buy 赤霄敕 for 220 coins")
	_ok(mp.has_ultimate("sunfire_edict") and mp.get_equipped_ultimate() == "lone_moon", "buying does not auto-equip while starter is equipped")
	_ok(not mp.buy_ultimate("sunfire_edict") and mp.coins == 780, "duplicate ultimate purchase rejected without charging")
	_ok(mp.equip_ultimate("sunfire_edict") and mp.get_equipped_ultimate() == "sunfire_edict", "equip owned 赤霄敕")
	_ok(not mp.equip_ultimate("myriad_swords"), "cannot equip unowned ultimate")
	var cost0: int = mp.ultimate_upgrade_cost("sunfire_edict", "damage")
	_ok(cost0 > 0 and cost0 == int(GameData.ult_upgrade_cost("sunfire_edict", "damage", 0)), "upgrade cost query matches GameData (%d)" % cost0)
	_ok(mp.upgrade_ultimate("sunfire_edict", "damage"), "upgrade 赤霄敕 damage Lv0→1")
	_ok(mp.ultimate_upgrade_level("sunfire_edict", "damage") == 1 and mp.coins == 780 - cost0, "coins deducted and level incremented")
	_ok(is_equal_approx(mp.ultimate_stat("sunfire_edict", "damage"), 1.3), "damage multiplier at Lv1 is 1.3×")
	_ok(is_equal_approx(GameData.ult_damage_per_pulse("sunfire_edict", 1), float(GameData.ultimate_cfg("sunfire_edict").get("base_damage", 38.0)) * 1.3), "per-pulse damage picks up the multiplier")
	_ok(not mp.upgrade_ultimate("sunfire_edict", "bogus"), "unknown stat rejected")
	var charge_cost: int = mp.ultimate_upgrade_cost("lone_moon", "charge")
	_ok(charge_cost > 0 and mp.upgrade_ultimate("lone_moon", "charge") and mp.ultimate_upgrade_level("lone_moon", "charge") == 1,
		"starter ultimate 孤月斩 can also be upgraded (charge cost %d)" % charge_cost)
	# 升到满级并验证封顶
	var guard: int = 0
	while mp.ultimate_upgrade_level("sunfire_edict", "damage") < GameData.ULT_MAX_UPGRADE and guard < 8:
		mp.coins = 99999
		mp.upgrade_ultimate("sunfire_edict", "damage")
		guard += 1
	_ok(mp.ultimate_upgrade_level("sunfire_edict", "damage") == GameData.ULT_MAX_UPGRADE, "damage upgrades reach max level")
	var coins_at_max: int = mp.coins
	_ok(not mp.upgrade_ultimate("sunfire_edict", "damage") and mp.coins == coins_at_max, "max level upgrade rejected without charging")
	_ok(is_equal_approx(mp.ultimate_stat("sunfire_edict", "damage"), 1.0 + GameData.ULT_DAMAGE_STEP * float(GameData.ULT_MAX_UPGRADE)), "max-level multiplier is bounded")

	# ---- 角色购买/选择
	mp.coins = 500
	_ok(mp.buy_character("blade_dancer") and mp.coins == 320, "unlock 绯月剑姬 for 180 coins")
	_ok(mp.has_character("blade_dancer") and mp.get_selected_character() == "blade_dancer", "newly unlocked hero becomes selected")
	_ok(mp.character_unlock_cost("blade_dancer") == 0, "owned hero reports zero unlock cost")
	_ok(not mp.buy_character("blade_dancer") and mp.coins == 320, "duplicate hero purchase rejected")
	_ok(mp.select_character("swordsman") and mp.get_selected_character() == "swordsman", "switch back to 孤刃客")
	_ok(not mp.select_character("nobody"), "unknown hero selection rejected")
	_ok(mp.select_character("blade_dancer"), "select 绯月剑姬 again before persistence check")
	var coins_snapshot: int = mp.coins
	var embers_snapshot: int = mp.embers

	# ---- 持久化 + 重新加载
	_ok(mp.save_progress(), "save_progress succeeds")
	_ok(FileAccess.file_exists(save_path), "save file exists at isolated path")
	mp.coins = 0
	mp.embers = 0
	mp.total_runs = 0
	mp.victories = 0
	mp.ultimate_levels = {}
	mp.owned_characters = {}
	mp.selected_character = "swordsman"
	mp.equipped_ultimate = "lone_moon"
	mp.load_progress()
	_ok(mp.coins == coins_snapshot and mp.embers == embers_snapshot, "coins/embers survive save→load")
	_ok(mp.total_runs == 2 and mp.victories == 1, "run counters survive save→load")
	_ok(mp.has_ultimate("sunfire_edict") and mp.equipped_ultimate == "sunfire_edict", "owned/equipped ultimate survives save→load")
	_ok(mp.ultimate_upgrade_level("sunfire_edict", "damage") == GameData.ULT_MAX_UPGRADE, "ultimate upgrade level survives save→load")
	_ok(mp.has_character("blade_dancer") and mp.get_selected_character() == "blade_dancer", "owned/selected hero survives save→load")

	# ---- 旧版存档迁移（无金币/大招/角色字段）
	var legacy := ConfigFile.new()
	legacy.set_value("progress", "embers", 42)
	legacy.set_value("progress", "total_runs", 3)
	legacy.set_value("progress", "victories", 1)
	legacy.set_value("progress", "best_time", 123.0)
	legacy.set_value("progress", "best_kills", 456)
	_ok(legacy.save(save_path) == OK, "write legacy-format fixture")
	mp.load_progress()
	_ok(mp.embers == 42 and mp.total_runs == 3 and mp.victories == 1 and is_equal_approx(mp.best_time, 123.0) and mp.best_kills == 456, "legacy record fields preserved")
	_ok(mp.coins == 0 and mp.has_ultimate("lone_moon") and mp.equipped_ultimate == "lone_moon", "legacy save gains starter ultimate and zero coins")
	_ok(mp.has_character("swordsman") and mp.get_selected_character() == "swordsman", "legacy save gains starter hero")
	_ok(not mp.has_ultimate("sunfire_edict") and not mp.has_character("blade_dancer"), "legacy save does not grant paid unlocks")

	# ---- 损坏存档回退（解析失败不崩溃）
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	f.store_string("[progress\nbroken===[")
	f.close()
	mp.load_progress()
	_ok(mp.coins == 0 and mp.has_ultimate("lone_moon") and mp.has_character("swordsman"), "corrupt save falls back to safe defaults")

	# ---- 清理测试存档
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	_finish()


func _finish() -> void:
	print("META_PROGRESSION_SUMMARY passes=%d failures=%d" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
