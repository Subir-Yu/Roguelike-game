class_name MiniMap
extends Control
## 右上角迷你地图（环形雷达）。
## 只读 game 状态并自绘：玩家周围的地形/障碍、敌人，以及远处「招募令石碑」的方位与距离。
## 石碑超出雷达范围时，标记钉在雷达外沿并附方向箭头；纯展示控件，不拦截任何输入。

const BODY_FONT = preload("res://assets/fonts/ZCOOLXiaoWei-Regular.ttf")
const PIXEL_FONT = preload("res://assets/fonts/fusion-pixel-10px-zh_hans.ttf")

const PANEL_SIZE := Vector2(172.0, 208.0)
const RADAR_CENTER := Vector2(86.0, 82.0)
const RADAR_RADIUS := 70.0
## 雷达覆盖的世界半径（像素）；石碑在约 2500 步外，默认以边缘方位标 + 距离文字呈现。
const WORLD_RANGE := 900.0

var game: Node = null
var _panel_style: StyleBoxFlat = null
var _pulse: float = 0.0
var _redraw_accum: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = PANEL_SIZE
	custom_minimum_size = PANEL_SIZE
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.035, 0.062, 0.10, 0.82)
	_panel_style.border_color = Color(0.45, 0.35, 0.24, 0.85)
	_panel_style.set_border_width_all(1)
	_panel_style.set_corner_radius_all(8)
	set_process(true)


func _process(delta: float) -> void:
	_pulse += delta
	# 雷达是纯展示面板：~12Hz 刷新足够，避免每帧重建整张雷达的绘制命令与文字排版。
	_redraw_accum += delta
	if _redraw_accum >= 0.08:
		_redraw_accum = 0.0
		queue_redraw()


func _draw() -> void:
	if _panel_style == null:
		return
	draw_style_box(_panel_style, Rect2(Vector2.ZERO, PANEL_SIZE))
	var c: Vector2 = RADAR_CENTER
	var rr: float = RADAR_RADIUS
	# 雷达底与网格
	draw_circle(c, rr + 2.0, Color(0.02, 0.035, 0.06, 0.9), true, -1.0, true)
	draw_arc(c, rr, 0.0, TAU, 56, Color(0.78, 0.66, 0.45, 0.65), 1.6, true)
	draw_arc(c, rr * 0.52, 0.0, TAU, 40, Color(0.8, 0.72, 0.58, 0.14), 1.0, true)
	draw_line(c + Vector2(-rr, 0.0), c + Vector2(rr, 0.0), Color(0.8, 0.72, 0.58, 0.10), 1.0)
	draw_line(c + Vector2(0.0, -rr), c + Vector2(0.0, rr), Color(0.8, 0.72, 0.58, 0.10), 1.0)
	_draw_text("北", Vector2(c.x, c.y - rr + 10.0), 12, Color(0.86, 0.78, 0.62, 0.88))

	var player = game.get("player") if game != null and is_instance_valid(game) else null
	if player == null or not is_instance_valid(player) or not bool(player.get("alive")):
		_draw_text("迷 途", Vector2(PANEL_SIZE.x * 0.5, 183.0), 15, Color(0.72, 0.68, 0.6, 0.8))
		return
	var pp: Vector2 = player.global_position
	var scale_f: float = rr / WORLD_RANGE

	# ---- 竹夜地图：河道与横跨木桥（只画进雷达圆内的部分）
	if str(game.get("stage_id")) == "bamboo_night":
		var river_r: float = GameData.RIVER_VISUAL_HALF * scale_f
		var wy: float = floor((pp.y - WORLD_RANGE) / 36.0) * 36.0
		while wy <= pp.y + WORLD_RANGE:
			var rel_r: Vector2 = Vector2(GameData.river_x(wy) - pp.x, wy - pp.y) * scale_f
			if rel_r.length() <= rr - 2.0:
				draw_circle(c + rel_r, river_r, Color(0.16, 0.42, 0.52, 0.75))
			wy += 36.0
		for by in GameData.bridges_in_range(pp.y - WORLD_RANGE, pp.y + WORLD_RANGE):
			var rel_b: Vector2 = Vector2(GameData.river_x(by) - pp.x, by - pp.y) * scale_f
			if rel_b.length() <= rr - 6.0:
				var half_b: float = GameData.BRIDGE_HALF_LENGTH * scale_f
				var br := Rect2(c + rel_b - Vector2(half_b, 1.6), Vector2(half_b * 2.0, 3.2))
				draw_rect(br, Color(0.86, 0.68, 0.42, 0.98))
				draw_rect(br, Color(0.22, 0.14, 0.08, 0.95), false, 1.0)

	# ---- 实体障碍/可破坏物
	var stele_pos: Vector2 = Vector2.INF
	var stele_name: String = "古石碑"
	for ob in game.get("obstacles"):
		if not is_instance_valid(ob) or not bool(ob.get("alive")):
			continue
		var kind: String = str(ob.get("kind"))
		if kind == "stele":
			stele_pos = ob.global_position
			if "display_name" in ob:
				stele_name = str(ob.display_name)
			continue
		var sp: Vector2 = (ob.global_position - pp) * scale_f
		if sp.length() > rr - 4.0:
			continue
		if kind == "hut":
			var hr := Rect2(c + sp - Vector2(4.0, 4.0), Vector2(8.0, 8.0))
			draw_rect(hr, Color(0.78, 0.62, 0.42, 0.95))
			draw_rect(hr, Color(0.25, 0.17, 0.1, 0.9), false, 1.0)
		elif kind == "rock":
			draw_circle(c + sp, 2.6, Color(0.58, 0.62, 0.68, 0.9))
		elif bool(ob.get("destructible")):
			draw_rect(Rect2(c + sp - Vector2(1.5, 1.5), Vector2(3.0, 3.0)), Color(0.82, 0.66, 0.38, 0.72))

	# ---- 敌人（红点 / 精英金点 / 首领橙红大点）
	var drawn: int = 0
	for e in game.get("enemies"):
		if drawn >= 160:
			break
		if not is_instance_valid(e) or not bool(e.get("alive")):
			continue
		var ep: Vector2 = e.center()
		var rel: Vector2 = (ep - pp) * scale_f
		if rel.length() > rr - 3.0:
			continue
		var col := Color(0.95, 0.42, 0.38, 0.9)
		var er: float = 2.2
		if bool(e.get("is_boss")):
			col = Color(1.0, 0.36, 0.22, 1.0)
			er = 4.6
		elif bool(e.get("is_elite")):
			col = Color(1.0, 0.74, 0.32, 1.0)
			er = 3.4
		draw_circle(c + rel, er, col)
		drawn += 1

	# ---- 掉落的招募令（石碑碎裂后会留在地上，雷达同样指引）
	var token_pos: Vector2 = Vector2.INF
	if stele_pos == Vector2.INF:
		for p in game.get("pickups"):
			if is_instance_valid(p) and bool(p.get("alive")) and str(p.get("pickup_type")) == "relic":
				token_pos = p.global_position
				break

	# ---- 玩家标记
	draw_circle(c, 4.2, Color(0.86, 0.97, 1.0, 1.0), true, -1.0, true)
	draw_arc(c, 6.8, 0.0, TAU, 24, Color(0.55, 0.9, 1.0, 0.55), 1.4, true)

	# ---- 提示文字：招募令石碑的方位与距离
	var target: Vector2 = stele_pos if stele_pos != Vector2.INF else token_pos
	if target != Vector2.INF:
		var rel_t: Vector2 = target - pp
		var dist: float = rel_t.length()
		var dirn: Vector2 = rel_t / dist if dist > 0.001 else Vector2.ZERO
		var gold := Color(1.0, 0.82, 0.45, 1.0)
		var mp: Vector2 = c + dirn * minf(dist * scale_f, rr - 11.0)
		var pulse: float = 0.6 + 0.4 * sin(_pulse * 3.2)
		draw_circle(mp, 7.5 + pulse * 1.6, Color(gold.r, gold.g, gold.b, 0.16), true, -1.0, true)
		var d := PackedVector2Array([mp + Vector2(0.0, -6.0), mp + Vector2(5.0, 0.0), mp + Vector2(0.0, 6.0), mp + Vector2(-5.0, 0.0)])
		draw_colored_polygon(d, gold)
		var edge_pts := PackedVector2Array([d[0], d[1], d[2], d[3], d[0]])
		draw_polyline(edge_pts, Color(1.0, 0.96, 0.82, 0.95), 1.2)
		if dist * scale_f > rr - 11.0:
			# 超出雷达：外沿方向箭头
			var tip: Vector2 = c + dirn * (rr + 5.0)
			var side: Vector2 = dirn.orthogonal()
			var base: Vector2 = c + dirn * (rr - 2.0)
			draw_colored_polygon(PackedVector2Array([tip, base + side * 5.0, base - side * 5.0]), gold)
		var label_text: String = stele_name if stele_pos != Vector2.INF else "招募令"
		_draw_text("%s · %s" % [label_text, _dir_text(rel_t)], Vector2(PANEL_SIZE.x * 0.5, 178.0), 15, Color(1.0, 0.9, 0.7, 0.96))
		_draw_text("约 %d 步" % int(round(dist)), Vector2(PANEL_SIZE.x * 0.5, 195.0), 13, Color(0.82, 0.86, 0.84, 0.86))
	else:
		_draw_text("石碑已碎", Vector2(PANEL_SIZE.x * 0.5, 178.0), 15, Color(0.82, 0.86, 0.84, 0.9))
		_draw_text("招募令已得", Vector2(PANEL_SIZE.x * 0.5, 195.0), 13, Color(0.82, 0.86, 0.84, 0.7))


## 相对向量 → 八方位中文（屏幕坐标：y 向下为南）。
func _dir_text(rel: Vector2) -> String:
	var ang: float = atan2(rel.y, rel.x)
	var idx: int = int(round(ang / (PI / 4.0)))
	return ["东", "东南", "南", "西南", "西", "西北", "北", "东北"][posmod(idx, 8)]


func _draw_text(text: String, center_pos: Vector2, font_size: int, color: Color) -> void:
	var tw: float = BODY_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(BODY_FONT, Vector2(center_pos.x - tw * 0.5, center_pos.y + font_size * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
