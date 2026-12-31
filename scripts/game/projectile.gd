class_name Projectile
extends Node2D
## Player blades / needles / moon qi / fire charms / bamboo sword orbits /
## peach boomerangs and enemy blood crescents. Mechanics are selected by params
## so weapon families can be evolved without duplicating projectile scripts.

var game: Node = null
var kind: String = "slash"
var team: String = "player"
var velocity: Vector2 = Vector2.ZERO
var damage: float = 10.0
var pierce: int = 0
var hit_radius: float = 12.0
var life: float = 1.0
var alive: bool = true
var spin: float = 0.0

var _remaining_life: float = 1.0
var _elapsed: float = 0.0
var _spin_acc: float = 0.0
var _hit_ids: Dictionary = {}
var _start_pos: Vector2 = Vector2.ZERO
var _landing_target: Vector2 = Vector2.ZERO
var _is_arc: bool = false
var _is_fire_arc: bool = false
var _drop_radius: float = 44.0
var _drop_duration: float = 3.0
var _drop_tick: float = 0.5
var _drop_tick_damage: float = 0.0
var _frames: AnimatedSprite2D
var _body_scale: float = 1.0
var _extra_scale: float = 1.0
var _tint: Color = Color.WHITE
var _slow_mult: float = 0.0
var _slow_time: float = 0.0

# bamboo sword orbit
var _orbit: bool = false
var _orbit_radius: float = 70.0
var _orbit_speed: float = 2.2
var _orbit_angle: float = 0.0
var _rehit_cd: float = 0.5
var _rehit_timers: Dictionary = {}

# peach boomerang
var _boomerang: bool = false
var _boomerang_out: bool = true
var _boomerang_travel: float = 0.0
var _boomerang_range: float = 320.0
var _return_speed: float = 460.0


func setup(game_ref: Node, kind_id: String, team_id: String, start_pos: Vector2, dir: Vector2, params: Dictionary) -> void:
	game = game_ref
	kind = kind_id
	team = team_id
	position = start_pos
	_start_pos = start_pos
	velocity = dir.normalized() * float(params.get("speed", 300.0))
	damage = float(params.get("damage", 10.0))
	pierce = int(params.get("pierce", 0))
	hit_radius = float(params.get("hit_radius", 12.0))
	life = float(params.get("life", 1.0))
	_remaining_life = life
	spin = float(params.get("spin", 0.0))
	_extra_scale = float(params.get("scale", 1.0))
	_tint = params.get("tint", Color.WHITE)
	_slow_mult = float(params.get("slow_mult", 0.0))
	_slow_time = float(params.get("slow_time", 0.0))
	_landing_target = Vector2(params.get("target_pos", start_pos + velocity * 0.8))
	_drop_radius = float(params.get("drop_radius", 44.0))
	_drop_duration = float(params.get("drop_duration", 3.0))
	_drop_tick = float(params.get("drop_tick", 0.5))
	_drop_tick_damage = float(params.get("drop_tick_damage", 0.0))
	_is_fire_arc = team == "player" and kind == "fire"
	_is_arc = team == "player" and (kind == "venom" or kind == "fire")
	_orbit = bool(params.get("orbit", false))
	if _orbit:
		_orbit_radius = float(params.get("orbit_radius", 70.0))
		_orbit_speed = float(params.get("orbit_speed", 2.2))
		_orbit_angle = float(params.get("orbit_angle", 0.0))
		_rehit_cd = float(params.get("rehit_cd", 0.5))
	_boomerang = bool(params.get("boomerang", false))
	if _boomerang:
		_boomerang_range = float(params.get("range", 320.0))
		_return_speed = float(params.get("return_speed", maxf(1.0, velocity.length() * 1.25)))
	if not _is_arc and not _orbit:
		rotation = velocity.angle()
	_build_visual()


func _build_visual() -> void:
	_frames = AnimatedSprite2D.new()
	var anims: Array = []
	match kind:
		"slash", "enemy_slash":
			_body_scale = 1.25
			anims = [{"name": "fly", "prefix": "fly_", "count": 2, "fps": 12.0, "loop": true}]
		"needle":
			_body_scale = 1.25
			anims = [{"name": "fly", "prefix": "fly_", "count": 2, "fps": 12.0, "loop": true}]
		"orb":
			_body_scale = 1.3
			anims = [{"name": "fly", "prefix": "fly_", "count": 2, "fps": 10.0, "loop": true}]
		"venom":
			_body_scale = 1.15
			anims = [{"name": "fly", "prefix": "fly_", "count": 2, "fps": 12.0, "loop": true}]
		"fire":
			_body_scale = 1.15
			anims = [{"name": "fly", "prefix": "fly_", "count": 2, "fps": 14.0, "loop": true}]
		"boomerang":
			_body_scale = 1.25
			anims = [{"name": "fly", "prefix": "fly_", "count": 2, "fps": 14.0, "loop": true}]
		"bamboo_sword":
			_body_scale = 1.2
			anims = [{"name": "fly", "prefix": "fly_", "count": 2, "fps": 10.0, "loop": true}]
	# optional soft glow behind the bright projectiles
	if kind == "orb" or kind == "venom" or kind == "fire" or kind == "bamboo_sword":
		var glow := Sprite2D.new()
		glow.texture = ArtRegistry.texture("vfx/glow", "res://assets/art/vfx/glow.png")
		match kind:
			"orb":
				glow.modulate = Color(0.55, 0.95, 0.85, 0.28)
			"venom":
				glow.modulate = Color(0.65, 0.9, 0.35, 0.24)
			"fire":
				glow.modulate = Color(1.0, 0.55, 0.25, 0.34)
			_:
				glow.modulate = Color(0.55, 0.95, 0.7, 0.24)
		glow.scale = Vector2(0.7, 0.7) * _extra_scale
		add_child(glow)
	_frames.sprite_frames = ArtRegistry.sprite_frames(str(GameData.PROJECTILE_DIRS.get(kind, "")), anims, str(GameData.PROJECTILE_ART_KEYS.get(kind, "")))
	_frames.scale = Vector2(_body_scale * _extra_scale, _body_scale * _extra_scale)
	_frames.modulate = _tint
	add_child(_frames)
	if _frames.sprite_frames.has_animation("fly"):
		_frames.play("fly")


func _process(delta: float) -> void:
	if not alive or game == null or game.state != game.State.RUNNING:
		return
	if _is_arc:
		_process_arc(delta)
		return
	if _orbit:
		_process_orbit(delta)
		return
	var prev_pos: Vector2 = global_position
	if _boomerang:
		_process_boomerang(delta)
	else:
		global_position += velocity * delta
	if spin != 0.0:
		_spin_acc += spin * delta
		if _boomerang:
			rotation = _spin_acc
		else:
			rotation = velocity.angle() + _spin_acc
	# 实体障碍会挡住飞行道具（敌方血刃同样被挡下）；命中可破坏物时削其耐久。
	if game.has_method("block_projectile_at") and game.block_projectile_at(prev_pos, global_position, hit_radius, damage if team == "player" else 0.0, team):
		if game.has_method("spawn_hit_fx"):
			game.spawn_hit_fx(global_position, false, "obstacle")
		_expire()
		return
	if team == "player":
		_collide_enemies()
	else:
		_collide_player()
	if not alive:
		return
	_remaining_life -= delta
	if _remaining_life <= 0.0:
		_expire()


func _process_arc(delta: float) -> void:
	_elapsed += delta
	var t: float = clampf(_elapsed / maxf(life, 0.01), 0.0, 1.0)
	global_position = _start_pos.lerp(_landing_target, t)
	global_position.y -= sin(t * PI) * 46.0
	rotation = _start_pos.direction_to(_landing_target).angle() if _start_pos.distance_to(_landing_target) > 1.0 else 0.0
	if t >= 1.0:
		if _is_fire_arc:
			if game.has_method("on_fire_land"):
				game.on_fire_land(global_position, _drop_radius, damage, _drop_duration, _drop_tick, _drop_tick_damage)
			elif game.has_method("spawn_poison_pool"):
				game.spawn_poison_pool(global_position, _drop_radius, _drop_duration, _drop_tick, _drop_tick_damage if _drop_tick_damage > 0.0 else damage, "fire")
			if game.has_method("spawn_hit_fx"):
				game.spawn_hit_fx(global_position + Vector2(0, 2), false, "fire")
		else:
			if game.has_method("spawn_poison_pool"):
				game.spawn_poison_pool(global_position, _drop_radius, _drop_duration, _drop_tick, damage)
			if game.has_method("spawn_hit_fx"):
				game.spawn_hit_fx(global_position + Vector2(0, 2), false, "venom_pop")
		_expire()


func _process_orbit(delta: float) -> void:
	_elapsed += delta
	_orbit_angle += _orbit_speed * delta
	var player = game.player
	if player != null:
		global_position = player.global_position + Vector2(0, -10) + Vector2.RIGHT.rotated(_orbit_angle) * _orbit_radius
	else:
		return
	rotation = _orbit_angle + PI * 0.5
	# 实体障碍内的环绕飞剑不透出伤害（视觉仍随侠客环绕）。
	if game.has_method("is_point_blocked") and game.is_point_blocked(global_position):
		_remaining_life -= delta
		if _remaining_life <= 0.0:
			_expire()
		return
	# Tick per-enemy re-hit cooldowns.
	for eid in _rehit_timers.keys():
		var left: float = float(_rehit_timers[eid]) - delta
		if left <= 0.0:
			_rehit_timers.erase(eid)
		else:
			_rehit_timers[eid] = left
	for enemy in game.get_enemies_near(global_position, hit_radius):
		if not is_instance_valid(enemy) or not enemy.alive:
			continue
		var eid: int = enemy.get_instance_id()
		if _rehit_timers.has(eid):
			continue
		var reach: float = hit_radius + float(enemy.radius) * float(enemy.body_scale)
		var d: Vector2 = enemy.center() - global_position
		if d.x * d.x + d.y * d.y > reach * reach:
			continue
		_rehit_timers[eid] = _rehit_cd
		var is_crit: bool = false
		if game.player != null and game.rng.randf() < game.player.crit_chance():
			is_crit = true
		enemy.take_damage(damage * (1.6 if is_crit else 1.0), is_crit)
		if game.has_method("spawn_hit_fx"):
			game.spawn_hit_fx(enemy.center() + Vector2(game.rng.randf_range(-4, 4), game.rng.randf_range(-6, 2)), is_crit, kind)
	_remaining_life -= delta
	if _remaining_life <= 0.0:
		_expire()


func _process_boomerang(delta: float) -> void:
	_elapsed += delta
	if _boomerang_out:
		_boomerang_travel += velocity.length() * delta
		if _boomerang_travel >= _boomerang_range:
			_boomerang_out = false
			_hit_ids.clear()
	else:
		var player = game.player
		if player == null or not player.alive:
			_expire()
			return
		var to_player: Vector2 = player.global_position + Vector2(0, -10) - global_position
		if to_player.length() <= 22.0:
			_expire()
			return
		velocity = to_player.normalized() * _return_speed
	global_position += velocity * delta


func _collide_enemies() -> void:
	for enemy in game.get_enemies_near(global_position, hit_radius):
		if not is_instance_valid(enemy) or not enemy.alive:
			continue
		var eid: int = enemy.get_instance_id()
		if _hit_ids.has(eid):
			continue
		var reach: float = hit_radius + float(enemy.radius) * float(enemy.body_scale)
		var d: Vector2 = enemy.center() - global_position
		if d.x * d.x + d.y * d.y > reach * reach:
			continue
		_hit_ids[eid] = true
		var is_crit: bool = false
		if game.player != null and game.rng.randf() < game.player.crit_chance():
			is_crit = true
		var amount: float = damage * (1.6 if is_crit else 1.0)
		enemy.take_damage(amount, is_crit)
		if game.has_method("spawn_hit_fx"):
			game.spawn_hit_fx(enemy.center() + Vector2(game.rng.randf_range(-4, 4), game.rng.randf_range(-6, 2)), is_crit, kind)
		if pierce <= 0:
			_expire()
			return
		pierce -= 1


func _collide_player() -> void:
	var player = game.player
	if player == null or not player.alive:
		return
	var target_pos: Vector2 = player.global_position + Vector2(0, -12)
	if global_position.distance_to(target_pos) <= hit_radius + 13.0:
		player.take_damage(damage, "enemy_shot")
		if _slow_mult > 0.0 and _slow_time > 0.0 and player.has_method("apply_slow"):
			player.apply_slow(_slow_mult, _slow_time)
		_expire()


func _expire() -> void:
	if not alive:
		return
	alive = false
	queue_free()
