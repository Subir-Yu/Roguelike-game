class_name ArenaGround
extends Node2D
## Endless moonlit flagstone floor drawn from 3 tile variants, plus
## deterministic per-chunk bamboo clumps and burning stone lanterns.
## Over the floor we paint a moonlit bamboo-forest scene: a winding dirt
## road, a dark river crossed by a wooden bridge, and small warm-lit huts.

const TILE := 64.0
const CHUNK_TILES := 6
const CHUNK_SIZE := TILE * float(CHUNK_TILES)  # 384 world px
const TITLE_FONT = preload("res://assets/fonts/MaShanZheng-Regular.ttf")

var game: Node = null
var theme_id: String = "bamboo"
var _tiles: Array = []
var _last_center: Vector2 = Vector2(1e12, 1e12)
var _chunks: Dictionary = {}
var _bamboo_frames: SpriteFrames
var _lantern_frames: SpriteFrames
var _time: float = 0.0
var _shimmer_accum: float = 0.0


func setup(game_ref: Node) -> void:
	game = game_ref
	theme_id = str(game_ref.stage_theme) if game_ref != null and "stage_theme" in game_ref else "bamboo"
	z_index = -100
	for i in range(3 if theme_id == "bamboo" else 0):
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


func _process(delta: float) -> void:
	_time += delta
	_shimmer_accum += delta
	if game == null or game.player == null:
		return
	var center: Vector2 = game.player.global_position
	var moved: bool = center.distance_squared_to(_last_center) > 144.0
	if moved:
		_last_center = center
		_update_chunks(center)
	if moved or _shimmer_accum >= 0.22:
		_shimmer_accum = 0.0
		queue_redraw()


func _draw() -> void:
	if theme_id == "foundry":
		var fcenter: Vector2 = _last_center if _last_center.x < 1e11 else Vector2.ZERO
		_draw_foundry(fcenter)
		return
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
	_draw_grass(center)
	_draw_river(center)
	_draw_path(center)
	_draw_bridge(center)
	_draw_huts(center)


## 赤炉机坊：冷铁钢板地面、橙色热流管线、霓虹灯带与淡墨工业标记（武侠 × 未来工厂）。
func _draw_foundry(center: Vector2) -> void:
	var half := Vector2(350.0, 220.0)
	draw_rect(Rect2(center.x - half.x - 80.0, center.y - half.y - 80.0, half.x * 2.0 + 160.0, half.y * 2.0 + 160.0), Color("#0a0f16"))
	var cell := 64.0
	var x0: int = int(floor((center.x - half.x) / cell)) - 1
	var x1: int = int(ceil((center.x + half.x) / cell)) + 1
	var y0: int = int(floor((center.y - half.y) / cell)) - 1
	var y1: int = int(ceil((center.y + half.y) / cell)) + 1
	for gy in range(y0, y1 + 1):
		for gx in range(x0, x1 + 1):
			var h: int = absi((gx * 73856093) ^ (gy * 19349663) ^ ((gx * gy) * 83492791))
			var rect := Rect2(Vector2(gx * cell, gy * cell), Vector2(cell, cell))
			var col: Color = Color("#111924") if h % 2 == 0 else Color("#0e141d")
			if h % 7 == 0:
				col = Color("#131d2a")
			draw_rect(rect, col)
			# 钢板拼缝
			draw_line(rect.position, rect.position + Vector2(cell, 0.0), Color("#1c2a3a"), 1.4)
			draw_line(rect.position, rect.position + Vector2(0.0, cell), Color("#1c2a3a"), 1.4)
			# 铆钉
			draw_circle(rect.position + Vector2(7.0, 7.0), 1.5, Color("#2a3a4c"))
			draw_circle(rect.position + Vector2(cell - 7.0, 7.0), 1.5, Color("#2a3a4c"))
			draw_circle(rect.position + Vector2(7.0, cell - 7.0), 1.5, Color("#2a3a4c"))
			draw_circle(rect.position + Vector2(cell - 7.0, cell - 7.0), 1.5, Color("#2a3a4c"))
			# 警示斜纹
			if h % 11 == 3:
				for i in range(4):
					draw_line(rect.position + Vector2(8.0 + float(i) * 14.0, cell - 8.0), rect.position + Vector2(20.0 + float(i) * 14.0, 8.0), Color(0.95, 0.62, 0.2, 0.22), 3.0)
			# 格栅
			if h % 13 == 5:
				for i in range(4):
					draw_line(rect.position + Vector2(14.0 + float(i) * 12.0, 18.0), rect.position + Vector2(14.0 + float(i) * 12.0, cell - 16.0), Color("#22354a"), 2.4)
	# 橙色热流管线（世界坐标锚定，随镜头滚动）
	var pulse: float = 0.5 + 0.3 * sin(_time * 2.2)
	var pipe_y: float = (floor((center.y - half.y - 60.0) / 768.0) + 0.0) * 768.0 + 384.0
	while pipe_y <= center.y + half.y + 80.0:
		draw_line(Vector2(center.x - 460.0, pipe_y), Vector2(center.x + 460.0, pipe_y), Color("#1b2a3a"), 10.0)
		draw_line(Vector2(center.x - 460.0, pipe_y), Vector2(center.x + 460.0, pipe_y), Color(1.0, 0.62, 0.25, 0.20 + 0.16 * pulse), 2.6)
		pipe_y += 768.0
	# 霓虹灯带
	var neon_y: float = floor((center.y - half.y - 40.0) / 384.0) * 384.0 + 192.0
	while neon_y <= center.y + half.y + 60.0:
		draw_line(Vector2(center.x - 430.0, neon_y), Vector2(center.x + 430.0, neon_y), Color(0.3, 0.85, 1.0, 0.07), 7.0)
		draw_line(Vector2(center.x - 430.0, neon_y), Vector2(center.x + 430.0, neon_y), Color(0.55, 0.95, 1.0, 0.28 + 0.08 * sin(_time * 1.7)), 1.4)
		neon_y += 384.0
	# 淡墨大字：赤炉
	var mark_x: float = floor((center.x - half.x) / 640.0) * 640.0 + 320.0
	while mark_x <= center.x + half.x + 40.0:
		var mark_y: float = floor((center.y - half.y) / 480.0) * 480.0 + 220.0
		while mark_y <= center.y + half.y + 60.0:
			draw_string(TITLE_FONT, Vector2(mark_x - 36.0, mark_y), "赤炉", HORIZONTAL_ALIGNMENT_LEFT, -1, 72, Color(0.55, 0.72, 0.9, 0.055))
			draw_string(TITLE_FONT, Vector2(mark_x + 190.0, mark_y + 250.0), "机关", HORIZONTAL_ALIGNMENT_LEFT, -1, 48, Color(0.55, 0.72, 0.9, 0.045))
			mark_y += 480.0
		mark_x += 640.0


# ---------------------------------------------------------------- landmarks
func _path_y(x: float) -> float:
	return sin(x / 260.0) * 90.0 + sin(x / 90.0 + 1.3) * 20.0


func _river_x(y: float) -> float:
	return 430.0 + sin(y / 220.0) * 70.0 + sin(y / 85.0 + 0.7) * 16.0


func _draw_grass(center: Vector2) -> void:
	var half := Vector2(340.0, 210.0)
	var cell := 48.0
	var gx0: int = int(floor((center.x - half.x) / cell))
	var gx1: int = int(ceil((center.x + half.x) / cell))
	var gy0: int = int(floor((center.y - half.y) / cell))
	var gy1: int = int(ceil((center.y + half.y) / cell))
	for gy in range(gy0, gy1 + 1):
		for gx in range(gx0, gx1 + 1):
			var h: int = absi((gx * 92837111) ^ (gy * 689287499) ^ ((gx * gy) * 283923481))
			if h % 100 >= 38:
				continue
			var bx: float = float(gx) * cell + float(h % 37)
			var by: float = float(gy) * cell + float((h / 37) % 41)
			var sway: float = sin(_time * 1.1 + float(gx) * 0.7 + float(gy)) * 1.4
			for i in range(3):
				var off: float = float(i - 1) * 3.2
				var tip := Vector2(bx + off + sway + float(i) * 0.6, by - 7.0 - float((h / (i + 2)) % 5))
				draw_line(Vector2(bx + off, by), tip, Color(0.16, 0.30, 0.21, 0.85), 1.6)


func _band_polygon_x(x0: float, x1: float, half_w: float, step: float = 22.0) -> PackedVector2Array:
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	var x: float = x0
	while x <= x1 + 0.01:
		var cy: float = _path_y(x)
		top.append(Vector2(x, cy - half_w))
		bottom.append(Vector2(x, cy + half_w))
		x += step
	var poly := PackedVector2Array()
	poly.append_array(top)
	bottom.reverse()
	poly.append_array(bottom)
	return poly


func _band_polygon_y(y0: float, y1: float, half_w: float, step: float = 22.0) -> PackedVector2Array:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var y: float = y0
	while y <= y1 + 0.01:
		var cx: float = _river_x(y)
		left.append(Vector2(cx - half_w, y))
		right.append(Vector2(cx + half_w, y))
		y += step
	var poly := PackedVector2Array()
	poly.append_array(left)
	right.reverse()
	poly.append_array(right)
	return poly


func _draw_river(center: Vector2) -> void:
	var y0: float = center.y - 300.0
	var y1: float = center.y + 300.0
	# 河岸与河面
	draw_colored_polygon(_band_polygon_y(y0, y1, 76.0), Color("#252b22"))
	draw_colored_polygon(_band_polygon_y(y0, y1, 62.0), Color("#102a38"))
	draw_colored_polygon(_band_polygon_y(y0, y1, 48.0), Color("#173c4e"))
	# 岸边碎石与水草
	var y: float = floor(y0 / 30.0) * 30.0
	while y <= y1:
		var cx: float = _river_x(y)
		var h: int = absi((int(y) * 73856093) ^ 0x51ed270)
		if h % 3 == 0:
			draw_circle(Vector2(cx - 68.0 + float(h % 9), y + float(h % 7)), 2.2, Color("#46524a"))
			draw_circle(Vector2(cx + 68.0 - float(h % 11), y + 6.0), 1.8, Color("#3d4942"))
		if h % 4 == 0:
			var rx: float = cx - 60.0
			draw_line(Vector2(rx, y), Vector2(rx - 2.0, y - 10.0), Color(0.22, 0.38, 0.28, 0.9), 1.6)
			draw_line(Vector2(rx + 2.0, y), Vector2(rx + 4.0, y - 8.0), Color(0.22, 0.38, 0.28, 0.9), 1.6)
		# 流动的水纹
		if h % 2 == 0:
			var side: float = 1.0 if (h % 4 == 0) else -1.0
			var wx: float = cx + side * (12.0 + float(h % 17))
			var wob: float = sin(y * 0.06 + _time * 1.4 + float(h % 5)) * 3.0
			draw_line(Vector2(wx - 12.0 + wob, y), Vector2(wx + 12.0 + wob, y), Color(0.55, 0.78, 0.88, 0.28), 2.0)
		if h % 5 == 0:
			var mx: float = cx + float((h % 31) - 15)
			draw_circle(Vector2(mx, y + 4.0), 1.5, Color(0.75, 0.9, 0.95, 0.35))
		y += 30.0


func _draw_path(center: Vector2) -> void:
	var x0: float = center.x - 400.0
	var x1: float = center.x + 400.0
	draw_colored_polygon(_band_polygon_x(x0, x1, 40.0), Color("#3b2f23"))
	draw_colored_polygon(_band_polygon_x(x0, x1, 32.0), Color("#584533"))
	draw_colored_polygon(_band_polygon_x(x0, x1, 15.0), Color("#6b5540"))
	# 车辙与石子
	var left_pts := PackedVector2Array()
	var right_pts := PackedVector2Array()
	var x: float = x0
	while x <= x1:
		var cy: float = _path_y(x)
		left_pts.append(Vector2(x, cy - 20.0))
		right_pts.append(Vector2(x, cy + 20.0))
		x += 24.0
	draw_polyline(left_pts, Color(0.22, 0.16, 0.11, 0.85), 2.6)
	draw_polyline(right_pts, Color(0.22, 0.16, 0.11, 0.85), 2.6)
	var sx: float = floor(x0 / 36.0) * 36.0
	while sx <= x1:
		var h: int = absi(int(sx) * 374761393) ^ 0x2545f491
		if h % 3 == 0:
			var py: float = _path_y(sx) + float((h % 41) - 20)
			draw_circle(Vector2(sx + float(h % 17), py), 2.0 + float(h % 2), Color("#7c6951"))
		sx += 36.0


func _bridge_crossing() -> Dictionary:
	var prev_x: float = 300.0
	var prev_d: float = prev_x - _river_x(_path_y(prev_x))
	var x: float = 304.0
	while x <= 620.0:
		var d: float = x - _river_x(_path_y(x))
		if prev_d == 0.0 or (prev_d < 0.0) != (d < 0.0):
			var t: float = absf(prev_d) / maxf(0.001, absf(prev_d) + absf(d))
			var cx: float = lerpf(prev_x, x, t)
			var cy: float = _path_y(cx)
			var slope: float = (_path_y(cx + 4.0) - _path_y(cx - 4.0)) / 8.0
			var tangent: Vector2 = Vector2(1.0, slope).normalized()
			return {"pos": Vector2(cx, cy), "tangent": tangent}
		prev_x = x
		prev_d = d
		x += 4.0
	return {}


func _draw_bridge(center: Vector2) -> void:
	var crossing: Dictionary = _bridge_crossing()
	if crossing.is_empty():
		return
	var cp: Vector2 = crossing["pos"]
	if absf(cp.x - center.x) > 460.0 or absf(cp.y - center.y) > 300.0:
		return
	var tangent: Vector2 = crossing["tangent"]
	var normal: Vector2 = Vector2(-tangent.y, tangent.x)
	var half_len: float = 86.0
	var half_w: float = 36.0
	var a: Vector2 = cp - tangent * half_len - normal * half_w
	var b: Vector2 = cp + tangent * half_len - normal * half_w
	var c: Vector2 = cp + tangent * half_len + normal * half_w
	var d: Vector2 = cp - tangent * half_len + normal * half_w
	# 桥影、桥面与护栏
	draw_colored_polygon(PackedVector2Array([a + Vector2(0, 5), b + Vector2(0, 5), c + Vector2(0, 5), d + Vector2(0, 5)]), Color(0, 0, 0, 0.35))
	draw_colored_polygon(PackedVector2Array([a, b, c, d]), Color("#5b3e29"))
	draw_polyline(PackedVector2Array([a, b, c, d, a]), Color("#9b7a52"), 2.2)
	# 木板缝
	var i: int = -6
	while i <= 6:
		var p0: Vector2 = cp + tangent * (float(i) * 12.0) - normal * half_w
		var p1: Vector2 = cp + tangent * (float(i) * 12.0) + normal * half_w
		draw_line(p0, p1, Color("#3f2b1c"), 1.6)
		i += 1
	# 两侧木栏
	draw_line(cp - tangent * half_len - normal * (half_w - 5.0), cp + tangent * half_len - normal * (half_w - 5.0), Color("#8d6a44"), 3.0)
	draw_line(cp - tangent * half_len + normal * (half_w - 5.0), cp + tangent * half_len + normal * (half_w - 5.0), Color("#8d6a44"), 3.0)
	var post: int = -3
	while post <= 3:
		var base: Vector2 = cp + tangent * (float(post) * 26.0)
		draw_line(base - normal * (half_w - 5.0) - Vector2(0, 8.0), base - normal * (half_w - 5.0) + Vector2(0, 6.0), Color("#a17d52"), 3.0)
		draw_line(base + normal * (half_w - 5.0) - Vector2(0, 8.0), base + normal * (half_w - 5.0) + Vector2(0, 6.0), Color("#a17d52"), 3.0)
		post += 1


func _hut_pos(key: Vector2i) -> Vector2:
	if key == Vector2i.ZERO:
		return Vector2(190.0, -118.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("moonlit_hut_%d_%d" % [key.x, key.y])
	if rng.randf() > 0.42:
		return Vector2(1e12, 1e12)
	var origin := Vector2(key.x * CHUNK_SIZE, key.y * CHUNK_SIZE)
	var pos: Vector2 = origin + Vector2(rng.randf_range(64.0, CHUNK_SIZE - 64.0), rng.randf_range(80.0, CHUNK_SIZE - 52.0))
	if pos.length() < 200.0:
		return Vector2(1e12, 1e12)
	if absf(pos.y - _path_y(pos.x)) < 86.0:
		return Vector2(1e12, 1e12)
	if absf(pos.x - _river_x(pos.y)) < 116.0:
		return Vector2(1e12, 1e12)
	return pos


func _draw_huts(center: Vector2) -> void:
	var half := Vector2(340.0, 210.0)
	var cx0: int = int(floor((center.x - half.x) / CHUNK_SIZE))
	var cx1: int = int(ceil((center.x + half.x) / CHUNK_SIZE))
	var cy0: int = int(floor((center.y - half.y) / CHUNK_SIZE))
	var cy1: int = int(ceil((center.y + half.y) / CHUNK_SIZE))
	for cy in range(cy0, cy1 + 1):
		for cx in range(cx0, cx1 + 1):
			var key := Vector2i(cx, cy)
			var pos: Vector2 = _hut_pos(key)
			if pos.x > 1e11:
				continue
			if absf(pos.x - center.x) > half.x + 60.0 or absf(pos.y - center.y) > half.y + 70.0:
				continue
			var variant: float = float(absi(hash("moonlit_hut_v_%d_%d" % [cx, cy])) % 100) / 100.0
			_draw_hut(pos, variant)


func _draw_hut(pos: Vector2, variant: float) -> void:
	var w: float = 56.0
	var h: float = 34.0
	# 地面投影
	draw_colored_polygon(PackedVector2Array([
		pos + Vector2(-w * 0.62, 4.0), pos + Vector2(w * 0.62, 4.0),
		pos + Vector2(w * 0.74, 15.0), pos + Vector2(-w * 0.74, 15.0),
	]), Color(0, 0, 0, 0.34))
	# 石基与土墙
	draw_rect(Rect2(pos.x - w * 0.5 - 4.0, pos.y - 5.0, w + 8.0, 8.0), Color("#3a3c3a"))
	var body := Rect2(pos.x - w * 0.5, pos.y - h, w, h)
	draw_rect(body, Color("#4a3a2e"))
	draw_rect(Rect2(pos.x - w * 0.5, pos.y - h, w, 7.0), Color("#3b2e24"))
	draw_rect(body, Color("#75604a"), false, 1.4)
	# 横梁与立柱
	draw_line(Vector2(pos.x - w * 0.5, pos.y - h * 0.5), Vector2(pos.x + w * 0.5, pos.y - h * 0.5), Color("#3a2c21"), 2.2)
	draw_line(Vector2(pos.x - w * 0.5 + 3.0, pos.y - h), Vector2(pos.x - w * 0.5 + 3.0, pos.y), Color("#3a2c21"), 2.4)
	draw_line(Vector2(pos.x + w * 0.5 - 3.0, pos.y - h), Vector2(pos.x + w * 0.5 - 3.0, pos.y), Color("#3a2c21"), 2.4)
	# 木门与门缝暖光
	draw_rect(Rect2(pos.x - 9.0, pos.y - 22.0, 18.0, 22.0), Color("#1c1511"))
	draw_rect(Rect2(pos.x - 7.0, pos.y - 20.0, 14.0, 20.0), Color("#2a1f18"))
	draw_line(Vector2(pos.x, pos.y - 20.0), Vector2(pos.x, pos.y), Color("#120d0a"), 1.5)
	# 亮着灯的小窗
	var win := Rect2(pos.x + 11.0, pos.y - h + 9.0, 12.0, 11.0)
	draw_circle(win.position + win.size * 0.5, 20.0, Color(1.0, 0.76, 0.4, 0.10))
	draw_rect(win, Color("#ffcf7a"))
	draw_rect(win, Color("#2b2119"), false, 1.8)
	draw_line(win.position + Vector2(6.0, 0.0), win.position + Vector2(6.0, 11.0), Color("#2b2119"), 1.2)
	draw_line(win.position + Vector2(0.0, 5.5), win.position + Vector2(12.0, 5.5), Color("#2b2119"), 1.2)
	# 深色瓦顶与檐角
	var roof := PackedVector2Array([
		Vector2(pos.x - w * 0.66, pos.y - h + 2.0),
		Vector2(pos.x - w * 0.38, pos.y - h - 25.0),
		Vector2(pos.x + w * 0.38, pos.y - h - 25.0),
		Vector2(pos.x + w * 0.66, pos.y - h + 2.0),
	])
	draw_colored_polygon(roof, Color("#24262f"))
	draw_polyline(PackedVector2Array([roof[0], roof[1], roof[2], roof[3]]), Color("#50525f"), 1.8)
	draw_line(Vector2(pos.x - w * 0.40, pos.y - h - 25.0), Vector2(pos.x + w * 0.40, pos.y - h - 25.0), Color("#666879"), 2.6)
	# 瓦楞
	for i in range(-2, 3):
		var rx: float = float(i) * 10.0
		draw_line(Vector2(pos.x + rx * 1.12, pos.y - h - 24.0), Vector2(pos.x + rx * 1.5, pos.y - h + 1.0), Color(0.09, 0.10, 0.14, 0.55), 1.2)
	# 烟囱与炊烟
	if variant > 0.35:
		draw_rect(Rect2(pos.x + w * 0.22, pos.y - h - 31.0, 7.0, 14.0), Color("#3d3027"))
		draw_rect(Rect2(pos.x + w * 0.22 - 1.5, pos.y - h - 32.0, 10.0, 3.0), Color("#50525f"))
		for i in range(3):
			var sy: float = pos.y - h - 37.0 - float(i) * 9.0
			var sx: float = pos.x + w * 0.26 + sin(_time * 0.8 + float(i) * 1.3 + variant * 6.0) * (2.0 + float(i) * 1.4) + float(i) * 2.5
			draw_circle(Vector2(sx, sy), 3.0 + float(i) * 1.3, Color(0.72, 0.76, 0.82, 0.24 - float(i) * 0.055))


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
		if _near_landmark(pos):
			continue
		_add_decor(holder, _bamboo_frames, "sway", pos, rng.randf_range(0.9, 1.25), rng)
	# occasional lantern; the starting clearing always gets one near the spawn
	var lantern_pos: Vector2 = origin + Vector2(rng.randf_range(40.0, CHUNK_SIZE - 40.0), rng.randf_range(45.0, CHUNK_SIZE - 30.0))
	if key == Vector2i.ZERO:
		lantern_pos = Vector2(96.0, 42.0)
		_add_decor(holder, _lantern_frames, "burn", lantern_pos, 1.0, rng)
	elif rng.randf() < 0.72 and not _too_close_to_start(lantern_pos) and not _near_landmark(lantern_pos):
		_add_decor(holder, _lantern_frames, "burn", lantern_pos, rng.randf_range(0.92, 1.1), rng)
	# 实体障碍：房屋（仅竹夜）、可破坏物与山石
	if game != null and game.has_method("register_obstacle"):
		if theme_id == "bamboo":
			var hut_pos: Vector2 = _hut_pos(key)
			if hut_pos.x < 1e11 and not _near_tomb(hut_pos):
				game.register_obstacle("hut", hut_pos + Vector2(0.0, -17.0), {"key": "hut_%d_%d" % [key.x, key.y], "theme": theme_id, "seed": int(hash("moonlit_hut_v_%d_%d" % [key.x, key.y]))})
		_register_chunk_props(key, origin)
	_chunks[key] = {"node": holder}


func _near_tomb(pos: Vector2) -> bool:
	# 招募令石碑及其周围留出空地，不摆障碍也不放房屋。石碑在关外深处。
	if game == null or not ("stage_id" in game):
		return false
	var cfg: Dictionary = GameData.stage_cfg(str(game.stage_id))
	var cpos: Vector2 = cfg.get("tomb_pos", Vector2(1e12, 1e12))
	return pos.distance_to(cpos) < 120.0


## 每个区块按确定性种子投放可破坏物（箱/桶/机座）与山石，避免哨兵重复刷新：
## 已登记过的 key 会被 game.register_obstacle 去重，被击破后也不会重生。
func _register_chunk_props(key: Vector2i, origin: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("stage_props_%d_%d" % [key.x, key.y])
	var kinds: Array = ["crate", "barrel"] if theme_id == "bamboo" else ["crate", "barrel", "machine"]
	for i in range(kinds.size()):
		for _attempt in range(8):
			var pos: Vector2 = origin + Vector2(rng.randf_range(40.0, CHUNK_SIZE - 40.0), rng.randf_range(44.0, CHUNK_SIZE - 36.0))
			if _too_close_to_start(pos) or _near_landmark(pos) or _near_tomb(pos):
				continue
			if not game.is_spot_free(pos, 46.0):
				continue
			if game.register_obstacle(str(kinds[i]), pos, {"key": "prop_%d_%d_%d" % [key.x, key.y, i], "theme": theme_id, "seed": int(hash("ob_%d_%d_%d" % [key.x, key.y, i]))}) != null:
				break
	if theme_id == "bamboo":
		for i in range(1):
			for _attempt in range(8):
				var pos: Vector2 = origin + Vector2(rng.randf_range(36.0, CHUNK_SIZE - 36.0), rng.randf_range(40.0, CHUNK_SIZE - 36.0))
				if _too_close_to_start(pos) or _near_landmark(pos) or _near_tomb(pos):
					continue
				if not game.is_spot_free(pos, 52.0):
					continue
				if game.register_obstacle("rock", pos, {"key": "rock_%d_%d_%d" % [key.x, key.y, i], "theme": theme_id, "seed": int(hash("rk_%d_%d_%d" % [key.x, key.y, i]))}) != null:
					break


func _too_close_to_start(pos: Vector2) -> bool:
	return pos.length() < 150.0


func _near_landmark(pos: Vector2) -> bool:
	if absf(pos.y - _path_y(pos.x)) < 48.0:
		return true
	if absf(pos.x - _river_x(pos.y)) < 86.0:
		return true
	var key := Vector2i(int(floor(pos.x / CHUNK_SIZE)), int(floor(pos.y / CHUNK_SIZE)))
	var hut: Vector2 = _hut_pos(key)
	if hut.x < 1e11 and pos.distance_to(hut) < 76.0:
		return true
	return false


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
