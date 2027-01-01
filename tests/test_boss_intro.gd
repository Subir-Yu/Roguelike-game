extends SceneTree
## Boss 全屏登场演出回归测试（无头）：
##   MINGYUE_SAVE_PATH=/tmp/qa/progress.cfg godot --headless --path . --script tests/test_boss_intro.gd
## 覆盖：完整时间轴（名字下落 / 立绘升起 / 落位震屏 / 淡出结束）、
## 顶部横幅与底部立绘之间留给主角的中央空带、不拦截输入、
## 六位 Boss 的立绘与主题色、最终 Boss 标签、重复开场重置。

var _passes: int = 0
var _fails: int = 0
var _impacts: int = 0
var _finished: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS  " + label)
	else:
		_fails += 1
		print("FAIL  " + label)


func _on_impact() -> void:
	_impacts += 1


func _on_finished() -> void:
	_finished += 1


func _run() -> void:
	var isolated_save := ProjectSettings.globalize_path("user://qa/boss_intro_progress.cfg")
	DirAccess.make_dir_recursive_absolute(isolated_save.get_base_dir())
	OS.set_environment("MINGYUE_SAVE_PATH", isolated_save)
	DirAccess.remove_absolute(isolated_save)

	var packed: PackedScene = load("res://scenes/game/game.tscn")
	_ok(packed != null, "game.tscn loads")
	if packed == null:
		quit(1)
		return
	var game: Node = packed.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	await process_frame
	# 冻结游戏时钟，下面手动推进演出，避免帧率差异造成波动。
	game.state = game.State.PAUSED
	for e in game.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	game.enemies.clear()
	game._spawn_accum = -100000.0

	var overlay: BossIntro = game._boss_intro
	_ok(overlay != null and overlay.name == "BossIntro", "Game builds a BossIntro layer")
	_ok(is_equal_approx(overlay.DURATION, 3.6), "intro lasts 3.6 seconds")
	_ok(overlay.TOP_BAND_BOTTOM <= 240.0, "top banner stays in the upper third")
	_ok(overlay.get_clear_band().size.y >= 180.0, "center band left for the hero is at least 180px tall")
	_ok(overlay.NAME_BASELINE_Y + 16.0 <= overlay.TOP_BAND_BOTTOM, "name baseline fits above the center band")
	_ok(overlay.SUB_BASELINE_Y <= overlay.TOP_BAND_BOTTOM, "subtitle baseline fits above the center band")
	_ok(overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE, "overlay never intercepts input")
	_ok(not overlay.visible and not overlay.is_playing(), "overlay hidden before spawn")
	var hero_zone := Rect2(0.0, overlay.TOP_BAND_BOTTOM, 1280.0, 180.0)
	_ok(not overlay.get_portrait_rect().intersects(hero_zone), "resting portrait clears the hero")

	# ---- 完整开场：护法
	game._spawn_boss(GameData.BOSS_SCHEDULE[0])
	_ok(overlay.visible and overlay.is_playing(), "spawn starts the intro")
	_ok(overlay.get_time() == 0.0, "intro starts at t=0 while paused")
	_ok(overlay.get_boss_name() == "血衣护法", "boss name is shown (got %s)" % overlay.get_boss_name())
	_ok(overlay.get_tag_text() == "强 敌 现 身", "normal boss uses 强敌现身 tag")
	_ok(overlay.get_accent() == Color("#ff8a5c"), "normal boss uses its telegraph color as accent")
	var rest_rect: Rect2 = overlay.get_portrait_rect()
	_ok(rest_rect.size == Vector2(560, 560), "portrait is drawn large (560x560)")
	_ok(rest_rect.position.y >= 441.0, "portrait rests at the bottom of the screen")
	_ok(rest_rect.position.x >= 0.0 and rest_rect.end.x <= 1280.0, "portrait stays inside width")
	_ok(overlay.get_name_total_width() > 280.0 and overlay.get_name_total_width() < 900.0, "boss name fills a large part of the banner")
	_ok(game.get("_boss_intro_card") == null, "old corner intro card was removed")

	game._boss_intro.impact.connect(_on_impact)
	game._boss_intro.finished.connect(_on_finished)
	game._shake = 0.0
	var min_top: float = 9999.0
	var max_time: float = 0.0
	var hit_impact: bool = false
	var early_seconds: float = 0.80
	var dt: float = 1.0 / 60.0
	# 1) 0.80s：立绘尚未完全升到位，但顶部大字已落下。
	while overlay.is_playing() and overlay.get_time() < early_seconds:
		overlay.advance(dt)
		max_time = maxf(max_time, overlay.get_time())
		min_top = minf(min_top, overlay.get_portrait_rect().position.y)
	_ok(overlay.is_playing() and overlay.get_time() >= early_seconds, "intro is still playing at 0.80s")
	_ok(_impacts == 0, "impact has not fired at 0.80s")
	_ok(overlay.get_portrait_rect().position.y < overlay.PORTRAIT_REST_Y + 1.0, "portrait has risen near its rest position by 0.80s")
	# 2) 推进到落位（0.94s）。
	while overlay.is_playing() and overlay.get_time() < overlay.PORTRAIT_LAND_TIME + dt:
		overlay.advance(dt)
		min_top = minf(min_top, overlay.get_portrait_rect().position.y)
		hit_impact = true
	_ok(_impacts == 1, "portrait landing emits impact once")
	_ok(hit_impact and game._shake >= 0.37, "landing impact shakes the camera")
	_ok(overlay.get_portrait_rect().intersects(Rect2(360, 430, 560, 300)), "portrait is near rest after impact")
	# 3) 继续到结束。
	while overlay.is_playing():
		overlay.advance(dt)
		max_time = maxf(max_time, overlay.get_time())
		min_top = minf(min_top, overlay.get_portrait_rect().position.y)
	_ok(_finished == 1, "finished emits once at the end")
	_ok(not overlay.is_playing() and not overlay.visible, "overlay hides itself at the end")
	_ok(max_time >= overlay.DURATION, "full timeline reaches DURATION")
	_ok(min_top >= 420.0, "portrait never rises into the hero's center band (min top %.1f)" % min_top)
	_ok(not overlay.get_portrait_rect().intersects(Rect2(0, 232, 1280, 190)), "resting portrait clears the top banner fade")
	# 结束后再次 advance 不应重复发信号。
	overlay.advance(1.0)
	_ok(_impacts == 1 and _finished == 1, "signals are not repeated after finish")

	# ---- 六位 Boss：都有 AI 立绘、主题色与可控的名字宽度
	var kinds: Array = ["boss_guardian", "boss_elder", "boss_lord", "boss_furnace", "boss_core", "boss_overseer"]
	var standalone := BossIntro.new()
	root.add_child(standalone)
	for kind in kinds:
		var tex: Texture2D = load("res://assets/art/ai_generated/characters/%s/portrait.png" % kind)
		_ok(tex != null and tex.get_width() == 512 and tex.get_height() == 512, "%s has a 512x512 AI portrait" % kind)
		var conf: Dictionary = GameData.ENEMIES[kind]
		standalone.start(str(conf.get("name", kind)), tex, bool(conf.get("final", false)), conf.get("telegraph_color", Color("#ffc46b")))
		_ok(standalone.is_playing() and standalone.visible, "%s intro can start" % kind)
		_ok(standalone.get_tag_text() == ("最 终 决 战" if bool(conf.get("final", false)) else "强 敌 现 身"), "%s tag matches final flag" % kind)
		_ok(standalone.get_name_total_width() <= 900.0, "%s name fits the banner (%.1fpx)" % [kind, standalone.get_name_total_width()])
		_ok(standalone.get_accent() == conf.get("telegraph_color", Color("#ffc46b")), "%s keeps its telegraph accent" % kind)
	standalone.stop()
	_ok(not standalone.is_playing() and not standalone.visible, "stop() hides the overlay immediately")

	# ---- 终局 Boss、无立绘回退与重复开场重置
	standalone.finished.connect(_on_finished)
	standalone.start("血衣宗主", null, true, Color("#ff5d4d"))
	_ok(standalone.get_tag_text() == "最 终 决 战", "final boss uses 最终决战 tag")
	_ok(standalone.get_boss_name() == "血衣宗主", "final boss name is kept")
	standalone.advance(1.4)
	var mid_time: float = standalone.get_time()
	standalone.start("新强敌", load("res://assets/art/ai_generated/characters/boss_elder/portrait.png"), false, Color("#c58cff"))
	_ok(standalone.get_time() == 0.0 and mid_time > 1.0, "starting a new intro resets the timeline")
	_ok(standalone.get_boss_name() == "新强敌" and standalone.get_tag_text() == "强 敌 现 身", "starting a new intro replaces the boss text")
	_ok(standalone.get_accent() == Color("#c58cff"), "starting a new intro replaces the accent")
	standalone.advance(4.0)
	_ok(_finished == 2 and not standalone.is_playing(), "restarted intro finishes cleanly")
	standalone.stop()

	game.queue_free()
	await process_frame
	print("BOSS_INTRO_SUMMARY passes=%d failures=%d" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
