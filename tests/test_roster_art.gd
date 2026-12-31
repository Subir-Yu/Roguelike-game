extends SceneTree
## 新侠客专属角色帧回归（无头）：铁山客 / 夜枭不再复用旧侠客外观。
## 运行：MINGYUE_SAVE_PATH=/tmp/xxx/progress.cfg godot --headless --path . --script tests/test_roster_art.gd

const STEMS: Array[String] = ["idle_0", "idle_1", "walk_0", "walk_1", "walk_2", "walk_3"]

var passes: int = 0
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		passes += 1
		print("PASS " + label)
	else:
		failures += 1
		print("FAIL " + label)


func _pixel_hash(path: String) -> int:
	if not ResourceLoader.exists(path):
		return 0
	var res: Resource = load(path)
	if not (res is Texture2D):
		return 0
	var img: Image = (res as Texture2D).get_image()
	if img == null:
		return 0
	if img.is_compressed():
		img.decompress()
	return hash(img.get_data())


func _opaque_count(path: String) -> int:
	var res: Resource = load(path)
	if not (res is Texture2D):
		return -1
	var img: Image = (res as Texture2D).get_image()
	if img == null:
		return -1
	if img.is_compressed():
		img.decompress()
	var n: int = 0
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a > 0.5:
				n += 1
	return n


func _run() -> void:
	var gd = load("res://scripts/game/game_data.gd")
	var hcfg: Dictionary = gd.CHARACTERS.get("hammerer", {})
	var ocfg: Dictionary = gd.CHARACTERS.get("assassin", {})
	var scfg: Dictionary = gd.CHARACTERS.get("swordsman", {})
	var dcfg: Dictionary = gd.CHARACTERS.get("blade_dancer", {})

	# 1) 配置指向各自的独立美术目录
	_check(str(hcfg.get("frames", "")) == "res://assets/art/characters/hammerer/frames", "hammerer frames point to dedicated dir")
	_check(str(hcfg.get("art_key", "")) == "characters/hammerer", "hammerer art_key is dedicated")
	_check(str(ocfg.get("frames", "")) == "res://assets/art/characters/night_owl/frames", "night owl player frames use night_owl dir (not enemy assassin)")
	_check(str(ocfg.get("art_key", "")) == "characters/night_owl", "night owl art_key is dedicated")
	_check(not hcfg.has("tint") and not ocfg.has("tint"), "new heroes have no tint patch over borrowed art")
	_check(str(hcfg.get("frames", "")) != str(scfg.get("frames", "")) and str(hcfg.get("frames", "")) != str(dcfg.get("frames", "")), "hammerer no longer reuses swordsman frames")
	_check(str(ocfg.get("frames", "")) != str(dcfg.get("frames", "")) and str(ocfg.get("frames", "")) != str(scfg.get("frames", "")), "night owl no longer reuses blade dancer frames")

	# 2) 两个新角色各 6 帧 32x32 存在、可加载、非空、有透明通道
	for cid in ["hammerer", "assassin"]:
		var cfg: Dictionary = gd.CHARACTERS.get(cid, {})
		var dir: String = str(cfg.get("frames", ""))
		var anims: Array = cfg.get("anims", [])
		_check(anims.size() == 2 and str(anims[0].get("prefix", "")) == "idle_" and int(anims[0].get("count", 0)) == 2, "%s idle anim 2 frames" % cid)
		_check(anims.size() == 2 and str(anims[1].get("prefix", "")) == "walk_" and int(anims[1].get("count", 0)) == 4, "%s run anim 4 frames" % cid)
		var full: bool = true
		var sizes_ok: bool = true
		var opaque_ok: bool = true
		for stem in STEMS:
			var p: String = dir.path_join(stem + ".png")
			if not ResourceLoader.exists(p):
				full = false
				continue
			var tex = load(p)
			if not (tex is Texture2D) or tex.get_width() != 32 or tex.get_height() != 32:
				sizes_ok = false
				continue
			var op: int = _opaque_count(p)
			if op < 120 or op > 900:
				opaque_ok = false
		_check(full, "%s all 6 frames exist and load" % cid)
		_check(sizes_ok, "%s all frames are 32x32" % cid)
		_check(opaque_ok, "%s frames are non-empty pixel art with transparent background" % cid)

	# 3) 四个可玩角色的立绘两两不同，且新角色的 6 帧确实在动
	var paths: Dictionary = {}
	for cid in gd.CHARACTER_ORDER:
		var cfg: Dictionary = gd.CHARACTERS.get(cid, {})
		paths[str(cid)] = str(cfg.get("frames", "")).path_join("idle_0.png")
	var hashes: Dictionary = {}
	for cid in paths.keys():
		hashes[cid] = _pixel_hash(str(paths[cid]))
	var keys: Array = hashes.keys()
	var unique: bool = true
	for i in range(keys.size()):
		if int(hashes[keys[i]]) == 0:
			unique = false
		for j in range(i + 1, keys.size()):
			if int(hashes[keys[i]]) == int(hashes[keys[j]]):
				unique = false
	_check(keys.size() == 4 and unique, "all 4 playable heroes have distinct idle_0 artwork")

	for cid in ["hammerer", "assassin"]:
		var cfg: Dictionary = gd.CHARACTERS.get(cid, {})
		var dir: String = str(cfg.get("frames", ""))
		var seen: Dictionary = {}
		for stem in STEMS:
			seen[_pixel_hash(dir.path_join(stem + ".png"))] = true
		_check(seen.size() == STEMS.size(), "%s has 6 distinct frames (idle/walk animation really moves)" % cid)

	# 4) 夜枭玩家帧不能覆盖敌方疾影刺客（characters/assassin）的原有帧
	var enemy_idle: String = "res://assets/art/characters/assassin/frames/walk_0.png"
	_check(ResourceLoader.exists(enemy_idle), "enemy assassin frames remain intact")
	_check(_pixel_hash(enemy_idle) != _pixel_hash(str(ocfg.get("frames", "")).path_join("idle_0.png")), "player night owl art differs from enemy assassin art")

	# 5) 四名可操作侠客：AI 半身立绘（art_key/portrait）、专属兵器图谱可用；
	#    原有 idle_0 像素帧与 64px 兵器图标仍作为回退资源保留。
	for cid in gd.CHARACTER_ORDER:
		var cfg: Dictionary = gd.CHARACTERS.get(cid, {})
		var art_key: String = str(cfg.get("art_key", ""))
		var portrait_path: String = "res://assets/art/ai_generated/%s/portrait.png" % art_key
		var portrait_tex = load(portrait_path) if ResourceLoader.exists(portrait_path) else null
		_check(portrait_tex is Texture2D and (portrait_tex as Texture2D).get_width() >= 256 and (portrait_tex as Texture2D).get_width() == (portrait_tex as Texture2D).get_height(), "%s AI portrait override loads (square >=256)" % cid)
		var fallback_path: String = str(cfg.get("frames", "")).path_join("idle_0.png")
		_check(ResourceLoader.exists(fallback_path) and load(fallback_path) is Texture2D, "%s roster idle_0 fallback resource still loads" % cid)
		var weapon_id: String = str(cfg.get("start_weapon", ""))
		var weapon_path: String = "res://assets/art/ai_generated/weapons/%s.png" % weapon_id
		var weapon_tex = load(weapon_path) if ResourceLoader.exists(weapon_path) else null
		_check(weapon_tex is Texture2D and (weapon_tex as Texture2D).get_width() >= 256 and (weapon_tex as Texture2D).get_width() == (weapon_tex as Texture2D).get_height(), "%s exclusive weapon illustration loads (%s)" % [cid, weapon_id])
		_check(ResourceLoader.exists("res://assets/art/ui/weapon_icons/%s.png" % weapon_id), "%s weapon pixel icon fallback stays intact" % weapon_id)

	print("ROSTER_ART_RESULT passes=%d failures=%d" % [passes, failures])
	quit(0 if failures == 0 else 1)
