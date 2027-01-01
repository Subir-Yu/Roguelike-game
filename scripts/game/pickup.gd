class_name Pickup
extends Node2D
## Experience orbs (blue steel / golden heaven), healing gourds and rare
## magnet talismans dropped by elites and bosses.

var game: Node = null
var pickup_type: String = "xp"
var value: float = 4.0
var rarity: String = "steel"
var alive: bool = true
var relic_id: String = ""

var velocity: Vector2 = Vector2.ZERO
var _age: float = 0.0
var _lifetime: float = 0.0
var _bob_phase: float = 0.0
var _magnetized: bool = false
var _sprite: AnimatedSprite2D
var _glow: Sprite2D
var _chest_root: Node2D = null
var _relic_root: Node2D = null
var _in_view: bool = true


func setup(game_ref: Node, type_id: String, start_pos: Vector2, params: Dictionary = {}) -> void:
	game = game_ref
	pickup_type = type_id
	position = start_pos
	rarity = str(params.get("rarity", "steel"))
	value = float(params.get("value", 4.0))
	relic_id = str(params.get("relic_id", ""))
	_lifetime = float(params.get("lifetime", 0.0))
	_bob_phase = game.rng.randf_range(0.0, TAU)
	var pop: float = float(params.get("pop", 34.0))
	if pop > 0.0:
		velocity = Vector2.RIGHT.rotated(game.rng.randf_range(0.0, TAU)) * game.rng.randf_range(pop * 0.4, pop)
	_build_visual()


func set_in_view(v: bool) -> void:
	if _in_view == v:
		return
	_in_view = v
	visible = v
	if _sprite != null:
		_sprite.speed_scale = 1.0 if v else 0.0


func _build_visual() -> void:
	_glow = Sprite2D.new()
	_glow.texture = ArtRegistry.texture("vfx/glow", "res://assets/art/vfx/glow.png")
	if pickup_type == "chest":
		_build_chest_visual()
		return
	if pickup_type == "relic":
		_build_relic_visual()
		return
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


## 天工匣：无专属美术，用程序绘制的金漆木匣（红绸 + 金锁 + 铜角）。
func _build_chest_visual() -> void:
	_glow.modulate = Color(1.0, 0.78, 0.35, 0.78)
	_glow.scale = Vector2(0.86, 0.86)
	_glow.position = Vector2(0, -12)
	add_child(_glow)
	_chest_root = Node2D.new()
	_chest_root.position = Vector2(0, -12)
	add_child(_chest_root)
	var shadow := Polygon2D.new()
	shadow.polygon = PackedVector2Array([Vector2(-20, 15), Vector2(20, 15), Vector2(15, 20), Vector2(-15, 20)])
	shadow.color = Color(0, 0, 0, 0.42)
	_chest_root.add_child(shadow)
	var body := Polygon2D.new()
	body.polygon = PackedVector2Array([Vector2(-18, -3), Vector2(18, -3), Vector2(18, 15), Vector2(-18, 15)])
	body.color = Color("#b8793a")
	_chest_root.add_child(body)
	var lid := Polygon2D.new()
	lid.polygon = PackedVector2Array([Vector2(-19, -4), Vector2(-14, -14), Vector2(14, -14), Vector2(19, -4)])
	lid.color = Color("#e0a94e")
	_chest_root.add_child(lid)
	var trim := Polygon2D.new()
	trim.polygon = PackedVector2Array([Vector2(-18, 4), Vector2(18, 4), Vector2(18, 7), Vector2(-18, 7)])
	trim.color = Color("#7a3a1c")
	_chest_root.add_child(trim)
	var lock := Polygon2D.new()
	lock.polygon = PackedVector2Array([Vector2(-4, 1), Vector2(4, 1), Vector2(4, 10), Vector2(-4, 10)])
	lock.color = Color("#ffe08a")
	_chest_root.add_child(lock)
	var gem := Polygon2D.new()
	gem.polygon = PackedVector2Array([Vector2(0, -12), Vector2(5, -7), Vector2(0, -2), Vector2(-5, -7)])
	gem.color = Color("#9fe4ff")
	_chest_root.add_child(gem)


## 招募令：击碎古石碑后掉落的金边令牌，绘有「令」字。
func _build_relic_visual() -> void:
	var cfg: Dictionary = GameData.relic_cfg(relic_id)
	var col: Color = cfg.get("color", Color("#ffd98f"))
	_glow.modulate = Color(col.r, col.g, col.b, 0.85)
	_glow.scale = Vector2(0.9, 0.9)
	_glow.position = Vector2(0, -12)
	add_child(_glow)
	_relic_root = Node2D.new()
	_relic_root.position = Vector2(0, -12)
	add_child(_relic_root)
	var shadow := Polygon2D.new()
	shadow.polygon = PackedVector2Array([Vector2(-15, 15), Vector2(15, 15), Vector2(11, 19), Vector2(-11, 19)])
	shadow.color = Color(0, 0, 0, 0.4)
	_relic_root.add_child(shadow)
	var rim := Polygon2D.new()
	rim.polygon = PackedVector2Array([Vector2(0, -21), Vector2(16, -8), Vector2(12, 13), Vector2(-12, 13), Vector2(-16, -8)])
	rim.color = Color("#1c1610")
	_relic_root.add_child(rim)
	var face := Polygon2D.new()
	face.polygon = PackedVector2Array([Vector2(0, -17), Vector2(12, -7), Vector2(9, 10), Vector2(-9, 10), Vector2(-12, -7)])
	face.color = col.darkened(0.18)
	_relic_root.add_child(face)
	var glyph_label := Label.new()
	glyph_label.text = str(cfg.get("glyph", "令"))
	glyph_label.add_theme_font_size_override("font_size", 20)
	glyph_label.add_theme_color_override("font_color", Color("#1a1208"))
	glyph_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	glyph_label.position = Vector2(-10, -13)
	glyph_label.size = Vector2(20, 22)
	_relic_root.add_child(glyph_label)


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
	var is_chest: bool = pickup_type == "chest"
	var is_relic: bool = pickup_type == "relic"

	if is_relic:
		# 招募令：靠近后缓缓吸来；久置战场会自动归主，避免漏拿。
		if not _magnetized and (dist <= player.pickup_radius() * 0.85 or _age >= 14.0):
			_magnetized = true
		if _magnetized:
			if dist <= 26.0:
				_collect()
				return
			var relic_desired: Vector2 = to_player / maxf(dist, 0.001) * (300.0 + float(player.level) * 5.0)
			velocity = velocity.move_toward(relic_desired, 1100.0 * delta)
	elif is_chest:
		# 天工匣：靠近后缓缓吸来；久置战场会自动归主，避免漏拿。
		if not _magnetized and (dist <= player.pickup_radius() * 0.85 or _age >= 14.0):
			_magnetized = true
		if _magnetized:
			if dist <= 24.0:
				_collect()
				return
			var chest_desired: Vector2 = to_player / maxf(dist, 0.001) * (300.0 + float(player.level) * 5.0)
			velocity = velocity.move_toward(chest_desired, 1100.0 * delta)
	elif is_heal:
		# 血瓶进入拾取范围后自动吸来；满血时也会被喝掉，不再堆在地图上。
		if not _magnetized and dist <= player.pickup_radius() * 0.85:
			_magnetized = true
		if _magnetized:
			if dist <= 22.0:
				_collect()
				return
			var heal_desired: Vector2 = to_player / maxf(dist, 0.001) * (360.0 + float(player.level) * 6.0)
			velocity = velocity.move_toward(heal_desired, 1400.0 * delta)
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
	if _in_view:
		if _sprite != null:
			_sprite.position.y = (-11.0 if (is_heal or is_magnet) else 0.0) + sin(_age * 3.2 + _bob_phase) * 1.6
		if _chest_root != null:
			_chest_root.position.y = -12.0 + sin(_age * 3.0 + _bob_phase) * 2.0
		if _relic_root != null:
			_relic_root.position.y = -12.0 + sin(_age * 3.0 + _bob_phase) * 2.0


func _collect() -> void:
	if not alive:
		return
	alive = false
	if game != null and game.has_method("collect_pickup"):
		game.collect_pickup(self)
	queue_free()
