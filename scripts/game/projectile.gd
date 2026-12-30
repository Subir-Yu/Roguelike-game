class_name Projectile
extends Node2D
## Player blades / needles / orbiting moon qi and enemy blood crescents.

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
var _drop_radius: float = 44.0
var _drop_duration: float = 3.0
var _drop_tick: float = 0.5
var _frames: AnimatedSprite2D
var _body_scale: float = 1.0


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
	_landing_target = Vector2(params.get("target_pos", start_pos + velocity * 0.8))
	_drop_radius = float(params.get("drop_radius", 44.0))
	_drop_duration = float(params.get("drop_duration", 3.0))
	_drop_tick = float(params.get("drop_tick", 0.5))
	_is_arc = team == "player" and kind == "venom"
	if not _is_arc:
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
	# optional soft glow behind the bright projectiles
	if kind == "orb" or kind == "venom":
		var glow := Sprite2D.new()
		glow.texture = ArtRegistry.texture("vfx/glow", "res://assets/art/vfx/glow.png")
		glow.modulate = Color(0.55, 0.95, 0.85, 0.28) if kind == "orb" else Color(0.65, 0.9, 0.35, 0.24)
		glow.scale = Vector2(0.7, 0.7)
		add_child(glow)
	_frames.sprite_frames = ArtRegistry.sprite_frames(str(GameData.PROJECTILE_DIRS.get(kind, "")), anims, str(GameData.PROJECTILE_ART_KEYS.get(kind, "")))
	_frames.scale = Vector2(_body_scale, _body_scale)
	add_child(_frames)
	if _frames.sprite_frames.has_animation("fly"):
		_frames.play("fly")


func _process(delta: float) -> void:
	if not alive or game == null or game.state != game.State.RUNNING:
		return
	if _is_arc:
		_process_arc(delta)
		return
	global_position += velocity * delta
	if spin != 0.0:
		_spin_acc += spin * delta
		rotation = velocity.angle() + _spin_acc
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
		if game.has_method("spawn_poison_pool"):
			game.spawn_poison_pool(global_position, _drop_radius, _drop_duration, _drop_tick, damage)
		if game.has_method("spawn_hit_fx"):
			game.spawn_hit_fx(global_position + Vector2(0, 2), false, "venom_pop")
		_expire()


func _collide_enemies() -> void:
	for enemy in game.get_active_enemies():
		if not is_instance_valid(enemy) or not enemy.alive:
			continue
		var eid: int = enemy.get_instance_id()
		if _hit_ids.has(eid):
			continue
		var reach: float = hit_radius + float(enemy.radius) * float(enemy.body_scale)
		if global_position.distance_to(enemy.center()) > reach:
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
		player.take_damage(damage)
		_expire()


func _expire() -> void:
	if not alive:
		return
	alive = false
	queue_free()
