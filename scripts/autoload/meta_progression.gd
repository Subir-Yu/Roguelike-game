extends Node
## Cross-run progression saved to user://. It holds lifetime bests, the two
## currencies (魂火 for records, 金币 for the study/roster), unlocked and
## upgraded ultimates, and owned/selected heroes. In-run state stays in game.gd.

const DEFAULT_SAVE_PATH := "user://mingyue_progress.cfg"
const SAVE_SECTION := "progress"
const ULT_SECTION_PREFIX := "ultimate:"
const CHARACTERS_SECTION := "characters"
const RELICS_SECTION := "relics"
const ACHIEVEMENTS_SECTION := "achievements"

var embers: int = 0
var total_runs: int = 0
var victories: int = 0
var best_time: float = 0.0
var best_kills: int = 0
var coins: int = 0
## id -> {"charge": int, "damage": int, "range": int}. Presence means owned.
var ultimate_levels: Dictionary = {}
var equipped_ultimate: String = ""
## id -> true
var owned_characters: Dictionary = {}
var selected_character: String = "swordsman"
## id -> true（在关卡深处击碎石碑获得的招募令）
var relics: Dictionary = {}
## id -> true（通关关卡等解锁的成就）
var achievements: Dictionary = {}
var selected_stage: String = GameData.STAGE_DEFAULT
var _loaded: bool = false
var last_save_ok: bool = true


func _ready() -> void:
	load_progress()


func save_path() -> String:
	var override_path := OS.get_environment("MINGYUE_SAVE_PATH")
	if not override_path.is_empty():
		return override_path
	return DEFAULT_SAVE_PATH


func _reset_state() -> void:
	embers = 0
	total_runs = 0
	victories = 0
	best_time = 0.0
	best_kills = 0
	coins = 0
	ultimate_levels = {}
	if GameData.ULTIMATE_DEFAULT != "":
		ultimate_levels[GameData.ULTIMATE_DEFAULT] = {"charge": 0, "damage": 0, "range": 0}
	equipped_ultimate = GameData.ULTIMATE_DEFAULT
	owned_characters = {"swordsman": true}
	selected_character = GameData.CHARACTER_DEFAULT
	relics = {}
	achievements = {}
	selected_stage = GameData.STAGE_DEFAULT


func load_progress() -> void:
	_loaded = true
	_reset_state()
	var path := save_path()
	if not FileAccess.file_exists(path):
		return
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err != OK:
		return
	embers = int(cfg.get_value(SAVE_SECTION, "embers", 0))
	total_runs = int(cfg.get_value(SAVE_SECTION, "total_runs", 0))
	victories = int(cfg.get_value(SAVE_SECTION, "victories", 0))
	best_time = float(cfg.get_value(SAVE_SECTION, "best_time", 0.0))
	best_kills = int(cfg.get_value(SAVE_SECTION, "best_kills", 0))
	coins = int(cfg.get_value(SAVE_SECTION, "coins", 0))
	equipped_ultimate = str(cfg.get_value(SAVE_SECTION, "equipped_ultimate", ""))
	selected_character = str(cfg.get_value(SAVE_SECTION, "selected_character", GameData.CHARACTER_DEFAULT))
	selected_stage = str(cfg.get_value(SAVE_SECTION, "selected_stage", GameData.STAGE_DEFAULT))
	for uid in GameData.ULT_ORDER:
		var section := ULT_SECTION_PREFIX + uid
		if not cfg.has_section(section):
			continue
		var levels := {}
		for stat in GameData.ULT_STAT_ORDER:
			levels[stat] = clampi(int(cfg.get_value(section, stat, 0)), 0, GameData.ULT_MAX_UPGRADE)
		ultimate_levels[uid] = levels
	if cfg.has_section(CHARACTERS_SECTION):
		for cid in GameData.CHARACTER_ORDER:
			if bool(cfg.get_value(CHARACTERS_SECTION, cid, cid == "swordsman")):
				owned_characters[cid] = true
	owned_characters["swordsman"] = true
	relics = {}
	if cfg.has_section(RELICS_SECTION):
		for rid in GameData.RELICS.keys():
			if bool(cfg.get_value(RELICS_SECTION, rid, false)):
				relics[rid] = true
	achievements = {}
	if cfg.has_section(ACHIEVEMENTS_SECTION):
		for aid in GameData.ACHIEVEMENTS.keys():
			if bool(cfg.get_value(ACHIEVEMENTS_SECTION, aid, false)):
				achievements[aid] = true
	if not ultimate_levels.has(equipped_ultimate):
		equipped_ultimate = GameData.ULTIMATE_DEFAULT
	if not owned_characters.has(selected_character):
		selected_character = GameData.CHARACTER_DEFAULT
	if not is_stage_unlocked(selected_stage):
		selected_stage = GameData.STAGE_DEFAULT


func save_progress() -> bool:
	if not _loaded:
		load_progress()
	var cfg := ConfigFile.new()
	cfg.set_value(SAVE_SECTION, "embers", embers)
	cfg.set_value(SAVE_SECTION, "total_runs", total_runs)
	cfg.set_value(SAVE_SECTION, "victories", victories)
	cfg.set_value(SAVE_SECTION, "best_time", best_time)
	cfg.set_value(SAVE_SECTION, "best_kills", best_kills)
	cfg.set_value(SAVE_SECTION, "coins", coins)
	cfg.set_value(SAVE_SECTION, "equipped_ultimate", equipped_ultimate)
	cfg.set_value(SAVE_SECTION, "selected_character", selected_character)
	cfg.set_value(SAVE_SECTION, "selected_stage", selected_stage)
	for uid in GameData.ULT_ORDER:
		if not ultimate_levels.has(uid):
			continue
		var levels: Dictionary = ultimate_levels[uid]
		var section := ULT_SECTION_PREFIX + uid
		for stat in GameData.ULT_STAT_ORDER:
			cfg.set_value(section, stat, int(levels.get(stat, 0)))
	for cid in GameData.CHARACTER_ORDER:
		if owned_characters.has(cid):
			cfg.set_value(CHARACTERS_SECTION, cid, true)
	for rid in relics.keys():
		cfg.set_value(RELICS_SECTION, str(rid), true)
	for aid in achievements.keys():
		cfg.set_value(ACHIEVEMENTS_SECTION, str(aid), true)
	var err := cfg.save(save_path())
	last_save_ok = err == OK
	return last_save_ok


## Records a finished run and returns what changed (used by the result panel).
func record_run(run: Dictionary) -> Dictionary:
	if not _loaded:
		load_progress()
	var survived: float = float(run.get("time", 0.0))
	var kills: int = int(run.get("kills", 0))
	var victory: bool = bool(run.get("victory", false))
	var gained: int = int(round(survived * 0.5)) + kills + (120 if victory else 0)
	var earned_coins: int = max(0, int(run.get("coins", 0)))
	var stage_id: String = str(run.get("stage", GameData.STAGE_DEFAULT))
	var new_achievement: String = ""
	if victory and GameData.STAGES.has(stage_id):
		var ach_id: String = str(GameData.stage_cfg(stage_id).get("clear_achievement", ""))
		if ach_id != "" and not achievements.has(ach_id):
			achievements[ach_id] = true
			new_achievement = ach_id
	var result := {
		"embers_gained": gained,
		"coins_earned": earned_coins,
		"coin_total": coins + earned_coins,
		"new_best_time": survived > best_time,
		"new_best_kills": kills > best_kills,
		"previous_best_time": best_time,
		"new_achievement": new_achievement,
		"stage": stage_id,
	}
	embers += gained
	coins += earned_coins
	total_runs += 1
	if victory:
		victories += 1
	if survived > best_time:
		best_time = survived
	if kills > best_kills:
		best_kills = kills
	save_progress()
	return result


# ------------------------------------------------------ relics / achievements
func has_relic(id: String) -> bool:
	return relics.has(id)


func grant_relic(id: String) -> bool:
	if not GameData.RELICS.has(id) or relics.has(id):
		return false
	relics[id] = true
	save_progress()
	return true


func has_achievement(id: String) -> bool:
	return achievements.has(id)


func grant_achievement(id: String) -> bool:
	if not GameData.ACHIEVEMENTS.has(id) or achievements.has(id):
		return false
	achievements[id] = true
	save_progress()
	return true


## 角色除了金币之外的条件：持有指定招募令，或达成指定成就（任一即可）。
func character_requirement_met(id: String) -> bool:
	if not GameData.CHARACTERS.has(id):
		return false
	var item_id: String = GameData.character_unlock_item(id)
	var ach_id: String = GameData.character_unlock_achievement(id)
	if item_id == "" and ach_id == "":
		return true
	if item_id != "" and has_relic(item_id):
		return true
	if ach_id != "" and has_achievement(ach_id):
		return true
	return false


func can_unlock_character(id: String) -> bool:
	if not GameData.CHARACTERS.has(id) or owned_characters.has(id):
		return false
	if coins < GameData.character_price(id):
		return false
	return character_requirement_met(id)


# ---------------------------------------------------------------- stages
func is_stage_unlocked(id: String) -> bool:
	if not GameData.STAGES.has(id):
		return false
	var ach_id: String = str(GameData.stage_cfg(id).get("unlock", ""))
	if ach_id == "":
		return true
	return achievements.has(ach_id)


func get_selected_stage() -> String:
	if is_stage_unlocked(selected_stage):
		return selected_stage
	return GameData.STAGE_DEFAULT


func select_stage(id: String) -> bool:
	if not is_stage_unlocked(id):
		return false
	selected_stage = id
	save_progress()
	return true


# ------------------------------------------------------------- study / ults
func has_ultimate(id: String) -> bool:
	return ultimate_levels.has(id)


func get_equipped_ultimate() -> String:
	if ultimate_levels.has(equipped_ultimate):
		return equipped_ultimate
	return ""


func ultimate_upgrade_level(id: String, stat: String) -> int:
	if not ultimate_levels.has(id):
		return 0
	var levels: Dictionary = ultimate_levels[id]
	return clampi(int(levels.get(stat, 0)), 0, GameData.ULT_MAX_UPGRADE)


## Multiplier for charge/damage/range; an unowned id still reports base 1.0.
func ultimate_stat(id: String, stat: String) -> float:
	if not ultimate_levels.has(id):
		return 1.0
	return GameData.ult_stat_multiplier(stat, ultimate_upgrade_level(id, stat))


func ultimate_upgrade_cost(id: String, stat: String) -> int:
	if not ultimate_levels.has(id):
		return 0
	return GameData.ult_upgrade_cost(id, stat, ultimate_upgrade_level(id, stat))


func buy_ultimate(id: String) -> bool:
	if not GameData.ULTIMATES.has(id) or ultimate_levels.has(id):
		return false
	var price: int = GameData.ultimate_price(id)
	if coins < price:
		return false
	coins -= price
	ultimate_levels[id] = {"charge": 0, "damage": 0, "range": 0}
	if get_equipped_ultimate() == "":
		equipped_ultimate = id
	save_progress()
	return true


func equip_ultimate(id: String) -> bool:
	if id != "" and not ultimate_levels.has(id):
		return false
	equipped_ultimate = id
	save_progress()
	return true


func upgrade_ultimate(id: String, stat: String) -> bool:
	if not ultimate_levels.has(id) or not GameData.ULT_STAT_ORDER.has(stat):
		return false
	var current: int = ultimate_upgrade_level(id, stat)
	if current >= GameData.ULT_MAX_UPGRADE:
		return false
	var cost: int = GameData.ult_upgrade_cost(id, stat, current)
	if cost <= 0 or coins < cost:
		return false
	coins -= cost
	var levels: Dictionary = ultimate_levels[id]
	levels[stat] = current + 1
	ultimate_levels[id] = levels
	save_progress()
	return true


# ------------------------------------------------------------- characters
func has_character(id: String) -> bool:
	return owned_characters.has(id)


func get_selected_character() -> String:
	if owned_characters.has(selected_character) and GameData.CHARACTERS.has(selected_character):
		return selected_character
	return GameData.CHARACTER_DEFAULT


func character_unlock_cost(id: String) -> int:
	if not GameData.CHARACTERS.has(id):
		return 0
	if owned_characters.has(id):
		return 0
	return GameData.character_price(id)


func buy_character(id: String) -> bool:
	if not GameData.CHARACTERS.has(id) or owned_characters.has(id):
		return false
	var price: int = GameData.character_price(id)
	if coins < price:
		return false
	if not character_requirement_met(id):
		return false
	coins -= price
	owned_characters[id] = true
	selected_character = id
	save_progress()
	return true


func select_character(id: String) -> bool:
	if not owned_characters.has(id) or not GameData.CHARACTERS.has(id):
		return false
	selected_character = id
	save_progress()
	return true


func reset_progress() -> void:
	_reset_state()
	save_progress()
