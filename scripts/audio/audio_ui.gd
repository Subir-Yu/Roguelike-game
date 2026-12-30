extends RefCounted
## 孤刃长夜 · 界面音效小工具
##
## 给任意 BaseButton 挂上悬停 / 按下音效。所有声音都走 AudioDirector 的 4 通道 + 50ms 冷却池，
## 因此扫过一排按钮也不会叠成一团；每个按钮的挂载是幂等的，重复调用不会重复连接信号。

const HOVER_SFX := "ui_hover"
const CLICK_SFX := "ui_click"


static func attach(button: BaseButton, with_hover: bool = true) -> void:
	if button == null or button.has_meta("audio_ui_attached"):
		return
	button.set_meta("audio_ui_attached", true)
	if with_hover:
		button.mouse_entered.connect(_on_hover.bind(button))
	button.pressed.connect(_on_pressed)


static func attach_tree(root: Node, with_hover: bool = true) -> void:
	if root == null:
		return
	if root is BaseButton:
		attach(root, with_hover)
	for child in root.get_children():
		attach_tree(child, with_hover)


static func _on_hover(button: BaseButton) -> void:
	if button == null or button.disabled or not button.is_visible_in_tree():
		return
	AudioDirector.play_sfx(HOVER_SFX)


static func _on_pressed() -> void:
	AudioDirector.play_sfx(CLICK_SFX)
