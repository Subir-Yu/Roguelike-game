extends Control
## 触屏虚拟按键：左侧摇杆移动、右侧「绝技」大招、右上「心绪」「暂歇」。
##
## 只接管原始触屏事件（InputEventScreenTouch / ScreenDrag）与真实鼠标事件（忽略触屏模拟出的鼠标），
## 并通过 Input.action_press / action_release 注入移动轴，因此不依赖焦点或 Control 的点击命中，
## 也不会遮挡 HUD 与战斗区域的其他输入。
## 坐标全部使用 1280x720 的设计分辨率（与 game.gd 的 VIEW_W / VIEW_H 一致）。

signal ultimate_pressed
signal dialogue_pressed
signal pause_pressed

const TITLE_FONT := preload("res://assets/fonts/MaShanZheng-Regular.ttf")
const BODY_FONT := preload("res://assets/fonts/ZCOOLXiaoWei-Regular.ttf")

const STICK_CENTER := Vector2(152.0, 560.0)
const STICK_RADIUS := 86.0
const STICK_GRAB_RADIUS := 156.0
const STICK_KNOB_RADIUS := 34.0
const STICK_TRAVEL := 68.0
const STICK_DEAD_ZONE := 0.16
const ULT_CENTER := Vector2(1134.0, 572.0)
const ULT_RADIUS := 82.0
const ULT_HIT_RADIUS := 100.0
## 右上角两枚小按钮：位于斩敌面板（18..124）下方，避开顶部计时/首领条与 toast。
const DIALOGUE_RECT := Rect2(1048.0, 132.0, 100.0, 44.0)
const PAUSE_RECT := Rect2(1156.0, 132.0, 100.0, 44.0)

const POINTER_NONE := -2
const POINTER_MOUSE := -1
const MOVE_ACTIONS := ["move_left", "move_right", "move_forward", "move_backward"]

var _stick_pointer: int = POINTER_NONE
var _stick_offset: Vector2 = Vector2.ZERO

var _ult_name: String = "绝技"
var _ult_ratio: float = 0.0
var _ult_ready: bool = false
var _ult_cooldown_left: float = 0.0
var _ult_cooldown_total: float = 1.0
var _ult_flash: float = 0.0
var _ult_flash_len: float = 0.16

var _dialog_flash: float = 0.0
var _pause_flash: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)
	set_process_input(true)


func _process(delta: float) -> void:
	var dirty := false
	if _ult_flash > 0.0:
		_ult_flash = maxf(0.0, _ult_flash - delta)
		dirty = true
	if _dialog_flash > 0.0:
		_dialog_flash = maxf(0.0, _dialog_flash - delta)
		dirty = true
	if _pause_flash > 0.0:
		_pause_flash = maxf(0.0, _pause_flash - delta)
		dirty = true
	if dirty:
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		release_all()
	elif what == NOTIFICATION_EXIT_TREE:
		release_all()


## 更新大招按钮显示（由 game.gd 的 _refresh_hud 每帧调用）。
func set_ult_state(ult_name: String, ratio: float, ready: bool, cooldown_left: float, cooldown_total: float) -> void:
	var r := clampf(ratio, 0.0, 1.0)
	var cd := maxf(0.0, cooldown_left)
	var total := maxf(0.001, cooldown_total)
	var changed: bool = ult_name != _ult_name \
		or ready != _ult_ready \
		or absf(r - _ult_ratio) > 0.002 \
		or absf(cd - _ult_cooldown_left) > 0.08 \
		or (cd > 0.0 and absf(total - _ult_cooldown_total) > 0.08)
	if not changed:
		return
	_ult_name = ult_name
	_ult_ratio = r
	_ult_ready = ready
	_ult_cooldown_left = cd
	_ult_cooldown_total = total
	queue_redraw()


## 松开所有虚拟按键（暂停、对话、升级、切后台、竖屏提示时调用）。
func release_all() -> void:
	if _stick_pointer != POINTER_NONE or _stick_offset != Vector2.ZERO:
		_stick_pointer = POINTER_NONE
		_stick_offset = Vector2.ZERO
		for action in MOVE_ACTIONS:
			Input.action_release(action)
		queue_redraw()
	_ult_flash = 0.0
	_dialog_flash = 0.0
	_pause_flash = 0.0


## 当前摇杆的移动向量（-1..1，已过死区），供测试与调试读取。
func stick_vector() -> Vector2:
	return _stick_offset / STICK_TRAVEL


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_handle_press(st.index, st.position)
		else:
			_handle_release(st.index)
		accept_event()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _stick_pointer:
			_update_stick(sd.position)
		accept_event()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		# device == -1 是触屏模拟出的鼠标事件，真实触屏已在上面处理，避免双触发。
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_handle_press(POINTER_MOUSE, mb.position)
			else:
				_handle_release(POINTER_MOUSE)
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _stick_pointer == POINTER_MOUSE:
			_update_stick(mm.position)
			accept_event()


func _handle_press(pointer: int, pos: Vector2) -> void:
	# 摇杆：左下区域的大圆形热区，支持按住后拖动与多点触控（另一根手指同时按大招）。
	if _stick_pointer == POINTER_NONE and pos.distance_to(STICK_CENTER) <= STICK_GRAB_RADIUS:
		_stick_pointer = pointer
		_update_stick(pos)
		return
	if pos.distance_to(ULT_CENTER) <= ULT_HIT_RADIUS:
		_ult_flash = _ult_flash_len
		queue_redraw()
		ultimate_pressed.emit()
		return
	if DIALOGUE_RECT.grow(6.0).has_point(pos):
		_dialog_flash = 0.14
		queue_redraw()
		dialogue_pressed.emit()
		return
	if PAUSE_RECT.grow(6.0).has_point(pos):
		_pause_flash = 0.14
		queue_redraw()
		pause_pressed.emit()
		return


func _handle_release(pointer: int) -> void:
	if _stick_pointer == pointer:
		_stick_pointer = POINTER_NONE
		_stick_offset = Vector2.ZERO
		for action in MOVE_ACTIONS:
			Input.action_release(action)
		queue_redraw()


func _update_stick(pos: Vector2) -> void:
	var offset := pos - STICK_CENTER
	if offset.length() > STICK_TRAVEL:
		offset = offset.normalized() * STICK_TRAVEL
	_stick_offset = offset
	var v := offset / STICK_TRAVEL
	var mag := v.length()
	if mag < STICK_DEAD_ZONE:
		v = Vector2.ZERO
	else:
		# 死区外重新映射到 0..1，轻推也能慢走。
		var scaled := clampf((mag - STICK_DEAD_ZONE) / (1.0 - STICK_DEAD_ZONE), 0.0, 1.0)
		v = v.normalized() * scaled
	_set_action("move_left", maxf(0.0, -v.x))
	_set_action("move_right", maxf(0.0, v.x))
	_set_action("move_forward", maxf(0.0, -v.y))
	_set_action("move_backward", maxf(0.0, v.y))
	queue_redraw()


func _set_action(action: String, strength: float) -> void:
	if strength > 0.001:
		Input.action_press(action, minf(1.0, strength))
	else:
		Input.action_release(action)


# ---------------------------------------------------------------- 绘制

func _draw() -> void:
	_draw_stick()
	_draw_ult()
	_draw_small_button(DIALOGUE_RECT, "心绪", _dialog_flash)
	_draw_small_button(PAUSE_RECT, "暂歇", _pause_flash)


func _draw_stick() -> void:
	# 外圈与底盘
	draw_circle(STICK_CENTER, STICK_RADIUS + 5.0, Color(0.02, 0.03, 0.05, 0.24), true, -1.0, true)
	draw_circle(STICK_CENTER, STICK_RADIUS, Color(0.055, 0.095, 0.14, 0.50), true, -1.0, true)
	draw_arc(STICK_CENTER, STICK_RADIUS, 0.0, TAU, 56, Color(0.85, 0.72, 0.50, 0.62), 2.5, true)
	draw_arc(STICK_CENTER, STICK_RADIUS * 0.55, 0.0, TAU, 40, Color(0.85, 0.72, 0.50, 0.22), 1.5, true)
	# 四向刻度
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(STICK_CENTER + dir * (STICK_RADIUS * 0.70), STICK_CENTER + dir * (STICK_RADIUS * 0.86), Color(0.90, 0.80, 0.60, 0.50), 2.0, true)
	# 摇杆头
	var knob := STICK_CENTER + _stick_offset
	draw_circle(knob, STICK_KNOB_RADIUS + 4.0, Color(0.0, 0.0, 0.0, 0.26), true, -1.0, true)
	var knob_fill := Color(0.84, 0.71, 0.47, 0.88) if _stick_pointer != POINTER_NONE else Color(0.62, 0.54, 0.40, 0.78)
	draw_circle(knob, STICK_KNOB_RADIUS, knob_fill, true, -1.0, true)
	draw_arc(knob, STICK_KNOB_RADIUS, 0.0, TAU, 36, Color(1.0, 0.93, 0.78, 0.85), 2.0, true)
	# 标注
	_draw_centered(BODY_FONT, "移 动", Vector2(STICK_CENTER.x, STICK_CENTER.y + STICK_RADIUS + 20.0), 16, Color(0.88, 0.82, 0.70, 0.78), 2)


func _draw_ult() -> void:
	var fill := Color(0.34, 0.23, 0.10, 0.84) if _ult_ready else Color(0.055, 0.095, 0.14, 0.62)
	var border := Color(1.0, 0.87, 0.58, 0.96) if _ult_ready else Color(0.85, 0.72, 0.50, 0.62)
	draw_circle(ULT_CENTER, ULT_RADIUS + 5.0, Color(0.02, 0.03, 0.05, 0.24), true, -1.0, true)
	draw_circle(ULT_CENTER, ULT_RADIUS, fill, true, -1.0, true)
	if _ult_flash > 0.0:
		draw_circle(ULT_CENTER, ULT_RADIUS, Color(1.0, 0.86, 0.56, 0.28 * (_ult_flash / _ult_flash_len)), true, -1.0, true)
	draw_arc(ULT_CENTER, ULT_RADIUS, 0.0, TAU, 56, border, 3.0, true)
	# 蓄势 / 余韵环
	var ring_r := ULT_RADIUS - 8.0
	draw_arc(ULT_CENTER, ring_r, 0.0, TAU, 56, Color(0.85, 0.72, 0.50, 0.18), 5.0, true)
	if _ult_cooldown_left > 0.0:
		var frac := clampf(_ult_cooldown_left / _ult_cooldown_total, 0.0, 1.0)
		draw_arc(ULT_CENTER, ring_r, -PI * 0.5, -PI * 0.5 + TAU * frac, 56, Color(0.62, 0.55, 0.45, 0.80), 5.0, true)
	elif _ult_ratio > 0.001:
		draw_arc(ULT_CENTER, ring_r, -PI * 0.5, -PI * 0.5 + TAU * _ult_ratio, 56, Color("#ffd36b") if _ult_ready else Color("#c9a25e"), 5.0, true)
	# 技能名与状态
	_draw_centered(TITLE_FONT, _ult_name, Vector2(ULT_CENTER.x, ULT_CENTER.y - 8.0), 28, Color(1.0, 0.92, 0.74, 0.98), 3)
	var status := ""
	var status_color := Color(0.85, 0.80, 0.70, 0.90)
	if _ult_ready:
		status = "已就绪"
		status_color = Color("#ffe7a8")
	elif _ult_cooldown_left > 0.0:
		status = "余韵 %d 秒" % int(ceil(_ult_cooldown_left))
		status_color = Color("#c7a97a")
	else:
		status = "蓄势 %d%%" % int(round(_ult_ratio * 100.0))
	_draw_centered(BODY_FONT, status, Vector2(ULT_CENTER.x, ULT_CENTER.y + 26.0), 17, status_color, 2)


func _draw_small_button(rect: Rect2, text: String, flash: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.095, 0.14, 0.80)
	if flash > 0.0:
		sb.bg_color = Color(0.30, 0.22, 0.11, 0.92)
	sb.border_color = Color(0.85, 0.72, 0.50, 0.66)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	draw_style_box(sb, rect)
	_draw_centered(BODY_FONT, text, rect.get_center(), 19, Color(0.94, 0.89, 0.78, 0.96), 2)


func _draw_centered(font: Font, text: String, center: Vector2, font_size: int, color: Color, outline: int = 0) -> void:
	var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var ascent: float = font.get_ascent(font_size)
	var descent: float = font.get_descent(font_size)
	var pos := Vector2(center.x - width * 0.5, center.y + (ascent - descent) * 0.5)
	if outline > 0:
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline, Color(0.02, 0.03, 0.05, 0.92))
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
