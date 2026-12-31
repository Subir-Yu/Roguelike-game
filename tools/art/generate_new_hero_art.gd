extends SceneTree
## 生成新侠客专属兵器（镇岳锤 / 崩天巨锤 / 追魂双匕 / 无影双绝）的图标与升级卡插画。
## 纯 GDScript + Image，无第三方依赖：`godot --headless --path . --script res://tools/art/generate_new_hero_art.gd`

const WEAPON_DIR := "res://assets/art/ui/weapon_icons/"
const CARD_DIR := "res://assets/art/ui/card_art/"


func _init() -> void:
	var specs := [
		["war_hammer", false, Color("#ffb45e")],
		["earth_breaker", true, Color("#ffd36b")],
		["twin_fangs", false, Color("#8fc4ff")],
		["phantom_reapers", true, Color("#c2a2ff")],
	]
	for spec in specs:
		var wid: String = str(spec[0])
		var evolved: bool = bool(spec[1])
		var accent: Color = spec[2]
		var motif := _motif(wid)
		var icon := _plate(64, Color(0.055, 0.08, 0.12), Color(0.20, 0.27, 0.35), accent)
		icon.blend_rect(motif, Rect2i(0, 0, 64, 64), Vector2i(0, 0))
		icon.save_png(WEAPON_DIR + wid + ".png")
		var card := _card(wid, accent, motif)
		card.save_png(CARD_DIR + wid + ".png")
		print("generated ", wid)
	quit()


func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


func _disc(img: Image, cx: float, cy: float, r: float, col: Color) -> void:
	var x0: int = int(floor(cx - r))
	var x1: int = int(ceil(cx + r))
	var y0: int = int(floor(cy - r))
	var y1: int = int(ceil(cy + r))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if Vector2(x + 0.5 - cx, y + 0.5 - cy).length() <= r:
				_px(img, x, y, col)


func _capsule(img: Image, a: Vector2, b: Vector2, r: float, col: Color) -> void:
	var steps: int = int(max(abs(b.x - a.x), abs(b.y - a.y)) * 2.0) + 1
	for i in steps:
		var t: float = float(i) / float(max(steps - 1, 1))
		_disc(img, a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, r, col)


func _blend_px(img: Image, x: int, y: int, col: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	var dst: Color = img.get_pixel(x, y)
	var a: float = col.a
	img.set_pixel(x, y, Color(dst.r * (1.0 - a) + col.r * a, dst.g * (1.0 - a) + col.g * a, dst.b * (1.0 - a) + col.b * a, 1.0))


func _plate(size: int, bg: Color, border: Color, accent: Color) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var corner := 9.0
	for y in size:
		for x in size:
			var dx: float = maxf(0.0, maxf(corner - x - 0.5, x + 0.5 - (size - corner)))
			var dy: float = maxf(0.0, maxf(corner - y - 0.5, y + 0.5 - (size - corner)))
			var d: float = sqrt(dx * dx + dy * dy)
			if d > corner - 0.5:
				continue
			var edge: bool = x <= 4 or y <= 4 or x >= size - 5 or y >= size - 5 or d > corner - 4.0
			var c: Color = border if edge else bg
			if not edge:
				# 内部轻微的暗角与高光，让底色有层次
				var v: float = 1.0 - clampf(Vector2(x - size * 0.42, y - size * 0.36).length() / 62.0, 0.0, 1.0)
				c = bg.lerp(bg.lightened(0.12), v * 0.5)
			img.set_pixel(x, y, c)
	# 四角铆钉
	for p in [Vector2i(6, 6), Vector2i(size - 7, 6), Vector2i(6, size - 7), Vector2i(size - 7, size - 7)]:
		img.set_pixel(p.x, p.y, accent.darkened(0.1))
	return img


func _motif(wid: String) -> Image:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var outline := Color(0.05, 0.06, 0.09, 1.0)
	match wid:
		"war_hammer":
			_draw_hammer(img, false, outline)
		"earth_breaker":
			_draw_hammer(img, true, outline)
		"twin_fangs":
			_draw_fangs(img, false, outline)
		"phantom_reapers":
			_draw_fangs(img, true, outline)
	return img


func _draw_hammer(img: Image, evolved: bool, outline: Color) -> void:
	# 锤柄：自左下斜向右上
	var h0 := Vector2(15, 52)
	var h1 := Vector2(40, 25)
	_capsule(img, h0, h1, 4.2, outline)
	_capsule(img, h0, h1, 2.8, Color("#8a5a33"))
	_capsule(img, Vector2(15, 50), Vector2(39, 24), 1.0, Color("#b9854d"))
	# 柄尾小坠
	_disc(img, 13.5, 53.5, 3.6, outline)
	_disc(img, 13.5, 53.5, 2.4, Color("#c79a54") if not evolved else Color("#ffd36b"))
	# 锤头：与柄垂直，位于右上
	var axis := Vector2(0.70, 0.72)
	var center := Vector2(42, 24)
	var half: float = 14.0 if not evolved else 16.0
	var a := center - axis * half
	var b := center + axis * half
	var body: Color = Color("#b8a88f") if not evolved else Color("#ffcf6b")
	var hi: Color = Color("#efe2c4") if not evolved else Color("#fff3c8")
	var shade: Color = Color("#7a6b58") if not evolved else Color("#d98a2e")
	if evolved:
		# 炽热光晕
		for i in 20:
			var ang: float = TAU * float(i) / 20.0
			_disc(img, center.x + cos(ang) * (half + 4.0), center.y + sin(ang) * (half + 4.0), 2.0, Color(1.0, 0.55, 0.2, 0.32))
	_capsule(img, a, b, 9.4, outline)
	_capsule(img, a, b, 8.0, body)
	_capsule(img, a + Vector2(-1.6, -2.2), b + Vector2(-1.6, -2.2), 3.2, hi)
	_capsule(img, a + Vector2(1.8, 2.6), b + Vector2(1.8, 2.6), 2.4, shade)
	# 锤头两端箍环
	_capsule(img, a - Vector2(1.8, -1.8), a + Vector2(1.8, -1.8), 1.8, Color("#4b3a26"))
	_capsule(img, b - Vector2(1.8, -1.8), b + Vector2(1.8, -1.8), 1.8, Color("#4b3a26"))
	# 锤面纹章
	_disc(img, center.x, center.y, 3.2, outline)
	_disc(img, center.x, center.y, 2.0, Color("#e8b866") if not evolved else Color("#ffe9a8"))
	if evolved:
		# 裂纹与火星
		_capsule(img, center + Vector2(-7, -4), center + Vector2(-1, 1), 0.8, Color("#7a2410"))
		_capsule(img, center + Vector2(-1, 1), center + Vector2(3, -1), 0.8, Color("#7a2410"))
		_capsule(img, center + Vector2(2, 4), center + Vector2(8, 2), 0.8, Color("#7a2410"))
		for s in [Vector2(12, 20), Vector2(54, 12), Vector2(52, 42), Vector2(18, 10), Vector2(28, 48)]:
			_disc(img, s.x, s.y, 1.4, Color("#fff0b0"))
			_px(img, int(s.x) - 2, int(s.y), Color("#ffb45e"))
			_px(img, int(s.x) + 2, int(s.y), Color("#ffb45e"))
			_px(img, int(s.x), int(s.y) - 2, Color("#ffb45e"))
			_px(img, int(s.x), int(s.y) + 2, Color("#ffb45e"))


func _draw_fangs(img: Image, evolved: bool, outline: Color) -> void:
	var blade_a: Color = Color("#b8d4f0") if not evolved else Color("#c9b8ff")
	var blade_hi: Color = Color("#f2f8ff") if not evolved else Color("#f6f0ff")
	var guard: Color = Color("#3d5a80") if not evolved else Color("#6a4fd0")
	var pommel: Color = Color("#e8b866") if not evolved else Color("#ffd36b")
	var hilt: Color = Color("#2c3e5c") if not evolved else Color("#372a66")
	# (底部柄 → 剑尖方向)：两把匕首交叉成 X
	var daggers := [
		[Vector2(19, 51), Vector2(45, 17), 1.0],
		[Vector2(45, 51), Vector2(19, 17), 0.94],
	]
	if evolved:
		# 幽影叠刃：在后方多画一层半透明的残影
		for d in daggers:
			var a: Vector2 = d[0]
			var b: Vector2 = d[1]
			var ghost_a := a + Vector2(-6, 4)
			var ghost_b := b + Vector2(-4, 6)
			_capsule(img, ghost_a, ghost_b, 3.0, Color(0.66, 0.52, 1.0, 0.35))
	for d in daggers:
		var hilt_end: Vector2 = d[0]
		var tip: Vector2 = d[1]
		var dir: Vector2 = (tip - hilt_end).normalized()
		var guard_pos: Vector2 = hilt_end + (tip - hilt_end) * 0.36
		# 刃
		_capsule(img, guard_pos, tip, 3.4, outline)
		_capsule(img, guard_pos, tip + dir * 1.5, 2.4, blade_a)
		_capsule(img, guard_pos + dir * 1.0, tip, 1.0, blade_hi)
		# 血槽
		_capsule(img, guard_pos + dir * 5.0, tip - dir * 3.0, 0.6, Color(0.35, 0.42, 0.58, 0.7) if not evolved else Color(0.4, 0.32, 0.7, 0.7))
		# 护手
		var perp := Vector2(-dir.y, dir.x)
		_capsule(img, guard_pos - perp * 6.0, guard_pos + perp * 6.0, 2.0, outline)
		_capsule(img, guard_pos - perp * 5.2, guard_pos + perp * 5.2, 1.2, guard)
		# 握柄
		_capsule(img, hilt_end, guard_pos, 2.6, outline)
		_capsule(img, hilt_end, guard_pos, 1.8, hilt)
		_capsule(img, hilt_end + Vector2(-0.8, -0.6), guard_pos + Vector2(-0.8, -0.6), 0.6, guard.lightened(0.3))
		# 柄尾
		_disc(img, hilt_end.x, hilt_end.y, 3.2, outline)
		_disc(img, hilt_end.x, hilt_end.y, 2.2, pommel)
	if evolved:
		# 紫电弧光
		for k in 3:
			var base_ang: float = -0.8 + k * 2.1
			var prev := Vector2(50, 14).rotated(base_ang) + Vector2(32, 32)
			for i in 8:
				var ang2: float = base_ang + 0.16 * (i + 1)
				var nxt := Vector2(24.0 + (i % 2) * 2.0, 0).rotated(ang2) + Vector2(32, 32)
				_capsule(img, prev, nxt, 0.7, Color(0.82, 0.72, 1.0, 0.85))
				prev = nxt
		for s in [Vector2(11, 16), Vector2(53, 48), Vector2(50, 12), Vector2(14, 50)]:
			_px(img, int(s.x), int(s.y), Color("#f6f0ff"))
			_px(img, int(s.x) - 1, int(s.y), Color("#c2a2ff"))
			_px(img, int(s.x) + 1, int(s.y), Color("#c2a2ff"))
			_px(img, int(s.x), int(s.y) - 1, Color("#c2a2ff"))
			_px(img, int(s.x), int(s.y) + 1, Color("#c2a2ff"))


func _card(wid: String, accent: Color, motif: Image) -> Image:
	var w: int = 256
	var h: int = 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var d: float = Vector2((x - 128.0) / 132.0, (y - 64.0) / 68.0).length()
			var t: float = clampf(1.0 - d, 0.0, 1.0)
			var glow := Color(accent.r * 0.26, accent.g * 0.24, accent.b * 0.34)
			var base := Color(0.028, 0.042, 0.08).lerp(glow, t * t * 0.85)
			# 细微的棋盘抖动，保留像素颗粒感
			if (x + y) % 2 == 0:
				base = base.lightened(0.018)
			img.set_pixel(x, y, base)
	# 上下细边
	for x in range(4, 252):
		var edge: Color = Color(0.46, 0.54, 0.64, 0.75) if (x % 8) < 6 else Color(0.2, 0.25, 0.34, 0.75)
		img.set_pixel(x, 3, edge)
		img.set_pixel(x, 4, Color(0.12, 0.16, 0.23, 0.8))
		img.set_pixel(x, 123, Color(0.12, 0.16, 0.23, 0.8))
		img.set_pixel(x, 124, edge)
	# 星点与十字星
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(wid)
	for i in 52:
		var sx: int = rng.randi_range(8, 248)
		var sy: int = rng.randi_range(9, 118)
		if Vector2(sx - 128, sy - 64).length() < 46.0:
			continue
		var bright: float = rng.randf_range(0.35, 0.95)
		var sc := Color(0.86, 0.9, 0.98, bright)
		_blend_px(img, sx, sy, sc)
		if rng.randf() < 0.22:
			for off in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				_blend_px(img, sx + off.x, sy + off.y, sc)
	# 中心光晕与兵器主体
	var glow := motif.duplicate()
	for yy in glow.get_height():
		for xx in glow.get_width():
			var c: Color = glow.get_pixel(xx, yy)
			if c.a > 0.08:
				var lum: float = maxf(c.r, maxf(c.g, c.b))
				glow.set_pixel(xx, yy, Color(accent.r, accent.g, accent.b, 0.22 + lum * 0.2))
			else:
				glow.set_pixel(xx, yy, Color(0, 0, 0, 0))
	glow.resize(124, 124, Image.INTERPOLATE_NEAREST)
	# 只把光晕叠到中心，避免边缘发虚
	var halo := Image.create(124, 124, false, Image.FORMAT_RGBA8)
	halo.fill(Color(0, 0, 0, 0))
	for yy in 124:
		for xx in 124:
			if Vector2(xx - 62, yy - 62).length() < 58.0:
				halo.set_pixel(xx, yy, glow.get_pixel(xx, yy))
	img.blend_rect(halo, Rect2i(0, 0, 124, 124), Vector2i(66, 2))
	var big := motif.duplicate()
	big.resize(104, 104, Image.INTERPOLATE_NEAREST)
	img.blend_rect(big, Rect2i(0, 0, 104, 104), Vector2i(76, 12))
	return img
