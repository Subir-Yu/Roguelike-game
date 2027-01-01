class_name Enemy
extends Node2D
## Data-driven enemy: chasers, ranged casters and Bosses with data-driven movesets.
## Boss moves live in GameData.ENEMIES[kind]["moves"]: each move has a telegraph shape
## (red/orange ground warning), a windup, an attack animation name and a damage multiplier.
## Shapes: dash (line), cone (melee arc), self_aoe (circle around boss), circle (delayed
## ground AOE at the locked target), zones (chain of delayed ground AOEs), fan / ring_shot
## (projectile volleys). Every damaging zone is drawn BEFORE it lands and uses the same
## geometry for damage resolution, so players can always dodge by leaving the warning.

const BODY_OFFSET := Vector2(0, -10)
## 地面预警与伤害判定共用这一份危险色（玩家一眼能认出红色 = 伤害范围）。
const WARN_COLOR := Color(1.0, 0.23, 0.16)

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
var _hit_anim_cd: float = 0.0
var _hit_anim_timer: float = 0.0
var _dying: bool = false
var _death_timer: float = 0.0
var _contact_cd: float = 0.3
var _cast_cd: float = 1.5
var _casting: bool = false
var _cast_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT
var _summoned: bool = false
var _enraged: bool = false
var _dash_trail: float = 0.0
var _telegraph_color: Color = Color(1.0, 0.45, 0.35)
var _projectile_damage: float = 12.0
var _base_modulate: Color = Color.WHITE
var _elite_aura: Sprite2D = null
var _charge_aura: Sprite2D = null
## 上一帧已写入 sprite 的 modulate / flip 状态：值没变就不重复写属性（属性 set 会触发 CanvasItem 更新）。
var _sprite_mod: Color = Color(0.0, 0.0, 0.0, 0.0)
var _sprite_flip: int = -1
var _move_anim: String = "move"
## 是否位于镜头可视范围内（由 Game 的 _update_view_culling 维护）。
## 屏幕外的普通敌人整节点隐藏并暂停精灵动画；AI、碰撞与伤害结算不受影响。
var _in_view: bool = true

# ---- Boss move state machine ----
var _move_cd: float = 1.4
var _current_move: Dictionary = {}
var _last_move_id: String = ""
var _move_dir: Vector2 = Vector2.RIGHT
var _move_target: Vector2 = Vector2.ZERO
var _move_telegraph: Telegraph = null
var _move_strikes: Array = []
var _dash_move: Dictionary = {}
var _dash_speed_px: float = 0.0
var _dash_hit: bool = false
var _dash_ghost_cd: float = 0.0

var sprite: AnimatedSprite2D
var shadow: Sprite2D
var telegraph: Sprite2D = null


func setup(game_ref: Node, kind_id: String, hp_mult: float = 1.0, dmg_mult: float = 1.0, boss_conf: Dictionary = {}, elite: bool = false) -> void:
	game = game_ref
	kind = kind_id
	cfg = GameData.ENEMIES[kind]
	contact_cd = float(cfg.get("contact_cd", 0.85))
	xp_value = int(cfg.get("xp", 4))
	body_scale = float(cfg.get("scale", 1.0))
	display_name = str(cfg.get("name", kind_id))
	_telegraph_color = cfg.get("telegraph_color", Color(1.0, 0.45, 0.35))
	_projectile_damage = float(cfg.get("projectile_damage", 12.0))
	_base_modulate = cfg.get("tint", Color.WHITE)
	_move_anim = str(cfg.get("move_anim", "move"))
	if not boss_conf.is_empty():
		is_boss = true
		is_final_boss = bool(boss_conf.get("final", false))
		display_name = str(boss_conf.get("name", "Boss"))
		max_hp = float(boss_conf["hp"])
		speed = float(boss_conf["speed"])
		# Boss 的基础伤害随出场时间抬升（最多 ×2.2）：后期 Boss 不能只是血厚的木桩。
		var boss_dmg_scale: float = 1.0 + clampf(game.elapsed / 1500.0, 0.0, 1.5) * 0.8
		damage = float(boss_conf["damage"]) * boss_dmg_scale
		_projectile_damage *= boss_dmg_scale
		xp_value = int(cfg.get("xp", 35))
		radius = float(cfg["radius"])
		body_scale = float(boss_conf.get("scale", 1.0))
		_move_cd = float(cfg.get("opener_delay", 1.4)) + game.rng.randf_range(0.0, 0.4)
	else:
		max_hp = float(cfg["hp"]) * hp_mult
		# 夜越深妖氛越盛：普通怪的移速随时间缓慢抬升（最多 +55%），配合迟滞符封走位。
		var speed_mult: float = 1.0 + clampf(game.elapsed / 900.0, 0.0, 0.55)
		speed = float(cfg["speed"]) * game.rng.randf_range(0.95, 1.06) * speed_mult
		damage = float(cfg["damage"]) * dmg_mult
		ranged_damage = float(cfg.get("projectile_damage", 10.0)) * dmg_mult
		radius = float(cfg["radius"])
		armor = float(cfg.get("armor", 0.0)) * (1.0 + clampf(game.elapsed / 1050.0, 0.0, 1.8))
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
	# 阴影统一放到比地形/障碍/拾取物更低的渲染层：所有敌人的阴影先于本体成批绘制，
	# 避免「阴影→本体→阴影→本体」交替导致每只怪都拆一次 2D 批次（WebGL/移动端 draw call 大户）。
	shadow.z_index = -11
	add_child(shadow)

	# Boss 蓄力时脚下的能量光晕：颜色取该 Boss 的出招色，能直观看出前摇正在读条。
	if is_boss:
		_charge_aura = Sprite2D.new()
		_charge_aura.texture = ArtRegistry.texture("vfx/glow", "res://assets/art/vfx/glow.png")
		_charge_aura.position = Vector2(0, -24.0 * body_scale)
		_charge_aura.scale = Vector2(1.15, 1.15) * body_scale
		_charge_aura.modulate = Color(_telegraph_color.r, _telegraph_color.g, _telegraph_color.b, 0.0)
		_charge_aura.visible = false
		add_child(_charge_aura)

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
	for key in ["cast_anims", "attack_anims"]:
		if cfg.has(key):
			anims.append_array(cfg[key])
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


func set_in_view(v: bool) -> void:
	if _in_view == v:
		return
	_in_view = v
	visible = v
	if sprite != null:
		sprite.speed_scale = 1.0 if v else 0.0


func take_damage(amount: float, is_crit: bool = false, show_number: bool = true) -> void:
	if not alive:
		return
	# 护甲：每次受击固定减伤，但至少吃下原始伤害的 25%，避免高甲怪对低伤高频兵器完全免疫。
	var final_amount: float = amount
	if armor > 0.0:
		final_amount = maxf(amount * 0.25, amount - armor)
	hp -= final_amount
	_hit_flash = 0.08
	# 受击动画：Boss 在非施法/非冲锋状态被击中时短促后仰一下，有冷却避免连击卡住动作。
	if hp > 0.0 and is_boss and _hit_anim_cd <= 0.0 and not _casting and _dash_timer <= 0.0:
		_hit_anim_cd = 0.7
		_hit_anim_timer = 0.2
		_play("hit", true)
	if show_number and game != null and game.has_method("on_enemy_damaged"):
		game.on_enemy_damaged(self, final_amount, is_crit)
	if hp <= 0.0:
		alive = false
		_cancel_boss_move()
		if game != null and game.has_method("on_enemy_killed"):
			game.on_enemy_killed(self)


func _exit_tree() -> void:
	_cancel_boss_move()


## 击杀后的收尾视觉：Boss 先播放力竭倒地动画再释放，其余敌人立即回收。
func play_death() -> void:
	if is_boss and sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation("death"):
		_dying = true
		_death_timer = 0.64
		_hit_flash = 0.0
		_hit_anim_timer = 0.0
		if _charge_aura != null:
			_charge_aura.visible = false
		_set_sprite_mod(_base_modulate)
		_play("death", true)
	else:
		queue_free()


## 取消蓄力中的招式与它的预警（Boss 死亡/离场时）：不再结算，避免“Boss 死了还挨打”。
func _cancel_boss_move() -> void:
	if _move_telegraph != null and is_instance_valid(_move_telegraph):
		_move_telegraph.cancel()
	_move_telegraph = null
	for t in _move_strikes:
		if t != null and is_instance_valid(t):
			t.cancel()
	_move_strikes.clear()
	_casting = false
	_current_move = {}
	_dash_move = {}
	_dash_timer = 0.0
	_cast_timer = 0.0
	if _charge_aura != null:
		_charge_aura.visible = false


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
	if _dying:
		_death_timer -= delta
		if _death_timer <= 0.0:
			queue_free()
		return
	if not alive or game == null or game.state != game.State.RUNNING:
		return
	if _hit_anim_cd > 0.0:
		_hit_anim_cd -= delta
	var player = game.player
	if player == null or not player.alive:
		return
	if _hit_flash > 0.0:
		_hit_flash -= delta
	var frozen: bool = game.has_method("is_enemy_frozen") and game.is_enemy_frozen(self)
	# 屏幕外的敌人跳过受击闪色/光环/朝向/动画等纯视觉计算，只保留移动与伤害逻辑。
	if _in_view:
		if _hit_flash > 0.0:
			_set_sprite_mod(Color(1.85, 1.55, 1.45, 1.0))
		elif frozen:
			_set_sprite_mod(Color(_base_modulate.r * 0.55, _base_modulate.g * 0.82, minf(1.6, _base_modulate.b * 1.25 + 0.25), 1.0))
		else:
			_set_sprite_mod(_base_modulate)
		if not frozen:
			if _elite_aura != null:
				_elite_aura.modulate.a = 0.48 + 0.16 * sin(Time.get_ticks_msec() * 0.006 + float(get_instance_id() % 100))
			_update_charge_aura()
	if frozen:
		return
	_contact_cd = maxf(0.0, _contact_cd - delta)

	var to_player: Vector2 = player.global_position - global_position
	var dist: float = to_player.length()
	var dir: Vector2 = to_player / dist if dist > 0.001 else Vector2.RIGHT
	if _in_view and absf(dir.x) > 0.05:
		var want_flip: int = 1 if dir.x < 0.0 else 0
		if want_flip != _sprite_flip:
			_sprite_flip = want_flip
			sprite.flip_h = want_flip == 1

	if is_boss:
		_process_boss(delta, dir, dist)
	elif bool(cfg.get("ranged", false)):
		_process_caster(delta, dir, dist)
	else:
		_move_with_collision(dir * speed * delta)
		if _in_view:
			_play(_move_anim, false)

	# contact damage（Boss 冲锋期间由冲锋本身结算，不叠加贴身碰撞）
	if is_boss and _dash_timer > 0.0:
		return
	var touch: float = global_position.distance_to(player.global_position)
	if player.alive and _contact_cd <= 0.0 and touch <= radius + 15.0:
		_contact_cd = contact_cd
		player.take_damage(damage, "contact:" + kind)


func _process_caster(delta: float, dir: Vector2, dist: float) -> void:
	var attack_range: float = float(cfg["attack_range"])
	var keep_distance: float = float(cfg["keep_distance"])
	_cast_cd -= delta
	if dist > attack_range:
		_move_with_collision(dir * speed * delta)
		_play(_move_anim, false)
	elif dist < keep_distance:
		_move_with_collision(-dir * (speed * 0.75) * delta)
		_play(_move_anim, false)
	else:
		_play("idle", false)
	if _cast_cd <= 0.0 and dist <= attack_range + 30.0:
		_cast_cd = float(cfg["cast_cd"])
		var aim: Vector2 = (game.player.global_position + Vector2(0, -12) - center()).normalized()
		var params: Dictionary = {"damage": ranged_damage, "speed": float(cfg["projectile_speed"])}
		if float(cfg.get("slow_mult", 0.0)) > 0.0:
			params["slow_mult"] = float(cfg["slow_mult"])
			params["slow_time"] = float(cfg.get("slow_time", 2.0))
		if cfg.has("projectile_tint"):
			params["tint"] = cfg["projectile_tint"]
		game.spawn_enemy_projectile(
			global_position + Vector2(0, -16) + aim * 14.0,
			aim,
			params
		)


# ============================================================ Boss AI
func _update_charge_aura() -> void:
	if _charge_aura == null:
		return
	if not alive or _dying or not _casting:
		_charge_aura.visible = false
		return
	var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.014)
	var c: Color = _telegraph_color
	var alpha: float = (0.42 if _enraged else 0.32) + 0.22 * pulse
	_charge_aura.visible = true
	_charge_aura.modulate = Color(c.r, c.g, c.b, alpha)
	_charge_aura.scale = Vector2.ONE * body_scale * (1.12 + 0.12 * pulse)


func _spawn_dash_ghost() -> void:
	if game == null or sprite == null or sprite.sprite_frames == null or not game.has_method("spawn_boss_afterimage"):
		return
	if not sprite.sprite_frames.has_animation(sprite.animation):
		return
	var tex: Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if tex == null:
		return
	game.spawn_boss_afterimage(tex, global_position, sprite.offset, sprite.scale, sprite.flip_h, _telegraph_color)


func _process_boss(delta: float, dir: Vector2, dist: float) -> void:
	# 1) 冲锋中：沿锁定的方向高速位移，途中只结算一次冲锋伤害。
	if _dash_timer > 0.0:
		_dash_timer -= delta
		_move_with_collision(_dash_dir * _dash_speed_px * delta)
		_dash_trail -= delta
		if _dash_trail <= 0.0 and game.has_method("spawn_dash_dust"):
			_dash_trail = 0.045
			game.spawn_dash_dust(global_position)
		_dash_ghost_cd -= delta
		if _dash_ghost_cd <= 0.0:
			_dash_ghost_cd = 0.07
			_spawn_dash_ghost()
		if (not _dash_hit and game.player != null and game.player.alive
				and global_position.distance_to(game.player.global_position) <= radius + 20.0):
			_dash_hit = true
			_contact_cd = contact_cd
			game.player.take_damage(damage * float(_dash_move.get("damage_mult", 1.1)), "dash:%s:%s" % [kind, str(_dash_move.get("id", ""))])
		if _dash_timer <= 0.0:
			_play("idle", false)
			if bool(_dash_move.get("after_nova", false)):
				var anr: float = float(_dash_move.get("after_radius", 130.0))
				var and_: float = float(_dash_move.get("after_delay", 0.6))
				if game.has_method("spawn_boss_aoe"):
					game.spawn_boss_aoe(global_position, anr, and_,
						damage * float(_dash_move.get("after_damage_mult", 0.9)), WARN_COLOR)
			_dash_move = {}
		return

	# 2) 蓄力中：停在原地读完前摇，期间地面预警逐渐涨满。
	if _casting:
		_cast_timer -= delta
		if _cast_timer <= 0.0:
			_casting = false
			_move_telegraph = null
			if game.has_method("play_cast_sfx"):
				game.play_cast_sfx()
			var mv: Dictionary = _current_move
			var mdir: Vector2 = _move_dir
			var mtarget: Vector2 = _move_target
			_current_move = {}
			_execute_boss_move(mv, mdir, mtarget)
			_move_cd = float(mv.get("cd", 1.4)) * (0.72 if _enraged else 1.0)
			_last_move_id = str(mv.get("id", ""))
		return

	# 3) 收招 / 走位：向前压进，近战型贴身后停下，术士型保持距离风筝。
	_move_cd -= delta
	if _hit_anim_timer > 0.0:
		_hit_anim_timer -= delta
	else:
		_play(cfg.get("move_anim", "walk"), false)
	var preferred: float = float(cfg.get("preferred", 96.0))
	if dist > preferred:
		_move_with_collision(dir * speed * delta)
	elif bool(cfg.get("kite", false)) and dist < preferred * 0.72:
		_move_with_collision(-dir * speed * float(cfg.get("retreat_mult", 0.85)) * delta)
	if not _summoned and hp <= max_hp * 0.5:
		_summoned = true
		if game.has_method("summon_boss_adds"):
			game.summon_boss_adds(global_position, is_final_boss)
	# 血月收命阶段（FINAL_BOSS_TIME=1620s 起）终局 Boss 狂暴；若拖到 1800s 仍未击杀则直接落败。
	if is_final_boss and not _enraged and game.elapsed >= GameData.FINAL_BOSS_TIME:
		_enraged = true
		speed *= 1.25
		damage *= 1.25
		_projectile_damage *= 1.25
		_move_cd = minf(_move_cd, 0.35)
		if game.has_method("announce_boss_enrage"):
			game.announce_boss_enrage()
	if _move_cd <= 0.0:
		var pick: Dictionary = _pick_boss_move(dist)
		if pick.is_empty():
			_move_cd = 0.2
		else:
			_begin_boss_move(pick, dir)


## 按距离/阶段/权重挑选下一招；同一招不能连续放两次（权重 ×0.25），避免复读。
func _pick_boss_move(dist: float) -> Dictionary:
	var moves: Array = cfg.get("moves", [])
	if moves.is_empty():
		return {}
	var options: Array = []
	var total: float = 0.0
	for m in moves:
		if dist < float(m.get("min_range", 0.0)) or dist > float(m.get("max_range", 460.0)):
			continue
		if bool(m.get("enrage_only", false)) and not _enraged:
			continue
		if bool(m.get("execution_only", false)) and hp > max_hp * 0.5:
			continue
		var w: float = float(m.get("weight", 1.0))
		if str(m.get("id", "")) == _last_move_id:
			w *= 0.25
		if w <= 0.0:
			continue
		options.append([m, w])
		total += w
	if options.is_empty():
		# 被贴脸/刚跑远时：放宽距离窗口兜底，保证不会空等罚站。
		var extra: Array = []
		for m in moves:
			if bool(m.get("execution_only", false)) and hp > max_hp * 0.5:
				continue
			if dist >= float(m.get("min_range", 0.0)) - 40.0 and dist <= float(m.get("max_range", 460.0)) + 140.0:
				extra.append(m)
		if extra.is_empty():
			return {}
		return extra[game.rng.randi_range(0, extra.size() - 1)]
	var roll: float = game.rng.randf_range(0.0, total)
	var acc: float = 0.0
	for item in options:
		acc += float(item[1])
		if roll <= acc:
			return item[0]
	return options[options.size() - 1][0]


func _begin_boss_move(move: Dictionary, dir: Vector2) -> void:
	_current_move = move
	_move_dir = dir
	_move_target = game.player.global_position
	_move_telegraph = null
	_move_strikes.clear()
	var wt: float = maxf(0.05, float(move.get("windup", 0.7)))
	if _enraged:
		wt *= 0.86
	_casting = true
	_cast_timer = wt
	_play(str(move.get("anim", "cast")), true)
	# ---- 地面预警：红色/橙色高亮区域与之后的伤害判定使用同一组几何参数 ----
	var mv_type: String = str(move.get("type", "circle"))
	match mv_type:
		"dash":
			var line_len: float = float(move.get("length", 300.0))
			_move_telegraph = game.spawn_telegraph({
				"shape": "line", "center": global_position, "direction": _move_dir,
				"length": line_len, "width": float(move.get("width", 78.0)),
				"duration": wt, "color": WARN_COLOR,
			})
		"cone":
			_move_telegraph = game.spawn_telegraph({
				"shape": "cone", "center": global_position, "direction": _move_dir,
				"half_angle": deg_to_rad(float(move.get("half_angle", 55.0))),
				"length": float(move.get("length", 160.0)),
				"duration": wt, "color": WARN_COLOR,
			})
		"circle":
			_move_telegraph = game.spawn_telegraph({
				"shape": "circle", "center": _move_target,
				"radius": float(move.get("radius", 90.0)),
				"duration": wt, "color": WARN_COLOR,
			})
		"self_aoe":
			_move_telegraph = game.spawn_telegraph({
				"shape": "circle", "center": global_position,
				"radius": float(move.get("radius", 150.0)),
				"duration": wt, "color": WARN_COLOR,
			})
		"zones":
			# 连锁地裂：每一段都以目标点（施法瞬间锁定的玩家位置）为基准偏移，
			# 预警时长 = 前摇 + 该段延迟，先亮最早的圈，后几段稍晚亮起。
			for z in move.get("zones", []):
				if not (z is Dictionary):
					continue
				var zo: Dictionary = z
				var origin_off: Vector2 = zo.get("offset", Vector2.ZERO)
				var zone_center: Vector2 = _move_target + origin_off
				var zone_delay: float = float(zo.get("delay", 0.6))
				var t: Telegraph = game.spawn_boss_aoe(
					zone_center, float(zo.get("radius", 80.0)), wt + zone_delay,
					damage * float(zo.get("damage_mult", move.get("damage_mult", 1.0))), WARN_COLOR,
					"zone:%s:%s" % [kind, str(move.get("id", ""))])
				if t != null:
					_move_strikes.append(t)
		"ring_shot":
			_move_telegraph = game.spawn_telegraph({
				"shape": "circle", "center": global_position,
				"radius": float(move.get("warn_radius", 58.0)),
				"duration": wt, "color": WARN_COLOR,
			})
		_:
			# fan 等弹幕：蓄力圈提示 Boss 即将出手，弹幕本身可见、可走位穿过弹隙。
			_move_telegraph = game.spawn_telegraph({
				"shape": "circle", "center": global_position,
				"radius": float(move.get("warn_radius", 54.0)),
				"duration": wt, "color": WARN_COLOR,
			})


func _execute_boss_move(move: Dictionary, dir: Vector2, target: Vector2) -> void:
	if _charge_aura != null:
		_charge_aura.visible = false
	var mv_type: String = str(move.get("type", "circle"))
	var mult: float = float(move.get("damage_mult", 1.0))
	var origin: Vector2 = global_position
	match mv_type:
		"dash":
			_play("dash", true)
			_dash_move = move
			_dash_dir = dir
			_dash_timer = float(move.get("dash_time", 0.42))
			_dash_speed_px = float(move.get("length", 300.0)) / maxf(float(move.get("dash_time", 0.42)), 0.05)
			_dash_trail = 0.0
			_dash_ghost_cd = 0.0
			_dash_hit = false
		"cone":
			_play("slash", true)
			var half: float = deg_to_rad(float(move.get("half_angle", 55.0)))
			var reach: float = float(move.get("length", 160.0))
			_shake_boss(0.18)
			_spark(origin + dir * reach * 0.55, 34.0)
			if _player_in_cone(origin, dir, half, reach):
				game.player.take_damage(damage * mult, "cone:%s:%s" % [kind, str(move.get("id", mv_type))])
		"circle":
			_play("cast", true)
			game.resolve_boss_aoe(target, float(move.get("radius", 90.0)), damage * mult, WARN_COLOR, "circle:%s:%s" % [kind, str(move.get("id", mv_type))])
		"self_aoe":
			_play("spin", true)
			game.resolve_boss_aoe(origin, float(move.get("radius", 150.0)), damage * mult, WARN_COLOR, "self:%s:%s" % [kind, str(move.get("id", mv_type))])
		"zones":
			_play("slam", true)
			# 每段地裂的预警与结算已由 spawn_boss_aoe 接管（见 _begin_boss_move）。
		"ring_shot":
			_play("cast", true)
			var count: int = int(move.get("count", 8))
			var spd: float = float(move.get("speed", 185.0))
			var offset: float = float(game.elapsed) * 0.35
			for i in range(count):
				var bolt_dir: Vector2 = Vector2.RIGHT.rotated(TAU * float(i) / float(count) + offset)
				_spawn_boss_bolt(origin + Vector2(0, -12.0), bolt_dir, spd, mult)
			_spark(origin, 30.0)
		_:
			# fan
			_play("cast", true)
			_fire_boss_volley(origin + Vector2(0, -12.0), dir, int(move.get("count", 5)),
				float(move.get("spread", 54.0)), float(move.get("speed", 176.0)), mult)
	if mv_type != "zones":
		_move_telegraph = null


func _player_in_cone(origin: Vector2, dir: Vector2, half: float, reach: float) -> bool:
	if game.player == null or not game.player.alive:
		return false
	var v: Vector2 = game.player.global_position - origin
	var d: float = v.length()
	if d > reach + 4.0:
		return false
	if d < 0.001:
		return true
	return absf(dir.angle_to(v)) <= half + 0.02


func _shake_boss(amount: float) -> void:
	if game != null and game.has_method("shake_boss"):
		game.shake_boss(amount)


func _spark(pos: Vector2, r: float) -> void:
	if game != null and game.has_method("spawn_fx"):
		game.spawn_fx("burst", pos, {"color": _telegraph_color, "radius": r, "duration": 0.32, "count": 8})


func _fire_boss_volley(origin: Vector2, base_dir: Vector2, count: int, spread_deg: float, bolt_speed: float, mult: float = 1.0) -> void:
	for i in range(count):
		var t: float = 0.0 if count <= 1 else float(i) / float(count - 1) - 0.5
		var bolt_dir: Vector2 = base_dir.rotated(deg_to_rad(t * spread_deg))
		_spawn_boss_bolt(origin, bolt_dir, bolt_speed, mult)


func _spawn_boss_bolt(origin: Vector2, bolt_dir: Vector2, bolt_speed: float, mult: float = 1.0) -> void:
	var dmg: float = _projectile_damage * mult
	game.spawn_enemy_projectile(origin, bolt_dir, {"damage": dmg, "speed": bolt_speed, "tint": _telegraph_color, "scale": 1.15})


func _play(anim: String, restart: bool) -> void:
	if not _in_view or sprite == null or not sprite.sprite_frames.has_animation(anim):
		return
	if restart or sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)


## 仅当颜色真的变化时才写 sprite.modulate，避免每帧对 180+ 个 AnimatedSprite2D 重复 set。
func _set_sprite_mod(c: Color) -> void:
	if c != _sprite_mod:
		_sprite_mod = c
		sprite.modulate = c
