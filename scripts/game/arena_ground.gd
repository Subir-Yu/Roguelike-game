class_name ArenaGround
extends Node2D
## Endless moonlit flagstone floor drawn from 3 tile variants, plus
## deterministic per-chunk bamboo clumps and burning stone lanterns.

const TILE := 64.0
const CHUNK_TILES := 6
const CHUNK_SIZE := TILE * float(CHUNK_TILES)  # 384 world px

var game: Node = null
var _tiles: Array = []
var _last_center: Vector2 = Vector2(1e12, 1e12)
var _chunks: Dictionary = {}
var _bamboo_frames: SpriteFrames
var _lantern_frames: SpriteFrames


func setup(game_ref: Node) -> void:
	game = game_ref
	z_index = -100
	for i in range(3):
		var path := "res://assets/art/environment/moon_ground/frames/tile_%d.png" % i
		var override_path := "res://assets/art/ai_generated/environment/moon_ground/tile_%d.png" % i
		var tex = load(override_path) if ResourceLoader.exists(override_path) else load(path)
		if tex is Texture2D:
			_tiles.append(tex)
	_bamboo_frames = ArtRegistry.sprite_frames(
		"res://assets/art/environment/bamboo/frames",
		[{"name": "sway", "files": ["sway_0", "sway_1"], "fps": 2.0, "loop": true}],
		"environment/bamboo"
	)
	_lantern_frames = ArtRegistry.sprite_frames(
		"res://assets/art/environment/stone_lantern/frames",
		[{"name": "burn", "files": ["burn_0", "burn_1", "burn_2"], "fps": 5.0, "loop": true}],
		"environment/stone_lantern"
	)


func _process(_delta: float) -> void:
	if game == null or game.player == null:
		return
	var center: Vector2 = game.player.global_position
	if center.distance_squared_to(_last_center) > 144.0:
		_last_center = center
		queue_redraw()
		_update_chunks(center)


func _draw() -> void:
	if _tiles.is_empty():
		return
	# ~10x6 tiles at camera zoom 2 + generous margin
	var center: Vector2 = _last_center if _last_center.x < 1e11 else Vector2.ZERO
	var half := Vector2(330.0, 200.0)
	var tx0: int = int(floor((center.x - half.x) / TILE)) - 1
	var tx1: int = int(ceil((center.x + half.x) / TILE)) + 1
	var ty0: int = int(floor((center.y - half.y) / TILE)) - 1
	var ty1: int = int(ceil((center.y + half.y) / TILE)) + 1
	for ty in range(ty0, ty1 + 1):
		for tx in range(tx0, tx1 + 1):
			var h: int = absi((tx * 73856093) ^ (ty * 19349663) ^ ((tx * ty) * 83492791))
			var idx: int = h % 7
			if idx >= 3:
				idx = 0
			var tex: Texture2D = _tiles[idx]
			draw_texture_rect(tex, Rect2(Vector2(tx * TILE, ty * TILE), Vector2(TILE, TILE)), false)


func _update_chunks(center: Vector2) -> void:
	var ccx: int = int(floor(center.x / CHUNK_SIZE))
	var ccy: int = int(floor(center.y / CHUNK_SIZE))
	var wanted: Dictionary = {}
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var key := Vector2i(ccx + dx, ccy + dy)
			wanted[key] = true
			if not _chunks.has(key):
				_build_chunk(key)
	# drop far chunks
	for key in _chunks.keys():
		var k: Vector2i = key
		if absi(k.x - ccx) > 3 or absi(k.y - ccy) > 3:
			var node: Node = _chunks[key]["node"]
			if is_instance_valid(node):
				node.queue_free()
			_chunks.erase(key)


func _build_chunk(key: Vector2i) -> void:
	var holder := Node2D.new()
	holder.name = "Chunk_%d_%d" % [key.x, key.y]
	add_child(holder)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("moonlit_chunk_%d_%d" % [key.x, key.y])
	var origin := Vector2(key.x * CHUNK_SIZE, key.y * CHUNK_SIZE)

	# bamboo clumps (1-3 per chunk)
	var bamboo_count: int = rng.randi_range(1, 3)
	for i in range(bamboo_count):
		var pos: Vector2 = origin + Vector2(rng.randf_range(26.0, CHUNK_SIZE - 26.0), rng.randf_range(30.0, CHUNK_SIZE - 16.0))
		if _too_close_to_start(pos):
			continue
		_add_decor(holder, _bamboo_frames, "sway", pos, rng.randf_range(0.9, 1.25), rng)
	# occasional lantern; the starting clearing always gets one near the spawn
	var lantern_pos: Vector2 = origin + Vector2(rng.randf_range(40.0, CHUNK_SIZE - 40.0), rng.randf_range(45.0, CHUNK_SIZE - 30.0))
	if key == Vector2i.ZERO:
		lantern_pos = Vector2(96.0, 42.0)
		_add_decor(holder, _lantern_frames, "burn", lantern_pos, 1.0, rng)
	elif rng.randf() < 0.72 and not _too_close_to_start(lantern_pos):
		_add_decor(holder, _lantern_frames, "burn", lantern_pos, rng.randf_range(0.92, 1.1), rng)
	_chunks[key] = {"node": holder}


func _too_close_to_start(pos: Vector2) -> bool:
	return pos.length() < 150.0


func _add_decor(holder: Node2D, frames: SpriteFrames, anim: String, pos: Vector2, sc: float, rng: RandomNumberGenerator) -> void:
	if frames == null or not frames.has_animation(anim) or frames.get_frame_count(anim) == 0:
		return
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.animation = anim
	sprite.scale = Vector2(sc, sc)
	var tex: Texture2D = frames.get_frame_texture(anim, 0)
	sprite.offset = Vector2(0, -tex.get_height() / 2.0)
	sprite.position = pos
	sprite.speed_scale = rng.randf_range(0.75, 1.25)
	holder.add_child(sprite)
	sprite.play(anim)
	sprite.frame = rng.randi_range(0, maxi(0, frames.get_frame_count(anim) - 1))
	sprite.frame_progress = rng.randf()
