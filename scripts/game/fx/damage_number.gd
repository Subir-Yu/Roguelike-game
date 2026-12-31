class_name DamageNumber
extends Node2D
## Floating combat text (damage, crits, healing) drawn with the pixel font.
## 性能：用单个 Node2D 自绘文字（预加载字体、无子 Label、无主题覆盖），
## 比每次生成都新建 Label + 多项主题覆盖轻得多，描边/阴影保持原样式。

const FONT: Font = preload("res://assets/fonts/fusion-pixel-10px-zh_hans.ttf")
const OUTLINE_COLOR := Color(0.03, 0.05, 0.08, 1.0)
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.45)

var _life: float = 0.65
var _t: float = 0.0
var _rise: float = 36.0
var _text: String = ""
var _color: Color = Color.WHITE
var _font_size: int = 16


func setup(text: String, color: Color, crit: bool = false, font_size: int = 16, lifetime: float = 0.65) -> void:
	_life = lifetime
	_text = text
	_color = color
	_font_size = font_size + (8 if crit else 0)
	z_index = 60
	if crit:
		scale = Vector2(1.25, 1.25)
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	var p: float = clampf(_t / _life, 0.0, 1.0)
	global_position.y -= _rise * delta * (1.05 - p * 0.7)
	if _t >= _life:
		queue_free()
		return
	modulate.a = 1.0 - smoothstep(0.55, 1.0, p)


func _draw() -> void:
	if _text.is_empty():
		return
	# 160 宽的居中文本框，中心约在 y=-5（与原 Label 布局一致）。
	var pos := Vector2(-80.0, -5.0 + float(_font_size) * 0.36)
	draw_string(FONT, pos + Vector2(0.0, 2.0), _text, HORIZONTAL_ALIGNMENT_CENTER, 160.0, _font_size, SHADOW_COLOR)
	draw_string_outline(FONT, pos, _text, HORIZONTAL_ALIGNMENT_CENTER, 160.0, _font_size, 5, OUTLINE_COLOR)
	draw_string(FONT, pos, _text, HORIZONTAL_ALIGNMENT_CENTER, 160.0, _font_size, _color)
