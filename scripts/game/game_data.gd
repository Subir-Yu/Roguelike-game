class_name GameData
extends RefCounted
## Static design data for 《孤刃长夜》. Keeping numbers and copy in one place
## makes balance passes and future data-driven content easy to add.

const RUN_DURATION := 360.0
const FINAL_BOSS_TIME := 300.0
const CAMERA_ZOOM := 2.0
const GROUND_TILE := 64.0

const PLAYER_START_HP := 100.0
const PLAYER_BASE_SPEED := 155.0
const PLAYER_START_PICKUP := 88.0

# ------------------------------------------------------------- projectiles
## kind -> frame directory; ArtRegistry checks ai_generated/<art key>/<frame>.png first.
const PROJECTILE_DIRS := {
	"slash": "res://assets/art/projectiles/moon_slash/frames",
	"needle": "res://assets/art/projectiles/pear_needle/frames",
	"orb": "res://assets/art/projectiles/moon_qi/frames",
	"venom": "res://assets/art/projectiles/poison_dart/frames",
	"enemy_slash": "res://assets/art/projectiles/blood_slash/frames",
}

const PROJECTILE_ART_KEYS := {
	"slash": "projectiles/moon_slash",
	"needle": "projectiles/pear_needle",
	"orb": "projectiles/moon_qi",
	"venom": "projectiles/poison_dart",
	"enemy_slash": "projectiles/blood_slash",
}

# ---------------------------------------------------------------- weapons
const WEAPON_ORDER: Array[String] = ["moon_slash", "pear_rain", "moon_ring", "gourd_venom"]

const WEAPONS := {
	"moon_slash": {
		"name": "明月斩", "glyph": "月", "color": Color("#9fd9ec"), "max_level": 5,
		"cooldown": [0.85, 0.76, 0.68, 0.60, 0.52],
		"damage": [17.0, 24.0, 32.0, 42.0, 56.0],
		"pierce": [1, 2, 2, 3, 4],
		"range": 330.0, "speed": 430.0,
		"intro": "向最近的敌人斩出月牙刀气。",
	},
	"pear_rain": {
		"name": "梨花针", "glyph": "针", "color": Color("#c9e6bd"), "max_level": 5,
		"cooldown": [1.60, 1.50, 1.40, 1.30, 1.20],
		"damage": [10.0, 13.0, 17.0, 22.0, 28.0],
		"pierce": [1, 1, 2, 2, 3],
		"count": [3, 4, 5, 6, 7],
		"range": 360.0, "speed": 470.0, "spread_deg": 42.0,
		"intro": "扇形齐发梨花针，针针透骨。",
	},
	"moon_ring": {
		"name": "月华环", "glyph": "华", "color": Color("#8fd6cd"), "max_level": 5,
		"cooldown": [2.80, 2.60, 2.40, 2.20, 2.00],
		"damage": [14.0, 18.0, 23.0, 29.0, 36.0],
		"pierce": [2, 2, 3, 3, 4],
		"count": [3, 4, 5, 6, 7],
		"range": 250.0, "speed": 200.0, "life": 1.55,
		"intro": "月华凝成气旋，向四面八方荡开。",
	},
	"gourd_venom": {
		"name": "葫芦瘴", "glyph": "葫", "color": Color("#b6d56f"), "max_level": 5,
		"cooldown": [2.90, 2.70, 2.50, 2.30, 2.10],
		"damage": [7.0, 9.0, 12.0, 15.0, 19.0],
		"radius": [48.0, 52.0, 57.0, 62.0, 68.0],
		"range": 300.0, "speed": 250.0, "duration": 3.6, "tick": 0.5,
		"intro": "掷出毒葫芦，留下一片噬骨瘴气。",
	},
}

# --------------------------------------------------------------- passives
const PASSIVE_ORDER: Array[String] = ["qi_blood", "light_step", "iron_robe", "keen_eye", "spirit_gather", "breath", "swift_blade"]

const PASSIVES := {
	"qi_blood": {"name": "养气诀", "glyph": "气", "color": Color("#e2a26b"), "max_level": 5,
		"desc": "气血上限 +20，并立即恢复 20 点气血。"},
	"light_step": {"name": "踏月步", "glyph": "步", "color": Color("#a6d7de"), "max_level": 5,
		"desc": "移动速度 +8%。"},
	"iron_robe": {"name": "玄铁护体", "glyph": "甲", "color": Color("#9fb0bb"), "max_level": 5,
		"desc": "每次受到的伤害 -1。"},
	"keen_eye": {"name": "剑心通明", "glyph": "心", "color": Color("#f0d58e"), "max_level": 5,
		"desc": "所有伤害 +12%，暴击率 +3%。"},
	"spirit_gather": {"name": "聚灵诀", "glyph": "灵", "color": Color("#8fd6cd"), "max_level": 5,
		"desc": "拾取范围 +20%，修为获取 +12%。"},
	"breath": {"name": "长春诀", "glyph": "息", "color": Color("#9fd58d"), "max_level": 5,
		"desc": "每秒恢复 0.4 点气血。"},
	"swift_blade": {"name": "疾风诀", "glyph": "风", "color": Color("#d8b4e8"), "max_level": 5,
		"desc": "出招间隔缩短 8%（攻速 +8%）。"},
}

# ---------------------------------------------------------------- enemies
const ENEMIES := {
	"bandit": {
		"name": "山匪", "hp": 26.0, "speed": 58.0, "damage": 9.0, "radius": 14.0, "xp": 5.0, "scale": 1.0,
		"frames": "res://assets/art/characters/bandit/frames",
		"anims": [
			{"name": "move", "prefix": "walk_", "count": 4, "fps": 8.0, "loop": true},
		],
		"move_anim": "move", "sprite_offset_y": -19.0, "contact_cd": 0.9, "boss": false,
	},
	"assassin": {
		"name": "疾影刺客", "hp": 19.0, "speed": 94.0, "damage": 8.0, "radius": 12.0, "xp": 7.0, "scale": 1.0,
		"frames": "res://assets/art/characters/assassin/frames",
		"anims": [
			{"name": "move", "prefix": "walk_", "count": 4, "fps": 11.0, "loop": true},
		],
		"move_anim": "move", "sprite_offset_y": -19.0, "contact_cd": 0.75, "boss": false,
	},
	"monk": {
		"name": "邪教武僧", "hp": 54.0, "speed": 46.0, "damage": 12.0, "radius": 15.0, "xp": 10.0, "scale": 1.0,
		"frames": "res://assets/art/characters/monk/frames",
		"anims": [
			{"name": "move", "prefix": "walk_", "count": 4, "fps": 7.0, "loop": true},
		],
		"move_anim": "move", "sprite_offset_y": -19.0, "contact_cd": 1.0, "boss": false,
		"ranged": true, "attack_range": 185.0, "keep_distance": 125.0, "cast_cd": 2.9, "projectile_speed": 168.0, "projectile_damage": 10.0,
	},
	"boss": {
		"name": "血衣", "hp": 600.0, "speed": 52.0, "damage": 20.0, "radius": 27.0, "xp": 48.0, "scale": 1.0,
		"frames": "res://assets/art/characters/boss/frames",
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 5.0, "loop": true},
		],
		"move_anim": "idle", "sprite_offset_y": -29.0, "contact_cd": 1.0, "boss": true,
		"cast_anims": [
			{"name": "cast", "files": ["cast_windup", "cast_strike"], "fps": 4.0, "loop": false},
		],
	},
}

## Boss schedule. The last entry must be the final boss.
const BOSS_SCHEDULE := [
	{"time": 120.0, "name": "血衣护法", "hp": 620.0, "scale": 1.05, "damage": 16.0, "speed": 54.0, "final": false},
	{"time": 240.0, "name": "血衣长老", "hp": 1320.0, "scale": 1.20, "damage": 19.0, "speed": 56.0, "final": false},
	{"time": 300.0, "name": "血衣宗主", "hp": 2300.0, "scale": 1.40, "damage": 22.0, "speed": 58.0, "final": true},
]


# ------------------------------------------------------------ weapon text
static func weapon_stats_text(id: String, level: int) -> String:
	var idx := clampi(level - 1, 0, 4)
	var w: Dictionary = WEAPONS[id]
	match id:
		"moon_slash":
			return "伤害 %d • 贯穿 %d • 间隔 %.2f 秒" % [int(w["damage"][idx]), int(w["pierce"][idx]), float(w["cooldown"][idx])]
		"pear_rain":
			return "梨花针 %d 枚 • 每枚伤害 %d • 贯穿 %d • 间隔 %.2f 秒" % [int(w["count"][idx]), int(w["damage"][idx]), int(w["pierce"][idx]), float(w["cooldown"][idx])]
		"moon_ring":
			return "月华气旋 %d 枚 • 伤害 %d • 贯穿 %d • 间隔 %.2f 秒" % [int(w["count"][idx]), int(w["damage"][idx]), int(w["pierce"][idx]), float(w["cooldown"][idx])]
		"gourd_venom":
			return "毒池半径 %d • 每跳伤害 %d • 间隔 %.2f 秒" % [int(w["radius"][idx]), int(w["damage"][idx]), float(w["cooldown"][idx])]
	return ""


static func _weapon_choice(id: String, next_level: int) -> Dictionary:
	var w: Dictionary = WEAPONS[id]
	var is_new := next_level == 1
	var desc := str(w["intro"]) + "\n" + weapon_stats_text(id, next_level)
	if not is_new:
		desc = "下一重：" + weapon_stats_text(id, next_level)
	return {
		"kind": "weapon", "id": id, "name": w["name"], "glyph": w["glyph"], "color": w["color"],
		"current_level": next_level - 1, "next_level": next_level, "max_level": w["max_level"],
		"is_new": is_new, "tag": "新兵器" if is_new else "兵器精进", "desc": desc,
	}


static func _passive_choice(id: String, next_level: int) -> Dictionary:
	var p: Dictionary = PASSIVES[id]
	var is_new := next_level == 1
	return {
		"kind": "passive", "id": id, "name": p["name"], "glyph": p["glyph"], "color": p["color"],
		"current_level": next_level - 1, "next_level": next_level, "max_level": p["max_level"],
		"is_new": is_new, "tag": "新心法" if is_new else "心法精进", "desc": p["desc"],
	}


static func _rest_choice() -> Dictionary:
	return {
		"kind": "rest", "id": "rest", "name": "调息", "glyph": "息", "color": Color("#d8c79d"),
		"current_level": 0, "next_level": 0, "max_level": 0, "is_new": false,
		"tag": "休整", "desc": "恢复 30% 气血，并获得 30 点修为。",
	}


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


## Builds up to three distinct level-up choices. Weapons are weighted up
## while the player owns fewer than two of them, so builds come online early.
static func level_up_choices(weapons: Dictionary, passives: Dictionary, rng: RandomNumberGenerator) -> Array:
	var weapon_opts: Array = []
	var passive_opts: Array = []
	for id in WEAPON_ORDER:
		var wl: int = int(weapons.get(id, 0))
		if wl == 0:
			weapon_opts.append(_weapon_choice(id, 1))
			weapon_opts.append(_weapon_choice(id, 1))
		elif wl < int(WEAPONS[id]["max_level"]):
			weapon_opts.append(_weapon_choice(id, wl + 1))
			if wl >= 2:
				weapon_opts.append(_weapon_choice(id, wl + 1))
	for id in PASSIVE_ORDER:
		var pl: int = int(passives.get(id, 0))
		if pl < int(PASSIVES[id]["max_level"]):
			passive_opts.append(_passive_choice(id, pl + 1))
	_shuffle(weapon_opts, rng)
	_shuffle(passive_opts, rng)
	var result: Array = []
	var seen: Dictionary = {}
	if not weapon_opts.is_empty() and (weapons.size() < 2 or rng.randf() < 0.72):
		_take_unique(weapon_opts, seen, result)
	while result.size() < 3:
		var took: bool = false
		if not weapon_opts.is_empty() and (passive_opts.is_empty() or rng.randf() < 0.52):
			took = _take_unique(weapon_opts, seen, result)
		if not took:
			took = _take_unique(passive_opts, seen, result)
		if not took:
			took = _take_unique(weapon_opts, seen, result)
		if not took:
			break
	if result.is_empty():
		result.append(_rest_choice())
	return result


## Pops the next option that is not already among the chosen three. The
## weighted pools contain intentional duplicates, so repeated ids are skipped.
static func _take_unique(pool: Array, seen: Dictionary, result: Array) -> bool:
	while not pool.is_empty():
		var opt: Dictionary = pool.pop_back()
		var key: String = "%s:%s" % [str(opt["kind"]), str(opt["id"])]
		if seen.has(key):
			continue
		seen[key] = true
		result.append(opt)
		return true
	return false


static func format_time(seconds: float) -> String:
	var total := int(max(0.0, seconds))
	return "%02d:%02d" % [total / 60, total % 60]
