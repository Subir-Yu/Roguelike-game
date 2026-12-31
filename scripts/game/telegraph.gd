class_name Telegraph
extends Node2D
## 地面预警标记（Boss 招式前摇）：红色/橙色高亮区域 = 实际伤害判定范围。
## 填充进度即剩余时间：内圈由内向外涨满、扫掠弧走到 360° 时技能落下，玩家可提前走位躲避。
## 几何与伤害判定共用同一份 center/radius/half_angle/length/width 参数，避免“看起来躲开了却仍吃伤害”。
## 仅在战斗 RUNNING 状态计时（暂停/升级选牌/结算时自动冻结）。

signal finished()

var game: Node = null
var shape: String = "circle"  # circle | cone | line
var center: Vector2 = Vector2.ZERO
var radius: float = 80.0
var direction: Vector2 = Vector2.RIGHT
var half_angle: float = 0.7
var length: float = 200.0
var width: float = 60.0
var duration: float = 0.8
var color: Color = Color(1.0, 0.23, 0.16)
var elapsed: float = 0.0
var done: bool = false
## QA 用：触发这次预警的招式标识（不参与结算）。
var source: String = ""


func setup(opts: Dictionary) -> void:
	shape = str(opts.get("shape", "circle"))
	center = opts.get("center", Vector2.ZERO)
	radius = float(opts.get("radius", 80.0))
	direction = (opts.get("direction", Vector2.RIGHT) as Vector2).normalized()
	if direction.length_squared() < 0.5:
		direction = Vector2.RIGHT
	half_angle = float(opts.get("half_angle", 0.7))
	length = float(opts.get("length", 200.0))
	width = float(opts.get("width", 60.0))
	duration = maxf(0.05, float(opts.get("duration", 0.8)))
	color = opts.get("color", Color(1.0, 0.23, 0.16))
	source = str(opts.get("source", ""))
	elapsed = 0.0
	done = false
	queue_redraw()


## 提前取消（Boss 死亡或被打断时）：不再结算、不再绘制。
func cancel() -> void:
	done = true
	queue_free()


func _process(delta: float) -> void:
	if done:
		return
	if game != null and is_instance_valid(game) and game.state != game.State.RUNNING:
		return
	elapsed += delta
	queue_redraw()
	if elapsed >= duration:
		done = true
		finished.emit()
		queue_free()


func _draw() -> void:
	var p: float = clampf(elapsed / maxf(duration, 0.05), 0.0, 1.0)
	var base: Color = color
	var fill_a: float = lerpf(0.12, 0.30, p)
	if p > 0.76:
		# 最后一拍闪烁提醒：马上落下
		fill_a = minf(0.50, fill_a + 0.12 * (0.5 + 0.5 * sin(elapsed * 46.0)))
	var fill := Color(base.r, base.g, base.b, fill_a)
	var prog := Color(1.0, 0.58, 0.36, 0.26 + 0.26 * p)
	var edge := Color(1.0, 0.34, 0.24, 0.96)
	match shape:
		"cone":
			_draw_cone(p, fill, prog, edge)
		"line":
			_draw_line_zone(p, fill, prog, edge)
		_:
			_draw_circle_zone(p, fill, prog, edge)


func _sector_points(origin: Vector2, dir: Vector2, half: float, reach: float, segments: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(origin)
	for i in range(segments + 1):
		var ang: float = -half + 2.0 * half * float(i) / float(segments)
		pts.append(origin + dir.rotated(ang) * reach)
	return pts


func _draw_cone(p: float, fill: Color, prog: Color, edge: Color) -> void:
	draw_colored_polygon(_sector_points(center, direction, half_angle, length), fill)
	if p > 0.02:
		draw_colored_polygon(_sector_points(center, direction, half_angle, length * p), prog)
	var arc := PackedVector2Array()
	var seg := 28
	for i in range(seg + 1):
		var ang: float = -half_angle + 2.0 * half_angle * float(i) / float(seg)
		arc.append(center + direction.rotated(ang) * length)
	draw_polyline(arc, edge, 3.0, true)
	draw_line(center, arc[0], edge, 2.4, true)
	draw_line(center, arc[arc.size() - 1], edge, 2.4, true)
	draw_arc(center, length - 6.0, direction.angle() - half_angle, direction.angle() + half_angle, 28, Color(edge.r, edge.g, edge.b, 0.32), 1.4, true)


func _draw_line_zone(p: float, fill: Color, prog: Color, edge: Color) -> void:
	var dir: Vector2 = direction.normalized()
	var perp: Vector2 = dir.orthogonal()
	var half_w: float = width * 0.5
	var a: Vector2 = center - perp * half_w
	var b: Vector2 = center + dir * length - perp * half_w
	var c: Vector2 = center + dir * length + perp * half_w
	var d: Vector2 = center + perp * half_w
	var rect := PackedVector2Array([a, b, c, d])
	draw_colored_polygon(rect, fill)
	var reach: float = maxf(1.0, length * p)
	var p_rect := PackedVector2Array([
		center - perp * half_w, center + dir * reach - perp * half_w,
		center + dir * reach + perp * half_w, center + perp * half_w,
	])
	if p > 0.02:
		draw_colored_polygon(p_rect, prog)
	draw_polyline(PackedVector2Array([a, b, c, d, a]), edge, 3.0, true)
	draw_line(center, center + dir * length, Color(edge.r, edge.g, edge.b, 0.35), 1.4, true)
	# 冲锋方向箭头
	for k in range(3):
		var at: Vector2 = center + dir * (length * (0.32 + 0.24 * float(k)))
		var sz: float = minf(14.0, width * 0.22)
		draw_polyline(PackedVector2Array([at - dir * sz - perp * sz, at + perp * sz * 0.01, at - dir * sz + perp * sz]), Color(1.0, 0.62, 0.45, 0.75), 2.0, true)


func _draw_circle_zone(p: float, fill: Color, prog: Color, edge: Color) -> void:
	draw_circle(center, radius, fill)
	if p > 0.02:
		draw_circle(center, radius * p, Color(prog.r, prog.g, prog.b, prog.a * 0.62))
	# 外圈刻度 + 计时弧
	draw_arc(center, radius, 0.0, TAU, 64, edge, 3.0, true)
	draw_arc(center, maxf(4.0, radius - 6.0), 0.0, TAU, 64, Color(edge.r, edge.g, edge.b, 0.32), 1.4, true)
	if p > 0.005:
		draw_arc(center, radius * 0.80, -PI * 0.5, -PI * 0.5 + TAU * p, 40, Color(1.0, 0.82, 0.62, 0.9), 2.2, true)
	for i in range(4):
		var ang2: float = PI * 0.25 + PI * 0.5 * float(i)
		var d: Vector2 = Vector2.RIGHT.rotated(ang2)
		draw_line(center + d * (radius - 8.0), center + d * radius, Color(1.0, 0.78, 0.6, 0.85), 2.2, true)
