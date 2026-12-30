extends SceneTree
## Generates resources/themes/moonlit_blade.tres.
## Run with: godot --headless --path . --script tools/build_theme.gd

const OUT_PATH := "res://resources/themes/moonlit_blade.tres"

var title_font: Font
var body_font: Font
var pixel_font: Font


func _init() -> void:
	title_font = load("res://assets/fonts/MaShanZheng-Regular.ttf")
	body_font = load("res://assets/fonts/ZCOOLXiaoWei-Regular.ttf")
	pixel_font = load("res://assets/fonts/fusion-pixel-10px-zh_hans.ttf")
	if title_font == null or body_font == null:
		push_error("Fonts must be imported before building the theme.")
		quit(1)
		return
	var theme := Theme.new()
	theme.default_font = body_font
	theme.default_font_size = 20
	_label(theme)
	_button(theme)
	_panels(theme)
	_inputs(theme)
	_misc(theme)
	var err := ResourceSaver.save(theme, OUT_PATH)
	if err != OK:
		push_error("Theme save failed: %s" % err)
		quit(1)
		return
	print("[theme] saved ", OUT_PATH)
	quit(0)


func flat(bg: Color, border: Color, width: int = 1, radius: int = 4, margin_h: int = 16, margin_v: int = 10, accent_left: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin_h
	s.content_margin_right = margin_h
	s.content_margin_top = margin_v
	s.content_margin_bottom = margin_v
	if accent_left.a > 0.0:
		s.border_color = accent_left
		s.border_width_left = 4
		s.border_width_top = width
		s.border_width_right = width
		s.border_width_bottom = width
		# border_color is single; use accent only when border blends well
	return s


func _label(theme: Theme) -> void:
	theme.set_color("font_color", "Label", Color("#ece5d4"))
	theme.set_color("font_shadow_color", "Label", Color(0.0, 0.0, 0.0, 0.55))
	theme.set_constant("shadow_offset_x", "Label", 1)
	theme.set_constant("shadow_offset_y", "Label", 2)
	theme.set_font("font", "Label", body_font)
	theme.set_font_size("font_size", "Label", 20)
	theme.set_font("normal_font", "RichTextLabel", body_font)
	theme.set_font_size("normal_font_size", "RichTextLabel", 20)
	theme.set_color("default_color", "RichTextLabel", Color("#ece5d4"))
	theme.set_font("bold_font", "RichTextLabel", body_font)
	theme.set_font("italics_font", "RichTextLabel", body_font)


func _button(theme: Theme) -> void:
	var normal := flat(Color(0.055, 0.102, 0.153, 0.88), Color("#33546a"), 1, 4, 24, 11)
	normal.border_color = Color("#6b4f35")
	normal.border_width_left = 3
	normal.border_width_top = 1
	normal.border_width_right = 1
	normal.border_width_bottom = 1
	normal.shadow_color = Color(0.0, 0.0, 0.0, 0.32)
	normal.shadow_size = 4
	normal.shadow_offset = Vector2(0, 2)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.105, 0.196, 0.255, 0.96)
	hover.border_color = Color("#e0ad5a")
	hover.border_width_left = 4
	hover.shadow_color = Color(0.85, 0.6, 0.28, 0.2)
	hover.shadow_size = 8
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.31, 0.11, 0.12, 0.96)
	pressed.border_color = Color("#e0ad5a")
	pressed.border_width_left = 4
	var focus := hover.duplicate() as StyleBoxFlat
	focus.bg_color = Color(0.09, 0.17, 0.23, 0.94)
	focus.border_color = Color("#f3d9a0")
	focus.border_width_left = 4
	focus.expand_margin_left = 3
	focus.expand_margin_right = 3
	focus.expand_margin_top = 3
	focus.expand_margin_bottom = 3
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.07, 0.09, 0.12, 0.6)
	disabled.border_color = Color("#3a4149")
	disabled.border_width_left = 3
	for type_name in ["Button", "OptionButton", "MenuButton"]:
		theme.set_stylebox("normal", type_name, normal)
		theme.set_stylebox("hover", type_name, hover)
		theme.set_stylebox("pressed", type_name, pressed)
		theme.set_stylebox("focus", type_name, focus)
		theme.set_stylebox("disabled", type_name, disabled)
		theme.set_color("font_color", type_name, Color("#e9dfc8"))
		theme.set_color("font_hover_color", type_name, Color("#ffe4ad"))
		theme.set_color("font_pressed_color", type_name, Color("#ffe4ad"))
		theme.set_color("font_focus_color", type_name, Color("#fff0cb"))
		theme.set_color("font_disabled_color", type_name, Color("#6e7880"))
		theme.set_color("icon_normal_color", type_name, Color("#e9dfc8"))
		theme.set_color("icon_hover_color", type_name, Color("#ffe4ad"))
		theme.set_font("font", type_name, title_font)
		theme.set_font_size("font_size", type_name, 27)
	# Option buttons are compact form controls: body face, smaller size.
	for type_name in ["OptionButton", "MenuButton"]:
		theme.set_font("font", type_name, body_font)
		theme.set_font_size("font_size", type_name, 19)
	theme.set_color("font_color", "CheckButton", Color("#e9dfc8"))
	theme.set_color("font_hover_color", "CheckButton", Color("#ffe4ad"))
	theme.set_color("font_pressed_color", "CheckButton", Color("#ffe4ad"))
	theme.set_color("font_focus_color", "CheckButton", Color("#fff0cb"))
	theme.set_font("font", "CheckButton", body_font)
	theme.set_font_size("font_size", "CheckButton", 19)
	theme.set_color("font_color", "CheckBox", Color("#e9dfc8"))
	theme.set_color("font_hover_color", "CheckBox", Color("#ffe4ad"))
	theme.set_color("font_pressed_color", "CheckBox", Color("#ffe4ad"))
	theme.set_font("font", "CheckBox", body_font)
	theme.set_font_size("font_size", "CheckBox", 19)


func _panels(theme: Theme) -> void:
	var panel := flat(Color(0.047, 0.078, 0.118, 0.96), Color("#8a6a42"), 1, 6, 22, 18)
	panel.shadow_color = Color(0.0, 0.0, 0.0, 0.5)
	panel.shadow_size = 16
	panel.shadow_offset = Vector2(0, 6)
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_stylebox("panel", "Panel", panel)
	theme.set_stylebox("panel", "PopupMenu", panel)
	theme.set_stylebox("panel", "PopupPanel", panel)
	theme.set_color("font_color", "PopupMenu", Color("#ece5d4"))
	theme.set_color("font_hover_color", "PopupMenu", Color("#ffe4ad"))
	theme.set_font("font", "PopupMenu", body_font)
	theme.set_font_size("font_size", "PopupMenu", 19)
	theme.set_stylebox("hover", "PopupMenu", flat(Color("#1a3548"), Color("#e0ad5a"), 1, 3, 12, 6))
	theme.set_stylebox("panel", "TooltipPanel", flat(Color("#0b1420"), Color("#8a6a42"), 1, 4, 12, 8))
	theme.set_font("font", "TooltipLabel", body_font)
	theme.set_font_size("font_size", "TooltipLabel", 17)
	theme.set_color("font_color", "TooltipLabel", Color("#e9dfc8"))
	var tabs := flat(Color(0.06, 0.1, 0.15, 0.9), Color("#3c5c70"), 1, 4, 16, 8)
	var tab_selected := flat(Color(0.12, 0.2, 0.26, 0.96), Color("#e0ad5a"), 1, 4, 16, 8)
	theme.set_stylebox("tab_selected", "TabContainer", tab_selected)
	theme.set_stylebox("tab_unselected", "TabContainer", tabs)
	theme.set_stylebox("tab_hovered", "TabContainer", tab_selected)
	theme.set_color("font_selected_color", "TabContainer", Color("#ffe4ad"))
	theme.set_color("font_unselected_color", "TabContainer", Color("#b8c2c6"))
	theme.set_font("font", "TabContainer", body_font)
	theme.set_font_size("font_size", "TabContainer", 19)


func _inputs(theme: Theme) -> void:
	for type_name in ["LineEdit", "TextEdit"]:
		var normal := flat(Color(0.03, 0.055, 0.085, 0.95), Color("#3c5c70"), 1, 3, 12, 8)
		var focus := normal.duplicate() as StyleBoxFlat
		focus.border_color = Color("#e0ad5a")
		focus.border_width_bottom = 2
		theme.set_stylebox("normal", type_name, normal)
		theme.set_stylebox("focus", type_name, focus)
		theme.set_stylebox("read_only", type_name, normal)
		theme.set_color("font_color", type_name, Color("#ece5d4"))
		theme.set_color("font_placeholder_color", type_name, Color("#6f8391"))
		theme.set_color("caret_color", type_name, Color("#f0d7a0"))
		theme.set_color("selection_color", type_name, Color(0.88, 0.68, 0.36, 0.35))
		theme.set_font("font", type_name, body_font)
		theme.set_font_size("font_size", type_name, 19)
	# Sliders: flat ink track with a bright gold fill.
	var track := flat(Color(0.03, 0.055, 0.085, 0.95), Color("#3c5c70"), 1, 4, 2, 4)
	var fill := flat(Color("#c39045"), Color("#e0ad5a"), 1, 4, 2, 4)
	theme.set_stylebox("slider", "HSlider", track)
	theme.set_stylebox("grabber_area", "HSlider", fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var scroll_track := flat(Color(0.03, 0.055, 0.085, 0.85), Color("#263a48"), 1, 4, 2, 2)
	var scroll_grab := flat(Color("#8a6a42"), Color("#c79a58"), 1, 4, 2, 2)
	theme.set_stylebox("scroll", "VScrollBar", scroll_track)
	theme.set_stylebox("grabber", "VScrollBar", scroll_grab)
	theme.set_stylebox("grabber_highlight", "VScrollBar", scroll_grab)
	theme.set_stylebox("grabber_pressed", "VScrollBar", scroll_grab)


func _misc(theme: Theme) -> void:
	theme.set_constant("separation", "HBoxContainer", 12)
	theme.set_constant("separation", "VBoxContainer", 10)
	theme.set_stylebox("panel", "PopupPanel", flat(Color(0.047, 0.078, 0.118, 0.97), Color("#8a6a42"), 1, 6, 18, 14))
	theme.set_stylebox("background", "ProgressBar", flat(Color(0.02, 0.04, 0.06, 0.9), Color("#3c5c70"), 1, 3, 0, 0))
	theme.set_stylebox("fill", "ProgressBar", flat(Color("#c39045"), Color("#e0ad5a"), 1, 3, 0, 0))
	theme.set_color("font_color", "ProgressBar", Color("#fff0cb"))
	theme.set_font("font", "ProgressBar", pixel_font)
	theme.set_font_size("font_size", "ProgressBar", 16)
