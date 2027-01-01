class_name Obstacle
extends Node2D
## 地图上的实体障碍：挡住主角走位与敌我弹道（子弹/刀光均无法穿透）。
## 部分为可破坏物（竹箱/酒桶/废弃机座/石碑），被玩家武器击破后触发随机事件：
##   heal  → 掉落回血葫芦
##   clear → 震屏清场（重创并击退全屏敌人）
##   freeze→ 冰封迟滞（全场敌人短暂凝滞）
##   curse → 秽气翻涌（8 秒内怪潮更密）
##   relic → 石碑碎裂，掉落招募令（可在侠客录招募新侠客）
## 圆形障碍以 origin 为碰撞圆心；房屋等大型建筑可改用带偏移的轴对齐箱体碰撞。
## 房屋、山石、可破坏物与石碑均优先使用 AI 绘制的像素贴图（按主题取图），
## 贴图缺失时回退到程序绘制。

var game: Node = null
var kind: String = "rock"
var theme_id: String = "bamboo"
var display_name: String = ""
var destroyed_rewarded: bool = false
var solid: bool = true
var destructible: bool = false
var max_hp: float = 1.0
var hp: float = 1.0
var radius: float = 22.0
var box_half: Vector2 = Vector2.ZERO
var box_offset: Vector2 = Vector2.ZERO
var alive: bool = true
var data: Dictionary = {}

var _flash: float = 0.0
var _pulse: float = 0.0
var _seed: int = 0
var _anim_accum: float = 0.0


func setup(game_ref: Node, kind_id: String, pos: Vector2, params: Dictionary = {}) -> void:
	game = game_ref
	kind = kind_id
	theme_id = str(params.get("theme", "bamboo"))
	position = pos
	data = params.duplicate()
	_seed = int(params.get("seed", absi(hash("%s|%d|%d" % [kind, int(pos.x), int(pos.y)]))))
	match kind:
		"hut":
			# 贴图 92x100，底边中心对齐地面基点 local (0,17)；碰撞箱覆盖整座屋体与屋檐投影。
			# 世界坐标：节点位于屋基上方 17px，箱体中心在屋基上方 49px，纵向范围屋基上方 99px 到下方 1px。
			radius = 42.0
			box_half = Vector2(38.0, 50.0)
			box_offset = Vector2(0.0, -32.0)
			data["hut_variant"] = absi(_seed) % 3
			solid = true
			destructible = false
			display_name = "竹屋"
			z_index = -2
		"rock":
			radius = 20.0
			solid = true
			destructible = false
			display_name = "山石"
		"crate":
			radius = 18.0
			solid = true
			destructible = true
			max_hp = 26.0
			hp = max_hp
			display_name = "竹箱" if theme_id == "bamboo" else "货箱"
		"barrel":
			radius = 17.0
			solid = true
			destructible = true
			max_hp = 20.0
			hp = max_hp
			display_name = "酒桶" if theme_id == "bamboo" else "油桶"
		"machine":
			radius = 24.0
			solid = true
			destructible = true
			max_hp = 55.0
			hp = max_hp
			display_name = "废弃机座"
		"stele":
			radius = 30.0
			solid = true
			destructible = true
			max_hp = 160.0
			hp = max_hp
			display_name = str(params.get("tomb_name", "古石碑"))
		_:
			radius = 20.0
			solid = true
			destructible = false
			display_name = kind
	queue_redraw()


func _process(delta: float) -> void:
	_pulse += delta
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta)
		modulate = Color(1.9, 1.65, 1.35, 1.0) if _flash > 0.0 else Color(1.0, 1.0, 1.0, 1.0)
	# 静态的竹箱/酒桶完全不需要逐帧重绘；只有会呼吸发光的机关/石碑需要动画。
	# 即便它们也限频到 ~12Hz，并且只在屏幕内重绘，避免每帧重建大量绘制命令。
	if kind != "stele" and kind != "machine":
		return
	_anim_accum += delta
	if _anim_accum < 0.08:
		return
	_anim_accum = 0.0
	if not _is_on_screen():
		return
	queue_redraw()


func _is_on_screen() -> bool:
	if not is_inside_tree():
		return false
	var vp: Viewport = get_viewport()
	if vp == null:
		return true
	var screen_pos: Vector2 = get_global_transform_with_canvas().origin
	var vp_size: Vector2 = vp.get_visible_rect().size
	var pad: float = 140.0
	return screen_pos.x >= -pad and screen_pos.y >= -pad and screen_pos.x <= vp_size.x + pad and screen_pos.y <= vp_size.y + pad


func take_damage(amount: float) -> void:
	if not alive or not destructible or amount <= 0.0:
		return
	hp -= amount
	_flash = 0.08
	queue_redraw()
	if hp <= 0.0:
		alive = false
		if game != null and game.has_method("on_obstacle_destroyed"):
			game.on_obstacle_destroyed(self)
		queue_free()


# ------------------------------------------------------------------ drawing
func _draw() -> void:
	match kind:
		"hut": _draw_hut()
		"rock": _draw_rock()
		"crate": _draw_crate()
		"barrel": _draw_barrel()
		"machine": _draw_machine()
		"stele": _draw_stele()


func _ellipse(center: Vector2, size: Vector2, color: Color) -> void:
	draw_set_transform(center, 0.0, Vector2(size.x, size.y))
	draw_circle(Vector2.ZERO, 1.0, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_shadow(width: float, depth: float = 0.36) -> void:
	_ellipse(Vector2(0.0, radius * 0.78), Vector2(width, width * depth), Color(0, 0, 0, 0.34))


## 读取环境 AI 贴图；不存在时返回 null，由各绘制函数回退到程序绘制。
## 必须走 ArtRegistry 的静态缓存，保证贴图在 _draw 返回后仍被引用，绘制指令不会失效成白块。
func _prop_texture(name: String) -> Texture2D:
	var key := "environment/%s" % name
	var path: String = ArtRegistry.AI_OVERRIDE_ROOT + key + ".png"
	if not ResourceLoader.exists(path):
		return null
	return ArtRegistry.texture(key, path)


func _draw_hut() -> void:
	var base := Vector2(0.0, 17.0)
	var variant: int = int(data.get("hut_variant", absi(_seed) % 3))
	var tex: Texture2D = ArtRegistry.texture("environment/hut_%d" % variant, "res://assets/art/ai_generated/environment/hut_%d.png" % variant)
	if tex != null:
		# 柔和的接地阴影 + AI 像素茅屋 / 青瓦屋贴图（已安全去掉洋红底）。
		_ellipse(base + Vector2(0.0, 3.0), Vector2(43.0, 12.0), Color(0, 0, 0, 0.42))
		var size: Vector2 = tex.get_size()
		draw_texture(tex, Vector2(base.x - size.x * 0.5, base.y - size.y))
		return
	_draw_hut_procedural(base)


func _draw_hut_procedural(base: Vector2) -> void:
	_ellipse(base + Vector2(0.0, 8.0), Vector2(38.0, 13.0), Color(0, 0, 0, 0.34))
	var w: float = 56.0
	var h: float = 34.0
	draw_rect(Rect2(base.x - w * 0.5 - 4.0, base.y - 5.0, w + 8.0, 8.0), Color("#3a3c3a"))
	var body := Rect2(base.x - w * 0.5, base.y - h, w, h)
	draw_rect(body, Color("#4a3a2e"))
	draw_rect(Rect2(base.x - w * 0.5, base.y - h, w, 7.0), Color("#3b2e24"))
	draw_rect(body, Color("#75604a"), false, 1.4)
	draw_line(Vector2(base.x - w * 0.5, base.y - h * 0.5), Vector2(base.x + w * 0.5, base.y - h * 0.5), Color("#3a2c21"), 2.2)
	draw_line(Vector2(base.x - w * 0.5 + 3.0, base.y - h), Vector2(base.x - w * 0.5 + 3.0, base.y), Color("#3a2c21"), 2.4)
	draw_line(Vector2(base.x + w * 0.5 - 3.0, base.y - h), Vector2(base.x + w * 0.5 - 3.0, base.y), Color("#3a2c21"), 2.4)
	# 木门
	draw_rect(Rect2(base.x - 9.0, base.y - 22.0, 18.0, 22.0), Color("#1c1511"))
	draw_rect(Rect2(base.x - 7.0, base.y - 20.0, 14.0, 20.0), Color("#2a1f18"))
	draw_line(Vector2(base.x, base.y - 20.0), Vector2(base.x, base.y), Color("#120d0a"), 1.5)
	# 亮灯小窗
	var win := Rect2(base.x + 11.0, base.y - h + 9.0, 12.0, 11.0)
	draw_circle(win.position + win.size * 0.5, 20.0, Color(1.0, 0.76, 0.4, 0.10 + 0.03 * sin(_pulse * 2.0)))
	draw_rect(win, Color("#ffcf7a"))
	draw_rect(win, Color("#2b2119"), false, 1.8)
	draw_line(win.position + Vector2(6.0, 0.0), win.position + Vector2(6.0, 11.0), Color("#2b2119"), 1.2)
	draw_line(win.position + Vector2(0.0, 5.5), win.position + Vector2(12.0, 5.5), Color("#2b2119"), 1.2)
	# 瓦顶
	var roof := PackedVector2Array([
		Vector2(base.x - w * 0.66, base.y - h + 2.0),
		Vector2(base.x - w * 0.38, base.y - h - 25.0),
		Vector2(base.x + w * 0.38, base.y - h - 25.0),
		Vector2(base.x + w * 0.66, base.y - h + 2.0),
	])
	draw_colored_polygon(roof, Color("#24262f"))
	draw_polyline(PackedVector2Array([roof[0], roof[1], roof[2], roof[3]]), Color("#50525f"), 1.8)
	draw_line(Vector2(base.x - w * 0.40, base.y - h - 25.0), Vector2(base.x + w * 0.40, base.y - h - 25.0), Color("#666879"), 2.6)
	for i in range(-2, 3):
		var rx: float = float(i) * 10.0
		draw_line(Vector2(base.x + rx * 1.12, base.y - h - 24.0), Vector2(base.x + rx * 1.5, base.y - h + 1.0), Color(0.09, 0.10, 0.14, 0.55), 1.2)
	# 烟囱与炊烟
	var variant: float = float(absi(_seed) % 100) / 100.0
	if variant > 0.35:
		draw_rect(Rect2(base.x + w * 0.22, base.y - h - 31.0, 7.0, 14.0), Color("#3d3027"))
		draw_rect(Rect2(base.x + w * 0.22 - 1.5, base.y - h - 32.0, 10.0, 3.0), Color("#50525f"))
		for i in range(3):
			var sy: float = base.y - h - 37.0 - float(i) * 9.0
			var sx: float = base.x + w * 0.26 + sin(_pulse * 0.8 + float(i) * 1.3 + variant * 6.0) * (2.0 + float(i) * 1.4) + float(i) * 2.5
			draw_circle(Vector2(sx, sy), 3.0 + float(i) * 1.3, Color(0.72, 0.76, 0.82, 0.24 - float(i) * 0.055))


func _draw_rock() -> void:
	var variant: int = absi(_seed) % 2
	var tex: Texture2D = _prop_texture("rock_%d" % variant)
	if tex != null:
		# 底边贴地：贴图底边落在碰撞圆下沿附近，柔影在石脚下。
		_draw_shadow(27.0, 0.38)
		var size: Vector2 = tex.get_size()
		draw_texture(tex, Vector2(-size.x * 0.5, radius * 0.95 - size.y))
		return
	_draw_shadow(24.0, 0.4)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var pts := PackedVector2Array()
	var n: int = 7
	for i in range(n):
		var a: float = TAU * float(i) / float(n) + rng.randf_range(-0.18, 0.18)
		var r: float = radius * rng.randf_range(0.82, 1.08)
		pts.append(Vector2(cos(a) * r, sin(a) * r * 0.86 - 2.0))
	var body: Color = Color("#5b6572") if theme_id == "bamboo" else Color("#3b4653")
	draw_colored_polygon(pts, body)
	draw_polyline(PackedVector2Array(pts + PackedVector2Array([pts[0]])), body.darkened(0.42), 2.0)
	# 亮面与裂纹
	var hi := PackedVector2Array([
		pts[0].lerp(Vector2(-2, -radius * 0.6), 0.5),
		Vector2(-radius * 0.5, -radius * 0.7),
		Vector2(0.0, -radius * 0.95),
		Vector2(radius * 0.42, -radius * 0.62),
	])
	draw_polyline(hi, body.lightened(0.32), 2.2)
	draw_line(Vector2(-2.0, -radius * 0.2), Vector2(radius * 0.25, radius * 0.35), body.darkened(0.3), 1.6)
	draw_line(Vector2(radius * 0.25, radius * 0.35), Vector2(radius * 0.05, radius * 0.62), body.darkened(0.3), 1.4)


func _draw_crate() -> void:
	var metal: bool = theme_id == "foundry"
	var tex: Texture2D = _prop_texture("crate_foundry" if metal else "crate_bamboo")
	if tex != null:
		_draw_shadow(24.0, 0.38)
		var size: Vector2 = tex.get_size()
		var bottom: float = radius * 0.92
		draw_texture(tex, Vector2(-size.x * 0.5, bottom - size.y))
		if hp < max_hp * 0.6:
			var c := Vector2(0.0, bottom - size.y * 0.52)
			draw_polyline(PackedVector2Array([c + Vector2(-size.x * 0.2, -size.y * 0.16), c, c + Vector2(size.x * 0.12, -size.y * 0.04)]), Color(0.03, 0.03, 0.04, 0.7), 1.7)
			draw_line(c, c + Vector2(size.x * 0.2, size.y * 0.12), Color(0.03, 0.03, 0.04, 0.6), 1.5)
		return
	var half: float = 19.0
	_draw_shadow(22.0, 0.36)
	draw_rect(Rect2(-half, -half + 2.0, half * 2.0, half * 2.0), Color("#3a4656") if metal else Color("#5a3f27"))
	draw_rect(Rect2(-half + 2.5, -half + 0.5, half * 2.0 - 5.0, half * 2.0 - 5.0), Color("#2c3745") if metal else Color("#7a5634"))
	# 木板/钢板纹
	if metal:
		for i in range(-1, 2):
			draw_line(Vector2(-half + 4.0, float(i) * 9.0), Vector2(half - 4.0, float(i) * 9.0), Color("#1c2531"), 1.8)
		draw_line(Vector2(-half + 4.0, -half + 5.0), Vector2(half - 4.0, half - 7.0), Color(0.95, 0.62, 0.25, 0.55), 2.4)
		for p in [Vector2(-half + 6.0, -half + 6.0), Vector2(half - 6.0, -half + 6.0), Vector2(-half + 6.0, half - 6.0), Vector2(half - 6.0, half - 6.0)]:
			draw_circle(p, 1.8, Color("#8fb3cc"))
		draw_rect(Rect2(-6.0, -4.0, 12.0, 8.0), Color(0.35, 0.9, 1.0, 0.7))
	else:
		draw_line(Vector2(-half + 4.0, -half + 6.0), Vector2(half - 4.0, half - 8.0), Color("#4a3320"), 3.0)
		draw_line(Vector2(half - 4.0, -half + 6.0), Vector2(-half + 4.0, half - 8.0), Color("#4a3320"), 3.0)
		# 铜包角
		for p in [Vector2(-half, -half + 2.0), Vector2(half - 5.0, -half + 2.0), Vector2(-half, half - 5.0), Vector2(half - 5.0, half - 5.0)]:
			draw_rect(Rect2(p, Vector2(5.0, 5.0)), Color("#c9a35e"))
	draw_rect(Rect2(-half, -half + 2.0, half * 2.0, half * 2.0), Color("#1d1610") if not metal else Color("#141c26"), false, 2.0)
	# 受损裂纹（受击后更明显）
	if hp < max_hp * 0.6:
		draw_line(Vector2(-10.0, -8.0), Vector2(2.0, 4.0), Color(0, 0, 0, 0.65), 1.8)
		draw_line(Vector2(2.0, 4.0), Vector2(10.0, 2.0), Color(0, 0, 0, 0.55), 1.6)


func _draw_barrel() -> void:
	var metal: bool = theme_id == "foundry"
	var tex: Texture2D = _prop_texture("barrel_foundry" if metal else "barrel_bamboo")
	if tex != null:
		_draw_shadow(20.0, 0.4)
		var size: Vector2 = tex.get_size()
		draw_texture(tex, Vector2(-size.x * 0.5, radius * 0.95 - size.y))
		return
	_draw_shadow(19.0, 0.38)
	var body: Color = Color("#7a3b2a") if metal else Color("#6e4a2a")
	var hoop: Color = Color("#ff8a3d") if metal else Color("#c9a35e")
	draw_rect(Rect2(-13.0, -17.0, 26.0, 34.0), body)
	_ellipse(Vector2(0.0, -17.0), Vector2(13.0, 4.6), body.lightened(0.18))
	_ellipse(Vector2(0.0, 17.0), Vector2(13.0, 4.6), body.darkened(0.25))
	draw_line(Vector2(-13.0, -4.0), Vector2(13.0, -4.0), hoop.darkened(0.2), 2.2)
	draw_line(Vector2(-13.0, 9.0), Vector2(13.0, 9.0), hoop.darkened(0.2), 2.2)
	draw_line(Vector2(-13.0, 0.0), Vector2(13.0, 0.0), body.darkened(0.35), 5.0)
	draw_rect(Rect2(-13.0, -17.0, 26.0, 34.0), Color("#1d1610"), false, 2.0)
	if metal:
		# 警示三叶
		draw_colored_polygon(PackedVector2Array([Vector2(0.0, -9.0), Vector2(6.0, 3.0), Vector2(-6.0, 3.0)]), Color(1.0, 0.85, 0.4, 0.85))
		draw_circle(Vector2(0.0, 3.0), 1.6, Color("#1d1610"))


func _draw_machine() -> void:
	var tex: Texture2D = _prop_texture("machine_foundry")
	if tex != null:
		_draw_shadow(33.0, 0.36)
		var size: Vector2 = tex.get_size()
		var bottom: float = radius * 0.95
		draw_texture(tex, Vector2(-size.x * 0.5, bottom - size.y))
		if hp < max_hp * 0.5:
			var spark: float = 0.55 + 0.35 * sin(_pulse * 9.0)
			draw_line(Vector2(-size.x * 0.06, bottom - size.y * 0.58), Vector2(size.x * 0.1, bottom - size.y * 0.36), Color(1.0, 0.8, 0.4, spark), 1.6)
		return
	_draw_shadow(27.0, 0.38)
	# 基座
	draw_colored_polygon(PackedVector2Array([Vector2(-22.0, 18.0), Vector2(-16.0, -6.0), Vector2(16.0, -6.0), Vector2(22.0, 18.0)]), Color("#2c3a4a"))
	draw_colored_polygon(PackedVector2Array([Vector2(-18.0, 14.0), Vector2(-12.0, 8.0), Vector2(12.0, 8.0), Vector2(18.0, 14.0)]), Color("#1a2532"))
	# 机身与控制面板
	draw_rect(Rect2(-13.0, -22.0, 26.0, 18.0), Color("#34465a"))
	draw_rect(Rect2(-9.0, -18.0, 18.0, 9.0), Color(0.35, 0.92, 1.0, 0.45 + 0.2 * sin(_pulse * 4.0)))
	draw_line(Vector2(-9.0, -14.0), Vector2(9.0, -14.0), Color(0.75, 0.97, 1.0, 0.8), 1.2)
	draw_line(Vector2(0.0, -18.0), Vector2(0.0, -9.0), Color(0.75, 0.97, 1.0, 0.7), 1.2)
	# 天线与信号灯
	draw_line(Vector2(10.0, -22.0), Vector2(15.0, -34.0), Color("#55708a"), 2.0)
	draw_circle(Vector2(15.0, -35.0), 2.6, Color(1.0, 0.45, 0.35, 0.9))
	draw_circle(Vector2(15.0, -35.0), 4.2, Color(1.0, 0.45, 0.35, 0.2))
	# 管线
	draw_polyline(PackedVector2Array([Vector2(-16.0, -2.0), Vector2(-20.0, 2.0), Vector2(-20.0, 12.0)]), Color("#52708a"), 2.4)
	draw_polyline(PackedVector2Array([Vector2(16.0, -2.0), Vector2(20.0, 2.0), Vector2(20.0, 12.0)]), Color("#52708a"), 2.4)
	draw_rect(Rect2(-22.0, 18.0, 44.0, 3.0), Color("#101820"))
	# 受损火花裂纹
	if hp < max_hp * 0.5:
		draw_line(Vector2(-4.0, -22.0), Vector2(2.0, -8.0), Color(1.0, 0.8, 0.4, 0.8), 1.8)


func _draw_stele() -> void:
	# 古石碑：碑座 + 圭首碑身 + 剑纹刻痕。竹夜为苔石古碑，机坊为带电路刻纹的玄铁碑。
	var metal: bool = theme_id == "foundry"
	var rune: Color = Color("#8fd8ff") if metal else Color("#ffd27a")
	var tex: Texture2D = _prop_texture("stele_foundry" if metal else "stele_bamboo")
	if tex != null:
		var glow_tex: float = 0.35 + 0.22 * sin(_pulse * 2.4)
		var size: Vector2 = tex.get_size()
		var bottom: float = radius * 0.76
		_draw_shadow(42.0, 0.34)
		# 地辉：招募令灵光自碑底映出（贴图自带剑纹/电路光，这里叠加呼吸光晕）。
		_ellipse(Vector2(0.0, radius * 0.62), Vector2(size.x * 0.55, 11.0), Color(rune.r, rune.g, rune.b, 0.10 + glow_tex * 0.12))
		draw_texture(tex, Vector2(-size.x * 0.5, bottom - size.y))
		draw_circle(Vector2(0.0, bottom - size.y * 0.52), 7.0, Color(rune.r, rune.g, rune.b, 0.05 + glow_tex * 0.07))
		var ratio_tex: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
		if ratio_tex < 0.72:
			var c1 := Vector2(0.0, bottom - size.y * 0.55)
			draw_polyline(PackedVector2Array([c1 + Vector2(size.x * 0.3, -size.y * 0.2), c1 + Vector2(size.x * 0.12, -size.y * 0.06), c1 + Vector2(size.x * 0.22, size.y * 0.08)]), Color(0, 0, 0, 0.6), 1.7)
		if ratio_tex < 0.36:
			var c2 := Vector2(0.0, bottom - size.y * 0.28)
			draw_polyline(PackedVector2Array([c2 + Vector2(-size.x * 0.34, -size.y * 0.02), c2 + Vector2(-size.x * 0.16, size.y * 0.08), c2 + Vector2(-size.x * 0.28, size.y * 0.22)]), Color(0, 0, 0, 0.55), 1.6)
		return
	var stone: Color = Color("#3d4a5e") if metal else Color("#4d5866")
	var stone_dark: Color = Color("#273246") if metal else Color("#343d4a")
	var edge: Color = Color("#7d93b5") if metal else Color("#8b98a8")
	var glow: float = 0.35 + 0.22 * sin(_pulse * 2.4)
	_draw_shadow(40.0, 0.34)
	# 地辉：招募令灵光自碑底映出
	_ellipse(Vector2(0.0, 16.0), Vector2(52.0, 15.0), Color(rune.r, rune.g, rune.b, 0.08 + glow * 0.10))
	# 须弥座
	draw_colored_polygon(PackedVector2Array([
		Vector2(-30.0, 22.0), Vector2(30.0, 22.0), Vector2(26.0, 12.0), Vector2(-26.0, 12.0),
	]), stone_dark)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-26.0, 12.0), Vector2(26.0, 12.0), Vector2(22.0, 7.0), Vector2(-22.0, 7.0),
	]), stone)
	draw_polyline(PackedVector2Array([Vector2(-30.0, 22.0), Vector2(-26.0, 12.0), Vector2(-22.0, 7.0)]), Color(edge.r, edge.g, edge.b, 0.75), 1.6)
	draw_polyline(PackedVector2Array([Vector2(30.0, 22.0), Vector2(26.0, 12.0), Vector2(22.0, 7.0)]), Color(edge.r, edge.g, edge.b, 0.75), 1.6)
	draw_line(Vector2(-30.0, 22.0), Vector2(30.0, 22.0), Color(0, 0, 0, 0.45), 1.8)
	# 碑身：圭首收尖
	var slab := PackedVector2Array([
		Vector2(-20.0, 7.0), Vector2(-20.0, -36.0), Vector2(-15.0, -52.0), Vector2(-6.0, -62.0),
		Vector2(0.0, -65.0), Vector2(6.0, -62.0), Vector2(15.0, -52.0), Vector2(20.0, -36.0), Vector2(20.0, 7.0),
	])
	draw_colored_polygon(slab, stone)
	var rim := slab.duplicate()
	rim.append(slab[0])
	draw_polyline(rim, Color(edge.r, edge.g, edge.b, 0.9), 2.0)
	# 碑身侧棱受光/背光
	draw_line(Vector2(-16.0, -34.0), Vector2(-14.0, -48.0), Color(1, 1, 1, 0.16), 1.8)
	draw_line(Vector2(14.0, -48.0), Vector2(16.0, -34.0), Color(0, 0, 0, 0.28), 1.8)
	draw_line(Vector2(16.0, -30.0), Vector2(17.0, 5.0), Color(0, 0, 0, 0.22), 1.8)
	# 苔痕（竹夜）或机蚀蚀纹（机坊）
	if not metal:
		draw_circle(Vector2(-15.0, -18.0), 4.0, Color("#3f6b46"))
		draw_circle(Vector2(-11.0, -10.0), 3.0, Color("#4d7a4f"))
		draw_circle(Vector2(13.0, 3.0), 3.5, Color("#386040"))
		draw_circle(Vector2(16.0, -44.0), 2.6, Color("#4d7a4f"))
	else:
		draw_line(Vector2(-15.0, -6.0), Vector2(-8.0, -6.0), Color(rune.r, rune.g, rune.b, 0.55), 1.6)
		draw_line(Vector2(-8.0, -6.0), Vector2(-8.0, -15.0), Color(rune.r, rune.g, rune.b, 0.55), 1.6)
		draw_circle(Vector2(14.0, -40.0), 2.0, Color(rune.r, rune.g, rune.b, 0.7))
	# 碑心剑纹：剑尖朝地，令光自剑纹透出
	var blade := PackedVector2Array([
		Vector2(-2.6, -44.0), Vector2(2.6, -44.0), Vector2(2.6, -8.0), Vector2(0.0, -1.0), Vector2(-2.6, -8.0),
	])
	draw_colored_polygon(blade, Color(rune.r, rune.g, rune.b, 0.28 + glow * 0.25))
	draw_polyline(PackedVector2Array([Vector2(-2.6, -44.0), Vector2(-2.6, -8.0), Vector2(0.0, -1.0), Vector2(2.6, -8.0), Vector2(2.6, -44.0)]), Color(rune.r, rune.g, rune.b, 0.70 + glow * 0.25), 1.5)
	draw_line(Vector2(-9.0, -44.0), Vector2(9.0, -44.0), Color(rune.r, rune.g, rune.b, 0.85), 2.6)
	draw_line(Vector2(0.0, -55.0), Vector2(0.0, -46.0), Color(rune.r, rune.g, rune.b, 0.8), 2.2)
	draw_circle(Vector2(0.0, -57.0), 2.4, Color(rune.r, rune.g, rune.b, 0.9))
	draw_circle(Vector2(0.0, -30.0), 6.0, Color(rune.r, rune.g, rune.b, 0.10 + glow * 0.12))
	# 受损裂纹
	var ratio: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	if ratio < 0.72:
		draw_polyline(PackedVector2Array([Vector2(12.0, -40.0), Vector2(6.0, -28.0), Vector2(11.0, -18.0), Vector2(4.0, -6.0)]), Color(0, 0, 0, 0.6), 1.7)
	if ratio < 0.36:
		draw_polyline(PackedVector2Array([Vector2(-14.0, -6.0), Vector2(-7.0, 2.0), Vector2(-12.0, 8.0)]), Color(0, 0, 0, 0.55), 1.6)
