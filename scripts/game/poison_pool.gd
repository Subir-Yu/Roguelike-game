class_name PoisonPool
extends Node2D
## Lingering venom cloud left by the gourd. Ticks damage to enemies inside.

var game: Node = null
var radius: float = 44.0
var duration: float = 3.4
var tick_interval: float = 0.5
var tick_damage: float = 5.0
var _age: float = 0.0
var _tick_timer: float = 0.15
var _bubbles: Array = []


func setup(game_ref: Node, radius_value: float, duration_value: float, tick_value: float, damage_value: float) -> void:
	game = game_ref
	radius = radius_value
	duration = duration_value
	tick_interval = maxf(0.05, tick_value)
	tick_damage = damage_value
	z_index = -10
	for i in range(12):
		_bubbles.append({
			"pos": Vector2(game.rng.randf_range(-radius * 0.8, radius * 0.8), game.rng.randf_range(-radius * 0.6, radius * 0.6)),
			"r": game.rng.randf_range(1.5, 3.6),
			"vy": game.rng.randf_range(6.0, 16.0),
			"phase": game.rng.randf_range(0.0, TAU),
		})


func _process(delta: float) -> void:
	if game == null or game.state != game.State.RUNNING:
		return
	_age += delta
	if _age >= duration:
		queue_free()
		return
	for b in _bubbles:
		var pos: Vector2 = b["pos"]
		pos.y -= float(b["vy"]) * delta
		if pos.y < -radius * 0.75:
			pos = Vector2(game.rng.randf_range(-radius * 0.8, radius * 0.8), radius * 0.65)
		b["pos"] = pos
	_tick_timer -= delta
	if _tick_timer <= 0.0:
		_tick_timer += tick_interval
		_apply_tick()
	queue_redraw()


func _apply_tick() -> void:
	for enemy in game.get_active_enemies():
		if not is_instance_valid(enemy) or not enemy.alive:
			continue
		if global_position.distance_to(enemy.global_position) <= radius + float(enemy.radius) * 0.6:
			enemy.take_damage(tick_damage, false, false)
			if game.has_method("on_pool_damage"):
				game.on_pool_damage(enemy, tick_damage)


func _draw() -> void:
	var p: float = clampf(_age / maxf(duration, 0.01), 0.0, 1.0)
	var fade: float = clampf(_age / 0.15, 0.0, 1.0) * clampf((duration - _age) / 0.4, 0.0, 1.0)
	# breathing radius makes the puddle feel alive
	var r: float = radius * (0.94 + 0.05 * sin(_age * 4.0))
	draw_circle(Vector2(0, 3), r, Color(0.10, 0.20, 0.12, 0.32 * fade))
	draw_circle(Vector2(0, 1), r * 0.82, Color(0.24, 0.42, 0.18, 0.30 * fade))
	draw_circle(Vector2(0, 0), r * 0.52, Color(0.42, 0.62, 0.24, 0.20 * fade))
	draw_arc(Vector2(0, 1), r, 0.0, TAU, 40, Color(0.63, 0.86, 0.36, 0.55 * fade), 2.0, true)
	# venom bubbles
	for b in _bubbles:
		var pos: Vector2 = b["pos"]
		var tw: float = 0.55 + 0.45 * sin(_age * 5.5 + float(b["phase"]))
		draw_circle(pos, float(b["r"]), Color(0.72, 0.95, 0.45, 0.5 * fade * tw))
	# warning ticks around the rim
	var spin: float = _age * 0.6
	for i in range(10):
		var ang: float = TAU * float(i) / 10.0 + spin
		var a: Vector2 = Vector2.RIGHT.rotated(ang)
		draw_line(a * (r * 0.97), a * (r * 1.08), Color(0.78, 0.98, 0.5, 0.45 * fade), 1.5, true)
	# remaining-life arc
	draw_arc(Vector2.ZERO, r * 1.12, -PI / 2.0, -PI / 2.0 + TAU * (1.0 - p), 40, Color(0.9, 1.0, 0.7, 0.35 * fade), 1.4, true)
