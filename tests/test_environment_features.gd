extends SceneTree
## 第一关环境与 30 分钟长局回归：时长 / 远程怪权重 / 弹幕上限 / 河流与木桥通行 / 房屋箱体。
## 用法：godot --headless --path . --script tests/test_environment_features.gd

var _passes: int = 0
var _fails: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, label: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if not cond:
		_fails += 1
	_passes += 1


func _run() -> void:
	var isolated_save := ProjectSettings.globalize_path("user://qa/test_env_features.cfg")
	DirAccess.make_dir_recursive_absolute(isolated_save.get_base_dir())
	OS.set_environment("MINGYUE_SAVE_PATH", isolated_save)
	OS.set_environment("MINGYUE_STAGE", "bamboo_night")
	OS.set_environment("MINGYUE_CHARACTER", "swordsman")
	var game = load("res://scenes/game/game.tscn").instantiate()
	root.add_child(game)
	for i in range(8):
		await process_frame

	_ok(GameData.RUN_DURATION == 1800.0, "RUN_DURATION = 1800 秒（30 分钟）")
	_ok(GameData.FINAL_BOSS_TIME == 1620.0, "终局 Boss 在 27:00 现身")
	var schedule: Array = GameData.stage_boss_schedule("bamboo_night")
	_ok(float(schedule[schedule.size() - 1]["time"]) == GameData.FINAL_BOSS_TIME, "Boss 表末位时间与终局时间一致")
	var phases: Array = GameData.PHASES
	_ok(float(phases[phases.size() - 1]["end"]) == GameData.RUN_DURATION, "阶段表覆盖到 30:00")

	# 后期远程怪占比显著降低（山匪/刺客/武僧/护院/寒符 权重合计为 1；武僧与寒符为远程）
	for phase in ["peak", "dawn"]:
		var bw: Dictionary = GameData.stage_enemy_weights("bamboo_night", phase, 1700.0)
		var ranged: float = float(bw.get("hexer", 0.0)) + float(bw.get("monk", 0.0))
		_ok(ranged <= 0.121, "%s 远程怪权重 %.2f <= 0.12" % [phase, ranged])
	for phase in ["peak", "dawn"]:
		var fw: Dictionary = GameData.stage_enemy_weights("iron_foundry", phase, 1700.0)
		_ok(float(fw.get("arc_weaver", 0.0)) <= 0.08, "赤炉机坊 %s 电弧术士权重 <= 0.08" % phase)
	var storm: Dictionary = {}
	for mv in GameData.ENEMIES["boss_lord"]["moves"]:
		if str(mv.get("id", "")) == "blade_storm":
			storm = mv
	_ok(int(storm.get("count", 99)) == 8, "血衣宗主环射弹数降为 8")

	game.elapsed = 0.0
	var cap0: int = game._enemy_projectile_cap()
	game.elapsed = 1750.0
	var cap_late: int = game._enemy_projectile_cap()
	_ok(cap0 == 10 and cap_late == 24, "敌方弹幕上限随时间 10 -> 24（原 70）")

	# 河流：非桥位置被推回岸，桥面可东西横渡，护栏处夹回桥面。
	var ry: float = 400.0
	var rx: float = GameData.river_x(ry)
	var pushed: Vector2 = game.resolve_entity_collision(Vector2(rx, ry), 13.0)
	_ok(absf(pushed.x - rx) >= GameData.RIVER_SOLID_HALF + 13.0 - 0.05, "河心实体被推回岸上")
	_ok(absf(pushed.y - ry) < 0.05, "推回岸边时不会瞬移纵向")
	var by: float = GameData.nearest_bridge_y(400.0)
	var brx: float = GameData.river_x(by)
	_ok(game.resolve_entity_collision(Vector2(brx, by), 13.0).distance_to(Vector2(brx, by)) < 0.01, "桥面中心自由通行")
	var at_edge: Vector2 = game.resolve_entity_collision(Vector2(brx, by + 26.0), 13.0)
	_ok(absf(at_edge.y - (by + GameData.BRIDGE_WALK_HALF_WIDTH)) < 0.05, "桥面外侧护栏夹回桥面")
	var p: Vector2 = Vector2(brx - 150.0, by)
	for i in range(170):
		p = game.resolve_entity_collision(p + Vector2(2.0, 0.0), 13.0)
	_ok(p.x > brx + 140.0, "沿桥从西岸走到东岸 (x=%.1f)" % p.x)
	var p2: Vector2 = Vector2(rx - 150.0, ry)
	for i in range(200):
		p2 = game.resolve_entity_collision(p2 + Vector2(2.0, 0.0), 13.0)
	_ok(p2.x <= rx - GameData.RIVER_SOLID_HALF - 13.0 + 0.05, "远离桥处无法涉水过河（被挡在西岸）")
	_ok(GameData.bridges_in_range(0.0, 1800.0).size() >= 3, "沿河每隔 640px 有桥，30 分钟纵深内至少 3 座")

	# 跨河刷怪：玩家在西侧时，对岸的刷怪点应镜像回西侧。
	game.player.global_position = Vector2(GameData.river_x(ry) - 220.0, ry)
	var aligned: Vector2 = game._align_spawn_to_player_side(Vector2(GameData.river_x(ry) + 180.0, ry))
	_ok(aligned.x < GameData.river_x(ry), "对岸刷怪点被改到玩家一侧")
	var aligned_center: Vector2 = game._align_spawn_to_player_side(Vector2(GameData.river_x(ry) + 8.0, ry))
	_ok(aligned_center.x <= GameData.river_x(ry) - GameData.RIVER_SOLID_HALF - 2.0 + 0.01, "落在河面内的刷怪点也被改到玩家一侧")

	# 房屋：AI 贴图已加载，实体碰撞为覆盖整栋屋身的箱体，不可穿过。
	var hut = null
	for ob in game.obstacles:
		if is_instance_valid(ob) and ob.kind == "hut":
			hut = ob
			break
	_ok(hut != null, "初始区域生成竹屋")
	if hut != null:
		var rect: Rect2 = game._ob_box_rect(hut)
		var variant: int = int(hut.data.get("hut_variant", 0))
		var tex: Texture2D = ArtRegistry.texture("environment/hut_%d" % variant, "res://assets/art/ai_generated/environment/hut_%d.png" % variant)
		_ok(tex != null, "竹屋使用 AI 贴图 hut_%d" % variant)
		_ok(hut.solid and hut.box_half.x >= 30.0 and hut.box_half.y >= 40.0, "竹屋为实体箱体 box_half=%s" % str(hut.box_half))
		var center: Vector2 = rect.get_center()
		var res: Vector2 = game.resolve_entity_collision(center, 13.0)
		var out_x: bool = absf(res.x - center.x) >= rect.size.x * 0.5 + 13.0 - 0.1
		var out_y: bool = absf(res.y - center.y) >= rect.size.y * 0.5 + 13.0 - 0.1
		_ok(out_x or out_y, "房屋中心实体被箱体推出")
		var up: Vector2 = Vector2(center.x, rect.end.y + 90.0)
		for i in range(80):
			up = game.resolve_entity_collision(up + Vector2(0.0, -2.0), 13.0)
		_ok(up.y >= rect.end.y + 13.0 - 0.1, "自下而上走被屋基挡住 (y=%.1f)" % up.y)
		var side: Vector2 = Vector2(rect.position.x - 90.0, center.y)
		for i in range(90):
			side = game.resolve_entity_collision(side + Vector2(2.0, 0.0), 13.0)
		_ok(side.x <= rect.position.x - 13.0 + 0.1, "自左向右走被屋子侧墙挡住 (x=%.1f)" % side.x)
		# 从屋顶上方往下走也会被挡住，不能从屋身上「走上去」。
		var over: Vector2 = Vector2(center.x, rect.position.y - 60.0)
		for i in range(80):
			over = game.resolve_entity_collision(over + Vector2(0.0, 2.0), 13.0)
		_ok(over.y <= rect.position.y - 13.0 + 0.1, "从屋顶上方走过去被挡住（y=%.1f）" % over.y)

	_ok(game._ground._river_layer != null and game._ground._bridge_layer != null, "河面着色器层与木桥层已创建")
	_ok(game._ground._road_layer != null, "竹影土路由程序化 RoadLayer 绘制")
	var road_mat: ShaderMaterial = game._ground._road_layer.material if game._ground._road_layer != null else null
	_ok(road_mat != null and road_mat.shader != null and road_mat.shader.code.find("road_cy") != -1, "土路着色器已加载（世界坐标噪声 + 车辙）")
	_ok(not ResourceLoader.exists("res://assets/art/ai_generated/environment/road_bamboo.png"), "竹影土路不再使用位图贴图")
	# 土路在桥面跨度内与桥心同高，从木桥正中接入，避免斜穿桥面时在桥头错位。
	var bridge_cx: float = GameData.road_bridge_cx()
	var bridge_cy: float = GameData.BRIDGE_ANCHOR_Y
	var bridge_half: float = GameData.BRIDGE_HALF_LENGTH
	_ok(absf(GameData.road_y(bridge_cx - bridge_half) - bridge_cy) < 0.01 and absf(GameData.road_y(bridge_cx) - bridge_cy) < 0.01 and absf(GameData.road_y(bridge_cx + bridge_half) - bridge_cy) < 0.01, "土路中心线在桥两端与桥心同高")
	_ok(game._ground._road_layer != null and absf(game._ground._road_layer._road_cy(bridge_cx - bridge_half) - bridge_cy) < 0.01 and absf(game._ground._road_layer._road_cy(bridge_cx + bridge_half) - bridge_cy) < 0.01 and absf(game._ground._path_y(bridge_cx + bridge_half) - bridge_cy) < 0.01, "RoadLayer 多边形与地面路心线都对齐桥面")
	var road_bridge: Variant = road_mat.get_shader_parameter("u_bridge") if road_mat != null else null
	_ok(road_bridge is Vector4 and absf((road_bridge as Vector4).x - bridge_cx) < 0.01 and absf((road_bridge as Vector4).y - bridge_cy) < 0.01 and absf((road_bridge as Vector4).z - bridge_half) < 0.01 and absf((road_bridge as Vector4).w - (bridge_half + GameData.ROAD_BRIDGE_FADE)) < 0.01, "土路着色器桥位对齐参数与道路几何一致")
	_ok(absf(GameData.road_y(bridge_cx + bridge_half + GameData.ROAD_BRIDGE_FADE) - GameData.road_base_y(bridge_cx + bridge_half + GameData.ROAD_BRIDGE_FADE)) < 0.01, "远离桥面后土路平滑接回原弯道")

	# 地图 AI 覆盖：机坊钢板平铺底图 + 摆件与可破坏物透明抠图（竹影土路为程序绘制）。
	_ok(game._ground._foundry_tex != null, "机坊地板 AI 贴图已加载")
	for tile_name in ["floor_foundry"]:
		var tile_tex: Texture2D = ArtRegistry.texture("environment/%s" % tile_name, "res://assets/art/ai_generated/environment/%s.png" % tile_name)
		_ok(tile_tex != null, "平铺地面贴图存在 %s" % tile_name)
		if tile_tex != null:
			_ok(tile_tex.get_size() == Vector2(256.0, 256.0), "%s 为 256x256" % tile_name)
			var tile_img: Image = tile_tex.get_image()
			_ok(tile_img.detect_alpha() == Image.ALPHA_NONE, "%s 为不透明 RGB 底图" % tile_name)
	var env_props: Dictionary = {
		"rock_0": Vector2(56.0, 50.0), "rock_1": Vector2(51.0, 52.0),
		"crate_bamboo": Vector2(51.0, 52.0), "crate_foundry": Vector2(47.0, 54.0),
		"barrel_bamboo": Vector2(31.0, 50.0), "barrel_foundry": Vector2(29.0, 50.0),
		"machine_foundry": Vector2(80.0, 72.0), "stele_bamboo": Vector2(76.0, 100.0),
		"stele_foundry": Vector2(58.0, 98.0),
	}
	for pname in env_props:
		var env_tex: Texture2D = ArtRegistry.texture("environment/%s" % pname, "res://assets/art/ai_generated/environment/%s.png" % pname)
		_ok(env_tex != null, "可破坏物/摆件 AI 贴图存在 %s" % pname)
		if env_tex != null:
			_ok(env_tex.get_size() == env_props[pname], "%s 尺寸 %s" % [pname, str(env_props[pname])])
			var env_img: Image = env_tex.get_image()
			var ew: int = env_img.get_width()
			var eh: int = env_img.get_height()
			var corners_clear: bool = env_img.get_pixel(0, 0).a < 0.01 and env_img.get_pixel(ew - 1, 0).a < 0.01 \
				and env_img.get_pixel(0, eh - 1).a < 0.01 and env_img.get_pixel(ew - 1, eh - 1).a < 0.01
			_ok(corners_clear, "%s 四角为透明背景" % pname)
			_ok(env_img.get_pixel(ew / 2, eh / 2).a > 0.5, "%s 中心有实体内容" % pname)
	print("ENV_FEATURES_SUMMARY passes=%d failures=%d" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
