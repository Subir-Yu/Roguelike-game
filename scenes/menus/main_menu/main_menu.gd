extends Control
## 孤刃长夜 — 主菜单
## 基于 Maaack/Godot-Game-Template 的目录与场景约定重构：
## 背景 / 标题 / 开始 / 设置 / 退出 + 魂火与最佳纪录展示。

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

var _settings: Dictionary = {"master": 85, "music": 80, "sfx": 85, "fullscreen": false}
var _settings_overlay: Control = null
var _settings_values: Dictionary = {}
var _fade_rect: ColorRect
var _transitioning: bool = false
var _footer_credit: Label
var _start_button: Button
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


func _make_button(text: String, primary: bool = false, width: float = 340.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 54)
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if primary:
		var n := _style(Color(0.44, 0.145, 0.17, 0.94), Color("#e8b866"), 6, 2, 22, 10)
		n.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
		n.shadow_size = 8
		n.shadow_offset = Vector2(0, 4)
		var h := _style(Color(0.58, 0.20, 0.22, 0.98), Color("#ffe2a6"), 6, 2, 22, 10)
		h.border_width_bottom = 3
		h.shadow_color = Color(0.9, 0.62, 0.3, 0.28)
		h.shadow_size = 12
		h.expand_margin_left = 2
		h.expand_margin_right = 2
		h.expand_margin_top = 2
		h.expand_margin_bottom = 2
		var p := _style(Color(0.34, 0.11, 0.14, 0.98), Color("#e8b866"), 6, 2, 22, 10)
		b.add_theme_stylebox_override("normal", n)
		b.add_theme_stylebox_override("hover", h)
		b.add_theme_stylebox_override("pressed", p)
		b.add_theme_stylebox_override("focus", h)
		b.add_theme_color_override("font_color", Color("#ffedc4"))
		b.add_theme_color_override("font_hover_color", Color("#fff8e8"))
		b.add_theme_color_override("font_focus_color", Color("#fff8e8"))
		b.add_theme_color_override("font_pressed_color", Color("#ffe2a6"))
	else:
		var n := _style(Color(0.035, 0.07, 0.105, 0.82), Color(0.62, 0.48, 0.3, 0.72), 6, 1, 22, 10)
		var h := _style(Color(0.075, 0.13, 0.18, 0.94), C_GOLD, 6, 1, 22, 10)
		h.border_width_left = 4
		h.expand_margin_left = 2
		h.expand_margin_right = 2
		h.expand_margin_top = 2
		h.expand_margin_bottom = 2
		var p := _style(Color(0.15, 0.09, 0.08, 0.96), C_GOLD, 6, 1, 22, 10)
		b.add_theme_stylebox_override("normal", n)
		b.add_theme_stylebox_override("hover", h)
		b.add_theme_stylebox_override("pressed", p)
		b.add_theme_stylebox_override("focus", h)
		b.add_theme_color_override("font_color", Color("#d8cfc0"))
		b.add_theme_color_override("font_hover_color", Color("#fff0cf"))
		b.add_theme_color_override("font_focus_color", Color("#fff0cf"))
		b.add_theme_color_override("font_pressed_color", C_GOLD)
	AudioUI.attach(b)
	return b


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
	_title_block.position = Vector2(84, 64)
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
	title.position = Vector2(-4, 30)
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.62))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 8)
	title.add_theme_constant_override("shadow_outline_size", 10)
	_title_block.add_child(title)

	var sub := _label("自 此 山 河 无 归 客   •   一 刃 孤 明 照 血 衣", 23, Color("#d3c4a9"))
	sub.position = Vector2(8, 214)
	sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	sub.add_theme_constant_override("shadow_offset_y", 2)
	_title_block.add_child(sub)

	var line := ColorRect.new()
	line.position = Vector2(8, 260)
	line.size = Vector2(476, 2)
	line.color = Color(0.91, 0.72, 0.4, 0.62)
	_title_block.add_child(line)
	var gem := ColorRect.new()
	gem.position = Vector2(8, 256)
	gem.size = Vector2(10, 10)
	gem.rotation_degrees = 45.0
	gem.color = Color("#e8b866")
	_title_block.add_child(gem)

	var tagline := _label("对月挥刃，血月夜行。\n在漫山血衣的围猎里，活到天明。", 21, Color("#d8d3c7"))
	tagline.position = Vector2(8, 280)
	tagline.add_theme_constant_override("line_spacing", 8)
	tagline.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	tagline.add_theme_constant_override("shadow_offset_y", 2)
	_title_block.add_child(tagline)

	# ---- record strip
	var stats_row := HBoxContainer.new()
	stats_row.name = "RecordRow"
	stats_row.position = Vector2(88, 403)
	stats_row.add_theme_constant_override("separation", 14)
	add_child(stats_row)
	_add_stat_chip(stats_row, "魂 火", str(MetaProgression.embers), C_GOLD, "累计魂火")
	_add_stat_chip(stats_row, "最长存活", GameData.format_time(MetaProgression.best_time), C_PAPER, "单个对局的最长存活时间")
	_add_stat_chip(stats_row, "最高斩敌", str(MetaProgression.best_kills), C_PAPER, "单个对局的最多斩敌数")

	# ---- buttons
	var buttons := VBoxContainer.new()
	buttons.name = "MenuButtons"
	buttons.position = Vector2(88, 488)
	buttons.add_theme_constant_override("separation", 12)
	add_child(buttons)
	_start_button = _make_button("踏 入 长 夜   》", true, 340)
	_start_button.pressed.connect(_on_start_pressed)
	buttons.add_child(_start_button)
	_options_button = _make_button("江 湖 设 置", false, 340)
	_options_button.pressed.connect(_open_settings)
	buttons.add_child(_options_button)
	_quit_button = _make_button("退 出 江 湖", false, 340)
	_quit_button.pressed.connect(_on_quit_pressed)
	buttons.add_child(_quit_button)

	# ---- bottom strip
	var bottom_line := ColorRect.new()
	bottom_line.position = Vector2(84, 660)
	bottom_line.size = Vector2(1112, 1)
	bottom_line.color = Color(0.85, 0.7, 0.45, 0.22)
	add_child(bottom_line)

	_footer_credit = _label("项目基座  MAAACK / GODOT GAME TEMPLATE    •    美术  AGENT-SPRITE-FORGE    •    引擎  GODOT 4.8", 14, Color(0.75, 0.78, 0.78, 0.72))
	_footer_credit.position = Vector2(86, 676)
	add_child(_footer_credit)

	var hint := _label("WASD 移动  •  自动出招  •  空格 孤月斩  •  E 对话  •  1–3 择机缘", 16, Color(0.9, 0.84, 0.72, 0.78))
	hint.position = Vector2(700, 677)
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

	_start_button.call_deferred("grab_focus")


func _mote_ramp() -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 0.85, 0.55, 0.0))
	g.add_point(0.22, Color(1, 0.85, 0.55, 0.85))
	g.add_point(0.72, Color(1, 0.72, 0.42, 0.65))
	g.set_color(g.get_point_count() - 1, Color(1, 0.65, 0.35, 0.0))
	return g


func _add_stat_chip(parent: HBoxContainer, caption: String, value: String, value_color: Color, tip: String) -> void:
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(172, 64)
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


func _play_intro() -> void:
	_title_block.modulate.a = 0.0
	_title_block.position.y -= 10.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_title_block, "modulate:a", 1.0, 0.6).set_delay(0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_title_block, "position:y", _title_block.position.y + 10.0, 0.65).set_delay(0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	focus_entered.connect(_on_focus_entered)


func _on_focus_entered() -> void:
	pass


func _on_start_pressed() -> void:
	if _transitioning:
		return
	_transitioning = true
	_start_button.disabled = true
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.32).set_trans(Tween.TRANS_SINE)
	await tw.finished
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_quit_pressed() -> void:
	get_tree().quit()


# ------------------------------------------------------------------ settings
func _open_settings() -> void:
	if _settings_overlay != null:
		return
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
		_settings_overlay.queue_free()
		_settings_overlay = null
		_settings_values.clear()
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color.a = 0.0
	_options_button.call_deferred("grab_focus")
