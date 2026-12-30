class_name DamageNumber
extends Node2D
## Floating combat text (damage, crits, healing) drawn with the pixel font.

var _life: float = 0.65
var _t: float = 0.0
var _rise: float = 36.0
var _label: Label


func setup(text: String, color: Color, crit: bool = false, font_size: int = 16, lifetime: float = 0.65) -> void:
	_life = lifetime
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size = Vector2(160, 26)
	label.position = Vector2(-80, -18)
	label.add_theme_font_override("font", load("res://assets/fonts/fusion-pixel-10px-zh_hans.ttf"))
	label.add_theme_font_size_override("font_size", font_size + (8 if crit else 0))
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.08, 1.0))
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	add_child(label)
	_label = label
	z_index = 60
	if crit:
		scale = Vector2(1.25, 1.25)


func _process(delta: float) -> void:
	_t += delta
	var p: float = clampf(_t / _life, 0.0, 1.0)
	global_position.y -= _rise * delta * (1.05 - p * 0.7)
	if _label != null:
		_label.modulate.a = 1.0 - smoothstep(0.55, 1.0, p)
	if _t >= _life:
		queue_free()
