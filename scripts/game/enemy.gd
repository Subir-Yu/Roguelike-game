class_name Enemy
extends Node2D
## Data-driven enemy: chasers, ranged casters and telegraphed dash bosses.
## Boss patterns: guardian = double-blade dash, elder = blood seal barrage,
## lord = greatsword dash with a ground-slam volley.

const BODY_OFFSET := Vector2(0, -10)

var game: Node = null
var kind: String = "bandit"
var cfg: Dictionary = {}
var display_name: String = ""
var max_hp: float = 10.0
var hp: float = 10.0
var speed: float = 50.0
var damage: float = 8.0
var ranged_damage: float = 10.0
var radius: float = 14.0
var xp_value: int = 4
var contact_cd: float = 0.85
var body_scale: float = 1.0
var is_boss: bool = false
var is_final_boss: bool = false
var is_elite: bool = false
var alive: bool = true
var armor: float = 0.0

var _hit_flash: float = 0.0
var _contact_cd: float = 0.3
var _cast_cd: float = 1.5
var _casting: bool = false
var _cast_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_dir: Vector2 = Vector2.ZERO
var _summoned: bool = false
var _enraged: bool = false
var _dash_trail: float = 0.0
var _boss_pattern: String = "dash"
var _telegraph_color: Color = Color(1.0, 0.45, 0.35)
var _cast_windup: float = 0.5
var _projectile_damage: float = 12.0
var _after_dash_volley: bool = false
var _base_modulate: Color = Color.WHITE
var _elite_aura: Sprite2D = null

var sprite: AnimatedSprite2D
var shadow: Sprite2D
var telegraph: Sprite2D


func setup(game_ref: Node, kind_id: String, hp_mult: float = 1.0, dmg_mult: float = 1.0, boss_conf: Dictionary = {}, elite: bool = false) -> void:
	game = game_ref
	kind = kind_id
	cfg = GameData.ENEMIES[kind]
	contact_cd = float(cfg.get("contact_cd", 0.85))
	xp_value = int(cfg.get("xp", 4))
	body_scale = float(cfg.get("scale", 1.0))
	display_name = str(cfg.get("name", kind_id))
	_boss_pattern = str(cfg.get("pattern", "dash"))
	_telegraph_color = cfg.get("telegraph_color", Color(1.0, 0.45, 0.35))
	_cast_windup = float(cfg.get("cast_windup", 0.5))
	_projectile_damage = float(cfg.get("projectile_damage", 12.0))
	_base_modulate = cfg.get("tint", Color.WHITE)
	if not boss_conf.is_empty():
		is_boss = true
		is_final_boss = bool(boss_conf.get("final", false))
		display_name = str(boss_conf.get("name", "Boss"))
		max_hp = float(boss_conf["hp"])
		speed = float(boss_conf["speed"])
		# Boss 的基础伤害随出场时间抬升（最多 ×2.2）：后期 Boss 不能只是血厚的木桩。
		var boss_dmg_scale: float = 1.0 + clampf(game.elapsed / 600.0, 0.0, 1.5) * 0.8
		damage = float(boss_conf["damage"]) * boss_dmg_scale
		_projectile_damage = float(cfg.get("projectile_damage", 12.0)) * boss_dmg_scale
		xp_value = int(cfg.get("xp", 35))
		radius = float(cfg["radius"])
		body_scale = float(boss_conf.get("scale", 1.0))
	else:
		max_hp = float(cfg["hp"]) * hp_mult
		# 夜越深妖氛越盛：普通怪的移速随时间缓慢抬升（最多 +55%），配合迟滞符封走位。
		var speed_mult: float = 1.0 + clampf(game.elapsed / 900.0, 0.0, 0.55)
		speed = float(cfg["speed"]) * game.rng.randf_range(0.95, 1.06) * speed_mult
		damage = float(cfg["damage"]) * dmg_mult
		ranged_damage = float(cfg.get("projectile_damage", 10.0)) * dmg_mult
		radius = float(cfg["radius"])
		armor = float(cfg.get("armor", 0.0)) * (1.0 + game.elapsed / 420.0)
		if bool(cfg.get("ranged", false)):
			_cast_cd = game.rng.randf_range(0.6, 2.2)
		if elite:
			is_elite = true
			max_hp *= 6.5
			speed *= 0.92
			damage *= 1.35
			ranged_damage *= 1.25
			armor *= 1.5
			xp_value = int(round(float(xp_value) * 6.0))
			radius *= 1.25
			body_scale *= 1.32
			display_name = "精英·" + display_name
			_base_modulate = Color(1.08, 1.0, 0.86, 1.0)
	hp = max_hp
	_contact_cd = game.rng.randf_range(0.15, 0.5)
	_build_visuals()


func _build_visuals() -> void:
	shadow = Sprite2D.new()
	shadow.texture = ArtRegistry.texture("vfx/shadow", "res://assets/art/vfx/shadow.png")
	var shadow_scale := body_scale * (1.55 if is_boss else 0.95)
	shadow.scale = Vector2(shadow_scale, shadow_scale * 0.72)
	shadow.position = Vector2(0, -1)
	add_child(shadow)

	if is_boss:
		telegraph = Sprite2D.new()
		telegraph.texture = ArtRegistry.texture("vfx/boss_telegraph", "res://assets/art/vfx/boss_telegraph.png")
		telegraph.position = Vector2(0, -4)
		telegraph.scale = Vector2(body_scale, body_scale)
		telegraph.modulate = Color(_telegraph_color.r, _telegraph_color.g, _telegraph_color.b, 0.0)
		telegraph.z_index = -1
		add_child(telegraph)

	if is_elite:
		_elite_aura = Sprite2D.new()
		_elite_aura.texture = ArtRegistry.texture("vfx/glow", "res://assets/art/vfx/glow.png")
		_elite_aura.position = Vector2(0, -14.0 * body_scale)
		_elite_aura.scale = Vector2(0.72, 0.72) * body_scale
		_elite_aura.modulate = Color(1.0, 0.76, 0.28, 0.55)
		add_child(_elite_aura)

	sprite = AnimatedSprite2D.new()
	var anims: Array = []
	anims.append_array(cfg["anims"])
	if cfg.has("cast_anims"):
		anims.append_array(cfg["cast_anims"])
	sprite.sprite_frames = ArtRegistry.sprite_frames(str(cfg["frames"]), anims, "characters/" + kind)
	# apply body scale, keeping the authored ground anchor at the feet
	sprite.position = Vector2(0, 0)
	sprite.offset = Vector2(0, float(cfg.get("sprite_offset_y", -19.0)) * body_scale)
	sprite.scale = Vector2(body_scale, body_scale)
	add_child(sprite)
	_play("idle", true)


func health_ratio() -> float:
	return 0.0 if max_hp <= 0.0 else clampf(hp / max_hp, 0.0, 1.0)


func center() -> Vector2:
	return global_position + Vector2(0, -14.0 * body_scale)


func take_damage(amount: float, is_crit: bool = false, show_number: bool = true) -> void:
	if not alive:
		return
	# 护甲：每次受击固定减伤，但至少吃下原始伤害的 25%，避免高甲怪对低伤高频兵器完全免疫。
	var final_amount: float = amount
	if armor > 0.0:
		final_amount = maxf(amount * 0.25, amount - armor)
	hp -= final_amount
	_hit_flash = 0.08
	if show_number and game != null and game.has_method("on_enemy_damaged"):
		game.on_enemy_damaged(self, final_amount, is_crit)
	if hp <= 0.0:
		alive = false
		if game != null and game.has_method("on_enemy_killed"):
			game.on_enemy_killed(self)


func apply_knockback(vector: Vector2) -> void:
	if is_boss:
		return
	_move_with_collision(vector)


## 实体障碍会挡住敌人走位；近身时沿障碍外缘滑动，而不是穿墙。
func _move_with_collision(move: Vector2) -> void:
	if game != null and game.has_method("resolve_entity_collision"):
		global_position = game.resolve_entity_collision(global_position + move, radius * 0.8)
	else:
		global_position += move


func _process(delta: float) -> void:
	if not alive or game == null or game.state != game.State.RUNNING:
		return
	var player = game.player
	if player == null or not player.alive:
		return
	if _hit_flash > 0.0:
		_hit_flash -= delta
		sprite.modulate = Color(1.85, 1.55, 1.45, 1.0)
	else:
		sprite.modulate = _base_modulate
	if game.has_method("is_enemy_frozen") and game.is_enemy_frozen(self):
		if _hit_flash <= 0.0:
			sprite.modulate = Color(_base_modulate.r * 0.55, _base_modulate.g * 0.82, minf(1.6, _base_modulate.b * 1.25 + 0.25), 1.0)
		return
	if _elite_aura != null:
		_elite_aura.modulate.a = 0.48 + 0.16 * sin(Time.get_ticks_msec() * 0.006 + float(get_instance_id() % 100))
	_contact_cd = maxf(0.0, _contact_cd - delta)

	var to_player: Vector2 = player.global_position - global_position
	var dist: float = to_player.length()
	var dir: Vector2 = to_player / dist if dist > 0.001 else Vector2.RIGHT
	if absf(dir.x) > 0.05:
		sprite.flip_h = dir.x < 0.0

	if is_boss:
		_process_boss(delta, dir, dist)
	elif bool(cfg.get("ranged", false)):
		_process_caster(delta, dir, dist)
	else:
		_move_with_collision(dir * speed * delta)
		_play(cfg["move_anim"], false)

	# contact damage
	var touch: float = global_position.distance_to(player.global_position)
	if player.alive and _contact_cd <= 0.0 and touch <= radius + 15.0:
		_contact_cd = contact_cd
		player.take_damage(damage)


func _process_caster(delta: float, dir: Vector2, dist: float) -> void:
	var attack_range: float = float(cfg["attack_range"])
	var keep_distance: float = float(cfg["keep_distance"])
	_cast_cd -= delta
	if dist > attack_range:
		_move_with_collision(dir * speed * delta)
		_play(cfg["move_anim"], false)
	elif dist < keep_distance:
		_move_with_collision(-dir * (speed * 0.75) * delta)
		_play(cfg["move_anim"], false)
	else:
		_play("idle", false)
	if _cast_cd <= 0.0 and dist <= attack_range + 30.0:
		_cast_cd = float(cfg["cast_cd"])
		var aim: Vector2 = (game.player.global_position + Vector2(0, -12) - center()).normalized()
		var params: Dictionary = {"damage": ranged_damage, "speed": float(cfg["projectile_speed"])}
		if float(cfg.get("slow_mult", 0.0)) > 0.0:
			params["slow_mult"] = float(cfg["slow_mult"])
			params["slow_time"] = float(cfg.get("slow_time", 2.0))
		game.spawn_enemy_projectile(
			global_position + Vector2(0, -16) + aim * 14.0,
			aim,
			params
		)


func _process_boss(delta: float, dir: Vector2, dist: float) -> void:
	if _dash_timer > 0.0:
		_dash_timer -= delta
		_move_with_collision(_dash_dir * (speed * float(cfg.get("dash_mult", 5.2))) * delta)
		_dash_trail -= delta
		if _dash_trail <= 0.0 and game.has_method("spawn_dash_dust"):
			_dash_trail = 0.045
			game.spawn_dash_dust(global_position)
		if _dash_timer <= 0.0:
			_play("idle", false)
			if _after_dash_volley and _boss_pattern == "overlord":
				_after_dash_volley = false
				_cast_ground_nova()
		return
	if _casting:
		_cast_timer -= delta
		if _cast_timer <= 0.0:
			_casting = false
			if telegraph != null:
				telegraph.modulate.a = 0.0
			if game.has_method("play_cast_sfx"):
				game.play_cast_sfx()
			_finish_boss_cast(dir)
		else:
			if telegraph != null:
				telegraph.modulate = Color(_telegraph_color.r, _telegraph_color.g, _telegraph_color.b, 0.35 + 0.5 * (1.0 - _cast_timer / maxf(_cast_windup, 0.05)))
			_play("cast", false)
		return

	_cast_cd -= delta
	_play("idle", false)
	# hover closer until within a comfortable cast distance
	var preferred: float = float(cfg.get("preferred", 96.0))
	if dist > preferred:
		_move_with_collision(dir * speed * delta)
	elif _boss_pattern == "barrage" and dist < preferred * 0.72:
		# The elder kites backwards while preparing blood-seal volleys.
		_move_with_collision(-dir * speed * float(cfg.get("retreat_mult", 0.85)) * delta)
	if not _summoned and hp <= max_hp * 0.5:
		_summoned = true
		if game.has_method("summon_boss_adds"):
			game.summon_boss_adds(global_position, is_final_boss)
	# 血月收命阶段（FINAL_BOSS_TIME=660s 起）终局 Boss 狂暴；若拖到 720s 仍未击杀则直接落败。
	if is_final_boss and not _enraged and game.elapsed >= GameData.FINAL_BOSS_TIME:
		_enraged = true
		speed *= 1.25
		damage *= 1.25
		if game.has_method("announce_boss_enrage"):
			game.announce_boss_enrage()
	if _cast_cd <= 0.0 and dist < 430.0 and telegraph != null:
		_cast_cd = float(cfg.get("cast_cd", 4.4)) * (0.72 if _enraged else 1.0)
		_casting = true
		_cast_timer = _cast_windup
		telegraph.modulate = Color(_telegraph_color.r, _telegraph_color.g, _telegraph_color.b, 0.4)
		_play("cast", true)


func _finish_boss_cast(dir: Vector2) -> void:
	match _boss_pattern:
		"barrage":
			# 血衣长老：扇形血符弹幕，不冲锋。
			_fire_boss_volley(global_position + Vector2(0, -18), dir, int(cfg.get("volley_count", 5)), float(cfg.get("volley_spread_deg", 54.0)), float(cfg.get("projectile_speed", 176.0)))
		"overlord":
			# 血衣宗主：重刀冲锋，收招时向四周爆出血环。
			_dash_timer = 0.42
			_dash_dir = dir
			_dash_trail = 0.0
			_after_dash_volley = true
		_:
			# 血衣护法：双刀突进斩。
			_dash_timer = 0.4
			_dash_dir = dir
			_dash_trail = 0.0


func _fire_boss_volley(origin: Vector2, base_dir: Vector2, count: int, spread_deg: float, bolt_speed: float) -> void:
	for i in range(count):
		var t: float = 0.0 if count <= 1 else float(i) / float(count - 1) - 0.5
		var bolt_dir: Vector2 = base_dir.rotated(deg_to_rad(t * spread_deg))
		_spawn_boss_bolt(origin, bolt_dir, bolt_speed)


func _cast_ground_nova() -> void:
	var count: int = int(cfg.get("dash_volley", 6))
	var bolt_speed: float = float(cfg.get("projectile_speed", 188.0))
	var spin_offset: float = float(game.elapsed) * 0.35
	for i in range(count):
		var bolt_dir: Vector2 = Vector2.RIGHT.rotated(TAU * float(i) / float(count) + spin_offset)
		_spawn_boss_bolt(global_position + Vector2(0, -18), bolt_dir, bolt_speed)
	if game.has_method("spawn_fx"):
		game.spawn_fx("ring", global_position + Vector2(0, -6), {
			"color": _telegraph_color, "radius": 118.0, "duration": 0.45,
		})


func _spawn_boss_bolt(origin: Vector2, bolt_dir: Vector2, bolt_speed: float) -> void:
	var dmg: float = _projectile_damage * (1.25 if _enraged else 1.0)
	game.spawn_enemy_projectile(origin, bolt_dir, {"damage": dmg, "speed": bolt_speed, "tint": _telegraph_color, "scale": 1.15})


func _play(anim: String, restart: bool) -> void:
	if sprite == null or not sprite.sprite_frames.has_animation(anim):
		return
	if restart or sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)
