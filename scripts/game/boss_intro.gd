class_name BossIntro
extends Control
## 全屏 Boss 登场演出：顶部大字从上方落入，底部 AI 半身立绘自下升起。
## 画面分成上下两段，中间留出足够宽的空白带，让屏幕中央的主角始终可见；
## 纯展示层，不拦截输入、不改对局状态。由 Game 在 RUNNING 状态下驱动 advance()。

signal impact
signal finished

const VIEW_SIZE := Vector2(1280.0, 720.0)
## 顶部横幅的底边（含渐隐）；以下到 PORTRAIT_REST_Y 为留给主角的空白带。
const TOP_BAND_BOTTOM := 232.0
## 立绘静止时的顶边；立绘 560x560，下沿伸出屏幕，实际可见约 278px。
const PORTRAIT_REST_Y := 442.0
const PORTRAIT_START_Y := 748.0
const PORTRAIT_SIZE := 560.0
const DURATION := 3.6
const FADE_OUT_TIME := 0.55
const PORTRAIT_RISE_START := 0.30
const PORTRAIT_RISE_TIME := 0.64
const PORTRAIT_LAND_TIME := PORTRAIT_RISE_START + PORTRAIT_RISE_TIME
const IMPACT_SHAKE := 0.38

const NAME_FONT_SIZE := 104
const NAME_GAP := 10.0
const NAME_BASELINE_Y := 176.0
const NAME_DROP_START := 0.08
const NAME_DROP_STAGGER := 0.055
const NAME_DROP_TIME := 0.38
const NAME_DROP_HEIGHT := 190.0
const TAG_BASELINE_Y := 62.0
const SUB_BASELINE_Y := 220.0
const SUBTITLE_TEXT := "红影涨满前，先离开预警圈。"

const TITLE_FONT: Font = preload("res://assets/fonts/MaShanZheng-Regular.ttf")
const UI_FONT: Font = preload("res://assets/fonts/ZCOOLXiaoWei-Regular.ttf")
const INK := Color(0.015, 0.011, 0.02, 1.0)

var _active: bool = false
var _time: float = 0.0
var _boss_name: String = ""
var _texture: Texture2D = null
var _is_final: bool = false
var _accent: Color = Color("#ffc46b")
var _char_widths: PackedFloat32Array = PackedFloat32Array()
var _name_total_width: float = 0.0
var _motes: Array = []
var _impact_sent: bool = false
var _finished_sent: bool = false


func _ready() -> void:
	position = Vector2.ZERO
	size = VIEW_SIZE
	custom_minimum_size = VIEW_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	visible = false
	set_process(false)


func start(boss_name: String, portrait: Texture2D, final_boss: bool, accent: Color) -> void:
	_boss_name = boss_name.strip_edges()
	_texture = portrait
	_is_final = final_boss
	_accent = accent
	_char_widths = PackedFloat32Array()
	_name_total_width = 0.0
	for i in range(_boss_name.length()):
		var w: float = TITLE_FONT.get_string_size(_boss_name.substr(i, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT_SIZE).x
		_char_widths.append(w)
		_name_total_width += w
	if _boss_name.length() > 1:
		_name_total_width += NAME_GAP * float(_boss_name.length() - 1)
	_build_motes()
	_time = 0.0
	_active = true
	_impact_sent = false
	_finished_sent = false
	modulate.a = 1.0
	visible = true
	queue_redraw()


func _build_motes() -> void:
	_motes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x51A7 + (hash(_boss_name) & 0xFFFF)
	for i in range(26):
		_motes.append({
			"x": rng.randf_range(80.0, 1200.0),
			"rise": rng.randf_range(0.10, 0.19),
			"phase": rng.randf_range(0.0, 1.0),
			"sway": rng.randf_range(8.0, 30.0),
			"sway_speed": rng.randf_range(0.8, 2.2),
			"size": rng.randf_range(1.2, 3.2),
			"warm": rng.randf(),
		})


func advance(delta: float) -> void:
	if not _active:
		return
	_time = minf(_time + maxf(delta, 0.0), DURATION + 0.001)
	if not _impact_sent and _time >= PORTRAIT_LAND_TIME:
		_impact_sent = true
		impact.emit()
	if _time >= DURATION:
		_finish()
		return
	if _time > DURATION - FADE_OUT_TIME:
		modulate.a = clampf((DURATION - _time) / FADE_OUT_TIME, 0.0, 1.0)
	else:
		modulate.a = 1.0
	queue_redraw()


func stop() -> void:
	if _active or visible:
		_finish()


func _finish() -> void:
	_active = false
	_time = DURATION
	visible = false
	modulate.a = 1.0
	if not _finished_sent:
		_finished_sent = true
		finished.emit()


func is_playing() -> bool:
	return _active


func get_time() -> float:
	return _time


func get_boss_name() -> String:
	return _boss_name


func get_tag_text() -> String:
	return "最 终 决 战" if _is_final else "强 敌 现 身"


func get_accent() -> Color:
	return _accent


func get_name_total_width() -> float:
	return _name_total_width


## 顶部横幅之下的空带；Boss 名字贴在横幅内，立绘始终在其下方。
func get_clear_band() -> Rect2:
	return Rect2(0.0, TOP_BAND_BOTTOM, VIEW_SIZE.x, PORTRAIT_REST_Y - TOP_BAND_BOTTOM)


## 当前（或静止时）的立绘矩形，供布局测试与采集脚本读取。
func get_portrait_rect() -> Rect2:
	var top_y: float = PORTRAIT_REST_Y
	if _active:
		var rise_u: float = clampf((_time - PORTRAIT_RISE_START) / PORTRAIT_RISE_TIME, 0.0, 1.0)
		var rise: float = _ease_out_back(rise_u, 0.7)
		top_y = lerpf(PORTRAIT_START_Y, PORTRAIT_REST_Y, rise)
		var after: float = maxf(0.0, _time - PORTRAIT_LAND_TIME)
		top_y += sin(after * 2.1) * 3.0 * smoothstep(0.0, 0.4, after)
	return Rect2(VIEW_SIZE.x * 0.5 - PORTRAIT_SIZE * 0.5, top_y, PORTRAIT_SIZE, PORTRAIT_SIZE)


func _ease_out_cubic(u: float) -> float:
	var v: float = clampf(u, 0.0, 1.0)
	return 1.0 - pow(1.0 - v, 3.0)


func _ease_out_back(u: float, overshoot: float) -> float:
	var v: float = clampf(u, 0.0, 1.0)
	var c1: float = overshoot * 1.70158
	var c3: float = c1 + 1.0
	return 1.0 + c3 * pow(v - 1.0, 3.0) + c1 * pow(v - 1.0, 2.0)


func _with_a(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, clampf(a, 0.0, 1.0))


func _draw_hgrad(rect: Rect2, left: Color, right: Color) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	draw_polygon(
		PackedVector2Array([
			rect.position,
			Vector2(rect.end.x, rect.position.y),
			rect.end,
			Vector2(rect.position.x, rect.end.y),
		]),
		PackedColorArray([left, right, right, left])
	)


func _draw_vgrad(rect: Rect2, top: Color, bottom: Color) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	draw_polygon(
		PackedVector2Array([
			rect.position,
			Vector2(rect.end.x, rect.position.y),
			rect.end,
			Vector2(rect.position.x, rect.end.y),
		]),
		PackedColorArray([top, top, bottom, bottom])
	)


func _draw() -> void:
	if not _active:
		return
	var t: float = _time
	_draw_bottom(t)
	_draw_top(t)
	_draw_motes(t)


# ----------------------------------------------------------------- bottom: portrait
func _draw_bottom(t: float) -> void:
	var reveal: float = smoothstep(0.08, 0.52, t)
	if reveal <= 0.001:
		return
	# 底部暗角：从立绘静止顶边上方起渐入，不侵入中央空带。
	var band_top: float = PORTRAIT_REST_Y - 12.0
	_draw_vgrad(
		Rect2(0.0, band_top, VIEW_SIZE.x, VIEW_SIZE.y - band_top),
		_with_a(INK, 0.0),
		_with_a(Color(0.012, 0.009, 0.016, 1.0), 0.95 * reveal)
	)
	# 底部两角左右压暗，让立绘边缘融入夜色。
	_draw_hgrad(
		Rect2(0.0, PORTRAIT_REST_Y, 360.0, VIEW_SIZE.y - PORTRAIT_REST_Y),
		_with_a(INK, 0.72 * reveal),
		_with_a(INK, 0.0)
	)
	_draw_hgrad(
		Rect2(920.0, PORTRAIT_REST_Y, 360.0, VIEW_SIZE.y - PORTRAIT_REST_Y),
		_with_a(INK, 0.0),
		_with_a(INK, 0.72 * reveal)
	)
	# 贴底的一条主题色微光。
	draw_rect(Rect2(0.0, VIEW_SIZE.y - 3.0, VIEW_SIZE.x, 2.0), _with_a(_accent, 0.30 * reveal))

	var aura_in: float = smoothstep(0.18, 0.60, t)
	# 立绘背后的椭圆能量场：只落在底带内。
	if aura_in > 0.001:
		var pulse: float = 0.85 + 0.15 * sin(t * 2.4)
		draw_set_transform(Vector2(640.0, 670.0), 0.0, Vector2(1.26, 0.72))
		for i in range(16):
			var rr: float = 252.0 - float(i) * 15.0
			draw_circle(Vector2.ZERO, rr, _with_a(_accent, 0.017 * aura_in * pulse))
		draw_arc(Vector2.ZERO, 254.0, 0.0, TAU, 72, _with_a(_accent, 0.34 * aura_in), 3.5, true)
		draw_arc(Vector2.ZERO, 238.0, 0.0, TAU, 72, _with_a(Color(1.0, 0.86, 0.62, 1.0), 0.24 * aura_in), 1.5, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 立绘两侧展开的斜向笔锋（像展开的双翼，大部分被立绘遮住，只露出两翼）。
	var slash_u: float = clampf((t - 0.20) / 0.42, 0.0, 1.0)
	if slash_u > 0.001:
		var s: float = _ease_out_cubic(slash_u)
		for side in [-1.0, 1.0]:
			var k: float = side
			var p_top_out := Vector2(640.0 + k * 680.0, 655.0)
			var p_bot_out := Vector2(640.0 + k * 690.0, 737.0)
			var pts := PackedVector2Array([
				Vector2(640.0, 596.0).lerp(p_top_out, s),
				Vector2(640.0, 596.0),
				Vector2(640.0, 642.0),
				Vector2(640.0, 642.0).lerp(p_bot_out, s),
			])
			draw_colored_polygon(pts, _with_a(_accent, 0.50 * s))
			var hi := PackedVector2Array([
				Vector2(640.0, 594.0).lerp(p_top_out + Vector2(0.0, -5.0), s),
				p_top_out + Vector2(0.0, -1.0),
				p_top_out + Vector2(0.0, 4.0),
				Vector2(640.0, 600.0),
			])
			if s > 0.05:
				draw_colored_polygon(hi, _with_a(Color(1.0, 0.88, 0.66, 1.0), 0.42 * s))
		# 反向细笔锋，增加交叉的层次。
		var s2: float = clampf((t - 0.32) / 0.42, 0.0, 1.0)
		if s2 > 0.001:
			var e2: float = _ease_out_cubic(s2)
			for side in [-1.0, 1.0]:
				var k2: float = side
				var a_pt := Vector2(640.0 + k2 * 680.0, 505.0)
				var b_pt := Vector2(640.0 + k2 * 680.0, 532.0)
				draw_colored_polygon(
					PackedVector2Array([
						Vector2(640.0, 552.0).lerp(a_pt, e2),
						Vector2(640.0, 552.0),
						Vector2(640.0, 565.0),
						Vector2(640.0, 565.0).lerp(b_pt, e2),
					]),
					_with_a(_accent.lightened(0.18), 0.26 * e2)
				)

	# 落位冲击波：从立绘身后扩散，只露在两侧。
	var impact_age: float = t - PORTRAIT_LAND_TIME
	if impact_age >= 0.0 and impact_age <= 0.62:
		var ip: float = clampf(impact_age / 0.62, 0.0, 1.0)
		var er: float = lerpf(250.0, 600.0, _ease_out_cubic(ip))
		draw_set_transform(Vector2(640.0, 675.0), 0.0, Vector2(1.24, 0.68))
		draw_arc(Vector2.ZERO, er, 0.0, TAU, 80, _with_a(Color(1.0, 0.86, 0.64, 1.0), 0.68 * (1.0 - ip)), lerpf(8.0, 1.5, ip), true)
		draw_arc(Vector2.ZERO, er * 0.80, 0.0, TAU, 80, _with_a(_accent, 0.30 * (1.0 - ip)), lerpf(4.0, 1.0, ip), true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 主角立绘：自下而上滑入并轻微回弹，稳定后缓慢呼吸浮动。
	if _texture != null and t >= PORTRAIT_RISE_START:
		var rect: Rect2 = get_portrait_rect()
		draw_texture_rect(_texture, rect, false)
		# 把方形画框的左 / 上 / 右边缘溶进墨色，避免露出硬边。
		var ink_full: Color = _with_a(Color(0.012, 0.009, 0.018, 1.0), 0.97)
		var ink_clear: Color = _with_a(Color(0.012, 0.009, 0.018, 1.0), 0.0)
		_draw_hgrad(Rect2(rect.position.x, rect.position.y, 62.0, rect.size.y), ink_full, ink_clear)
		_draw_hgrad(Rect2(rect.position.x + rect.size.x - 62.0, rect.position.y, 62.0, rect.size.y), ink_clear, ink_full)
		_draw_vgrad(Rect2(rect.position.x, rect.position.y, rect.size.x, 46.0), ink_full, ink_clear)
		# 立绘底部的暗雾与整块底带的墨色接合。
		_draw_vgrad(
			Rect2(rect.position.x, VIEW_SIZE.y - 78.0, rect.size.x, 78.0),
			_with_a(Color(0.012, 0.009, 0.016, 1.0), 0.0),
			_with_a(Color(0.012, 0.009, 0.016, 1.0), 0.96)
		)
		# 落位时横贯画面的金线闪光。
		if impact_age >= 0.0 and impact_age <= 0.30:
			var fp: float = impact_age / 0.30
			var fw: float = VIEW_SIZE.x * _ease_out_cubic(fp)
			draw_rect(
				Rect2(640.0 - fw * 0.5, PORTRAIT_REST_Y + 1.0, fw, 2.5),
				_with_a(Color(1.0, 0.9, 0.72, 1.0), 0.85 * (1.0 - fp))
			)


# ----------------------------------------------------------------- top: name banner
func _draw_top(t: float) -> void:
	var drop_u: float = _ease_out_cubic(clampf((t - 0.02) / 0.46, 0.0, 1.0))
	if drop_u <= 0.001:
		return
	var by: float = lerpf(-258.0, 0.0, drop_u)
	# 墨色横幅自上方垂落，到底边渐隐。
	_draw_vgrad(
		Rect2(0.0, by, VIEW_SIZE.x, TOP_BAND_BOTTOM),
		Color(0.012, 0.009, 0.018, 0.97),
		Color(0.012, 0.009, 0.018, 0.0)
	)
	_draw_hgrad(
		Rect2(0.0, by, 360.0, 200.0),
		Color(0.008, 0.006, 0.012, 0.72),
		Color(0.008, 0.006, 0.012, 0.0)
	)
	_draw_hgrad(
		Rect2(920.0, by, 360.0, 200.0),
		Color(0.008, 0.006, 0.012, 0.0),
		Color(0.008, 0.006, 0.012, 0.72)
	)
	draw_rect(Rect2(0.0, by + 10.0, VIEW_SIZE.x, 1.0), _with_a(Color(1.0, 0.86, 0.62, 1.0), 0.20 * drop_u))
	# 顶端居中的小菱形饰件。
	var dc := Vector2(640.0, by + 10.5)
	draw_colored_polygon(
		PackedVector2Array([dc + Vector2(0, -5), dc + Vector2(7, 0), dc + Vector2(0, 5), dc + Vector2(-7, 0)]),
		_with_a(_accent, 0.8)
	)

	# 名字背后斜向扫开的主题色笔锋。
	var slash_u: float = clampf((t - 0.10) / 0.42, 0.0, 1.0)
	if slash_u > 0.001:
		var sw: float = _ease_out_cubic(slash_u)
		draw_set_transform(Vector2(640.0, by + 132.0), -0.018, Vector2(sw, 1.0))
		draw_colored_polygon(
			PackedVector2Array([
				Vector2(-700, -24), Vector2(680, -35), Vector2(722, 12), Vector2(-652, 30),
			]),
			_with_a(_accent, 0.50 * slash_u)
		)
		draw_colored_polygon(
			PackedVector2Array([
				Vector2(-615, -9), Vector2(592, -17), Vector2(618, 1), Vector2(-582, 10),
			]),
			_with_a(Color(1.0, 0.86, 0.62, 1.0), 0.36 * slash_u)
		)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# 标签：强敌现身 / 最终决战，两侧金线向外生长。
	var tag_u: float = clampf((t - 0.22) / 0.30, 0.0, 1.0)
	var tag_a: float = smoothstep(0.0, 1.0, tag_u)
	if tag_a > 0.001:
		var tag_text: String = get_tag_text()
		var tag_color: Color = Color("#ffb59b") if _is_final else Color("#ffd796")
		var fs: int = 20
		var tw: float = UI_FONT.get_string_size(tag_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var ty: float = by + TAG_BASELINE_Y + (1.0 - _ease_out_cubic(tag_u)) * 14.0
		var line_u: float = _ease_out_cubic(clampf((t - 0.22) / 0.42, 0.0, 1.0))
		for side in [-1.0, 1.0]:
			var x0: float = 640.0 + side * (tw * 0.5 + 24.0)
			var x1: float = x0 + side * 96.0 * line_u
			draw_line(Vector2(x0, ty - 7.0), Vector2(x1, ty - 7.0), _with_a(tag_color, 0.75 * tag_a), 2.0, true)
			var ld := Vector2(x1, ty - 7.0)
			draw_colored_polygon(
				PackedVector2Array([ld + Vector2(0, -4.5), ld + Vector2(4.5, 0), ld + Vector2(0, 4.5), ld + Vector2(-4.5, 0)]),
				_with_a(tag_color, tag_a)
			)
		draw_string_outline(UI_FONT, Vector2(0.0, ty), tag_text, HORIZONTAL_ALIGNMENT_CENTER, VIEW_SIZE.x, fs, 5, Color(0.03, 0.02, 0.025, 0.9 * tag_a))
		draw_string(UI_FONT, Vector2(0.0, ty), tag_text, HORIZONTAL_ALIGNMENT_CENTER, VIEW_SIZE.x, fs, _with_a(tag_color, tag_a))

	# 大字：逐字自上坠入，带笔锋朱砂影 + 暖金描边。
	if not _boss_name.is_empty():
		_draw_boss_name(t, by)

	# 副标题：招式口诀提示，淡入并轻微上浮。
	var sub_u: float = clampf((t - 0.52) / 0.26, 0.0, 1.0)
	var sub_a: float = smoothstep(0.0, 1.0, sub_u)
	if sub_a > 0.001:
		var sy: float = by + SUB_BASELINE_Y + (1.0 - _ease_out_cubic(sub_u)) * 8.0
		draw_string_outline(UI_FONT, Vector2(0.0, sy), SUBTITLE_TEXT, HORIZONTAL_ALIGNMENT_CENTER, VIEW_SIZE.x, 16, 4, Color(0.03, 0.02, 0.03, 0.86 * sub_a))
		draw_string(UI_FONT, Vector2(0.0, sy), SUBTITLE_TEXT, HORIZONTAL_ALIGNMENT_CENTER, VIEW_SIZE.x, 16, Color(0.93, 0.85, 0.73, 0.95 * sub_a))


func _draw_boss_name(t: float, by: float) -> void:
	var x: float = 640.0 - _name_total_width * 0.5
	for i in range(_boss_name.length()):
		var ch: String = _boss_name.substr(i, 1)
		var w: float = _char_widths[i]
		var sfx_start: float = NAME_DROP_START + NAME_DROP_STAGGER * float(i)
		var cu: float = clampf((t - sfx_start) / NAME_DROP_TIME, 0.0, 1.0)
		if cu > 0.001:
			var e: float = _ease_out_back(cu, 1.35)
			var drop: float = (1.0 - e) * -NAME_DROP_HEIGHT
			var a: float = clampf(cu * 3.2, 0.0, 1.0)
			var landed_at: float = sfx_start + NAME_DROP_TIME
			var after: float = maxf(0.0, t - landed_at)
			var bob: float = sin(after * 2.2 + float(i) * 0.3) * 1.5 * smoothstep(0.0, 0.45, after)
			var base: float = by + NAME_BASELINE_Y + drop + bob
			var rot: float = lerp(-0.16, 0.0, _ease_out_cubic(cu))
			var sc: float = lerp(1.34, 1.0, _ease_out_cubic(cu))
			var cx: float = x + w * 0.5
			draw_set_transform(Vector2(cx, base), rot, Vector2(sc, sc))
			var glow: float = 0.30 + 0.08 * sin(t * 2.2 + float(i) * 0.5)
			draw_string_outline(TITLE_FONT, Vector2(-w * 0.5, 0.0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT_SIZE, 17, _with_a(_accent, glow * a))
			draw_string_outline(TITLE_FONT, Vector2(-w * 0.5, 0.0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT_SIZE, 9, Color(0.035, 0.018, 0.024, 0.97 * a))
			draw_string(TITLE_FONT, Vector2(-w * 0.5 + 4.0, 5.0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT_SIZE, Color(0.28, 0.055, 0.035, 0.86 * a))
			draw_string(TITLE_FONT, Vector2(-w * 0.5, 0.0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT_SIZE, Color(1.0, 0.93, 0.78, a))
		x += w + NAME_GAP
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 名字下方一道逐渐展开的金色细线，托住标题。
	var underline_u: float = clampf((t - 0.34) / 0.42, 0.0, 1.0)
	if underline_u > 0.001:
		var ue: float = _ease_out_cubic(underline_u)
		var half: float = (_name_total_width * 0.5 + 34.0) * ue
		var uy: float = by + NAME_BASELINE_Y + 14.0
		_draw_hgrad(
			Rect2(640.0 - half, uy, half, 1.5),
			_with_a(Color(1.0, 0.85, 0.62, 1.0), 0.0),
			_with_a(Color(1.0, 0.85, 0.62, 1.0), 0.65)
		)
		_draw_hgrad(
			Rect2(640.0, uy, half, 1.5),
			_with_a(Color(1.0, 0.85, 0.62, 1.0), 0.65),
			_with_a(Color(1.0, 0.85, 0.62, 1.0), 0.0)
		)


# ----------------------------------------------------------------- foreground motes
func _draw_motes(t: float) -> void:
	var reveal: float = smoothstep(0.28, 0.75, t)
	if reveal <= 0.001:
		return
	for m in _motes:
		var age: float = fposmod(t * float(m["rise"]) + float(m["phase"]), 1.0)
		var mx: float = float(m["x"]) + sin(t * float(m["sway_speed"]) + float(m["phase"]) * TAU) * float(m["sway"])
		# 只落在底带 [442, 724] 内，绝不越过中央空带。
		var my: float = 724.0 - age * 282.0
		var a: float = pow(sin(age * PI), 2.0) * reveal * 0.62
		if a <= 0.012:
			continue
		var warm: bool = float(m["warm"]) > 0.42
		var col: Color = Color(1.0, 0.82, 0.48, a) if warm else _with_a(_accent.lightened(0.28), a)
		var r: float = float(m["size"])
		draw_circle(Vector2(mx, my), r, col)
		if r > 2.35:
			draw_line(Vector2(mx - r * 2.2, my), Vector2(mx + r * 2.2, my), _with_a(col, a * 0.55), 1.0, true)
			draw_line(Vector2(mx, my - r * 2.2), Vector2(mx, my + r * 2.2), _with_a(col, a * 0.55), 1.0, true)
