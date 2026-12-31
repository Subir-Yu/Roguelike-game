extends Node
## 孤刃长夜 · 音频总控（Autoload: AudioDirector）
##
## 职责：
##   1. 音效池：每个音效固定 4 条通道，同一个音效 50ms 冷却；全部触发时若通道已满，
##      抢占最早开始的那一条，绝不超过 4 条同时发声。
##   2. 每次播放：±10% 随机变速，另加 ±25 音分微调音高（两者相乘后作为 pitch_scale）。
##      随机数由 AudioDirector 自己的 RNG 产生，不消耗游戏战斗的 rng / 模拟器随机序列。
##   3. 多层配乐：六条等长循环音轨在启动时同时起播、永不重启，只平滑改变各轨音量。
##      主菜单 / 结算：仅氛围底（pad/pluck/bass）；一局中 Boss 出现前（探索、打杂兵）
##      六轨全部静音，只留音效；Boss 现身才淡入完整激昂编配（氛围底 + combat_drums
##      + boss_drums + boss_lead），Boss 伏诛后重新归于无配乐。
##   4. 压低配乐：大招、对话等通过 duck_for(reason, seconds) 请求压低，MusicDuck 总线
##      精确降到 -6dB；多个请求叠加时取并集，全部结束后平滑恢复 0dB。
##   5. 所有音效与配乐都在运行时由 audio_sfx_library.gd / audio_music_library.gd 合成，
##      项目里没有任何预录音频文件。

const Synth = preload("res://scripts/audio/audio_synth.gd")
const SfxLib = preload("res://scripts/audio/audio_sfx_library.gd")
const MusicLib = preload("res://scripts/audio/audio_music_library.gd")

## 音效池参数（与 audio_sfx_library.gd 顶部常量保持一致）。
const SFX_MAX_CHANNELS: int = 4
const SFX_COOLDOWN_USEC: int = 50_000
const SPEED_VARIATION: float = 0.10
const FINE_PITCH_CENTS: float = 25.0

## 配乐压低量：精确 -6dB。
const DUCK_DB: float = -6.0
const DUCK_FADE_SECONDS: float = 0.16

const MUSIC_BUS: StringName = &"Music"
const MUSIC_DUCK_BUS: StringName = &"MusicDuck"
const SFX_BUS: StringName = &"SFX"

const BASE_LAYERS: Array = ["pad", "pluck", "bass"]
const COMBAT_LAYERS: Array = ["combat_drums"]
const BOSS_LAYERS: Array = ["boss_drums", "boss_lead"]

## 各音轨在混音中的基础电平（dB，layers 都已各自归一化到 MUSIC_PEAK）。
const LAYER_BASE_DB: Dictionary = {
	"pad": -10.5,
	"pluck": -5.0,
	"bass": -13.5,
	"combat_drums": -2.8,
	"boss_drums": -3.6,
	"boss_lead": -10.2,
}
const LAYER_FADE_SECONDS: Dictionary = {
	"pad": 1.0,
	"pluck": 1.0,
	"bass": 1.0,
	"combat_drums": 1.6,
	"boss_drums": 1.4,
	"boss_lead": 1.4,
}
const SILENT_DB: float = -80.0

var _rng := RandomNumberGenerator.new()
var _pools: Dictionary = {}          # sfx_id -> {players: Array, usec: int, cursor: int, stream: AudioStreamWAV}
var _streams: Dictionary = {}        # sfx_id -> AudioStreamWAV
var _last_pitch: Dictionary = {}     # sfx_id -> 最近一次 pitch_scale（测试/调试用）
var _play_counts: Dictionary = {}
var _cooldown_drops: Dictionary = {}
var _steal_counts: Dictionary = {}
var _footstep_toggle: bool = false

var _music_players: Dictionary = {}  # layer -> AudioStreamPlayer
var _music_gain: Dictionary = {}     # layer -> 当前线性增益 0..1
var _music_started: bool = false
var _music_build_started: bool = false
var _music_build_t0: int = 0
var _music_build_threads: Dictionary = {}   # layer -> Thread（六轨并行烘焙）
var _music_built_streams: Dictionary = {}   # layer -> AudioStreamWAV
var _music_context: String = "menu"  # "menu" | "run"
var _combat_active: bool = false
var _boss_active: bool = false
var _boss_enraged: bool = false
var _music_build_msec: int = 0
var _warm_thread: Thread = null
var _sfx_warm_ready: bool = false

var _duck_timers: Dictionary = {}    # reason -> 剩余秒数
var _duck_db_current: float = 0.0

signal sfx_played(sfx_id: String)
signal music_started()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_ensure_buses()
	_duck_db_current = 0.0
	_apply_duck_db(true)
	# 音效池：Menu 场景一加载就提前合成所有音效，避免第一次出手才卡一下。
	# 用线程在后台烘好流，主线程只负责把流装进播放器；如线程不可用则同步退化。
	call_deferred("_warm_sfx_pools")


func _exit_tree() -> void:
	if _warm_thread != null and _warm_thread.is_started():
		_warm_thread.wait_to_finish()
	_warm_thread = null
	for layer in _music_build_threads.keys():
		var th: Thread = _music_build_threads[layer]
		if th != null and th.is_started():
			th.wait_to_finish()
	_music_build_threads.clear()


# ===================================================================== 总线
func _ensure_buses() -> void:
	# 正常项目由 default_bus_layout.tres 提供 Master / Music / SFX / MusicDuck。
	# 这里再做一次兜底：若布局被替换，也能在运行时补齐并正确路由。
	if AudioServer.get_bus_index(MUSIC_BUS) < 0:
		AudioServer.add_bus()
		var mi := AudioServer.bus_count - 1
		AudioServer.set_bus_name(mi, MUSIC_BUS)
		AudioServer.set_bus_send(mi, "Master")
	if AudioServer.get_bus_index(MUSIC_DUCK_BUS) < 0:
		AudioServer.add_bus()
		var di := AudioServer.bus_count - 1
		AudioServer.set_bus_name(di, MUSIC_DUCK_BUS)
		AudioServer.set_bus_send(di, MUSIC_BUS)
	else:
		AudioServer.set_bus_send(AudioServer.get_bus_index(MUSIC_DUCK_BUS), MUSIC_BUS)
	if AudioServer.get_bus_index(SFX_BUS) < 0:
		AudioServer.add_bus()
		var si := AudioServer.bus_count - 1
		AudioServer.set_bus_name(si, SFX_BUS)
		AudioServer.set_bus_send(si, "Master")
	# Music 总线末端挂一只硬限幅器，避免六轨叠加时削波。
	var music_idx := AudioServer.get_bus_index(MUSIC_BUS)
	if music_idx >= 0 and AudioServer.get_bus_effect_count(music_idx) == 0:
		if ClassDB.class_exists("AudioEffectHardLimiter"):
			var limiter: AudioEffect = ClassDB.instantiate("AudioEffectHardLimiter")
			AudioServer.add_bus_effect(music_idx, limiter)
		elif ClassDB.class_exists("AudioEffectLimiter"):
			var limiter2: AudioEffect = ClassDB.instantiate("AudioEffectLimiter")
			AudioServer.add_bus_effect(music_idx, limiter2)


func get_music_duck_bus_db() -> float:
	var idx := AudioServer.get_bus_index(MUSIC_DUCK_BUS)
	if idx < 0:
		return _duck_db_current
	return AudioServer.get_bus_volume_db(idx)


func get_music_duck_target_db() -> float:
	return DUCK_DB if not _duck_timers.is_empty() else 0.0


func is_music_ducked() -> bool:
	return not _duck_timers.is_empty()


# ===================================================================== 音效
func _warm_sfx_pools() -> void:
	# 若后台线程可用，把“合成 + 构造 WAV”全部放到线程里完成，主线程只做轻量装载。
	if not _streams.is_empty():
		return
	if OS.has_feature("threads"):
		_warm_thread = Thread.new()
		var err := _warm_thread.start(_build_all_sfx_streams_thread)
		if err == OK:
			return
		_warm_thread = null
	_build_all_sfx_streams_thread()


func _build_all_sfx_streams_thread() -> void:
	var built := {}
	for id in SfxLib.SFX.keys():
		var stream: AudioStreamWAV = SfxLib.build(id)
		if stream != null:
			built[id] = stream
	# 转到主线程：仅做字典赋值与池创建，不碰场景树以外的东西。
	call_deferred("_adopt_warmed_streams", built)


func _adopt_warmed_streams(built: Dictionary) -> void:
	if not is_inside_tree():
		return
	for id in built.keys():
		if not _streams.has(id):
			_streams[id] = built[id]
	_sfx_warm_ready = true


func _get_stream(sfx_id: String) -> AudioStreamWAV:
	if _streams.has(sfx_id):
		return _streams[sfx_id]
	if not SfxLib.SFX.has(sfx_id):
		return null
	# 后台烘焙还没好时被调用：同步补合成这一个，不阻塞其余。
	var stream: AudioStreamWAV = SfxLib.build(sfx_id)
	if stream != null:
		_streams[sfx_id] = stream
	return stream


func _get_pool(sfx_id: String) -> Dictionary:
	if _pools.has(sfx_id):
		return _pools[sfx_id]
	var stream := _get_stream(sfx_id)
	if stream == null:
		return {}
	var pool := {
		"players": [],
		"usec": -1_000_000,
		"cursor": 0,
		"stream": stream,
	}
	for i in SFX_MAX_CHANNELS:
		var p := AudioStreamPlayer.new()
		p.name = "Sfx_%s_%d" % [sfx_id, i]
		p.stream = stream
		p.bus = SFX_BUS
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(p)
		pool["players"].append(p)
	_pools[sfx_id] = pool
	_play_counts[sfx_id] = 0
	_cooldown_drops[sfx_id] = 0
	_steal_counts[sfx_id] = 0
	return pool


## 当前音效的可用通道数（固定 4）。
func get_sfx_channel_count(sfx_id: String) -> int:
	if not SfxLib.SFX.has(sfx_id):
		return 0
	return SFX_MAX_CHANNELS


## 当前正在发声的通道数。
func get_sfx_active_voices(sfx_id: String) -> int:
	if not _pools.has(sfx_id):
		return 0
	var active := 0
	for p in _pools[sfx_id]["players"]:
		if p.playing:
			active += 1
	return active


func get_sfx_stats(sfx_id: String) -> Dictionary:
	if not _pools.has(sfx_id):
		return {"plays": 0, "cooldown_drops": 0, "steals": 0, "active": 0, "last_pitch": 0.0}
	return {
		"plays": _play_counts.get(sfx_id, 0),
		"cooldown_drops": _cooldown_drops.get(sfx_id, 0),
		"steals": _steal_counts.get(sfx_id, 0),
		"active": get_sfx_active_voices(sfx_id),
		"last_pitch": _last_pitch.get(sfx_id, 0.0),
	}


## 每次播放的变速/音高倍率：速度 ±10%，另叠 ±25 音分微调。
func _roll_pitch_scale() -> float:
	var speed := 1.0 + _rng.randf_range(-SPEED_VARIATION, SPEED_VARIATION)
	var cents := _rng.randf_range(-FINE_PITCH_CENTS, FINE_PITCH_CENTS)
	return speed * pow(2.0, cents / 1200.0)


## 播放一个音效。返回 false 表示被 50ms 冷却拦下（或未知 id）。
func play_sfx(sfx_id: String, volume_offset_db: float = 0.0, pitch_offset_semitones: float = 0.0) -> bool:
	if not SfxLib.SFX.has(sfx_id):
		push_warning("AudioDirector: unknown sfx '%s'" % sfx_id)
		return false
	var pool := _get_pool(sfx_id)
	if pool.is_empty():
		return false
	var now_usec := Time.get_ticks_usec()
	if now_usec - int(pool["usec"]) < SFX_COOLDOWN_USEC:
		_cooldown_drops[sfx_id] = int(_cooldown_drops.get(sfx_id, 0)) + 1
		return false
	var players: Array = pool["players"]
	# 优先找空闲通道；全忙则抢占游标指向的最早那一条（上限恒为 4）。
	var chosen: AudioStreamPlayer = null
	for p in players:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = players[int(pool["cursor"]) % SFX_MAX_CHANNELS]
		pool["cursor"] = (int(pool["cursor"]) + 1) % SFX_MAX_CHANNELS
		_steal_counts[sfx_id] = int(_steal_counts.get(sfx_id, 0)) + 1
		chosen.stop()
	var cfg: Dictionary = SfxLib.SFX[sfx_id]
	var pitch := _roll_pitch_scale() * pow(2.0, pitch_offset_semitones / 12.0)
	chosen.pitch_scale = pitch
	chosen.volume_db = float(cfg.get("volume_db", -10.0)) + volume_offset_db
	chosen.stream = pool["stream"]
	chosen.play()
	pool["usec"] = now_usec
	_last_pitch[sfx_id] = pitch
	_play_counts[sfx_id] = int(_play_counts.get(sfx_id, 0)) + 1
	sfx_played.emit(sfx_id)
	return true


## 四件兵器 → 四个互不相同的音效。
func play_weapon_sfx(weapon_id: String) -> bool:
	if not SfxLib.WEAPON_SFX.has(weapon_id):
		return false
	return play_sfx(str(SfxLib.WEAPON_SFX[weapon_id]))


## 交替播放两枚足音采样（甲/乙）；受同一个音效各自的 4 通道 / 50ms 冷却池约束。
func play_footstep() -> bool:
	_footstep_toggle = not _footstep_toggle
	var id: String = SfxLib.FOOTSTEP_SFX[1 if _footstep_toggle else 0]
	return play_sfx(id)


# ===================================================================== 配乐
func _ensure_music_built() -> void:
	if _music_started or _music_build_started:
		return
	# 六条 38.4 秒音轨的纯 GDScript 合成合计约 6 秒；放到六条线程并行烘焙，
	# 主线程立即返回，菜单/战场先显示，_tick_music_build 在后台完成后再统一起播。
	_music_build_started = true
	_music_build_t0 = Time.get_ticks_msec()
	for layer in MusicLib.LAYER_ORDER:
		if not OS.has_feature("threads"):
			_music_built_streams[layer] = MusicLib.build(str(layer))
			continue
		var th := Thread.new()
		var err := th.start(_build_music_layer_thread.bind(str(layer)))
		if err == OK:
			_music_build_threads[layer] = th
		else:
			_music_built_streams[layer] = MusicLib.build(str(layer))
	_tick_music_build()


func _build_music_layer_thread(layer: String) -> AudioStreamWAV:
	return MusicLib.build(layer)


func _tick_music_build() -> void:
	# 注意：不能把 `_music_build_threads.is_empty()` 当作早退条件——无线程的 Web 版
	# （export_presets.cfg 里 variant/thread_support=false）永远不建线程，全靠同步烘焙
	# 后由本函数收尾起播；早退会让 Web 端整局都没有配乐。
	if _music_started or not _music_build_started:
		return
	for layer in _music_build_threads.keys():
		var th: Thread = _music_build_threads[layer]
		if th.is_alive():
			continue
		var result = th.wait_to_finish()
		_music_build_threads.erase(layer)
		if result is AudioStreamWAV:
			_music_built_streams[layer] = result
		else:
			_music_built_streams[layer] = MusicLib.build(str(layer))
	if _music_build_threads.is_empty():
		for layer in MusicLib.LAYER_ORDER:
			if not _music_built_streams.has(layer):
				_music_built_streams[layer] = MusicLib.build(str(layer))
		_start_music_from_built()


func _start_music_from_built() -> void:
	if _music_started:
		return
	for layer in MusicLib.LAYER_ORDER:
		var player := AudioStreamPlayer.new()
		player.name = "MusicLayer_" + str(layer)
		var stream: AudioStreamWAV = _music_built_streams[layer]
		player.stream = stream
		player.bus = MUSIC_DUCK_BUS
		player.volume_db = SILENT_DB
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		_music_players[layer] = player
		_music_gain[layer] = 0.0
	_music_build_msec = Time.get_ticks_msec() - _music_build_t0
	# 六轨同一帧内全部起播，此后永不 stop / seek / 重启；切换段落只改音量。
	for layer in MusicLib.LAYER_ORDER:
		_music_players[layer].play()
	_music_started = true
	_music_built_streams.clear()
	music_started.emit()


## 主菜单（以及结算界面）调用：保留氛围底，收起战斗/Boss 音轨。
func start_menu_music() -> void:
	_music_context = "menu"
	_combat_active = false
	_boss_active = false
	_boss_enraged = false
	_ensure_music_built()


## 新一局开始调用。Boss 出现前没有任何配乐（只留音效）；仅保留播放器与菜单氛围淡出，
## 不重启音轨，Boss 出现时才能从同一时间轴无缝淡入。
func begin_run() -> void:
	_music_context = "run"
	_combat_active = false
	_boss_active = false
	_boss_enraged = false
	_ensure_music_built()


## 遇敌状态：记录是否有活着的杂兵；Boss 出现前 run 上下文不播放任何配乐，
## 因此该状态只用于调试与后续扩展，不再让战鼓层发声。
func set_combat_active(active: bool) -> void:
	_combat_active = active


## Boss 现身/伏诛：现身时叠入 double-time 鼓阵与激昂主奏。
func set_boss_active(active: bool) -> void:
	_boss_active = active
	if not active:
		_boss_enraged = false


## Boss 狂暴（终局进入最后半血/天明阶段）时再推一档 Boss 声部。
func set_boss_enraged(enraged: bool) -> void:
	_boss_enraged = enraged and _boss_active


## 一局结束（胜利/陨落）：回到结算氛围，并清掉残留的压低请求。
func end_run() -> void:
	_music_context = "menu"
	_combat_active = false
	_boss_active = false
	_boss_enraged = false
	_duck_timers.clear()


func is_music_started() -> bool:
	return _music_started


func get_music_layer_gain(layer: String) -> float:
	return float(_music_gain.get(layer, 0.0))


func get_music_layer_db(layer: String) -> float:
	if not _music_players.has(layer):
		return SILENT_DB
	return float(_music_players[layer].volume_db)


func get_music_context() -> String:
	return _music_context


func _layer_target_gain(layer: String) -> float:
	if _music_context != "run":
		# 菜单/结算：仅氛围三轨。
		return 1.0 if layer in BASE_LAYERS else 0.0
	if not _boss_active:
		# Boss 出现前的探索 / 杂兵战：整首配乐静音，只留 SFX。
		return 0.0
	# Boss 战：鼓更密、主奏昂扬；保留氛围底托住和声，战鼓稍让位给 Boss 鼓阵。
	match layer:
		"combat_drums":
			return 0.55
		"boss_drums":
			return 1.18 if _boss_enraged else 1.0
		"boss_lead":
			return 1.15 if _boss_enraged else 1.0
		_:
			return 0.85 if layer in BASE_LAYERS else 0.0


func _music_layer_db(layer: String, gain: float) -> float:
	if gain <= 0.0005:
		return SILENT_DB
	var base_db: float = float(LAYER_BASE_DB.get(layer, -9.0))
	return base_db + linear_to_db(gain)


func _tick_music(delta: float) -> void:
	if not _music_started:
		return
	for layer in MusicLib.LAYER_ORDER:
		var target := _layer_target_gain(layer)
		var fade_sec: float = float(LAYER_FADE_SECONDS.get(layer, 1.2))
		var gain := move_toward(float(_music_gain[layer]), target, delta / maxf(fade_sec, 0.01))
		if not is_equal_approx(gain, float(_music_gain[layer])):
			_music_gain[layer] = gain
			_music_players[layer].volume_db = _music_layer_db(layer, gain)


# ===================================================================== 压低 6dB
## 请求压低配乐；duration 秒后自动释放。同 reason 取剩余时间较大者，不同 reason 互不提前解除。
## 例：duck_for("ultimate", 1.5) / duck_for("dialogue", 5.0)。
func duck_for(reason: String, duration: float) -> void:
	if duration <= 0.0:
		return
	_duck_timers[reason] = maxf(float(_duck_timers.get(reason, 0.0)), duration)


## 立即释放某个原因的压低（对话被提前关闭、大招动画取消等）。
func release_duck(reason: String) -> void:
	_duck_timers.erase(reason)


func clear_ducks() -> void:
	_duck_timers.clear()


func _tick_duck(delta: float) -> void:
	if not _duck_timers.is_empty():
		for reason in _duck_timers.keys():
			var left := float(_duck_timers[reason]) - delta
			if left <= 0.0:
				_duck_timers.erase(reason)
			else:
				_duck_timers[reason] = left
	var target := DUCK_DB if not _duck_timers.is_empty() else 0.0
	if not is_equal_approx(_duck_db_current, target):
		_duck_db_current = move_toward(_duck_db_current, target, delta / DUCK_FADE_SECONDS * absf(DUCK_DB))
		if is_equal_approx(_duck_db_current, target):
			_duck_db_current = target
	_apply_duck_db(false)


func _apply_duck_db(force: bool) -> void:
	var idx := AudioServer.get_bus_index(MUSIC_DUCK_BUS)
	if idx < 0:
		return
	var now := AudioServer.get_bus_volume_db(idx)
	if force or not is_equal_approx(now, _duck_db_current):
		AudioServer.set_bus_volume_db(idx, _duck_db_current)


func _process(delta: float) -> void:
	_tick_music_build()
	_tick_duck(delta)
	_tick_music(delta)


# ===================================================================== 测试 / 调试
func get_debug_state() -> Dictionary:
	return {
		"duck_db": get_music_duck_bus_db(),
		"duck_target_db": get_music_duck_target_db(),
		"ducked": is_music_ducked(),
		"duck_timers": _duck_timers.duplicate(),
		"music_started": _music_started,
		"music_context": _music_context,
		"combat_active": _combat_active,
		"boss_active": _boss_active,
		"boss_enraged": _boss_enraged,
		"music_build_msec": _music_build_msec,
		"gains": _music_gain.duplicate(),
	}
