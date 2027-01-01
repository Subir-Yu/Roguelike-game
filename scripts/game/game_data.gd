class_name GameData
extends RefCounted
## Static design data for 《孤刃长夜》. Keeping numbers and copy in one place
## makes balance passes and future data-driven content easy to add.

const RUN_DURATION := 1800.0
const FINAL_BOSS_TIME := 1620.0
const CAMERA_ZOOM := 1.5
const GROUND_TILE := 64.0

# ------------------------------------------------------- bamboo-night river
## 第一张地图的河流 / 木桥几何：场景绘制、实体通行与地图标记共用这一份定义。
const RIVER_BASE_X := 430.0
## 水面碰撞半宽：主角 / 敌人脚底中心到河心线的禁入距离（再叠加自身半径）。
const RIVER_SOLID_HALF := 58.0
## 河面着色器水面半宽与两岸外缘半宽（RiverLayer / 地图标记 / 地物避让共用）。
const RIVER_WATER_HALF := 62.0
const RIVER_VISUAL_HALF := 124.0
## 主桥位于官道与河心线的交点附近；其余木桥沿河每隔 BRIDGE_SPACING 建一座。
const BRIDGE_ANCHOR_Y := 92.9
const BRIDGE_SPACING := 640.0
const BRIDGE_HALF_LENGTH := 150.0
const BRIDGE_DRAW_HALF_HEIGHT := 40.0
const BRIDGE_WALK_HALF_WIDTH := 22.0


static func river_x(y: float) -> float:
	return RIVER_BASE_X + sin(y / 220.0) * 70.0 + sin(y / 85.0 + 0.7) * 16.0


static func nearest_bridge_y(y: float) -> float:
	return BRIDGE_ANCHOR_Y + roundf((y - BRIDGE_ANCHOR_Y) / BRIDGE_SPACING) * BRIDGE_SPACING


static func bridges_in_range(y0: float, y1: float) -> Array[float]:
	var out: Array[float] = []
	var k: int = int(floor((y0 - BRIDGE_ANCHOR_Y) / BRIDGE_SPACING)) - 1
	while true:
		var by: float = BRIDGE_ANCHOR_Y + float(k) * BRIDGE_SPACING
		if by > y1:
			break
		if by >= y0:
			out.append(by)
		k += 1
	return out


static func is_on_bridge(pos: Vector2) -> bool:
	var by: float = nearest_bridge_y(pos.y)
	return absf(pos.y - by) <= BRIDGE_WALK_HALF_WIDTH and absf(pos.x - river_x(by)) <= BRIDGE_HALF_LENGTH

## 土路在桥面附近拉平到桥心高度，两侧平滑接回自然弯道，避免斜穿桥面造成“路没接上桥”的错位。
const ROAD_BRIDGE_FADE := 360.0

static func road_base_y(x: float) -> float:
	return sin(x / 260.0) * 90.0 + sin(x / 90.0 + 1.3) * 20.0

static func road_bridge_cx() -> float:
	return river_x(BRIDGE_ANCHOR_Y)

static func road_y(x: float) -> float:
	var base: float = road_base_y(x)
	var dist: float = absf(x - road_bridge_cx())
	var w: float = smoothstep(BRIDGE_HALF_LENGTH, BRIDGE_HALF_LENGTH + ROAD_BRIDGE_FADE, dist)
	return lerpf(BRIDGE_ANCHOR_Y, base, w)

const PLAYER_START_HP := 100.0
const PLAYER_BASE_SPEED := 145.0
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
const VICTORY_COIN_BONUS := 15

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
	"blood_blade", "coin_darts", "war_hammer", "twin_fangs",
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
		"count": [2, 3, 4, 5, 6], "orbit_radius": [70.0, 74.0, 78.0, 82.0, 88.0],
		"life": [3.2, 3.2, 3.2, 3.2, 3.2], "orbit_speed": [2.2, 2.4, 2.6, 2.8, 3.0],
		"rehit_cd": 0.55, "hit_radius": 18.0, "range": 440.0, "scale": 0.95, "tint": Color("#9bf0b8"),
		"intro": "召青竹剑影环绕周身，持续斩击靠近的敌人。",
		"evolves_to": "bamboo_domain", "evolve_passive": "light_step", "evolve_passive_level": 3,
	},
	"bamboo_domain": {
		"name": "万竹剑域", "glyph": "域", "color": Color("#b2f2c4"), "family": "bamboo_swords", "max_level": 1,
		"evolved": true, "base": "bamboo_swords",
		"cooldown": [2.5], "damage": [82.0], "count": [8], "orbit_radius": [114.0],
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
	# ---- 镇岳锤 → 崩天巨锤（玄铁护体）· 铁山客专属
	"war_hammer": {
		"name": "镇岳锤", "glyph": "锤", "color": Color("#ffc477"), "family": "war_hammer", "max_level": 5,
		"cooldown": [1.95, 1.80, 1.66, 1.52, 1.38],
		"damage": [44.0, 60.0, 80.0, 106.0, 140.0],
		"radius": [72.0, 78.0, 84.0, 90.0, 98.0],
		"range": 250.0, "tint": Color("#ffcf7a"),
		"intro": "巨锤落地，震伤并击退身周之敌。",
		"evolves_to": "earth_breaker", "evolve_passive": "iron_robe", "evolve_passive_level": 3,
	},
	"earth_breaker": {
		"name": "崩天巨锤", "glyph": "崩", "color": Color("#ffd98f"), "family": "war_hammer", "max_level": 1,
		"evolved": true, "base": "war_hammer",
		"cooldown": [0.92], "damage": [280.0], "radius": [126.0],
		"range": 300.0, "tint": Color("#ffe2a0"),
		"intro": "一锤震裂山河，方圆之内皆为齑粉。",
		"evolve_passive": "iron_robe", "evolve_passive_level": 3,
	},
	# ---- 追魂双匕 → 无影双绝（疾风诀）· 夜枭专属
	"twin_fangs": {
		"name": "追魂双匕", "glyph": "匕", "color": Color("#9db8ff"), "family": "twin_fangs", "max_level": 5,
		"cooldown": [0.46, 0.42, 0.38, 0.34, 0.30],
		"damage": [9.0, 12.0, 16.0, 21.0, 28.0],
		"pierce": [1, 2, 2, 3, 3],
		"count": [2, 2, 3, 3, 4], "spread_deg": 18.0, "range": 240.0, "speed": 500.0, "life": 0.48, "hit_radius": 10.0,
		"scale": 0.8, "tint": Color("#a9c4ff"),
		"intro": "双匕齐出，快若惊雷，贴身短打。",
		"evolves_to": "phantom_reapers", "evolve_passive": "swift_blade", "evolve_passive_level": 3,
	},
	"phantom_reapers": {
		"name": "无影双绝", "glyph": "影", "color": Color("#c2d4ff"), "family": "twin_fangs", "max_level": 1,
		"evolved": true, "base": "twin_fangs",
		"cooldown": [0.16], "damage": [40.0], "pierce": [6],
		"count": [6], "spread_deg": 40.0, "range": 280.0, "speed": 620.0, "life": 0.45, "hit_radius": 12.0,
		"scale": 1.0, "tint": Color("#d6e2ff"),
		"intro": "千影随身，双匕化作风暴，瞬息千刃。",
		"evolve_passive": "swift_blade", "evolve_passive_level": 3,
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
		"desc": "移动速度 +5%。"},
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
	# 中期重甲：高血高甲，靠叠加伤害与破甲兵器应对；护甲随时间线性成长（见 Enemy.setup）。
	"iron_monk": {
		"name": "铁甲护院", "hp": 96.0, "speed": 40.0, "damage": 13.0, "radius": 17.0, "xp": 15.0, "scale": 1.18,
		"frames": "res://assets/art/characters/bandit/frames",
		"anims": [
			{"name": "move", "prefix": "walk_", "count": 4, "fps": 6.0, "loop": true},
		],
		"move_anim": "move", "sprite_offset_y": -19.0, "contact_cd": 1.0, "boss": false,
		"armor": 7.0, "tint": Color(0.72, 0.78, 0.9, 1.0),
	},
	# 中后期远程控制：符弹命中会迟滞侠客身法，逼迫玩家走位而不是站桩。
	"hexer": {
		"name": "寒符弟子", "hp": 46.0, "speed": 50.0, "damage": 10.0, "radius": 15.0, "xp": 13.0, "scale": 1.02,
		"frames": "res://assets/art/characters/monk/frames",
		"anims": [
			{"name": "move", "prefix": "walk_", "count": 4, "fps": 7.0, "loop": true},
		],
		"move_anim": "move", "sprite_offset_y": -19.0, "contact_cd": 1.0, "boss": false,
		"ranged": true, "attack_range": 196.0, "keep_distance": 148.0, "cast_cd": 3.4, "projectile_speed": 142.0, "projectile_damage": 7.0,
		"slow_mult": 0.62, "slow_time": 2.2, "tint": Color(0.66, 0.82, 1.0, 1.0),
	},
	# ---- 六名 Boss：独立美术目录（72×88 像素，4 帧待机 + 每招专属动作帧）
	# ---- 招式全部由 "moves" 数据驱动：dash 直线冲锋 / cone 近身扇形斩 / self_aoe 贴身爆发 /
	# ---- circle 锁定落点 / zones 连锁地裂 / fan 扇形弹幕 / ring_shot 环形弹幕。
	# ---- 每个伤害区都先在地面画出红色预警，涨满后才会结算（见 telegraph.gd）。
	"boss_guardian": {
		"name": "血衣护法", "hp": 1150.0, "speed": 54.0, "damage": 16.0, "radius": 27.0, "xp": 48.0, "scale": 1.05,
		"frames": "res://assets/art/characters/boss_guardian/frames",
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 4, "fps": 6.0, "loop": true},
			{"name": "hit", "prefix": "hit_", "count": 3, "fps": 14.0, "loop": false},
			{"name": "death", "prefix": "death_", "count": 6, "fps": 10.0, "loop": false},
		],
		"move_anim": "idle", "sprite_offset_y": -44.0, "contact_cd": 1.0, "boss": true,
		"attack_anims": [
			{"name": "dash", "prefix": "dash_", "count": 4, "fps": 11.0, "loop": false},
			{"name": "slash", "prefix": "slash_", "count": 3, "fps": 8.0, "loop": false},
			{"name": "spin", "prefix": "spin_", "count": 4, "fps": 10.0, "loop": false},
			{"name": "cast", "prefix": "cast_", "count": 4, "fps": 8.0, "loop": false},
			{"name": "slam", "prefix": "slam_", "count": 4, "fps": 9.0, "loop": false},
		],
		"preferred": 92.0, "kite": false, "opener_delay": 1.1, "telegraph_color": Color("#ff8a5c"),
		"moves": [
			{"id": "shadow_dash", "type": "dash", "anim": "dash", "windup": 0.78, "length": 330.0, "width": 76.0, "dash_time": 0.4, "dash_mult": 5.0, "damage_mult": 1.2, "cd": 1.25, "weight": 2.2, "min_range": 70.0, "max_range": 460.0},
			{"id": "twin_slash", "type": "cone", "anim": "slash", "windup": 0.6, "half_angle": 58.0, "length": 165.0, "damage_mult": 1.1, "cd": 0.85, "weight": 3.0, "min_range": 0.0, "max_range": 175.0},
			{"id": "whirl_blades", "type": "self_aoe", "anim": "spin", "windup": 0.9, "radius": 150.0, "damage_mult": 1.2, "cd": 2.0, "weight": 2.0, "min_range": 0.0, "max_range": 195.0},
			{"id": "blade_wave", "type": "fan", "anim": "cast", "windup": 0.62, "count": 4, "spread": 56.0, "speed": 190.0, "damage_mult": 0.85, "cd": 1.6, "weight": 2.4, "min_range": 130.0, "max_range": 460.0},
			{"id": "blood_rush", "type": "zones", "anim": "slam", "windup": 0.55, "zones": [
				{"offset": Vector2(0, 0), "radius": 82.0, "delay": 0.55},
				{"offset": Vector2(-118, 36), "radius": 82.0, "delay": 0.85},
				{"offset": Vector2(118, 36), "radius": 82.0, "delay": 1.1},
			], "damage_mult": 1.1, "cd": 2.4, "weight": 1.6, "min_range": 110.0, "max_range": 430.0, "execution_only": true},
		],
	},
	"boss_elder": {
		"name": "血衣长老", "hp": 3000.0, "speed": 56.0, "damage": 19.0, "radius": 28.0, "xp": 76.0, "scale": 1.20,
		"frames": "res://assets/art/characters/boss_elder/frames",
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 4, "fps": 6.0, "loop": true},
			{"name": "hit", "prefix": "hit_", "count": 3, "fps": 14.0, "loop": false},
			{"name": "death", "prefix": "death_", "count": 6, "fps": 10.0, "loop": false},
		],
		"move_anim": "idle", "sprite_offset_y": -44.0, "contact_cd": 1.0, "boss": true,
		"attack_anims": [
			{"name": "dash", "prefix": "dash_", "count": 4, "fps": 11.0, "loop": false},
			{"name": "slash", "prefix": "slash_", "count": 3, "fps": 8.0, "loop": false},
			{"name": "spin", "prefix": "spin_", "count": 4, "fps": 10.0, "loop": false},
			{"name": "cast", "prefix": "cast_", "count": 4, "fps": 8.0, "loop": false},
			{"name": "slam", "prefix": "slam_", "count": 4, "fps": 9.0, "loop": false},
		],
		"preferred": 195.0, "kite": true, "retreat_mult": 0.85, "opener_delay": 1.3, "telegraph_color": Color("#c58cff"),
		"moves": [
			{"id": "talisman_fan", "type": "fan", "anim": "cast", "windup": 0.68, "count": 4, "spread": 58.0, "speed": 178.0, "damage_mult": 0.85, "cd": 1.6, "weight": 2.6, "min_range": 110.0, "max_range": 480.0},
			{"id": "curse_bloom", "type": "circle", "anim": "cast", "windup": 0.95, "radius": 96.0, "damage_mult": 1.3, "cd": 1.4, "weight": 2.2, "min_range": 0.0, "max_range": 480.0},
			{"id": "blood_cocoon", "type": "self_aoe", "anim": "spin", "windup": 0.92, "radius": 165.0, "damage_mult": 1.15, "cd": 2.2, "weight": 2.0, "min_range": 0.0, "max_range": 210.0},
			{"id": "soul_palm", "type": "cone", "anim": "slash", "windup": 0.58, "half_angle": 50.0, "length": 152.0, "damage_mult": 1.1, "cd": 0.8, "weight": 1.9, "min_range": 0.0, "max_range": 165.0},
			{"id": "blood_array", "type": "zones", "anim": "slam", "windup": 0.6, "zones": [
				{"offset": Vector2(0, 0), "radius": 74.0, "delay": 0.55},
				{"offset": Vector2(-108, -30), "radius": 70.0, "delay": 0.8},
				{"offset": Vector2(108, -30), "radius": 70.0, "delay": 0.95},
				{"offset": Vector2(-70, 90), "radius": 70.0, "delay": 1.15},
				{"offset": Vector2(70, 90), "radius": 70.0, "delay": 1.35},
			], "damage_mult": 1.0, "cd": 2.6, "weight": 1.8, "min_range": 100.0, "max_range": 470.0, "execution_only": true},
		],
	},
	"boss_lord": {
		"name": "血衣宗主", "hp": 8400.0, "speed": 58.0, "damage": 22.0, "radius": 34.0, "xp": 120.0, "scale": 1.40,
		"frames": "res://assets/art/characters/boss_lord/frames",
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 4, "fps": 6.0, "loop": true},
			{"name": "hit", "prefix": "hit_", "count": 3, "fps": 14.0, "loop": false},
			{"name": "death", "prefix": "death_", "count": 6, "fps": 10.0, "loop": false},
		],
		"move_anim": "idle", "sprite_offset_y": -44.0, "contact_cd": 1.0, "boss": true,
		"attack_anims": [
			{"name": "dash", "prefix": "dash_", "count": 4, "fps": 11.0, "loop": false},
			{"name": "slash", "prefix": "slash_", "count": 3, "fps": 8.0, "loop": false},
			{"name": "spin", "prefix": "spin_", "count": 4, "fps": 10.0, "loop": false},
			{"name": "cast", "prefix": "cast_", "count": 4, "fps": 8.0, "loop": false},
			{"name": "slam", "prefix": "slam_", "count": 4, "fps": 9.0, "loop": false},
		],
		"preferred": 106.0, "kite": false, "opener_delay": 1.25, "telegraph_color": Color("#ff5d4d"),
		"moves": [
			{"id": "titan_charge", "type": "dash", "anim": "dash", "windup": 0.86, "length": 400.0, "width": 92.0, "dash_time": 0.46, "dash_mult": 5.2, "damage_mult": 1.3, "after_nova": true, "after_radius": 135.0, "after_delay": 0.65, "after_damage_mult": 0.85, "cd": 1.9, "weight": 2.3, "min_range": 90.0, "max_range": 520.0},
			{"id": "cleave", "type": "cone", "anim": "slash", "windup": 0.76, "half_angle": 68.0, "length": 195.0, "damage_mult": 1.3, "cd": 1.2, "weight": 2.8, "min_range": 0.0, "max_range": 205.0},
			{"id": "blood_moon_ring", "type": "self_aoe", "anim": "spin", "windup": 0.98, "radius": 185.0, "damage_mult": 1.25, "cd": 2.3, "weight": 1.9, "min_range": 0.0, "max_range": 235.0},
			{"id": "blood_moon_fall", "type": "zones", "anim": "slam", "windup": 0.8, "zones": [
				{"offset": Vector2(0, 0), "radius": 105.0, "delay": 0.6, "damage_mult": 1.05},
				{"offset": Vector2(155, 0), "radius": 86.0, "delay": 0.9},
				{"offset": Vector2(-155, 0), "radius": 86.0, "delay": 0.9},
				{"offset": Vector2(0, 130), "radius": 86.0, "delay": 1.15},
				{"offset": Vector2(0, -130), "radius": 86.0, "delay": 1.15},
			], "damage_mult": 1.1, "cd": 3.0, "weight": 1.9, "min_range": 100.0, "max_range": 520.0},
			{"id": "blade_storm", "type": "ring_shot", "anim": "cast", "windup": 0.88, "warn_radius": 64.0, "count": 8, "speed": 185.0, "damage_mult": 0.9, "cd": 2.6, "weight": 1.6, "min_range": 0.0, "max_range": 420.0, "execution_only": true},
		],
	},
	# ---- 第二关「赤炉机坊」敌人：机兵、人造人、熔岩兽与缝合改造体，六种普通怪各有独立美术与帧动画。 ----
	"patrol_bot": {
		"name": "巡查机兵", "hp": 32.0, "speed": 66.0, "damage": 10.0, "radius": 14.0, "xp": 5.0, "scale": 1.0,
		"frames": "res://assets/art/characters/patrol_bot/frames",
		"anims": [
			{"name": "move", "prefix": "walk_", "count": 4, "fps": 8.0, "loop": true},
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 4.0, "loop": true},
		],
		"move_anim": "move", "sprite_offset_y": -14.0, "contact_cd": 0.9, "boss": false,
	},
	"saber_android": {
		"name": "猎杀仿生人", "hp": 24.0, "speed": 102.0, "damage": 9.0, "radius": 12.0, "xp": 7.0, "scale": 1.0,
		"frames": "res://assets/art/characters/saber_android/frames",
		"anims": [
			{"name": "move", "prefix": "walk_", "count": 4, "fps": 11.0, "loop": true},
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 5.0, "loop": true},
		],
		"move_anim": "move", "sprite_offset_y": -15.0, "contact_cd": 0.75, "boss": false,
	},
	"arc_weaver": {
		"name": "电弧织机", "hp": 52.0, "speed": 48.0, "damage": 11.0, "radius": 15.0, "xp": 13.0, "scale": 1.02,
		"frames": "res://assets/art/characters/arc_weaver/frames",
		"anims": [
			{"name": "move", "prefix": "walk_", "count": 4, "fps": 7.0, "loop": true},
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 4.0, "loop": true},
		],
		"move_anim": "move", "sprite_offset_y": -19.0, "contact_cd": 1.0, "boss": false,
		"ranged": true, "attack_range": 200.0, "keep_distance": 150.0, "cast_cd": 3.2, "projectile_speed": 150.0, "projectile_damage": 8.0,
		"slow_mult": 0.62, "slow_time": 2.0, "projectile_tint": Color(0.45, 0.88, 1.0, 1.0),
	},
	"bulwark_frame": {
		"name": "缝合壁垒", "hp": 118.0, "speed": 40.0, "damage": 14.0, "radius": 18.0, "xp": 16.0, "scale": 1.15,
		"frames": "res://assets/art/characters/bulwark_frame/frames",
		"anims": [
			{"name": "move", "prefix": "walk_", "count": 4, "fps": 6.0, "loop": true},
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 3.5, "loop": true},
		],
		"move_anim": "move", "sprite_offset_y": -21.0, "contact_cd": 1.0, "boss": false,
		"armor": 8.0,
	},
	"magma_hound": {
		"name": "熔岩猎犬", "hp": 36.0, "speed": 88.0, "damage": 11.0, "radius": 13.0, "xp": 8.0, "scale": 1.0,
		"frames": "res://assets/art/characters/magma_hound/frames",
		"anims": [
			{"name": "move", "prefix": "walk_", "count": 4, "fps": 10.0, "loop": true},
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 5.0, "loop": true},
		],
		"move_anim": "move", "sprite_offset_y": -13.0, "contact_cd": 0.8, "boss": false,
	},
	"magma_crawler": {
		"name": "熔岩喷吐者", "hp": 74.0, "speed": 46.0, "damage": 13.0, "radius": 16.0, "xp": 13.0, "scale": 1.0,
		"frames": "res://assets/art/characters/magma_crawler/frames",
		"anims": [
			{"name": "move", "prefix": "walk_", "count": 4, "fps": 7.0, "loop": true},
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 4.0, "loop": true},
		],
		"move_anim": "move", "sprite_offset_y": -16.0, "contact_cd": 1.0, "boss": false,
		"ranged": true, "attack_range": 190.0, "keep_distance": 125.0, "cast_cd": 2.9, "projectile_speed": 140.0, "projectile_damage": 10.0,
		"projectile_tint": Color(1.0, 0.56, 0.22, 1.0),
	},
	"boss_furnace": {
		"name": "熔炉执法者", "hp": 1150.0, "speed": 54.0, "damage": 16.0, "radius": 27.0, "xp": 48.0, "scale": 1.05,
		"frames": "res://assets/art/characters/boss_furnace/frames",
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 4, "fps": 6.0, "loop": true},
			{"name": "hit", "prefix": "hit_", "count": 3, "fps": 14.0, "loop": false},
			{"name": "death", "prefix": "death_", "count": 6, "fps": 10.0, "loop": false},
		],
		"move_anim": "idle", "sprite_offset_y": -44.0, "contact_cd": 1.0, "boss": true,
		"attack_anims": [
			{"name": "dash", "prefix": "dash_", "count": 4, "fps": 11.0, "loop": false},
			{"name": "slash", "prefix": "slash_", "count": 3, "fps": 8.0, "loop": false},
			{"name": "spin", "prefix": "spin_", "count": 4, "fps": 10.0, "loop": false},
			{"name": "cast", "prefix": "cast_", "count": 4, "fps": 8.0, "loop": false},
			{"name": "slam", "prefix": "slam_", "count": 4, "fps": 9.0, "loop": false},
		],
		"preferred": 92.0, "kite": false, "opener_delay": 1.1, "telegraph_color": Color("#ffb057"),
		"moves": [
			{"id": "furnace_charge", "type": "dash", "anim": "dash", "windup": 0.84, "length": 350.0, "width": 88.0, "dash_time": 0.42, "dash_mult": 5.0, "damage_mult": 1.25, "after_nova": true, "after_radius": 110.0, "after_delay": 0.55, "after_damage_mult": 0.8, "cd": 1.7, "weight": 2.4, "min_range": 80.0, "max_range": 480.0},
			{"id": "hammer_sweep", "type": "cone", "anim": "slash", "windup": 0.72, "half_angle": 70.0, "length": 180.0, "damage_mult": 1.25, "cd": 1.1, "weight": 2.8, "min_range": 0.0, "max_range": 190.0},
			{"id": "steam_burst", "type": "self_aoe", "anim": "spin", "windup": 0.96, "radius": 160.0, "damage_mult": 1.15, "cd": 2.1, "weight": 2.0, "min_range": 0.0, "max_range": 205.0},
			{"id": "molten_eruption", "type": "zones", "anim": "slam", "windup": 0.82, "zones": [
				{"offset": Vector2(0, 0), "radius": 92.0, "delay": 0.6, "damage_mult": 1.05},
				{"offset": Vector2(148, 0), "radius": 82.0, "delay": 0.9},
				{"offset": Vector2(-148, 0), "radius": 82.0, "delay": 1.05},
				{"offset": Vector2(0, 128), "radius": 82.0, "delay": 1.25},
				{"offset": Vector2(0, -128), "radius": 82.0, "delay": 1.4},
			], "damage_mult": 1.1, "cd": 2.8, "weight": 1.9, "min_range": 85.0, "max_range": 500.0},
			{"id": "iron_rain", "type": "fan", "anim": "cast", "windup": 0.75, "count": 6, "spread": 62.0, "speed": 190.0, "damage_mult": 0.85, "cd": 2.0, "weight": 2.0, "min_range": 135.0, "max_range": 480.0},
		],
	},
	"boss_core": {
		"name": "电弧主控", "hp": 3000.0, "speed": 56.0, "damage": 19.0, "radius": 28.0, "xp": 76.0, "scale": 1.20,
		"frames": "res://assets/art/characters/boss_core/frames",
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 4, "fps": 6.0, "loop": true},
			{"name": "hit", "prefix": "hit_", "count": 3, "fps": 14.0, "loop": false},
			{"name": "death", "prefix": "death_", "count": 6, "fps": 10.0, "loop": false},
		],
		"move_anim": "idle", "sprite_offset_y": -44.0, "contact_cd": 1.0, "boss": true,
		"attack_anims": [
			{"name": "dash", "prefix": "dash_", "count": 4, "fps": 11.0, "loop": false},
			{"name": "slash", "prefix": "slash_", "count": 3, "fps": 8.0, "loop": false},
			{"name": "spin", "prefix": "spin_", "count": 4, "fps": 10.0, "loop": false},
			{"name": "cast", "prefix": "cast_", "count": 4, "fps": 8.0, "loop": false},
			{"name": "slam", "prefix": "slam_", "count": 4, "fps": 9.0, "loop": false},
		],
		"preferred": 185.0, "kite": true, "retreat_mult": 0.82, "opener_delay": 1.3, "telegraph_color": Color("#7fd0ff"),
		"moves": [
			{"id": "arc_volley", "type": "fan", "anim": "cast", "windup": 0.66, "count": 4, "spread": 60.0, "speed": 180.0, "damage_mult": 0.85, "cd": 1.6, "weight": 2.5, "min_range": 110.0, "max_range": 480.0},
			{"id": "thunder_field", "type": "zones", "anim": "slam", "windup": 0.76, "zones": [
				{"offset": Vector2(0, 0), "radius": 88.0, "delay": 0.55, "damage_mult": 1.05},
				{"offset": Vector2(142, 58), "radius": 82.0, "delay": 0.82},
				{"offset": Vector2(-142, 58), "radius": 82.0, "delay": 1.05},
				{"offset": Vector2(0, -132), "radius": 82.0, "delay": 1.28},
			], "damage_mult": 1.1, "cd": 2.6, "weight": 2.0, "min_range": 0.0, "max_range": 500.0},
			{"id": "arc_overload", "type": "self_aoe", "anim": "spin", "windup": 0.9, "radius": 170.0, "damage_mult": 1.15, "cd": 2.2, "weight": 2.0, "min_range": 0.0, "max_range": 215.0},
			{"id": "static_whip", "type": "cone", "anim": "slash", "windup": 0.66, "half_angle": 44.0, "length": 190.0, "damage_mult": 1.15, "cd": 1.1, "weight": 1.9, "min_range": 0.0, "max_range": 195.0},
			{"id": "thunder_strike", "type": "circle", "anim": "cast", "windup": 1.0, "radius": 100.0, "damage_mult": 1.25, "cd": 1.6, "weight": 2.0, "min_range": 0.0, "max_range": 500.0},
		],
	},
	"boss_overseer": {
		"name": "天工主宰", "hp": 8400.0, "speed": 58.0, "damage": 22.0, "radius": 34.0, "xp": 120.0, "scale": 1.40,
		"frames": "res://assets/art/characters/boss_overseer/frames",
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 4, "fps": 6.0, "loop": true},
			{"name": "hit", "prefix": "hit_", "count": 3, "fps": 14.0, "loop": false},
			{"name": "death", "prefix": "death_", "count": 6, "fps": 10.0, "loop": false},
		],
		"move_anim": "idle", "sprite_offset_y": -44.0, "contact_cd": 1.0, "boss": true,
		"attack_anims": [
			{"name": "dash", "prefix": "dash_", "count": 4, "fps": 11.0, "loop": false},
			{"name": "slash", "prefix": "slash_", "count": 3, "fps": 8.0, "loop": false},
			{"name": "spin", "prefix": "spin_", "count": 4, "fps": 10.0, "loop": false},
			{"name": "cast", "prefix": "cast_", "count": 4, "fps": 8.0, "loop": false},
			{"name": "slam", "prefix": "slam_", "count": 4, "fps": 9.0, "loop": false},
		],
		"preferred": 104.0, "kite": false, "opener_delay": 1.25, "telegraph_color": Color("#ffd166"),
		"moves": [
			{"id": "edict_dash", "type": "dash", "anim": "dash", "windup": 0.9, "length": 420.0, "width": 96.0, "dash_time": 0.46, "dash_mult": 5.3, "damage_mult": 1.3, "after_nova": true, "after_radius": 140.0, "after_delay": 0.62, "after_damage_mult": 0.85, "cd": 1.9, "weight": 2.3, "min_range": 90.0, "max_range": 520.0},
			{"id": "heaven_cleave", "type": "cone", "anim": "slash", "windup": 0.8, "half_angle": 70.0, "length": 205.0, "damage_mult": 1.3, "cd": 1.25, "weight": 2.7, "min_range": 0.0, "max_range": 215.0},
			{"id": "gear_storm", "type": "self_aoe", "anim": "spin", "windup": 1.0, "radius": 195.0, "damage_mult": 1.25, "cd": 2.3, "weight": 1.9, "min_range": 0.0, "max_range": 245.0},
			{"id": "heaven_fall", "type": "zones", "anim": "slam", "windup": 0.82, "zones": [
				{"offset": Vector2(0, 0), "radius": 104.0, "delay": 0.6, "damage_mult": 1.05},
				{"offset": Vector2(155, 0), "radius": 86.0, "delay": 0.9},
				{"offset": Vector2(-155, 0), "radius": 86.0, "delay": 1.05},
				{"offset": Vector2(0, 132), "radius": 86.0, "delay": 1.2},
				{"offset": Vector2(0, -132), "radius": 86.0, "delay": 1.35},
				{"offset": Vector2(112, 112), "radius": 80.0, "delay": 1.55},
			], "damage_mult": 1.1, "cd": 3.0, "weight": 1.9, "min_range": 100.0, "max_range": 520.0},
			{"id": "golden_wheel", "type": "ring_shot", "anim": "cast", "windup": 0.9, "warn_radius": 64.0, "count": 8, "speed": 180.0, "damage_mult": 0.9, "cd": 2.5, "weight": 1.7, "min_range": 0.0, "max_range": 440.0, "execution_only": true},
		],
	},
}

## Boss schedule. The last entry must be the final boss.
const BOSS_SCHEDULE := [
	{"time": 420.0, "kind": "boss_guardian", "name": "血衣护法", "hp": 2400.0, "scale": 1.05, "damage": 16.0, "speed": 54.0, "final": false, "coins": 6},
	{"time": 960.0, "kind": "boss_elder", "name": "血衣长老", "hp": 10000.0, "scale": 1.20, "damage": 19.0, "speed": 56.0, "final": false, "coins": 10},
	{"time": 1620.0, "kind": "boss_lord", "name": "血衣宗主", "hp": 42000.0, "scale": 1.40, "damage": 22.0, "speed": 58.0, "final": true, "coins": 16},
]

# ---------------------------------------------------------- difficulty curve
## 30 分钟一局的五段式难度曲线（参考类幸存者节奏）：
## 暮色=教学缓冲；血潮=爬坡最吃力的阶段；剑意=神兵成型爽感期；宗主=高潮；收命=终局压测。
const PHASES := [
	{"id": "dusk", "name": "暮色初临", "start": 0.0, "end": 300.0},
	{"id": "climb", "name": "血潮渐起", "start": 300.0, "end": 960.0},
	{"id": "surge", "name": "剑意冲霄", "start": 960.0, "end": 1620.0},
	{"id": "peak", "name": "宗主临世", "start": 1620.0, "end": 1740.0},
	{"id": "dawn", "name": "血月收命", "start": 1740.0, "end": 1800.0},
]

## 精英表：兵种 / 显示名 / 相对同时段普通怪的总血量倍率。
const ELITE_SCHEDULE := [
	{"time": 120.0, "kind": "blade_dancer", "name": "血刃舞姬", "hp": 13.0},
	{"time": 390.0, "kind": "iron_monk", "name": "铁甲护院", "hp": 15.0},
	{"time": 660.0, "kind": "blade_dancer", "name": "血刃舞姬", "hp": 15.0},
	{"time": 930.0, "kind": "iron_monk", "name": "铁甲护院", "hp": 16.0},
	{"time": 1200.0, "kind": "blade_dancer", "name": "血刃舞姬", "hp": 17.0},
	{"time": 1470.0, "kind": "iron_monk", "name": "铁甲护院", "hp": 18.0},
]

## 血潮事件：固定时间点从四周环形压入的混编小队。
const TIDES := [
	{"time": 150.0, "count": 10},
	{"time": 330.0, "count": 12},
	{"time": 510.0, "count": 15},
	{"time": 690.0, "count": 18},
	{"time": 870.0, "count": 20},
	{"time": 1050.0, "count": 22},
	{"time": 1230.0, "count": 24},
	{"time": 1410.0, "count": 26},
	{"time": 1560.0, "count": 28},
	{"time": 1740.0, "count": 30},
]

## 雾起时段：[开始, 结束]；雾中视野收窄、拾取范围下降。
const FOG_WINDOWS := [[300.0, 345.0], [660.0, 705.0], [1020.0, 1065.0], [1320.0, 1365.0], [1500.0, 1545.0]]

## 混编小队模板：满足 min_time <= elapsed < max_time 时按权重抽选。
const SQUADS := [
	{"min_time": 180.0, "max_time": 720.0, "weight": 0.55, "comp": ["bandit", "bandit", "assassin"]},
	{"min_time": 360.0, "max_time": 1080.0, "weight": 0.50, "comp": ["bandit", "assassin", "assassin"]},
	{"min_time": 540.0, "max_time": 1200.0, "weight": 0.50, "comp": ["iron_monk", "assassin", "bandit", "bandit"]},
	{"min_time": 780.0, "max_time": 1500.0, "weight": 0.55, "comp": ["iron_monk", "assassin", "assassin", "bandit"]},
	{"min_time": 1080.0, "max_time": 1801.0, "weight": 0.65, "comp": ["iron_monk", "iron_monk", "assassin", "bandit", "bandit"]},
	{"min_time": 1320.0, "max_time": 1801.0, "weight": 0.60, "comp": ["iron_monk", "assassin", "assassin", "bandit"]},
]

## 每多少重触发一次「破境馈赠」：必出合成牌或高阶兵器/心法。
const MILESTONE_INTERVAL := 5

# ------------------------------------------------------- stage 2 (foundry)
## 第二关「赤炉机坊」：换一套未来机械工厂的兵种、精英、首领与混编小队。
const BOSS_SCHEDULE_FOUNDRY := [
	{"time": 420.0, "kind": "boss_furnace", "name": "熔炉执法者", "hp": 2400.0, "scale": 1.05, "damage": 16.0, "speed": 54.0, "final": false, "coins": 6},
	{"time": 960.0, "kind": "boss_core", "name": "电弧主控", "hp": 10000.0, "scale": 1.20, "damage": 19.0, "speed": 56.0, "final": false, "coins": 10},
	{"time": 1620.0, "kind": "boss_overseer", "name": "天工主宰", "hp": 42000.0, "scale": 1.40, "damage": 22.0, "speed": 58.0, "final": true, "coins": 16},
]
const ELITE_SCHEDULE_FOUNDRY := [
	{"time": 120.0, "kind": "saber_android", "name": "精英·猎杀仿生人", "hp": 13.0},
	{"time": 390.0, "kind": "bulwark_frame", "name": "精英·缝合壁垒", "hp": 14.0},
	{"time": 660.0, "kind": "magma_crawler", "name": "精英·熔岩喷吐者", "hp": 14.5},
	{"time": 930.0, "kind": "bulwark_frame", "name": "精英·缝合壁垒", "hp": 16.0},
	{"time": 1200.0, "kind": "magma_hound", "name": "精英·熔岩猎犬", "hp": 16.5},
	{"time": 1470.0, "kind": "bulwark_frame", "name": "精英·缝合壁垒", "hp": 18.0},
]
const SQUADS_FOUNDRY := [
	{"min_time": 180.0, "max_time": 720.0, "weight": 0.55, "comp": ["patrol_bot", "patrol_bot", "saber_android"]},
	{"min_time": 300.0, "max_time": 900.0, "weight": 0.36, "comp": ["magma_hound", "magma_hound", "patrol_bot"]},
	{"min_time": 360.0, "max_time": 1080.0, "weight": 0.50, "comp": ["patrol_bot", "saber_android", "saber_android"]},
	{"min_time": 540.0, "max_time": 1200.0, "weight": 0.50, "comp": ["bulwark_frame", "magma_crawler", "saber_android", "patrol_bot"]},
	{"min_time": 600.0, "max_time": 1320.0, "weight": 0.38, "comp": ["magma_hound", "magma_hound", "magma_hound", "saber_android"]},
	{"min_time": 780.0, "max_time": 1500.0, "weight": 0.55, "comp": ["bulwark_frame", "magma_crawler", "magma_hound", "patrol_bot"]},
	{"min_time": 960.0, "max_time": 1801.0, "weight": 0.42, "comp": ["arc_weaver", "arc_weaver", "bulwark_frame", "saber_android"]},
	{"min_time": 1080.0, "max_time": 1801.0, "weight": 0.65, "comp": ["bulwark_frame", "bulwark_frame", "saber_android", "magma_hound", "patrol_bot"]},
	{"min_time": 1320.0, "max_time": 1801.0, "weight": 0.60, "comp": ["bulwark_frame", "magma_crawler", "saber_android", "magma_hound", "magma_hound"]},
]
const STAGE_ENEMY_WEIGHTS := {
	"iron_foundry": {
		"dusk": {"patrol_bot": 1.0},
		"climb": {"patrol_bot": 0.42, "saber_android": 0.26, "magma_hound": 0.14, "bulwark_frame": 0.135, "arc_weaver": 0.025, "magma_crawler": 0.02},
		"surge": {"patrol_bot": 0.20, "saber_android": 0.26, "magma_hound": 0.20, "bulwark_frame": 0.24, "arc_weaver": 0.04, "magma_crawler": 0.06},
		"peak": {"patrol_bot": 0.14, "saber_android": 0.24, "magma_hound": 0.22, "bulwark_frame": 0.28, "arc_weaver": 0.04, "magma_crawler": 0.08},
		"dawn": {"patrol_bot": 0.12, "saber_android": 0.22, "magma_hound": 0.24, "bulwark_frame": 0.30, "arc_weaver": 0.04, "magma_crawler": 0.08},
	},
}

# --------------------------------------------------------------- stages
const STAGE_ORDER: Array[String] = ["bamboo_night", "iron_foundry"]
const STAGE_DEFAULT := "bamboo_night"
const STAGES := {
	"bamboo_night": {
		"name": "竹影血夜", "subtitle": "第一关 · 月夜竹林", "theme": "bamboo", "unlock": "",
		"clear_achievement": "clear_bamboo",
		"desc": "月黑风高，侠客独行于竹林。关外深处立有「镇岳石碑」，击碎可得招募令「镇岳招募令」；通关此夜亦可招募新侠客。",
		"tomb_name": "镇岳石碑", "relic": "iron_edict", "tomb_pos": Vector2(-1880.0, 1720.0),
	},
	"iron_foundry": {
		"name": "赤炉机坊", "subtitle": "第二关 · 未来机械工厂", "theme": "foundry", "unlock": "clear_bamboo",
		"clear_achievement": "clear_iron_foundry",
		"desc": "千年之后，未来都市地下的机械工坊。人造人与机兵横行，武侠朋克之火未熄。关外深处立有「无相石碑」，击碎可得招募令「无相招募令」；通关此坊亦可招募新侠客。",
		"tomb_name": "无相石碑", "relic": "wraith_mask", "tomb_pos": Vector2(1840.0, -1760.0),
	},
}

# -------------------------------------------------- relics & achievements
const RELICS := {
	"iron_edict": {"name": "镇岳招募令", "glyph": "令", "color": Color("#ffc477"), "desc": "镇岳石碑上的招募令。凭此令可在侠客录用金币招募力士「铁山客」。"},
	"wraith_mask": {"name": "无相招募令", "glyph": "令", "color": Color("#9db8ff"), "desc": "无相石碑上的招募令。凭此令可在侠客录用金币招募刺客「夜枭」。"},
}
const ACHIEVEMENTS := {
	"clear_bamboo": {"name": "竹夜破晓", "desc": "通关「竹影血夜」"},
	"clear_iron_foundry": {"name": "赤炉听剑", "desc": "通关「赤炉机坊」"},
}

static func stage_cfg(id: String) -> Dictionary:
	if STAGES.has(id):
		return STAGES[id]
	return STAGES[STAGE_DEFAULT]

static func stage_name(id: String) -> String:
	return str(stage_cfg(id).get("name", id))

static func stage_boss_schedule(id: String) -> Array:
	return BOSS_SCHEDULE_FOUNDRY if id == "iron_foundry" else BOSS_SCHEDULE

static func stage_elites(id: String) -> Array:
	return ELITE_SCHEDULE_FOUNDRY if id == "iron_foundry" else ELITE_SCHEDULE

static func stage_squads(id: String) -> Array:
	return SQUADS_FOUNDRY if id == "iron_foundry" else SQUADS

static func stage_enemy_weights(id: String, phase_id: String, elapsed: float = 0.0) -> Dictionary:
	if STAGE_ENEMY_WEIGHTS.has(id) and STAGE_ENEMY_WEIGHTS[id].has(phase_id):
		return STAGE_ENEMY_WEIGHTS[id][phase_id]
	match phase_id:
		"dusk":
			return {"bandit": 1.0}
		"climb":
			var t: float = clampf((elapsed - 300.0) / 660.0, 0.0, 1.0)
			return {"bandit": lerpf(0.70, 0.48, t), "assassin": lerpf(0.20, 0.28, t), "monk": lerpf(0.08, 0.07, t), "iron_monk": lerpf(0.02, 0.12, t), "hexer": lerpf(0.0, 0.05, t)}
		"surge":
			return {"bandit": 0.28, "assassin": 0.26, "monk": 0.06, "iron_monk": 0.34, "hexer": 0.06}
		"peak":
			return {"bandit": 0.22, "assassin": 0.26, "monk": 0.05, "iron_monk": 0.40, "hexer": 0.07}
		"dawn":
			return {"bandit": 0.20, "assassin": 0.28, "monk": 0.05, "iron_monk": 0.41, "hexer": 0.06}
	return {"bandit": 1.0}

static func relic_cfg(id: String) -> Dictionary:
	return RELICS.get(id, {})

static func relic_name(id: String) -> String:
	return str(RELICS.get(id, {}).get("name", id))

static func phase_for(elapsed: float) -> Dictionary:
	for ph in PHASES:
		if elapsed >= float(ph["start"]) and elapsed < float(ph["end"]):
			return ph
	return PHASES[PHASES.size() - 1]

static func phase_index(elapsed: float) -> int:
	for i in range(PHASES.size()):
		if elapsed >= float(PHASES[i]["start"]) and elapsed < float(PHASES[i]["end"]):
			return i
	return PHASES.size() - 1

static func is_fog_time(elapsed: float) -> bool:
	for w in FOG_WINDOWS:
		if elapsed >= float(w[0]) and elapsed < float(w[1]):
			return true
	return false

# ------------------------------------------------------------- characters
## Selectable heroes. Cosmetic frames plus small stat leans; starting weapon
## comes from here rather than being hard-coded on the Player.
const CHARACTER_ORDER: Array[String] = ["swordsman", "blade_dancer", "hammerer", "assassin"]
const CHARACTERS := {
	"swordsman": {
		"name": "孤刃客", "title": "守夜剑客", "glyph": "刃", "color": Color("#9fd9ec"), "price": 0,
		"desc": "独行守夜的剑客。气血与身法均衡，初始携带明月斩。",
		"hp": 100.0, "speed": 145.0, "damage_mult": 1.0, "attack_speed_mult": 1.0,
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
		"desc": "身法轻盈的飞花剑姬。攻速更快、气血清薄，初始携带桃花飞旋镖。\n专属技【绯月剑舞】：每 6 秒旋出 10 枚绯月飞花镖，环绕往复穿敌。",
		"hp": 82.0, "speed": 158.0, "damage_mult": 1.0, "attack_speed_mult": 1.12,
		"pickup_mult": 1.05, "crit_bonus": 0.05, "luck_bonus": 4.0, "start_weapon": "peach_boomerang",
		"skill": "petal_dance", "skill_name": "绯月剑舞", "skill_cooldown": 6.0, "skill_count": 10, "skill_damage": 26.0,
		"frames": "res://assets/art/characters/blade_dancer/frames", "art_key": "characters/blade_dancer",
		"sprite_offset_y": -19.0, "sprite_scale": 1.0,
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 5.0, "loop": true},
			{"name": "run", "prefix": "walk_", "count": 4, "fps": 11.0, "loop": true},
		],
		"idle_anim": "idle", "move_anim": "run",
	},
	"hammerer": {
		"name": "铁山客", "title": "镇岳力士", "glyph": "锤", "color": Color("#ffc477"), "price": 240,
		"unlock_item": "iron_edict", "unlock_achievement": "clear_bamboo",
		"desc": "铁骨铮铮的镇岳力士。气血厚重、力大锤沉，攻速虽慢，却一锤定音。\n初始携带镇岳锤。可在竹影血夜深处击碎「镇岳石碑」取得招募令，或通关竹影血夜后唤醒。",
		"hp": 165.0, "speed": 128.0, "damage_mult": 1.35, "attack_speed_mult": 0.68,
		"pickup_mult": 0.95, "crit_bonus": 0.0, "luck_bonus": 0.0, "start_weapon": "war_hammer",
		"frames": "res://assets/art/characters/hammerer/frames", "art_key": "characters/hammerer",
		"sprite_offset_y": -19.0, "sprite_scale": 1.08,
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 5.0, "loop": true},
			{"name": "run", "prefix": "walk_", "count": 4, "fps": 9.0, "loop": true},
		],
		"idle_anim": "idle", "move_anim": "run",
	},
	"assassin": {
		"name": "夜枭", "title": "无影刺客", "glyph": "影", "color": Color("#9db8ff"), "price": 260,
		"unlock_item": "wraith_mask", "unlock_achievement": "clear_iron_foundry",
		"desc": "形销骨立的暗夜刺客。身法迅疾、出手如风，气血却薄如蝉翼。\n初始携带追魂双匕。可在赤炉机坊深处击碎「无相石碑」取得招募令，或通关赤炉机坊后唤醒。",
		"hp": 66.0, "speed": 170.0, "damage_mult": 0.9, "attack_speed_mult": 1.6,
		"pickup_mult": 1.1, "crit_bonus": 0.15, "luck_bonus": 3.0, "start_weapon": "twin_fangs",
		"frames": "res://assets/art/characters/night_owl/frames", "art_key": "characters/night_owl",
		"sprite_offset_y": -19.0, "sprite_scale": 0.95,
		"anims": [
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 5.0, "loop": true},
			{"name": "run", "prefix": "walk_", "count": 4, "fps": 13.0, "loop": true},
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
		"desc": "圆月一瞬，重创身周之敌。",
		"base_damage": 70.0, "base_radius": 225.0, "pulses": 1, "interval": 1.0, "duration": 0.0,
		"vfx": "moon", "sfx": "ultimate_cast",
	},
	"sunfire_edict": {
		"name": "赤霄敕", "glyph": "焚", "color": Color("#ffb057"), "price": 220,
		"tag": "赤霄 · 焚野连爆",
		"desc": "赤霄敕令落下，一息之内三度焚灼身周妖氛。",
		"base_damage": 42.0, "base_radius": 250.0, "pulses": 3, "interval": 0.5, "duration": 1.0,
		"vfx": "fire", "sfx": "ultimate_sunfire",
	},
	"myriad_swords": {
		"name": "万剑归宗", "glyph": "宗", "color": Color("#a9f4ff"), "price": 320,
		"tag": "万剑 · 金雨绵延",
		"desc": "剑意化雨，六轮剑雨倾泻身周。",
		"base_damage": 24.0, "base_radius": 230.0, "pulses": 6, "interval": 0.3, "duration": 1.5,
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

static func character_unlock_item(id: String) -> String:
	return str(character_cfg(id).get("unlock_item", ""))

static func character_unlock_achievement(id: String) -> String:
	return str(character_cfg(id).get("unlock_achievement", ""))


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
		"war_hammer":
			return "震地半径 %d • 伤害 %d • 击退 • 间隔 %.2f 秒" % [int(weapon_stat(id, "radius", level, 72)), int(dmg), cd]
		"twin_fangs":
			return "双匕 %d 枚 • 每枚伤害 %d • 贯穿 %d • 间隔 %.2f 秒" % [int(weapon_stat(id, "count", level, 2)), int(dmg), int(weapon_stat(id, "pierce", level, 1)), cd]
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


## 所有已经满足材料、可立刻合成的神兵（忽略幸运判定）。天工匣开箱与破境馈赠使用。
static func ready_evolution_choices(weapons: Dictionary, passives: Dictionary) -> Array:
	var out: Array = []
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
		if pl >= req:
			out.append(_evolution_choice(base_id, evo_id, pid, pl))
	return out


## 破境馈赠（每 5 重）：必出合成牌，否则优先已持有兵器的升阶与已持有心法。
## 若全都满级，再退回普通三选一（其中必有调息）。
static func milestone_choices(weapons: Dictionary, passives: Dictionary, rng: RandomNumberGenerator, luck: float = BASE_LUCK) -> Array:
	var result: Array = []
	var seen: Dictionary = {}
	var evos: Array = ready_evolution_choices(weapons, passives)
	_shuffle(evos, rng)
	for c in evos:
		if result.size() >= 3:
			break
		var key: String = "weapon:%s" % str(c["id"])
		seen[key] = true
		result.append(c)
	# 已持有兵器的升阶优先（含尚未进化的基础兵器）
	var weapon_opts: Array = []
	for base_id in WEAPON_ORDER:
		var w: Dictionary = WEAPONS[base_id]
		var evo_id: String = str(w.get("evolves_to", ""))
		if evo_id != "" and weapons.has(evo_id):
			continue
		var wl: int = int(weapons.get(base_id, 0))
		if wl > 0 and wl < int(w["max_level"]):
			for _k in range(2):
				weapon_opts.append(_weapon_choice(base_id, wl + 1))
	_shuffle(weapon_opts, rng)
	while result.size() < 3:
		if not _take_unique(weapon_opts, seen, result):
			break
	# 再补已持有心法
	var passive_opts: Array = []
	for pid in PASSIVE_ORDER:
		var p: Dictionary = PASSIVES[pid]
		var pl: int = int(passives.get(pid, 0))
		if pl > 0 and pl < int(p["max_level"]):
			passive_opts.append(_passive_choice(pid, pl + 1))
	_shuffle(passive_opts, rng)
	while result.size() < 3:
		if not _take_unique(passive_opts, seen, result):
			break
	# 兜底：普通三选一里补足，避免满配后只剩空位
	if result.size() < 3:
		var extra: Array = level_up_choices(weapons, passives, rng, luck)
		for c in extra:
			if result.size() >= 3:
				break
			var key2: String = "%s:%s" % [str(c.get("kind", "")), str(c.get("id", ""))]
			if seen.has(key2):
				continue
			seen[key2] = true
			result.append(c)
	while result.size() < 3:
		result.append(_rest_choice())
	for c in result:
		c["milestone"] = true
	return result
