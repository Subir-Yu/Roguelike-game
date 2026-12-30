class_name Player
extends Node2D
## The wandering swordsman: movement, stats, weapons and XP. All attacks are
## fired automatically; the player only steers and chooses level-up boons.

signal leveled_up(count: int)
signal stats_changed

const STEP_INTERVAL: float = 0.28

var game: Node = null
var alive: bool = true
var hp: float = 100.0
var level: int = 1
var xp: float = 0.0
var xp_to_next: float = 12.5
var weapons: Dictionary = {"moon_slash": 1}
var passives: Dictionary = {}

var _timers: Dictionary = {}
var _ring_phase: float = 0.0
var _regen_acc: float = 0.0
var _step_timer: float = 0.0
var invuln: float = 0.0
var _hit_flash: float = 0.0
var _facing_left: bool = false

var sprite: AnimatedSprite2D
var shadow: Sprite2D
var camera: Camera2D


func setup(game_ref: Node) -> void:
	game = game_ref
	_build_visuals()
	hp = max_hp()
	_timers = {"moon_slash": 0.35}


func _build_visuals() -> void:
	shadow = Sprite2D.new()
	shadow.texture = ArtRegistry.texture("vfx/shadow", "res://assets/art/vfx/shadow.png")
	shadow.position = Vector2(0, -1)
	shadow.scale = Vector2(0.68, 0.52)
	add_child(shadow)

	sprite = AnimatedSprite2D.new()
	sprite.sprite_frames = ArtRegistry.sprite_frames(
		"res://assets/art/characters/swordsman/frames",
		[
			{"name": "idle", "prefix": "idle_", "count": 2, "fps": 6.0, "loop": true},
			{"name": "run", "prefix": "walk_", "count": 4, "fps": 10.0, "loop": true},
		],
		"characters/swordsman"
	)
	sprite.offset = Vector2(0, -19)
	sprite.position = Vector2(0, 0)
	add_child(sprite)
	sprite.play("idle")

	camera = Camera2D.new()
	camera.position = Vector2(0, -6)
	camera.zoom = Vector2(GameData.CAMERA_ZOOM, GameData.CAMERA_ZOOM)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 7.0
	add_child(camera)
	camera.make_current()


# ------------------------------------------------------------------ stats
func max_hp() -> float:
	return GameData.PLAYER_START_HP + 20.0 * float(passives.get("qi_blood", 0))


func move_speed() -> float:
	return GameData.PLAYER_BASE_SPEED * (1.0 + 0.08 * float(passives.get("light_step", 0)))


func damage_mult() -> float:
	return 1.0 + 0.12 * float(passives.get("keen_eye", 0))


func crit_chance() -> float:
	return 0.05 + 0.03 * float(passives.get("keen_eye", 0))


func attack_speed_mult() -> float:
	return 1.0 + 0.08 * float(passives.get("swift_blade", 0))


func pickup_radius() -> float:
	return GameData.PLAYER_START_PICKUP * (1.0 + 0.20 * float(passives.get("spirit_gather", 0)))


func xp_mult() -> float:
	return 1.0 + 0.12 * float(passives.get("spirit_gather", 0))


func armor() -> float:
	return float(passives.get("iron_robe", 0))


func regen_per_second() -> float:
	return 0.4 * float(passives.get("breath", 0))


# ------------------------------------------------------------------- xp
func xp_needed(for_level: int) -> float:
	return 8.0 + float(for_level) * 4.5


func add_xp(amount: float) -> void:
	if not alive:
		return
	xp += amount * xp_mult()
	var gained: int = 0
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		xp_to_next = xp_needed(level)
		gained += 1
	stats_changed.emit()
	if gained > 0:
		leveled_up.emit(gained)


func heal(amount: float) -> void:
	if not alive:
		return
	hp = clampf(hp + amount, 0.0, max_hp())
	stats_changed.emit()


func take_damage(raw: float) -> void:
	if not alive or invuln > 0.0:
		return
	var final: float = maxf(1.0, raw - armor())
	hp = maxf(0.0, hp - final)
	invuln = 0.36
	_hit_flash = 0.12
	stats_changed.emit()
	if game != null and game.has_method("on_player_hurt"):
		game.on_player_hurt(final)
	if hp <= 0.0:
		alive = false
		if game != null and game.has_method("on_player_died"):
			game.on_player_died()


func apply_upgrade(choice: Dictionary) -> void:
	var kind: String = str(choice.get("kind", ""))
	var id: String = str(choice.get("id", ""))
	match kind:
		"weapon":
			if weapons.has(id):
				weapons[id] = int(weapons[id]) + 1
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
	weapons = {}
	for key in snapshot.get("weapons", {}):
		weapons[str(key)] = int(snapshot["weapons"][key])
	passives = {}
	for key in snapshot.get("passives", {}):
		passives[str(key)] = int(snapshot["passives"][key])
	hp = minf(hp, max_hp())
	stats_changed.emit()


# ------------------------------------------------------------------ loop
func _process(delta: float) -> void:
	if not alive or game == null:
		return
	if invuln > 0.0:
		invuln = maxf(0.0, invuln - delta)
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
		_update_regen(delta)
	else:
		_step_timer = 0.0
		_update_animation(Vector2.ZERO)

	# flash and invulnerability flicker
	if _hit_flash > 0.0:
		sprite.modulate = Color(1.9, 1.55, 1.5, 1.0)
	elif invuln > 0.0:
		var a := 0.55 + 0.35 * sin(Time.get_ticks_msec() * 0.045)
		sprite.modulate = Color(1.0, 1.0, 1.0, a)
	else:
		sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)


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


func _weapon_cooldown(id: String, lvl: int) -> float:
	var base: float = float(GameData.WEAPONS[id]["cooldown"][clampi(lvl - 1, 0, 4)])
	return base / attack_speed_mult()


func _try_fire(id: String, lvl: int) -> bool:
	if game == null:
		return false
	var idx: int = clampi(lvl - 1, 0, 4)
	var w: Dictionary = GameData.WEAPONS[id]
	var dm: float = damage_mult()
	var origin: Vector2 = global_position + Vector2(0, -16)
	match id:
		"moon_slash":
			var target = game.find_nearest_enemy(origin, float(w["range"]))
			if target == null:
				return false
			var dir: Vector2 = (target.global_position - origin).normalized()
			game.spawn_player_projectile("slash", origin + dir * 16.0, dir, {
				"damage": float(w["damage"][idx]) * dm,
				"speed": float(w["speed"]),
				"pierce": int(w["pierce"][idx]),
				"life": 0.9,
				"hit_radius": 15.0,
			})
			AudioDirector.play_weapon_sfx("moon_slash")
			return true
		"pear_rain":
			var target = game.find_nearest_enemy(origin, float(w["range"]))
			if target == null:
				return false
			var base_dir: Vector2 = (target.global_position - origin).normalized()
			var count: int = int(w["count"][idx])
			var spread: float = deg_to_rad(float(w["spread_deg"]))
			for i in range(count):
				var t: float = 0.0 if count <= 1 else float(i) / float(count - 1) - 0.5
				var dir: Vector2 = base_dir.rotated(t * spread)
				game.spawn_player_projectile("needle", origin + dir * 14.0, dir, {
					"damage": float(w["damage"][idx]) * dm,
					"speed": float(w["speed"]),
					"pierce": int(w["pierce"][idx]),
					"life": 0.9,
					"hit_radius": 10.0,
				})
			AudioDirector.play_weapon_sfx("pear_rain")
			return true
		"moon_ring":
			var target = game.find_nearest_enemy(origin, float(w["range"]))
			if target == null:
				return false
			var count: int = int(w["count"][idx])
			_ring_phase = fmod(_ring_phase + 0.41, TAU)
			for i in range(count):
				var angle: float = _ring_phase + TAU * float(i) / float(count)
				var dir: Vector2 = Vector2.RIGHT.rotated(angle)
				game.spawn_player_projectile("orb", origin + dir * 18.0, dir, {
					"damage": float(w["damage"][idx]) * dm,
					"speed": float(w["speed"]),
					"pierce": int(w["pierce"][idx]),
					"life": float(w["life"]),
					"hit_radius": 13.0,
					"spin": 3.5,
				})
			AudioDirector.play_weapon_sfx("moon_ring")
			return true
		"gourd_venom":
			var target = game.find_nearest_enemy(origin, float(w["range"]))
			if target == null:
				return false
			var target_pos: Vector2 = target.global_position + Vector2(0, -6)
			var dist: float = maxf(1.0, origin.distance_to(target_pos))
			var travel: float = clampf(dist / float(w["speed"]), 0.25, 1.1)
			game.spawn_player_projectile("venom", origin, (target_pos - origin).normalized(), {
				"damage": float(w["damage"][idx]) * dm,
				"speed": dist / travel,
				"pierce": 0,
				"life": travel + 0.04,
				"hit_radius": 9.0,
				"drop_radius": float(w["radius"][idx]),
				"drop_duration": float(w["duration"]),
				"drop_tick": float(w["tick"]),
			})
			AudioDirector.play_weapon_sfx("gourd_venom")
			return true
	return false
