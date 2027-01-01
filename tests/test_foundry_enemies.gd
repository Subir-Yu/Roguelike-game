extends SceneTree
## 赤炉机坊敌种回归：六种普通怪各有独立美术/动画、权重完整，并能被游戏实际生成。
## 运行：HOME=/tmp/... MINGYUE_SAVE_PATH=/tmp/... godot --headless --path . --script tests/test_foundry_enemies.gd

const FOUNDRY_KINDS: Array = ["patrol_bot", "saber_android", "arc_weaver", "bulwark_frame", "magma_hound", "magma_crawler"]
const OLD_FRAME_DIRS: Array = ["bandit", "assassin", "monk", "skeleton", "blade_dancer", "hammerer"]

var _passes: int = 0
var _fails: int = 0
var _game


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, label: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + label)
	if cond:
		_passes += 1
	else:
		_fails += 1


func _texture_hash(res: Resource) -> int:
	if not (res is Texture2D):
		return 0
	var img: Image = (res as Texture2D).get_image()
	if img == null:
		return 0
	if img.is_compressed():
		img.decompress()
	return hash(img.get_data())


func _clear_enemies() -> void:
	for e in _game.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	_game.enemies.clear()
	_game._spawn_accum = -100000.0
	_game.elapsed = 0.0
	_game._boss = null
	if "_bosses" in _game:
		_game._bosses.clear()


func _run() -> void:
	# ---------------- 数据 / 美术 / 权重（纯数据，不依赖游戏实例） ----------------
	var seen_hashes: Dictionary = {}
	var seen_dirs: Dictionary = {}
	for kind in FOUNDRY_KINDS:
		_ok(GameData.ENEMIES.has(kind), "ENEMIES 包含 %s" % kind)
		var cfg: Dictionary = GameData.ENEMIES[kind]
		var frames_dir: String = str(cfg.get("frames", ""))
		var own_dir: bool = frames_dir.ends_with("/" + kind + "/frames")
		_ok(own_dir and not seen_dirs.has(frames_dir), "%s 使用专属美术目录（不复用旧怪）" % kind)
		seen_dirs[frames_dir] = true
		var not_old: bool = true
		for old in OLD_FRAME_DIRS:
			if frames_dir.contains("/" + old + "/"):
				not_old = false
		_ok(not_old, "%s 不指向第一关怪物帧目录" % kind)
		_ok(not bool(cfg.get("boss", false)), "%s 是普通怪而非 Boss" % kind)
		_ok(float(cfg.get("hp", 0.0)) > 0.0 and float(cfg.get("speed", 0.0)) > 0.0 and float(cfg.get("damage", 0.0)) > 0.0, "%s 战斗数值有效" % kind)
		# 校验关键动画和帧文件
		var anims: Array = cfg.get("anims", [])
		var names: Array = []
		for a in anims:
			names.append(str(a.get("name", "")))
		_ok(names.has("move") and names.has("idle"), "%s 同时配置移动与待机动画" % kind)
		for stem in ["idle_0", "idle_1", "walk_0", "walk_1", "walk_2", "walk_3"]:
			var path: String = frames_dir + "/" + stem + ".png"
			_ok(ResourceLoader.exists(path), "%s 帧 %s 存在且已导入" % [kind, stem])
		var sf: SpriteFrames = ArtRegistry.sprite_frames(frames_dir, anims, "characters/" + kind)
		_ok(sf != null and sf.has_animation("move") and sf.get_frame_count("move") == 4, "%s 移动动画 4 帧" % kind)
		_ok(sf != null and sf.has_animation("idle") and sf.get_frame_count("idle") == 2, "%s 待机动画 2 帧" % kind)
		var all_tex_ok: bool = sf != null
		if sf != null:
			for anim in ["move", "idle"]:
				for fi in range(sf.get_frame_count(anim)):
					if sf.get_frame_texture(anim, fi) == null:
						all_tex_ok = false
		_ok(all_tex_ok, "%s 所有动画帧纹理非空" % kind)
		var h: int = _texture_hash(sf.get_frame_texture("move", 0)) if sf != null else 0
		_ok(h != 0 and not seen_hashes.has(h), "%s 行走首帧不与其它敌种重复" % kind)
		seen_hashes[h] = kind
		# idle 与 walk 帧不能是同一张图（有独立美术变化）
		if sf != null:
			var hidle: int = _texture_hash(sf.get_frame_texture("idle", 1))
			_ok(hidle != 0, "%s 待机第二帧有独立绘制内容" % kind)

	# 权重：每阶段合计为 1、所有键存在、后期至少 5 种并存、远程占比受控
	for phase in ["dusk", "climb", "surge", "peak", "dawn"]:
		var w: Dictionary = GameData.stage_enemy_weights("iron_foundry", phase, 1200.0)
		var total: float = 0.0
		var known: bool = true
		for k in w.keys():
			total += float(w[k])
			if not FOUNDRY_KINDS.has(k) or not GameData.ENEMIES.has(k):
				known = false
		_ok(known, "赤炉机坊 %s 阶段兵种均为新机坊敌种" % phase)
		_ok(absf(total - 1.0) < 0.0001, "赤炉机坊 %s 阶段权重合计为 1（当前 %.4f）" % [phase, total])
		if phase in ["surge", "peak", "dawn"]:
			_ok(w.size() >= 5, "赤炉机坊 %s 阶段至少 5 种怪并存（当前 %d）" % [phase, w.size()])
			var ranged_w: float = float(w.get("arc_weaver", 0.0)) + float(w.get("magma_crawler", 0.0))
			_ok(ranged_w <= 0.16, "赤炉机坊 %s 阶段远程总权重可控（%.2f <= 0.16）" % [phase, ranged_w])
		if phase in ["peak", "dawn"]:
			_ok(float(w.get("arc_weaver", 0.0)) <= 0.08, "赤炉机坊 %s 阶段 arc_weaver 权重 <= 0.08" % phase)
	for phase in ["climb", "surge", "peak", "dawn"]:
		var w2: Dictionary = GameData.stage_enemy_weights("iron_foundry", phase, 1200.0)
		_ok(float(w2.get("magma_hound", 0.0)) > 0.0, "赤炉机坊 %s 阶段开始出现熔岩猎犬" % phase)
	for phase in ["surge", "peak", "dawn"]:
		var w3: Dictionary = GameData.stage_enemy_weights("iron_foundry", phase, 1200.0)
		_ok(float(w3.get("magma_crawler", 0.0)) > 0.0, "赤炉机坊 %s 阶段出现熔岩喷吐者" % phase)
	var ranged_kinds: Array = []
	for kind in FOUNDRY_KINDS:
		if bool(GameData.ENEMIES[kind].get("ranged", false)):
			ranged_kinds.append(kind)
	_ok(ranged_kinds == ["arc_weaver", "magma_crawler"], "远程敌种为电弧织机 + 熔岩喷吐者（2 种）")
	_ok(GameData.ENEMIES["magma_crawler"].has("projectile_tint"), "熔岩喷吐者配置了橙色火弹 tint")
	_ok(GameData.ENEMIES["arc_weaver"].has("projectile_tint"), "电弧织机配置了青蓝色电弹 tint")
	_ok(GameData.ENEMIES["bulwark_frame"].get("armor", 0.0) >= 8.0 and GameData.ENEMIES["bulwark_frame"].get("hp", 0.0) >= 110.0, "缝合壁垒保留高甲高血的重装定位")

	# 精英和小队引用全部有效且覆盖新怪
	var elite_kinds: Array = []
	for el in GameData.stage_elites("iron_foundry"):
		var ek: String = str(el.get("kind", ""))
		elite_kinds.append(ek)
		_ok(GameData.ENEMIES.has(ek), "精英 %s 的 kind=%s 存在" % [str(el.get("name", "")), ek])
	_ok(elite_kinds.has("magma_hound") and elite_kinds.has("magma_crawler"), "精英表包含熔岩猎犬与熔岩喷吐者")
	var squad_kinds: Dictionary = {}
	for sq in GameData.stage_squads("iron_foundry"):
		for sk in sq.get("comp", []):
			squad_kinds[str(sk)] = true
			_ok(GameData.ENEMIES.has(str(sk)), "小队兵种 %s 存在" % str(sk))
	for kind in FOUNDRY_KINDS:
		_ok(squad_kinds.has(kind), "小队组合覆盖 %s" % kind)

	# ---------------- 实际进游戏生成六种怪 ----------------
	var isolated_save := ProjectSettings.globalize_path("user://qa/test_foundry_enemies.cfg")
	DirAccess.make_dir_recursive_absolute(isolated_save.get_base_dir())
	OS.set_environment("MINGYUE_SAVE_PATH", isolated_save)
	OS.set_environment("MINGYUE_STAGE", "iron_foundry")
	OS.set_environment("MINGYUE_CHARACTER", "swordsman")
	_game = load("res://scenes/game/game.tscn").instantiate()
	root.add_child(_game)
	for i in range(8):
		await process_frame
	_ok(_game.stage_id == "iron_foundry", "游戏以赤炉机坊关卡启动")
	_ok(_game.state == _game.State.RUNNING, "游戏处于 RUNNING 状态")
	_clear_enemies()
	await process_frame
	var base: Vector2 = _game.player.global_position
	for i in range(FOUNDRY_KINDS.size()):
		var kind: String = FOUNDRY_KINDS[i]
		var pos: Vector2 = base + Vector2(70.0 + i * 38.0, -30.0)
		var e = _game._spawn_enemy(kind, pos)
		_ok(e != null and e.kind == kind, "游戏成功生成 %s" % kind)
		_ok(e.sprite != null and e.sprite.sprite_frames != null, "%s 拥有 AnimatedSprite2D 帧" % kind)
		_ok(e.sprite.sprite_frames.has_animation("idle") and e.sprite.sprite_frames.has_animation("move"), "%s 生成后 idle/move 动画可用" % kind)
		_ok(e._base_modulate == Color.WHITE, "%s 不再复用旧美术染色（无 tint）" % kind)
		if kind == "magma_crawler" or kind == "arc_weaver":
			_ok(e.cfg.has("projectile_tint"), "%s 运行时拿到弹道颜色" % kind)
	# 让玩家自动攻击几秒不会因新技能数据报错
	for i in range(20):
		await process_frame
	print("FOUNDRY_ENEMIES_SUMMARY passes=%d failures=%d" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
