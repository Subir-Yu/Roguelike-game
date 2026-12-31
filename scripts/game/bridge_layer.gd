class_name BridgeLayer
extends Node2D
## 河面上的木桥独立成层：位于着色器河面之上、地面与土路之下（相对 ArenaGround z=1/2）。

var ground: Node = null
var _bridge_tex: Texture2D = null
var _last_center: Vector2 = Vector2(1e12, 1e12)


func setup(ground_ref: Node) -> void:
	ground = ground_ref
	z_index = 2
	_bridge_tex = ArtRegistry.texture("environment/bridge", "res://assets/art/ai_generated/environment/bridge.png")


func _process(_delta: float) -> void:
	if ground == null:
		return
	var center: Vector2 = ground._last_center if ground._last_center.x < 1e11 else Vector2.ZERO
	if center.distance_squared_to(_last_center) > 0.25:
		_last_center = center
		queue_redraw()


func _draw() -> void:
	var center: Vector2 = _last_center if _last_center.x < 1e11 else Vector2.ZERO
	for by in GameData.bridges_in_range(center.y - 360.0, center.y + 360.0):
		var cx: float = GameData.river_x(by)
		if absf(cx - center.x) > 480.0:
			continue
		if _bridge_tex != null:
			var half_len: float = GameData.BRIDGE_HALF_LENGTH
			var half_h: float = GameData.BRIDGE_DRAW_HALF_HEIGHT
			var rect: Rect2 = Rect2(cx - half_len, by - half_h, half_len * 2.0, half_h * 2.0)
			draw_texture_rect(_bridge_tex, Rect2(rect.position + Vector2(3.0, 6.0), rect.size), false, Color(0.0, 0.0, 0.0, 0.42))
			draw_texture_rect(_bridge_tex, rect, false)
			continue
		var half_len: float = GameData.BRIDGE_HALF_LENGTH
		var half_w: float = 30.0
		draw_rect(Rect2(cx - half_len, by - half_w + 4.0, half_len * 2.0, half_w * 2.0), Color(0, 0, 0, 0.35))
		draw_rect(Rect2(cx - half_len, by - half_w, half_len * 2.0, half_w * 2.0), Color("#5b3e29"))
		for i in range(-9, 10):
			draw_line(Vector2(cx + float(i) * 12.0, by - half_w), Vector2(cx + float(i) * 12.0, by + half_w), Color("#3f2b1c"), 1.6)
		draw_line(Vector2(cx - half_len, by - half_w + 5.0), Vector2(cx + half_len, by - half_w + 5.0), Color("#8d6a44"), 3.0)
		draw_line(Vector2(cx - half_len, by + half_w - 5.0), Vector2(cx + half_len, by + half_w - 5.0), Color("#8d6a44"), 3.0)
