class_name ArtRegistry
extends RefCounted
## Central art lookup + future AI-art override hook.
##
## Code-drawn art lives under res://assets/art/... and is always present.
## If a file with the same key is later placed at
## res://assets/art/ai_generated/<key>.png (and imported by Godot), it wins
## automatically. See docs/ART_PIPELINE_AI_HANDOFF.md for the key list.

const AI_OVERRIDE_ROOT := "res://assets/art/ai_generated/"

## 性能：贴图与帧集合构建一次后全局共享，避免每个敌人 / 弹幕 / 掉落物重建 SpriteFrames。
static var _texture_cache: Dictionary = {}
static var _frames_cache: Dictionary = {}


static func override_available(key: String) -> bool:
	return ResourceLoader.exists(AI_OVERRIDE_ROOT + key + ".png")


## Returns the AI override when one exists, otherwise the code-drawn fallback.
static func texture(key: String, fallback_path: String) -> Texture2D:
	var cache_key := key + "|" + fallback_path
	if _texture_cache.has(cache_key):
		return _texture_cache[cache_key]
	var override_path := AI_OVERRIDE_ROOT + key + ".png"
	if ResourceLoader.exists(override_path):
		var override_tex = load(override_path)
		if override_tex is Texture2D:
			_texture_cache[cache_key] = override_tex
			return override_tex
	var fallback = load(fallback_path)
	if fallback is Texture2D:
		_texture_cache[cache_key] = fallback
		return fallback
	push_warning("ArtRegistry: missing texture %s (%s)" % [key, fallback_path])
	return null


## Builds SpriteFrames from numbered PNG frames, or from explicit file names
## via {"files": ["cast_windup", "cast_strike"]}.
## Each entry: {"name": "idle", "prefix": "idle_", "count": 2, "fps": 6.0, "loop": true}
## When override_key is given, an AI-generated frame at
## res://assets/art/ai_generated/<override_key>/<frame_stem>.png wins per frame.
static func sprite_frames(base_dir: String, animations: Array, override_key: String = "") -> SpriteFrames:
	var cache_key := base_dir + "|" + override_key + "|" + JSON.stringify(animations)
	if _frames_cache.has(cache_key):
		return _frames_cache[cache_key]
	var frames := SpriteFrames.new()
	for anim in animations:
		var anim_name: String = anim["name"]
		if frames.has_animation(anim_name):
			frames.remove_animation(anim_name)
		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, float(anim.get("fps", 8.0)))
		frames.set_animation_loop(anim_name, bool(anim.get("loop", true)))
		var frame_stems: Array = []
		if anim.has("files"):
			for file_name in anim["files"]:
				frame_stems.append(str(file_name))
		else:
			for i in range(int(anim["count"])):
				frame_stems.append("%s%d" % [str(anim["prefix"]), i])
		for stem in frame_stems:
			var frame_path := "%s/%s.png" % [base_dir, str(stem)]
			if override_key != "":
				var override_path := "%s%s/%s.png" % [AI_OVERRIDE_ROOT, override_key, str(stem)]
				if ResourceLoader.exists(override_path):
					frame_path = override_path
			if not ResourceLoader.exists(frame_path):
				push_warning("ArtRegistry: missing frame %s" % frame_path)
				continue
			var tex = load(frame_path)
			if tex is Texture2D:
				frames.add_frame(anim_name, tex)
	_frames_cache[cache_key] = frames
	return frames


## Single sprite name -> texture path, used for projectiles, pickups and decor.
static func frame_path(base_dir: String, prefix: String, index: int) -> String:
	return "%s/%s%d.png" % [base_dir, prefix, index]
