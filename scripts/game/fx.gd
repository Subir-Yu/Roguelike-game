class_name Fx
extends Node2D
## Lightweight code-drawn one-shot effects (no textures needed):
## hit bursts, expanding rings, dash dust puffs and pickup sparkles.

var mode: String = "burst"
var color: Color = Color("#9fd9ec")
var radius: float = 16.0
var duration: float = 0.28
var _t: float = 0.0
## burst 的光点直接用本节点的 _draw 绘制，不再为每个火星创建 Sprite2D 子节点。
var _bit_pos: PackedVector2Array = PackedVector2Array()
var _bit_vel: PackedVector2Array = PackedVector2Array()
var _glow_tex: Texture2D = null
var _glow_size: Vector2 = Vector2(8.0, 8.0)
var _points: Array = []
var _width: float = 3.0


func setup(kind: String, opts: Dictionary = {}, rng: RandomNumberGenerator = null) -> void:
	mode = kind
	color = opts.get("color", Color("#9fd9ec"))
	radius = float(opts.get("radius", 16.0))
	duration = float(opts.get("duration", 0.28))
	_points = opts.get("points", [])
	_width = float(opts.get("width", 3.0))
	if mode == "chain":
		duration = float(opts.get("duration", 0.26))
		z_index = 21
		return
	var local_rng: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
	if mode == "burst":
		var count: int = int(opts.get("count", 7))
		var crit_mult: float = 1.25 if opts.get("crit", false) else 1.0
		_glow_tex = ArtRegistry.texture("vfx/glow", "res://assets/art/vfx/glow.png")
		if _glow_tex != null:
			_glow_size = _glow_tex.get_size() * 0.16
		_bit_pos.resize(count)
		_bit_vel.resize(count)
		for i in range(count):
			var ang: float = local_rng.randf_range(0.0, TAU)
			var spd: float = local_rng.randf_range(45.0, 125.0) * crit_mult
			_bit_pos[i] = Vector2.ZERO
			_bit_vel[i] = Vector2.RIGHT.rotated(ang) * spd
	z_index = 20


func _process(delta: float) -> void:
	if _t >= duration:
		return
	_t += delta
	if mode == "burst":
		var damp: float = 1.0 - 2.2 * delta
		var bit_n: int = _bit_pos.size()
		for i in range(bit_n):
			var v: Vector2 = _bit_vel[i] * damp
			_bit_vel[i] = v
			_bit_pos[i] = _bit_pos[i] + v * delta
	queue_redraw()
	if _t >= duration:
		queue_free()


func _draw() -> void:
	var p: float = clampf(_t / maxf(duration, 0.01), 0.0, 1.0)
	var fade: float = 1.0 - p
	match mode:
		"burst":
			draw_arc(Vector2.ZERO, radius * (0.35 + 0.85 * p), 0.0, TAU, 20, Color(color.r, color.g, color.b, fade * 0.85), maxf(1.0, 2.4 * fade), true)
			draw_circle(Vector2.ZERO, radius * 0.4 * fade, Color(color.r, color.g, color.b, fade * 0.45))
			if _glow_tex != null:
				var bit_col := Color(color.r, color.g, color.b, 0.9)
				var half: Vector2 = _glow_size * 0.5
				for i in range(_bit_pos.size()):
					var bp: Vector2 = _bit_pos[i]
					draw_texture_rect(_glow_tex, Rect2(bp - half, _glow_size), false, bit_col)
		"ring":
			draw_arc(Vector2.ZERO, radius * (0.25 + 0.75 * p), 0.0, TAU, 44, Color(color.r, color.g, color.b, fade * 0.95), maxf(1.0, 4.0 * fade), true)
			draw_arc(Vector2.ZERO, radius * (0.55 + 0.65 * p), 0.0, TAU, 44, Color(color.r, color.g, color.b, fade * 0.4), maxf(1.0, 2.0 * fade), true)
			for i in range(8):
				var ang: float = TAU * float(i) / 8.0 + p * 0.9
				var r0: float = radius * (0.2 + 0.55 * p)
				var r1: float = r0 + radius * 0.16 * fade
				draw_line(Vector2.RIGHT.rotated(ang) * r0, Vector2.RIGHT.rotated(ang) * r1, Color(color.r, color.g, color.b, fade * 0.9), 2.0, true)
		"dust":
			draw_circle(Vector2(2, -1), radius * (0.35 + 0.5 * p), Color(color.r, color.g, color.b, fade * 0.32))
			draw_circle(Vector2(-radius * 0.35, 2), radius * (0.2 + 0.35 * p), Color(color.r, color.g, color.b, fade * 0.2))
		"sparkle":
			var r: float = radius * (0.3 + 0.7 * p)
			for i in range(4):
				var ang2: float = TAU * float(i) / 4.0
				var dir: Vector2 = Vector2.RIGHT.rotated(ang2)
				draw_line(dir * (r * 0.2), dir * r, Color(color.r, color.g, color.b, fade), 1.6, true)
		"chain":
			if _points.size() >= 2:
				var path := PackedVector2Array()
				for pt in _points:
					path.append(pt as Vector2)
				# Outer glow, jagged core, then a bright hot center line.
				draw_polyline(path, Color(color.r, color.g, color.b, fade * 0.35), _width * 3.2, true)
				var jag := PackedVector2Array()
				for j in range(path.size() - 1):
					var a: Vector2 = path[j]
					var b: Vector2 = path[j + 1]
					var seg: Vector2 = b - a
					var perp: Vector2 = seg.orthogonal().normalized() * minf(14.0, seg.length() * 0.18)
					var sign_j: float = 1.0 if (j % 2 == 0) else -1.0
					jag.append(a)
					jag.append(a.lerp(b, 0.3) + perp * 0.8 * sign_j)
					jag.append(a.lerp(b, 0.55) - perp * 0.5 * sign_j)
					jag.append(a.lerp(b, 0.8) + perp * 0.6 * sign_j)
				jag.append(path[path.size() - 1])
				draw_polyline(jag, Color(color.r, color.g, color.b, fade * 0.95), _width, true)
				draw_polyline(jag, Color(1.0, 1.0, 1.0, fade * 0.8), maxf(1.0, _width * 0.35), true)
				for j in range(path.size()):
					var glow_r: float = (8.0 if j == 0 else 13.0) * (0.6 + 0.4 * fade)
					draw_circle(path[j], glow_r, Color(color.r, color.g, color.b, fade * 0.5))
					draw_circle(path[j], glow_r * 0.38, Color(1.0, 1.0, 1.0, fade * 0.85))
		_:
			draw_circle(Vector2.ZERO, radius * fade, Color(color.r, color.g, color.b, fade * 0.6))
