class_name Player
extends Node2D
## The wandering hero: movement, stats, weapons and XP. All attacks are
## fired automatically; the player only steers and chooses level-up boons.

signal leveled_up(count: int)
signal stats_changed


## 主角脚下的小血条：跟随角色移动，但在镜头缩放下保持固定的屏幕像素大小。
## 数值只在变化时重绘，避免每帧触发 CanvasItem 重绘。
class HealthBar extends Control:
	var ratio: float = 1.0
	var _color_state: int = -1

	func sync(current_hp: float, max_hp: float) -> void:
		var next_ratio: float = clampf(current_hp / maxf(1.0, max_hp), 0.0, 1.0)
		var next_state: int = 0 if next_ratio > 0.5 else (1 if next_ratio > 0.28 else 2)
		if is_equal_approx(next_ratio, ratio) and next_state == _color_state:
			return
		ratio = next_ratio
		_color_state = next_state
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		# 深色墨影描边 + 暗底，保证在亮色地面与夜战背景上都清晰可辨。
		draw_rect(Rect2(-1.0, -1.0, w + 2.0, h + 2.0), Color(0.01, 0.015, 0.025, 0.82))
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.105, 0.075, 0.095, 0.96))
		var filled: float = maxf(0.0, (w - 2.0) * ratio)
		if filled <= 0.0:
			return
		var col: Color = Color("#73bf80")
		if _color_state == 1:
			col = Color("#d7a84a")
		elif _color_state == 2:
			col = Color("#cf4d44")
		draw_rect(Rect2(1.0, 1.0, filled, h - 2.0), col)
		if h > 4.0:
			# 顶部一抹浅高光，让短血条也有朴素的体积感。
			draw_rect(Rect2(1.0, 1.0, filled, maxf(1.0, (h - 2.0) * 0.34)), Color(1.0, 1.0, 1.0, 0.20))


const STEP_INTERVAL: float = 0.28
const MAGNET_PICKUP_MULT: float = 1.6

var game: Node = null
var alive: bool = true
var hp: float = 100.0
var level: int = 1
var xp: float = 0.0
var xp_to_next: float = 16.0
var character_id: String = "swordsman"
var magnet_time: float = 0.0
var weapons: Dictionary = {"moon_slash": 1}
var passives: Dictionary = {}

var _timers: Dictionary = {}
var _ring_phase: float = 0.0
var _regen_acc: float = 0.0
var _step_timer: float = 0.0
var _skill_timer: float = 0.0
var invuln: float = 0.0
## 最近一次实际受击的来源（仅用于 QA 诊断，不影响玩法）。
var last_damage_source: String = ""
var _hit_flash: float = 0.0
var _facing_left: bool = false
var slow_time: float = 0.0
var slow_mult: float = 1.0

var sprite: AnimatedSprite2D
var shadow: Sprite2D
var camera: Camera2D
var hp_bar_root: Node2D
var health_bar: HealthBar


func setup(game_ref: Node) -> void:
	game = game_ref
	var meta: Node = get_node_or_null("/root/MetaProgression")
	if meta != null and meta.has_method("get_selected_character"):
		character_id = str(meta.get_selected_character())
	# The default blade is replaced with the hero's starting weapon unless a
	# caller already supplied a custom arsenal before setup.
	if weapons.size() == 1 and weapons.has("moon_slash") and int(weapons["moon_slash"]) == 1:
		var start_id: String = str(character_cfg().get("start_weapon", "moon_slash"))
		weapons = {start_id: 1}
	_build_visuals()
	hp = max_hp()
	xp_to_next = xp_needed(level)
	if not stats_changed.is_connected(_sync_health_bar):
		stats_changed.connect(_sync_health_bar)
	_sync_health_bar()
	_skill_timer = 2.5 if str(character_cfg().get("skill", "")) != "" else 0.0
	_timers = {}
	for id in weapons.keys():
		_timers[str(id)] = 0.35


func _build_visuals() -> void:
	var cfg: Dictionary = character_cfg()
	shadow = Sprite2D.new()
	shadow.texture = ArtRegistry.texture("vfx/shadow", "res://assets/art/vfx/shadow.png")
	shadow.position = Vector2(0, -1)
	shadow.scale = Vector2(0.68, 0.52)
	add_child(shadow)

	sprite = AnimatedSprite2D.new()
	sprite.sprite_frames = ArtRegistry.sprite_frames(
		str(cfg.get("frames", "res://assets/art/characters/swordsman/frames")),
		cfg.get("anims", []),
		str(cfg.get("art_key", "characters/swordsman"))
	)
	sprite.offset = Vector2(0, float(cfg.get("sprite_offset_y", -19.0)))
	sprite.scale = Vector2.ONE * float(cfg.get("sprite_scale", 1.0))
	sprite.position = Vector2(0, 0)
	add_child(sprite)
	sprite.play("idle")

	# 主角脚下的紧凑血条：锚定在脚底，屏幕尺寸固定为 46x7 逻辑像素。
	hp_bar_root = Node2D.new()
	hp_bar_root.name = "HpBarRoot"
	hp_bar_root.position = Vector2(0, 11)
	hp_bar_root.scale = Vector2.ONE / GameData.CAMERA_ZOOM
	add_child(hp_bar_root)
	health_bar = HealthBar.new()
	health_bar.name = "HealthBar"
	health_bar.position = Vector2(-23, 0)
	health_bar.size = Vector2(46, 7)
	health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar_root.add_child(health_bar)

	camera = Camera2D.new()
	camera.position = Vector2(0, -6)
	camera.zoom = Vector2(GameData.CAMERA_ZOOM, GameData.CAMERA_ZOOM)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 7.0
	add_child(camera)
	camera.make_current()


# ------------------------------------------------------------------ stats
func character_cfg() -> Dictionary:
	return GameData.character_cfg(character_id)


func display_name() -> String:
	return str(character_cfg().get("name", "孤刃客"))


func max_hp() -> float:
	# 境界淬体：每升一重也加一点气血，后期即使升级变慢，也不会被怪潮一轮带走。
	return float(character_cfg().get("hp", GameData.PLAYER_START_HP)) + 20.0 * float(passives.get("qi_blood", 0)) + 2.0 * float(level - 1)


func move_speed() -> float:
	var slow: float = slow_mult if slow_time > 0.0 else 1.0
	return float(character_cfg().get("speed", GameData.PLAYER_BASE_SPEED)) * (1.0 + 0.05 * float(passives.get("light_step", 0)) + 0.003 * float(level - 1)) * slow


## 寒符迟滞：取更狠的减速倍率并刷新持续时间（下限 0.3 倍移速）。
func apply_slow(mult: float, seconds: float) -> void:
	if not alive:
		return
	var current: float = slow_mult if slow_time > 0.0 else 1.0
	slow_mult = clampf(minf(current, mult), 0.3, 1.0)
	slow_time = maxf(slow_time, seconds)


## Each realm (level) slightly tempers body and blade, so even as level-ups slow
## down in the late game the hero keeps growing alongside the denser hordes.
func mastery_multiplier() -> float:
	return 1.0 + 0.03 * float(level - 1)


func damage_mult() -> float:
	var base: float = float(character_cfg().get("damage_mult", 1.0))
	return base * (1.0 + 0.12 * float(passives.get("keen_eye", 0))) * (1.0 + 0.05 * float(passives.get("soul_siphon", 0))) * mastery_multiplier()


func crit_chance() -> float:
	return float(character_cfg().get("crit_bonus", 0.0)) + 0.05 + 0.03 * float(passives.get("keen_eye", 0))


func attack_speed_mult() -> float:
	return float(character_cfg().get("attack_speed_mult", 1.0)) * (1.0 + 0.08 * float(passives.get("swift_blade", 0)))


func pickup_radius() -> float:
	var radius: float = GameData.PLAYER_START_PICKUP * float(character_cfg().get("pickup_mult", 1.0)) * (1.0 + 0.20 * float(passives.get("spirit_gather", 0)))
	if magnet_time > 0.0:
		radius *= MAGNET_PICKUP_MULT
	if game != null and game.has_method("is_fog_active") and game.is_fog_active():
		# 夜雾里灵觉受阻：拾取范围收窄四分之一。
		radius *= 0.75
	return radius


func activate_magnet(seconds: float = 10.0) -> void:
	magnet_time = maxf(magnet_time, seconds)
	stats_changed.emit()


func coin_gain_multiplier() -> float:
	return 1.0 + 0.20 * float(passives.get("gilded_luck", 0))


func kill_heal() -> float:
	return 0.15 * float(passives.get("soul_siphon", 0))


func xp_mult() -> float:
	return 1.0 + 0.12 * float(passives.get("spirit_gather", 0))


func armor() -> float:
	return float(passives.get("iron_robe", 0))


func regen_per_second() -> float:
	return 0.4 * float(passives.get("breath", 0))


## Luck drives both fusion-roll chance and how often catalyst weapons appear.
func luck() -> float:
	return float(character_cfg().get("luck_bonus", 0.0)) + GameData.BASE_LUCK + GameData.LUCK_PER_STACK * float(passives.get("lucky_star", 0)) + 4.0 * float(passives.get("gilded_luck", 0))


# ------------------------------------------------------------------- xp
## 前期升级快、后期升级慢：需求随等级四次增长，越往后每一重都要多杀一大截怪。
## 初始门槛约 14.9；之后按 xp_needed(L) 递增：L2->3≈21.7, L5->6≈62.5, L10->11≈290, L20->21≈2650, L30->31≈11650。
func xp_needed(for_level: int) -> float:
	var l: float = float(maxi(1, for_level))
	return 10.0 + 4.0 * l + 0.8 * l * l + 0.04 * l * l * l + 0.012 * l * l * l * l


func add_xp(amount: float) -> void:
	if not alive:
		return
	xp += amount * xp_mult()
	var gained: int = 0
	while xp >= xp_to_next:
		xp -= xp_to_next
		var old_max_hp: float = max_hp()
		level += 1
		xp_to_next = xp_needed(level)
		if alive:
			hp = minf(max_hp(), hp + maxf(0.0, max_hp() - old_max_hp))
		gained += 1
	stats_changed.emit()
	if gained > 0:
		leveled_up.emit(gained)


func heal(amount: float) -> void:
	if not alive:
		return
	hp = clampf(hp + amount, 0.0, max_hp())
	stats_changed.emit()


func take_damage(raw: float, source: String = "") -> void:
	if not alive or invuln > 0.0:
		return
	last_damage_source = source
	var final: float = maxf(1.0, raw - armor())
	hp = maxf(0.0, hp - final)
	invuln = 0.36
	_hit_flash = 0.12
	stats_changed.emit()
	if game != null and game.has_method("on_player_hurt"):
		game.on_player_hurt(final)
	if hp <= 0.0:
		alive = false
		_sync_health_bar()
		if game != null and game.has_method("on_player_died"):
			game.on_player_died()


func apply_upgrade(choice: Dictionary) -> void:
	var kind: String = str(choice.get("kind", ""))
	var id: String = str(choice.get("id", ""))
	match kind:
		"weapon":
			if bool(choice.get("is_evolution", false)):
				var replaces: String = str(choice.get("replaces", ""))
				if replaces != "":
					weapons.erase(replaces)
					_timers.erase(replaces)
				weapons[id] = 1
				_timers[id] = 0.15
			elif weapons.has(id):
				var cap: int = int(GameData.WEAPONS[id]["max_level"])
				weapons[id] = mini(cap, int(weapons[id]) + 1)
			else:
				weapons[id] = 1
				_timers[id] = 0.2
		"passive":
			passives[id] = int(passives.get(id, 0)) + 1
			if id == "qi_blood":
				hp = minf(max_hp(), hp + 20.0)
		"rest":
			heal(max_hp() * 0.3)
			add_xp(30.0)
	stats_changed.emit()


func restore_snapshot(snapshot: Dictionary) -> void:
	level = int(snapshot.get("level", 1))
	xp = float(snapshot.get("xp", 0.0))
	xp_to_next = xp_needed(level)
	hp = float(snapshot.get("hp", hp))
	slow_time = 0.0
	slow_mult = 1.0
	weapons = {}
	for key in snapshot.get("weapons", {}):
		weapons[str(key)] = int(snapshot["weapons"][key])
	passives = {}
	for key in snapshot.get("passives", {}):
		passives[str(key)] = int(snapshot["passives"][key])
	hp = minf(hp, max_hp())
	_timers = {}
	for key in weapons.keys():
		_timers[str(key)] = 0.3
	stats_changed.emit()


# ------------------------------------------------------------------ loop
func _sync_health_bar() -> void:
	if health_bar == null:
		return
	health_bar.visible = alive
	health_bar.sync(hp, max_hp())


func _process(delta: float) -> void:
	if not alive or game == null:
		return
	if magnet_time > 0.0:
		magnet_time = maxf(0.0, magnet_time - delta)
	if invuln > 0.0:
		invuln = maxf(0.0, invuln - delta)
	if slow_time > 0.0:
		slow_time = maxf(0.0, slow_time - delta)
		if slow_time <= 0.0:
			slow_mult = 1.0
	if _hit_flash > 0.0:
		_hit_flash = maxf(0.0, _hit_flash - delta)

	if game.state == game.State.RUNNING:
		var input_dir := Vector2(
			Input.get_axis("move_left", "move_right"),
			Input.get_axis("move_forward", "move_backward")
		)
		if input_dir.length() > 1.0:
			input_dir = input_dir.normalized()
		global_position += input_dir * move_speed() * delta
		# 实体障碍（屋舍、岩石、机关）会挡住侠客的走位，必须绕行。
		if game.has_method("resolve_entity_collision"):
			global_position = game.resolve_entity_collision(global_position, 13.0)
		if input_dir.length() > 0.05:
			# 交替甲/乙两枚足音采样；刚从静止起步时第一步立即落地。
			_step_timer -= delta
			if _step_timer <= 0.0:
				AudioDirector.play_footstep()
				_step_timer = STEP_INTERVAL
		else:
			_step_timer = 0.0
		_update_animation(input_dir)
		_update_weapons(delta)
		_update_character_skill(delta)
		_update_regen(delta)
	else:
		_step_timer = 0.0
		_update_animation(Vector2.ZERO)

	# flash and invulnerability flicker
	var base_tint: Color = character_cfg().get("tint", Color(1.0, 1.0, 1.0, 1.0))
	if _hit_flash > 0.0:
		sprite.modulate = Color(1.9, 1.55, 1.5, 1.0)
	elif invuln > 0.0:
		var a := 0.55 + 0.35 * sin(Time.get_ticks_msec() * 0.045)
		sprite.modulate = Color(base_tint.r, base_tint.g, base_tint.b, a)
	else:
		sprite.modulate = base_tint


func _update_animation(input_dir: Vector2) -> void:
	if input_dir.length() > 0.05:
		if absf(input_dir.x) > 0.05:
			_facing_left = input_dir.x < 0.0
		sprite.flip_h = _facing_left
		if sprite.animation != "run":
			sprite.play("run")
	else:
		if sprite.animation != "idle":
			sprite.play("idle")


func _update_regen(delta: float) -> void:
	var r: float = regen_per_second()
	if r <= 0.0:
		return
	_regen_acc += r * delta
	if _regen_acc >= 1.0:
		var whole: float = floorf(_regen_acc)
		_regen_acc -= whole
		if hp < max_hp():
			hp = minf(max_hp(), hp + whole)
			stats_changed.emit()


func _update_weapons(delta: float) -> void:
	for id in weapons.keys():
		var key: String = str(id)
		var cd: float = float(_timers.get(key, 0.0)) - delta
		if cd <= 0.0:
			if _try_fire(key, int(weapons[key])):
				cd = _weapon_cooldown(key, int(weapons[key]))
			else:
				cd = 0.1
		_timers[key] = cd


func _update_character_skill(delta: float) -> void:
	var cfg: Dictionary = character_cfg()
	var skill: String = str(cfg.get("skill", ""))
	if skill == "":
		return
	_skill_timer -= delta
	if _skill_timer <= 0.0:
		_skill_timer = _cast_character_skill(skill, cfg)


## 角色专属技：独立于大招与兵器循环，每个侠客拥有不同招式。
func _cast_character_skill(skill: String, cfg: Dictionary) -> float:
	var cd: float = maxf(1.0, float(cfg.get("skill_cooldown", 6.0))) / maxf(0.1, attack_speed_mult())
	match skill:
		"petal_dance":
			var count: int = maxi(1, int(cfg.get("skill_count", 10)))
			var dmg: float = float(cfg.get("skill_damage", 26.0)) * damage_mult()
			var origin: Vector2 = global_position + Vector2(0, -16)
			var range_value: float = 260.0
			var speed: float = 400.0
			for i in range(count):
				var dir: Vector2 = Vector2.RIGHT.rotated(TAU * float(i) / float(count) + _ring_phase)
				var params: Dictionary = {
					"damage": dmg, "pierce": 3, "hit_radius": 14.0,
					"life": range_value / speed + range_value / (speed * 1.25) + 0.22,
					"tint": Color("#ffb7d5"), "scale": 0.8,
					"speed": speed, "boomerang": true, "range": range_value,
					"return_speed": speed * 1.25, "spin": 15.0,
				}
				game.spawn_player_projectile("boomerang", origin + dir * 18.0, dir, params)
			_ring_phase = fmod(_ring_phase + 0.37, TAU)
			AudioDirector.play_weapon_sfx("peach_boomerang")
			return cd
	return 0.0


func _weapon_cooldown(id: String, lvl: int) -> float:
	var base: float = float(GameData.weapon_stat(id, "cooldown", lvl, 1.0))
	return base / attack_speed_mult()


func _shot_params(id: String, lvl: int, w: Dictionary, dm: float) -> Dictionary:
	var params: Dictionary = {
		"damage": float(GameData.weapon_stat(id, "damage", lvl, 10.0)) * dm,
		"pierce": int(GameData.weapon_stat(id, "pierce", lvl, 1)),
		"hit_radius": float(GameData.weapon_stat(id, "hit_radius", lvl, 12.0)),
		"life": float(GameData.weapon_stat(id, "life", lvl, 0.9)),
		"tint": w.get("tint", w.get("color", Color.WHITE)),
		"scale": float(w.get("scale", 1.0)),
	}
	var speed: float = float(GameData.weapon_stat(id, "speed", lvl, 0.0))
	if speed > 0.0:
		params["speed"] = speed
	return params


func _try_fire(id: String, lvl: int) -> bool:
	if game == null:
		return false
	var w: Dictionary = GameData.WEAPONS[id]
	var family: String = str(w.get("family", id))
	var dm: float = damage_mult()
	var origin: Vector2 = global_position + Vector2(0, -16)
	match family:
		"moon_slash":
			return _fire_slash(id, lvl, w, dm, origin)
		"pear_rain":
			return _fire_pear_rain(id, lvl, w, dm, origin)
		"moon_ring":
			return _fire_moon_ring(id, lvl, w, dm, origin)
		"gourd_venom":
			return _fire_gourd(id, lvl, w, dm, origin)
		"flame_talisman":
			return _fire_flame(id, lvl, w, dm, origin)
		"thunder_seal":
			return _fire_thunder(id, lvl, w, dm, origin)
		"bamboo_swords":
			return _fire_bamboo(id, lvl, w, dm, origin)
		"peach_boomerang":
			return _fire_boomerang(id, lvl, w, dm, origin)
		"war_hammer":
			return _fire_hammer(id, lvl, w, dm, origin)
		"twin_fangs":
			return _fire_twin_fangs(id, lvl, w, dm, origin)
	return false


# ------------------------------------------------------- weapon families
## 镇岳锤 / 崩天巨锤：锁定最近敌人位置重锤落地，范围伤害并击退（对可破坏物同样有效）。
func _fire_hammer(id: String, lvl: int, w: Dictionary, dm: float, origin: Vector2) -> bool:
	var reach: float = float(GameData.weapon_stat(id, "range", lvl, 250.0))
	var target = game.find_nearest_enemy(origin, reach)
	if target == null:
		return false
	var to_target: Vector2 = target.global_position - origin
	var dist: float = to_target.length()
	var dir: Vector2 = to_target / maxf(1.0, dist)
	var impact: Vector2 = origin + dir * minf(dist, reach)
	var radius: float = float(GameData.weapon_stat(id, "radius", lvl, 72.0))
	var dmg: float = float(GameData.weapon_stat(id, "damage", lvl, 44.0)) * dm
	game.hammer_slam(self, impact, radius, dmg, w.get("tint", w.get("color", Color("#ffd98f"))))
	AudioDirector.play_weapon_sfx(id)
	return true


## 追魂双匕 / 无影双绝：朝最近敌人扇形连发高速短匕，短射程、高攻速、低单发。
func _fire_twin_fangs(id: String, lvl: int, w: Dictionary, dm: float, origin: Vector2) -> bool:
	var target = game.find_nearest_enemy(origin, float(GameData.weapon_stat(id, "range", lvl, 240.0)))
	if target == null:
		return false
	var base_dir: Vector2 = (target.global_position - origin).normalized()
	var count: int = int(GameData.weapon_stat(id, "count", lvl, 2))
	var spread: float = deg_to_rad(float(w.get("spread_deg", 18.0)))
	for i in range(count):
		var t: float = 0.0 if count <= 1 else float(i) / float(count - 1) - 0.5
		var dir: Vector2 = base_dir.rotated(t * spread)
		var params: Dictionary = _shot_params(id, lvl, w, dm)
		params["speed"] = float(GameData.weapon_stat(id, "speed", lvl, 500.0))
		params["life"] = float(GameData.weapon_stat(id, "life", lvl, 0.48))
		params["scale"] = float(w.get("scale", 0.8))
		game.spawn_player_projectile("needle", origin + dir * 14.0, dir, params)
	AudioDirector.play_weapon_sfx(id)
	return true


func _fire_slash(id: String, lvl: int, w: Dictionary, dm: float, origin: Vector2) -> bool:
	var target = game.find_nearest_enemy(origin, float(GameData.weapon_stat(id, "range", lvl, 330.0)))
	if target == null:
		return false
	var base_dir: Vector2 = (target.global_position - origin).normalized()
	var count: int = int(GameData.weapon_stat(id, "count", lvl, 1))
	var spread: float = deg_to_rad(float(w.get("spread_deg", 0.0)))
	for i in range(count):
		var t: float = 0.0 if count <= 1 else float(i) / float(count - 1) - 0.5
		var dir: Vector2 = base_dir.rotated(t * spread)
		var params: Dictionary = _shot_params(id, lvl, w, dm)
		params["speed"] = float(GameData.weapon_stat(id, "speed", lvl, 430.0))
		params["life"] = float(GameData.weapon_stat(id, "life", lvl, 0.9))
		game.spawn_player_projectile("slash", origin + dir * 16.0, dir, params)
	AudioDirector.play_weapon_sfx(id)
	return true


func _fire_pear_rain(id: String, lvl: int, w: Dictionary, dm: float, origin: Vector2) -> bool:
	var target = game.find_nearest_enemy(origin, float(GameData.weapon_stat(id, "range", lvl, 360.0)))
	if target == null:
		return false
	var base_dir: Vector2 = (target.global_position - origin).normalized()
	var count: int = int(GameData.weapon_stat(id, "count", lvl, 3))
	var spread: float = deg_to_rad(float(GameData.weapon_stat(id, "spread_deg", lvl, 44.0)))
	for i in range(count):
		var t: float = 0.0 if count <= 1 else float(i) / float(count - 1) - 0.5
		var dir: Vector2 = base_dir.rotated(t * spread)
		var params: Dictionary = _shot_params(id, lvl, w, dm)
		params["speed"] = float(GameData.weapon_stat(id, "speed", lvl, 470.0))
		params["life"] = float(GameData.weapon_stat(id, "life", lvl, 0.9))
		game.spawn_player_projectile("needle", origin + dir * 14.0, dir, params)
	AudioDirector.play_weapon_sfx(id)
	return true


func _fire_moon_ring(id: String, lvl: int, w: Dictionary, dm: float, origin: Vector2) -> bool:
	var target = game.find_nearest_enemy(origin, float(GameData.weapon_stat(id, "range", lvl, 250.0)))
	if target == null:
		return false
	var count: int = int(GameData.weapon_stat(id, "count", lvl, 3))
	_ring_phase = fmod(_ring_phase + 0.41, TAU)
	for i in range(count):
		var angle: float = _ring_phase + TAU * float(i) / float(count)
		var dir: Vector2 = Vector2.RIGHT.rotated(angle)
		var params: Dictionary = _shot_params(id, lvl, w, dm)
		params["speed"] = float(GameData.weapon_stat(id, "speed", lvl, 210.0))
		params["life"] = float(GameData.weapon_stat(id, "life", lvl, 1.7))
		params["spin"] = float(GameData.weapon_stat(id, "spin", lvl, 3.5))
		game.spawn_player_projectile("orb", origin + dir * 18.0, dir, params)
	AudioDirector.play_weapon_sfx(id)
	return true


func _fire_gourd(id: String, lvl: int, w: Dictionary, dm: float, origin: Vector2) -> bool:
	var target = game.find_nearest_enemy(origin, float(GameData.weapon_stat(id, "range", lvl, 300.0)))
	if target == null:
		return false
	var target_pos: Vector2 = target.global_position + Vector2(0, -6)
	var dist: float = maxf(1.0, origin.distance_to(target_pos))
	var travel: float = clampf(dist / float(GameData.weapon_stat(id, "speed", lvl, 250.0)), 0.25, 1.1)
	var params: Dictionary = _shot_params(id, lvl, w, dm)
	params["speed"] = dist / travel
	params["pierce"] = 0
	params["life"] = travel + 0.04
	params["drop_radius"] = float(GameData.weapon_stat(id, "radius", lvl, 62.0))
	params["drop_duration"] = float(GameData.weapon_stat(id, "duration", lvl, 3.8))
	params["drop_tick"] = float(GameData.weapon_stat(id, "tick", lvl, 0.45))
	params["target_pos"] = target_pos
	game.spawn_player_projectile("venom", origin, (target_pos - origin).normalized(), params)
	AudioDirector.play_weapon_sfx(id)
	return true


func _fire_flame(id: String, lvl: int, w: Dictionary, dm: float, origin: Vector2) -> bool:
	var target = game.find_nearest_enemy(origin, float(GameData.weapon_stat(id, "range", lvl, 340.0)))
	if target == null:
		return false
	var target_pos: Vector2 = target.global_position + Vector2(0, -6)
	var dist: float = maxf(1.0, origin.distance_to(target_pos))
	var travel: float = clampf(dist / float(GameData.weapon_stat(id, "speed", lvl, 270.0)), 0.22, 1.05)
	var params: Dictionary = _shot_params(id, lvl, w, dm)
	params["speed"] = dist / travel
	params["pierce"] = 0
	params["life"] = travel + 0.05
	params["drop_radius"] = float(GameData.weapon_stat(id, "radius", lvl, 64.0))
	params["drop_duration"] = float(GameData.weapon_stat(id, "burn_duration", lvl, 1.9))
	params["drop_tick"] = float(GameData.weapon_stat(id, "burn_tick", lvl, 0.45))
	params["drop_tick_damage"] = float(GameData.weapon_stat(id, "burn", lvl, 8.0)) * dm
	params["target_pos"] = target_pos
	game.spawn_player_projectile("fire", origin, (target_pos - origin).normalized(), params)
	AudioDirector.play_weapon_sfx(id)
	return true


func _fire_thunder(id: String, lvl: int, w: Dictionary, dm: float, origin: Vector2) -> bool:
	var target = game.find_nearest_enemy(origin, float(GameData.weapon_stat(id, "range", lvl, 340.0)))
	if target == null:
		return false
	var chain_range: float = float(GameData.weapon_stat(id, "chain_range", lvl, 190.0))
	var jump_falloff: float = float(w.get("jump_falloff", 0.9))
	var hits_left: int = int(GameData.weapon_stat(id, "chains", lvl, 2)) + 1
	var dmg: float = float(GameData.weapon_stat(id, "damage", lvl, 24.0)) * dm
	var color: Color = w.get("tint", w.get("color", Color("#b9a7ff")))
	var visited: Dictionary = {}
	var points: Array = [Vector2.ZERO]
	var from_pos: Vector2 = origin
	var current = target
	while current != null and hits_left > 0:
		var cid: int = current.get_instance_id()
		if visited.has(cid):
			break
		visited[cid] = true
		current.take_damage(dmg, game.rng.randf() < crit_chance(), true)
		var cpos: Vector2 = current.center()
		points.append(cpos - origin)
		from_pos = cpos
		hits_left -= 1
		if hits_left <= 0:
			break
		current = _find_chain_target(from_pos, chain_range, visited, current)
		dmg *= jump_falloff
	game.spawn_fx("chain", origin, {"points": points, "color": color, "width": 3.5 if bool(w.get("evolved", false)) else 2.5})
	AudioDirector.play_weapon_sfx(id)
	return true


func _find_chain_target(from_pos: Vector2, max_dist: float, visited: Dictionary, exclude) -> Node2D:
	var best: Node2D = null
	var best_d: float = max_dist * max_dist
	for enemy in game.get_active_enemies():
		if enemy == exclude or enemy.alive == false:
			continue
		if visited.has(enemy.get_instance_id()):
			continue
		var d: float = from_pos.distance_squared_to(enemy.center())
		if d < best_d:
			best_d = d
			best = enemy
	return best


func _fire_bamboo(id: String, lvl: int, w: Dictionary, dm: float, origin: Vector2) -> bool:
	var count: int = int(GameData.weapon_stat(id, "count", lvl, 2))
	var radius: float = float(GameData.weapon_stat(id, "orbit_radius", lvl, 70.0))
	var life: float = float(GameData.weapon_stat(id, "life", lvl, 3.2))
	var orbit_speed: float = float(GameData.weapon_stat(id, "orbit_speed", lvl, 2.2))
	var rehit: float = float(GameData.weapon_stat(id, "rehit_cd", lvl, 0.55))
	var base_angle: float = float(_ring_phase)
	_ring_phase = fmod(_ring_phase + 0.83, TAU)
	for i in range(count):
		var angle: float = base_angle + TAU * float(i) / float(count)
		var dir: Vector2 = Vector2.RIGHT.rotated(angle)
		var params: Dictionary = _shot_params(id, lvl, w, dm)
		params.erase("speed")
		params.erase("pierce")
		params["life"] = life
		params["orbit"] = true
		params["orbit_radius"] = radius
		params["orbit_speed"] = orbit_speed
		params["orbit_angle"] = angle
		params["rehit_cd"] = rehit
		game.spawn_player_projectile("bamboo_sword", origin + dir * radius, dir, params)
	AudioDirector.play_weapon_sfx(id)
	return true


func _fire_boomerang(id: String, lvl: int, w: Dictionary, dm: float, origin: Vector2) -> bool:
	var target = game.find_nearest_enemy(origin, float(GameData.weapon_stat(id, "range", lvl, 320.0)))
	if target == null:
		return false
	var base_dir: Vector2 = (target.global_position - origin).normalized()
	var count: int = int(GameData.weapon_stat(id, "count", lvl, 2))
	var radial: bool = bool(w.get("radial", false))
	var spread: float = deg_to_rad(float(GameData.weapon_stat(id, "spread_deg", lvl, 34.0)))
	var speed: float = float(GameData.weapon_stat(id, "speed", lvl, 380.0))
	var range_value: float = float(GameData.weapon_stat(id, "range", lvl, 320.0))
	for i in range(count):
		var dir: Vector2
		if radial:
			dir = Vector2.RIGHT.rotated(TAU * float(i) / float(count))
		else:
			var t: float = 0.0 if count <= 1 else float(i) / float(count - 1) - 0.5
			dir = base_dir.rotated(t * spread)
		var params: Dictionary = _shot_params(id, lvl, w, dm)
		params["speed"] = speed
		params["boomerang"] = true
		params["range"] = range_value
		params["return_speed"] = speed * 1.25
		params["life"] = range_value / speed + range_value / (speed * 1.25) + 0.25
		params["spin"] = float(GameData.weapon_stat(id, "spin", lvl, 13.0))
		game.spawn_player_projectile("boomerang", origin + dir * 18.0, dir, params)
	AudioDirector.play_weapon_sfx(id)
	return true
