class_name DamageNumberLayer
extends Node2D
## 战斗飘字批量绘制层：所有伤害/治疗数字在同一次 _draw 中完成，
## 取代“每次命中 new 一个 Node2D + 字体三遍绘制”的高开销做法。
## 同一敌人短时间内的连续非暴击伤害会合并为递增的总数；条目数量有上限，
## 满时优先腾出最老的非暴击条目，暴击始终优先保留。

const FONT: Font = preload("res://assets/fonts/fusion-pixel-10px-zh_hans.ttf")
const OUTLINE_COLOR := Color(0.03, 0.05, 0.08, 1.0)
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.45)
const MAX_ENTRIES: int = 40
const MERGE_WINDOW: float = 0.14

var _entries: Array[Dictionary] = []


func _ready() -> void:
	z_index = 60
	set_process(true)


func add_entry(pos: Vector2, text: String, color: Color, crit: bool, lifetime: float, key: int = -1) -> void:
	# 同一敌人的非暴击伤害在短窗口内合并，避免被围殴时几十条数字同时刷屏。
	if not crit and key >= 0:
		var count: int = _entries.size()
		for i in range(count):
			var entry: Dictionary = _entries[i]
			if int(entry["key"]) == key and not bool(entry["crit"]):
				var age: float = float(entry["t"])
				if age <= MERGE_WINDOW:
					entry["value"] = int(entry["value"]) + int(round(text.to_float()))
					entry["text"] = str(entry["value"])
					entry["t"] = 0.0
					entry["life"] = maxf(float(entry["life"]), lifetime)
					entry["pos"] = Vector2(entry["pos"]) + (pos - Vector2(entry["pos"])) * 0.25
					_entries[i] = entry
					return
	if _entries.size() >= MAX_ENTRIES:
		if crit:
			# 腾出最老的非暴击条目给暴击让位；全为暴击则放弃新条目。
			var victim: int = -1
			var worst: float = -1.0
			for i in range(_entries.size()):
				var e: Dictionary = _entries[i]
				if bool(e["crit"]):
					continue
				var p: float = float(e["t"]) / maxf(0.01, float(e["life"]))
				if p > worst:
					worst = p
					victim = i
			if victim < 0:
				return
			_entries.remove_at(victim)
		else:
			# 非暴击满员时替换最老的非暴击条目，不动暴击。
			var victim2: int = -1
			var worst2: float = -1.0
			for i in range(_entries.size()):
				var e2: Dictionary = _entries[i]
				if bool(e2["crit"]):
					continue
				var p2: float = float(e2["t"]) / maxf(0.01, float(e2["life"]))
				if p2 > worst2:
					worst2 = p2
					victim2 = i
			if victim2 < 0:
				return
			_entries.remove_at(victim2)
	_entries.append({
		"pos": pos,
		"text": text,
		"value": int(round(text.to_float())),
		"color": color,
		"crit": crit,
		"life": maxf(0.05, lifetime),
		"t": 0.0,
		"key": key,
	})


func active_count() -> int:
	return _entries.size()


func clear_all() -> void:
	_entries.clear()
	queue_redraw()


func _process(delta: float) -> void:
	if _entries.is_empty():
		return
	var write: int = 0
	for i in range(_entries.size()):
		var entry: Dictionary = _entries[i]
		var t: float = float(entry["t"]) + delta
		entry["t"] = t
		if t < float(entry["life"]):
			var p: float = clampf(t / float(entry["life"]), 0.0, 1.0)
			var pos: Vector2 = entry["pos"]
			pos.y -= 36.0 * delta * (1.05 - p * 0.7)
			entry["pos"] = pos
			_entries[write] = entry
			write += 1
	if write < _entries.size():
		_entries.resize(write)
	queue_redraw()


func _draw() -> void:
	for entry in _entries:
		var text: String = str(entry["text"])
		if text.is_empty():
			continue
		var p: float = clampf(float(entry["t"]) / float(entry["life"]), 0.0, 1.0)
		var fade: float = 1.0 - smoothstep(0.55, 1.0, p)
		var color: Color = entry["color"]
		color.a *= fade
		var crit: bool = bool(entry["crit"])
		var font_size: int = 35 if crit else 20
		var pos: Vector2 = entry["pos"] + Vector2(-80.0, -5.0 + float(font_size) * 0.36)
		draw_string(FONT, pos + Vector2(0.0, 2.0), text, HORIZONTAL_ALIGNMENT_CENTER, 160.0, font_size, Color(SHADOW_COLOR.r, SHADOW_COLOR.g, SHADOW_COLOR.b, SHADOW_COLOR.a * fade))
		draw_string_outline(FONT, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 160.0, font_size, 5, Color(OUTLINE_COLOR.r, OUTLINE_COLOR.g, OUTLINE_COLOR.b, OUTLINE_COLOR.a * fade))
		draw_string(FONT, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 160.0, font_size, color)
