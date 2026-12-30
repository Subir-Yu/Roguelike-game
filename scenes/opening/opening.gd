extends Control
## 开场静帧：轻量、可跳过，向主菜单过渡。
## 若希望直接进入主菜单，可在 project.godot 将 run/main_scene 指向
## res://scenes/menus/main_menu/main_menu.tscn（当前默认即为主菜单）。

const MENU_SCENE := "res://scenes/menus/main_menu/main_menu.tscn"
var _done: bool = false
var _armed: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("#08111c")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var backdrop := TextureRect.new()
	backdrop.texture = ArtRegistry.texture("ui/menu_backdrop", "res://assets/art/ui/menu_backdrop@4x.png")
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.modulate = Color(0.55, 0.62, 0.72, 1.0)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.03, 0.05, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(box)
	var small := Label.new()
	small.text = "M A A A C K   G O D O T   G A M E   T E M P L A T E   ·   项 目 基 座"
	small.add_theme_font_override("font", preload("res://assets/fonts/fusion-pixel-10px-zh_hans.ttf"))
	small.add_theme_font_size_override("font_size", 17)
	small.add_theme_color_override("font_color", Color("#c9b585"))
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(small)
	var title := Label.new()
	title.text = "孤刃长夜"
	title.add_theme_font_override("font", preload("res://assets/fonts/MaShanZheng-Regular.ttf"))
	title.add_theme_font_size_override("font_size", 112)
	title.add_theme_color_override("font_color", Color("#f3dfb0"))
	title.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.9))
	title.add_theme_constant_override("outline_size", 10)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := Label.new()
	sub.text = "美术由 agent-sprite-forge 打造   ·   玩法骨架：类吸血鬼幸存者 / 土豆兄弟"
	sub.add_theme_font_override("font", preload("res://assets/fonts/ZCOOLXiaoWei-Regular.ttf"))
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", Color("#c8c1b3"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var hint := Label.new()
	hint.name = "Hint"
	hint.text = "按任意键 / 点击，启程"
	hint.add_theme_font_override("font", preload("res://assets/fonts/ZCOOLXiaoWei-Regular.ttf"))
	hint.add_theme_font_size_override("font_size", 19)
	hint.add_theme_color_override("font_color", Color(0.88, 0.8, 0.64, 0.0))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	var tw := create_tween()
	tw.tween_interval(0.45)
	tw.tween_callback(func(): _armed = true)
	tw.tween_property(hint, "modulate:a", 1.0, 0.4).from(0.4)
	tw.tween_interval(1.6)
	tw.tween_callback(_finish)
	hint.modulate.a = 0.75


func _unhandled_input(event: InputEvent) -> void:
	if not _armed:
		return
	if (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed) or (event is InputEventJoypadButton and event.pressed):
		_finish()
		get_viewport().set_input_as_handled()


func _finish() -> void:
	if _done:
		return
	_done = true
	get_tree().change_scene_to_file(MENU_SCENE)
