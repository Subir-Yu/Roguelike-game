extends SceneTree
## HUD 重排自测（桌面与触屏各跑一次）：
##   MINGYUE_TOUCH=0 HMS -> Godot --headless --path . --script tests/test_hud_layout.gd
## 覆盖：顶部全宽经验条与境界徽章、左上兵器/心法背包、主角脚下独立血条、
## 躲避提示/对话/触屏控件的布局边界、1366 宽度以外的 1280x720 画布内不越界。

var _fails: int = 0
var _passes: int = 0
var _game: Node
var _touch: Node


func _ok(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS  " + label)
	else:
		_fails += 1
		print("FAIL  " + label)


func _initialize() -> void:
	_run.call_deferred()


func _finish() -> void:
	print("HUD_LAYOUT_SUMMARY mode=%s passes=%d failures=%d" % ["touch" if _touch != null and _touch.is_touch() else "desktop", _passes, _fails])
	quit(1 if _fails > 0 else 0)


func _clear_enemies() -> void:
	for e in _game.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	_game.enemies.clear()
	_game._spawn_accum = -600.0


func _run() -> void:
	var isolated_save := ProjectSettings.globalize_path("user://qa/hud_layout_progress.cfg")
	DirAccess.make_dir_recursive_absolute(isolated_save.get_base_dir())
	OS.set_environment("MINGYUE_SAVE_PATH", isolated_save)
	DirAccess.remove_absolute(isolated_save)

	_touch = root.get_node_or_null("TouchMode")
	_ok(_touch != null, "TouchMode autoload exists")
	if _touch == null:
		_finish()
		return

	var packed: PackedScene = load("res://scenes/game/game.tscn")
	_ok(packed != null, "game.tscn loads")
	if packed == null:
		_finish()
		return
	_game = packed.instantiate()
	root.add_child(_game)
	await process_frame
	await process_frame
	await process_frame
	_clear_enemies()
	_ok(_game.state == _game.State.RUNNING, "game boots in RUNNING state")
	var p = _game.player
	_ok(p != null, "player exists")

	# ---- 顶部：全宽薄经验条 + 左上等级徽章
	var xp_bar: ProgressBar = _game._xp_bar
	_ok(xp_bar != null and xp_bar.get_parent() == _game._hud, "XP bar lives in HUD root")
	_ok(xp_bar.position == Vector2.ZERO, "XP bar anchored at top-left of viewport")
	_ok(xp_bar.size.x >= 1279.0, "XP bar spans the full 1280 logical width")
	_ok(xp_bar.size.y <= 16.0, "XP bar stays a thin strip (<=16px)")
	var badge: Control = _game._hud.get_node_or_null("LevelBadge")
	_ok(badge != null, "LevelBadge exists")
	if badge != null:
		_ok(badge.position.x <= 24.0 and badge.position.y <= 24.0, "level badge sits at the very top-left")
		_ok(badge.position.y >= xp_bar.position.y + xp_bar.size.y - 0.5, "level badge does not cover XP strip")
	var level_label: Label = _game._level_label
	_ok(level_label != null and level_label.text == "境界 1 重", "level label shows compact realm rank")
	_ok(_game._luck_label != null and badge != null and badge.is_ancestor_of(_game._luck_label), "luck label grouped inside level badge")

	# ---- 左上：兵器（上排）与心法（下排），空态与满配都不越界
	var panel: PanelContainer = _game._loadout_panel
	_ok(panel != null and panel.get_parent() == _game._hud, "loadout panel lives in HUD root")
	_ok(panel.position == Vector2(12, 54), "loadout panel pinned top-left at (12,54) in both modes")
	_ok(panel.position.x < 32.0 and panel.position.y < 160.0, "loadout panel occupies top-left corner")
	_ok(panel.size.x <= 320.0 and panel.size.y <= 88.0, "loadout panel is compact")
	var wrow: HBoxContainer = _game._weapon_row
	var prow: HBoxContainer = _game._passive_row
	_ok(wrow.get_parent().get_parent() == panel and prow.get_parent().get_parent() == panel, "loadout rows parented to panel")
	_ok(wrow.get_index() < prow.get_index(), "weapons row renders above passives row")
	_ok(wrow.get_child_count() == 2, "starter weapon renders one slot plus caption")
	_ok(prow.get_child_count() == 2 and (prow.get_child(1) as Label).text == "尚未习得", "empty passive row shows placeholder")
	var starter_slot: Control = wrow.get_child(1) as Control
	_ok(starter_slot != null and starter_slot.custom_minimum_size == Vector2(34, 34), "weapon slot compact 34x34")
	_ok(starter_slot != null and not str(starter_slot.tooltip_text).is_empty() and "第 1 重" in str(starter_slot.tooltip_text), "weapon slot keeps full tooltip")

	p.weapons = {
		"moon_slash": 5, "gourd_venom": 4, "thunder_seal": 3,
		"peach_boomerang": 3, "bamboo_swords": 2, "coin_darts": 1,
	}
	p.passives = {
		"keen_eye": 3, "breath": 3, "lucky_star": 5, "light_step": 2, "swift_blade": 2,
		"iron_robe": 1, "qi_blood": 2, "spirit_gather": 2, "gilded_luck": 1, "soul_siphon": 1,
	}
	p.stats_changed.emit()
	await process_frame
	await process_frame
	_ok(wrow.get_child_count() == 7, "six acquired weapons render in top row")
	_ok(prow.get_child_count() == 11, "ten acquired passives render in lower row")
	var wpn_slot: Control = wrow.get_child(1) as Control
	_ok(wpn_slot != null and wpn_slot.custom_minimum_size == Vector2(34, 34) and "第 5 重" in str(wpn_slot.tooltip_text), "weapon slot shows level badge and tooltip")
	var psv_slot: Control = prow.get_child(1) as Control
	_ok(psv_slot != null and psv_slot.custom_minimum_size == Vector2(24, 24) and "第 2 重" in str(psv_slot.tooltip_text), "passive slot compact 24x24 with tooltip")
	var prow_right: float = 0.0
	for c in prow.get_children():
		var cc: Control = c as Control
		prow_right = maxf(prow_right, cc.position.x + cc.size.x)
	_ok(prow_right <= panel.size.x - 8.0 + 0.5, "full 10-passive row stays inside panel padding (right=%.1f, inner=%.1f)" % [prow_right, panel.size.x - 8.0])
	var wrow_right: float = 0.0
	for c in wrow.get_children():
		var wc: Control = c as Control
		wrow_right = maxf(wrow_right, wc.position.x + wc.size.x)
	_ok(wrow_right <= panel.size.x - 8.0 + 0.5, "full 6-weapon row stays inside panel padding (right=%.1f, inner=%.1f)" % [wrow_right, panel.size.x - 8.0])

	# ---- 布局互斥：左上徽章/背包、提示、右上斩敌、触屏控件不互相压字
	var xp_rect := Rect2(xp_bar.position, xp_bar.size)
	var badge_rect := Rect2(badge.position, badge.size) if badge != null else Rect2()
	var loadout_rect := Rect2(panel.position, panel.size)
	var toast_rect := Rect2(_game._toast_label.position, _game._toast_label.size)
	var kill_rect := Rect2(_game._hud.get_node("KillPanel").position, _game._hud.get_node("KillPanel").size)
	var timer_box: Control = _game._hud.get_node("TimerBox")
	var timer_rect := Rect2(timer_box.position, timer_box.size)
	var intro: BossIntro = _game._boss_intro
	var portrait_rest: Rect2 = intro.get_portrait_rect()
	var clear_band: Rect2 = intro.get_clear_band()
	_ok(xp_rect.end.y <= badge_rect.position.y + 0.5, "XP strip clears level badge")
	_ok(not badge_rect.intersects(loadout_rect), "level badge clears loadout panel")
	_ok(not loadout_rect.intersects(toast_rect), "loadout panel clears toast")
	_ok(not loadout_rect.intersects(kill_rect), "loadout panel clears kill panel")
	_ok(not loadout_rect.intersects(timer_rect), "loadout panel clears center timer")
	_ok(Rect2(0, 0, 1280, 720).encloses(loadout_rect), "loadout panel inside 1280x720")
	_ok(intro != null and intro.name == "BossIntro" and intro.size == Vector2(1280, 720), "boss intro is a full-screen overlay")
	_ok(intro.mouse_filter == Control.MOUSE_FILTER_IGNORE, "boss intro ignores mouse and touch")
	_ok(not intro.visible, "boss intro hidden before a Boss appears")
	_ok(clear_band.position.y <= 240.0 and clear_band.size.y >= 180.0, "boss intro leaves a tall center band for the hero")
	_ok(portrait_rest.position.y >= clear_band.position.y + 180.0, "boss portrait rests below the center band")
	_ok(portrait_rest.position.x >= 0.0 and portrait_rest.end.x <= 1280.0, "boss portrait stays inside screen width")
	if _touch.is_touch():
		_ok(not Rect2(61, 469, 182, 182).intersects(loadout_rect), "touch joystick clears top-left loadout")
		_ok(not Rect2(1047, 485, 174, 174).intersects(loadout_rect), "touch ultimate button clears top-left loadout")

	# ---- 经验与等级刷新仍然工作
	p.level = 4
	p.xp = 7.25
	p.xp_to_next = 50.0
	p.stats_changed.emit()
	_game._refresh_hud()
	await process_frame
	_ok(is_equal_approx(xp_bar.max_value, 50.0) and is_equal_approx(xp_bar.value, 7.25), "XP bar reflects current XP / next threshold")
	_ok(level_label.text == "境界 4 重", "level label follows player level")
	p.xp = p.xp_to_next
	p.stats_changed.emit()
	_game._refresh_hud()
	_ok(is_equal_approx(xp_bar.value, xp_bar.max_value), "XP bar reaches full at level threshold")

	# ---- 主角脚下：独立世界空间血条，屏幕尺寸恒定且清楚反映伤害
	var bar = p.health_bar
	_ok(bar != null and bar is Control, "player owns a dedicated health bar Control")
	_ok(bar != null and bar.get_parent() == p.hp_bar_root and p.hp_bar_root.get_parent() == p, "health bar is child of player world node")
	_ok(bar != null and bar.size == Vector2(46, 7), "health bar sized 46x7 logical pixels")
	_ok(is_equal_approx(p.hp_bar_root.scale.x, 1.0 / 1.5) and is_equal_approx(p.hp_bar_root.scale.y, 1.0 / 1.5), "health bar cancels camera zoom so screen size stays fixed")
	_ok(is_equal_approx(bar.position.x + bar.size.x * 0.5, 0.0), "health bar horizontally centered below hero")
	_ok(p.hp_bar_root.position.y > 0.0 and p.hp_bar_root.position.y <= 16.0, "health bar anchored just below hero feet")
	_ok(is_equal_approx(bar.size.x * p.hp_bar_root.scale.x * 1.5, 46.0), "on-screen health bar width is 46 logical px")
	var start_x: float = p.hp_bar_root.global_position.x
	var start_y: float = p.hp_bar_root.global_position.y
	p.global_position += Vector2(40, -20)
	await process_frame
	_ok(is_equal_approx(p.hp_bar_root.global_position.x, start_x + 40.0) and is_equal_approx(p.hp_bar_root.global_position.y, start_y - 20.0), "health bar follows player movement")
	p.invuln = 0.0
	p.hp = p.max_hp() * 0.7
	p.stats_changed.emit()
	_ok(is_equal_approx(bar.ratio, 0.7) and int(bar._color_state) == 0, "healthy ratio uses green state")
	p.hp = p.max_hp() * 0.4
	p.stats_changed.emit()
	_ok(is_equal_approx(bar.ratio, 0.4) and int(bar._color_state) == 1, "mid ratio uses amber state")
	p.hp = p.max_hp() * 0.2
	p.stats_changed.emit()
	_ok(is_equal_approx(bar.ratio, 0.2) and int(bar._color_state) == 2, "low ratio uses red state")
	p.heal(p.max_hp() * 2.0)
	_ok(is_equal_approx(bar.ratio, 1.0) and int(bar._color_state) == 0, "healing restores full bar and green state")
	p.invuln = 0.0
	p.hp = p.max_hp()
	p.take_damage(12.0)
	_ok(is_equal_approx(bar.ratio, p.hp / p.max_hp()), "world health bar tracks real incoming damage")

	# ---- 对话期间收起左上背包，关闭后恢复
	_game._open_dialogue()
	_ok(not panel.visible, "loadout panel hidden during dialogue")
	_game._close_dialogue()
	_ok(panel.visible, "loadout panel restored after dialogue")
	await process_frame

	# ---- 倒下时血条隐藏
	p.invuln = 0.0
	p.hp = 1.0
	p.take_damage(99999.0)
	await process_frame
	_ok(not p.alive and not bar.visible, "world health bar hidden when hero falls")

	_finish()
