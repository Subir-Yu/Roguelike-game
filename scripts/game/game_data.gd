class_name GameData
extends RefCounted
## Static design data for 《孤刃长夜》. Keeping numbers and copy in one place
## makes balance passes and future data-driven content easy to add.

const RUN_DURATION := 720.0
const FINAL_BOSS_TIME := 660.0
const CAMERA_ZOOM := 2.0
const GROUND_TILE := 64.0

const PLAYER_START_HP := 100.0
const PLAYER_BASE_SPEED := 155.0
const PLAYER_START_PICKUP := 88.0

# ------------------------------------------------------------ build rules
const MAX_WEAPONS := 6
const BASE_LUCK := 5.0
const LUCK_PER_STACK := 8.0
const EVO_CHANCE_BASE := 0.35
const EVO_CHANCE_PER_LUCK := 0.015
const EVO_CHANCE_CAP := 0.95

# ------------------------------------------------------------- meta growth
const ULT_MAX_UPGRADE := 4
const ULT_CHARGE_STEP := 0.25
const ULT_DAMAGE_STEP := 0.30
const ULT_RANGE_STEP := 0.15
const ULT_UPGRADE_BASE_COST := {"charge": 40, "damage": 55, "range": 35}
const ULT_STAT_ORDER: Array[String] = ["charge", "damage", "range"]
const ULT_STAT_NAMES := {"charge": "蓄力", "damage": "伤害", "range": "范围"}
const VICTORY_COIN_BONUS := 60

# ------------------------------------------------------------- projectiles
## kind -> frame directory; ArtRegistry checks ai_generated/<art key>/<frame>.png first.
const PROJECTILE_DIRS := {
	"slash": "res://assets/art/projectiles/moon_slash/frames",
	"needle": "res://assets/art/projectiles/pear_needle/frames",
	"orb": "res://assets/art/projectiles/moon_qi/frames",
	"venom": "res://assets/art/projectiles/poison_dart/frames",
	"fire": "res://assets/art/projectiles/fire_talisman/frames",
	"boomerang": "res://assets/art/projectiles/peach_boomerang/frames",
	"bamboo_sword": "res://assets/art/projectiles/bamboo_sword/frames",
	"enemy_slash": "res://assets/art/projectiles/blood_slash/frames",
}

const PROJECTILE_ART_KEYS := {
	"slash": "projectiles/moon_slash",
	"needle": "projectiles/pear_needle",
	"orb": "projectiles/moon_qi",
	"venom": "projectiles/poison_dart",
	"fire": "projectiles/fire_talisman",
	"boomerang": "projectiles/peach_boomerang",
	"bamboo_sword": "projectiles/bamboo_sword",
	"enemy_slash": "projectiles/blood_slash",
}

# ---------------------------------------------------------------- weapons
## Base weapons in draw order. Evolutions live in WEAPONS too, keyed by their
## own id, with `evolved = true` and `family` pointing at the base mechanic.
const WEAPON_ORDER: Array[String] = [
	"moon_slash", "pear_rain", "moon_ring", "gourd_venom",
	"thunder_seal", "flame_talisman", "bamboo_swords", "peach_boomerang",
	"blood_blade", "coin_darts",
]

const WEAPONS := {
	# ---- 明月斩 → 月蚀天斩（剑心通明）
	"moon_slash": {
		"name": "明月斩", "glyph": "月", "color": Color("#9fd9ec"), "family": "moon_slash", "max_level": 5,
		"cooldown": [0.78, 0.70, 0.62, 0.55, 0.48],
		"damage": [18.0, 25.0, 34.0, 45.0, 60.0],
		"pierce": [2, 3, 3, 4, 5],
		"count": [1, 1, 1, 1, 1], "spread_deg": 0.0,
		"range": 330.0, "speed": 430.0, "life": 0.9, "hit_radius": 15.0,
		"intro": "向最近的敌人斩出月牙刀气。",
		"evolves_to": "moon_eclipse", "evolve_passive": "keen_eye", "evolve_passive_level": 3,
	},
	"moon_eclipse": {
		"name": "月蚀天斩", "glyph": "蚀", "color": Color("#ffe1a0"), "family": "moon_slash", "max_level": 1,
		"evolved": true, "base": "moon_slash",
		"cooldown": [0.36], "damage": [92.0], "pierce": [8],
		"count": [3], "spread_deg": 24.0, "scale": 1.55, "tint": Color("#ffe6b0"),
		"range": 380.0, "speed": 520.0, "life": 0.85, "hit_radius": 19.0,
		"intro": "月蚀吞光阴，残月化作三重天斩。",
		"evolve_passive": "keen_eye", "evolve_passive_level": 3,
	},
	# ---- 梨花针 → 千锋暴雨（疾风诀）
	"pear_rain": {
		"name": "梨花针", "glyph": "针", "color": Color("#c9e6bd"), "family": "pear_rain", "max_level": 5,
		"cooldown": [1.35, 1.25, 1.15, 1.05, 0.95],
		"damage": [11.0, 14.0, 18.0, 23.0, 30.0],
		"pierce": [1, 1, 2, 2, 3],
		"count": [3, 4, 5, 6, 8], "range": 360.0, "speed": 470.0, "spread_deg": 44.0, "life": 0.9, "hit_radius": 10.0,
		"intro": "扇形齐发梨花针，针针透骨。",
		"evolves_to": "pear_storm", "evolve_passive": "swift_blade", "evolve_passive_level": 3,
	},
	"pear_storm": {
		"name": "千锋暴雨", "glyph": "雨", "color": Color("#e9f7c4"), "family": "pear_rain", "max_level": 1,
		"evolved": true, "base": "pear_rain",
		"cooldown": [0.72], "damage": [44.0], "pierce": [5],
		"count": [18], "range": 390.0, "speed": 500.0, "spread_deg": 200.0, "life": 0.85, "hit_radius": 12.0,
		"scale": 1.35, "tint": Color("#ecffd0"),
		"intro": "千锋化雨，漫天梨花无孔不入。",
		"evolve_passive": "swift_blade", "evolve_passive_level": 3,
	},
	# ---- 月华环 → 太阴星环（聚灵诀）
	"moon_ring": {
		"name": "月华环", "glyph": "华", "color": Color("#8fd6cd"), "family": "moon_ring", "max_level": 5,
		"cooldown": [2.50, 2.30, 2.10, 1.90, 1.70],
		"damage": [15.0, 20.0, 26.0, 33.0, 42.0],
		"pierce": [2, 3, 3, 4, 5],
		"count": [3, 4, 5, 6, 8], "range": 250.0, "speed": 210.0, "life": 1.7, "hit_radius": 13.0, "spin": 3.5,
		"intro": "月华凝成气旋，向四面八方荡开。",
		"evolves_to": "moon_singularity", "evolve_passive": "spirit_gather", "evolve_passive_level": 3,
	},
	"moon_singularity": {
		"name": "太阴星环", "glyph": "星", "color": Color("#a9f4ff"), "family": "moon_ring", "max_level": 1,
		"evolved": true, "base": "moon_ring",
		"cooldown": [1.15], "damage": [74.0], "pierce": [9],
		"count": [14], "range": 280.0, "speed": 235.0, "life": 2.2, "hit_radius": 17.0, "spin": 4.6,
		"scale": 1.35, "tint": Color("#a9f4ff"),
		"intro": "太阴倒悬，星环如潮卷八方。",
		"evolve_passive": "spirit_gather", "evolve_passive_level": 3,
	},
	# ---- 葫芦瘴 → 无涯瘴海（长春诀）
	"gourd_venom": {
		"name": "葫芦瘴", "glyph": "葫", "color": Color("#b6d56f"), "family": "gourd_venom", "max_level": 5,
		"cooldown": [2.60, 2.40, 2.20, 2.00, 1.80],
		"damage": [8.0, 10.0, 13.0, 17.0, 22.0],
		"radius": [52.0, 58.0, 64.0, 70.0, 78.0],
		"range": 300.0, "speed": 250.0, "duration": 3.8, "tick": 0.45, "hit_radius": 9.0,
		"intro": "掷出毒葫芦，留下一片噬骨瘴气。",
		"evolves_to": "venom_abyss", "evolve_passive": "breath", "evolve_passive_level": 3,
	},
	"venom_abyss": {
		"name": "无涯瘴海", "glyph": "瘴", "color": Color("#9be36d"), "family": "gourd_venom", "max_level": 1,
		"evolved": true, "base": "gourd_venom",
		"cooldown": [1.35], "damage": [44.0], "radius": [118.0],
		"range": 330.0, "speed": 280.0, "duration": 5.0, "tick": 0.35, "hit_radius": 11.0,
		"scale": 1.3, "tint": Color("#a6f06e"),
		"intro": "葫芦倾海，瘴气吞没整片夜色。",
		"evolve_passive": "breath", "evolve_passive_level": 3,
	},
	# ---- 惊雷令 → 九霄雷罚（玄铁护体）
	"thunder_seal": {
		"name": "惊雷令", "glyph": "雷", "color": Color("#b9a7ff"), "family": "thunder_seal", "max_level": 5,
		"cooldown": [2.00, 1.85, 1.70, 1.55, 1.40],
		"damage": [24.0, 32.0, 42.0, 54.0, 68.0],
		"chains": [2, 2, 3, 3, 4], "range": 340.0, "chain_range": 190.0, "jump_falloff": 0.9,
		"intro": "召下一道惊雷，在敌群间连锁跳跃。",
		"evolves_to": "thunder_punish", "evolve_passive": "iron_robe", "evolve_passive_level": 3,
	},
	"thunder_punish": {
		"name": "九霄雷罚", "glyph": "霄", "color": Color("#e0c6ff"), "family": "thunder_seal", "max_level": 1,
		"evolved": true, "base": "thunder_seal",
		"cooldown": [0.85], "damage": [120.0], "chains": [7], "range": 380.0, "chain_range": 230.0, "jump_falloff": 0.92,
		"intro": "九霄雷动，逃窜之敌无所遁形。",
		"evolve_passive": "iron_robe", "evolve_passive_level": 3,
	},
	# ---- 烈阳符 → 赤日焚天（养气诀）
	"flame_talisman": {
		"name": "烈阳符", "glyph": "符", "color": Color("#ffb057"), "family": "flame_talisman", "max_level": 5,
		"cooldown": [2.20, 2.05, 1.90, 1.75, 1.60],
		"damage": [26.0, 34.0, 44.0, 56.0, 70.0],
		"radius": [58.0, 64.0, 70.0, 76.0, 84.0],
		"burn": [6.0, 8.0, 10.0, 13.0, 17.0],
		"burn_duration": [1.8, 1.9, 2.0, 2.1, 2.2], "burn_tick": 0.45,
		"range": 340.0, "speed": 270.0, "hit_radius": 12.0, "tint": Color("#ffb057"),
		"intro": "掷出烈阳符，落点炸开一片灼烧火海。",
		"evolves_to": "sun_blaze", "evolve_passive": "qi_blood", "evolve_passive_level": 3,
	},
	"sun_blaze": {
		"name": "赤日焚天", "glyph": "日", "color": Color("#ffd36b"), "family": "flame_talisman", "max_level": 1,
		"evolved": true, "base": "flame_talisman",
		"cooldown": [0.85], "damage": [150.0], "radius": [132.0],
		"burn": [34.0], "burn_duration": [2.8], "burn_tick": 0.4,
		"range": 370.0, "speed": 300.0, "hit_radius": 16.0, "scale": 1.6, "tint": Color("#ffd36b"),
		"intro": "一符引赤日，焚尽方圆百里邪祟。",
		"evolve_passive": "qi_blood", "evolve_passive_level": 3,
	},
	# ---- 青竹剑阵 → 万竹剑域（踏月步）
	"bamboo_swords": {
		"name": "青竹剑阵", "glyph": "竹", "color": Color("#7fd0a0"), "family": "bamboo_swords", "max_level": 5,
		"cooldown": [4.2, 4.0, 3.8, 3.6, 3.4],
		"damage": [18.0, 24.0, 32.0, 42.0, 55.0],
		"count": [2, 2, 3, 3, 4], "orbit_radius": [70.0, 74.0, 78.0, 82.0, 88.0],
		"life": [3.2, 3.2, 3.2, 3.2, 3.2], "orbit_speed": [2.2, 2.4, 2.6, 2.8, 3.0],
		"rehit_cd": 0.55, "hit_radius": 18.0, "range": 440.0, "scale": 0.95, "tint": Color("#9bf0b8"),
		"intro": "召青竹剑影环绕周身，持续斩击靠近的敌人。",
		"evolves_to": "bamboo_domain", "evolve_passive": "light_step", "evolve_passive_level": 3,
	},
	"bamboo_domain": {
		"name": "万竹剑域", "glyph": "域", "color": Color("#b2f2c4"), "family": "bamboo_swords", "max_level": 1,
		"evolved": true, "base": "bamboo_swords",
		"cooldown": [2.5], "damage": [82.0], "count": [6], "orbit_radius": [114.0],
		"life": [3.2], "orbit_speed": [3.5], "rehit_cd": 0.42, "hit_radius": 24.0, "range": 480.0,
		"scale": 1.25, "tint": Color("#c8ffd8"),
		"intro": "万竹听令，剑域之中片叶皆兵。",
		"evolve_passive": "light_step", "evolve_passive_level": 3,
	},
	# ---- 桃花飞旋镖 → 落樱风暴（福缘）
	"peach_boomerang": {
		"name": "桃花飞旋镖", "glyph": "镖", "color": Color("#ff9ec2"), "family": "peach_boomerang", "max_level": 5,
		"cooldown": [1.80, 1.70, 1.60, 1.50, 1.40],
		"damage": [16.0, 22.0, 30.0, 39.0, 50.0],
		"count": [2, 2, 3, 3, 4], "pierce": [4, 4, 5, 5, 6],
		"range": 320.0, "speed": 380.0, "spread_deg": 34.0, "hit_radius": 16.0,
		"spin": 13.0, "scale": 0.85, "tint": Color("#ffb7d5"),
		"intro": "掷出桃花镖，去而折返，往复穿敌。",
		"evolves_to": "blossom_gale", "evolve_passive": "lucky_star", "evolve_passive_level": 3,
	},
	"blossom_gale": {
		"name": "落樱风暴", "glyph": "樱", "color": Color("#ffd0e0"), "family": "peach_boomerang", "max_level": 1,
		"evolved": true, "base": "peach_boomerang",
		"cooldown": [0.72], "damage": [88.0], "count": [8], "pierce": [9],
		"range": 360.0, "speed": 430.0, "radial": true, "hit_radius": 20.0,
		"spin": 16.0, "scale": 1.25, "tint": Color("#ffd6e6"),
		"intro": "落樱化刃，旋风过处芳华成杀。",
		"evolve_passive": "lucky_star", "evolve_passive_level": 3,
	},
	# ---- 血饮刀 → 血河饮夜（饮血诀）
	"blood_blade": {
		"name": "血饮刀", "glyph": "血", "color": Color("#e56f6f"), "family": "moon_slash", "max_level": 5,
		"cooldown": [0.95, 0.86, 0.77, 0.69, 0.62],
		"damage": [26.0, 35.0, 46.0, 60.0, 78.0],
		"pierce": [2, 3, 3, 4, 5],
		"count": [1, 1, 1, 1, 1], "spread_deg": 0.0,
		"range": 300.0, "speed": 420.0, "life": 0.9, "hit_radius": 17.0,
		"intro": "以血养刃，斩出沉猛的血色刀气。",
		"evolves_to": "blood_river", "evolve_passive": "soul_siphon", "evolve_passive_level": 3,
	},
	"blood_river": {
		"name": "血河饮夜", "glyph": "河", "color": Color("#ff8f86"), "family": "moon_slash", "max_level": 1,
		"evolved": true, "base": "blood_blade",
		"cooldown": [0.50], "damage": [105.0], "pierce": [10],
		"count": [4], "spread_deg": 30.0, "scale": 1.55, "tint": Color("#ff9e9e"),
		"range": 380.0, "speed": 500.0, "life": 0.86, "hit_radius": 20.0,
		"intro": "血河倒卷，四道赤刃饮尽长夜。",
		"evolve_passive": "soul_siphon", "evolve_passive_level": 3,
	},
	# ---- 金钱镖 → 金玉满堂（聚宝诀）
	"coin_darts": {
		"name": "金钱镖", "glyph": "钱", "color": Color("#ffd36b"), "family": "peach_boomerang", "max_level": 5,
		"cooldown": [1.50, 1.40, 1.30, 1.20, 1.10],
		"damage": [14.0, 19.0, 25.0, 33.0, 43.0],
		"count": [2, 3, 3, 4, 5], "pierce": [3, 4, 4, 5, 5],
		"range": 330.0, "speed": 400.0, "spread_deg": 38.0, "hit_radius": 14.0,
		"spin": 15.0, "scale": 0.85, "tint": Color("#ffe08a"),
		"intro": "掷出金钱镖，叮当作响，去而复返。",
		"evolves_to": "money_storm", "evolve_passive": "gilded_luck", "evolve_passive_level": 3,
	},
	"money_storm": {
		"name": "金玉满堂", "glyph": "满", "color": Color("#ffe7a0"), "family": "peach_boomerang", "max_level": 1,
		"evolved": true, "base": "coin_darts",
		"cooldown": [0.68], "damage": [82.0], "count": [10], "pierce": [8],
		"range": 370.0, "speed": 450.0, "radial": true, "hit_radius": 18.0,
		"spin": 18.0, "scale": 1.25, "tint": Color("#ffe5a0"),
		"intro": "铜钱化雨，金玉满堂处，宵小无所遁形。",
		"evolve_passive": "gilded_luck", "evolve_passive_level": 3,
	},
}

# --------------------------------------------------------------- passives
const PASSIVE_ORDER: Array[String] = [
	"qi_blood", "light_step", "iron_robe", "keen_eye",
	"spirit_gather", "breath", "swift_blade", "lucky_star",
	"gilded_luck", "soul_siphon",
]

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
	"lucky_star": {"name": "福缘", "glyph": "福", "color": Color("#ffd77a"), "max_level": 5,
		"desc": "幸运 +8。幸运越高，越容易刷出可合成神兵的武器与机缘。"},
	"gilded_luck": {"name": "聚宝诀", "glyph": "宝", "color": Color("#ffd66b"), "max_level": 5,
		"desc": "金币获取 +20%，幸运 +4。"},
	"soul_siphon": {"name": "饮血诀", "glyph": "噬", "color": Color("#e37777"), "max_level": 5,
		"desc": "所有伤害 +5%，每次击杀恢复 0.15 点气血。"},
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
		"ranged": true, "attack_range": 178.0, "keep_distance": 135.0, "cast_cd": 3.8, "projectile_speed": 150.0, "projectile_damage": 9.0,
	},
	# 精英「血刃舞姬」：高速近战，独立帧（与可选角色绯月剑姬共用素材但配色更暗更凶）。
	"blade_dancer": {
		"name": "血刃舞姬", "hp": 42.0, "speed": 92.0, "damage": 10.0, "radius": 13.0, "xp": 9.0, "scale": 1.0,
		"frames": "res://assets/art/characters/blade_dancer/frames",
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 5.0, "loop": true},
			{"name": "move", "prefix": "walk_", "count": 4, "fps": 11.0, "loop": true},
		],
		"move_anim": "move", "sprite_offset_y": -19.0, "contact_cd": 0.75, "boss": false,
	},
	# ---- 三 Boss 分套帧与招式：护法=双刀冲锋；长老=法杖血符弹幕；宗主=大刀冲锋+落地血环
	"boss_guardian": {
		"name": "血衣护法", "hp": 820.0, "speed": 54.0, "damage": 16.0, "radius": 27.0, "xp": 48.0, "scale": 1.05,
		"frames": "res://assets/art/characters/boss_guardian/frames",
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 5.0, "loop": true},
		],
		"move_anim": "idle", "sprite_offset_y": -29.0, "contact_cd": 1.0, "boss": true,
		"cast_anims": [
			{"name": "cast", "files": ["cast_windup", "cast_strike"], "fps": 4.0, "loop": false},
		],
		"pattern": "dash", "preferred": 96.0, "cast_cd": 4.6, "cast_windup": 0.55, "dash_mult": 5.0, "telegraph_color": Color("#ff8a5c"),
	},
	"boss_elder": {
		"name": "血衣长老", "hp": 1900.0, "speed": 56.0, "damage": 19.0, "radius": 28.0, "xp": 76.0, "scale": 1.20,
		"frames": "res://assets/art/characters/boss_elder/frames",
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 5.0, "loop": true},
		],
		"move_anim": "idle", "sprite_offset_y": -29.0, "contact_cd": 1.0, "boss": true,
		"cast_anims": [
			{"name": "cast", "files": ["cast_windup", "cast_strike"], "fps": 4.0, "loop": false},
		],
		"pattern": "barrage", "preferred": 190.0, "cast_cd": 3.2, "cast_windup": 0.62, "retreat_mult": 0.85,
		"volley_count": 5, "volley_spread_deg": 54.0, "projectile_speed": 176.0, "projectile_damage": 14.0, "telegraph_color": Color("#c58cff"),
	},
	"boss_lord": {
		"name": "血衣宗主", "hp": 3600.0, "speed": 58.0, "damage": 22.0, "radius": 34.0, "xp": 120.0, "scale": 1.40,
		"frames": "res://assets/art/characters/boss_lord/frames",
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 5.0, "loop": true},
		],
		"move_anim": "idle", "sprite_offset_y": -29.0, "contact_cd": 1.0, "boss": true,
		"cast_anims": [
			{"name": "cast", "files": ["cast_windup", "cast_strike"], "fps": 4.0, "loop": false},
		],
		"pattern": "overlord", "preferred": 112.0, "cast_cd": 3.7, "cast_windup": 0.5, "dash_mult": 5.2,
		"dash_volley": 6, "projectile_speed": 188.0, "projectile_damage": 13.0, "telegraph_color": Color("#ff5d4d"),
	},
}

## Boss schedule. The last entry must be the final boss.
const BOSS_SCHEDULE := [
	{"time": 180.0, "kind": "boss_guardian", "name": "血衣护法", "hp": 820.0, "scale": 1.05, "damage": 16.0, "speed": 54.0, "final": false, "coins": 25},
	{"time": 420.0, "kind": "boss_elder", "name": "血衣长老", "hp": 1900.0, "scale": 1.20, "damage": 19.0, "speed": 56.0, "final": false, "coins": 40},
	{"time": 660.0, "kind": "boss_lord", "name": "血衣宗主", "hp": 3600.0, "scale": 1.40, "damage": 22.0, "speed": 58.0, "final": true, "coins": 65},
]

# ------------------------------------------------------------- characters
## Selectable heroes. Cosmetic frames plus small stat leans; starting weapon
## comes from here rather than being hard-coded on the Player.
const CHARACTER_ORDER: Array[String] = ["swordsman", "blade_dancer"]
const CHARACTERS := {
	"swordsman": {
		"name": "孤刃客", "title": "守夜剑客", "glyph": "刃", "color": Color("#9fd9ec"), "price": 0,
		"desc": "独行守夜的剑客。气血与身法均衡，初始携带明月斩。",
		"hp": 100.0, "speed": 155.0, "damage_mult": 1.0, "attack_speed_mult": 1.0,
		"pickup_mult": 1.0, "crit_bonus": 0.0, "luck_bonus": 0.0, "start_weapon": "moon_slash",
		"frames": "res://assets/art/characters/swordsman/frames", "art_key": "characters/swordsman",
		"sprite_offset_y": -19.0, "sprite_scale": 1.0,
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 5.0, "loop": true},
			{"name": "run", "prefix": "walk_", "count": 4, "fps": 11.0, "loop": true},
		],
		"idle_anim": "idle", "move_anim": "run",
	},
	"blade_dancer": {
		"name": "绯月剑姬", "title": "飞花剑姬", "glyph": "绯", "color": Color("#ff9ec2"), "price": 180,
		"desc": "身法轻盈的飞花剑姬。攻速更快、气血清薄，初始携带桃花飞旋镖。",
		"hp": 82.0, "speed": 172.0, "damage_mult": 1.0, "attack_speed_mult": 1.12,
		"pickup_mult": 1.05, "crit_bonus": 0.05, "luck_bonus": 4.0, "start_weapon": "peach_boomerang",
		"frames": "res://assets/art/characters/blade_dancer/frames", "art_key": "characters/blade_dancer",
		"sprite_offset_y": -19.0, "sprite_scale": 1.0,
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 5.0, "loop": true},
			{"name": "run", "prefix": "walk_", "count": 4, "fps": 11.0, "loop": true},
		],
		"idle_anim": "idle", "move_anim": "run",
	},
}

# --------------------------------------------------------------- ultimates
## Coin-upgraded active skills. 孤月斩 is the starter ultimate owned by every
## profile; 赤霄敕 and 万剑归宗 are purchased later in the study.
const ULT_ORDER: Array[String] = ["lone_moon", "sunfire_edict", "myriad_swords"]
const ULTIMATES := {
	"lone_moon": {
		"name": "孤月斩", "glyph": "月", "color": Color("#ffe7a8"), "price": 0,
		"tag": "月华 · 环身爆斩",
		"desc": "圆月一瞬，斩尽身周所有敌人。",
		"base_damage": 95.0, "base_radius": 260.0, "pulses": 1, "interval": 1.0, "duration": 0.0,
		"vfx": "moon", "sfx": "ultimate_cast",
	},
	"sunfire_edict": {
		"name": "赤霄敕", "glyph": "焚", "color": Color("#ffb057"), "price": 220,
		"tag": "赤霄 · 焚野连爆",
		"desc": "赤霄敕令落下，一息半内四度焚尽身周妖氛。",
		"base_damage": 58.0, "base_radius": 315.0, "pulses": 4, "interval": 0.4, "duration": 1.6,
		"vfx": "fire", "sfx": "ultimate_sunfire",
	},
	"myriad_swords": {
		"name": "万剑归宗", "glyph": "宗", "color": Color("#a9f4ff"), "price": 320,
		"tag": "万剑 · 金雨绵延",
		"desc": "剑意化雨，两息半间万剑轮转，寸草不生。",
		"base_damage": 34.0, "base_radius": 280.0, "pulses": 10, "interval": 0.25, "duration": 2.5,
		"vfx": "sword", "sfx": "ultimate_myriad",
	},
}

const CHARACTER_DEFAULT := "swordsman"
const ULTIMATE_DEFAULT := "lone_moon"


static func character_cfg(id: String) -> Dictionary:
	if CHARACTERS.has(id):
		return CHARACTERS[id]
	return CHARACTERS[CHARACTER_DEFAULT]


static func ultimate_cfg(id: String) -> Dictionary:
	if ULTIMATES.has(id):
		return ULTIMATES[id]
	return {}


static func ultimate_price(id: String) -> int:
	return int(ultimate_cfg(id).get("price", 0))


static func character_price(id: String) -> int:
	return int(character_cfg(id).get("price", 0))


static func ult_stat_multiplier(stat: String, level: int) -> float:
	match stat:
		"charge":
			return 1.0 + ULT_CHARGE_STEP * clampi(level, 0, ULT_MAX_UPGRADE)
		"damage":
			return 1.0 + ULT_DAMAGE_STEP * clampi(level, 0, ULT_MAX_UPGRADE)
		"range":
			return 1.0 + ULT_RANGE_STEP * clampi(level, 0, ULT_MAX_UPGRADE)
	return 1.0


## Cost to go from `current_level` to `current_level + 1`; 0 when maxed.
static func ult_upgrade_cost(id: String, stat: String, current_level: int) -> int:
	if not ULTIMATES.has(id) or not ULT_UPGRADE_BASE_COST.has(stat):
		return 0
	if current_level >= ULT_MAX_UPGRADE:
		return 0
	return int(ULT_UPGRADE_BASE_COST[stat]) * (clampi(current_level, 0, ULT_MAX_UPGRADE) + 1)


static func ult_damage_per_pulse(id: String, level: int) -> float:
	return float(ultimate_cfg(id).get("base_damage", 0.0)) * ult_stat_multiplier("damage", level)


static func ult_radius(id: String, level: int) -> float:
	return float(ultimate_cfg(id).get("base_radius", 0.0)) * ult_stat_multiplier("range", level)


static func ult_stat_text(id: String, stat: String, level: int) -> String:
	var cfg := ultimate_cfg(id)
	if cfg.is_empty():
		return ""
	match stat:
		"charge":
			return "蓄力速度 ×%.2f" % ult_stat_multiplier("charge", level)
		"damage":
			return "每段伤害 %d" % int(round(ult_damage_per_pulse(id, level)))
		"range":
			return "作用半径 %d" % int(round(ult_radius(id, level)))
	return ""


# ------------------------------------------------------------ stat helpers
static func weapon_stat(id: String, key: String, level: int, fallback = 0.0):
	var w: Dictionary = WEAPONS[id]
	var max_lvl: int = maxi(1, int(w.get("max_level", 1)))
	var idx: int = clampi(level - 1, 0, max_lvl - 1)
	var v = w.get(key, fallback)
	if v is Array:
		if v.is_empty():
			return fallback
		return v[clampi(idx, 0, v.size() - 1)]
	return v


static func evolution_chance(luck: float) -> float:
	return clampf(EVO_CHANCE_BASE + luck * EVO_CHANCE_PER_LUCK, 0.0, EVO_CHANCE_CAP)


static func evolution_for(base_id: String) -> String:
	return str(WEAPONS[base_id].get("evolves_to", ""))


# ------------------------------------------------------------ weapon text
static func weapon_stats_text(id: String, level: int) -> String:
	var family: String = str(WEAPONS[id]["family"])
	var cd: float = float(weapon_stat(id, "cooldown", level, 1.0))
	var dmg: float = float(weapon_stat(id, "damage", level, 0.0))
	match family:
		"moon_slash":
			var cnt: int = int(weapon_stat(id, "count", level, 1))
			if cnt > 1:
				return "月刃 %d 道 • 伤害 %d • 贯穿 %d • 间隔 %.2f 秒" % [cnt, int(dmg), int(weapon_stat(id, "pierce", level, 1)), cd]
			return "伤害 %d • 贯穿 %d • 间隔 %.2f 秒" % [int(dmg), int(weapon_stat(id, "pierce", level, 1)), cd]
		"pear_rain":
			return "梨花针 %d 枚 • 每枚伤害 %d • 贯穿 %d • 间隔 %.2f 秒" % [int(weapon_stat(id, "count", level, 3)), int(dmg), int(weapon_stat(id, "pierce", level, 1)), cd]
		"moon_ring":
			return "月华气旋 %d 枚 • 伤害 %d • 贯穿 %d • 间隔 %.2f 秒" % [int(weapon_stat(id, "count", level, 3)), int(dmg), int(weapon_stat(id, "pierce", level, 1)), cd]
		"gourd_venom":
			return "毒池半径 %d • 每跳伤害 %d • 间隔 %.2f 秒" % [int(weapon_stat(id, "radius", level, 60)), int(dmg), cd]
		"thunder_seal":
			return "连锁 %d 目标 • 伤害 %d • 间隔 %.2f 秒" % [int(weapon_stat(id, "chains", level, 2)) + 1, int(dmg), cd]
		"flame_talisman":
			return "爆炸半径 %d • 伤害 %d • 灼烧 %d/跳 • 间隔 %.2f 秒" % [int(weapon_stat(id, "radius", level, 60)), int(dmg), int(weapon_stat(id, "burn", level, 8)), cd]
		"bamboo_swords":
			return "剑影 %d 道 • 伤害 %d • 环绕半径 %d • 间隔 %.2f 秒" % [int(weapon_stat(id, "count", level, 2)), int(dmg), int(weapon_stat(id, "orbit_radius", level, 70)), cd]
		"peach_boomerang":
			return "飞旋镖 %d 枚 • 伤害 %d • 贯穿 %d • 间隔 %.2f 秒" % [int(weapon_stat(id, "count", level, 2)), int(dmg), int(weapon_stat(id, "pierce", level, 4)), cd]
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
		"is_new": is_new, "is_evolution": false, "art_key": id, "family": w["family"],
		"tag": "新兵器" if is_new else "兵器精进", "desc": desc,
	}


static func _evolution_choice(base_id: String, evo_id: String, passive_id: String, passive_level: int) -> Dictionary:
	var base: Dictionary = WEAPONS[base_id]
	var evo: Dictionary = WEAPONS[evo_id]
	var p: Dictionary = PASSIVES[passive_id]
	var ingredient: String = "%s·五重  +  %s·第 %d 重" % [str(base["name"]), str(p["name"]), passive_level]
	return {
		"kind": "weapon", "id": evo_id, "name": evo["name"], "glyph": evo["glyph"], "color": evo["color"],
		"current_level": 1, "next_level": 1, "max_level": 1, "is_new": false, "is_evolution": true,
		"replaces": base_id, "art_key": evo_id, "family": evo["family"], "tag": "神兵合成",
		"ingredient_text": ingredient,
		"desc": "配方：%s\n%s" % [ingredient, weapon_stats_text(evo_id, 1)],
	}


static func _passive_choice(id: String, next_level: int) -> Dictionary:
	var p: Dictionary = PASSIVES[id]
	var is_new := next_level == 1
	return {
		"kind": "passive", "id": id, "name": p["name"], "glyph": p["glyph"], "color": p["color"],
		"current_level": next_level - 1, "next_level": next_level, "max_level": p["max_level"],
		"is_new": is_new, "tag": "新心法" if is_new else "心法精进", "art_key": id, "desc": p["desc"],
	}


static func _rest_choice() -> Dictionary:
	return {
		"kind": "rest", "id": "rest", "name": "调息", "glyph": "息", "color": Color("#d8c79d"),
		"current_level": 0, "next_level": 0, "max_level": 0, "is_new": false, "art_key": "rest",
		"tag": "休整", "desc": "恢复 30% 气血，并获得 30 点修为。",
	}


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


## Builds up to three distinct level-up choices.
## Luck does two things:
## 1. It raises the chance that a ready weapon+passive fusion (weapon lv5 +
##    its catalyst passive lv3) appears as a "神兵合成" card.
## 2. It increases the draw weight of weapons whose catalyst passive is already
##    owned, so higher luck makes fusable weapons appear far more often.
static func level_up_choices(weapons: Dictionary, passives: Dictionary, rng: RandomNumberGenerator, luck: float = BASE_LUCK) -> Array:
	var result: Array = []
	var seen: Dictionary = {}

	# 1) ready evolutions roll against luck; successful rolls are guaranteed a slot.
	var evo_opts: Array = []
	for base_id in WEAPON_ORDER:
		var base: Dictionary = WEAPONS[base_id]
		var evo_id: String = str(base.get("evolves_to", ""))
		if evo_id == "" or weapons.has(evo_id):
			continue
		if int(weapons.get(base_id, 0)) < int(base["max_level"]):
			continue
		var pid: String = str(base.get("evolve_passive", ""))
		var req: int = int(base.get("evolve_passive_level", 3))
		var pl: int = int(passives.get(pid, 0))
		if pl < req:
			continue
		if rng.randf() <= evolution_chance(luck):
			evo_opts.append(_evolution_choice(base_id, evo_id, pid, pl))
	_shuffle(evo_opts, rng)
	while result.size() < 3 and not evo_opts.is_empty():
		var evo_choice: Dictionary = evo_opts.pop_back()
		var evo_key: String = "weapon:%s" % str(evo_choice["id"])
		seen[evo_key] = true
		result.append(evo_choice)

	# 2) weighted weapon upgrades / new weapons.
	var weapon_opts: Array = []
	var can_add_weapon: bool = weapons.size() < MAX_WEAPONS
	for base_id in WEAPON_ORDER:
		var w: Dictionary = WEAPONS[base_id]
		var evo_id: String = str(w.get("evolves_to", ""))
		if evo_id != "" and weapons.has(evo_id):
			continue
		var wl: int = int(weapons.get(base_id, 0))
		if wl == 0:
			if not can_add_weapon:
				continue
			# 前期牌池给新兵器一点曝光；手里已有两把后，把位置让给升阶和催化心法。
			var copies: int = 2 if weapons.size() < 2 else 1
			var catalyst: String = str(w.get("evolve_passive", ""))
			if int(passives.get(catalyst, 0)) > 0:
				# Lucky draws surface weapons that can fuse with the items already owned.
				copies += int(round(luck * 0.08))
			for _k in range(copies):
				weapon_opts.append(_weapon_choice(base_id, 1))
		elif wl < int(w["max_level"]):
			var copies2: int = 3 if wl >= 2 else 2
			for _k in range(copies2):
				weapon_opts.append(_weapon_choice(base_id, wl + 1))

	# 3) passives; catalysts for owned weapons get extra copies scaled by luck.
	var passive_opts: Array = []
	for pid in PASSIVE_ORDER:
		var p: Dictionary = PASSIVES[pid]
		var pl: int = int(passives.get(pid, 0))
		if pl >= int(p["max_level"]):
			continue
		var copies: int = 1
		for base_id in WEAPON_ORDER:
			var w: Dictionary = WEAPONS[base_id]
			var evo_id: String = str(w.get("evolves_to", ""))
			if str(w.get("evolve_passive", "")) != pid:
				continue
			if int(weapons.get(base_id, 0)) > 0 and (evo_id == "" or not weapons.has(evo_id)) and pl < int(w.get("evolve_passive_level", 3)):
				var wl: int = int(weapons.get(base_id, 0))
				# 五重兵器的对应心法会显著更常出现，免得凑齐材料却迟迟刷不到另一半。
				var focus: int = 3 if wl >= int(w["max_level"]) else (1 if wl >= 3 else 0)
				copies = maxi(copies, 1 + int(floor(luck / 18.0)) + focus)
		for _k in range(copies):
			passive_opts.append(_passive_choice(pid, pl + 1))

	_shuffle(weapon_opts, rng)
	_shuffle(passive_opts, rng)
	var first_fill: bool = result.is_empty() and not weapon_opts.is_empty() and (weapons.size() < 2 or rng.randf() < 0.72)
	while result.size() < 3:
		var took: bool = false
		var want_weapon: bool = first_fill or (not weapon_opts.is_empty() and (passive_opts.is_empty() or rng.randf() < 0.52))
		first_fill = false
		if want_weapon:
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
