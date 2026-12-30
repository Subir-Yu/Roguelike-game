class_name Pickup
extends Node2D
## Experience orbs (blue steel / golden heaven), healing gourds and rare
## magnet talismans dropped by elites and bosses.

var game: Node = null
var pickup_type: String = "xp"
var value: float = 4.0
var rarity: String = "steel"
var alive: bool = true

var velocity: Vector2 = Vector2.ZERO
var _age: float = 0.0
var _lifetime: float = 0.0
var _bob_phase: float = 0.0
var _magnetized: bool = false
var _sprite: AnimatedSprite2D
var _glow: Sprite2D


func setup(game_ref: Node, type_id: String, start_pos: Vector2, params: Dictionary = {}) -> void:
	game = game_ref
	pickup_type = type_id
	position = start_pos
	rarity = str(params.get("rarity", "steel"))
	value = float(params.get("value", 4.0))
	_lifetime = float(params.get("lifetime", 0.0))
	_bob_phase = game.rng.randf_range(0.0, TAU)
	var pop: float = float(params.get("pop", 34.0))
	if pop > 0.0:
		velocity = Vector2.RIGHT.rotated(game.rng.randf_range(0.0, TAU)) * game.rng.randf_range(pop * 0.4, pop)
	_build_visual()


func _build_visual() -> void:
	_glow = Sprite2D.new()
	_glow.texture = ArtRegistry.texture("vfx/glow", "res://assets/art/vfx/glow.png")
	var glow_color := Color(0.45, 0.72, 1.0, 0.5)
	var anims: Array = []
	var base_dir := "res://assets/art/pickups/qi_orb/steel"
	var art_key := "pickups/qi_orb/steel"
	var body_scale := 1.45
	if pickup_type == "heal":
		base_dir = "res://assets/art/pickups/gourd/frames"
		art_key = "pickups/gourd"
		anims = [{"name": "bob", "files": ["bob_0", "bob_1"], "fps": 4.0, "loop": true}]
		body_scale = 1.15
		glow_color = Color(0.45, 1.0, 0.6, 0.45)
	elif pickup_type == "magnet":
		base_dir = "res://assets/art/pickups/magnet/frames"
		art_key = "pickups/magnet"
		anims = [{"name": "bob", "files": ["magnet_0", "magnet_1"], "fps": 4.5, "loop": true}]
		body_scale = 1.2
		glow_color = Color(0.55, 0.95, 1.0, 0.72)
	elif rarity == "heaven":
		base_dir = "res://assets/art/pickups/qi_orb/heaven"
		art_key = "pickups/qi_orb/heaven"
		anims = [{"name": "bob", "files": ["orb_0", "orb_1", "orb_2"], "fps": 7.0, "loop": true}]
		body_scale = 1.85
		glow_color = Color(1.0, 0.78, 0.35, 0.65)
	else:
		anims = [{"name": "bob", "files": ["orb_0", "orb_1", "orb_2"], "fps": 6.0, "loop": true}]
	_glow.modulate = glow_color
	_glow.scale = Vector2(0.48, 0.48) * body_scale
	_glow.position = Vector2(0, -6 if pickup_type == "heal" else (-4 if pickup_type == "magnet" else -2))
	add_child(_glow)

	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = ArtRegistry.sprite_frames(base_dir, anims, art_key)
	_sprite.scale = Vector2(body_scale, body_scale)
	add_child(_sprite)
	if pickup_type == "heal" or pickup_type == "magnet":
		_sprite.position = Vector2(0, -11)
	_sprite.play("bob")


func _process(delta: float) -> void:
	if not alive or game == null or game.state != game.State.RUNNING:
		return
	_age += delta
	if _lifetime > 0.0 and _age >= _lifetime:
		alive = false
		queue_free()
		return
	var player = game.player
	if player == null or not player.alive:
		return
	var target_pos: Vector2 = player.global_position + Vector2(0, -10)
	var to_player: Vector2 = target_pos - global_position
	var dist: float = to_player.length()
	var is_heal: bool = pickup_type == "heal"
	var is_magnet: bool = pickup_type == "magnet"

	if is_heal:
		# Healing gourds are only consumed when the swordsman is hurt.
		if player.hp < player.max_hp() - 0.5:
			if dist <= 22.0:
				_collect()
				return
	elif is_magnet:
		if not _magnetized and (dist <= player.pickup_radius() * 1.25 or _age >= 10.0):
			_magnetized = true
		if not _magnetized and dist <= 22.0:
			_collect()
			return
		if _magnetized:
			if dist <= 20.0:
				_collect()
				return
			var magnet_desired: Vector2 = to_player / maxf(dist, 0.001) * (470.0 + float(player.level) * 8.0)
			velocity = velocity.move_toward(magnet_desired, 1600.0 * delta)
	else:
		if not _magnetized and dist <= player.pickup_radius():
			_magnetized = true
		# 散落在战场上的灵蕴过一会儿会自行归主，避免风筝太远导致经验全丢在身后。
		if not _magnetized and _age >= 9.0:
			_magnetized = true
		if _magnetized:
			if dist <= 20.0:
				_collect()
				return
			var desired: Vector2 = to_player / maxf(dist, 0.001) * (420.0 + float(player.level) * 8.0)
			velocity = velocity.move_toward(desired, 1500.0 * delta)

	global_position += velocity * delta
	velocity = velocity.move_toward(Vector2.ZERO, 220.0 * delta)
	if _sprite != null:
		_sprite.position.y = (-11.0 if (is_heal or is_magnet) else 0.0) + sin(_age * 3.2 + _bob_phase) * 1.6


func _collect() -> void:
	if not alive:
		return
	alive = false
	if game != null and game.has_method("collect_pickup"):
		game.collect_pickup(self)
	queue_free()
