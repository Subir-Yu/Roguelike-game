extends Control
## 孤刃长夜 — 主菜单
## 基于 Maaack/Godot-Game-Template 的目录与场景约定重构：
## 背景 / 标题 / 开始 / 修行阁 / 侠客录 / 江湖状态 / 关卡选择 / 成就信物 / 设置 / 退出
## 主界面只保留入口；魂火、金币、纪录与收集详情收进「江湖状态」浮层。

const GAME_SCENE := "res://scenes/game/game.tscn"
const SETTINGS_PATH := "user://mingyue_settings.cfg"
const AudioUI = preload("res://scripts/audio/audio_ui.gd")
const FONT_TITLE := preload("res://assets/fonts/MaShanZheng-Regular.ttf")
const FONT_BODY := preload("res://assets/fonts/ZCOOLXiaoWei-Regular.ttf")
const FONT_PIXEL := preload("res://assets/fonts/fusion-pixel-10px-zh_hans.ttf")

const C_GOLD := Color("#e8b866")
const C_PAPER := Color("#ece5d4")
const C_MUTED := Color("#a9b6bc")
const C_JADE := Color("#8fd4c5")
const C_WARN := Color("#e08b7a")
const C_COIN := Color("#ffd36b")
const C_CARD_BG := Color(0.035, 0.06, 0.093, 0.94)
const C_MUTED_TEXT := Color(0.66, 0.72, 0.75, 0.85)

var _settings: Dictionary = {"master": 85, "music": 80, "sfx": 85, "fullscreen": false}
var _settings_overlay: Control = null
var _settings_values: Dictionary = {}
var _study_overlay: Control = null
var _roster_overlay: Control = null
var _stages_overlay: Control = null
var _achievements_overlay: Control = null
var _status_overlay: Control = null
var _overlay_notice: String = ""
var _overlay_notice_ok: bool = true
var _stat_values: Dictionary = {}
var _fade_rect: ColorRect
var _transitioning: bool = false
var _web_gate: Control = null
var _web_gate_dismissed: bool = false
var _footer_credit: Label
var _start_button: Button
var _study_button: Button
var _roster_button: Button
var _stages_button: Button
var _achievements_button: Button
var _status_button: Button
var _options_button: Button
var _quit_button: Button
var _title_block: Control


func _ready() -> void:
	get_tree().paused = false
	_load_settings()
	_apply_settings()
	_build_ui()
	AudioDirector.start_menu_music()
	_play_intro()
	# 网页端浏览器要求一次用户手势才允许出声（AudioContext 初始为 suspended）：
	# loading 结束后先展示“点击进入”门，首次点击/轻触/按键既解锁音频，也正式揭开主界面。
	if TouchMode.is_web():
		_show_web_gate()


# ------------------------------------------------------------------ persistence
func _settings_path() -> String:
	# 测试 / 调试可用 MINGYUE_SETTINGS_PATH 指向隔离文件，避免覆盖玩家音量设置。
	var override_path := OS.get_environment("MINGYUE_SETTINGS_PATH")
	return override_path if not override_path.is_empty() else SETTINGS_PATH


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_settings_path()) == OK:
		for k in _settings.keys():
			_settings[k] = cfg.get_value("settings", k, _settings[k])


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	for k in _settings.keys():
		cfg.set_value("settings", k, _settings[k])
	cfg.save(_settings_path())


func _apply_settings() -> void:
	_set_bus("Master", float(_settings["master"]))
	_set_bus("Music", float(_settings["music"]))
	_set_bus("SFX", float(_settings["sfx"]))
	var want_fullscreen: bool = bool(_settings["fullscreen"])
	var is_fullscreen: bool = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if want_fullscreen != is_fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if want_fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


func _set_bus(bus_name: String, linear: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var v: float = clampf(linear / 100.0, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, v <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.001)))


# ------------------------------------------------------------------------ UI
func _label(text: String, size: int, color: Color, font: Font = null, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.9))
		l.add_theme_constant_override("outline_size", outline)
	return l


func _style(bg: Color, border: Color, radius: int = 6, border_w: int = 1, pad_h: int = 24, pad_v: int = 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s


func _make_button(text: String, primary: bool = false, width: float = 340.0, height: float = 54.0, compact: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, height)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var pad_h: int = 12 if compact else 22
	var pad_v: int = 6 if compact else 10
	if compact:
		b.add_theme_font_override("font", FONT_BODY)
		b.add_theme_font_size_override("font_size", 22)
	if primary:
		var n := _style(Color(0.44, 0.145, 0.17, 0.94), Color("#e8b866"), 6, 2, pad_h, pad_v)
		n.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
		n.shadow_size = 8
		n.shadow_offset = Vector2(0, 4)
		var h := _style(Color(0.58, 0.20, 0.22, 0.98), Color("#ffe2a6"), 6, 2, pad_h, pad_v)
		h.border_width_bottom = 3
		h.shadow_color = Color(0.9, 0.62, 0.3, 0.28)
		h.shadow_size = 12
		h.expand_margin_left = 2
		h.expand_margin_right = 2
		h.expand_margin_top = 2
		h.expand_margin_bottom = 2
		var p := _style(Color(0.34, 0.11, 0.14, 0.98), Color("#e8b866"), 6, 2, pad_h, pad_v)
		b.add_theme_stylebox_override("normal", n)
		b.add_theme_stylebox_override("hover", h)
		b.add_theme_stylebox_override("pressed", p)
		b.add_theme_stylebox_override("focus", h)
		b.add_theme_color_override("font_color", Color("#ffedc4"))
		b.add_theme_color_override("font_hover_color", Color("#fff8e8"))
		b.add_theme_color_override("font_focus_color", Color("#fff8e8"))
		b.add_theme_color_override("font_pressed_color", Color("#ffe2a6"))
	else:
		var n := _style(Color(0.035, 0.07, 0.105, 0.82), Color(0.62, 0.48, 0.3, 0.72), 6, 1, pad_h, pad_v)
		var h := _style(Color(0.075, 0.13, 0.18, 0.94), C_GOLD, 6, 1, pad_h, pad_v)
		h.border_width_left = 4
		h.expand_margin_left = 2
		h.expand_margin_right = 2
		h.expand_margin_top = 2
		h.expand_margin_bottom = 2
		var p := _style(Color(0.15, 0.09, 0.08, 0.96), C_GOLD, 6, 1, pad_h, pad_v)
		b.add_theme_stylebox_override("normal", n)
		b.add_theme_stylebox_override("hover", h)
		b.add_theme_stylebox_override("pressed", p)
		b.add_theme_stylebox_override("focus", h)
		b.add_theme_color_override("font_color", Color("#d8cfc0"))
		b.add_theme_color_override("font_hover_color", Color("#fff0cf"))
		b.add_theme_color_override("font_focus_color", Color("#fff0cf"))
		b.add_theme_color_override("font_pressed_color", C_GOLD)
	b.add_theme_stylebox_override("disabled", _style(Color(0.05, 0.066, 0.085, 0.86), Color(0.33, 0.34, 0.36, 0.55), 6, 1, pad_h, pad_v))
	b.add_theme_color_override("font_disabled_color", Color(0.50, 0.54, 0.57, 0.82))
	AudioUI.attach(b)
	return b


func _make_compact_button(text: String, width: float = 90.0, height: float = 34.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, height)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", FONT_BODY)
	b.add_theme_font_size_override("font_size", 17)
	var n := _style(Color(0.09, 0.14, 0.19, 0.95), Color(0.62, 0.5, 0.3, 0.85), 5, 1, 10, 4)
	var h := _style(Color(0.17, 0.25, 0.30, 0.98), C_GOLD, 5, 2, 10, 4)
	var p := _style(Color(0.32, 0.21, 0.12, 0.98), C_GOLD, 5, 2, 10, 4)
	var d := _style(Color(0.045, 0.06, 0.08, 0.85), Color(0.32, 0.34, 0.36, 0.55), 5, 1, 10, 4)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("focus", h)
	b.add_theme_stylebox_override("disabled", d)
	b.add_theme_color_override("font_color", Color("#f0dba8"))
	b.add_theme_color_override("font_hover_color", Color("#fff6e0"))
	b.add_theme_color_override("font_focus_color", Color("#fff6e0"))
	b.add_theme_color_override("font_pressed_color", C_GOLD)
	b.add_theme_color_override("font_disabled_color", Color(0.50, 0.54, 0.57, 0.82))
	AudioUI.attach(b)
	return b


## Data tables store colors as Color already; stay forgiving if a future entry uses a hex string.
func _cfg_color(cfg: Dictionary, fallback: Color) -> Color:
	var raw: Variant = cfg.get("color", null)
	if raw is Color:
		return raw
	if raw is String and not str(raw).is_empty():
		return Color(str(raw))
	return fallback


func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# ---- backdrop
	var backdrop := TextureRect.new()
	backdrop.name = "Backdrop"
	backdrop.texture = ArtRegistry.texture("ui/menu_backdrop", "res://assets/art/ui/menu_backdrop@4x.png")
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var shade := ColorRect.new()
	shade.name = "Shade"
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade_mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment() {\n\tfloat left = (1.0 - smoothstep(0.18, 0.64, UV.x)) * 0.90;\n\tfloat top = (1.0 - smoothstep(0.0, 0.22, UV.y)) * 0.30;\n\tfloat bottom = smoothstep(0.68, 1.0, UV.y) * 0.78;\n\tfloat a = clamp(max(left, max(top, bottom)), 0.0, 0.95);\n\tCOLOR = vec4(0.022, 0.042, 0.066, a);\n}\n"
	shade_mat.shader = sh
	shade.material = shade_mat
	add_child(shade)

	# ---- drifting golden motes
	var motes := CPUParticles2D.new()
	motes.name = "Motes"
	motes.amount = 34
	motes.lifetime = 10.0
	motes.preprocess = 8.0
	motes.texture = ArtRegistry.texture("vfx/glow", "res://assets/art/vfx/glow.png")
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = Vector2(600, 330)
	motes.position = Vector2(640, 360)
	motes.direction = Vector2(0.35, -1)
	motes.spread = 55.0
	motes.gravity = Vector2(-3, -6)
	motes.initial_velocity_min = 6.0
	motes.initial_velocity_max = 20.0
	motes.scale_amount_min = 0.025
	motes.scale_amount_max = 0.075
	motes.color = Color(1.0, 0.82, 0.5, 0.55)
	motes.color_ramp = _mote_ramp()
	add_child(motes)

	# ---- title block (absolute layout, anchored to left so window scaling stays sane)
	_title_block = Control.new()
	_title_block.position = Vector2(84, 52)
	_title_block.size = Vector2(640, 400)
	add_child(_title_block)

	var tag_row := HBoxContainer.new()
	tag_row.position = Vector2(4, 6)
	tag_row.add_theme_constant_override("separation", 12)
	_title_block.add_child(tag_row)
	var tag_bar := ColorRect.new()
	tag_bar.color = Color("#c8504a")
	tag_bar.custom_minimum_size = Vector2(4, 24)
	tag_row.add_child(tag_bar)
	var tag_label := _label("肉 鸽 动 作   •   山 林 割 草 生 存", 19, Color("#d9c8a7"))
	tag_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	tag_label.add_theme_constant_override("shadow_offset_x", 1)
	tag_label.add_theme_constant_override("shadow_offset_y", 2)
	tag_row.add_child(tag_label)

	var title := _label("孤刃长夜", 132, Color("#f5e0af"), FONT_TITLE, 12)
	title.position = Vector2(-4, 24)
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.62))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 8)
	title.add_theme_constant_override("shadow_outline_size", 10)
	_title_block.add_child(title)

	var sub := _label("自 此 山 河 无 归 客   •   一 刃 孤 明 照 血 衣", 23, Color("#d3c4a9"))
	sub.position = Vector2(8, 204)
	sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	sub.add_theme_constant_override("shadow_offset_y", 2)
	_title_block.add_child(sub)

	var line := ColorRect.new()
	line.position = Vector2(8, 248)
	line.size = Vector2(476, 2)
	line.color = Color(0.91, 0.72, 0.4, 0.62)
	_title_block.add_child(line)
	var gem := ColorRect.new()
	gem.position = Vector2(8, 244)
	gem.size = Vector2(10, 10)
	gem.rotation_degrees = 45.0
	gem.color = Color("#e8b866")
	_title_block.add_child(gem)

	var tagline := _label("对月挥刃，血月夜行。\n在漫山血衣的围猎里，活到天明。", 21, Color("#d8d3c7"))
	tagline.position = Vector2(8, 252)
	tagline.add_theme_constant_override("line_spacing", 8)
	tagline.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	tagline.add_theme_constant_override("shadow_offset_y", 2)
	_title_block.add_child(tagline)

	# ---- buttons
	var buttons := VBoxContainer.new()
	buttons.name = "MenuButtons"
	buttons.position = Vector2(88, 456)
	buttons.add_theme_constant_override("separation", 8)
	add_child(buttons)
	_start_button = _make_button("踏 入 长 夜   》", true, 340, 44)
	_start_button.pressed.connect(_on_start_pressed)
	buttons.add_child(_start_button)

	var nav := GridContainer.new()
	nav.name = "NavGrid"
	nav.columns = 2
	nav.add_theme_constant_override("h_separation", 10)
	nav.add_theme_constant_override("v_separation", 6)
	buttons.add_child(nav)
	_study_button = _make_button("修 行 阁", false, 164, 36, true)
	_study_button.name = "StudyButton"
	_study_button.tooltip_text = "以金币参悟绝学、淬炼大招的蓄力、伤害与范围。"
	_study_button.pressed.connect(_open_study)
	nav.add_child(_study_button)
	_roster_button = _make_button("侠 客 录", false, 164, 36, true)
	_roster_button.name = "RosterButton"
	_roster_button.tooltip_text = "解锁与选择出战的侠客，查看其属性与初始兵器。"
	_roster_button.pressed.connect(_open_roster)
	nav.add_child(_roster_button)
	_status_button = _make_button("江 湖 状 态", false, 164, 36, true)
	_status_button.name = "StatusButton"
	_status_button.tooltip_text = "查看魂火、金币、存活纪录、通关次数与收集进度。"
	_status_button.pressed.connect(_open_status)
	nav.add_child(_status_button)
	_stages_button = _make_button("关 卡 选 择", false, 164, 36, true)
	_stages_button.name = "StagesButton"
	_stages_button.tooltip_text = "选择下一局挑战的关卡：通关前一关方可解锁下一关。"
	_stages_button.pressed.connect(_open_stages)
	nav.add_child(_stages_button)
	_achievements_button = _make_button("成 就 信 物", false, 164, 36, true)
	_achievements_button.name = "AchievementsButton"
	_achievements_button.tooltip_text = "查看已得招募令与成就，以及尚未招募的侠客。"
	_achievements_button.pressed.connect(_open_achievements)
	nav.add_child(_achievements_button)
	_options_button = _make_button("江 湖 设 置", false, 164, 36, true)
	_options_button.name = "SettingsButton"
	_options_button.pressed.connect(_open_settings)
	nav.add_child(_options_button)
	_quit_button = _make_button("退 出 江 湖", false, 164, 36, true)
	_quit_button.name = "QuitButton"
	_quit_button.pressed.connect(_on_quit_pressed)
	nav.add_child(_quit_button)

	# ---- bottom strip
	var bottom_line := ColorRect.new()
	bottom_line.position = Vector2(84, 678)
	bottom_line.size = Vector2(1112, 1)
	bottom_line.color = Color(0.85, 0.7, 0.45, 0.22)
	add_child(bottom_line)

	_footer_credit = _label("项目基座  MAAACK / GODOT GAME TEMPLATE    •    美术  AGENT-SPRITE-FORGE    •    引擎  GODOT 4.8", 14, Color(0.75, 0.78, 0.78, 0.72))
	_footer_credit.position = Vector2(86, 683)
	add_child(_footer_credit)

	var hint := _label(TouchMode.hint_menu(), 16, Color(0.9, 0.84, 0.72, 0.78))
	hint.position = Vector2(700, 684)
	hint.size = Vector2(496, 24)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(hint)

	var version := _label("v0.1  •  血衣夜行", 16, Color(0.85, 0.68, 0.45, 0.9))
	version.position = Vector2(1090, 56)
	version.size = Vector2(110, 24)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(version)

	# ---- fade transition layer
	_fade_rect = ColorRect.new()
	_fade_rect.name = "Fade"
	_fade_rect.color = Color(0.01, 0.015, 0.025, 0.0)
	_fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_rect)

	# 网页端焦点先交给全屏“点击进入”门，等门淡出后再还给「踏入长夜」。
	if not TouchMode.is_web():
		_start_button.call_deferred("grab_focus")


func _mote_ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.85, 0.55, 0.0))
	g.add_point(0.22, Color(1, 0.85, 0.55, 0.85))
	g.add_point(0.72, Color(1, 0.72, 0.42, 0.65))
	g.set_color(g.get_point_count() - 1, Color(1, 0.65, 0.35, 0.0))
	return g


func _add_stat_chip(parent: HBoxContainer, caption: String, value: String, value_color: Color, tip: String, width: float = 172.0, height: float = 64.0) -> Label:
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(width, height)
	chip.tooltip_text = tip
	var sb := _style(Color(0.03, 0.06, 0.095, 0.76), Color(0.62, 0.48, 0.3, 0.55), 6, 1, 16, 8)
	chip.add_theme_stylebox_override("panel", sb)
	parent.add_child(chip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	chip.add_child(row)
	var cap := _label(caption, 15, Color("#a9b6bc"))
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cap)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	var val := _label(value, 25, value_color, FONT_PIXEL, 3)
	val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(val)
	return val


## Keeps the menu chips in sync with MetaProgression (called on build, overlay close and after purchases).
func _refresh_menu_stats() -> void:
	_set_stat_value("embers", str(MetaProgression.embers), C_GOLD)
	_set_stat_value("best_time", GameData.format_time(MetaProgression.best_time), C_PAPER)
	_set_stat_value("best_kills", str(MetaProgression.best_kills), C_PAPER)
	_set_stat_value("coins", str(MetaProgression.coins), C_COIN)
	_set_stat_value("stage", GameData.stage_name(MetaProgression.get_selected_stage()), C_JADE)
	_set_stat_value("total_runs", str(MetaProgression.total_runs), C_PAPER)
	_set_stat_value("victories", str(MetaProgression.victories), C_JADE)
	_set_stat_value("win_rate", _win_rate_text(), C_PAPER)
	_set_stat_value("characters", "%d / %d" % [_owned_character_count(), GameData.CHARACTER_ORDER.size()], C_GOLD)


func _win_rate_text() -> String:
	if MetaProgression.total_runs <= 0:
		return "—"
	return "%d%%" % int(round(float(MetaProgression.victories) * 100.0 / float(MetaProgression.total_runs)))


func _owned_character_count() -> int:
	var owned: int = 0
	for cid in GameData.CHARACTER_ORDER:
		if MetaProgression.has_character(str(cid)):
			owned += 1
	return owned


func _set_stat_value(key: String, value: String, color: Color) -> void:
	var lbl: Label = _stat_values.get(key, null)
	if lbl == null or not is_instance_valid(lbl):
		return
	lbl.text = value
	lbl.add_theme_color_override("font_color", color)


# ------------------------------------------------------------ web 进入手势门
## 仅网页端：盖在主界面上的全屏夜幕门。点击 / 轻触 / 任意键后淡出，露出主菜单。
## 门存续期间拦截全部输入，避免焦点在「踏入长夜」上的按钮被误触直接开局。
func _show_web_gate() -> void:
	_web_gate_dismissed = false
	_set_menu_focus_enabled(false)
	get_viewport().gui_release_focus()
	var gate := Control.new()
	gate.name = "WebEnterGate"
	gate.position = Vector2.ZERO
	gate.size = Vector2(1280, 720)
	gate.mouse_filter = Control.MOUSE_FILTER_STOP
	gate.focus_mode = Control.FOCUS_ALL
	gate.z_index = 100
	gate.gui_input.connect(_on_web_gate_gui_input)
	add_child(gate)
	_web_gate = gate

	var bg := ColorRect.new()
	bg.name = "Night"
	bg.color = Color("#060b13")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gate.add_child(bg)

	var halo := TextureRect.new()
	halo.name = "MoonHalo"
	halo.texture = ArtRegistry.texture("vfx/glow", "res://assets/art/vfx/glow.png")
	halo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	halo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	halo.position = Vector2(250, -70)
	halo.size = Vector2(780, 780)
	halo.modulate = Color(0.95, 0.82, 0.6, 0.18)
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gate.add_child(halo)

	var title := _label("孤刃长夜", 132, Color("#f5e0af"), FONT_TITLE, 12)
	title.position = Vector2(0, 138)
	title.size = Vector2(1280, 180)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.62))
	title.add_theme_constant_override("shadow_offset_y", 8)
	title.add_theme_constant_override("shadow_outline_size", 10)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gate.add_child(title)

	var sub := _label("自 此 山 河 无 归 客   •   一 刃 孤 明 照 血 衣", 23, Color("#d3c4a9"))
	sub.position = Vector2(0, 318)
	sub.size = Vector2(1280, 34)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	sub.add_theme_constant_override("shadow_offset_y", 2)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gate.add_child(sub)

	var line := ColorRect.new()
	line.position = Vector2(520, 386)
	line.size = Vector2(240, 2)
	line.color = Color(0.91, 0.72, 0.4, 0.62)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gate.add_child(line)
	var gem := ColorRect.new()
	gem.position = Vector2(635, 382)
	gem.size = Vector2(10, 10)
	gem.rotation_degrees = 45.0
	gem.color = Color("#e8b866")
	gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gate.add_child(gem)

	var prompt := _label("点 击 进 入 长 夜", 36, Color("#e8b866"), FONT_BODY, 4)
	prompt.name = "EnterPrompt"
	prompt.position = Vector2(0, 440)
	prompt.size = Vector2(1280, 52)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gate.add_child(prompt)
	var hint := _label("点击屏幕任意处  •  或按任意键进入", 19, Color(0.66, 0.72, 0.75, 0.9))
	hint.position = Vector2(0, 502)
	hint.size = Vector2(1280, 28)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gate.add_child(hint)
	var foot := _label("进入后开启配乐与音效", 16, Color(0.66, 0.72, 0.75, 0.72))
	foot.position = Vector2(0, 642)
	foot.size = Vector2(1280, 24)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gate.add_child(foot)

	var pulse := prompt.create_tween().set_loops()
	pulse.tween_property(prompt, "modulate:a", 0.45, 1.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pulse.tween_property(prompt, "modulate:a", 1.0, 1.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## 门的存续期间，在 GUI 之前统一截获按下类事件：鼠标左键 / 触屏按下 / 任意按键。
## 这里标记为已处理，背后被禁用的菜单按钮与全局按键都不会收到这一下。
func _input(event: InputEvent) -> void:
	if _web_gate == null or _web_gate_dismissed:
		return
	var pressed := false
	if event is InputEventMouseButton:
		pressed = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch:
		pressed = event.pressed
	elif event is InputEventKey:
		pressed = event.pressed and not event.echo
	if pressed:
		get_viewport().set_input_as_handled()
		_dismiss_web_gate()


## 兜底：移动端触摸经 emulate_mouse_from_touch 合成出的鼠标事件可能先落到控件 GUI 上。
func _on_web_gate_gui_input(event: InputEvent) -> void:
	if _web_gate == null or _web_gate_dismissed:
		return
	var pressed := false
	if event is InputEventMouseButton:
		pressed = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventScreenTouch:
		pressed = event.pressed
	if pressed:
		get_viewport().set_input_as_handled()
		_dismiss_web_gate()


func _dismiss_web_gate() -> void:
	if _web_gate == null or _web_gate_dismissed:
		return
	_web_gate_dismissed = true
	# 此刻浏览器已因本次手势恢复 AudioContext；确保配乐播放器就绪，并给一声界面确认音。
	AudioDirector.start_menu_music()
	AudioDirector.play_sfx(AudioUI.CLICK_SFX)
	var gate := _web_gate
	# 淡出期间门仍保持 MOUSE_FILTER_STOP，挡住按下后松手可能落到菜单上的“穿透点击”。
	var tw := gate.create_tween()
	tw.tween_property(gate, "modulate:a", 0.0, 0.38).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	if is_instance_valid(gate):
		gate.queue_free()
	if _web_gate == gate:
		_web_gate = null
		_set_menu_focus_enabled(true)
		if _start_button != null and is_instance_valid(_start_button):
			_start_button.call_deferred("grab_focus")


func _play_intro() -> void:
	_title_block.modulate.a = 0.0
	_title_block.position.y -= 10.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_title_block, "modulate:a", 1.0, 0.6).set_delay(0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_title_block, "position:y", _title_block.position.y + 10.0, 0.65).set_delay(0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	focus_entered.connect(_on_focus_entered)


func _on_focus_entered() -> void:
	pass


func _has_overlay() -> bool:
	return _settings_overlay != null or _study_overlay != null or _roster_overlay != null or _stages_overlay != null or _achievements_overlay != null or _status_overlay != null


func _on_start_pressed() -> void:
	if _transitioning or _has_overlay():
		return
	_transitioning = true
	_start_button.disabled = true
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.32).set_trans(Tween.TRANS_SINE)
	await tw.finished
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_quit_pressed() -> void:
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _settings_overlay != null:
		_close_settings()
		get_viewport().set_input_as_handled()
	elif _study_overlay != null:
		_close_study()
		get_viewport().set_input_as_handled()
	elif _roster_overlay != null:
		_close_roster()
		get_viewport().set_input_as_handled()
	elif _stages_overlay != null:
		_close_stages()
		get_viewport().set_input_as_handled()
	elif _achievements_overlay != null:
		_close_achievements()
		get_viewport().set_input_as_handled()
	elif _status_overlay != null:
		_close_status()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ settings
func _open_settings() -> void:
	if _has_overlay() or _transitioning:
		return
	_set_menu_focus_enabled(false)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_fade_rect.color = Color(0.01, 0.015, 0.025, 0.72)
	_settings_overlay = Control.new()
	_settings_overlay.name = "SettingsOverlay"
	_settings_overlay.position = Vector2.ZERO
	_settings_overlay.size = Vector2(1280, 720)
	_settings_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_settings_overlay)
	var center := CenterContainer.new()
	center.position = Vector2.ZERO
	center.size = Vector2(1280, 720)
	_settings_overlay.add_child(center)
	var panel := PanelContainer.new()
	var ps := _style(Color(0.04, 0.068, 0.105, 0.98), Color("#a07c4c"), 12, 2, 34, 26)
	ps.shadow_color = Color(0, 0, 0, 0.55)
	ps.shadow_size = 22
	ps.shadow_offset = Vector2(0, 8)
	panel.add_theme_stylebox_override("panel", ps)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(470, 0)
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var title := _label("江 湖 设 置", 40, C_GOLD, FONT_TITLE, 4)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _label("声音与画面偏好将自动保存于本机。", 17, C_MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	box.add_child(_divider())
	_settings_values.clear()
	for row in [["master", "总 音 量"], ["music", "乐 声"], ["sfx", "兵 戈 之 声"]]:
		box.add_child(_slider_row(row[0], row[1]))
	box.add_child(_divider())
	var fs_toggle := CheckButton.new()
	fs_toggle.text = "全屏显示"
	fs_toggle.button_pressed = bool(_settings["fullscreen"])
	fs_toggle.add_theme_font_size_override("font_size", 20)
	fs_toggle.toggled.connect(_on_fullscreen_toggled)
	AudioUI.attach(fs_toggle, false)
	box.add_child(fs_toggle)
	var back := _make_button("返 回", true, 260)
	_use_brush_back_label(back, 30)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(_close_settings)
	box.add_child(back)
	box.add_child(_divider())
	var note := _label("提示：配乐为六轨实时合成的江湖月夜；兵器、足音、界面与 Boss 音效全部由代码合成，不附带任何音频文件。", 14, Color(0.66, 0.72, 0.75, 0.85))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(note)
	back.call_deferred("grab_focus")


func _divider() -> ColorRect:
	var line := ColorRect.new()
	line.color = Color(0.65, 0.5, 0.32, 0.4)
	line.custom_minimum_size = Vector2(0, 1)
	return line


func _slider_row(key: String, caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var cap := _label(caption, 20, C_PAPER)
	cap.custom_minimum_size = Vector2(110, 0)
	row.add_child(cap)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.value = float(_settings[key])
	slider.custom_minimum_size = Vector2(250, 28)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var val := _label("%d" % int(_settings[key]), 20, C_GOLD, FONT_PIXEL, 2)
	val.custom_minimum_size = Vector2(38, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	slider.value_changed.connect(func(v: float):
		_settings[key] = int(v)
		val.text = "%d" % int(v)
		_apply_settings()
		_save_settings()
	)
	_settings_values[key] = slider
	return row


func _on_fullscreen_toggled(pressed: bool) -> void:
	_settings["fullscreen"] = pressed
	_apply_settings()
	_save_settings()


func _close_settings() -> void:
	if _settings_overlay != null:
		remove_child(_settings_overlay)
		_settings_overlay.queue_free()
		_settings_overlay = null
		_settings_values.clear()
	_set_menu_focus_enabled(true)
	_clear_overlay_dim()
	_refresh_menu_stats()
	if _options_button != null:
		_options_button.call_deferred("grab_focus")


## Restores the dim layer once no overlay is open anymore.
func _clear_overlay_dim() -> void:
	if _has_overlay():
		return
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0.01, 0.015, 0.025, 0.0)


## 浮层打开时把主菜单按钮移出焦点链（只改键盘焦点，不改外观）：否则 Tab 和方向键会从浮层
## 跑到遮罩背后的「踏入长夜／修行阁／侠客录／江湖设置／退出江湖」上，回车还会误触开始或退出。
func _set_menu_focus_enabled(enabled: bool) -> void:
	var mode: int = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	for btn in [_start_button, _study_button, _roster_button, _status_button, _stages_button, _achievements_button, _options_button, _quit_button]:
		if btn != null and is_instance_valid(btn):
			(btn as Button).focus_mode = mode as Control.FocusMode


# ------------------------------------------------------------------ overlay helpers
func _overlay_panel_style() -> StyleBoxFlat:
	var s := _style(Color(0.04, 0.068, 0.105, 0.985), Color("#a07c4c"), 12, 2, 30, 22)
	s.shadow_color = Color(0, 0, 0, 0.6)
	s.shadow_size = 26
	s.shadow_offset = Vector2(0, 10)
	return s


func _overlay_header(title_text: String, subtitle_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var title := _label(title_text, 40, C_GOLD, FONT_TITLE, 4)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(title)
	var sub := _label(subtitle_text, 15, Color(0.70, 0.76, 0.79, 0.95))
	sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sub)
	row.add_child(_coin_pill())
	return row


func _coin_pill() -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = "CoinPill"
	pill.add_theme_stylebox_override("panel", _style(Color(0.16, 0.115, 0.045, 0.94), Color(0.80, 0.62, 0.32, 0.9), 18, 1, 18, 6))
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.tooltip_text = "持有金币：在修行阁与侠客录中消费"
	var lbl := _label("金币  %d" % MetaProgression.coins, 20, C_COIN, FONT_PIXEL, 3)
	lbl.name = "CoinText"
	pill.add_child(lbl)
	return pill


func _overlay_notice_label(default_hint: String) -> Label:
	var lbl := _label(default_hint, 15, Color(0.62, 0.69, 0.72, 0.82))
	lbl.name = "OverlayNotice"
	lbl.custom_minimum_size = Vector2(0, 24)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if _overlay_notice != "":
		lbl.text = _overlay_notice
		lbl.add_theme_color_override("font_color", C_JADE if _overlay_notice_ok else C_WARN)
	return lbl


## ZCOOL XiaoWei 里「回」是实心方块字形（"返 回" 会显示成 "返 ■"），而「返」笔画又偏细；
## 所以只把返回按钮换成笔画完整的毛笔标题字体，其余按钮保持原有字体不变。
func _use_brush_back_label(btn: Button, font_size_px: int) -> void:
	btn.add_theme_font_override("font", FONT_TITLE)
	btn.add_theme_font_size_override("font_size", font_size_px)


func _overlay_footer(hint_text: String, back_cb: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var hint := _label(hint_text, 14, Color(0.6, 0.67, 0.7, 0.85))
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(hint)
	var back := _make_button("返 回", true, 168.0, 44.0, true)
	_use_brush_back_label(back, 28)
	back.name = "OverlayBackButton"
	back.set_meta("focus_key", "back")
	back.pressed.connect(back_cb)
	row.add_child(back)
	return row


func _badge(text: String, font_col: Color, bg: Color, border: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _style(bg, border, 4, 1, 10, 4))
	var l := _label(text, 13, font_col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


func _set_notice(text: String, ok: bool) -> void:
	_overlay_notice = text
	_overlay_notice_ok = ok


func _insufficient_text(action: String, name_text: String, cost: int) -> String:
	return "金币不足：%s「%s」需要 %d 金币，当前仅持有 %d。" % [action, name_text, cost, MetaProgression.coins]


func _collect_buttons(node: Node, out: Array[Button]) -> void:
	for ch in node.get_children():
		if ch is Button:
			out.append(ch as Button)
		_collect_buttons(ch, out)


## Picks the first enabled button matching `preferred` focus keys ("__first__" = first enabled action).
## Falls back to the footer's 返回 button, then to any enabled button.
func _focus_overlay(overlay: Control, preferred: Array = []) -> void:
	var buttons: Array[Button] = []
	_collect_buttons(overlay, buttons)
	var pick: Button = null
	for key in preferred:
		var k: String = str(key)
		if k == "__first__":
			for b in buttons:
				if not b.disabled and str(b.get_meta("focus_key", "")) != "back":
					pick = b
					break
		else:
			for b in buttons:
				if not b.disabled and str(b.get_meta("focus_key", "")) == k:
					pick = b
					break
		if pick != null:
			break
	if pick == null:
		for b in buttons:
			if not b.disabled and str(b.get_meta("focus_key", "")) == "back":
				pick = b
				break
	if pick == null:
		for b in buttons:
			if not b.disabled:
				pick = b
				break
	if pick != null:
		pick.call_deferred("grab_focus")


# ------------------------------------------------------------------ study (修行阁)
func _open_study(preferred: Array = []) -> void:
	if _transitioning or _has_overlay():
		return
	if _study_button == null:
		return
	_overlay_notice = ""
	_overlay_notice_ok = true
	_set_menu_focus_enabled(false)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_fade_rect.color = Color(0.01, 0.015, 0.025, 0.78)
	var keys: Array = preferred if not preferred.is_empty() else ["__first__"]
	_rebuild_study(keys)


func _rebuild_study(preferred: Array = []) -> void:
	if _study_overlay != null:
		remove_child(_study_overlay)
		_study_overlay.queue_free()
		_study_overlay = null
	var overlay := Control.new()
	overlay.name = "StudyOverlay"
	overlay.position = Vector2.ZERO
	overlay.size = Vector2(1280, 720)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	_study_overlay = overlay

	var center := CenterContainer.new()
	center.position = Vector2.ZERO
	center.size = Vector2(1280, 720)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "StudyPanel"
	panel.add_theme_stylebox_override("panel", _overlay_panel_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	box.add_child(_overlay_header("修 行 阁", "以金币参悟绝学，再淬炼 蓄力 · 伤害 · 范围 三重境界"))
	box.add_child(_divider())

	var cards := HBoxContainer.new()
	cards.name = "StudyCards"
	cards.add_theme_constant_override("separation", 12)
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(cards)
	for uid in GameData.ULT_ORDER:
		cards.add_child(_build_study_card(str(uid)))

	box.add_child(_overlay_notice_label("提示：未参悟的招式无法淬炼；金币不足或已满级时按钮会停用。"))
	box.add_child(_divider())
	box.add_child(_overlay_footer(TouchMode.hint_close_overlay() + " · 参悟与淬炼立即生效并保存至本机存档", _close_study))
	_focus_overlay(overlay, preferred)


func _build_study_card(uid: String) -> PanelContainer:
	var cfg: Dictionary = GameData.ultimate_cfg(uid)
	var col: Color = _cfg_color(cfg, C_GOLD)
	var name_text: String = str(cfg.get("name", uid))
	var owned: bool = MetaProgression.has_ultimate(uid)
	var equipped: bool = MetaProgression.get_equipped_ultimate() == uid
	var coins: int = MetaProgression.coins
	var price: int = GameData.ultimate_price(uid)

	var card := PanelContainer.new()
	card.name = "UltCard_%s" % uid
	card.custom_minimum_size = Vector2(360, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := _style(C_CARD_BG, Color(0.42, 0.36, 0.26, 0.85), 10, 1, 18, 14)
	if equipped:
		sb.border_color = C_GOLD
		sb.set_border_width_all(2)
		sb.shadow_color = Color(col.r, col.g, col.b, 0.22)
		sb.shadow_size = 14
	elif owned:
		sb.border_color = Color(0.62, 0.58, 0.48, 0.9)
		sb.set_border_width_all(2)
	card.add_theme_stylebox_override("panel", sb)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)

	var accent := ColorRect.new()
	accent.color = Color(col.r, col.g, col.b, 0.88 if owned else 0.32)
	accent.custom_minimum_size = Vector2(0, 2)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(accent)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)
	var glyph_panel := PanelContainer.new()
	glyph_panel.custom_minimum_size = Vector2(58, 58)
	glyph_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	glyph_panel.add_theme_stylebox_override("panel", _style(Color(col.r, col.g, col.b, 0.14), Color(col.r, col.g, col.b, 0.8), 8, 2, 0, 0))
	head.add_child(glyph_panel)
	var glyph := _label(str(cfg.get("glyph", "武")), 34, col.lightened(0.18), FONT_TITLE, 3)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	glyph_panel.add_child(glyph)
	var name_box := VBoxContainer.new()
	name_box.add_theme_constant_override("separation", 0)
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(name_box)
	name_box.add_child(_label(name_text, 33, Color("#f7ead0"), FONT_TITLE, 3))
	name_box.add_child(_label(str(cfg.get("tag", "")), 14, Color(0.67, 0.73, 0.76, 0.95)))
	var badge: PanelContainer
	if equipped:
		badge = _badge("已装备", Color("#1c1308"), C_GOLD, Color("#ffe2a6"))
	elif owned:
		badge = _badge("已参悟", C_JADE, Color(0.08, 0.2, 0.19, 0.92), Color(0.56, 0.83, 0.77, 0.7))
	else:
		badge = _badge("未参悟", Color("#b9c0c4"), Color(0.08, 0.1, 0.13, 0.92), Color(0.5, 0.52, 0.55, 0.6))
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(badge)

	var desc := _label(str(cfg.get("desc", "")), 16, Color("#d8d3c7"))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(0, 46)
	box.add_child(desc)

	var base_text := "基础：每段 %d 伤害 · 半径 %d · %d 段" % [int(round(float(cfg.get("base_damage", 0.0)))), int(round(float(cfg.get("base_radius", 0.0)))), int(cfg.get("pulses", 1))]
	box.add_child(_label(base_text, 14, Color(0.60, 0.68, 0.72)))

	box.add_child(_divider())
	for stat in GameData.ULT_STAT_ORDER:
		box.add_child(_build_ult_stat_row(uid, str(stat), col, owned))
	box.add_child(_divider())

	var act: Button
	if not owned:
		if coins >= price:
			act = _make_button("参 悟  ·  %d 金币" % price, true, 320.0, 46.0, true)
			act.tooltip_text = "消耗 %d 金币参悟「%s」（当前持有 %d）。" % [price, name_text, coins]
			act.pressed.connect(_on_study_buy_pressed.bind(uid))
		else:
			act = _make_button("金币不足 · 需 %d" % price, false, 320.0, 46.0, true)
			act.disabled = true
			act.add_theme_color_override("font_disabled_color", C_WARN)
			act.tooltip_text = "金币不足：参悟「%s」需要 %d 金币，当前持有 %d。" % [name_text, price, coins]
	elif equipped:
		act = _make_button("已 装 备", false, 320.0, 46.0, true)
		act.disabled = true
		act.add_theme_color_override("font_disabled_color", Color(0.9, 0.8, 0.58, 0.95))
		act.tooltip_text = "「%s」已装备，进入对局即可携带；参悟其他招式后可在此切换。" % name_text
	else:
		act = _make_button("装 备 此 招", true, 320.0, 46.0, true)
		act.tooltip_text = "装备「%s」作为本局大招（当前持有 %d 金币）。" % [name_text, coins]
		act.pressed.connect(_on_study_equip_pressed.bind(uid))
	act.name = "UltAction_%s" % uid
	act.set_meta("focus_key", "study:act:%s" % uid)
	act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(act)
	return card


func _build_ult_stat_row(uid: String, stat: String, col: Color, owned: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "UltStat_%s_%s" % [uid, stat]
	row.add_theme_constant_override("separation", 6)
	row.custom_minimum_size = Vector2(0, 40)
	var stat_name: String = str(GameData.ULT_STAT_NAMES.get(stat, stat))
	var level: int = MetaProgression.ultimate_upgrade_level(uid, stat) if owned else 0
	var max_level: int = GameData.ULT_MAX_UPGRADE
	var name_lbl := _label(stat_name, 17, Color("#ece5d4"))
	name_lbl.custom_minimum_size = Vector2(38, 0)
	name_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_lbl)

	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 3)
	pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pips)
	for i in range(max_level):
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(8, 14)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var filled: bool = i < level
		pip.add_theme_stylebox_override("panel", _style(Color(col.r, col.g, col.b, 0.95 if filled else 0.10), Color(col.r, col.g, col.b, 0.75) if filled else Color(1, 1, 1, 0.16), 2, 1, 0, 0))
		pips.add_child(pip)

	var value_text: String = GameData.ult_stat_text(uid, stat, level)
	var val_lbl := _label(value_text, 14, C_JADE if level > 0 else Color("#c5ccd0"), FONT_PIXEL)
	val_lbl.name = "Value"
	val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(val_lbl)

	var btn: Button
	if not owned:
		btn = _make_compact_button("须先参悟", 90.0, 34.0)
		btn.disabled = true
		btn.tooltip_text = "先在下方参悟此招式，之后才能淬炼。"
	elif level >= max_level:
		btn = _make_compact_button("已满级", 90.0, 34.0)
		btn.disabled = true
		btn.add_theme_color_override("font_disabled_color", Color(0.58, 0.84, 0.76, 0.95))
		btn.tooltip_text = "%s已淬炼至 %d/%d 重圆满。" % [stat_name, level, max_level]
	else:
		var cost: int = MetaProgression.ultimate_upgrade_cost(uid, stat)
		btn = _make_compact_button("升级 %d" % cost, 90.0, 34.0)
		if MetaProgression.coins < cost:
			btn.disabled = true
			btn.add_theme_color_override("font_disabled_color", C_WARN)
			btn.tooltip_text = "金币不足：升级%s需要 %d 金币，当前持有 %d。" % [stat_name, cost, MetaProgression.coins]
		else:
			btn.tooltip_text = "消耗 %d 金币，将%s提升至第 %d/%d 重。" % [cost, stat_name, level + 1, max_level]
			btn.pressed.connect(_on_study_upgrade_pressed.bind(uid, stat))
	btn.name = "UltUpgrade_%s_%s" % [uid, stat]
	btn.set_meta("focus_key", "study:up:%s:%s" % [uid, stat])
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(btn)
	return row


func _on_study_buy_pressed(uid: String) -> void:
	var cfg: Dictionary = GameData.ultimate_cfg(uid)
	var name_text: String = str(cfg.get("name", uid))
	var price: int = GameData.ultimate_price(uid)
	var had_equipped: bool = MetaProgression.get_equipped_ultimate() != ""
	if MetaProgression.buy_ultimate(uid):
		_refresh_menu_stats()
		if MetaProgression.get_equipped_ultimate() == uid and not had_equipped:
			_set_notice("已参悟「%s」，消耗 %d 金币，并自动装备为当前大招。" % [name_text, price], true)
		else:
			_set_notice("已参悟「%s」，消耗 %d 金币。点击【装 备 此 招】可设为当前大招。" % [name_text, price], true)
		_rebuild_study(["study:up:%s:charge" % uid, "study:act:%s" % uid, "back"])
	elif MetaProgression.has_ultimate(uid):
		_set_notice("「%s」已经参悟，无需重复购买。" % name_text, false)
		_rebuild_study(["study:act:%s" % uid, "back"])
	else:
		_set_notice(_insufficient_text("参悟招式", name_text, price), false)
		_rebuild_study(["study:act:%s" % uid, "back"])


func _on_study_equip_pressed(uid: String) -> void:
	var cfg: Dictionary = GameData.ultimate_cfg(uid)
	var name_text: String = str(cfg.get("name", uid))
	if MetaProgression.equip_ultimate(uid):
		_refresh_menu_stats()
		_set_notice("已装备「%s」，本局将携带此招出战。" % name_text, true)
		_rebuild_study(["study:up:%s:charge" % uid, "study:act:%s" % uid, "back"])
	else:
		_set_notice("无法装备「%s」：尚未参悟该招式。" % name_text, false)
		_rebuild_study(["study:act:%s" % uid, "back"])


func _on_study_upgrade_pressed(uid: String, stat: String) -> void:
	var cfg: Dictionary = GameData.ultimate_cfg(uid)
	var name_text: String = str(cfg.get("name", uid))
	var stat_name: String = str(GameData.ULT_STAT_NAMES.get(stat, stat))
	var lvl_before: int = MetaProgression.ultimate_upgrade_level(uid, stat)
	var cost: int = MetaProgression.ultimate_upgrade_cost(uid, stat)
	if MetaProgression.upgrade_ultimate(uid, stat):
		var lvl_after: int = MetaProgression.ultimate_upgrade_level(uid, stat)
		_refresh_menu_stats()
		_set_notice("「%s」· %s 淬炼至第 %d/%d 重，消耗 %d 金币。" % [name_text, stat_name, lvl_after, GameData.ULT_MAX_UPGRADE, cost], true)
		_rebuild_study(["study:up:%s:%s" % [uid, stat], "study:act:%s" % uid, "back"])
	else:
		if not MetaProgression.has_ultimate(uid):
			_set_notice("尚未参悟「%s」，无法淬炼%s。" % [name_text, stat_name], false)
		elif lvl_before >= GameData.ULT_MAX_UPGRADE:
			_set_notice("「%s」的%s已满级（%d/%d 重），无需继续淬炼。" % [name_text, stat_name, lvl_before, GameData.ULT_MAX_UPGRADE], false)
		elif cost > 0 and MetaProgression.coins < cost:
			_set_notice(_insufficient_text("升级", "%s · %s" % [name_text, stat_name], cost), false)
		else:
			_set_notice("无法升级「%s」的%s。" % [name_text, stat_name], false)
		_rebuild_study(["study:up:%s:%s" % [uid, stat], "study:act:%s" % uid, "back"])


func _close_study() -> void:
	if _study_overlay != null:
		remove_child(_study_overlay)
		_study_overlay.queue_free()
		_study_overlay = null
	_overlay_notice = ""
	_set_menu_focus_enabled(true)
	_clear_overlay_dim()
	_refresh_menu_stats()
	if _study_button != null:
		_study_button.call_deferred("grab_focus")


# ------------------------------------------------------------------ roster (侠客录)
func _open_roster(preferred: Array = []) -> void:
	if _transitioning or _has_overlay():
		return
	if _roster_button == null:
		return
	_overlay_notice = ""
	_overlay_notice_ok = true
	_set_menu_focus_enabled(false)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_fade_rect.color = Color(0.01, 0.015, 0.025, 0.78)
	var keys: Array = preferred if not preferred.is_empty() else ["__first__"]
	_rebuild_roster(keys)


func _rebuild_roster(preferred: Array = []) -> void:
	if _roster_overlay != null:
		remove_child(_roster_overlay)
		_roster_overlay.queue_free()
		_roster_overlay = null
	var overlay := Control.new()
	overlay.name = "RosterOverlay"
	overlay.position = Vector2.ZERO
	overlay.size = Vector2(1280, 720)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	_roster_overlay = overlay

	var center := CenterContainer.new()
	center.position = Vector2.ZERO
	center.size = Vector2(1280, 720)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "RosterPanel"
	panel.add_theme_stylebox_override("panel", _overlay_panel_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	box.add_child(_overlay_header("侠 客 录", "解锁江湖侠客，择一位共赴长夜"))
	box.add_child(_divider())

	var cards := HBoxContainer.new()
	cards.name = "RosterCards"
	cards.add_theme_constant_override("separation", 16)
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(cards)
	for cid in GameData.CHARACTER_ORDER:
		cards.add_child(_build_roster_card(str(cid)))

	box.add_child(_overlay_notice_label("提示：解锁侠客后会立即切换为当前出战，已拥有的侠客可随时切换。"))
	box.add_child(_divider())
	box.add_child(_overlay_footer(TouchMode.hint_close_overlay() + " · 选择的侠客会立即保存，下一局生效", _close_roster))
	_focus_overlay(overlay, preferred)


## 侠客解锁的「招募令或成就」条件说明（除金币外的第二道门槛），无额外条件返回空串。
func _character_req_text(cid: String) -> String:
	var parts: Array[String] = []
	var item_id: String = GameData.character_unlock_item(cid)
	var ach_id: String = GameData.character_unlock_achievement(cid)
	if item_id != "":
		parts.append("招募令「%s」" % GameData.relic_name(item_id))
	if ach_id != "":
		parts.append("成就「%s」" % str(GameData.ACHIEVEMENTS.get(ach_id, {}).get("name", ach_id)))
	if parts.is_empty():
		return ""
	return " 或 ".join(parts)


func _build_roster_card(cid: String) -> PanelContainer:
	var cfg: Dictionary = GameData.character_cfg(cid)
	var col: Color = _cfg_color(cfg, C_JADE)
	var name_text: String = str(cfg.get("name", cid))
	var owned: bool = MetaProgression.has_character(cid)
	var selected: bool = MetaProgression.get_selected_character() == cid
	var cost: int = MetaProgression.character_unlock_cost(cid)
	var coins: int = MetaProgression.coins

	var card := PanelContainer.new()
	card.name = "HeroCard_%s" % cid
	card.custom_minimum_size = Vector2(0, 0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := _style(C_CARD_BG, Color(0.42, 0.36, 0.26, 0.85), 10, 1, 12, 10)
	if selected:
		sb.border_color = C_GOLD
		sb.set_border_width_all(2)
		sb.shadow_color = Color(0.91, 0.72, 0.4, 0.2)
		sb.shadow_size = 8
	elif owned:
		sb.border_color = Color(0.62, 0.58, 0.48, 0.9)
		sb.set_border_width_all(2)
	card.add_theme_stylebox_override("panel", sb)

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_child(info)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	info.add_child(head)

	var portrait := PanelContainer.new()
	portrait.name = "Portrait"
	portrait.custom_minimum_size = Vector2(96, 96)
	portrait.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	portrait.add_theme_stylebox_override("panel", _style(Color(0.02, 0.035, 0.06, 0.96), Color(col.r, col.g, col.b, 0.65 if owned else 0.35), 8, 2, 4, 4))
	head.add_child(portrait)
	portrait.add_child(_build_portrait_content(cid, cfg, owned))

	var head_box := VBoxContainer.new()
	head_box.add_theme_constant_override("separation", 2)
	head_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(head_box)

	var name_lbl := _label(name_text, 32, col.lightened(0.22), FONT_TITLE, 4)
	head_box.add_child(name_lbl)
	var badge: PanelContainer
	if selected:
		badge = _badge("当前出战", Color("#1c1308"), C_GOLD, Color("#ffe2a6"))
	elif owned:
		badge = _badge("已拥有", C_JADE, Color(0.08, 0.2, 0.19, 0.92), Color(0.56, 0.83, 0.77, 0.7))
	else:
		badge = _badge("未解锁", Color("#b9c0c4"), Color(0.08, 0.1, 0.13, 0.92), Color(0.5, 0.52, 0.55, 0.6))
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	head_box.add_child(badge)
	head_box.add_child(_label("—  %s  —" % str(cfg.get("title", "")), 15, Color(0.85, 0.72, 0.48, 0.95)))

	var desc := _label(str(cfg.get("desc", "")), 14, Color("#d8d3c7"))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(0, 0)
	info.add_child(desc)
	info.add_child(_divider())

	var grid := GridContainer.new()
	grid.name = "HeroStats"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 2)
	info.add_child(grid)
	var stat_defs := [
		["气血", "%d" % int(round(float(cfg.get("hp", 0.0))))],
		["身法", "%d" % int(round(float(cfg.get("speed", 0.0))))],
		["攻速", "×%.2f" % float(cfg.get("attack_speed_mult", 1.0))],
		["暴击", "+%d%%" % int(round(float(cfg.get("crit_bonus", 0.0)) * 100.0))],
		["幸运", "+%d" % int(round(float(cfg.get("luck_bonus", 0.0))))],
		["拾取", "+%d%%" % int(round((float(cfg.get("pickup_mult", 1.0)) - 1.0) * 100.0))],
	]
	for def in stat_defs:
		grid.add_child(_hero_stat_cell(str(def[0]), str(def[1])))

	var weapon_id: String = str(cfg.get("start_weapon", ""))
	var weapon_name: String = weapon_id
	var weapon_col: Color = C_GOLD
	if GameData.WEAPONS.has(weapon_id):
		var wcfg: Dictionary = GameData.WEAPONS[weapon_id]
		weapon_name = str(wcfg.get("name", weapon_id))
		weapon_col = _cfg_color(wcfg, C_GOLD)
	var weapon_art_key := "weapons/%s" % weapon_id
	var weapon_has_art: bool = ArtRegistry.override_available(weapon_art_key)
	var weapon_tex: Texture2D = null
	if GameData.WEAPONS.has(weapon_id):
		weapon_tex = ArtRegistry.texture(weapon_art_key, "res://assets/art/ui/weapon_icons/%s.png" % weapon_id)
	var weapon_card := PanelContainer.new()
	weapon_card.name = "WeaponShowcase"
	weapon_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weapon_card.add_theme_stylebox_override("panel", _style(Color(0.025, 0.045, 0.07, 0.84), Color(weapon_col.r, weapon_col.g, weapon_col.b, 0.32), 7, 1, 6, 4))
	info.add_child(weapon_card)
	var weapon_row := HBoxContainer.new()
	weapon_row.name = "WeaponRow"
	weapon_row.custom_minimum_size = Vector2(0, 48)
	weapon_row.add_theme_constant_override("separation", 8)
	weapon_card.add_child(weapon_row)
	if weapon_tex != null:
		var w_art := TextureRect.new()
		w_art.name = "WeaponArt"
		w_art.texture = weapon_tex
		w_art.custom_minimum_size = Vector2(48, 48)
		w_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		w_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		w_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if weapon_has_art else CanvasItem.TEXTURE_FILTER_NEAREST
		w_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		w_art.tooltip_text = "专属兵器 · %s" % weapon_name
		w_art.set_meta("art_source", "ai" if weapon_has_art else "icon")
		weapon_row.add_child(w_art)
	var w_text := VBoxContainer.new()
	w_text.add_theme_constant_override("separation", 0)
	w_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	weapon_row.add_child(w_text)
	var w_cap := _label("专属兵器", 12, Color(0.64, 0.71, 0.75, 0.92))
	w_text.add_child(w_cap)
	var w_val := _label(weapon_name, 17, weapon_col.lightened(0.14), FONT_PIXEL, 2)
	w_text.add_child(w_val)

	var req_met: bool = MetaProgression.character_requirement_met(cid)
	var req_text: String = _character_req_text(cid)
	if not owned and req_text != "":
		var req_lbl := _label("解锁：%d 金币 + %s" % [cost, req_text], 13, Color("#8fe0a8") if req_met else Color("#e6a67a"))
		req_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		req_lbl.custom_minimum_size = Vector2(0, 0)
		info.add_child(req_lbl)

	var stretch := Control.new()
	stretch.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_child(stretch)
	info.add_child(_divider())

	var act: Button
	if not owned:
		if not req_met:
			act = _make_button("未 达 成 条 件", false, 0.0, 42.0, true)
			act.disabled = true
			act.add_theme_color_override("font_disabled_color", C_WARN)
			act.tooltip_text = "解锁「%s」还需：%s（金币需 %d，当前 %d）。" % [name_text, req_text, cost, coins]
		elif coins >= cost:
			act = _make_button("解 锁  ·  %d 金币" % cost, true, 0.0, 42.0, true)
			act.tooltip_text = "消耗 %d 金币解锁「%s」，并立即设为当前出战侠客（当前持有 %d）。" % [cost, name_text, coins]
			act.pressed.connect(_on_roster_buy_pressed.bind(cid))
		else:
			act = _make_button("金币不足 · 需 %d" % cost, false, 0.0, 42.0, true)
			act.disabled = true
			act.add_theme_color_override("font_disabled_color", C_WARN)
			act.tooltip_text = "金币不足：解锁「%s」需要 %d 金币，当前持有 %d。" % [name_text, cost, coins]
	elif selected:
		act = _make_button("当 前 出 战", false, 0.0, 42.0, true)
		act.disabled = true
		act.add_theme_color_override("font_disabled_color", Color(0.9, 0.8, 0.58, 0.95))
		act.tooltip_text = "「%s」正在出战。" % name_text
	else:
		act = _make_button("选 择 出 战", true, 0.0, 42.0, true)
		act.tooltip_text = "选择「%s」作为当前出战侠客。" % name_text
		act.pressed.connect(_on_roster_select_pressed.bind(cid))
	act.name = "HeroAction_%s" % cid
	act.set_meta("focus_key", "roster:act:%s" % cid)
	act.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(act)
	return card


## Portrait art arrives asynchronously (blade_dancer frames are generated in parallel), so only load
## when the PNG really exists; otherwise draw a colored glyph panel from the character's data colors.
func _build_portrait_content(cid: String, cfg: Dictionary, owned: bool) -> Control:
	# AI 半身立绘优先：art_key/portrait（夜枭 art_key 是 characters/night_owl，避免与敌方刺客混淆）。
	var art_key: String = str(cfg.get("art_key", ""))
	if art_key.is_empty():
		art_key = "characters/%s" % cid
	var portrait_key: String = art_key + "/portrait"
	if ArtRegistry.override_available(portrait_key):
		var ai_res: Resource = load(ArtRegistry.AI_OVERRIDE_ROOT + portrait_key + ".png")
		if ai_res is Texture2D:
			var art := TextureRect.new()
			art.name = "PortraitArt"
			art.texture = ai_res
			art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			art.mouse_filter = Control.MOUSE_FILTER_IGNORE
			art.modulate = Color(1, 1, 1, 1.0 if owned else 0.65)
			art.set_meta("art_source", "ai")
			return art
	var col: Color = _cfg_color(cfg, C_JADE)
	var frames_dir: String = str(cfg.get("frames", ""))
	if frames_dir.is_empty():
		frames_dir = "res://assets/art/characters/%s/frames" % cid
	var frame_path := frames_dir.path_join("idle_0.png")
	if ResourceLoader.exists(frame_path):
		var res: Resource = load(frame_path)
		if res is Texture2D:
			var tex := res as Texture2D
			var tr := TextureRect.new()
			tr.name = "PortraitArt"
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tr.modulate = Color(1, 1, 1, 1.0 if owned else 0.62)
			tr.set_meta("art_source", "frames")
			return tr
	var fallback := Control.new()
	fallback.name = "PortraitGlyph"
	fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fallback.modulate = Color(1, 1, 1, 1.0 if owned else 0.66)
	var bg := ColorRect.new()
	bg.color = Color(col.r * 0.20, col.g * 0.20, col.b * 0.20, 0.94)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fallback.add_child(bg)
	var glyph := _label(str(cfg.get("glyph", "侠")), 86, col.lightened(0.12), FONT_TITLE, 8)
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fallback.add_child(glyph)
	return fallback


func _hero_stat_cell(caption: String, value: String) -> HBoxContainer:
	var cell := HBoxContainer.new()
	cell.custom_minimum_size = Vector2(0, 22)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_theme_constant_override("separation", 4)
	var cap := _label(caption, 13, Color(0.64, 0.71, 0.75, 0.95))
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.add_child(cap)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_child(sp)
	var val := _label(value, 14, Color("#ece5d4"), FONT_PIXEL, 2)
	val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.add_child(val)
	return cell


func _on_roster_buy_pressed(cid: String) -> void:
	var cfg: Dictionary = GameData.character_cfg(cid)
	var name_text: String = str(cfg.get("name", cid))
	var cost: int = MetaProgression.character_unlock_cost(cid)
	if MetaProgression.has_character(cid):
		_set_notice("「%s」已经解锁，无需重复购买；可直接选择出战。" % name_text, false)
		_rebuild_roster(["roster:act:%s" % cid, "back"])
	elif not MetaProgression.character_requirement_met(cid):
		_set_notice("解锁「%s」需先在局内取得%s，并备齐 %d 金币（当前持有 %d）。" % [name_text, _character_req_text(cid), cost, MetaProgression.coins], false)
		_rebuild_roster(["roster:act:%s" % cid, "back"])
	elif MetaProgression.buy_character(cid):
		_refresh_menu_stats()
		_set_notice("已解锁「%s」，消耗 %d 金币，并设为当前出战侠客。" % [name_text, cost], true)
		# 解锁后新侠客自动出战；把焦点交给其他已拥有侠客的「选择出战」，键盘玩家可立即换人，否则回落到「返回」。
		var preferred: Array = []
		for other in GameData.CHARACTER_ORDER:
			var other_id: String = str(other)
			if other_id != cid and MetaProgression.has_character(other_id):
				preferred.append("roster:act:%s" % other_id)
		preferred.append("roster:act:%s" % cid)
		preferred.append("back")
		_rebuild_roster(preferred)
	else:
		_set_notice(_insufficient_text("解锁侠客", name_text, cost), false)
		_rebuild_roster(["roster:act:%s" % cid, "back"])


func _on_roster_select_pressed(cid: String) -> void:
	var cfg: Dictionary = GameData.character_cfg(cid)
	var name_text: String = str(cfg.get("name", cid))
	if MetaProgression.select_character(cid):
		_refresh_menu_stats()
		_set_notice("已选择「%s」出战，进入对局后生效。" % name_text, true)
		_rebuild_roster(["roster:act:%s" % MetaProgression.get_selected_character(), "back"])
	else:
		_set_notice("尚未解锁「%s」，无法选择出战。" % name_text, false)
		_rebuild_roster(["roster:act:%s" % cid, "back"])


func _close_roster() -> void:
	if _roster_overlay != null:
		remove_child(_roster_overlay)
		_roster_overlay.queue_free()
		_roster_overlay = null
	_overlay_notice = ""
	_set_menu_focus_enabled(true)
	_clear_overlay_dim()
	_refresh_menu_stats()
	if _roster_button != null:
		_roster_button.call_deferred("grab_focus")


# ------------------------------------------------------------------ stages (关卡选择)
func _open_stages(preferred: Array = []) -> void:
	if _transitioning or _has_overlay():
		return
	_overlay_notice = ""
	_overlay_notice_ok = true
	_set_menu_focus_enabled(false)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_fade_rect.color = Color(0.01, 0.015, 0.025, 0.78)
	_rebuild_stages(preferred if not preferred.is_empty() else ["__first__"])


func _rebuild_stages(preferred: Array = []) -> void:
	if _stages_overlay != null:
		remove_child(_stages_overlay)
		_stages_overlay.queue_free()
		_stages_overlay = null
	var overlay := Control.new()
	overlay.name = "StagesOverlay"
	overlay.position = Vector2.ZERO
	overlay.size = Vector2(1280, 720)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	_stages_overlay = overlay
	var center := CenterContainer.new()
	center.position = Vector2.ZERO
	center.size = Vector2(1280, 720)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "StagesPanel"
	panel.add_theme_stylebox_override("panel", _overlay_panel_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(_overlay_header("关 卡 选 择", "通关前一关，方能踏入下一片夜色"))
	box.add_child(_divider())
	var cards := VBoxContainer.new()
	cards.name = "StageCards"
	cards.add_theme_constant_override("separation", 12)
	box.add_child(cards)
	for sid in GameData.STAGE_ORDER:
		cards.add_child(_build_stage_card(str(sid)))
	box.add_child(_overlay_notice_label("提示：每关深处立有古石碑，击碎可得招募令，凭令可在侠客录招募新侠客。"))
	box.add_child(_divider())
	box.add_child(_overlay_footer(TouchMode.hint_close_overlay() + " · 选择的关卡会立即保存，下一局生效", _close_stages))
	_focus_overlay(overlay, preferred)


func _build_stage_card(sid: String) -> PanelContainer:
	var cfg: Dictionary = GameData.stage_cfg(sid)
	var unlocked: bool = MetaProgression.is_stage_unlocked(sid)
	var selected: bool = MetaProgression.get_selected_stage() == sid
	var is_foundry: bool = sid == "iron_foundry"
	var accent: Color = Color("#8fd4c8") if is_foundry else Color("#e8b866")
	var card := PanelContainer.new()
	card.name = "StageCard_%s" % sid
	card.custom_minimum_size = Vector2(940, 0)
	var sb := _style(C_CARD_BG, Color(0.42, 0.36, 0.26, 0.85), 10, 1, 20, 14)
	if selected:
		sb.border_color = C_GOLD
		sb.set_border_width_all(2)
		sb.shadow_color = Color(0.91, 0.72, 0.4, 0.2)
		sb.shadow_size = 12
	card.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	card.add_child(row)
	var emblem := PanelContainer.new()
	emblem.custom_minimum_size = Vector2(84, 84)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	emblem.add_theme_stylebox_override("panel", _style(Color(accent.r * 0.12, accent.g * 0.12, accent.b * 0.14, 0.96), Color(accent.r, accent.g, accent.b, 0.6 if unlocked else 0.25), 8, 2, 4, 4))
	var glyph := _label("机" if is_foundry else "竹", 46, accent if unlocked else Color(accent.r, accent.g, accent.b, 0.45), FONT_TITLE, 4)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	emblem.add_child(glyph)
	row.add_child(emblem)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 4)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	info.add_child(head)
	var title_col: Color = accent if unlocked else Color(accent.r, accent.g, accent.b, 0.55)
	head.add_child(_label(str(cfg.get("name", sid)), 30, title_col, FONT_TITLE, 3))
	var st_badge: PanelContainer
	if selected:
		st_badge = _badge("当前关卡", Color("#1c1308"), C_GOLD, Color("#ffe2a6"))
	elif unlocked:
		st_badge = _badge("已解锁", C_JADE, Color(0.08, 0.2, 0.19, 0.92), Color(0.56, 0.83, 0.77, 0.7))
	else:
		st_badge = _badge("未解锁", Color("#b9c0c4"), Color(0.08, 0.1, 0.13, 0.92), Color(0.5, 0.52, 0.55, 0.6))
	st_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(st_badge)
	info.add_child(_label(str(cfg.get("subtitle", "")), 15, Color(0.85, 0.72, 0.48, 0.95)))
	var desc_col: Color = Color("#d8d3c7") if unlocked else Color(0.62, 0.66, 0.68, 0.85)
	var desc := _label(str(cfg.get("desc", "")), 15, desc_col)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(0, 44)
	info.add_child(desc)
	var unlock_id: String = str(cfg.get("unlock", ""))
	if not unlocked and unlock_id != "":
		var ach_name: String = str(GameData.ACHIEVEMENTS.get(unlock_id, {}).get("name", unlock_id))
		info.add_child(_label("解锁条件：通关前一关（成就「%s」）" % ach_name, 14, Color("#e6a67a")))
	var act: Button
	if not unlocked:
		act = _make_button("尚 未 解 锁", false, 210.0, 46.0, true)
		act.disabled = true
		act.add_theme_color_override("font_disabled_color", C_WARN)
	elif selected:
		act = _make_button("当 前 关 卡", false, 210.0, 46.0, true)
		act.disabled = true
		act.add_theme_color_override("font_disabled_color", Color(0.9, 0.8, 0.58, 0.95))
	else:
		act = _make_button("选 择 此 关", true, 210.0, 46.0, true)
		act.pressed.connect(_on_stage_select_pressed.bind(sid))
	act.name = "StageAction_%s" % sid
	act.set_meta("focus_key", "stage:act:%s" % sid)
	act.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(act)
	return card


func _on_stage_select_pressed(sid: String) -> void:
	var stage_text: String = GameData.stage_name(sid)
	if MetaProgression.select_stage(sid):
		_refresh_menu_stats()
		_set_notice("已选择「%s」，下一局将前往此处。" % stage_text, true)
		_rebuild_stages(["stage:act:%s" % sid, "back"])
	else:
		_set_notice("「%s」尚未解锁：先通关前一关。" % stage_text, false)
		_rebuild_stages(["stage:act:%s" % sid, "back"])


func _close_stages() -> void:
	if _stages_overlay != null:
		remove_child(_stages_overlay)
		_stages_overlay.queue_free()
		_stages_overlay = null
	_overlay_notice = ""
	_set_menu_focus_enabled(true)
	_clear_overlay_dim()
	_refresh_menu_stats()
	if _stages_button != null:
		_stages_button.call_deferred("grab_focus")


# --------------------------------------------------------------- 江湖状态
func _open_status(preferred: Array = []) -> void:
	if _transitioning or _has_overlay():
		return
	_overlay_notice = ""
	_overlay_notice_ok = true
	_set_menu_focus_enabled(false)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_fade_rect.color = Color(0.01, 0.015, 0.025, 0.78)
	_rebuild_status(preferred if not preferred.is_empty() else ["back"])


func _rebuild_status(preferred: Array = []) -> void:
	if _status_overlay != null:
		remove_child(_status_overlay)
		_status_overlay.queue_free()
		_status_overlay = null
	var overlay := Control.new()
	overlay.name = "StatusOverlay"
	overlay.position = Vector2.ZERO
	overlay.size = Vector2(1280, 720)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	_status_overlay = overlay
	var center := CenterContainer.new()
	center.position = Vector2.ZERO
	center.size = Vector2(1280, 720)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "StatusPanel"
	panel.add_theme_stylebox_override("panel", _overlay_panel_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(_overlay_header("江 湖 状 态", "历尽长夜留下的印记与凭证"))
	box.add_child(_divider())

	_stat_values.clear()
	var stats_box := VBoxContainer.new()
	stats_box.name = "StatusStats"
	stats_box.add_theme_constant_override("separation", 12)
	box.add_child(stats_box)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 12)
	stats_box.add_child(row1)
	_stat_values["embers"] = _add_stat_chip(row1, "魂 火", str(MetaProgression.embers), C_GOLD, "累计魂火：每局结算按存活时长与斩敌累积", 276.0, 62.0)
	_stat_values["coins"] = _add_stat_chip(row1, "持有金币", str(MetaProgression.coins), C_COIN, "持有金币：击败敌人与通关获得，可在修行阁、侠客录消费", 276.0, 62.0)
	_stat_values["stage"] = _add_stat_chip(row1, "当前关卡", GameData.stage_name(MetaProgression.get_selected_stage()), C_JADE, "当前选择的关卡：在「关卡选择」中切换下一局的江湖。", 276.0, 62.0)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 12)
	stats_box.add_child(row2)
	_stat_values["best_time"] = _add_stat_chip(row2, "最长存活", GameData.format_time(MetaProgression.best_time), C_PAPER, "单个对局的最长存活时间", 276.0, 62.0)
	_stat_values["best_kills"] = _add_stat_chip(row2, "最高斩敌", str(MetaProgression.best_kills), C_PAPER, "单个对局的最多斩敌数", 276.0, 62.0)
	_stat_values["total_runs"] = _add_stat_chip(row2, "出征次数", str(MetaProgression.total_runs), C_PAPER, "累计完成的对局总数", 276.0, 62.0)

	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 12)
	stats_box.add_child(row3)
	_stat_values["victories"] = _add_stat_chip(row3, "通关次数", str(MetaProgression.victories), C_JADE, "成功撑到天明的对局次数", 276.0, 62.0)
	_stat_values["win_rate"] = _add_stat_chip(row3, "通关率", _win_rate_text(), C_PAPER, "通关次数 ÷ 出征次数", 276.0, 62.0)
	_stat_values["characters"] = _add_stat_chip(row3, "侠客收集", "%d / %d" % [_owned_character_count(), GameData.CHARACTER_ORDER.size()], C_GOLD, "已拥有的侠客数量", 276.0, 62.0)

	var owned_relics: int = 0
	for rid in GameData.RELICS.keys():
		if MetaProgression.has_relic(str(rid)):
			owned_relics += 1
	var owned_ach: int = 0
	for aid in GameData.ACHIEVEMENTS.keys():
		if MetaProgression.has_achievement(str(aid)):
			owned_ach += 1
	var cur_char_id: String = MetaProgression.get_selected_character()
	var cur_char_name: String = str(GameData.character_cfg(cur_char_id).get("name", cur_char_id))
	var cur_ult_id: String = MetaProgression.get_equipped_ultimate()
	var cur_ult_name: String = str(GameData.ultimate_cfg(cur_ult_id).get("name", cur_ult_id))
	var info_card := PanelContainer.new()
	info_card.add_theme_stylebox_override("panel", _style(C_CARD_BG, Color(0.42, 0.36, 0.26, 0.85), 8, 1, 16, 10))
	box.add_child(info_card)
	var info_box := VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 4)
	info_card.add_child(info_box)
	info_box.add_child(_label("当前侠客  %s      当前绝学  %s" % [cur_char_name, cur_ult_name], 18, C_PAPER, FONT_TITLE, 2))
	info_box.add_child(_label("已集招募令  %d / %d      已达成成就  %d / %d" % [owned_relics, GameData.RELICS.size(), owned_ach, GameData.ACHIEVEMENTS.size()], 15, C_JADE))
	box.add_child(_overlay_notice_label("提示：魂火、金币与各项纪录随每局结算自动写入本机存档。"))
	box.add_child(_divider())
	box.add_child(_overlay_footer(TouchMode.hint_close_overlay() + " · 数据来自本机存档，仅作记录", _close_status))
	_refresh_menu_stats()
	_focus_overlay(overlay, preferred)


func _close_status() -> void:
	if _status_overlay != null:
		remove_child(_status_overlay)
		_status_overlay.queue_free()
		_status_overlay = null
	_stat_values.clear()
	_overlay_notice = ""
	_set_menu_focus_enabled(true)
	_clear_overlay_dim()
	if _status_button != null:
		_status_button.call_deferred("grab_focus")


# ------------------------------------------------------- achievements & relics
func _open_achievements(preferred: Array = []) -> void:
	if _transitioning or _has_overlay():
		return
	_overlay_notice = ""
	_overlay_notice_ok = true
	_set_menu_focus_enabled(false)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	_fade_rect.color = Color(0.01, 0.015, 0.025, 0.78)
	_rebuild_achievements(preferred if not preferred.is_empty() else ["__first__"])


func _rebuild_achievements(preferred: Array = []) -> void:
	if _achievements_overlay != null:
		remove_child(_achievements_overlay)
		_achievements_overlay.queue_free()
		_achievements_overlay = null
	var overlay := Control.new()
	overlay.name = "AchievementsOverlay"
	overlay.position = Vector2.ZERO
	overlay.size = Vector2(1280, 720)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	_achievements_overlay = overlay
	var center := CenterContainer.new()
	center.position = Vector2.ZERO
	center.size = Vector2(1280, 720)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "AchievementsPanel"
	panel.add_theme_stylebox_override("panel", _overlay_panel_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(_overlay_header("成 就 招 募", "石碑招募令与走过长夜的凭证"))
	box.add_child(_divider())
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	box.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(448, 0)
	left.add_theme_constant_override("separation", 8)
	cols.add_child(left)
	left.add_child(_label("信 物", 22, C_GOLD, FONT_TITLE, 3))
	for rid in GameData.RELICS.keys():
		left.add_child(_build_relic_row(str(rid)))
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(448, 0)
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)
	right.add_child(_label("成 就", 22, C_GOLD, FONT_TITLE, 3))
	for aid in GameData.ACHIEVEMENTS.keys():
		right.add_child(_build_achievement_row(str(aid)))
	var owned_relics: int = 0
	for rid in GameData.RELICS.keys():
		if MetaProgression.has_relic(str(rid)):
			owned_relics += 1
	var owned_ach: int = 0
	for aid in GameData.ACHIEVEMENTS.keys():
		if MetaProgression.has_achievement(str(aid)):
			owned_ach += 1
	box.add_child(_label("已收集招募令 %d / %d      已达成成就 %d / %d" % [owned_relics, GameData.RELICS.size(), owned_ach, GameData.ACHIEVEMENTS.size()], 15, Color("#8fd4c5")))
	box.add_child(_overlay_notice_label("提示：击碎每关深处的石碑可得招募令；招募令或成就任一达成，即可在侠客录用金币招募对应侠客。"))
	box.add_child(_divider())
	box.add_child(_overlay_footer(TouchMode.hint_close_overlay() + " · 招募令与成就随存档自动保存", _close_achievements))
	_focus_overlay(overlay, preferred)


func _build_relic_row(rid: String) -> PanelContainer:
	var cfg: Dictionary = GameData.relic_cfg(rid)
	var owned: bool = MetaProgression.has_relic(rid)
	var col: Color = _cfg_color(cfg, C_GOLD)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _style(C_CARD_BG, Color(0.42, 0.36, 0.26, 0.85) if owned else Color(0.24, 0.26, 0.3, 0.8), 8, 1, 14, 10))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var glyph_col: Color = col if owned else Color(0.42, 0.45, 0.48, 0.9)
	var glyph := _label(str(cfg.get("glyph", "物")), 34, glyph_col, FONT_TITLE, 3)
	glyph.custom_minimum_size = Vector2(44, 44)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(glyph)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	info.add_child(head)
	var name_col: Color = col if owned else Color(0.7, 0.73, 0.77)
	head.add_child(_label(str(cfg.get("name", rid)), 19, name_col, FONT_TITLE, 2))
	if owned:
		head.add_child(_badge("已得", C_JADE, Color(0.08, 0.2, 0.19, 0.92), Color(0.56, 0.83, 0.77, 0.7)))
	else:
		head.add_child(_badge("未得", Color("#b9c0c4"), Color(0.08, 0.1, 0.13, 0.92), Color(0.5, 0.52, 0.55, 0.6)))
	var desc_col: Color = Color("#cfd3d0") if owned else Color(0.6, 0.64, 0.68)
	var desc := _label(str(cfg.get("desc", "")), 14, desc_col)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(desc)
	return card


func _build_achievement_row(aid: String) -> PanelContainer:
	var cfg: Dictionary = GameData.ACHIEVEMENTS.get(aid, {})
	var got: bool = MetaProgression.has_achievement(aid)
	var col: Color = C_GOLD if got else Color(0.55, 0.58, 0.62)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _style(C_CARD_BG, Color(0.42, 0.36, 0.26, 0.85) if got else Color(0.24, 0.26, 0.3, 0.8), 8, 1, 14, 10))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var glyph := _label("印" if got else "·", 34, col, FONT_TITLE, 3)
	glyph.custom_minimum_size = Vector2(44, 44)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(glyph)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	info.add_child(head)
	var name_col: Color = C_GOLD.lightened(0.1) if got else Color(0.72, 0.75, 0.78)
	head.add_child(_label(str(cfg.get("name", aid)), 19, name_col, FONT_TITLE, 2))
	if got:
		head.add_child(_badge("已达成", C_JADE, Color(0.08, 0.2, 0.19, 0.92), Color(0.56, 0.83, 0.77, 0.7)))
	else:
		head.add_child(_badge("未达成", Color("#b9c0c4"), Color(0.08, 0.1, 0.13, 0.92), Color(0.5, 0.52, 0.55, 0.6)))
	var desc_col: Color = Color("#cfd3d0") if got else Color(0.6, 0.64, 0.68)
	var desc := _label(str(cfg.get("desc", "")), 14, desc_col)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(desc)
	return card


func _close_achievements() -> void:
	if _achievements_overlay != null:
		remove_child(_achievements_overlay)
		_achievements_overlay.queue_free()
		_achievements_overlay = null
	_overlay_notice = ""
	_set_menu_focus_enabled(true)
	_clear_overlay_dim()
	_refresh_menu_stats()
	if _achievements_button != null:
		_achievements_button.call_deferred("grab_focus")
