extends SceneTree
## 主菜单局外成长流程回归：真实窗口点击 + 键盘导航 + 存档往返（1920×1080 下结构同）
## 需要隔离存档与真实窗口（非 --headless），运行：
##   MINGYUE_SAVE_PATH=<tmp>/progress.cfg MINGYUE_SETTINGS_PATH=<tmp>/settings.cfg \
##   MINGYUE_QA_OUT=<tmp>/shots godot --path . --resolution 1280x720 --script tests/menu_meta_flow.gd
## 覆盖：修行阁（参悟/装备/淬炼/满级/金币不足）、侠客录（解锁/切换/立绘兜底/禁用态）、
## 江湖状态浮层（九项数据/收集详情）、焦点圈定与返回、设置兼容、1280x720 版式边界、存档耐用性回读。

var menu
var meta: Node
var failures: Array[String] = []
var out_dir: String = ""
var save_path: String = ""
var layout_log: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures.append(label)


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join("%s.png" % name))
	print("CAPTURE ", name)


func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text.replace(" ", "") == text.replace(" ", "") and (node as Button).is_visible_in_tree():
		return node
	for ch in node.get_children():
		var r := _find_button(ch, text)
		if r != null:
			return r
	return null


func _find_key(node: Node, key: String) -> Button:
	if node is Button and node.has_meta("focus_key") and str(node.get_meta("focus_key")) == key and (node as Button).is_visible_in_tree():
		return node
	for ch in node.get_children():
		var r := _find_key(ch, key)
		if r != null:
			return r
	return null


func _key_btn(key: String) -> Button:
	var b: Button = _find_key(menu, key)
	if b == null:
		print("  (missing button with focus_key=%s)" % key)
	return b


func _move_mouse(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	root.push_input(mm)
	await process_frame


func _click(c: Control) -> void:
	if c == null:
		return
	var pos: Vector2 = c.get_global_rect().get_center()
	await _move_mouse(pos)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = pos
	down.global_position = pos
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(down)
	await process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = pos
	up.global_position = pos
	root.push_input(up)
	await process_frame
	await process_frame


func _press_key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	root.push_input(ev)
	await process_frame
	var rel := InputEventKey.new()
	rel.physical_keycode = code
	rel.keycode = code
	rel.pressed = false
	root.push_input(rel)
	await process_frame
	await process_frame


func _click_btn(key: String) -> void:
	await _click(_key_btn(key))
	await _wait(0.12)


func _click_text(text: String) -> void:
	await _click(_find_button(menu, text))
	await _wait(0.12)


func _focus_owner_key() -> String:
	var fo = menu.get_viewport().gui_get_focus_owner()
	if fo == null or not is_instance_valid(fo):
		return "<none>"
	if fo.has_meta("focus_key"):
		return str(fo.get_meta("focus_key"))
	if fo == _study_button_ref():
		return "main:study"
	if fo == _roster_button_ref():
		return "main:roster"
	if fo == menu._status_button:
		return "main:status"
	if fo == menu._options_button:
		return "main:options"
	if fo == menu._start_button:
		return "main:start"
	return "<%s:%s>" % [fo.get_class(), str(fo.name)]


func _study_button_ref():
	return menu._study_button


func _roster_button_ref():
	return menu._roster_button


func _notice() -> String:
	var lbl = menu.find_child("OverlayNotice", true, false)
	return str(lbl.text) if lbl != null else "<none>"


func _overlay() -> Control:
	if menu._study_overlay != null:
		return menu._study_overlay
	if menu._roster_overlay != null:
		return menu._roster_overlay
	return null


func _stat_text(uid: String, stat: String) -> String:
	var row = menu.find_child("UltStat_%s_%s" % [uid, stat], true, false)
	if row == null:
		return "<no row>"
	var val = row.get_node_or_null("Value")
	return str(val.text) if val != null else "<no value>"


func _pips_filled(uid: String, stat: String) -> int:
	var row = menu.find_child("UltStat_%s_%s" % [uid, stat], true, false)
	if row == null:
		return -1
	var n := 0
	for ch in row.get_children():
		if ch is HBoxContainer:
			for pip in ch.get_children():
				if pip is Panel:
					var sb = (pip as Panel).get_theme_stylebox("panel")
					if sb is StyleBoxFlat and (sb as StyleBoxFlat).bg_color.a > 0.5:
						n += 1
	return n


func _chip(key: String) -> String:
	var lbl = menu._stat_values.get(key, null)
	return str(lbl.text) if lbl != null and is_instance_valid(lbl) else "<no chip>"


func _coin_pill_text() -> String:
	var t = menu.find_child("CoinText", true, false)
	return str(t.text) if t != null else "<no pill>"


func _collect_oob(node: Node, bad: Array[String]) -> void:
	for ch in node.get_children():
		if ch is Control:
			var c := ch as Control
			if c.is_visible_in_tree():
				var r := c.get_global_rect()
				if r.position.x < -0.5 or r.position.y < -0.5 or r.end.x > 1280.5 or r.end.y > 720.5:
					bad.append("%s[%s]%s" % [str(c.name), c.get_class(), str(r)])
		_collect_oob(ch, bad)


func _check_bounds(node: Node, label: String) -> void:
	var bad: Array[String] = []
	_collect_oob(node, bad)
	var detail := ""
	for i in range(mini(bad.size(), 5)):
		detail += bad[i] + " ; "
	_check(bad.is_empty(), "%s: every visible Control fits inside 1280x720%s" % [label, (" -- " + detail) if detail != "" else ""])


func _rect_line(label: String, c: Control) -> void:
	var r := c.get_global_rect()
	layout_log.append("%s: pos=(%.1f, %.1f) size=(%.1f, %.1f) end=(%.1f, %.1f)" % [label, r.position.x, r.position.y, r.size.x, r.size.y, r.end.x, r.end.y])


func _dump_layout(tag: String) -> void:
	print("---- layout ", tag, " ----")
	for line in layout_log:
		print("  ", line)
	layout_log.clear()


func _check_menu_layout(tag: String) -> void:
	var tb: Control = menu._title_block
	var mb: Control = menu.find_child("MenuButtons", true, false)
	var nav: Control = menu.find_child("NavGrid", true, false)
	var sb: Control = menu.find_child("StatusButton", true, false)
	layout_log.clear()
	_rect_line("title_block", tb)
	for ch in tb.get_children():
		if ch is Control:
			_rect_line("  title_child:%s" % str(ch.get_class()), ch as Control)
	_rect_line("MenuButtons", mb)
	for ch in mb.get_children():
		if ch is GridContainer:
			_rect_line("  NavGrid", ch as Control)
			for b in ch.get_children():
				_rect_line("    nav:%s" % str((b as Button).text.replace(" ", "")), b as Control)
		else:
			_rect_line("  start", ch as Control)
	var footer: Control = menu._footer_credit
	_rect_line("footer_credit", footer)
	var hint = menu.find_child("*", false, false)
	_dump_layout(tag)
	_check(menu.find_child("RecordRow", true, false) == null and menu.find_child("ProfileRow", true, false) == null, "%s: old record/profile chips removed from main menu" % tag)
	_check(sb != null and nav != null and sb.get_parent() == nav, "%s: StatusButton sits inside NavGrid" % tag)
	_check(tb.get_global_rect().end.y <= mb.get_global_rect().position.y + 0.5, "%s: title block bottom (%0.f) above MenuButtons top (%0.f)" % [tag, tb.get_global_rect().end.y, mb.get_global_rect().position.y])
	_check(mb.get_global_rect().end.y <= 678.0, "%s: MenuButtons bottom (%0.f) above the bottom divider at y=678" % [tag, mb.get_global_rect().end.y])
	_check(footer.get_global_rect().end.y <= 720.0, "%s: footer credit bottom (%0.f) inside the screen" % [tag, footer.get_global_rect().end.y])
	var overlap := false
	for ch in tb.get_children():
		if ch is Control and (ch as Control).get_global_rect().intersects(mb.get_global_rect()):
			overlap = true
			print("  title child overlaps MenuButtons: ", (ch as Control).get_class(), " ", (ch as Control).get_global_rect())
	_check(not overlap, "%s: title block children do not intersect MenuButtons" % tag)
	_check_bounds(menu, tag)


func _dump_overlay_layout(tag: String) -> void:
	var overlay: Control = _overlay()
	if overlay == null:
		return
	layout_log.clear()
	var panel: Control = overlay.find_child("StudyPanel", true, false)
	if panel == null:
		panel = overlay.find_child("RosterPanel", true, false)
	_rect_line("panel", panel)
	for ch in panel.get_children():
		if ch is Control:
			_rect_line("  panel_child:" + str(ch.get_class()), ch as Control)
			for g in (ch as Control).get_children():
				if g is Control:
					_rect_line("    - " + str(g.get_class()), g as Control)
	var cards = overlay.find_child("StudyCards", true, false)
	if cards == null:
		cards = overlay.find_child("RosterCards", true, false)
	if cards != null:
		for card in cards.get_children():
			_rect_line("  card:" + str(card.name), card as Control)
			for sub in card.get_children():
				if sub is Control:
					for sub2 in (sub as Control).get_children():
						if sub2 is Control:
							_rect_line("      " + str(sub2.get_class()), sub2 as Control)
	_dump_layout(tag)


func _check_overlay_layout(tag: String) -> void:
	var overlay: Control = _overlay()
	var panel: Control = overlay.find_child("StudyPanel", true, false)
	if panel == null:
		panel = overlay.find_child("RosterPanel", true, false)
	_check(panel != null, "%s: overlay panel exists" % tag)
	if panel == null:
		return
	var pr := panel.get_global_rect()
	_check(pr.position.x >= 24.0 and pr.position.y >= 24.0 and pr.end.x <= 1256.0 and pr.end.y <= 696.0, "%s: overlay panel %s stays inside the 1280x720 viewport with margin" % [tag, str(pr)])
	var vp := Rect2(0, 0, 1280, 720)
	_check(pr.position.x >= 0 and pr.end.x <= 1280 and pr.position.y >= 0 and pr.end.y <= 720, "%s: panel within viewport" % tag)
	# HBox card rows must not overlap each other; cards must stay inside the panel.
	var cards = overlay.find_child("StudyCards", true, false)
	if cards == null:
		cards = overlay.find_child("RosterCards", true, false)
	var kids := []
	for card in cards.get_children():
		if card is Control:
			kids.append(card)
	var cards_ok := true
	for i in range(kids.size()):
		var r: Rect2 = (kids[i] as Control).get_global_rect()
		if not pr.encloses(r):
			cards_ok = false
		for j in range(i + 1, kids.size()):
			if r.intersects((kids[j] as Control).get_global_rect()):
				cards_ok = false
	_check(cards_ok, "%s: cards do not overlap and stay inside the panel" % tag)
	_check_bounds(overlay, tag)


func _watchdog() -> void:
	await create_timer(200.0).timeout
	print("WATCHDOG_TIMEOUT")
	quit(1)


func _run() -> void:
	save_path = OS.get_environment("MINGYUE_SAVE_PATH")
	if save_path.is_empty():
		print("REFUSED: set MINGYUE_SAVE_PATH to an isolated file")
		quit(2)
		return
	out_dir = OS.get_environment("MINGYUE_QA_OUT")
	if out_dir.is_empty():
		out_dir = ProjectSettings.globalize_path("res://tests/shots/menu_meta_flow")
	DirAccess.make_dir_recursive_absolute(out_dir)
	_watchdog()
	await process_frame
	await process_frame
	meta = root.get_node_or_null("MetaProgression")
	if meta == null:
		print("REFUSED: MetaProgression autoload missing")
		quit(2)
		return
	change_scene_to_file("res://scenes/menus/main_menu/main_menu.tscn")
	await process_frame
	await process_frame
	await _wait(1.4)
	menu = current_scene
	_check(menu != null and menu.has_method("_open_study") and menu.has_method("_open_roster"), "main menu loaded with study/roster entry points")
	if menu == null or not menu.has_method("_open_study"):
		_finish()
		return

	# ------------------------------------------------------------ fresh profile
	_check(meta.coins == 0 and meta.get_equipped_ultimate() == "lone_moon" and meta.get_selected_character() == "swordsman", "fresh profile: coins 0, lone_moon equipped, swordsman selected")
	_check(_chip("coins") == "<no chip>" and _chip("character") == "<no chip>" and _chip("ultimate") == "<no chip>", "main menu itself keeps no stat chips")
	await _capture("01_menu_fresh")
	_check_menu_layout("menu_fresh")
	_check(_find_button(menu, "修行阁") != null, "修行阁 button exists")
	_check(_find_button(menu, "侠客录") != null, "侠客录 button exists")
	_check(_find_button(menu, "江湖状态") != null, "江湖状态 button exists")
	_check(_find_button(menu, "踏入长夜》") != null and _find_button(menu, "江湖设置") != null and _find_button(menu, "退出江湖") != null, "original start/settings/quit buttons kept")

	# ------------------------------------------------------------ status overlay (fresh profile)
	await _click_text("江湖状态")
	await _wait(0.25)
	_check(menu._status_overlay != null, "status overlay opens from real click on 江湖状态")
	if menu._status_overlay != null:
		var sp: Control = menu._status_overlay.find_child("StatusPanel", true, false)
		_check(sp != null, "status panel exists")
		if sp != null:
			var spr := sp.get_global_rect()
			_check(spr.position.x >= 24.0 and spr.position.y >= 24.0 and spr.end.x <= 1256.0 and spr.end.y <= 696.0, "status panel %s stays inside 1280x720 with margin" % str(spr))
		_check(_chip("coins") == "0" and _chip("embers") == "0" and _chip("best_time") == "00:00" and _chip("best_kills") == "0", "status fresh chips coin/ember/time/kills (got %s/%s/%s/%s)" % [_chip("coins"), _chip("embers"), _chip("best_time"), _chip("best_kills")])
		_check(_chip("stage") == GameData.stage_name(meta.get_selected_stage()), "status chip 当前关卡 mirrors selection (got %s)" % _chip("stage"))
		_check(_chip("total_runs") == str(meta.total_runs) and _chip("victories") == str(meta.victories), "status chips 出征次数/通关次数 mirror meta")
		_check(_chip("win_rate") == "—", "win rate is — with zero runs (got %s)" % _chip("win_rate"))
		_check(_chip("characters") == "1 / %d" % GameData.CHARACTER_ORDER.size(), "status chip 侠客收集 shows 1 / total (got %s)" % _chip("characters"))
		_check(_chip("character") == "<no chip>" and _chip("ultimate") == "<no chip>", "status keeps nine chips only")
		_check(_focus_owner_key() == "back", "status overlay focuses back (got %s)" % _focus_owner_key())
		await _capture("02_status_fresh")
		_check_bounds(menu._status_overlay, "status_fresh")
		var escaped_st: Array[String] = []
		for i in range(4):
			await _press_key(KEY_TAB)
			await _wait(0.05)
			var fks := _focus_owner_key()
			if fks != "back":
				escaped_st.append("tab=%s" % fks)
		_check(escaped_st.is_empty(), "status overlay keyboard focus stays on back (escaped: %s)" % ", ".join(escaped_st))
		await _press_key(KEY_ESCAPE)
		await _wait(0.15)
		_check(menu._status_overlay == null, "ESC closes status overlay")
		_check(_focus_owner_key() == "main:status", "focus returns to 江湖状态 after ESC (got %s)" % _focus_owner_key())
		_check(_chip("coins") == "<no chip>" and menu._stat_values.is_empty(), "stat chips removed from main menu after closing status")
		_check(menu._fade_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE and menu._fade_rect.color.a == 0.0, "dim layer restored after closing status")

	# ------------------------------------------------------------ seeded profile chips
	meta.coins = 80
	meta.embers = 1366
	meta.best_time = 73.0
	meta.best_kills = 57
	meta.total_runs = 4
	meta.victories = 1
	menu._refresh_menu_stats()
	_check(_chip("coins") == "<no chip>", "refresh without open status keeps main menu chip-free")
	await _click_text("江湖状态")
	await _wait(0.25)
	_check(menu._status_overlay != null, "status overlay reopens for seeded profile")
	if menu._status_overlay != null:
		_check(_chip("embers") == "1366" and _chip("best_time") == "01:13" and _chip("best_kills") == "57", "record chips refresh on open (ember=%s time=%s kills=%s)" % [_chip("embers"), _chip("best_time"), _chip("best_kills")])
		_check(_chip("coins") == "80", "coins chip shows 80 when status opens (got %s)" % _chip("coins"))
		_check(_chip("total_runs") == "4" and _chip("victories") == "1" and _chip("win_rate") == "25%", "runs/victories/win rate chips (%s/%s/%s)" % [_chip("total_runs"), _chip("victories"), _chip("win_rate")])
		# real click on 返回 closes the overlay and restores focus
		var back_btn: Button = _key_btn("back")
		_check(back_btn != null, "status overlay has a back button")
		if back_btn != null:
			await _click(back_btn)
			await _wait(0.2)
		_check(menu._status_overlay == null, "status closes from real click on 返回")
		_check(_focus_owner_key() == "main:status", "focus returns to 江湖状态 after 返回 (got %s)" % _focus_owner_key())
		_check(_chip("coins") == "<no chip>", "seeded status close clears chips again")

	# ------------------------------------------------------------ study: poor state
	await _click_text("修行阁")
	await _wait(0.3)
	if menu._study_overlay == null:
		await _click_text("修行阁")
		await _wait(0.3)
	_check(menu._study_overlay != null, "study overlay opens from real click on 修行阁")
	if menu._study_overlay == null:
		_finish()
		return
	_check(_coin_pill_text() == "金币  80", "study header coin pill shows 80 (got %s)" % _coin_pill_text())
	var act_lone := _key_btn("study:act:lone_moon")
	var act_sun := _key_btn("study:act:sunfire_edict")
	var act_myriad := _key_btn("study:act:myriad_swords")
	_check(act_lone != null and act_sun != null and act_myriad != null, "three ultimate action buttons exist")
	_check(act_lone.disabled and act_lone.text.replace(" ", "") == "已装备", "starter lone_moon is owned+equipped (button: %s)" % act_lone.text)
	_check(act_sun.disabled and act_sun.text.contains("金币不足") and act_sun.text.contains("220"), "sunfire_edict (220) disabled as 金币不足 with 80 coins (button: %s)" % act_sun.text)
	_check(act_myriad.disabled and act_myriad.text.contains("金币不足") and act_myriad.text.contains("320"), "myriad_swords (320) disabled as 金币不足 with 80 coins (button: %s)" % act_myriad.text)
	_check(_key_btn("study:up:lone_moon:charge").disabled == false and _key_btn("study:up:lone_moon:charge").text == "升级 40", "lone_moon charge upgrade enabled at 40 (got %s)" % _key_btn("study:up:lone_moon:charge").text)
	_check(_key_btn("study:up:lone_moon:damage").text == "升级 55" and _key_btn("study:up:lone_moon:range").text == "升级 35", "lone_moon damage=55 range=35 upgrade costs shown")
	_check(_key_btn("study:up:sunfire_edict:charge").disabled and _key_btn("study:up:sunfire_edict:charge").text == "须先参悟", "unowned ultimate upgrades disabled 须先参悟 (got %s)" % _key_btn("study:up:sunfire_edict:charge").text)
	_check(_stat_text("lone_moon", "charge") == "蓄力速度 ×1.00" and _stat_text("lone_moon", "damage") == "每段伤害 70" and _stat_text("lone_moon", "range") == "作用半径 225", "base stat texts rendered (%s | %s | %s)" % [_stat_text("lone_moon", "charge"), _stat_text("lone_moon", "damage"), _stat_text("lone_moon", "range")])
	_check(_pips_filled("lone_moon", "charge") == 0, "pips start empty (filled=%d)" % _pips_filled("lone_moon", "charge"))
	_check(_focus_owner_key() == "study:up:lone_moon:charge", "initial focus lands on first enabled action (got %s)" % _focus_owner_key())
	await _capture("03_study_poor")
	await _dump_overlay_layout("study_poor")
	_check_overlay_layout("study_poor")

	# real click on a disabled buy button must do nothing
	await _click(act_sun)
	await _wait(0.15)
	_check(meta.coins == 80 and not meta.has_ultimate("sunfire_edict"), "clicking disabled 金币不足 buy button changes nothing")
	# clicking a card body / description must not close or mutate
	var card_lone = menu.find_child("UltCard_lone_moon", true, false)
	await _click(card_lone)
	await _wait(0.1)
	_check(menu._study_overlay != null and meta.coins == 80, "clicking a card body keeps overlay open and state intact")

	# ------------------------------------------------------------ ESC closes and restores focus
	await _press_key(KEY_ESCAPE)
	await _wait(0.15)
	_check(menu._study_overlay == null, "ESC closes study overlay")
	_check(menu._fade_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE and menu._fade_rect.color.a == 0.0, "dim layer restored after closing study")
	_check(_focus_owner_key() == "main:study", "focus returns to 修行阁 button after ESC (got %s)" % _focus_owner_key())
	_check(_chip("coins") == "<no chip>" and menu._stat_values.is_empty(), "main menu stays chip-free after closing study (got %s)" % _chip("coins"))

	# ------------------------------------------------------------ study: rich state
	meta.coins = 520
	menu._refresh_menu_stats()
	await _click_text("修行阁")
	await _wait(0.3)
	_check(menu._study_overlay != null, "study overlay reopens")
	_check(_coin_pill_text() == "金币  520", "coin pill shows 520 (got %s)" % _coin_pill_text())
	act_sun = _key_btn("study:act:sunfire_edict")
	act_myriad = _key_btn("study:act:myriad_swords")
	_check(act_sun.disabled == false and act_sun.text.replace(" ", "") == "参悟·220金币", "sunfire buy button enabled as 参悟 · 220 金币 (got %s)" % act_sun.text)
	_check(act_myriad.disabled == false and act_myriad.text.replace(" ", "") == "参悟·320金币", "myriad affordable at 520 shows 参 悟 · 320 金币 (got %s)" % act_myriad.text)
	for stat in ["charge", "damage", "range"]:
		var ub := _key_btn("study:up:sunfire_edict:%s" % stat)
		_check(ub.disabled and ub.text == "须先参悟", "unowned sunfire %s upgrade disabled" % stat)
	await _capture("04_study_rich")

	# keyboard: Tab / arrows must never escape the overlay to the menu buttons behind the dim layer
	var escaped: Array[String] = []
	for i in range(14):
		var fk0 := _focus_owner_key()
		if not (fk0.begins_with("study:") or fk0 == "back"):
			escaped.append("tab#%d=%s" % [i, fk0])
		await _press_key(KEY_TAB)
		await _wait(0.05)
	for dir in [KEY_DOWN, KEY_RIGHT, KEY_UP, KEY_LEFT]:
		for i in range(4):
			await _press_key(dir)
			await _wait(0.05)
			var fk := _focus_owner_key()
			if not (fk.begins_with("study:") or fk == "back"):
				escaped.append("dir%s#%d=%s" % [str(dir), i, fk])
	_check(escaped.is_empty(), "keyboard focus stays inside the study overlay (escaped: %s)" % ", ".join(escaped))
	# Tab until lone_moon's 伤害 upgrade is focused, then buy it with Enter (real keyboard activation)
	var reached := _focus_owner_key() == "study:up:lone_moon:damage"
	for i in range(24):
		if reached:
			break
		await _press_key(KEY_TAB)
		await _wait(0.05)
		reached = _focus_owner_key() == "study:up:lone_moon:damage"
	_check(reached, "Tab reaches lone_moon 伤害 upgrade (focus=%s)" % _focus_owner_key())

	# upgrade lone_moon damage: 520 - 55 = 465, level 1, "每段伤害 91"
	await _press_key(KEY_ENTER)
	await _wait(0.25)
	_check(meta.coins == 465, "damage upgrade costs 55 coins (coins=%d)" % meta.coins)
	_check(meta.ultimate_upgrade_level("lone_moon", "damage") == 1, "lone_moon damage level = 1")
	_check(_stat_text("lone_moon", "damage") == "每段伤害 91", "damage text 每段伤害 91 (got %s)" % _stat_text("lone_moon", "damage"))
	_check(_pips_filled("lone_moon", "damage") == 1, "one damage pip lit (got %d)" % _pips_filled("lone_moon", "damage"))
	_check(_coin_pill_text() == "金币  465", "coin pill updates to 465 after upgrade (got %s)" % _coin_pill_text())
	_check(_notice().contains("伤害") and _notice().contains("1/4") and _notice().contains("55"), "upgrade notice mentions 伤害 1/4 55 (got: %s)" % _notice())
	_check(_key_btn("study:up:lone_moon:damage").text == "升级 110", "next damage upgrade cost doubles to 110 (got %s)" % _key_btn("study:up:lone_moon:damage").text)
	_check(_focus_owner_key() == "study:up:lone_moon:damage", "focus stays on the same upgrade button after rebuild (got %s)" % _focus_owner_key())
	_check(_chip("coins") == "<no chip>" and menu._stat_values.is_empty(), "main menu stays chip-free after upgrade (got %s)" % _chip("coins"))

	await _click_btn("study:up:lone_moon:charge")
	_check(meta.coins == 425 and meta.ultimate_upgrade_level("lone_moon", "charge") == 1, "charge upgrade costs 40 (coins=%d level=%d)" % [meta.coins, meta.ultimate_upgrade_level("lone_moon", "charge")])
	_check(_stat_text("lone_moon", "charge") == "蓄力速度 ×1.25", "charge text ×1.25 (got %s)" % _stat_text("lone_moon", "charge"))
	await _click_btn("study:up:lone_moon:range")
	_check(meta.coins == 390 and meta.ultimate_upgrade_level("lone_moon", "range") == 1, "range upgrade costs 35 (coins=%d level=%d)" % [meta.coins, meta.ultimate_upgrade_level("lone_moon", "range")])
	_check(_stat_text("lone_moon", "range") == "作用半径 259", "range text 259 (got %s)" % _stat_text("lone_moon", "range"))
	_check(_focus_owner_key() == "study:up:lone_moon:range", "focus on range upgrade after rebuild (got %s)" % _focus_owner_key())
	_check(_notice().contains("范围") and _notice().contains("35"), "range upgrade notice (got: %s)" % _notice())
	await _capture("05_study_upgraded")

	# buy sunfire_edict: 390 - 220 = 170, NOT auto-equipped because lone_moon is equipped
	await _click_btn("study:act:sunfire_edict")
	_check(meta.has_ultimate("sunfire_edict") and meta.ultimate_upgrade_level("sunfire_edict", "charge") == 0, "sunfire_edict purchased")
	_check(meta.coins == 170, "sunfire purchase costs 220 (coins=%d)" % meta.coins)
	_check(meta.get_equipped_ultimate() == "lone_moon", "equipped ultimate stays lone_moon after buying a second one")
	act_sun = _key_btn("study:act:sunfire_edict")
	act_lone = _key_btn("study:act:lone_moon")
	_check(act_sun.disabled == false and act_sun.text.replace(" ", "") == "装备此招", "sunfire CTA becomes 装 备 此 招 (got %s)" % act_sun.text)
	_check(act_lone.disabled and act_lone.text.replace(" ", "") == "已装备", "lone_moon CTA stays 已 装 备 (got %s)" % act_lone.text)
	_check(_stat_text("sunfire_edict", "charge") == "蓄力速度 ×1.00" and _stat_text("sunfire_edict", "damage") == "每段伤害 42" and _stat_text("sunfire_edict", "range") == "作用半径 250", "sunfire base stats (%s | %s | %s)" % [_stat_text("sunfire_edict", "charge"), _stat_text("sunfire_edict", "damage"), _stat_text("sunfire_edict", "range")])
	_check(_key_btn("study:up:sunfire_edict:charge").disabled == false and _key_btn("study:up:sunfire_edict:charge").text == "升级 40", "sunfire charge upgrade now enabled at 40 (got %s)" % _key_btn("study:up:sunfire_edict:charge").text)
	_check(_key_btn("study:up:sunfire_edict:range").text == "升级 35", "sunfire range upgrade cost 35")
	_check(_notice().contains("已参悟") and _notice().contains("220") and _notice().contains("赤霄敕"), "buy notice mentions 赤霄敕 220 (got: %s)" % _notice())
	_check(_chip("ultimate") == "<no chip>" and meta.get_equipped_ultimate() == "lone_moon", "equipped ultimate stays in overlay only before equipping")
	await _capture("06_study_bought")

	# equip sunfire
	await _click_btn("study:act:sunfire_edict")
	_check(meta.get_equipped_ultimate() == "sunfire_edict", "equip_ultimate switched to sunfire_edict")
	_check(meta.coins == 170, "equipping is free (coins=%d)" % meta.coins)
	_check(_chip("ultimate") == "<no chip>" and meta.get_equipped_ultimate() == "sunfire_edict", "equip updates state, main menu keeps no ultimate chip")
	_check(_key_btn("study:act:sunfire_edict").disabled and _key_btn("study:act:sunfire_edict").text.replace(" ", "") == "已装备", "sunfire CTA now 已 装 备 disabled")
	_check(_key_btn("study:act:lone_moon").disabled == false and _key_btn("study:act:lone_moon").text.replace(" ", "") == "装备此招", "lone_moon CTA now 装 备 此 招")
	_check(_notice().contains("已装备") and _notice().contains("赤霄敕"), "equip notice (got: %s)" % _notice())
	await _capture("07_study_equipped")
	# switch back and forth once
	await _click_btn("study:act:lone_moon")
	_check(meta.get_equipped_ultimate() == "lone_moon" and _chip("ultimate") == "<no chip>", "can equip lone_moon again")
	await _click_btn("study:act:sunfire_edict")
	_check(meta.get_equipped_ultimate() == "sunfire_edict" and _chip("ultimate") == "<no chip>", "and back to sunfire_edict")

	# ------------------------------------------------------------ study: max level clamp
	await _press_key(KEY_ESCAPE)
	await _wait(0.15)
	_check(menu._study_overlay == null, "ESC closes study again")
	meta.coins = 2000
	menu._refresh_menu_stats()
	await _click_text("修行阁")
	await _wait(0.3)
	_check(_coin_pill_text() == "金币  2000", "coin pill 2000 (got %s)" % _coin_pill_text())
	var expected_costs := [40, 80, 120, 160]
	var spent := 0
	for i in range(4):
		await _click_btn("study:up:sunfire_edict:charge")
		spent += expected_costs[i]
		var lvl: int = meta.ultimate_upgrade_level("sunfire_edict", "charge")
		_check(lvl == i + 1 and meta.coins == 2000 - spent, "sunfire charge upgrade #%d: level=%d coins=%d (cost %d)" % [i + 1, lvl, meta.coins, expected_costs[i]])
		_check(_pips_filled("sunfire_edict", "charge") == i + 1, "charge pips lit = %d (got %d)" % [i + 1, _pips_filled("sunfire_edict", "charge")])
	_check(meta.coins == 1600, "four upgrades cost 400 total (coins=%d)" % meta.coins)
	_check(_stat_text("sunfire_edict", "charge") == "蓄力速度 ×2.00", "maxed charge text ×2.00 (got %s)" % _stat_text("sunfire_edict", "charge"))
	var maxed_btn := _key_btn("study:up:sunfire_edict:charge")
	_check(maxed_btn.disabled and maxed_btn.text == "已满级", "maxed upgrade button disabled 已满级 (got %s)" % maxed_btn.text)
	_check(_focus_owner_key() == "back", "focus falls back to 返回 when the upgraded stat is maxed (got %s)" % _focus_owner_key())
	_check(_notice().contains("4/4") and _notice().contains("160"), "last upgrade notice shows 4/4 and 160 (got: %s)" % _notice())
	await _capture("08_study_maxed")
	await _dump_overlay_layout("study_maxed")
	_check_overlay_layout("study_maxed")

	# handler-level failure paths (defensive, buttons normally prevent these)
	menu._on_study_upgrade_pressed("sunfire_edict", "charge")
	await _wait(0.15)
	_check(meta.coins == 1600 and _notice().contains("已满级"), "handler: upgrading a maxed stat is refused with 满级 notice (got: %s)" % _notice())
	menu._on_study_upgrade_pressed("myriad_swords", "charge")
	await _wait(0.15)
	_check(meta.coins == 1600 and _notice().contains("尚未参悟"), "handler: upgrading an unowned ultimate is refused with 尚未参悟 (got: %s)" % _notice())
	await _press_key(KEY_ESCAPE)
	await _wait(0.15)
	_check(menu._study_overlay == null and _focus_owner_key() == "main:study", "study closed via ESC after handler tests, focus on 修行阁 (got %s)" % _focus_owner_key())

	# ------------------------------------------------------------ roster: poor state
	meta.coins = 100
	menu._refresh_menu_stats()
	await _click_text("侠客录")
	await _wait(0.3)
	if menu._roster_overlay == null:
		await _click_text("侠客录")
		await _wait(0.3)
	_check(menu._roster_overlay != null, "roster overlay opens from real click on 侠客录")
	if menu._roster_overlay == null:
		_finish()
		return
	_check(_coin_pill_text() == "金币  100", "roster coin pill 100 (got %s)" % _coin_pill_text())
	var act_sword := _key_btn("roster:act:swordsman")
	var act_dancer := _key_btn("roster:act:blade_dancer")
	_check(act_sword != null and act_dancer != null, "both hero action buttons exist")
	_check(act_sword.disabled and act_sword.text.replace(" ", "") == "当前出战", "swordsman is 当前出战 (button: %s)" % act_sword.text)
	_check(act_dancer.disabled and act_dancer.text.contains("金币不足") and act_dancer.text.contains("180"), "blade_dancer (180) disabled as 金币不足 with 100 coins (button: %s)" % act_dancer.text)
	var sword_art := ResourceLoader.exists("res://assets/art/characters/swordsman/frames/idle_0.png")
	var dancer_art := ResourceLoader.exists("res://assets/art/characters/blade_dancer/frames/idle_0.png")
	print("  art present: swordsman=%s blade_dancer=%s" % [str(sword_art), str(dancer_art)])
	var card_sword = menu.find_child("HeroCard_swordsman", true, false)
	var card_dancer = menu.find_child("HeroCard_blade_dancer", true, false)
	_check(card_sword != null and card_dancer != null, "both hero cards exist")
	var sword_piece = card_sword.find_child("PortraitArt", true, false)
	var dancer_piece = card_dancer.find_child("PortraitArt", true, false)
	if sword_art:
		_check(sword_piece is TextureRect and (sword_piece as TextureRect).texture != null, "swordsman portrait uses real TextureRect art")
	else:
		_check(card_sword.find_child("PortraitGlyph", true, false) != null, "swordsman portrait falls back to glyph panel")
	if dancer_art:
		_check(dancer_piece is TextureRect and (dancer_piece as TextureRect).texture != null, "blade_dancer portrait uses real TextureRect art (file present)")
	else:
		_check(dancer_piece == null and card_dancer.find_child("PortraitGlyph", true, false) != null, "blade_dancer portrait falls back to colored glyph panel (art missing)")
	# fallback branch, independent of whether art-meta has delivered blade_dancer frames yet
	var cfg_missing: Dictionary = GameData.character_cfg("blade_dancer").duplicate(true)
	cfg_missing["frames"] = "res://assets/art/characters/_no_such_hero/frames"
	cfg_missing["art_key"] = "characters/_no_such_hero"
	var fb: Control = menu._build_portrait_content("_no_such_hero", cfg_missing, false)
	_check(fb != null and fb.name == "PortraitGlyph" and fb.get_child_count() == 2 and fb.get_child(1) is Label and str((fb.get_child(1) as Label).text) == "绯", "missing frame PNG falls back to colored glyph panel with hero glyph 绯")
	if fb != null:
		fb.free()
	var cfg_empty: Dictionary = GameData.character_cfg("swordsman").duplicate(true)
	cfg_empty["frames"] = ""
	cfg_empty["art_key"] = "characters/_no_such_hero"
	var fb2: Control = menu._build_portrait_content("swordsman", cfg_empty, true)
	_check(fb2 != null and fb2.name == "PortraitArt" and (fb2 as TextureRect).texture != null and str(fb2.get_meta("art_source", "")) == "frames", "empty frames config falls back to the default pixel frames dir and loads the real art")
	if fb2 != null:
		fb2.free()
	# AI 侠客立绘、专属兵器图谱与主菜单背景：四名可操作侠客均走覆盖资源
	_check(ArtRegistry.override_available("ui/menu_backdrop"), "AI main menu backdrop override exists")
	var menu_backdrop = menu.find_child("Backdrop", true, false)
	_check(menu_backdrop is TextureRect and menu_backdrop.texture is Texture2D and str((menu_backdrop as TextureRect).texture.resource_path).ends_with("ai_generated/ui/menu_backdrop.png"), "main menu Backdrop uses the AI menu background")
	for cid in GameData.CHARACTER_ORDER:
		var ccfg: Dictionary = GameData.character_cfg(str(cid))
		var art_key: String = str(ccfg.get("art_key", ""))
		_check(art_key != "" and ArtRegistry.override_available(art_key + "/portrait"), "AI portrait override exists for %s (%s/portrait)" % [str(cid), art_key])
		var wkey: String = "weapons/%s" % str(ccfg.get("start_weapon", ""))
		_check(ArtRegistry.override_available(wkey), "AI weapon illustration exists for %s (%s)" % [str(cid), wkey])
		var card_n = menu.find_child("HeroCard_%s" % str(cid), true, false)
		var p_n = card_n.find_child("PortraitArt", true, false) if card_n != null else null
		var p_ok: bool = p_n is TextureRect and (p_n as TextureRect).texture is Texture2D and str(p_n.get_meta("art_source", "")) == "ai"
		if p_ok:
			p_ok = (p_n as TextureRect).texture.get_width() >= 256
		_check(p_ok, "%s roster card shows the AI portrait" % str(cid))
		var w_art = card_n.find_child("WeaponArt", true, false) if card_n != null else null
		var w_ok: bool = w_art is TextureRect and (w_art as TextureRect).texture is Texture2D and str(w_art.get_meta("art_source", "")) == "ai"
		if w_ok:
			w_ok = (w_art as TextureRect).texture.get_width() >= 256
		_check(w_ok, "%s roster card shows the AI exclusive weapon illustration (%s)" % [str(cid), wkey])
	await _capture("09_roster_poor")
	await _dump_overlay_layout("roster_poor")
	_check_overlay_layout("roster_poor")

	# clicking the disabled unlock button and then the card body must do nothing
	await _click(act_dancer)
	await _wait(0.15)
	_check(meta.coins == 100 and not meta.has_character("blade_dancer"), "clicking disabled 金币不足 unlock button changes nothing")
	await _click(card_dancer)
	await _wait(0.1)
	_check(menu._roster_overlay != null and not meta.has_character("blade_dancer") and meta.coins == 100, "clicking a hero card body changes nothing")

	await _press_key(KEY_ESCAPE)
	await _wait(0.15)
	_check(menu._roster_overlay == null and _focus_owner_key() == "main:roster", "ESC closes roster, focus on 侠客录 (got %s)" % _focus_owner_key())
	_check(menu._fade_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE and menu._fade_rect.color.a == 0.0, "dim layer restored after closing roster")

	# ------------------------------------------------------------ roster: unlock + select
	meta.coins = 500
	menu._refresh_menu_stats()
	await _click_text("侠客录")
	await _wait(0.3)
	_check(menu._roster_overlay != null, "roster reopens at 500 coins")
	_check(_coin_pill_text() == "金币  500", "roster coin pill 500 (got %s)" % _coin_pill_text())
	act_dancer = _key_btn("roster:act:blade_dancer")
	_check(act_dancer.disabled == false and act_dancer.text.replace(" ", "") == "解锁·180金币", "blade_dancer unlock enabled as 解 锁 · 180 金币 (got %s)" % act_dancer.text)
	await _capture("10_roster_rich")

	# keyboard: focus must stay inside the roster overlay (Tab + all arrows)
	var escaped_r: Array[String] = []
	for i in range(10):
		var fk0 := _focus_owner_key()
		if not (fk0.begins_with("roster:") or fk0 == "back"):
			escaped_r.append("tab#%d=%s" % [i, fk0])
		await _press_key(KEY_TAB)
		await _wait(0.05)
	for dir in [KEY_DOWN, KEY_UP, KEY_LEFT, KEY_RIGHT]:
		for i in range(3):
			await _press_key(dir)
			await _wait(0.05)
			var fk := _focus_owner_key()
			if not (fk.begins_with("roster:") or fk == "back"):
				escaped_r.append("dir%s#%d=%s" % [str(dir), i, fk])
	_check(escaped_r.is_empty(), "keyboard focus stays inside the roster overlay (escaped: %s)" % ", ".join(escaped_r))

	await _click_btn("roster:act:blade_dancer")
	_check(meta.has_character("blade_dancer") and meta.get_selected_character() == "blade_dancer", "unlock buys blade_dancer and selects her")
	_check(meta.coins == 320, "unlock costs 180 (coins=%d)" % meta.coins)
	_check(_notice().contains("已解锁") and _notice().contains("绯月剑姬") and _notice().contains("180"), "unlock notice (got: %s)" % _notice())
	_check(_chip("coins") == "<no chip>" and _chip("character") == "<no chip>", "main menu keeps no chips after unlock (coins chip=%s)" % _chip("coins"))
	_check(_key_btn("roster:act:blade_dancer").disabled and _key_btn("roster:act:blade_dancer").text.replace(" ", "") == "当前出战", "blade_dancer CTA becomes 当 前 出 战 disabled")
	act_sword = _key_btn("roster:act:swordsman")
	_check(act_sword.disabled == false and act_sword.text.replace(" ", "") == "选择出战", "swordsman CTA becomes enabled 选 择 出 战 (got %s)" % act_sword.text)
	_check(_focus_owner_key() == "roster:act:swordsman", "focus moves to the other hero's enabled CTA after unlock (got %s)" % _focus_owner_key())
	var blade_art_now := ResourceLoader.exists("res://assets/art/characters/blade_dancer/frames/idle_0.png")
	card_dancer = menu.find_child("HeroCard_blade_dancer", true, false)
	if blade_art_now:
		_check(card_dancer.find_child("PortraitArt", true, false) is TextureRect, "blade_dancer shows real art once unlocked")
	else:
		_check(card_dancer.find_child("PortraitGlyph", true, false) != null, "blade_dancer still shows glyph fallback")
	await _capture("11_roster_unlocked")
	await _dump_overlay_layout("roster_unlocked")
	_check_overlay_layout("roster_unlocked")

	# select swordsman (owned, not selected)
	await _click_btn("roster:act:swordsman")
	_check(meta.get_selected_character() == "swordsman" and meta.coins == 320, "selecting an owned hero is free (selected=%s coins=%d)" % [meta.get_selected_character(), meta.coins])
	_check(_chip("character") == "<no chip>" and meta.get_selected_character() == "swordsman", "main menu keeps no hero chip after selection")
	_check(_notice().contains("已选择") and _notice().contains("孤刃客"), "select notice (got: %s)" % _notice())
	_check(_key_btn("roster:act:swordsman").disabled and _key_btn("roster:act:blade_dancer").disabled == false, "swordsman becomes 当前出战, blade_dancer becomes selectable")
	_check(_focus_owner_key() == "back", "focus falls back to 返回 when the selected hero's CTA disables (got %s)" % _focus_owner_key())
	# select blade_dancer again
	await _click_btn("roster:act:blade_dancer")
	_check(meta.get_selected_character() == "blade_dancer" and _chip("character") == "<no chip>", "blade_dancer selected again (got %s)" % meta.get_selected_character())

	# close with the real 返回 button
	await _click_text("返回")
	await _wait(0.2)
	_check(menu._roster_overlay == null, "roster closes from real click on 返回")
	_check(_focus_owner_key() == "main:roster", "focus returns to 侠客录 after 返回 (got %s)" % _focus_owner_key())
	_check(menu._fade_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE and menu._fade_rect.color.a == 0.0, "dim layer restored after 返回")
	_check(_chip("coins") == "<no chip>" and _chip("character") == "<no chip>" and _chip("ultimate") == "<no chip>" and menu._stat_values.is_empty(), "main menu stays chip-free after roster (coins chip=%s)" % _chip("coins"))
	await _capture("12_menu_after")
	_check_menu_layout("menu_after")

	# ------------------------------------------------------------ settings still works + mutual exclusion
	await _click_text("江湖设置")
	await _wait(0.25)
	if menu._settings_overlay == null:
		await _click_text("江湖设置")
		await _wait(0.25)
	_check(menu._settings_overlay != null, "settings overlay still opens")
	var escaped_s: Array[String] = []
	for i in range(12):
		var fk0 := _focus_owner_key()
		if fk0.begins_with("main:"):
			escaped_s.append("tab#%d=%s" % [i, fk0])
		await _press_key(KEY_TAB)
		await _wait(0.05)
	_check(escaped_s.is_empty(), "keyboard focus stays inside the settings overlay (escaped: %s)" % ", ".join(escaped_s))
	menu._open_study()
	menu._open_roster()
	await _wait(0.1)
	_check(menu._study_overlay == null and menu._roster_overlay == null, "study/roster refuse to open while settings is open")
	await _press_key(KEY_ESCAPE)
	await _wait(0.15)
	_check(menu._settings_overlay == null, "ESC now closes settings overlay")
	_check(_focus_owner_key() == "main:options", "focus returns to 江湖设置 after ESC (got %s)" % _focus_owner_key())
	_check(menu._fade_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE and menu._fade_rect.color.a == 0.0, "dim layer restored after settings")
	# opening settings is refused while study is open
	await _click_text("修行阁")
	await _wait(0.25)
	_check(menu._study_overlay != null, "study opens again for exclusion check")
	menu._open_settings()
	await _wait(0.1)
	_check(menu._settings_overlay == null, "settings refuses to open while study is open")
	# handler-level insufficient purchase (direct call with poor wallet)
	meta.coins = 10
	menu._on_study_buy_pressed("myriad_swords")
	await _wait(0.15)
	_check(not meta.has_ultimate("myriad_swords") and meta.coins == 10, "handler: buy with insufficient coins is refused")
	_check(_notice().contains("金币不足") and _notice().contains("320") and _notice().contains("10"), "insufficient notice mentions 320 and 10 (got: %s)" % _notice())
	await _capture("14_study_insufficient_notice")
	menu._on_study_equip_pressed("myriad_swords")
	await _wait(0.15)
	_check(_notice().contains("无法装备") and meta.get_equipped_ultimate() == "sunfire_edict", "handler: equipping an unowned ultimate is refused (got: %s)" % _notice())
	await _press_key(KEY_ESCAPE)
	await _wait(0.15)
	_check(menu._study_overlay == null and _focus_owner_key() == "main:study", "final study ESC close (got %s)" % _focus_owner_key())

	# ------------------------------------------------------------ save file + reload persistence
	var cfg := ConfigFile.new()
	var err := cfg.load(save_path)
	_check(err == OK, "progress file written at isolated path (%s)" % save_path)
	if err == OK:
		_check(int(cfg.get_value("progress", "coins", -1)) == 320, "saved coins = 320, the last state MetaProgression saved (got %s)" % str(cfg.get_value("progress", "coins", "?")))
		_check(str(cfg.get_value("progress", "equipped_ultimate", "")) == "sunfire_edict", "saved equipped_ultimate = sunfire_edict (got %s)" % str(cfg.get_value("progress", "equipped_ultimate", "?")))
		_check(str(cfg.get_value("progress", "selected_character", "")) == "blade_dancer", "saved selected_character = blade_dancer (got %s)" % str(cfg.get_value("progress", "selected_character", "?")))
		_check(int(cfg.get_value("ultimate:lone_moon", "charge", -1)) == 1 and int(cfg.get_value("ultimate:lone_moon", "damage", -1)) == 1 and int(cfg.get_value("ultimate:lone_moon", "range", -1)) == 1, "saved lone_moon levels charge/damage/range = 1/1/1")
		_check(int(cfg.get_value("ultimate:sunfire_edict", "charge", -1)) == 4, "saved sunfire_edict charge = 4 (got %s)" % str(cfg.get_value("ultimate:sunfire_edict", "charge", "?")))
		_check(not cfg.has_section("ultimate:myriad_swords"), "myriad_swords never purchased and not saved")
		_check(bool(cfg.get_value("characters", "blade_dancer", false)) == true, "saved characters.blade_dancer = true")
	# verify the saved values round-trip through a fresh menu instance
	meta.load_progress()
	change_scene_to_file("res://scenes/menus/main_menu/main_menu.tscn")
	await process_frame
	await process_frame
	await _wait(1.4)
	menu = current_scene
	_check(menu != null and menu.has_method("_open_study"), "menu reloads from saved progress")
	if menu != null and menu.has_method("_open_study"):
		_check(_chip("coins") == "<no chip>" and _chip("character") == "<no chip>" and _chip("ultimate") == "<no chip>", "reloaded main menu itself is chip-free")
		await _capture("13_menu_reloaded")
		_check_menu_layout("menu_reloaded")
		await _click_text("江湖状态")
		await _wait(0.25)
		if menu._status_overlay != null:
			_check(_chip("coins") == "320" and _chip("embers") == "1366" and _chip("best_kills") == "57", "reloaded status shows saved coins/embers/kills (%s/%s/%s)" % [_chip("coins"), _chip("embers"), _chip("best_kills")])
			_check(_chip("characters") == "2 / %d" % GameData.CHARACTER_ORDER.size(), "reloaded status counts unlocked blade_dancer (got %s)" % _chip("characters"))
			_check(_chip("stage") == GameData.stage_name(meta.get_selected_stage()), "reloaded status shows selected stage (got %s)" % _chip("stage"))
			await _capture("13b_status_reloaded")
			await _press_key(KEY_ESCAPE)
			await _wait(0.15)
			_check(menu._status_overlay == null and _focus_owner_key() == "main:status", "reloaded status closes with ESC (focus=%s)" % _focus_owner_key())
		else:
			_check(false, "reloaded status overlay opens")
		await _click_text("修行阁")
		await _wait(0.3)
		if menu._study_overlay != null:
			_check(_key_btn("study:up:sunfire_edict:charge").disabled and _key_btn("study:up:sunfire_edict:charge").text == "已满级", "reloaded study still shows sunfire charge 已满级")
			_check(_stat_text("sunfire_edict", "charge") == "蓄力速度 ×2.00" and _stat_text("lone_moon", "damage") == "每段伤害 91", "reloaded study stat values persisted")
			_check(_key_btn("study:act:blade_dancer") == null and _key_btn("study:act:sunfire_edict").text.replace(" ", "") == "已装备", "reloaded equipped ultimate still 赤霄敕")
			await _press_key(KEY_ESCAPE)
			await _wait(0.15)
			await _click_text("侠客录")
			await _wait(0.3)
			if menu._roster_overlay != null:
				_check(_key_btn("roster:act:blade_dancer").disabled and _key_btn("roster:act:blade_dancer").text.replace(" ", "") == "当前出战", "reloaded roster shows blade_dancer 当前出战")
				_check(_key_btn("roster:act:swordsman").disabled == false and _key_btn("roster:act:swordsman").text.replace(" ", "") == "选择出战", "reloaded roster lets swordsman be selected")
				await _press_key(KEY_ESCAPE)
	_finish()


func _finish() -> void:
	print("MENU_FLOW_FAILURES=%d" % failures.size())
	for f in failures:
		print("  FAILED: ", f)
	quit(0 if failures.is_empty() else 1)
