extends Node2D
## 《孤刃长夜》 run controller: spawning, combat callbacks, HUD and overlays.
## Everything visual is assembled in code so the game scene stays tiny.

enum State { RUNNING, LEVEL_UP, PAUSED, RESULT, DIALOGUE }

const VIEW_W := 1280.0
const VIEW_H := 720.0
const MAX_ENEMIES := 180
const WAVE_GROUP_MULT := 1.3
const MAX_ENEMY_PROJECTILES := 24
const BOSS_HUD_OFFSET := 445.0
const ULT_MAX := 100.0
const ULT_PASSIVE_GAIN := 0.9
const ULT_KILL_GAIN := 1.6
const ULT_ELITE_GAIN := 2.0
const ULT_BOSS_GAIN := 6.0
const ULT_COOLDOWN := 18.0
const ULT_RADIUS := 220.0
const ULT_DAMAGE := 62.0
const ULT_DUCK_SECONDS := 1.8
const KILL_COIN := 0.035
const ELITE_COIN := 3.0
const HEAL_DROP_BASE := 0.015
const HEAL_DROP_PER_LUCK := 0.0015
const HEAL_DROP_CAP := 0.10
const CURSE_DURATION := 8.0
const FREEZE_DURATION := 4.0
const BOSS_FREEZE_DURATION := 1.6
## 障碍空间网格边长（世界像素）：碰撞查询只检查所在网格的少数候选障碍，
## 避免每帧每个敌人/子弹都遍历全部障碍（障碍会随探索无限增长）。
const OB_GRID_CELL := 64.0
## 敌人分离网格的前向邻格键差（右、左下、下、右下）；自身格另行处理。
const SEP_FORWARD := [65536, -65535, 1, 65537]
## 每帧敌人软分离的最大配对检查次数：怪物全部围着不动的玩家挤成一团时，
## 不再是 O(k²) 无上限循环，超出预算后宁可少推开几对也不让帧时间飙升。
const SEP_CHECK_BUDGET := 2800
## 命中/拾取类粒子的令牌桶：站立被围时每次命中都生成 Fx 会瞬间堆积上百个节点，
## 每个节点还每帧 queue_redraw + 自绘光斑。限制每秒生成量与同屏活动上限，溢出的直接丢弃。
const FX_SPARK_TOKEN_MAX := 24.0
const FX_SPARK_TOKEN_RATE := 24.0
const FX_ACTIVE_LIMIT := 130
## 视野裁剪：镜头缩放 1.5，可视世界半宽 426.67、半高 240，再各留出 100 / 80 的缓冲带。
const VIEW_MARGIN_X := 100.0
const VIEW_MARGIN_Y := 80.0
## 相机枢轴在玩家上方 6px（见 Player 的 Camera2D）。
const CAMERA_FOCUS_OFFSET := Vector2(0.0, -6.0)
## HUD 平时以 10Hz 刷新即可，事件（升级/受伤/击杀精英等）仍会立即刷新。
const HUD_REFRESH_INTERVAL := 0.1

const DIALOGUE_LINES := [
	{"who": "孤刃客", "text": "血月照山门，今夜的路，比往常更长。"},
	{"who": "剑中旧影", "text": "听见刀声里的颤音了么？那是月魄在应你。"},
	{"who": "孤刃客", "text": "孤月既明，便让这漫山血衣，见识何为始终。"},
]

const TITLE_FONT = preload("res://assets/fonts/MaShanZheng-Regular.ttf")
const BODY_FONT = preload("res://assets/fonts/ZCOOLXiaoWei-Regular.ttf")
const PIXEL_FONT = preload("res://assets/fonts/fusion-pixel-10px-zh_hans.ttf")
const TouchControls = preload("res://scripts/game/touch_controls.gd")
const DamageNumberLayerScript = preload("res://scripts/game/fx/damage_number_layer.gd")

const C_GOLD := Color("#e8b866")
const C_PAPER := Color("#ece5d4")
const C_MUTED := Color("#a7b4ba")
const C_CRIMSON := Color("#e06a5a")
const C_JADE := Color("#7fd0c8")
const C_INK := Color("#0b1420")

# ------------------------------------------------------------------ state
var state: int = State.RUNNING
var player: Player = null
var elapsed: float = 0.0
var kills: int = 0
var coins: int = 0
var boss_index: int = 0
var final_boss_dead: bool = false
var enemies: Array = []
var projectiles: Array = []
var pickups: Array = []
var pools: Array = []
var rng := RandomNumberGenerator.new()

var _boss: Enemy = null
var _bosses: Array = []
var _spawn_accum: float = 0.0
var _tide_index: int = 0
var _fog_active: bool = false
var _pop_milestone: bool = false
var _queued_level_ups: int = 0
var _result_victory: bool = false
var _ultimate_charge: float = 0.0
var _ult_cooldown_left: float = 0.0
var _ult_shown_ready: bool = false
var _ult_id: String = ""
var _ult_pulses_left: int = 0
var _ult_pulse_timer: float = 0.0
var _ult_pulse_cfg: Dictionary = {}
var _elite_index: int = 0
var _coin_frac: float = 0.0
var _dialogue_index: int = 0
var stage_id: String = GameData.STAGE_DEFAULT
var stage_theme: String = "bamboo"
var obstacles: Array = []
var _obstacle_keys: Dictionary = {}
var _ob_grid: Dictionary = {}
var _ob_grid_dirty: bool = true
var _ob_max_radius: float = 30.0
var _obstacle_root: Node2D
var _curse_timer: float = 0.0
var _freeze_timer: float = 0.0
var _boss_freeze_timer: float = 0.0

var _ground: ArenaGround
var _entity_root: Node2D
var _pickup_root: Node2D
var _pool_root: Node2D
var _fx_root: Node2D
var _telegraph_root: Node2D
var _dn_layer: Node2D = null
var _fx_tokens: float = FX_SPARK_TOKEN_MAX
var _hud_refresh_accum: float = 0.0

# feedback
var _shake: float = 0.0
var _hit_flash: float = 0.0
var _pool_text_cd: float = 0.0
var _toast_timer: float = 0.0
var _toast_duration: float = 1.0
var _boss_intro_timer: float = 0.0
var _boss_intro_card: PanelContainer
var _boss_intro_portrait: TextureRect
var _boss_intro_tag: Label
var _boss_intro_name: Label
var _boss_intro_sub: Label

# UI nodes
var _ui_root: Control
var _hud: Control
var _vignette_mat: ShaderMaterial
var _vignette_rect: ColorRect
var _hero_name_label: Label
var _hp_bar: ProgressBar
var _hp_value_label: Label
var _xp_bar: ProgressBar
var _xp_value_label: Label
var _level_label: Label
var _luck_label: Label
var _kills_label: Label
var _coins_label: Label
var _loadout_panel: PanelContainer
var _minimap: Control
var _weapon_row: HBoxContainer
var _passive_row: HBoxContainer
var _time_prefix: Label
var _time_value: Label
var _timer_bar: ProgressBar
var _phase_label: Label
var _boss_box: VBoxContainer
var _boss_name_label: Label
var _boss_bar: ProgressBar
var _ult_bar: ProgressBar
var _ult_label: Label
var _hint_label: Label
var _toast_label: Label
var _hp_color_state: int = -1
var _last_time_text: String = ""
var _last_level_text: String = ""
var _last_xp_text: String = ""
var _last_luck_text: String = ""
var _last_kills_text: String = ""
var _last_coins_text: String = ""
var _last_phase_text: String = ""
## HUD 值缓存：字符串格式化/主题覆盖/属性写入只在显示值真正变化时执行，
## 避免每帧对 Label/ProgressBar 做无意义的属性 set（会触发重排与重绘）。
var _hud_cache: Dictionary = {}

var _levelup_overlay: Control
var _levelup_options_box: VBoxContainer
var _levelup_footer_label: Label
var _levelup_progress_label: Label
var _active_choices: Array = []
var _active_cards: Array = []

var _pause_overlay: Control
var _pause_stats_label: Label
var _pause_resume_button: Button

var _result_overlay: Control
var _result_title: Label
var _result_subtitle: Label
var _result_time_value: Label
var _result_kills_value: Label
var _result_level_value: Label
var _result_embers_value: Label
var _result_coins_value: Label
var _result_best_label: Label
var _result_primary_button: Button

var _dialogue_overlay: Control
var _dialogue_who_label: Label
var _dialogue_text_label: Label
var _dialogue_touch_row: HBoxContainer

var _touch_controls: Control
var _portrait_poll: float = 0.0
var _web_portrait: bool = false
var _portrait_paused: bool = false


# ============================================================== lifecycle
func _ready() -> void:
	# QA 可通过环境变量 MINGYUE_SEED 固定随机种子，以复现整局模拟；
	# 正常运行不设置该变量时始终使用随机种子。
	stage_id = GameData.STAGE_DEFAULT
	var meta_stage: Node = get_node_or_null("/root/MetaProgression")
	if meta_stage != null and meta_stage.has_method("get_selected_stage"):
		var chosen_stage: String = str(meta_stage.get_selected_stage())
		if GameData.STAGES.has(chosen_stage):
			stage_id = chosen_stage
	var env_stage := OS.get_environment("MINGYUE_STAGE")
	if not env_stage.is_empty() and GameData.STAGES.has(env_stage):
		stage_id = env_stage
	stage_theme = str(GameData.stage_cfg(stage_id).get("theme", "bamboo"))
	_curse_timer = 0.0
	_freeze_timer = 0.0
	_boss_freeze_timer = 0.0
	obstacles.clear()
	_obstacle_keys.clear()
	_ob_grid.clear()
	_ob_grid_dirty = true
	var forced_seed := OS.get_environment("MINGYUE_SEED")
	if forced_seed.is_empty():
		rng.randomize()
	else:
		rng.seed = hash(forced_seed)
	coins = 0
	_coin_frac = 0.0
	_elite_index = 0
	_bosses.clear()
	_tide_index = 0
	_fog_active = false
	_ult_pulses_left = 0
	_ult_pulse_timer = 0.0
	_ult_pulse_cfg = {}
	_ult_cooldown_left = 0.0
	_ult_id = GameData.ULTIMATE_DEFAULT
	var meta: Node = get_node_or_null("/root/MetaProgression")
	if meta != null and meta.has_method("get_equipped_ultimate"):
		var chosen: String = str(meta.get_equipped_ultimate())
		if not GameData.ultimate_cfg(chosen).is_empty():
			_ult_id = chosen
	_build_world()
	_build_ui()
	_refresh_loadout()
	_refresh_hud()
	state = State.RUNNING
	AudioDirector.begin_run()
	_refresh_audio_state()
	if stage_theme == "foundry":
		_show_toast("赤炉机坊 • 击破深处无相石碑可得招募令 • 杀出生天", 3.4)
	else:
		_show_toast("竹影血夜 • 深处石碑藏有招募令 • 活下去，直到天明", 3.4)


func _build_world() -> void:
	_ground = ArenaGround.new()
	add_child(_ground)
	_ground.setup(self)

	_pool_root = Node2D.new()
	_pool_root.name = "Pools"
	_pool_root.z_index = -20
	add_child(_pool_root)

	_obstacle_root = Node2D.new()
	_obstacle_root.name = "Obstacles"
	_obstacle_root.z_index = -10
	add_child(_obstacle_root)

	_pickup_root = Node2D.new()
	_pickup_root.name = "Pickups"
	_pickup_root.z_index = -5
	add_child(_pickup_root)

	_telegraph_root = Node2D.new()
	_telegraph_root.name = "Telegraphs"
	_telegraph_root.z_index = -3
	add_child(_telegraph_root)

	_entity_root = Node2D.new()
	_entity_root.name = "Entities"
	add_child(_entity_root)

	_fx_root = Node2D.new()
	_fx_root.name = "Fx"
	add_child(_fx_root)
	_dn_layer = DamageNumberLayerScript.new()
	_dn_layer.name = "DamageNumbers"
	_fx_root.add_child(_dn_layer)

	_spawn_stage_stele()

	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.setup(self)
	player.global_position = Vector2.ZERO
	player.leveled_up.connect(_on_player_leveled_up)
	player.stats_changed.connect(_on_player_stats_changed)


# ============================================================== obstacles
## 登记一个实体障碍（去重）；已摧毁的 key 不会因区块重建而重生。
func register_obstacle(kind: String, pos: Vector2, params: Dictionary = {}) -> Obstacle:
	if _obstacle_root == null:
		return null
	var key: String = str(params.get("key", "%s@%d,%d" % [kind, roundi(pos.x), roundi(pos.y)]))
	if _obstacle_keys.has(key):
		return null
	_obstacle_keys[key] = true
	var ob := Obstacle.new()
	ob.name = "Obstacle_%s" % str(key).replace("@", "_").replace(",", "_").replace(".", "_")
	var ob_params: Dictionary = params.duplicate()
	var theme: String = str(ob_params.get("theme", stage_theme))
	ob_params["theme"] = theme
	ob.setup(self, kind, pos, ob_params)
	if ob.destructible and not ob_params.has("outcome"):
		var h: int = absi(int(ob_params.get("seed", absi(hash(key)))))
		var roll: float = float(h % 1000) / 1000.0
		var outcome: String = "heal"
		if theme == "foundry":
			if roll < 0.28:
				outcome = "heal"
			elif roll < 0.62:
				outcome = "clear"
			elif roll < 0.85:
				outcome = "freeze"
			else:
				outcome = "curse"
		else:
			if roll < 0.38:
				outcome = "heal"
			elif roll < 0.64:
				outcome = "clear"
			elif roll < 0.85:
				outcome = "freeze"
			else:
				outcome = "curse"
		ob.data["outcome"] = outcome
	_obstacle_root.add_child(ob)
	obstacles.append(ob)
	# 增量登记：网格已建立时直接插入新障碍，避免探索生成区块时反复整体重建。
	if _ob_grid_dirty:
		pass
	elif ob.alive and ob.solid:
		_grid_insert_obstacle(ob)
		var extent: float = _ob_extent(ob)
		if extent > _ob_max_radius:
			_ob_max_radius = extent
	return ob


func _spawn_stage_stele() -> void:
	var cfg: Dictionary = GameData.stage_cfg(stage_id)
	var relic_id: String = str(cfg.get("relic", ""))
	if relic_id == "":
		return
	var cpos: Vector2 = cfg.get("tomb_pos", Vector2(-1880.0, 1720.0))
	register_obstacle("stele", cpos, {
		"theme": stage_theme, "relic_id": relic_id, "outcome": "relic",
		"tomb_name": str(cfg.get("tomb_name", "古石碑")), "key": "stele_" + stage_id,
	})


func _ob_extent(ob: Obstacle) -> float:
	if ob.box_half.x > 0.0 and ob.box_half.y > 0.0:
		return maxf(ob.box_half.x + absf(ob.box_offset.x), ob.box_half.y + absf(ob.box_offset.y))
	return ob.radius


func _ob_box_rect(ob: Obstacle) -> Rect2:
	var c: Vector2 = ob.global_position + ob.box_offset
	return Rect2(c - ob.box_half, ob.box_half * 2.0)


## 障碍按真实包围盒（圆形障碍为外接正方形、房屋等箱体障碍为矩形）登记到覆盖的格子。
## 查询方只需按自己的形状范围取格即可命中的所有相交障碍，无需再加最大障碍半径。
func _grid_insert_obstacle(ob: Obstacle) -> void:
	var inv: float = 1.0 / OB_GRID_CELL
	var p: Vector2 = ob.global_position
	var x0: int
	var x1: int
	var y0: int
	var y1: int
	if ob.box_half.x > 0.0 and ob.box_half.y > 0.0:
		var rect: Rect2 = _ob_box_rect(ob)
		x0 = int(floor(rect.position.x * inv))
		x1 = int(floor(rect.end.x * inv))
		y0 = int(floor(rect.position.y * inv))
		y1 = int(floor(rect.end.y * inv))
	else:
		var r: float = ob.radius
		x0 = int(floor((p.x - r) * inv))
		x1 = int(floor((p.x + r) * inv))
		y0 = int(floor((p.y - r) * inv))
		y1 = int(floor((p.y + r) * inv))
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var k := Vector2i(cx, cy)
			var bucket = _ob_grid.get(k)
			if bucket == null:
				_ob_grid[k] = [ob]
			else:
				bucket.append(ob)


## 重建障碍空间网格：每个障碍按自身包围盒登记到覆盖到的所有格子。
## 障碍只在登记/摧毁时变化，调用方在脏标记置位时懒重建一次，之后每帧查询零重建成本。
func _rebuild_obstacle_grid() -> void:
	_ob_grid.clear()
	_ob_grid_dirty = false
	var max_r: float = 0.0
	for ob in obstacles:
		if not is_instance_valid(ob) or not ob.alive or not ob.solid:
			continue
		_grid_insert_obstacle(ob)
		var extent: float = _ob_extent(ob)
		if extent > max_r:
			max_r = extent
	_ob_max_radius = max_r


## 把实体位置推出所有实体障碍的碰撞体（主角与敌人都调用）。
## 圆形障碍按圆-圆推出，房屋等箱体障碍按圆-矩形推出；随后再处理第一张地图的河流禁行区。
func resolve_entity_collision(pos: Vector2, radius: float) -> Vector2:
	if _ob_grid_dirty:
		_rebuild_obstacle_grid()
	var result: Vector2 = pos
	var inv: float = 1.0 / OB_GRID_CELL
	# 障碍已按真实包围盒入格：查询格只需覆盖实体自身范围并向外预留一格。
	var reach: float = radius + OB_GRID_CELL
	var x0: int = int(floor((result.x - reach) * inv))
	var x1: int = int(floor((result.x + reach) * inv))
	var y0: int = int(floor((result.y - reach) * inv))
	var y1: int = int(floor((result.y + reach) * inv))
	var grid: Dictionary = _ob_grid
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var bucket = grid.get(Vector2i(cx, cy))
			if bucket == null:
				continue
			for ob in bucket:
				if not is_instance_valid(ob) or not ob.alive or not ob.solid:
					continue
				if ob.box_half.x > 0.0 and ob.box_half.y > 0.0:
					var rect: Rect2 = _ob_box_rect(ob)
					var closest := Vector2(
						clampf(result.x, rect.position.x, rect.end.x),
						clampf(result.y, rect.position.y, rect.end.y)
					)
					var diff_box: Vector2 = result - closest
					var d2_box: float = diff_box.length_squared()
					if d2_box >= radius * radius and d2_box > 0.0000001:
						continue
					if d2_box > 0.000001:
						result = closest + diff_box / sqrt(d2_box) * radius
					else:
						# 实体中心已落入箱体内部（传送/出生点）：推向最近的一面。
						var dl: float = result.x - rect.position.x
						var dr: float = rect.end.x - result.x
						var dt: float = result.y - rect.position.y
						var db: float = rect.end.y - result.y
						var nearest: float = minf(minf(dl, dr), minf(dt, db))
						if nearest == dl:
							result.x = rect.position.x - radius
						elif nearest == dr:
							result.x = rect.end.x + radius
						elif nearest == dt:
							result.y = rect.position.y - radius
						else:
							result.y = rect.end.y + radius
					continue
				var diff: Vector2 = result - ob.global_position
				var min_d: float = radius + ob.radius
				if absf(diff.x) > min_d or absf(diff.y) > min_d:
					continue
				var d2: float = diff.length_squared()
				if d2 < min_d * min_d:
					var d: float = sqrt(maxf(d2, 0.000001))
					var n: Vector2 = diff / d if d > 0.001 else Vector2.RIGHT
					result = ob.global_position + n * min_d
	if stage_id == "bamboo_night":
		result = _resolve_river_collision(result, radius)
	return result


## 第一张地图的河流：河面不可通行，只有木桥桥面（横跨河道的走廊）可以通过。
## 若实体的新位置在水面禁行带内且不在桥上，推回最近的岸；若只是从桥侧滑出桥面一点，则夹回桥缘。
func _resolve_river_collision(pos: Vector2, radius: float) -> Vector2:
	var margin: float = GameData.RIVER_SOLID_HALF + radius
	var delta: float = pos.x - GameData.river_x(pos.y)
	if absf(delta) >= margin:
		return pos
	var by: float = GameData.nearest_bridge_y(pos.y)
	var dy: float = pos.y - by
	if absf(dy) <= GameData.BRIDGE_WALK_HALF_WIDTH:
		return pos
	if absf(dy) <= GameData.BRIDGE_WALK_HALF_WIDTH + 12.0 + radius * 0.5:
		pos.y = by + signf(dy) * GameData.BRIDGE_WALK_HALF_WIDTH
		return pos
	pos.x = GameData.river_x(pos.y) + (margin if delta >= 0.0 else -margin)
	return pos


## 确保在河对岸生成的敌人/Boss 改到玩家所在一侧，避免它们隔着河永远够不到玩家。
func _align_spawn_to_player_side(pos: Vector2) -> Vector2:
	if stage_id != "bamboo_night" or player == null:
		return pos
	var pd: float = player.global_position.x - GameData.river_x(player.global_position.y)
	if absf(pd) <= GameData.RIVER_SOLID_HALF:
		return pos
	var sd: float = pos.x - GameData.river_x(pos.y)
	var gap: float = GameData.RIVER_SOLID_HALF + 2.0
	if pd > 0.0 and sd < gap:
		pos.x = GameData.river_x(pos.y) + maxf(absf(sd), gap)
	elif pd < 0.0 and sd > -gap:
		pos.x = GameData.river_x(pos.y) - maxf(absf(sd), gap)
	return pos


func is_point_blocked(pos: Vector2) -> bool:
	if _ob_grid_dirty:
		_rebuild_obstacle_grid()
	var inv: float = 1.0 / OB_GRID_CELL
	var reach: float = OB_GRID_CELL
	var x0: int = int(floor((pos.x - reach) * inv))
	var x1: int = int(floor((pos.x + reach) * inv))
	var y0: int = int(floor((pos.y - reach) * inv))
	var y1: int = int(floor((pos.y + reach) * inv))
	var grid: Dictionary = _ob_grid
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var bucket = grid.get(Vector2i(cx, cy))
			if bucket == null:
				continue
			for ob in bucket:
				if not is_instance_valid(ob) or not ob.alive or not ob.solid:
					continue
				if ob.box_half.x > 0.0 and ob.box_half.y > 0.0:
					if _ob_box_rect(ob).has_point(pos):
						return true
					continue
				if pos.distance_squared_to(ob.global_position) < ob.radius * ob.radius:
					return true
	return false


func is_spot_free(pos: Vector2, clearance: float = 40.0) -> bool:
	if _ob_grid_dirty:
		_rebuild_obstacle_grid()
	var inv: float = 1.0 / OB_GRID_CELL
	var reach: float = clearance + OB_GRID_CELL
	var x0: int = int(floor((pos.x - reach) * inv))
	var x1: int = int(floor((pos.x + reach) * inv))
	var y0: int = int(floor((pos.y - reach) * inv))
	var y1: int = int(floor((pos.y + reach) * inv))
	var grid: Dictionary = _ob_grid
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var bucket = grid.get(Vector2i(cx, cy))
			if bucket == null:
				continue
			for ob in bucket:
				if not is_instance_valid(ob) or not ob.alive:
					continue
				if ob.box_half.x > 0.0 and ob.box_half.y > 0.0:
					var rect: Rect2 = _ob_box_rect(ob)
					var closest := Vector2(clampf(pos.x, rect.position.x, rect.end.x), clampf(pos.y, rect.position.y, rect.end.y))
					if pos.distance_squared_to(closest) < clearance * clearance:
						return false
					continue
				var d: float = ob.radius + clearance
				if pos.distance_squared_to(ob.global_position) < d * d:
					return false
	if player != null and pos.distance_to(player.global_position) < clearance:
		return false
	return true


## 线段扫掠检测：子弹/刀光/飞旋镖撞上实体障碍即止；玩家弹幕可击伤可破坏物。
func block_projectile_at(from: Vector2, to: Vector2, radius: float, damage: float, team: String) -> bool:
	if _ob_grid_dirty:
		_rebuild_obstacle_grid()
	var seg: Vector2 = to - from
	var len2: float = seg.length_squared()
	var inv: float = 1.0 / OB_GRID_CELL
	var reach: float = radius * 0.5 + OB_GRID_CELL
	var x0: int = int(floor((minf(from.x, to.x) - reach) * inv))
	var x1: int = int(floor((maxf(from.x, to.x) + reach) * inv))
	var y0: int = int(floor((minf(from.y, to.y) - reach) * inv))
	var y1: int = int(floor((maxf(from.y, to.y) + reach) * inv))
	var grid: Dictionary = _ob_grid
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var bucket = grid.get(Vector2i(cx, cy))
			if bucket == null:
				continue
			for ob in bucket:
				if not is_instance_valid(ob) or not ob.alive or not ob.solid:
					continue
				if ob.box_half.x > 0.0 and ob.box_half.y > 0.0:
					var rect: Rect2 = _ob_box_rect(ob)
					var c: Vector2 = rect.get_center()
					var half: Vector2 = ob.box_half + Vector2(radius * 0.5, radius * 0.5)
					if _segment_hits_box(from, to, c, half):
						if damage > 0.0 and team == "player" and ob.destructible:
							ob.take_damage(damage)
						return true
					continue
				var t: float = 0.0 if len2 < 0.0001 else clampf((ob.global_position - from).dot(seg) / len2, 0.0, 1.0)
				var closest: Vector2 = from + seg * t
				var rr: float = ob.radius + radius * 0.5
				if closest.distance_squared_to(ob.global_position) <= rr * rr:
					if damage > 0.0 and team == "player" and ob.destructible:
						ob.take_damage(damage)
					return true
	return false


func _segment_hits_box(from: Vector2, to: Vector2, center: Vector2, half: Vector2) -> bool:
	var rel: Vector2 = from - center
	var d: Vector2 = to - from
	var tmin: float = 0.0
	var tmax: float = 1.0
	if absf(d.x) < 0.000001:
		if rel.x < -half.x or rel.x > half.x:
			return false
	else:
		var invx: float = 1.0 / d.x
		var tx1: float = (-half.x - rel.x) * invx
		var tx2: float = (half.x - rel.x) * invx
		if tx1 > tx2:
			var tmp: float = tx1
			tx1 = tx2
			tx2 = tmp
		tmin = maxf(tmin, tx1)
		tmax = minf(tmax, tx2)
		if tmin > tmax:
			return false
	if absf(d.y) < 0.000001:
		if rel.y < -half.y or rel.y > half.y:
			return false
	else:
		var invy: float = 1.0 / d.y
		var ty1: float = (-half.y - rel.y) * invy
		var ty2: float = (half.y - rel.y) * invy
		if ty1 > ty2:
			var tmpy: float = ty1
			ty1 = ty2
			ty2 = tmpy
		tmin = maxf(tmin, ty1)
		tmax = minf(tmax, ty2)
		if tmin > tmax:
			return false
	return true


## 镇岳锤重击：范围伤害 + 击退，并震碎范围内的可破坏物。
func hammer_slam(player_node: Node, center: Vector2, radius: float, damage: float, tint: Color = Color("#ffd98f")) -> void:
	if player_node == null:
		return
	for e in enemies:
		if not is_instance_valid(e) or not e.alive:
			continue
		var reach: float = radius + float(e.radius)
		if e.center().distance_squared_to(center) <= reach * reach:
			e.take_damage(damage)
			if not e.is_boss and e.has_method("apply_knockback"):
				e.apply_knockback((e.center() - center).normalized() * 34.0)
	for ob in obstacles:
		if not is_instance_valid(ob) or not ob.alive or not ob.destructible:
			continue
		var reach_ob: float = radius + ob.radius
		if ob.global_position.distance_squared_to(center) <= reach_ob * reach_ob:
			ob.take_damage(damage * 1.5)
	spawn_fx("ring", center, {"color": tint, "radius": radius, "duration": 0.42})
	spawn_fx("burst", center, {"color": tint, "radius": radius * 0.55, "count": 10, "duration": 0.35})
	_shake = maxf(_shake, 0.14)


func is_enemy_frozen(enemy: Node) -> bool:
	if _freeze_timer > 0.0 and (enemy == null or not bool(enemy.is_boss)):
		return true
	if _boss_freeze_timer > 0.0 and enemy != null and bool(enemy.is_boss):
		return true
	return false


func is_curse_active() -> bool:
	return _curse_timer > 0.0


## 可破坏物被击破：触发掉落/清场/凝滞/秽气 或 石碑中的招募令。
func on_obstacle_destroyed(ob: Obstacle) -> void:
	# 注意：Obstacle.take_damage 在回调前已将 ob.alive 置为 false，这里只校验实例有效。
	if not is_instance_valid(ob) or ob.destroyed_rewarded:
		return
	ob.destroyed_rewarded = true
	_ob_grid_dirty = true
	var pos: Vector2 = ob.global_position
	var theme: String = str(ob.data.get("theme", stage_theme))
	var outcome: String = str(ob.data.get("outcome", "heal"))
	spawn_fx("burst", pos, {"color": Color("#ffd9a0") if theme == "bamboo" else Color("#8fd8ff"), "radius": 24.0, "count": 10, "duration": 0.42})
	if ob.kind == "stele" or outcome == "relic":
		var relic_id: String = str(ob.data.get("relic_id", ""))
		var meta: Node = get_node_or_null("/root/MetaProgression")
		var already: bool = meta != null and meta.has_method("has_relic") and bool(meta.has_relic(relic_id))
		if relic_id != "" and not already:
			AudioDirector.play_sfx("boss_die", -4.0)
			spawn_fx("ring", pos, {"color": C_GOLD, "radius": 110.0, "duration": 0.8})
			_shake = maxf(_shake, 0.3)
			_spawn_pickup("relic", pos, {"relic_id": relic_id, "pop": 40.0})
			_show_toast("%s 碎裂 • 招募令即将现世" % ob.display_name, 2.8)
		else:
			# 招募令已得：碑中另化清场灵药与回血葫芦，避免白跑。
			AudioDirector.play_sfx("pickup_magnet")
			_blast_clear(pos)
			_spawn_pickup("heal", pos + Vector2(-18.0, 6.0), {"value": 26.0, "pop": 44.0})
			_spawn_pickup("heal", pos + Vector2(18.0, 4.0), {"value": 26.0, "pop": 44.0})
			_show_toast("%s • 碑中另有灵药，已化清场之机" % ob.display_name, 2.8)
		return
	match outcome:
		"clear":
			AudioDirector.play_sfx("boss_cast", -3.0)
			spawn_fx("ring", pos, {"color": Color("#ffe0a0"), "radius": 90.0, "duration": 0.55})
			_blast_clear(pos)
			_show_toast("崩物清场！身周妖氛尽散", 2.4)
		"freeze":
			AudioDirector.play_sfx("ultimate_myriad")
			_freeze_timer = maxf(_freeze_timer, FREEZE_DURATION)
			_boss_freeze_timer = maxf(_boss_freeze_timer, BOSS_FREEZE_DURATION)
			spawn_fx("ring", pos, {"color": Color("#a9e6ff"), "radius": 140.0, "duration": 0.6})
			for e in enemies:
				if is_instance_valid(e) and e.alive:
					spawn_fx("sparkle", e.center(), {"color": Color("#bfefff"), "radius": 16.0, "duration": 0.35})
			_show_toast("霜封 %d 秒 • 妖物凝滞" % int(FREEZE_DURATION), 2.4)
		"curse":
			AudioDirector.play_sfx("boss_enrage", -6.0)
			_curse_timer = CURSE_DURATION
			spawn_fx("ring", pos, {"color": Color("#c06bff"), "radius": 130.0, "duration": 0.7})
			_shake = maxf(_shake, 0.2)
			# 秽气立时引怪：玩家周围 4 只小怪涌来（负面但可控，不能把拆物变成自杀）
			for i in range(4):
				if enemies.size() >= MAX_ENEMIES:
					break
				var ang: float = TAU * float(i) / 4.0 + rng.randf_range(-0.2, 0.2)
				var spos: Vector2 = (player.global_position if player != null else pos) + Vector2.RIGHT.rotated(ang) * rng.randf_range(300.0, 360.0)
				_spawn_enemy(_pick_enemy_kind(), spos)
			_show_toast("秽气翻涌！8 秒内怪物更密", 2.6)
		_:
			AudioDirector.play_sfx("pickup_heal")
			_spawn_pickup("heal", pos + Vector2(-8.0, 4.0), {"value": 24.0, "pop": 40.0})
			if theme == "foundry":
				_spawn_pickup("heal", pos + Vector2(14.0, -2.0), {"value": 22.0, "pop": 44.0})
			_show_toast("破物得药 • 回复气血", 2.0)


## 清屏冲击：重创并击退玩家周围 360 范围内的敌人，不直接秒杀 Boss。
func _blast_clear(origin: Vector2) -> void:
	if player == null:
		return
	var center: Vector2 = player.global_position
	var radius: float = 360.0
	var dmg: float = 140.0 + elapsed * 0.6
	spawn_fx("ring", center, {"color": Color("#ffd27a"), "radius": radius, "duration": 0.6})
	spawn_fx("burst", center, {"color": Color("#fff0c0"), "radius": radius * 0.6, "count": 18, "duration": 0.5})
	_shake = maxf(_shake, 0.32)
	for e in enemies:
		if not is_instance_valid(e) or not e.alive:
			continue
		if e.center().distance_squared_to(center) <= radius * radius:
			var amount: float = dmg * (0.4 if e.is_boss else 1.0)
			e.take_damage(amount)
			if e.alive and not e.is_boss and e.has_method("apply_knockback"):
				var push: Vector2 = e.center() - center
				e.apply_knockback(push.normalized() * 56.0 if push.length() > 0.01 else Vector2.ZERO)


# ================================================================= main loop
func _process(delta: float) -> void:
	_update_vignette(delta)
	_refresh_audio_state()
	_update_touch_controls(delta)
	if state != State.RUNNING or player == null or not player.alive:
		return
	elapsed += delta
	_spawn_accum += delta
	_fx_tokens = minf(FX_SPARK_TOKEN_MAX, _fx_tokens + FX_SPARK_TOKEN_RATE * delta)
	_pool_text_cd = maxf(0.0, _pool_text_cd - delta)
	_shake = maxf(0.0, _shake - delta)
	_curse_timer = maxf(0.0, _curse_timer - delta)
	_freeze_timer = maxf(0.0, _freeze_timer - delta)
	_boss_freeze_timer = maxf(0.0, _boss_freeze_timer - delta)
	_update_ultimate(delta)

	if player.camera != null:
		if _shake > 0.0:
			player.camera.offset = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * (7.0 * _shake / 0.25)
		else:
			player.camera.offset = Vector2.ZERO

	_update_spawning(delta)
	_update_bosses()
	_update_events(delta)
	_update_view_culling()
	_separate_enemies()
	_prune_lists()
	_update_toast(delta)
	_update_boss_intro(delta)
	_hud_refresh_accum += delta
	if _hud_refresh_accum >= HUD_REFRESH_INTERVAL:
		_hud_refresh_accum = 0.0
		_refresh_hud()

	if elapsed >= GameData.RUN_DURATION:
		# 12 分钟硬性终局：终局 Boss 已伏诛则天明凯旋，否则血月收命直接落败。
		if final_boss_dead:
			_finish_run(true)
		else:
			_finish_run(false, true)


func _unhandled_input(event: InputEvent) -> void:
	# 升级面板的 W/S 没有映射到 ui_up/ui_down，不会自动驱动按钮焦点；这里显式切换。
	# 方向键与 Enter 仍交给 Godot 的焦点/按钮系统处理，避免同一按键被触发两次。
	if event is InputEventKey and event.pressed and state == State.LEVEL_UP:
		var nav_key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if nav_key == KEY_W or nav_key == KEY_S:
			_move_level_up_focus(-1 if nav_key == KEY_W else 1)
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if state == State.DIALOGUE:
			if key == KEY_E or key == KEY_SPACE or key == KEY_ENTER or key == KEY_KP_ENTER:
				_advance_dialogue()
				get_viewport().set_input_as_handled()
				return
			if key == KEY_ESCAPE:
				_close_dialogue()
				get_viewport().set_input_as_handled()
				return
		elif state == State.RUNNING:
			if key == KEY_E:
				_open_dialogue()
				get_viewport().set_input_as_handled()
				return
			if key == KEY_SPACE:
				_try_cast_ultimate()
				get_viewport().set_input_as_handled()
				return
		if state == State.LEVEL_UP:
			var idx: int = -1
			match key:
				KEY_1, KEY_KP_1:
					idx = 0
				KEY_2, KEY_KP_2:
					idx = 1
				KEY_3, KEY_KP_3:
					idx = 2
			if idx >= 0 and idx < _active_choices.size():
				_on_upgrade_chosen(_active_choices[idx])
				get_viewport().set_input_as_handled()
				return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause_game"):
		if state == State.RUNNING:
			_pause_game()
			get_viewport().set_input_as_handled()
		elif state == State.PAUSED:
			_resume_game()
			get_viewport().set_input_as_handled()


# ------------------------------------------------------------- audio & ultimate
func _refresh_audio_state() -> void:
	# 每帧把“是否在战斗 / 是否有 Boss”同步给配乐导演，切换只靠分层淡入淡出，不重启播放器。
	var run_like: bool = state == State.RUNNING or state == State.LEVEL_UP or state == State.PAUSED or state == State.DIALOGUE
	var boss_alive: bool = _boss != null and is_instance_valid(_boss) and _boss.alive
	var any_enemy_alive: bool = false
	if run_like:
		for e in enemies:
			if is_instance_valid(e) and e.alive:
				any_enemy_alive = true
				break
	AudioDirector.set_boss_active(run_like and boss_alive)
	AudioDirector.set_combat_active(run_like and (any_enemy_alive or boss_alive))


func _ult_stat(stat: String) -> float:
	var meta: Node = get_node_or_null("/root/MetaProgression")
	if meta != null and meta.has_method("ultimate_stat") and not _ult_id.is_empty():
		return float(meta.ultimate_stat(_ult_id, stat))
	return 1.0


func _update_ultimate(delta: float) -> void:
	if _ult_cooldown_left > 0.0:
		_ult_cooldown_left = maxf(0.0, _ult_cooldown_left - delta)
	# 多段大招（赤霄敕 / 万剑归宗）在持续时间内按 interval 连续落点。
	if _ult_pulses_left > 0:
		_ult_pulse_timer -= delta
		while _ult_pulse_timer <= 0.0 and _ult_pulses_left > 0:
			_ult_pulses_left -= 1
			_execute_ult_pulse(_ult_pulse_cfg)
			_ult_pulse_timer += maxf(0.05, float(_ult_pulse_cfg.get("interval", 0.3)))
	if _ultimate_charge < ULT_MAX and _ult_cooldown_left <= 0.0:
		_add_ultimate_charge(ULT_PASSIVE_GAIN * delta)


func _add_ultimate_charge(amount: float) -> void:
	# 大招释放后进入余韵，期间不再蓄力，避免中后期无限空格清屏。
	if _ult_cooldown_left > 0.0 or _ultimate_charge >= ULT_MAX or amount <= 0.0:
		return
	_ultimate_charge = minf(ULT_MAX, _ultimate_charge + amount * _ult_stat("charge"))
	if _ultimate_charge >= ULT_MAX:
		AudioDirector.play_sfx("ultimate_ready")


func _try_cast_ultimate() -> void:
	if state != State.RUNNING or player == null or not player.alive:
		return
	if _ultimate_charge < ULT_MAX:
		# 未蓄满时轻点提示音（走 50ms 冷却池），不打断操作。
		AudioDirector.play_sfx("ui_click", -8.0)
		return
	if _ult_cooldown_left > 0.0:
		AudioDirector.play_sfx("ui_click", -8.0)
		return
	var cfg: Dictionary = GameData.ultimate_cfg(_ult_id)
	if cfg.is_empty():
		return
	_ultimate_charge = 0.0
	_ult_cooldown_left = ULT_COOLDOWN
	_ult_pulse_cfg = cfg
	var total_pulses: int = maxi(1, int(cfg.get("pulses", 1)))
	_ult_pulses_left = total_pulses - 1
	_ult_pulse_timer = float(cfg.get("interval", 0.3))
	# 大招：配乐压低 6dB；技能音效在独立 SFX 总线上，不受配乐压低影响。
	AudioDirector.play_sfx(str(cfg.get("sfx", "ultimate_cast")))
	var duration: float = float(cfg.get("duration", 0.0))
	AudioDirector.duck_for("ultimate", maxf(ULT_DUCK_SECONDS, duration + 0.4))
	_execute_ult_pulse(cfg)
	_refresh_hud()


func _execute_ult_pulse(cfg: Dictionary) -> void:
	if player == null or not player.alive:
		return
	var caster_pos: Vector2 = player.global_position
	var fx_pos: Vector2 = caster_pos + Vector2(0, -10)
	var color: Color = cfg.get("color", C_GOLD)
	var radius: float = float(cfg.get("base_radius", ULT_RADIUS)) * _ult_stat("range")
	var damage: float = float(cfg.get("base_damage", ULT_DAMAGE)) * _ult_stat("damage") * player.damage_mult()
	var vfx: String = str(cfg.get("vfx", "moon"))
	var total_pulses: int = maxi(1, int(cfg.get("pulses", 1)))
	match vfx:
		"fire":
			spawn_fx("ring", fx_pos, {"color": color, "radius": radius, "duration": 0.5})
			spawn_fx("burst", fx_pos, {"color": Color("#ffd27a"), "radius": radius * 0.55, "count": 18, "duration": 0.45})
			_shake = maxf(_shake, 0.2)
		"sword":
			spawn_fx("ring", fx_pos, {"color": color, "radius": radius * 0.86, "duration": 0.42})
			spawn_fx("burst", fx_pos, {"color": color, "radius": radius * 0.45, "count": 10, "duration": 0.34})
			_shake = maxf(_shake, 0.13)
		_:
			spawn_fx("ring", fx_pos, {"color": color, "radius": radius, "duration": 0.72})
			spawn_fx("ring", fx_pos, {"color": Color("#fff6dc"), "radius": radius * 0.62, "duration": 0.5})
			spawn_fx("burst", fx_pos, {"color": Color("#ffe9b0"), "radius": 34.0, "count": 16, "duration": 0.55})
			_shake = maxf(_shake, 0.34)
	var hit_any: bool = false
	var show_numbers: bool = total_pulses <= 4 or _ult_pulses_left == 0
	for e in enemies:
		if not is_instance_valid(e) or not e.alive:
			continue
		if e.center().distance_to(caster_pos) <= radius + e.radius:
			hit_any = true
			e.take_damage(damage, true, show_numbers)
	if hit_any:
		AudioDirector.play_sfx("enemy_hit", -2.0)


func _open_dialogue() -> void:
	if state != State.RUNNING or _dialogue_overlay == null:
		return
	state = State.DIALOGUE
	_dialogue_index = 0
	_dialogue_overlay.visible = true
	if TouchMode.is_touch() and _loadout_panel != null:
		# 触屏端装备面板在底部正中，会从对话面板下方露出；对话期间先收起。
		_loadout_panel.visible = false
	_refresh_dialogue()
	# 以“存在即压低”的方式常驻请求，对话关闭时显式释放。
	AudioDirector.duck_for("dialogue", 3600.0)
	AudioDirector.play_sfx("dialogue_open")


func _advance_dialogue() -> void:
	if state != State.DIALOGUE:
		return
	if _dialogue_index + 1 < DIALOGUE_LINES.size():
		_dialogue_index += 1
		_refresh_dialogue()
		AudioDirector.play_sfx("ui_hover", 6.0)
	else:
		_close_dialogue()


func _close_dialogue() -> void:
	if state != State.DIALOGUE:
		return
	if _dialogue_overlay != null:
		_dialogue_overlay.visible = false
	if _loadout_panel != null:
		_loadout_panel.visible = true
	AudioDirector.release_duck("dialogue")
	AudioDirector.play_sfx("dialogue_close")
	state = State.RUNNING


func _refresh_dialogue() -> void:
	if _dialogue_who_label == null or _dialogue_text_label == null:
		return
	var line: Dictionary = DIALOGUE_LINES[clampi(_dialogue_index, 0, DIALOGUE_LINES.size() - 1)]
	var speaker: String = str(line["who"])
	if speaker == "孤刃客" and player != null and player.has_method("display_name"):
		speaker = str(player.display_name())
	_dialogue_who_label.text = speaker
	_dialogue_text_label.text = str(line["text"])


# ================================================================== spawning
func _phase_id() -> String:
	return str(GameData.phase_for(elapsed).get("id", "climb"))


func _update_spawning(delta: float) -> void:
	# 精英按固定时间点切入（30 分钟长局：2 分钟起每约 4.5 分钟一位，全部为近战精英）。
	var elite_schedule: Array = GameData.stage_elites(stage_id)
	while _elite_index < elite_schedule.size() and elapsed >= float(elite_schedule[_elite_index]["time"]):
		var conf: Dictionary = elite_schedule[_elite_index]
		_elite_index += 1
		_spawn_elite(str(conf["kind"]), str(conf["name"]), float(conf["hp"]))
	if enemies.size() >= MAX_ENEMIES:
		_spawn_accum = minf(_spawn_accum, _spawn_interval())
		return
	var guard: int = 0
	while _spawn_accum >= _spawn_interval() and guard < 8:
		_spawn_accum -= _spawn_interval()
		guard += 1
		if enemies.size() >= MAX_ENEMIES:
			_spawn_accum = 0.0
			break
		_spawn_wave()


func _spawn_interval() -> float:
	# 五段式曲线：暮色（教学缓冲）→ 血潮（爬坡最紧）→ 剑意（成型爽感）→ 宗主（高潮）→ 收命（终局压测）。
	var ph: Dictionary = GameData.phase_for(elapsed)
	var ph_t: float = clampf((elapsed - float(ph["start"])) / maxf(1.0, float(ph["end"]) - float(ph["start"])), 0.0, 1.0)
	var base: float = 0.95
	match str(ph["id"]):
		"dusk":
			base = lerpf(0.95, 0.80, ph_t)
		"climb":
			base = lerpf(0.82, 0.48, ph_t)
		"surge":
			base = lerpf(0.50, 0.38, ph_t)
		"peak":
			base = 0.36
		"dawn":
			base = lerpf(0.36, 0.30, ph_t)
	if _boss != null:
		base *= 1.06
	if _curse_timer > 0.0:
		# 秽气翻涌：8 秒内刷怪间隔明显缩短（约三成），制造压力但不直接逼死玩家。
		base *= 0.70
	if final_boss_dead and elapsed >= GameData.RUN_DURATION:
		base = 10.0
	return base


func _spawn_wave() -> void:
	# 30 分钟长局：暮色只出零散山匪；血潮起按小队混编；剑意之后重甲渐多；
	# 寒符 / 电弧等远程散兵全程压制在个位数权重，避免满屏弹幕。
	var pid: String = _phase_id()
	var progress: float = clampf(elapsed / GameData.RUN_DURATION, 0.0, 1.0)
	var group: int = 1
	var squad_chance: float = 0.0
	match pid:
		"dusk":
			group = 1 + (1 if elapsed > 170.0 and rng.randf() < 0.35 else 0)
		"climb":
			group = 2 + int(floor((elapsed - 300.0) / 120.0))
			squad_chance = 0.28 + 0.12 * progress
		"surge":
			group = 5 + int(floor((elapsed - 960.0) / 240.0))
			squad_chance = 0.42
		"peak":
			group = 7
			squad_chance = 0.52
		"dawn":
			group = 7 + (1 if elapsed > 1760.0 else 0)
			squad_chance = 0.56
	# 镜头拉远后一屏可见范围更大：单波怪量同比例上调，保持甚至加强怪潮的压迫感。
	group = int(ceil(float(group) * WAVE_GROUP_MULT))
	if pid != "dusk" and rng.randf() < clampf(progress * 0.5, 0.0, 0.45):
		group += 1
	if _curse_timer > 0.0:
		group += 1
	if rng.randf() < squad_chance:
		_spawn_squad(group)
		return
	for i in range(group):
		if enemies.size() >= MAX_ENEMIES:
			break
		var ang: float = rng.randf_range(0.0, TAU)
		var radius: float = rng.randf_range(510.0, 590.0)
		var pos: Vector2 = player.global_position + Vector2.RIGHT.rotated(ang) * radius
		_spawn_enemy(_pick_enemy_kind(), pos)


func _spawn_squad(group: int) -> void:
	var pool: Array = []
	var total_weight: float = 0.0
	for sq in GameData.stage_squads(stage_id):
		if elapsed >= float(sq["min_time"]) and elapsed < float(sq["max_time"]):
			pool.append(sq)
			total_weight += float(sq["weight"])
	if pool.is_empty():
		return
	var roll: float = rng.randf() * total_weight
	var chosen: Dictionary = pool[0]
	for sq in pool:
		roll -= float(sq["weight"])
		if roll <= 0.0:
			chosen = sq
			break
	var comp: Array = chosen["comp"]
	var base_ang: float = rng.randf_range(0.0, TAU)
	var count: int = mini(maxi(group, comp.size()), 12)
	for i in range(count):
		if enemies.size() >= MAX_ENEMIES:
			break
		var kind: String = str(comp[i % comp.size()])
		var ang: float = base_ang + TAU * float(i) / float(count) + rng.randf_range(-0.18, 0.18)
		var radius: float = rng.randf_range(510.0, 590.0)
		var pos: Vector2 = player.global_position + Vector2.RIGHT.rotated(ang) * radius
		_spawn_enemy(kind, pos)


func _pick_enemy_kind() -> String:
	# 兵种池随阶段解锁：暮色仅山匪；血潮加入疾影刺客与邪教武僧；
	# 剑意起以铁甲护院为主；寒符弟子只是低概率点缀，弹幕压力大幅降低。
	# 第二关（iron_foundry）由 GameData.STAGE_ENEMY_WEIGHTS 提供未来机兵权重。
	var weights: Dictionary = GameData.stage_enemy_weights(stage_id, _phase_id(), elapsed).duplicate()
	if weights.is_empty():
		weights = {"bandit": 1.0}
	var total: float = 0.0
	for k in weights.keys():
		total += float(weights[k])
	var roll: float = rng.randf() * maxf(0.01, total)
	var acc: float = 0.0
	for k in weights.keys():
		acc += float(weights[k])
		if roll <= acc:
			return str(k)
	return "bandit"


func _spawn_enemy(kind: String, pos: Vector2, hp_scale: float = 1.0, elite: bool = false) -> Enemy:
	# 怪潮数量上涨的同时，个体血量/伤害也稳步抬升，避免后期玩家割草失去压力。
	var phase_mult: float = 1.0
	match _phase_id():
		"dusk": phase_mult = 0.90
		"climb": phase_mult = 1.08
		"surge": phase_mult = 1.0
		"peak": phase_mult = 1.12
		"dawn": phase_mult = 1.25
	# 30 分钟长局：个体成长曲线拉长，避免后期纯靠数值堆叠把合成流派压死。
	var hp_mult: float = (1.0 + elapsed / 195.0) * hp_scale * phase_mult
	var dmg_mult: float = (1.0 + elapsed / 660.0) * (1.0 + (phase_mult - 1.0) * 0.6)
	var spawn_radius: float = float(GameData.ENEMIES.get(kind, {}).get("radius", 15.0))
	pos = _align_spawn_to_player_side(pos)
	pos = resolve_entity_collision(pos, spawn_radius)
	var e := Enemy.new()
	e.setup(self, kind, hp_mult, dmg_mult, {}, elite)
	e.position = pos
	_entity_root.add_child(e)
	enemies.append(e)
	return e


func _spawn_elite(kind: String, display: String, hp_mult: float) -> void:
	if player == null:
		return
	var ang: float = rng.randf_range(0.0, TAU)
	var pos: Vector2 = player.global_position + Vector2.RIGHT.rotated(ang) * 560.0
	# Enemy.setup 的 elite 分支已含 6.5 倍气血与完整视觉放大；这里的 hp_mult
	# 表示“相对同时段普通怪的总倍率”，所以传入前先除掉那 6.5 倍。
	var e: Enemy = _spawn_enemy(kind, pos, hp_mult / 6.5, true)
	e.display_name = display
	spawn_fx("ring", pos + Vector2(0, -14), {"color": C_GOLD, "radius": 76.0, "duration": 0.65})
	_show_toast("精英 · %s 现身！" % display, 2.4)


## 怪潮越晚越密，单只怪的灵蕴也随时间升值；配合玩家侧的四次升级曲线与
## 境界带来的气血、移速、伤害成长，
## 结果仍是“前期连升、后期一重比一重慢”。
func _xp_reward_multiplier() -> int:
	# 灵蕴升值放缓：后期一重仍要多杀一大截，而不是越杀越升级。
	return 1 + int(elapsed / 180.0)


func _update_bosses() -> void:
	for i in range(_bosses.size() - 1, -1, -1):
		if not is_instance_valid(_bosses[i]) or not _bosses[i].alive:
			_bosses.remove_at(i)
	var boss_schedule: Array = GameData.stage_boss_schedule(stage_id)
	while boss_index < boss_schedule.size():
		var conf: Dictionary = boss_schedule[boss_index]
		if elapsed < float(conf["time"]):
			break
		_spawn_boss(conf)
		boss_index += 1
	_boss = _bosses[_bosses.size() - 1] if not _bosses.is_empty() else null
	if _boss != null:
		AudioDirector.set_boss_active(true)


func _update_events(_delta: float) -> void:
	while _tide_index < GameData.TIDES.size() and elapsed >= float(GameData.TIDES[_tide_index]["time"]):
		var count: int = int(GameData.TIDES[_tide_index]["count"])
		_tide_index += 1
		_spawn_tide(count)
	var fog_now: bool = GameData.is_fog_time(elapsed)
	if fog_now != _fog_active:
		_fog_active = fog_now
		_show_toast("夜雾弥漫 • 视野与拾取范围收窄" if fog_now else "雾散云开", 2.6 if fog_now else 1.4)


func _spawn_tide(count: int) -> void:
	if player == null:
		return
	var spawned: int = 0
	for i in range(count):
		if enemies.size() >= MAX_ENEMIES:
			break
		var ang: float = TAU * float(i) / float(count) + rng.randf_range(-0.15, 0.15)
		var radius: float = rng.randf_range(495.0, 555.0)
		var pos: Vector2 = player.global_position + Vector2.RIGHT.rotated(ang) * radius
		_spawn_enemy(_pick_enemy_kind(), pos)
		spawned += 1
	if spawned > 0:
		_show_toast("机群压境！" if stage_theme == "foundry" else "血潮来袭！", 2.4)
		_shake = maxf(_shake, 0.16)
		AudioDirector.play_sfx("boss_cast", -6.0)


func is_fog_active() -> bool:
	return _fog_active


func _spawn_boss(conf: Dictionary) -> void:
	var ang: float = -PI / 2.0 + rng.randf_range(-0.35, 0.35)
	var pos: Vector2 = player.global_position + Vector2.RIGHT.rotated(ang) * BOSS_HUD_OFFSET
	pos = _align_spawn_to_player_side(pos)
	pos = resolve_entity_collision(pos, 40.0)
	var boss := Enemy.new()
	boss.setup(self, str(conf.get("kind", "boss_guardian")), 1.0, 1.0, conf)
	boss.position = pos
	_entity_root.add_child(boss)
	enemies.append(boss)
	_bosses.append(boss)
	_boss = boss
	AudioDirector.set_boss_active(true)
	AudioDirector.play_sfx("boss_spawn")
	var ring_color: Color = Color("#ffc06b") if boss.is_final_boss else (conf.get("telegraph_color", Color("#ff7a66")) as Color)
	spawn_fx("ring", pos + Vector2(0, -16), {"color": ring_color, "radius": 88.0, "duration": 0.8})
	_shake = maxf(_shake, 0.22)
	_show_toast("%s 现身！" % boss.display_name, 2.8)
	_show_boss_intro(boss)


## 强敌登场：在左下（触屏在左上）弹出 Boss 半身立绘卡片，数秒后淡出。
func _show_boss_intro(boss: Enemy) -> void:
	if _boss_intro_card == null or boss == null or not is_instance_valid(boss):
		return
	var portrait_path: String = "res://assets/art/characters/%s/portrait.png" % boss.kind
	_boss_intro_portrait.texture = ArtRegistry.texture("characters/%s/portrait" % boss.kind, portrait_path)
	_boss_intro_name.text = boss.display_name
	if boss.is_final_boss:
		_boss_intro_tag.text = "最 终 决 战"
		_boss_intro_tag.add_theme_color_override("font_color", Color("#ff8f73"))
	else:
		_boss_intro_tag.text = "强 敌 现 身"
		_boss_intro_tag.add_theme_color_override("font_color", Color("#ffc46b"))
	_boss_intro_card.visible = true
	_boss_intro_card.modulate.a = 1.0
	_boss_intro_timer = 3.4


func _update_boss_intro(delta: float) -> void:
	if _boss_intro_card == null or not _boss_intro_card.visible:
		return
	_boss_intro_timer -= delta
	if _boss_intro_timer <= 0.0:
		_boss_intro_card.visible = false
		_boss_intro_timer = 0.0
	elif _boss_intro_timer < 0.5:
		_boss_intro_card.modulate.a = clampf(_boss_intro_timer / 0.5, 0.0, 1.0)


func summon_boss_adds(pos: Vector2, is_final: bool) -> void:
	if state != State.RUNNING:
		return
	var count: int = 5 if is_final else 4
	spawn_fx("ring", pos + Vector2(0, -14), {"color": Color("#e06758"), "radius": 62.0, "duration": 0.6})
	for i in range(count):
		var kind: String = "monk" if (i == 0 or (is_final and i == count - 1)) else ("assassin" if i % 2 == 0 else "bandit")
		if stage_theme == "foundry":
			kind = "bulwark_frame" if (i == 0 or (is_final and i == count - 1)) else ("saber_android" if i % 2 == 0 else "patrol_bot")
		var ang: float = TAU * float(i) / float(count) + rng.randf_range(-0.25, 0.25)
		var spawn_pos: Vector2 = pos + Vector2.RIGHT.rotated(ang) * rng.randf_range(48.0, 78.0)
		_spawn_enemy(kind, spawn_pos, 0.85)


func announce_boss_enrage() -> void:
	var boss_name: String = "血衣宗主"
	if _boss != null and is_instance_valid(_boss):
		boss_name = _boss.display_name
		spawn_fx("ring", _boss.center(), {"color": Color("#ff5a4a"), "radius": 96.0, "duration": 0.8})
		AudioDirector.set_boss_enraged(true)
	AudioDirector.play_sfx("boss_enrage")
	if stage_theme == "foundry":
		_show_toast("炉心过载 • %s 狂暴！" % boss_name, 3.0)
	else:
		_show_toast("血月当空 • %s 狂暴！" % boss_name, 3.0)
	_shake = maxf(_shake, 0.3)


func play_cast_sfx() -> void:
	AudioDirector.play_sfx("boss_cast")
	if _boss != null and is_instance_valid(_boss):
		spawn_fx("dust", _boss.center(), {"color": Color("#ff7a66"), "radius": 22.0, "duration": 0.3})


# ------------------------------------------------------------ enemy helpers
func get_active_enemies() -> Array:
	return enemies


## 敌人空间哈希（每帧惰性重建）：供投射物 / 环绕飞剑做近似邻域查询，避免「每个投射物每帧扫描全部敌人」。
const ENEMY_GRID_CELL: float = 64.0
var _enemy_grid: Dictionary = {}
var _enemy_grid_frame: int = -1
var _enemy_grid_max_radius: float = 0.0


func _rebuild_enemy_grid() -> void:
	_enemy_grid.clear()
	_enemy_grid_frame = Engine.get_process_frames()
	var inv: float = 1.0 / ENEMY_GRID_CELL
	var max_r: float = 0.0
	for e in enemies:
		if not is_instance_valid(e) or not e.alive:
			continue
		var c: Vector2 = e.center()
		var er: float = float(e.radius) * float(e.body_scale)
		if er > max_r:
			max_r = er
		var key: int = (int(floor(c.x * inv)) << 20) + int(floor(c.y * inv))
		var bucket = _enemy_grid.get(key)
		if bucket == null:
			_enemy_grid[key] = [e]
		else:
			bucket.append(e)
	_enemy_grid_max_radius = max_r


## 返回落在 (pos, radius) 覆盖格子内的候选敌人；即使宿主本帧尚未处理完位置更新也留了位移余量，
## 调用方仍必须做精确距离 / 命中判定。
func get_enemies_near(pos: Vector2, radius: float) -> Array:
	if _enemy_grid_frame != Engine.get_process_frames():
		_rebuild_enemy_grid()
	var result: Array = []
	var reach: float = radius + _enemy_grid_max_radius + 24.0
	var inv: float = 1.0 / ENEMY_GRID_CELL
	var x0: int = int(floor((pos.x - reach) * inv))
	var x1: int = int(floor((pos.x + reach) * inv))
	var y0: int = int(floor((pos.y - reach) * inv))
	var y1: int = int(floor((pos.y + reach) * inv))
	if x1 - x0 > 64 or y1 - y0 > 64:
		for e in enemies:
			if is_instance_valid(e) and e.alive:
				result.append(e)
		return result
	for cx in range(x0, x1 + 1):
		var row_base: int = cx << 20
		for cy in range(y0, y1 + 1):
			var bucket = _enemy_grid.get(row_base + cy)
			if bucket != null:
				for e in bucket:
					result.append(e)
	return result


func find_nearest_enemy(origin: Vector2, max_range: float) -> Variant:
	var best = null
	var best_d2: float = max_range * max_range
	for e in enemies:
		if not is_instance_valid(e) or not e.alive:
			continue
		var d2: float = origin.distance_squared_to(e.center())
		if d2 <= best_d2:
			best_d2 = d2
			best = e
	return best


## 世界坐标是否落在镜头可视范围（加缓冲带）内；用于隐藏屏幕外的敌人/拾取物与特效。
func _is_world_pos_in_view(pos: Vector2, extra: float = 0.0) -> bool:
	if player == null:
		return true
	var center: Vector2 = player.global_position + CAMERA_FOCUS_OFFSET
	var half_w: float = VIEW_W * 0.5 / GameData.CAMERA_ZOOM + VIEW_MARGIN_X + extra
	var half_h: float = VIEW_H * 0.5 / GameData.CAMERA_ZOOM + VIEW_MARGIN_Y + extra
	return absf(pos.x - center.x) <= half_w and absf(pos.y - center.y) <= half_h


## 屏幕外裁剪：把离开可视范围（含缓冲带）的普通敌人与拾取物整体隐藏并暂停精灵动画，
## 回到屏内再恢复。Boss 始终保留可见，避免整场战斗“看不见 Boss 出招”。
## 这只影响绘制与视觉逻辑，敌人 AI/碰撞/伤害仍照常运行，保证玩法和后台模拟结果一致。
func _update_view_culling() -> void:
	if player == null:
		return
	var center: Vector2 = player.global_position + CAMERA_FOCUS_OFFSET
	var half_w: float = VIEW_W * 0.5 / GameData.CAMERA_ZOOM + VIEW_MARGIN_X
	var half_h: float = VIEW_H * 0.5 / GameData.CAMERA_ZOOM + VIEW_MARGIN_Y
	for e in enemies:
		if not is_instance_valid(e):
			continue
		if e.is_boss:
			e.set_in_view(true)
		else:
			# 用身体中心（脚底上方约 14px）判断，避免体型大的怪在屏幕边缘提前消失。
			var ep: Vector2 = e.global_position + Vector2(0.0, -14.0)
			e.set_in_view(absf(ep.x - center.x) <= half_w and absf(ep.y - center.y) <= half_h)
	for p in pickups:
		if not is_instance_valid(p):
			continue
		var pp: Vector2 = p.global_position
		p.set_in_view(absf(pp.x - center.x) <= half_w + 24.0 and absf(pp.y - center.y) <= half_h + 24.0)


## 敌人之间的软分离：整数键网格 + 只遍历「自身格 + 4 个前向邻格」，每对敌人只结算一次。
## 位置在 PackedArray 里累积，最后每个敌人只写回一次 global_position，避免大量节点变换通知。
## 每帧配对检查有全局预算：站立被围时敌人挤成高密度格，预算用尽即停止比较，防止 O(k²) 拖垮帧率。
func _separate_enemies() -> void:
	var count: int = enemies.size()
	if count < 2:
		return
	var grid: Dictionary = {}
	var nodes: Array = []
	var px: PackedFloat32Array = PackedFloat32Array()
	var py: PackedFloat32Array = PackedFloat32Array()
	var radii: PackedFloat32Array = PackedFloat32Array()
	for e in enemies:
		if not is_instance_valid(e) or not e.alive or e.is_boss:
			continue
		var gp: Vector2 = e.global_position
		var key: int = (int(floor(gp.x / 30.0)) << 16) ^ (int(floor(gp.y / 30.0)) & 0xFFFF)
		var bucket = grid.get(key)
		if bucket == null:
			grid[key] = [nodes.size()]
		else:
			bucket.append(nodes.size())
		nodes.append(e)
		px.append(gp.x)
		py.append(gp.y)
		radii.append(e.radius)
	if grid.is_empty():
		return
	var moved: PackedByteArray = PackedByteArray()
	moved.resize(nodes.size())
	var checks_left: int = SEP_CHECK_BUDGET
	var exhausted: bool = false
	var keys: Array = grid.keys()
	for key in keys:
		var list: Array = grid[key]
		var bn: int = list.size()
		# 同格内两两比较
		for i in range(bn):
			if exhausted:
				break
			var ia: int = list[i]
			var ax: float = px[ia]
			var ay: float = py[ia]
			var ar: float = radii[ia]
			for j in range(i + 1, bn):
				if checks_left <= 0:
					exhausted = true
					break
				checks_left -= 1
				var ib: int = list[j]
				var dx: float = ax - px[ib]
				var dy: float = ay - py[ib]
				var min_d: float = (ar + radii[ib]) * 0.82
				var d2: float = dx * dx + dy * dy
				if d2 >= min_d * min_d:
					continue
				if d2 < 0.0001:
					var ang: float = rng.randf_range(0.0, TAU)
					dx = cos(ang)
					dy = sin(ang)
					d2 = 1.0
				var k: float = (min_d - sqrt(d2)) * 0.32 / sqrt(d2)
				dx *= k
				dy *= k
				ax += dx
				ay += dy
				px[ib] -= dx
				py[ib] -= dy
				moved[ib] = 1
				moved[ia] = 1
			px[ia] = ax
			py[ia] = ay
		# 与 4 个前向邻格比较
		if exhausted:
			break
		for off in SEP_FORWARD:
			if exhausted:
				break
			var other = grid.get(int(key) + int(off))
			if other == null:
				continue
			var on: int = other.size()
			for i in range(bn):
				if exhausted:
					break
				var ia2: int = list[i]
				var bx: float = px[ia2]
				var by: float = py[ia2]
				var br: float = radii[ia2]
				for j in range(on):
					if checks_left <= 0:
						exhausted = true
						break
					checks_left -= 1
					var ib2: int = other[j]
					var dx2: float = bx - px[ib2]
					var dy2: float = by - py[ib2]
					var min_d2: float = (br + radii[ib2]) * 0.82
					var d2b: float = dx2 * dx2 + dy2 * dy2
					if d2b >= min_d2 * min_d2:
						continue
					if d2b < 0.0001:
						var ang2: float = rng.randf_range(0.0, TAU)
						dx2 = cos(ang2)
						dy2 = sin(ang2)
						d2b = 1.0
					var k2: float = (min_d2 - sqrt(d2b)) * 0.32 / sqrt(d2b)
					dx2 *= k2
					dy2 *= k2
					bx += dx2
					by += dy2
					px[ib2] -= dx2
					py[ib2] -= dy2
					moved[ib2] = 1
					moved[ia2] = 1
				px[ia2] = bx
				py[ia2] = by
	# 一次性写回发生位移的敌人
	for i in range(nodes.size()):
		if moved[i] == 0:
			continue
		var node: Enemy = nodes[i]
		if is_instance_valid(node) and node.alive:
			var separated := Vector2(px[i], py[i])
			if stage_id == "bamboo_night":
				separated = _resolve_river_collision(separated, node.radius)
			node.global_position = separated


func _prune_lists() -> void:
	for i in range(enemies.size() - 1, -1, -1):
		if not is_instance_valid(enemies[i]) or not enemies[i].alive:
			enemies.remove_at(i)
	for i in range(projectiles.size() - 1, -1, -1):
		if not is_instance_valid(projectiles[i]) or not projectiles[i].alive:
			projectiles.remove_at(i)
	for i in range(pickups.size() - 1, -1, -1):
		if not is_instance_valid(pickups[i]) or not pickups[i].alive:
			pickups.remove_at(i)
	for i in range(pools.size() - 1, -1, -1):
		if not is_instance_valid(pools[i]):
			pools.remove_at(i)
	for i in range(_bosses.size() - 1, -1, -1):
		if not is_instance_valid(_bosses[i]) or not _bosses[i].alive:
			_bosses.remove_at(i)
	for i in range(obstacles.size() - 1, -1, -1):
		if not is_instance_valid(obstacles[i]) or not obstacles[i].alive:
			obstacles.remove_at(i)
			_ob_grid_dirty = true
	_boss = _bosses[_bosses.size() - 1] if not _bosses.is_empty() else null


# --------------------------------------------------------------- combat callbacks
func spawn_player_projectile(kind: String, pos: Vector2, dir: Vector2, params: Dictionary) -> void:
	_add_projectile(kind, "player", pos, dir, params)


func spawn_enemy_projectile(pos: Vector2, dir: Vector2, params: Dictionary) -> void:
	if state != State.RUNNING:
		return
	var active_enemy_shots: int = 0
	for pr in projectiles:
		if is_instance_valid(pr) and pr.alive and pr.team == "enemy":
			active_enemy_shots += 1
	if active_enemy_shots >= _enemy_projectile_cap():
		return
	AudioDirector.play_sfx("enemy_cast", -4.0)
	_add_projectile("enemy_slash", "enemy", pos, dir, {
		"damage": float(params.get("damage", 10.0)),
		"speed": float(params.get("speed", 168.0)),
		"pierce": 0,
		"life": 3.2,
		"hit_radius": 10.0,
		"scale": float(params.get("scale", 1.0)),
		"tint": params.get("tint", Color("#ff9a85")),
	})


## 敌方弹幕总上限随进度从 10 缓升到 24：即便后期有零散远程怪齐射也不会叠成弹幕海。
func _enemy_projectile_cap() -> int:
	return clampi(10 + int(elapsed / 90.0), 10, MAX_ENEMY_PROJECTILES)


func _add_projectile(kind: String, team: String, pos: Vector2, dir: Vector2, params: Dictionary) -> void:
	var p := Projectile.new()
	p.setup(self, kind, team, pos, dir, params)
	p.z_index = 6
	_entity_root.add_child(p)
	projectiles.append(p)


func spawn_poison_pool(pos: Vector2, radius: float, duration: float, tick_interval: float, tick_damage: float, pool_kind: String = "venom") -> void:
	var pool := PoisonPool.new()
	pool.setup(self, radius, duration, tick_interval, tick_damage, pool_kind)
	pool.position = pos
	_pool_root.add_child(pool)
	pools.append(pool)


func on_fire_land(pos: Vector2, radius: float, impact_damage: float, duration: float, tick_interval: float, tick_damage: float) -> void:
	# 赤日焚天：火符落地炸出灼烧火海，与毒池共用持续区域但独立配色与伤害跳字。
	for e in enemies:
		if is_instance_valid(e) and e.alive and e.center().distance_to(pos) <= radius + e.radius * float(e.body_scale):
			e.take_damage(impact_damage, false, true)
	spawn_poison_pool(pos, radius, duration, tick_interval, tick_damage, "fire")
	spawn_fx("burst", pos, {"color": Color("#ff9b4a"), "radius": radius * 0.55, "count": 12, "duration": 0.42})
	spawn_fx("ring", pos, {"color": Color("#ffcf7a"), "radius": radius, "duration": 0.4})


func _spawn_pickup(type_id: String, pos: Vector2, params: Dictionary = {}) -> void:
	var p := Pickup.new()
	p.setup(self, type_id, pos, params)
	_pickup_root.add_child(p)
	pickups.append(p)


func _coin_gain_multiplier() -> float:
	if player != null and player.has_method("coin_gain_multiplier"):
		return float(player.coin_gain_multiplier())
	return 1.0


func _add_coins(amount: float) -> void:
	if amount <= 0.0:
		return
	_coin_frac += amount * _coin_gain_multiplier()
	var whole: int = int(floor(_coin_frac + 0.0001))
	if whole > 0:
		_coin_frac -= float(whole)
		coins += whole


func collect_pickup(p: Pickup) -> void:
	if player == null or not player.alive:
		return
	if p.pickup_type == "heal":
		player.heal(p.value)
		AudioDirector.play_sfx("pickup_heal")
		spawn_fx("sparkle", p.global_position, {"color": Color("#93e493"), "radius": 20.0, "duration": 0.32})
		spawn_fx("ring", player.global_position + Vector2(0, -12), {"color": Color("#8fe08a"), "radius": 24.0, "duration": 0.32})
		spawn_damage_number(player.global_position + Vector2(0, -42), "+%d" % int(round(p.value)), Color("#95e594"), false, 0.8)
	elif p.pickup_type == "relic":
		_collect_relic(p)
	elif p.pickup_type == "magnet":
		player.activate_magnet(10.0)
		AudioDirector.play_sfx("pickup_magnet")
		spawn_fx("ring", player.global_position + Vector2(0, -12), {"color": C_GOLD, "radius": 76.0, "duration": 0.5})
		spawn_fx("sparkle", p.global_position, {"color": C_GOLD, "radius": 20.0, "duration": 0.32})
		spawn_damage_number(player.global_position + Vector2(0, -42), "灵眸·聚宝", C_GOLD, false, 0.9)
	elif p.pickup_type == "chest":
		_open_chest(p.global_position)
	else:
		player.add_xp(p.value)
		AudioDirector.play_sfx("pickup_xp")
		var col := Color("#ffe08a") if p.rarity == "heaven" else Color("#9fd7ff")
		spawn_fx("sparkle", p.global_position, {"color": col, "radius": 13.0, "duration": 0.25})


## 招募令：入手即写入局外存档，并提示可凭此令招募的侠客。
func _collect_relic(p: Pickup) -> void:
	var rid: String = p.relic_id
	var meta: Node = get_node_or_null("/root/MetaProgression")
	var granted: bool = false
	if meta != null and meta.has_method("grant_relic") and rid != "":
		granted = bool(meta.grant_relic(rid))
	AudioDirector.play_sfx("pickup_magnet")
	spawn_fx("ring", p.global_position, {"color": C_GOLD, "radius": 96.0, "duration": 0.7})
	spawn_fx("burst", p.global_position, {"color": Color("#ffe6ac"), "radius": 34.0, "count": 16, "duration": 0.6})
	_shake = maxf(_shake, 0.2)
	if granted:
		var names: Array[String] = []
		for cid in GameData.CHARACTER_ORDER:
			var c: Dictionary = GameData.CHARACTERS[cid]
			if str(c.get("unlock_item", "")) == rid and meta != null and not bool(meta.has_character(cid)):
				names.append(str(c.get("name", cid)))
		var text: String = "获得招募令「%s」" % GameData.relic_name(rid)
		if not names.is_empty():
			text += " • 可在侠客录招募 %s" % "、".join(names)
		_show_toast(text, 3.8)
	else:
		_show_toast("招募令「%s」已持有 • 可在侠客录招募侠客" % GameData.relic_name(rid), 3.2)


## 天工匣：优先把已满足配方且材料齐备的兵器直接合成（无视幸运判定）；
## 没有可合成项时，把当前重数最高的未满级兵器升一重；全部满配则化为修为与灵钱。
func _open_chest(pos: Vector2) -> void:
	if player == null or not player.alive:
		return
	AudioDirector.play_sfx("pickup_magnet")
	spawn_fx("ring", pos, {"color": C_GOLD, "radius": 72.0, "duration": 0.5})
	spawn_fx("burst", pos, {"color": Color("#ffe2a0"), "radius": 26.0, "count": 12, "duration": 0.5})
	var evos: Array = GameData.ready_evolution_choices(player.weapons, player.passives)
	if not evos.is_empty():
		var evo_choice: Dictionary = evos[0]
		player.apply_upgrade(evo_choice)
		AudioDirector.play_sfx("boss_die", -5.0)
		spawn_fx("ring", player.global_position + Vector2(0, -12), {"color": Color("#ffe4a8"), "radius": 76.0, "duration": 0.6})
		_show_toast("天工匣 • 神兵合成 %s" % str(evo_choice.get("name", "")), 2.8)
		_refresh_loadout()
		_refresh_hud()
		return
	var best_id: String = ""
	var best_level: int = -1
	for id in player.weapons.keys():
		var w: Dictionary = GameData.WEAPONS.get(str(id), {})
		if w.is_empty():
			continue
		var wl: int = int(player.weapons[id])
		if wl >= int(w.get("max_level", 5)):
			continue
		if wl > best_level:
			best_level = wl
			best_id = str(id)
	if best_id != "":
		var wc: Dictionary = GameData._weapon_choice(best_id, best_level + 1)
		player.apply_upgrade(wc)
		AudioDirector.play_sfx("upgrade_pick")
		_show_toast("天工匣 • %s 升至第 %d 重" % [str(wc.get("name", "")), best_level + 1], 2.6)
	else:
		player.add_xp(80.0)
		_add_coins(6.0)
		_show_toast("天工匣 • 化灵为修为", 2.4)
	_refresh_loadout()
	_refresh_hud()


func on_enemy_damaged(enemy: Enemy, amount: float, is_crit: bool) -> void:
	if not is_instance_valid(enemy):
		return
	# 屏幕外的溅射伤害不需要飘字（暴击也一样），只保留屏内反馈。
	if not enemy.is_boss and not _is_world_pos_in_view(enemy.center(), 24.0):
		return
	var color := Color("#ffd36b") if is_crit else Color("#f6f0e2")
	if is_crit:
		spawn_damage_number(enemy.center() + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-22.0, -12.0)) + Vector2(0, -10), str(int(round(amount))), color, true, 0.7)
	else:
		# 同一敌人短时间内的连续非暴击伤害在批绘层内合并成递增总数，避免被围殴时几十条飘字同屏。
		spawn_damage_number(enemy.center() + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-18.0, -8.0)), str(int(round(amount))), color, false, 0.55, enemy.get_instance_id())


func on_pool_damage(enemy: Enemy, amount: float, pool_kind: String = "venom") -> void:
	if _pool_text_cd > 0.0 or not is_instance_valid(enemy):
		return
	if not enemy.is_boss and not _is_world_pos_in_view(enemy.center(), 24.0):
		return
	_pool_text_cd = 0.085
	var col := Color("#ffb35c") if pool_kind == "fire" else Color("#b8e36a")
	spawn_damage_number(enemy.center() + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-14.0, -4.0)), str(int(round(amount))), col, false, 0.45)


func on_enemy_killed(enemy: Enemy) -> void:
	if not is_instance_valid(enemy):
		return
	kills += 1
	if enemy.is_boss or _is_world_pos_in_view(enemy.center(), 40.0):
		spawn_fx("burst", enemy.center(), {"color": Color("#ff9a80"), "radius": 18.0, "count": 6, "duration": 0.3})
	if enemy.is_boss:
		_on_boss_killed(enemy)
	else:
		_add_ultimate_charge(ULT_KILL_GAIN + (ULT_ELITE_GAIN if enemy.is_elite else 0.0))
		AudioDirector.play_sfx("enemy_die")
		var xp_mult: int = _xp_reward_multiplier()
		var value: float = float(enemy.xp_value) * float(xp_mult)
		var rarity: String = "steel"
		var luck: float = player.luck()
		if rng.randf() < minf(0.45, 0.12 + luck * 0.012):
			rarity = "heaven"
			value *= 2.0
		_spawn_pickup("xp", enemy.global_position + Vector2(rng.randf_range(-8.0, 8.0), rng.randf_range(-6.0, 6.0)), {
			"value": value, "rarity": rarity, "pop": 48.0,
		})
		_add_coins(ELITE_COIN if enemy.is_elite else KILL_COIN)
		if enemy.is_elite:
			# 精英必掉磁吸符，正好把它的掉落与周围怪潮的灵蕴一并收走。
			_spawn_pickup("magnet", enemy.global_position + Vector2(rng.randf_range(-10.0, 10.0), 8.0), {"pop": 66.0})
		if rng.randf() < minf(HEAL_DROP_CAP, HEAL_DROP_BASE + luck * HEAL_DROP_PER_LUCK):
			_spawn_pickup("heal", enemy.global_position + Vector2(rng.randf_range(-14.0, 14.0), rng.randf_range(-8.0, 8.0)), {"value": 24.0, "pop": 44.0})
	enemy.play_death()


func _on_boss_killed(boss: Enemy) -> void:
	_bosses.erase(boss)
	_boss = _bosses[_bosses.size() - 1] if not _bosses.is_empty() else null
	AudioDirector.set_boss_active(_boss != null)
	AudioDirector.play_sfx("boss_die")
	_add_ultimate_charge(ULT_BOSS_GAIN)
	# 多 Boss 可同时在场的年代不能再用 boss_index 反查赏金：按兵种找自己的那份。
	var boss_coin: int = 6
	for conf in GameData.stage_boss_schedule(stage_id):
		if str(conf.get("kind", "")) == boss.kind:
			boss_coin = int(conf.get("coins", boss_coin))
			break
	_add_coins(float(boss_coin))
	if boss.is_final_boss:
		final_boss_dead = true
	var center: Vector2 = boss.center()
	spawn_fx("ring", center, {"color": Color("#ffcf7a"), "radius": 120.0, "duration": 0.9})
	spawn_fx("ring", center, {"color": Color("#ff7a66"), "radius": 76.0, "duration": 0.65})
	spawn_fx("burst", center, {"color": Color("#ffe2a0"), "radius": 30.0, "count": 12, "duration": 0.5, "force": true})
	_shake = maxf(_shake, 0.38)
	_spawn_pickup("heal", boss.global_position + Vector2(-26.0, 8.0), {"value": 30.0, "pop": 60.0})
	_spawn_pickup("heal", boss.global_position + Vector2(26.0, 4.0), {"value": 30.0, "pop": 60.0})
	_spawn_pickup("magnet", boss.global_position + Vector2(0.0, 28.0), {"pop": 72.0})
	if not boss.is_final_boss:
		# 每个阶段 Boss 必掉一只天工匣：保底一次合成/升阶，撑起 6 分钟后的战力窗口。
		_spawn_pickup("chest", boss.global_position + Vector2(0.0, -18.0), {"pop": 0.0})
	var xp_mult: int = _xp_reward_multiplier()
	var total: float = float(boss.xp_value) * float(xp_mult) * 1.6
	for i in range(5):
		var ang: float = TAU * float(i) / 5.0 + 0.4
		_spawn_pickup("xp", boss.global_position + Vector2.RIGHT.rotated(ang) * rng.randf_range(18.0, 42.0), {
			"value": total / 5.0, "rarity": "heaven", "pop": 86.0,
		})
	if boss.is_final_boss:
		if elapsed >= GameData.RUN_DURATION:
			_show_toast("%s 已伏诛！" % boss.display_name, 2.8)
		else:
			_show_toast("%s 已伏诛！撑到天明即可脱身。" % boss.display_name, 3.2)
	else:
		_show_toast("%s 已伏诛！" % boss.display_name, 2.4)


func spawn_hit_fx(pos: Vector2, crit: bool, kind: String) -> void:
	if kind == "venom_pop":
		AudioDirector.play_sfx("enemy_hit", -3.0)
	else:
		AudioDirector.play_sfx("enemy_hit", 2.0 if crit else 0.0)
	var col := Color("#c6ebff")
	var radius: float = 15.0
	var duration: float = 0.25
	match kind:
		"needle":
			col = Color("#d9efc4")
		"orb":
			col = Color("#8fe3dc")
		"venom":
			col = Color("#b8e36a")
		"enemy_slash":
			col = Color("#ff8a70")
		"fire":
			col = Color("#ffb05a")
			radius = 18.0
			duration = 0.3
		"chain":
			col = Color("#b7e4ff")
			radius = 16.0
		"ring":
			col = Color("#ffd98a")
		"venom_pop":
			col = Color("#b8e36a")
			radius = 30.0
			duration = 0.42
	if crit:
		col = Color("#ffe08a")
	spawn_fx("burst", pos, {"color": col, "radius": radius, "count": 9 if crit else 6, "duration": duration, "crit": crit})


# ------------------------------------------------------------ boss telegraphs
## 创建一块地面预警（红色/橙色区域 = 伤害判定范围），由 Telegraph 自己计时并绘制。
func shake_boss(amount: float) -> void:
	_shake = maxf(_shake, amount)


func spawn_telegraph(opts: Dictionary) -> Telegraph:
	if _telegraph_root == null:
		return null
	var t := Telegraph.new()
	t.game = self
	_telegraph_root.add_child(t)
	t.setup(opts)
	return t


## 延时落地的地面 AOE：先出预警，倒计时结束才结算伤害，给玩家留出走位时间。
func spawn_boss_aoe(center: Vector2, radius: float, delay: float, damage: float, color: Color = Color("#ff3a2e"), source: String = "boss_aoe") -> Telegraph:
	var t: Telegraph = spawn_telegraph({
		"shape": "circle", "center": center, "radius": radius,
		"duration": delay, "color": color, "source": source,
	})
	if t == null:
		return null
	var cb := func() -> void:
		_detonate_boss_aoe(center, radius, damage, color, source)
	t.finished.connect(cb)
	return t


func _detonate_boss_aoe(center: Vector2, radius: float, damage: float, color: Color, source: String = "boss_aoe") -> void:
	if state != State.RUNNING or player == null or not player.alive:
		return
	resolve_boss_aoe(center, radius, damage, color, source)


## 结算一次圆形范围伤害（预警到时，或近身 AOE 读完条时调用）。
func resolve_boss_aoe(center: Vector2, radius: float, damage: float, color: Color = Color("#ff3a2e"), source: String = "boss_aoe") -> bool:
	spawn_fx("ring", center, {"color": color, "radius": radius, "duration": 0.42})
	spawn_fx("burst", center, {"color": color.lightened(0.2), "radius": radius * 0.55, "count": 12, "duration": 0.34})
	_shake = maxf(_shake, minf(0.3, 0.12 + radius * 0.0007))
	AudioDirector.play_sfx("enemy_cast", -4.0)
	if player == null or not player.alive:
		return false
	# 判定用脚底坐标（与地面预警圆心一致），加 4px 宽容度避免贴边误判。
	if player.global_position.distance_to(center) <= radius + 4.0:
		player.take_damage(damage, source)
		return true
	return false


func spawn_dash_dust(pos: Vector2) -> void:
	spawn_fx("dust", pos + Vector2(rng.randf_range(-7.0, 7.0), rng.randf_range(-5.0, 5.0)), {"color": Color("#f07363"), "radius": 17.0, "duration": 0.34})


## Boss 冲锋残影：把当前动作帧留在原地，短暂淡出并略微扩散。
func spawn_boss_afterimage(tex: Texture2D, pos: Vector2, sprite_offset: Vector2, sprite_scale: Vector2, flip_h: bool, color: Color) -> void:
	if _fx_root == null or tex == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = tex
	ghost.flip_h = flip_h
	ghost.position = pos
	ghost.offset = sprite_offset
	ghost.scale = sprite_scale
	ghost.modulate = Color(color.r, color.g, color.b, 0.42)
	ghost.z_index = -1
	_fx_root.add_child(ghost)
	var tw := ghost.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ghost, "modulate:a", 0.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ghost, "scale", sprite_scale * 1.06, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.finished.connect(ghost.queue_free)


func spawn_fx(mode: String, pos: Vector2, opts: Dictionary = {}) -> void:
	if _fx_root == null:
		return
	var force: bool = bool(opts.get("force", false))
	var splash: bool = mode == "burst" or mode == "sparkle" or mode == "dust"
	# 命中与拾取特效走令牌桶 + 同屏上限；大范围预警圈与 Boss 死亡等重要演出不受令牌限制。
	if not force:
		if splash:
			if _fx_tokens < 1.0 or _fx_root.get_child_count() >= FX_ACTIVE_LIMIT:
				return
			_fx_tokens -= 1.0
		elif _fx_root.get_child_count() >= FX_ACTIVE_LIMIT * 2:
			return
	var fx := Fx.new()
	_fx_root.add_child(fx)
	fx.position = pos
	fx.setup(mode, opts, rng)


func spawn_damage_number(pos: Vector2, text: String, color: Color = Color.WHITE, crit: bool = false, lifetime: float = 0.65, merge_key: int = -1) -> void:
	if _dn_layer == null:
		return
	_dn_layer.add_entry(pos, text, color, crit, lifetime, merge_key)


func on_player_hurt(amount: float) -> void:
	_hit_flash = 1.0
	_shake = maxf(_shake, 0.2)
	AudioDirector.play_sfx("player_hurt")
	spawn_damage_number(player.global_position + Vector2(rng.randf_range(-8.0, 8.0), -40.0), "-%d" % int(round(amount)), Color("#ff7d70"), false, 0.75)


func on_player_died() -> void:
	AudioDirector.play_sfx("player_die")
	spawn_fx("ring", player.global_position + Vector2(0, -12), {"color": Color("#ff7a66"), "radius": 54.0, "duration": 0.65})
	_finish_run(false)


# ---------------------------------------------------------------- upgrades
func _on_player_stats_changed() -> void:
	_refresh_loadout()
	_refresh_hud()


func _on_player_leveled_up(count: int) -> void:
	_queued_level_ups += count
	AudioDirector.play_sfx("level_up")
	spawn_fx("ring", player.global_position + Vector2(0, -12), {"color": Color("#ffe0a0"), "radius": 36.0, "duration": 0.45})
	_queued_level_ups = maxi(0, _queued_level_ups)
	_try_open_level_up()


func _try_open_level_up() -> void:
	if state != State.RUNNING or player == null or not player.alive:
		return
	if _queued_level_ups <= 0:
		return
	_queued_level_ups -= 1
	# 连升多级时按“正在结算的那一重”判断破境馈赠，避免一次吞掉多个里程碑。
	var pop_level: int = player.level - _queued_level_ups
	_pop_milestone = pop_level > 0 and pop_level % GameData.MILESTONE_INTERVAL == 0
	state = State.LEVEL_UP
	_populate_level_up()


func _populate_level_up() -> void:
	# 幸运值决定“已持有兵器的合成牌”出现概率；福缘越高越容易凑齐流派。
	if _pop_milestone:
		# 每 5 重「破境馈赠」：必出合成牌或已持有兵器/心法的高阶牌，撑起中期战力跳变。
		_active_choices = GameData.milestone_choices(player.weapons, player.passives, rng, player.luck())
	else:
		_active_choices = GameData.level_up_choices(player.weapons, player.passives, rng, player.luck())
	_active_cards.clear()
	for c in _levelup_options_box.get_children():
		_levelup_options_box.remove_child(c)
		c.queue_free()
	for i in range(_active_choices.size()):
		var card := _make_upgrade_card(_active_choices[i], i)
		_levelup_options_box.add_child(card)
		_active_cards.append(card)
	_levelup_progress_label.text = "当前境界  第 %d 重   →   下一境  第 %d 重      修为 %d / %d" % [
		player.level, player.level + 1, int(floor(maxf(0.0, player.xp))), int(round(player.xp_to_next)),
	]
	if _pop_milestone:
		_levelup_footer_label.text = "破境馈赠 • 必出高阶牌    •    境界 第 %d 重    •    福缘 %d    •    %s" % [
			player.level, int(round(player.luck())), TouchMode.hint_levelup(),
		]
	else:
		_levelup_footer_label.text = "境界 第 %d 重    •    福缘 %d    •    合成牌概率 %d%%    •    %s" % [
			player.level, int(round(player.luck())), int(round(GameData.evolution_chance(player.luck()) * 100.0)), TouchMode.hint_levelup(),
		]
	_levelup_overlay.visible = true
	if _active_cards.size() > 0:
		_active_cards[0].call_deferred("grab_focus")


func _move_level_up_focus(direction: int) -> void:
	if _active_cards.is_empty():
		return
	var current: int = -1
	for i in range(_active_cards.size()):
		var card = _active_cards[i]
		if is_instance_valid(card) and card.has_focus():
			current = i
			break
	var next_index: int = current + direction
	if current < 0:
		next_index = 0 if direction > 0 else _active_cards.size() - 1
	elif next_index < 0:
		next_index = _active_cards.size() - 1
	elif next_index >= _active_cards.size():
		next_index = 0
	if is_instance_valid(_active_cards[next_index]):
		_active_cards[next_index].grab_focus()


func _on_upgrade_chosen(choice: Dictionary) -> void:
	if state != State.LEVEL_UP:
		return
	_levelup_overlay.visible = false
	for c in _active_cards:
		if is_instance_valid(c):
			c.release_focus()
	player.apply_upgrade(choice)
	AudioDirector.play_sfx("upgrade_pick")
	state = State.RUNNING
	spawn_fx("ring", player.global_position + Vector2(0, -12), {"color": Color(choice.get("color", C_GOLD)), "radius": 30.0, "duration": 0.36})
	if bool(choice.get("is_evolution", false)):
		AudioDirector.play_sfx("boss_die", -5.0)
		spawn_fx("ring", player.global_position + Vector2(0, -12), {"color": Color("#ffe4a8"), "radius": 76.0, "duration": 0.6})
		spawn_fx("burst", player.global_position + Vector2(0, -12), {"color": Color(choice.get("color", C_GOLD)), "radius": 28.0, "count": 14, "duration": 0.55})
		_show_toast("神兵合成 • %s" % str(choice.get("name", "")), 2.4)
	_refresh_loadout()
	_refresh_hud()
	_try_open_level_up()


func _on_card_hover(card: Button) -> void:
	if state == State.LEVEL_UP and is_instance_valid(card):
		card.grab_focus()


# ---------------------------------------------------------------- pause & results
func _pause_game() -> void:
	if state != State.RUNNING:
		return
	state = State.PAUSED
	AudioDirector.play_sfx("pause_sfx")
	_pause_stats_label.text = "存活 %s    •    斩敌 %d    •    境界 第 %d 重" % [GameData.format_time(elapsed), kills, player.level]
	_pause_overlay.visible = true
	_pause_resume_button.call_deferred("grab_focus")


func _resume_game() -> void:
	if state != State.PAUSED:
		return
	AudioDirector.play_sfx("resume_sfx")
	_pause_overlay.visible = false
	if _pause_resume_button != null:
		_pause_resume_button.release_focus()
	state = State.RUNNING


func _restart_run() -> void:
	AudioDirector.end_run()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _return_to_menu() -> void:
	AudioDirector.end_run()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/menus/main_menu/main_menu.tscn")


func _finish_run(victory: bool, hard_stop: bool = false) -> void:
	if state == State.RESULT:
		return
	if _dialogue_overlay != null:
		_dialogue_overlay.visible = false
	AudioDirector.end_run()
	state = State.RESULT
	_ult_pulses_left = 0
	_result_victory = victory
	if victory:
		_add_coins(float(GameData.VICTORY_COIN_BONUS))
	_levelup_overlay.visible = false
	_pause_overlay.visible = false
	var result: Dictionary = MetaProgression.record_run({
		"time": elapsed, "kills": kills, "victory": victory, "coins": coins, "stage": stage_id,
	})
	_setup_result_ui(victory, result)
	if hard_stop and not victory:
		# 拖到 12:00 仍未击杀血衣宗主：血月收命，直接判负（不能靠无限风筝蒙混过关）。
		if stage_theme == "foundry":
			_result_title.text = "炉心寂灭"
			_result_title.add_theme_color_override("font_color", Color("#e9a590"))
			_result_subtitle.text = "十二分钟已尽，天工主宰仍在——赤炉长夜到此为止。"
		else:
			_result_title.text = "血月收命"
			_result_title.add_theme_color_override("font_color", Color("#e9a590"))
			_result_subtitle.text = "十二分钟已尽，血衣宗主仍在——夜路到此为止。"
	_result_overlay.visible = true
	_refresh_hud()
	if _result_primary_button != null:
		_result_primary_button.call_deferred("grab_focus")


func _setup_result_ui(victory: bool, result: Dictionary) -> void:
	if victory:
		_result_title.text = "天明 • 凯旋"
		_result_title.add_theme_color_override("font_color", C_GOLD)
		if stage_theme == "foundry":
			_result_subtitle.text = "炉火渐熄，铁雨之中仍有一刃未折。"
		else:
			_result_subtitle.text = "晨光刺破血雾，孤刃终得归鞘。"
	else:
		_result_title.text = "魂归长夜"
		_result_title.add_theme_color_override("font_color", Color("#e9a590"))
		_result_subtitle.text = "夜还很长，山门前的灯却灭了。"
	_result_time_value.text = GameData.format_time(elapsed)
	_result_kills_value.text = str(kills)
	_result_level_value.text = "第 %d 重" % player.level
	_result_embers_value.text = "+%d" % int(result.get("embers_gained", 0))
	if _result_coins_value != null:
		_result_coins_value.text = "+%d" % coins
	var extra: String = "魂火总计 %d" % MetaProgression.embers
	if bool(result.get("new_best_time", false)):
		extra += "    •    新纪录•最长存活"
	var new_ach: String = str(result.get("new_achievement", ""))
	if new_ach != "":
		var ach_name: String = str(GameData.ACHIEVEMENTS.get(new_ach, {}).get("name", new_ach))
		extra += "\n成就解锁 • %s" % ach_name
		for sid in GameData.STAGE_ORDER:
			if str(GameData.STAGES[sid].get("unlock", "")) == new_ach:
				extra += "      新关卡 • %s" % GameData.stage_name(sid)
	_result_best_label.text = extra


# ===================================================================== UI
func _label(text: String, font_size: int, color: Color, font: Font = null, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.92))
		l.add_theme_constant_override("outline_size", outline)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _style(bg: Color, border: Color, radius: int = 8, pad_h: int = 16, pad_v: int = 10, border_w: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s


func _panel(style: StyleBoxFlat) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _make_bar(fill_color: Color, bg_color: Color, bar_size: Vector2, radius: int = 4) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = bar_size
	bar.size = bar_size
	bar.max_value = 100.0
	bar.value = 100.0
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := _style(bg_color, Color(0.25, 0.33, 0.4, 0.45), radius, 0, 0, 1)
	bg.shadow_color = Color(0, 0, 0, 0.35)
	bg.shadow_size = 3
	bg.shadow_offset = Vector2(0, 1)
	var fill := _style(fill_color, Color(1, 1, 1, 0.16), radius, 0, 0, 0)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	bar.set_meta("fill_style", fill)
	return bar


func _dim(alpha: float) -> ColorRect:
	var c := ColorRect.new()
	c.color = Color(0.012, 0.024, 0.045, alpha)
	c.position = Vector2.ZERO
	c.size = Vector2(VIEW_W, VIEW_H)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	return c


func _make_menu_button(text: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360, 52)
	b.focus_mode = Control.FOCUS_ALL
	if primary:
		var n := _style(Color(0.23, 0.16, 0.08, 0.96), C_GOLD, 6, 20, 10, 2)
		var h := _style(Color(0.34, 0.235, 0.11, 0.98), Color("#ffe0a0"), 6, 20, 10, 2)
		h.expand_margin_left = 2
		h.expand_margin_right = 2
		h.expand_margin_top = 2
		h.expand_margin_bottom = 2
		var p := _style(Color(0.40, 0.15, 0.12, 0.98), C_GOLD, 6, 20, 10, 2)
		b.add_theme_stylebox_override("normal", n)
		b.add_theme_stylebox_override("hover", h)
		b.add_theme_stylebox_override("pressed", p)
		b.add_theme_stylebox_override("focus", h)
		b.add_theme_color_override("font_color", Color("#ffe9b8"))
		b.add_theme_color_override("font_hover_color", Color("#fff6df"))
		b.add_theme_color_override("font_focus_color", Color("#fff6df"))
	return b


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_ui_root = Control.new()
	_ui_root.size = Vector2(VIEW_W, VIEW_H)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.theme = load("res://resources/themes/moonlit_blade.tres")
	layer.add_child(_ui_root)
	_build_hud()
	_build_touch_controls()
	_build_levelup_overlay()
	_build_pause_overlay()
	_build_result_overlay()
	_build_dialogue_overlay()


func _build_hud() -> void:
	_hud = Control.new()
	_hud.size = Vector2(VIEW_W, VIEW_H)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_hud)

	# Red edge vignette for hits and low health.
	var vignette := ColorRect.new()
	vignette.color = Color.WHITE
	vignette.position = Vector2.ZERO
	vignette.size = Vector2(VIEW_W, VIEW_H)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = "shader_type canvas_item;\nuniform vec4 tint : source_color = vec4(0.55, 0.04, 0.06, 1.0);\nuniform float strength = 0.0;\nvoid fragment() {\n\tvec2 p = (UV - vec2(0.5)) * vec2(1.0, 0.9);\n\tfloat d = length(p) * 1.7;\n\tfloat v = smoothstep(0.4, 0.98, d);\n\tCOLOR = vec4(tint.rgb, v * strength);\n}\n"
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = shader
	_vignette_mat.set_shader_parameter("strength", 0.0)
	vignette.material = _vignette_mat
	vignette.visible = false
	_vignette_rect = vignette
	_hud.add_child(vignette)

	# ---- top-left: swordsman status
	var status := _panel(_style(Color(0.035, 0.062, 0.10, 0.88), Color(0.56, 0.42, 0.26, 0.9), 8, 14, 10, 1))
	status.position = Vector2(22, 18)
	status.size = Vector2(372, 104)
	_hud.add_child(status)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 6)
	sv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.add_child(sv)
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sv.add_child(top_row)
	_hero_name_label = _label("孤刃客", 27, C_GOLD, TITLE_FONT, 3)
	top_row.add_child(_hero_name_label)
	_luck_label = _label("福缘 5", 16, C_JADE, null, 2)
	_luck_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(_luck_label)
	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(top_spacer)
	_level_label = _label("境界 第 1 重", 26, Color("#ffe2a0"), TITLE_FONT, 3)
	top_row.add_child(_level_label)
	_hp_bar = _make_bar(Color("#73bf80"), Color("#1b1318"), Vector2(344, 24), 4)
	sv.add_child(_hp_bar)
	_hp_value_label = _label("气血 100 / 100", 16, Color("#f5f0e6"), null, 3)
	_hp_value_label.position = Vector2(0, 0)
	_hp_value_label.size = Vector2(344, 24)
	_hp_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hp_bar.add_child(_hp_value_label)
	_xp_bar = _make_bar(Color("#4fa9b6"), Color("#0c1a25"), Vector2(344, 18), 3)
	sv.add_child(_xp_bar)
	_xp_value_label = _label("修为 0 / 16", 12, Color("#f5f0e6"), PIXEL_FONT, 3)
	_xp_value_label.position = Vector2(0, 0)
	_xp_value_label.size = Vector2(344, 18)
	_xp_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_xp_bar.add_child(_xp_value_label)

	# ---- top-centre: timer, phase and boss bar
	var timer_box := VBoxContainer.new()
	timer_box.position = Vector2(390, 14)
	timer_box.size = Vector2(500, 130)
	timer_box.add_theme_constant_override("separation", 4)
	timer_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(timer_box)
	var time_row := HBoxContainer.new()
	time_row.alignment = BoxContainer.ALIGNMENT_CENTER
	time_row.add_theme_constant_override("separation", 10)
	time_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_box.add_child(time_row)
	_time_prefix = _label("距黎明", 19, Color("#e5dcc8"), null, 3)
	time_row.add_child(_time_prefix)
	_time_value = _label("06:00", 30, Color("#fff0cb"), PIXEL_FONT, 4)
	time_row.add_child(_time_value)
	_timer_bar = _make_bar(Color("#d8a95c"), Color("#0a1520"), Vector2(460, 7), 3)
	_timer_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	timer_box.add_child(_timer_bar)
	_phase_label = _label("", 17, C_MUTED, null, 2)
	_phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_box.add_child(_phase_label)
	_boss_box = VBoxContainer.new()
	_boss_box.add_theme_constant_override("separation", 2)
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.visible = false
	timer_box.add_child(_boss_box)
	_boss_name_label = _label("", 21, Color("#f1c0ac"), TITLE_FONT, 3)
	_boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_box.add_child(_boss_name_label)
	_boss_bar = _make_bar(Color("#c9483e"), Color("#1c0c10"), Vector2(390, 14), 4)
	_boss_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boss_box.add_child(_boss_bar)

	_toast_label = _label("", 28, Color("#ffe3a8"), TITLE_FONT, 5)
	_toast_label.position = Vector2(240, 164)
	_toast_label.size = Vector2(800, 40)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.visible = false
	_hud.add_child(_toast_label)

	# ---- Boss 登场半身立绘横幅
	_boss_intro_card = _panel(_style(Color(0.045, 0.03, 0.035, 0.94), Color(0.78, 0.46, 0.28, 0.92), 8, 8, 8, 2))
	_boss_intro_card.name = "BossIntroCard"
	_boss_intro_card.position = Vector2(22, 132) if TouchMode.is_touch() else Vector2(22, 494)
	_boss_intro_card.size = Vector2(372, 108)
	_boss_intro_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_intro_card.visible = false
	_hud.add_child(_boss_intro_card)
	var intro_row := HBoxContainer.new()
	intro_row.add_theme_constant_override("separation", 10)
	intro_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_intro_card.add_child(intro_row)
	var portrait_frame := PanelContainer.new()
	portrait_frame.add_theme_stylebox_override("panel", _style(Color(0.1, 0.07, 0.09, 0.95), Color(0.55, 0.36, 0.24, 0.9), 6, 2, 2, 1))
	portrait_frame.custom_minimum_size = Vector2(88, 88)
	portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro_row.add_child(portrait_frame)
	_boss_intro_portrait = TextureRect.new()
	_boss_intro_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_boss_intro_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_boss_intro_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait_frame.add_child(_boss_intro_portrait)
	var intro_text := VBoxContainer.new()
	intro_text.add_theme_constant_override("separation", 0)
	intro_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intro_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro_row.add_child(intro_text)
	_boss_intro_tag = _label("强 敌 现 身", 15, Color("#ffc46b"), null, 2)
	intro_text.add_child(_boss_intro_tag)
	_boss_intro_name = _label("", 27, Color("#ffe4b5"), TITLE_FONT, 3)
	_boss_intro_name.clip_text = true
	intro_text.add_child(_boss_intro_name)
	_boss_intro_sub = _label("红影涨满前，先离开预警圈。", 14, Color("#d7c5ab"), null, 2)
	intro_text.add_child(_boss_intro_sub)

	# ---- top-right: kill count & coins
	var kill_panel := _panel(_style(Color(0.035, 0.062, 0.10, 0.86), Color(0.45, 0.35, 0.24, 0.85), 8, 12, 8, 1))
	kill_panel.position = Vector2(1086, 18)
	kill_panel.size = Vector2(172, 106)
	_hud.add_child(kill_panel)
	# ---- top-right: 迷你地图（周围地形/敌人雷达 + 远处石碑方位）
	_minimap = MiniMap.new()
	_minimap.position = Vector2(1086, 196)
	_minimap.game = self
	_hud.add_child(_minimap)
	var kv := VBoxContainer.new()
	kv.add_theme_constant_override("separation", 0)
	kv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kill_panel.add_child(kv)
	var kl := _label("斩 敌", 17, C_MUTED, null, 2)
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kv.add_child(kl)
	_kills_label = _label("0", 30, C_GOLD, PIXEL_FONT, 4)
	_kills_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kv.add_child(_kills_label)
	_coins_label = _label("灵钱 0", 16, C_GOLD, null, 2)
	_coins_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kv.add_child(_coins_label)

	# ---- bottom-left: weapons & passives
	_loadout_panel = _panel(_style(Color(0.035, 0.062, 0.10, 0.86), Color(0.45, 0.35, 0.24, 0.85), 8, 12, 8, 1))
	_loadout_panel.size = Vector2(448, 94)
	_hud.add_child(_loadout_panel)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loadout_panel.add_child(lv)
	_weapon_row = HBoxContainer.new()
	_weapon_row.add_theme_constant_override("separation", 6)
	_weapon_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(_weapon_row)
	_passive_row = HBoxContainer.new()
	_passive_row.add_theme_constant_override("separation", 4)
	_passive_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(_passive_row)

	# ---- bottom centre: 装备的大招 gauge (空格释放)
	_ult_label = _label("", 17, C_MUTED, null, 2)
	_ult_label.position = Vector2(440, 626)
	_ult_label.size = Vector2(400, 24)
	_ult_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ult_label.visible = not TouchMode.is_touch()
	_hud.add_child(_ult_label)
	_ult_bar = _make_bar(Color("#7c6a3b"), Color("#14110d"), Vector2(320, 8), 4)
	_ult_bar.position = Vector2(480, 654)
	_ult_bar.max_value = ULT_MAX
	_ult_bar.value = 0.0
	_ult_bar.visible = not TouchMode.is_touch()
	_hud.add_child(_ult_bar)

	# ---- bottom hint
	var ult_name: String = str(GameData.ultimate_cfg(_ult_id).get("name", "孤月斩")) if not _ult_id.is_empty() else "孤月斩"
	# 触屏端由虚拟按键承担提示，底部留给摇杆/绝技按钮与居中的装备面板。
	_hint_label = _label(TouchMode.hint_gameplay(ult_name), 15, Color(0.78, 0.83, 0.85, 0.72), null, 2)
	_hint_label.position = Vector2(480, 686)
	_hint_label.size = Vector2(560, 24)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.visible = not TouchMode.is_touch()
	_hud.add_child(_hint_label)


func _make_slot(glyph: String, color: Color, level: int, px: int, glyph_size: int, show_level: bool, tooltip: String, icon_path: String = "") -> PanelContainer:
	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(px, px)
	slot.size = Vector2(px, px)
	slot.mouse_filter = Control.MOUSE_FILTER_PASS
	slot.tooltip_text = tooltip
	var sb := _style(Color(color.r * 0.16, color.g * 0.16, color.b * 0.16, 0.94), color.darkened(0.08), 6, 0, 0, 1)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(0, 2)
	slot.add_theme_stylebox_override("panel", sb)
	var root := Control.new()
	root.custom_minimum_size = Vector2(px, px)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(root)
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		var tex := TextureRect.new()
		tex.texture = load(icon_path)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex.position = Vector2(2, 2)
		tex.size = Vector2(px - 4, px - 4)
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(tex)
	else:
		var gl := _label(glyph, glyph_size, color.lightened(0.18), TITLE_FONT, 2)
		gl.position = Vector2(0, -1)
		gl.size = Vector2(px, px - 2)
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		gl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		root.add_child(gl)
	if show_level:
		var ll := _label(str(level), 13, Color("#fff0cb"), null, 3)
		ll.position = Vector2(px - 18, px - 19)
		ll.size = Vector2(16, 16)
		ll.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		root.add_child(ll)
	return slot


func _refresh_loadout() -> void:
	if _weapon_row == null or player == null:
		return
	for row in [_weapon_row, _passive_row]:
		for c in row.get_children():
			row.remove_child(c)
			c.queue_free()
	var wcap := _label("兵器", 15, C_MUTED)
	wcap.custom_minimum_size = Vector2(32, 40)
	wcap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_weapon_row.add_child(wcap)
	for id in GameData.WEAPON_ORDER:
		if not player.weapons.has(id):
			continue
		var w: Dictionary = GameData.WEAPONS[id]
		var lvl: int = int(player.weapons[id])
		var icon_path: String = "res://assets/art/ui/weapon_icons/%s.png" % id
		if bool(w.get("evolved", false)) and not ResourceLoader.exists(icon_path):
			icon_path = "res://assets/art/ui/weapon_icons/%s.png" % str(w.get("base", id))
		_weapon_row.add_child(_make_slot(str(w["glyph"]), w["color"], lvl, 40, 24, true, "%s • 第 %d 重\n%s" % [w["name"], lvl, GameData.weapon_stats_text(id, lvl)], icon_path))
	var pcap := _label("心法", 15, C_MUTED)
	pcap.custom_minimum_size = Vector2(32, 28)
	pcap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_passive_row.add_child(pcap)
	var has_passive := false
	for id in GameData.PASSIVE_ORDER:
		if not player.passives.has(id):
			continue
		has_passive = true
		var p: Dictionary = GameData.PASSIVES[id]
		var lvl: int = int(player.passives[id])
		_passive_row.add_child(_make_slot(str(p["glyph"]), p["color"], lvl, 28, 17, false, "%s • 第 %d 重\n%s" % [p["name"], lvl, p["desc"]]))
	if not has_passive:
		var empty_label := _label("尚未习得", 15, Color(0.62, 0.68, 0.72, 0.75))
		empty_label.custom_minimum_size = Vector2(0, 28)
		empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_passive_row.add_child(empty_label)
	# keep the panel hugging its rows so passives appearing later expands it
	_loadout_panel.size = Vector2(448, 94)
	# 触屏端把装备面板移到下方正中，给左侧摇杆与右侧绝技按钮让位。
	_loadout_panel.position = Vector2(416, 608) if TouchMode.is_touch() else Vector2(22, 704 - 94)


func _build_touch_controls() -> void:
	_touch_controls = TouchControls.new()
	_touch_controls.name = "TouchControls"
	_touch_controls.size = Vector2(VIEW_W, VIEW_H)
	_touch_controls.position = Vector2.ZERO
	_touch_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_controls.visible = false
	_touch_controls.ultimate_pressed.connect(_on_touch_ultimate)
	_touch_controls.dialogue_pressed.connect(_on_touch_dialogue)
	_touch_controls.pause_pressed.connect(_on_touch_pause)
	_ui_root.add_child(_touch_controls)


func _update_touch_controls(delta: float) -> void:
	if _touch_controls == null:
		return
	var active: bool = TouchMode.is_touch() and state == State.RUNNING
	if _touch_controls.visible != active:
		_touch_controls.visible = active
	if not active:
		_touch_controls.release_all()
	_portrait_poll -= delta
	if _portrait_poll <= 0.0:
		_portrait_poll = 0.2
		var was_portrait := _web_portrait
		_web_portrait = TouchMode.is_touch() and TouchMode.is_web() and TouchMode.is_web_portrait()
		if _web_portrait and not was_portrait and state == State.RUNNING and player != null and player.alive:
			# 网页端竖握时画面已按横屏布局旋转呈现并给出提示；自动暂歇，避免玩家旋转手机时被围攻。
			_portrait_paused = true
			_pause_game()
		elif not _web_portrait and was_portrait and _portrait_paused:
			# 转回横屏后恢复被竖握提示打断的战斗；玩家自己按下的暂歇不受影响。
			_portrait_paused = false
			if state == State.PAUSED:
				_resume_game()
	if _web_portrait and state == State.RUNNING and player != null and player.alive:
		_pause_game()


func _on_touch_ultimate() -> void:
	if state == State.RUNNING and player != null and player.alive:
		_try_cast_ultimate()


func _on_touch_dialogue() -> void:
	if state == State.RUNNING and player != null and player.alive:
		_open_dialogue()


func _on_touch_pause() -> void:
	if state == State.RUNNING and player != null and player.alive:
		_pause_game()


func _refresh_hud() -> void:
	if player == null or _hp_bar == null:
		return
	# HP
	var max_hp: float = maxf(1.0, player.max_hp())
	var hp_ratio: float = clampf(player.hp / max_hp, 0.0, 1.0)
	if _hud_changed("hp_max", max_hp):
		_hp_bar.max_value = max_hp
	if _hud_changed("hp_val", player.hp):
		_hp_bar.value = player.hp
	var color_state: int = 0 if hp_ratio > 0.5 else (1 if hp_ratio > 0.28 else 2)
	if color_state != _hp_color_state:
		_hp_color_state = color_state
		var fill: StyleBoxFlat = _hp_bar.get_meta("fill_style")
		if color_state == 0:
			fill.bg_color = Color("#73bf80")
		elif color_state == 1:
			fill.bg_color = Color("#d7a84a")
		else:
			fill.bg_color = Color("#cf4d44")
	var hp_text: String = "气血 %d / %d" % [int(ceil(maxf(0.0, player.hp))), int(round(max_hp))]
	if _hud_changed("hp_text", hp_text):
		_hp_value_label.text = hp_text

	# XP & level
	if _hud_changed("xp_max", player.xp_to_next):
		_xp_bar.max_value = maxf(1.0, player.xp_to_next)
	if _hud_changed("xp_val", player.xp):
		_xp_bar.value = player.xp
	var lvl_text: String = "境界 第 %d 重" % player.level
	if lvl_text != _last_level_text:
		_last_level_text = lvl_text
		_level_label.text = lvl_text
	var xp_text: String = "修为 %d / %d" % [int(floor(maxf(0.0, player.xp))), int(round(player.xp_to_next))]
	if _xp_value_label != null and xp_text != _last_xp_text:
		_last_xp_text = xp_text
		_xp_value_label.text = xp_text
	var luck_text: String = "福缘 %d" % int(round(player.luck()))
	if _luck_label != null and luck_text != _last_luck_text:
		_last_luck_text = luck_text
		_luck_label.text = luck_text

	# kills
	var k_text: String = str(kills)
	if k_text != _last_kills_text:
		_last_kills_text = k_text
		_kills_label.text = k_text
	var c_text: String = "灵钱 %d" % coins
	if _coins_label != null and c_text != _last_coins_text:
		_last_coins_text = c_text
		_coins_label.text = c_text
	if _hero_name_label != null and player.has_method("display_name"):
		var hero_name: String = str(player.display_name())
		if _hero_name_label.text != hero_name:
			_hero_name_label.text = hero_name

	# timer
	var remaining: float = maxf(0.0, GameData.RUN_DURATION - elapsed)
	var time_text: String = GameData.format_time(remaining)
	if time_text != _last_time_text:
		_last_time_text = time_text
		_time_value.text = time_text
	var low_time: bool = remaining <= 0.0
	if _hud_changed("time_low", low_time):
		if low_time:
			_time_value.add_theme_color_override("font_color", Color("#ff9d8c"))
			_time_prefix.text = "血月当空"
		else:
			_time_value.add_theme_color_override("font_color", Color("#fff0cb"))
			_time_prefix.text = "距黎明"
	if _hud_changed("timer_max", GameData.RUN_DURATION):
		_timer_bar.max_value = GameData.RUN_DURATION
	if _hud_changed("timer_val", clampf(elapsed, 0.0, GameData.RUN_DURATION)):
		_timer_bar.value = clampf(elapsed, 0.0, GameData.RUN_DURATION)

	# phase & boss
	var phase_text: String = ""
	var phase_name: String = str(GameData.phase_for(elapsed).get("name", ""))
	if _boss != null and is_instance_valid(_boss) and _boss.alive:
		phase_text = "「%s」迎战 • %s    血量 %d%%" % [phase_name, _boss.display_name, int(round(_boss.health_ratio() * 100.0))]
		if _hud_changed("boss_on", true):
			_boss_box.visible = true
		if _hud_changed("boss_name", _boss.display_name):
			_boss_name_label.text = _boss.display_name
		if _hud_changed("boss_max", _boss.max_hp):
			_boss_bar.max_value = _boss.max_hp
		if _hud_changed("boss_hp", _boss.hp):
			_boss_bar.value = _boss.hp
	else:
		if _hud_changed("boss_on", false):
			_boss_box.visible = false
		var stage_schedule: Array = GameData.stage_boss_schedule(stage_id)
		if boss_index < stage_schedule.size():
			var next_conf: Dictionary = stage_schedule[boss_index]
			var wait_text: String = GameData.format_time(maxf(0.0, float(next_conf["time"]) - elapsed))
			phase_text = "「%s」距 %s 现身  %s" % [phase_name, str(next_conf["name"]), wait_text]
		elif final_boss_dead:
			phase_text = "「%s」宗主已伏诛 • 静候天明" % phase_name
		else:
			phase_text = "「%s」血月当空 • 斩尽来敌" % phase_name
	if phase_text != _last_phase_text:
		_last_phase_text = phase_text
		_phase_label.text = phase_text

	# 装备大招的蓄势条
	if _ult_bar != null:
		var ult_ratio: float = clampf(_ultimate_charge, 0.0, ULT_MAX)
		if _hud_changed("ult_val", ult_ratio):
			_ult_bar.value = ult_ratio
		var ready: bool = _ultimate_charge >= ULT_MAX
		var ult_cfg: Dictionary = GameData.ultimate_cfg(_ult_id)
		var cur_ult_name: String = str(ult_cfg.get("name", "孤月斩"))
		if _ult_label != null:
			var ult_text: String
			var ult_color: Color
			if ready:
				ult_text = "%s 已就绪  •  空格释放" % cur_ult_name
				ult_color = Color("#ffe7a8")
			elif _ult_cooldown_left > 0.0:
				ult_text = "%s 余韵 %.0f 秒  •  稍候再蓄" % [cur_ult_name, ceilf(_ult_cooldown_left)]
				ult_color = Color("#c7a97a")
			else:
				ult_text = "%s蓄势  %d%%  •  空格释放" % [cur_ult_name, int(round(_ultimate_charge))]
				ult_color = C_MUTED
			if _hud_changed("ult_text", ult_text):
				_ult_label.text = ult_text
			if _hud_changed("ult_color", ult_color):
				_ult_label.add_theme_color_override("font_color", ult_color)
		if ready != _ult_shown_ready:
			_ult_shown_ready = ready
			var fill: StyleBoxFlat = _ult_bar.get_meta("fill_style")
			fill.bg_color = Color("#ffd36b") if ready else Color("#7c6a3b")
		if _touch_controls != null:
			_touch_controls.set_ult_state(
				cur_ult_name,
				clampf(_ultimate_charge / ULT_MAX, 0.0, 1.0),
				ready and _ult_cooldown_left <= 0.0,
				_ult_cooldown_left,
				ULT_COOLDOWN
			)


## 仅当显示值变化时返回 true 并更新缓存。
func _hud_changed(key: String, value: Variant) -> bool:
	if _hud_cache.has(key) and _hud_cache[key] == value:
		return false
	_hud_cache[key] = value
	return true


func _show_toast(text: String, duration: float = 2.4) -> void:
	if _toast_label == null:
		return
	_toast_label.text = text
	_toast_label.visible = true
	_toast_label.modulate.a = 1.0
	_toast_timer = duration
	_toast_duration = duration


func _update_toast(delta: float) -> void:
	if _toast_label == null or not _toast_label.visible:
		return
	_toast_timer -= delta
	if _toast_timer <= 0.0:
		_toast_label.visible = false
		_toast_timer = 0.0
	else:
		_toast_label.modulate.a = clampf(_toast_timer / 0.55, 0.0, 1.0)


func _update_vignette(delta: float) -> void:
	_hit_flash = maxf(0.0, _hit_flash - delta * 2.1)
	var strength: float = _hit_flash * 0.62
	if player != null and player.alive:
		var ratio: float = player.hp / maxf(1.0, player.max_hp())
		if ratio < 0.35:
			var k: float = clampf((0.35 - ratio) / 0.35, 0.0, 1.0)
			strength = maxf(strength, k * (0.22 + 0.09 * sin(elapsed * 5.5)))
	if _fog_active:
		# 夜雾：冷色暗角压下来，视野边缘逐渐被吞没。
		strength = maxf(strength, 0.46 + 0.05 * sin(elapsed * 1.7))
	if _vignette_mat != null:
		# 全屏着色器在手机 WebGL 上逐像素开销不小：强度为 0 时整块隐藏，只在真正需要时绘制。
		var vignette_on: bool = strength > 0.002
		if _vignette_rect != null and _vignette_rect.visible != vignette_on:
			_vignette_rect.visible = vignette_on
		if vignette_on:
			_vignette_mat.set_shader_parameter("tint", Color(0.07, 0.11, 0.20, 1.0) if _fog_active else Color(0.55, 0.04, 0.06, 1.0))
			_vignette_mat.set_shader_parameter("strength", strength)


# ------------------------------------------------------------- upgrade overlay
func _build_levelup_overlay() -> void:
	_levelup_overlay = Control.new()
	_levelup_overlay.size = Vector2(VIEW_W, VIEW_H)
	_levelup_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_levelup_overlay.visible = false
	_ui_root.add_child(_levelup_overlay)
	_levelup_overlay.add_child(_dim(0.80))

	var center := CenterContainer.new()
	center.position = Vector2.ZERO
	center.size = Vector2(VIEW_W, VIEW_H)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_levelup_overlay.add_child(center)
	var panel := _panel(_style(Color(0.038, 0.065, 0.102, 0.975), Color("#a07c4c"), 12, 34, 24, 2))
	var ps: StyleBoxFlat = panel.get_theme_stylebox("panel")
	ps.shadow_color = Color(0, 0, 0, 0.5)
	ps.shadow_size = 20
	ps.shadow_offset = Vector2(0, 8)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(880, 0)
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var title := _label("破  境", 46, C_GOLD, TITLE_FONT, 4)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_levelup_progress_label = _label("当前 第 1 重    修为 0 / 16    下一境 第 2 重", 22, C_GOLD)
	_levelup_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_levelup_progress_label)
	var line := ColorRect.new()
	line.color = Color(0.65, 0.5, 0.32, 0.45)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(line)
	_levelup_options_box = VBoxContainer.new()
	_levelup_options_box.add_theme_constant_override("separation", 10)
	_levelup_options_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_levelup_options_box)
	_levelup_footer_label = _label("", 16, C_MUTED)
	_levelup_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_levelup_footer_label)


func _make_upgrade_card(choice: Dictionary, index: int) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(880, 104)
	card.focus_mode = Control.FOCUS_ALL
	card.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	var n := _style(Color(0.052, 0.088, 0.132, 0.96), Color(0.38, 0.30, 0.22, 0.95), 8, 0, 0, 1)
	n.shadow_color = Color(0, 0, 0, 0.3)
	n.shadow_size = 5
	n.shadow_offset = Vector2(0, 3)
	var h := _style(Color(0.085, 0.15, 0.21, 0.98), C_GOLD, 8, 0, 0, 1)
	h.border_width_left = 4
	h.expand_margin_left = 2
	h.expand_margin_right = 2
	h.expand_margin_top = 2
	h.expand_margin_bottom = 2
	h.shadow_color = Color(0.9, 0.65, 0.3, 0.22)
	h.shadow_size = 9
	var pr := _style(Color(0.20, 0.085, 0.095, 0.98), C_GOLD, 8, 0, 0, 1)
	pr.border_width_left = 4
	card.add_theme_stylebox_override("normal", n)
	card.add_theme_stylebox_override("hover", h)
	card.add_theme_stylebox_override("pressed", pr)
	card.add_theme_stylebox_override("focus", h)
	card.add_theme_stylebox_override("disabled", n)
	card.pressed.connect(_on_upgrade_chosen.bind(choice))
	card.mouse_entered.connect(_on_card_hover.bind(card))

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)

	var col: Color = choice.get("color", C_GOLD)
	var art_key: String = str(choice.get("art_key", ""))
	var choice_kind: String = str(choice.get("kind", ""))
	var card_art_path: String = ""
	var small_icon_path: String = ""
	if not art_key.is_empty():
		card_art_path = "res://assets/art/ui/card_art/%s.png" % art_key
		if choice_kind == "weapon":
			small_icon_path = "res://assets/art/ui/weapon_icons/%s.png" % art_key
	if not card_art_path.is_empty() and ResourceLoader.exists(card_art_path):
		# 独立大图：每张升级/合成牌使用专属插画，左侧缩略图仍保留小印章作为流派识别。
		var art_frame := PanelContainer.new()
		art_frame.custom_minimum_size = Vector2(136, 84)
		art_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		art_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var art_style := _style(Color(col.r * 0.14, col.g * 0.14, col.b * 0.14, 0.95), Color(col.r, col.g, col.b, 0.65), 6, 0, 0, 1)
		art_frame.add_theme_stylebox_override("panel", art_style)
		row.add_child(art_frame)
		var art := TextureRect.new()
		art.texture = load(card_art_path)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.custom_minimum_size = Vector2(136, 84)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_frame.add_child(art)
	var seal := PanelContainer.new()
	seal.custom_minimum_size = Vector2(58, 58)
	seal.size = Vector2(58, 58)
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seal_style := _style(Color(col.r * 0.16, col.g * 0.16, col.b * 0.16, 0.96), col.darkened(0.05), 8, 0, 0, 1)
	seal_style.shadow_color = Color(0, 0, 0, 0.35)
	seal_style.shadow_size = 4
	seal_style.shadow_offset = Vector2(0, 2)
	seal.add_theme_stylebox_override("panel", seal_style)
	row.add_child(seal)
	var seal_root := Control.new()
	seal_root.custom_minimum_size = Vector2(58, 58)
	seal_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal.add_child(seal_root)
	var glyph := _label(str(choice.get("glyph", "?")), 34, col.lightened(0.22), TITLE_FONT, 3)
	glyph.position = Vector2.ZERO
	glyph.size = Vector2(58, 58)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seal_root.add_child(glyph)
	var small_icon: String = small_icon_path
	if not small_icon.is_empty() and ResourceLoader.exists(small_icon):
		glyph.visible = false
		var icon := TextureRect.new()
		icon.texture = load(small_icon)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = Vector2(3, 3)
		icon.size = Vector2(52, 52)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seal_root.add_child(icon)

	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_box.add_theme_constant_override("separation", 4)
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text_box)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.add_child(title_row)
	title_row.add_child(_label(str(choice.get("name", "")), 27, Color("#f4ecd9"), TITLE_FONT, 2))
	if bool(choice.get("is_evolution", false)):
		var evo_panel := PanelContainer.new()
		evo_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		evo_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		evo_panel.add_theme_stylebox_override("panel", _style(Color(1.0, 0.82, 0.45, 0.18), Color("#ffd98a"), 4, 8, 1, 1))
		evo_panel.add_child(_label("神兵合成", 14, Color("#ffe3a8")))
		title_row.add_child(evo_panel)
	if bool(choice.get("milestone", false)):
		var ms_panel := PanelContainer.new()
		ms_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ms_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ms_panel.add_theme_stylebox_override("panel", _style(Color(0.55, 0.82, 0.95, 0.18), Color("#9fe4ff"), 4, 8, 1, 1))
		ms_panel.add_child(_label("破境馈赠", 14, Color("#c9f0ff")))
		title_row.add_child(ms_panel)
	if not bool(choice.get("is_evolution", false)):
		# 合成牌已用金色“神兵合成”徽章标出，不再重复显示同名 tag。
		var tag_panel := PanelContainer.new()
		tag_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tag_panel.add_theme_stylebox_override("panel", _style(Color(col.r, col.g, col.b, 0.13), Color(col.r, col.g, col.b, 0.55), 4, 8, 2, 1))
		var tag_label := _label(str(choice.get("tag", "")), 15, col.lightened(0.28))
		tag_panel.add_child(tag_label)
		title_row.add_child(tag_panel)
	var title_spacer := Control.new()
	title_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(title_spacer)
	var lv_text: String = ""
	if str(choice.get("kind", "")) == "rest":
		lv_text = "休整"
	elif bool(choice.get("is_evolution", false)):
		lv_text = "合成 • 第 1 重"
	elif bool(choice.get("is_new", false)):
		lv_text = "新得 • 第 1 重"
	else:
		lv_text = "第 %d 重 升至 第 %d 重" % [int(choice.get("current_level", 0)), int(choice.get("next_level", 1))]
	if not str(choice.get("kind", "")) == "rest":
		lv_text = lv_text.replace("升至", "→")
	var lv_panel := PanelContainer.new()
	lv_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lv_panel.add_theme_stylebox_override("panel", _style(Color(1.0, 0.82, 0.45, 0.16), Color("#e8b866"), 6, 12, 4, 2))
	var lv_label := _label(lv_text, 22, Color("#ffe3a8"), null, 2)
	lv_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lv_panel.add_child(lv_label)
	title_row.add_child(lv_panel)
	var desc_label := _label(str(choice.get("desc", "")), 17, Color("#cfc7b5"))
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.custom_minimum_size = Vector2(500, 0)
	desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_child(desc_label)
	var hint := _label(str(index + 1), 20, Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.88), PIXEL_FONT, 2)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint.custom_minimum_size = Vector2(22, 0)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(hint)
	return card


# ---------------------------------------------------------------- pause overlay
func _build_pause_overlay() -> void:
	_pause_overlay = Control.new()
	_pause_overlay.size = Vector2(VIEW_W, VIEW_H)
	_pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_overlay.visible = false
	_ui_root.add_child(_pause_overlay)
	_pause_overlay.add_child(_dim(0.72))
	var center := CenterContainer.new()
	center.position = Vector2.ZERO
	center.size = Vector2(VIEW_W, VIEW_H)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_overlay.add_child(center)
	var panel := _panel(_style(Color(0.04, 0.068, 0.105, 0.975), Color("#a07c4c"), 12, 36, 28, 2))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(440, 0)
	box.add_theme_constant_override("separation", 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var title := _label("暂  歇", 44, C_GOLD, TITLE_FONT, 4)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var subtitle := _label("夜色未央，杀机四伏。", 19, C_MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)
	_pause_stats_label = _label("", 18, C_PAPER)
	_pause_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_pause_stats_label)
	var line := ColorRect.new()
	line.color = Color(0.65, 0.5, 0.32, 0.45)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(line)
	_pause_resume_button = _make_menu_button("继续前行", true)
	_pause_resume_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_pause_resume_button.pressed.connect(_resume_game)
	box.add_child(_pause_resume_button)
	var restart := _make_menu_button("重新开始")
	restart.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	restart.pressed.connect(_restart_run)
	box.add_child(restart)
	var to_menu := _make_menu_button("返回山门")
	to_menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	to_menu.pressed.connect(_return_to_menu)
	box.add_child(to_menu)
	var footer := _label(TouchMode.hint_pause_footer(), 16, C_MUTED)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(footer)


# --------------------------------------------------------------- result overlay
func _build_result_overlay() -> void:
	_result_overlay = Control.new()
	_result_overlay.size = Vector2(VIEW_W, VIEW_H)
	_result_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_overlay.visible = false
	_ui_root.add_child(_result_overlay)
	_result_overlay.add_child(_dim(0.82))
	var center := CenterContainer.new()
	center.position = Vector2.ZERO
	center.size = Vector2(VIEW_W, VIEW_H)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_overlay.add_child(center)
	var panel := _panel(_style(Color(0.04, 0.066, 0.10, 0.975), Color("#a07c4c"), 12, 38, 28, 2))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(520, 0)
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	_result_title = _label("魂归长夜", 50, C_GOLD, TITLE_FONT, 4)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_result_title)
	_result_subtitle = _label("", 19, C_MUTED)
	_result_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_result_subtitle)
	var line1 := ColorRect.new()
	line1.color = Color(0.65, 0.5, 0.32, 0.45)
	line1.custom_minimum_size = Vector2(0, 1)
	line1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(line1)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(grid)
	_result_time_value = _add_stat_row(grid, "存活时间")
	_result_kills_value = _add_stat_row(grid, "斩 敌")
	_result_level_value = _add_stat_row(grid, "境 界")
	_result_embers_value = _add_stat_row(grid, "获得魂火", C_GOLD)
	_result_coins_value = _add_stat_row(grid, "灵 钱", C_GOLD)
	_result_best_label = _label("", 16, C_MUTED)
	_result_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_result_best_label)
	var line2 := ColorRect.new()
	line2.color = Color(0.65, 0.5, 0.32, 0.45)
	line2.custom_minimum_size = Vector2(0, 1)
	line2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(line2)
	_result_primary_button = _make_menu_button("再战一场", true)
	_result_primary_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_result_primary_button.pressed.connect(_restart_run)
	box.add_child(_result_primary_button)
	var to_menu := _make_menu_button("返回山门")
	to_menu.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	to_menu.pressed.connect(_return_to_menu)
	box.add_child(to_menu)


# --------------------------------------------------------------- dialogue overlay
func _build_dialogue_overlay() -> void:
	_dialogue_overlay = Control.new()
	_dialogue_overlay.name = "DialogueOverlay"
	_dialogue_overlay.size = Vector2(VIEW_W, VIEW_H)
	_dialogue_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialogue_overlay.visible = false
	_ui_root.add_child(_dialogue_overlay)

	var shade := ColorRect.new()
	shade.color = Color(0.008, 0.015, 0.028, 0.46)
	shade.position = Vector2(0, 478)
	shade.size = Vector2(VIEW_W, 242)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialogue_overlay.add_child(shade)

	var panel := _panel(_style(Color(0.03, 0.05, 0.078, 0.95), Color("#c49c5e"), 10, 30, 18, 2))
	panel.position = Vector2(168, 492)
	panel.size = Vector2(944, 180)
	if TouchMode.is_touch():
		# 触屏端底部换成两枚按钮，面板略加高避免内容溢出。
		panel.position = Vector2(168, 478)
		panel.size = Vector2(944, 204)
	var ps: StyleBoxFlat = panel.get_theme_stylebox("panel")
	ps.shadow_color = Color(0, 0, 0, 0.5)
	ps.shadow_size = 16
	ps.shadow_offset = Vector2(0, 8)
	_dialogue_overlay.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(884, 0)
	box.add_theme_constant_override("separation", 8)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	_dialogue_who_label = _label("孤刃客", 27, C_GOLD, TITLE_FONT, 3)
	box.add_child(_dialogue_who_label)
	var sep := ColorRect.new()
	sep.color = Color(0.65, 0.5, 0.32, 0.42)
	sep.custom_minimum_size = Vector2(0, 1)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(sep)
	_dialogue_text_label = _label("", 23, C_PAPER, null, 2)
	_dialogue_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_text_label.custom_minimum_size = Vector2(884, 50)
	_dialogue_text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_dialogue_text_label)
	var foot := _label(TouchMode.hint_dialogue(), 15, C_MUTED)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	foot.visible = not TouchMode.is_touch()
	box.add_child(foot)
	_dialogue_touch_row = HBoxContainer.new()
	_dialogue_touch_row.alignment = BoxContainer.ALIGNMENT_END
	_dialogue_touch_row.add_theme_constant_override("separation", 12)
	_dialogue_touch_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialogue_touch_row.visible = TouchMode.is_touch()
	box.add_child(_dialogue_touch_row)
	var close_btn := _make_menu_button("合上心绪")
	close_btn.custom_minimum_size = Vector2(148, 42)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 20)
	close_btn.pressed.connect(_close_dialogue)
	_dialogue_touch_row.add_child(close_btn)
	var next_btn := _make_menu_button("继 续", true)
	next_btn.custom_minimum_size = Vector2(148, 42)
	next_btn.focus_mode = Control.FOCUS_NONE
	next_btn.add_theme_font_size_override("font_size", 20)
	next_btn.pressed.connect(_advance_dialogue)
	_dialogue_touch_row.add_child(next_btn)


func _add_stat_row(grid: GridContainer, caption: String, value_color: Color = C_PAPER) -> Label:
	var cap := _label(caption, 19, C_MUTED)
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(cap)
	var val := _label("—", 22, value_color, null, 2)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.custom_minimum_size = Vector2(150, 0)
	grid.add_child(val)
	return val
