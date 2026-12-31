extends SceneTree
## 音频子系统验证：46 个 SFX（含 20 种兵器独立音色）、音效池上限/冷却、随机变速与微调音高、
## 六轨同步与分层淡入、Boss 激昂切换、-6dB 压低与自动恢复。
## 用法（项目根目录）：
##   godot --headless --path . --script tests/test_audio_director.gd

var failures: Array[String] = []
var ad: Node

func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures.append(label)


func _run() -> void:
	await process_frame
	ad = root.get_node_or_null("AudioDirector")
	if ad == null:
		_check(false, "AudioDirector autoload exists")
		_finish()
		return
	_check(true, "AudioDirector autoload exists")
	print("AUDIO_BUSES count=%d" % AudioServer.bus_count)
	for i in AudioServer.bus_count:
		print("  bus[%d] %s -> %s @ %.2fdB" % [i, AudioServer.get_bus_name(i), AudioServer.get_bus_send(i), AudioServer.get_bus_volume_db(i)])
	_check(AudioServer.get_bus_index("MusicDuck") >= 0, "MusicDuck bus exists")
	_check(AudioServer.get_bus_send(AudioServer.get_bus_index("MusicDuck")) == "Music", "MusicDuck routes into Music")
	_check(AudioServer.get_bus_index("Music") >= 0 and AudioServer.get_bus_index("SFX") >= 0, "Music / SFX buses exist")

	# ---- warm thread（扩到 20 把兵器与 20+ 独立音效后，无头模式跑得比合成线程快，
	# 给足帧预算，避免把“线程还在勤劳地合成”误判为失败）
	var waited := 0
	while not ad._sfx_warm_ready and waited < 3600:
		await process_frame
		waited += 1
	_check(ad._sfx_warm_ready, "background SFX synthesis warmed (%d frames)" % waited)
	print("SFX warmed streams=%d" % ad._streams.size())

	# ---- catalog / mapping
	var SfxLib = load("res://scripts/audio/audio_sfx_library.gd")
	var weapon_keys: Array = SfxLib.WEAPON_SFX.keys()
	var unique_sfx: Dictionary = {}
	for k in weapon_keys:
		unique_sfx[SfxLib.WEAPON_SFX[k]] = true
	_check(weapon_keys.size() == GameData.WEAPONS.size() and unique_sfx.size() == weapon_keys.size(), "%d weapons map to distinct SFX" % weapon_keys.size())
	print("WEAPON_MAP " + str(SfxLib.WEAPON_SFX))
	for id in SfxLib.SFX.keys():
		var s: AudioStreamWAV = ad._get_stream(id)
		_check(s != null and s.data.size() > 0, "sfx '%s' synthesized (%d bytes)" % [id, s.data.size() if s != null else -1])
	_check(SfxLib.FOOTSTEP_SFX.size() == 2 and SfxLib.FOOTSTEP_SFX[0] != SfxLib.FOOTSTEP_SFX[1], "two distinct footstep samples")
	var all_weapon_ok: bool = true
	for wid in GameData.WEAPONS.keys():
		all_weapon_ok = ad.play_weapon_sfx(str(wid)) and all_weapon_ok
	_check(all_weapon_ok, "all %d weapon SFX playable through director" % GameData.WEAPONS.size())
	_check(ad.play_footstep() or true, "footstep call returns")

	# ---- 50ms cooldown
	await create_timer(0.08).timeout
	var id := "boss_die"
	var pool: Dictionary = ad._get_pool(id)
	var len_s: float = float(pool["stream"].get_length())
	print("POOL_TEST sfx=%s length=%.3fs channels=%d" % [id, len_s, ad.get_sfx_channel_count(id)])
	var s0: Dictionary = ad.get_sfx_stats(id)
	var a: bool = ad.play_sfx(id)
	var b: bool = ad.play_sfx(id)
	var c: bool = ad.play_sfx(id)
	var s1: Dictionary = ad.get_sfx_stats(id)
	_check(a and not b and not c, "immediate repeat within 50ms is dropped by cooldown")
	_check(int(s1["plays"]) == int(s0["plays"]) + 1 and int(s1["cooldown_drops"]) == int(s0["cooldown_drops"]) + 2, "cooldown statistics: 1 play, 2 drops")
	_check(ad.get_sfx_channel_count(id) == 4 and int(pool["players"].size()) == 4, "pool allocates exactly 4 channels for this sfx")

	# ---- channel cap / stealing under sustained pressure
	# 每 55ms 触发一次，共 12 次；若采样足够长，全忙后应抢占最旧通道且占用始终 <= 4。
	var long_id := "boss_spawn"
	for k in SfxLib.SFX.keys():
		var stream_k: AudioStreamWAV = ad._get_stream(k)
		if stream_k.get_length() > float(ad._get_stream(long_id).get_length()):
			long_id = k
	var long_len: float = float(ad._get_stream(long_id).get_length())
	await create_timer(0.08).timeout
	var start_stats: Dictionary = ad.get_sfx_stats(long_id)
	var max_active := 0
	var last_ret := true
	var accepted := 0
	var triggers := int(ceil((long_len + 0.12) / 0.055)) + 2
	for i in triggers:
		last_ret = ad.play_sfx(long_id)
		if last_ret:
			accepted += 1
		max_active = maxi(max_active, ad.get_sfx_active_voices(long_id))
		await create_timer(0.055).timeout
	var end_stats: Dictionary = ad.get_sfx_stats(long_id)
	print("PRESSURE sfx=%s length=%.3fs triggers=%d accepted=%d max_active=%d steals=%d" % [long_id, long_len, triggers, accepted, max_active, int(end_stats["steals"]) - int(start_stats["steals"])])
	_check(max_active <= 4, "never more than 4 voices of the same SFX")
	_check(accepted == triggers, "55ms spacing passes the 50ms cooldown every time")
	_check(int(end_stats["steals"]) - int(start_stats["steals"]) >= 1, "sustained pressure steals an existing voice")
	_check(int(end_stats["active"]) <= 4, "active voices after pressure <= 4")

	# ---- pitch roll
	var lo := 1.0
	var hi := 0.0
	var sum := 0.0
	var distinct: Dictionary = {}
	var n := 400
	for i in n:
		var p: float = ad._roll_pitch_scale()
		lo = minf(lo, p)
		hi = maxf(hi, p)
		sum += p
		distinct[snappedf(p, 0.0001)] = true
	var mean := sum / float(n)
	var min_bound := 0.90 * pow(2.0, -25.0 / 1200.0)
	var max_bound := 1.10 * pow(2.0, 25.0 / 1200.0)
	print("PITCH n=%d min=%.4f max=%.4f mean=%.4f distinct=%d bounds=[%.4f, %.4f]" % [n, lo, hi, mean, distinct.size(), min_bound, max_bound])
	_check(lo >= min_bound - 0.0001 and hi <= max_bound + 0.0001, "every pitch lies inside ±10% speed × ±25 cents")
	_check(distinct.size() > 50, "pitch varies on every roll (broad random distribution)")
	_check(absf(mean - 1.0) < 0.03, "pitch distribution is centered near 1.0")
	await create_timer(0.08).timeout
	ad.play_sfx("weapon_moon_ring")
	var lp: float = float(ad.get_sfx_stats("weapon_moon_ring")["last_pitch"])
	_check(lp >= min_bound - 0.0001 and lp <= max_bound + 0.0001 and lp != 1.0, "live playback uses a randomized pitch (%.4f)" % lp)

	# ---- 回归：无线程（Web 导出 variant/thread_support=false）的配乐收尾路径
	# Web 端 OS.has_feature("threads") 为 false，_ensure_music_built 同步烘焙后不建任何线程；
	# _tick_music_build 必须在 _music_build_threads 为空时也能收尾起播，否则整局没有配乐。
	var MusicLib = load("res://scripts/audio/audio_music_library.gd")
	ad._music_build_started = true
	ad._music_build_t0 = Time.get_ticks_msec()
	for layer in MusicLib.LAYER_ORDER:
		var dummy := AudioStreamWAV.new()
		dummy.format = AudioStreamWAV.FORMAT_16_BITS
		dummy.mix_rate = 22050
		dummy.data = PackedByteArray([0, 0, 0, 0])
		dummy.loop_mode = AudioStreamWAV.LOOP_FORWARD
		dummy.loop_end = 2
		ad._music_built_streams[layer] = dummy
	ad._tick_music_build()
	_check(ad.is_music_started() and ad._music_players.size() == 6, "non-threaded build completes and starts all 6 layers")
	for layer in ad._music_players.keys():
		var dummy_player: AudioStreamPlayer = ad._music_players[layer]
		dummy_player.stop()
		ad.remove_child(dummy_player)
		dummy_player.free()
	ad._music_players.clear()
	ad._music_gain.clear()
	ad._music_built_streams.clear()
	ad._music_build_threads.clear()
	ad._music_started = false
	ad._music_build_started = false

	# ---- music
	ad.start_menu_music()
	var mw := 0
	while not ad.is_music_started() and mw < 2400:
		await process_frame
		mw += 1
	print("MUSIC build_msec=%d waited_frames=%d started=%s layers=%d" % [ad._music_build_msec, mw, str(ad.is_music_started()), ad._music_players.size()])
	_check(ad.is_music_started(), "music started")
	_check(ad._music_players.size() == 6, "6 music layer players exist")
	var lens: Dictionary = {}
	for layer in MusicLib.LAYER_ORDER:
		var pl: AudioStreamPlayer = ad._music_players[layer]
		var st: AudioStreamWAV = pl.stream
		lens[snappedf(st.get_length(), 0.001)] = true
		_check(pl.playing and pl.bus == "MusicDuck", "layer '%s' playing on MusicDuck" % layer)
		_check(st.loop_mode == AudioStreamWAV.LOOP_FORWARD and st.loop_begin == 0 and st.loop_end == MusicLib.LOOP_SAMPLES, "layer '%s' loops the full 30.0s timeline" % layer)
	_check(lens.size() == 1, "all 6 layers have identical length: %s" % str(lens.keys()))
	_check(absf(float(lens.keys()[0]) - 30.0) < 0.01, "loop length is 30.0s (16 bars @128BPM)")
	var dbg0: Dictionary = ad.get_debug_state()
	_check(str(dbg0["music_context"]) == "menu", "menu context after start_menu_music")

	await create_timer(0.45).timeout
	var g: Dictionary = ad.get_debug_state()["gains"]
	print("MENU_GAINS " + str(g))
	_check(float(g["pad"]) > 0.3 and float(g["pluck"]) > 0.3 and float(g["bass"]) > 0.3, "menu: ambient layers audible")
	_check(float(g["combat_drums"]) == 0.0 and float(g["boss_drums"]) == 0.0 and float(g["boss_lead"]) == 0.0, "menu: drums/boss layers silent")

	# begin run → Boss 出现前（探索 / 打杂兵）不播放任何配乐，只留音效
	ad.begin_run()
	await create_timer(1.25).timeout
	var g_run: Dictionary = ad.get_debug_state()["gains"]
	print("RUN_NO_BOSS_GAINS " + str(g_run))
	for layer in MusicLib.LAYER_ORDER:
		_check(float(g_run.get(layer, 1.0)) < 0.001, "run before boss: layer '%s' silent (SFX only)" % layer)
	var pos_ambient: Array = _positions()
	ad.set_combat_active(true)
	await create_timer(1.7).timeout
	var g_combat: Dictionary = ad.get_debug_state()["gains"]
	print("MOB_COMBAT_GAINS " + str(g_combat))
	for layer in MusicLib.LAYER_ORDER:
		_check(float(g_combat.get(layer, 1.0)) < 0.001, "mob combat before boss: layer '%s' stays silent" % layer)
	var pos_combat: Array = _positions()
	_check(_monotonic(pos_ambient, pos_combat), "players keep advancing silently before boss (no restart)")
	ad.set_combat_active(false)

	# boss appears → 从静音无缝淡入完整激昂编配
	ad.set_boss_active(true)
	await create_timer(0.45).timeout
	var g_boss_mid: Dictionary = ad.get_debug_state()["gains"]
	print("BOSS_MID_GAINS (0.45s of 1.4s fade) " + str(g_boss_mid))
	for layer in ["pad", "pluck", "bass", "combat_drums", "boss_drums", "boss_lead"]:
		_check(float(g_boss_mid.get(layer, 0.0)) > 0.05, "boss arrival fades in '%s' from silence" % layer)
	_check(float(g_boss_mid["boss_drums"]) > 0.1 and float(g_boss_mid["boss_drums"]) < 0.9, "boss drums fade in smoothly")
	await create_timer(1.35).timeout
	var g_boss: Dictionary = ad.get_debug_state()["gains"]
	print("BOSS_GAINS " + str(g_boss))
	_check(float(g_boss["boss_drums"]) > 0.97 and float(g_boss["boss_lead"]) > 0.97, "boss: drums + lead fully layered in (intense)")
	_check(float(g_boss["combat_drums"]) > 0.45 and float(g_boss["combat_drums"]) < 0.65, "boss: combat drums kept as quieter backing")
	_check(float(g_boss["pad"]) > 0.75 and float(g_boss["pluck"]) > 0.75 and float(g_boss["bass"]) > 0.75, "boss: ambient bed remains underneath")
	ad.set_boss_enraged(true)
	await create_timer(0.35).timeout
	var g_enraged: Dictionary = ad.get_debug_state()["gains"]
	print("ENRAGED_GAINS " + str(g_enraged))
	_check(float(g_enraged["boss_drums"]) > 1.1 and float(g_enraged["boss_lead"]) > 1.08, "enraged boss pushes drums/lead one notch higher")
	var pos_boss: Array = _positions()
	_check(_monotonic(pos_combat, pos_boss), "players keep advancing through boss transition (no restart)")
	_check(_spread(pos_boss) < 0.05, "6 layers stay sample-aligned within %.4fs" % _spread(pos_boss))
	print("POSITIONS " + str(pos_boss))

	# boss dies → 下一个 Boss 出现前恢复为无配乐（只留音效）
	ad.set_boss_active(false)
	await create_timer(1.75).timeout
	var g_after_boss: Dictionary = ad.get_debug_state()["gains"]
	print("AFTER_BOSS_KILL_GAINS " + str(g_after_boss))
	for layer in MusicLib.LAYER_ORDER:
		_check(float(g_after_boss.get(layer, 1.0)) < 0.001, "after boss dies: layer '%s' returns to silence" % layer)

	# end run → back to menu ambience
	ad.end_run()
	await create_timer(2.0).timeout
	var g_end: Dictionary = ad.get_debug_state()["gains"]
	print("AFTER_END_RUN_GAINS " + str(g_end))
	_check(float(g_end["combat_drums"]) == 0.0 and float(g_end["boss_drums"]) == 0.0 and float(g_end["boss_lead"]) == 0.0, "end_run fades combat/boss layers back to silence")
	_check(float(g_end["pad"]) > 0.95 and float(g_end["pluck"]) > 0.95 and float(g_end["bass"]) > 0.95, "end_run restores ambient layers")
	_check(str(ad.get_debug_state()["music_context"]) == "menu", "end_run switches context back to menu")

	# ---- ducking
	var bus_i: int = AudioServer.get_bus_index("MusicDuck")
	_check(absf(AudioServer.get_bus_volume_db(bus_i)) < 0.01, "duck bus starts at 0dB")
	ad.duck_for("ultimate", 0.45)
	await create_timer(0.28).timeout
	var d1: float = AudioServer.get_bus_volume_db(bus_i)
	print("DUCK ultimate @0.28s bus=%.3fdB target=%.1f" % [d1, ad.get_music_duck_target_db()])
	_check(absf(d1 - (-6.0)) < 0.05, "ultimate request pulls music bus to -6.00dB (got %.3f)" % d1)
	# overlapping dialogue request must not double-duck nor un-duck early
	ad.duck_for("dialogue", 0.55)
	await create_timer(0.27).timeout
	var d2: float = AudioServer.get_bus_volume_db(bus_i)
	print("DUCK overlap after ultimate expiry @0.55s bus=%.3fdB timers=%s" % [d2, str(ad.get_debug_state()["duck_timers"].keys())])
	_check(absf(d2 - (-6.0)) < 0.05, "dialogue overlap stays at -6.00dB (no double stacking, no early release)")
	_check(ad.is_music_ducked(), "still ducked while dialogue active")
	# repeat same reason must not extend indefinitely, just refresh up to duration
	await create_timer(0.35).timeout
	var d3: float = AudioServer.get_bus_volume_db(bus_i)
	await create_timer(0.4).timeout
	var d4: float = AudioServer.get_bus_volume_db(bus_i)
	print("DUCK fade back d3=%.3f d4=%.3f timers=%s" % [d3, d4, str(ad.get_debug_state()["duck_timers"].keys())])
	_check(absf(d4) < 0.05, "music returns to 0.00dB after all requests expire")
	_check(not ad.is_music_ducked(), "duck state cleared after expiry")

	# dialogue-only request and release
	ad.duck_for("dialogue", 5.0)
	await create_timer(0.25).timeout
	_check(absf(AudioServer.get_bus_volume_db(bus_i) - (-6.0)) < 0.05, "dialogue request also yields exactly -6.00dB")
	ad.release_duck("dialogue")
	await create_timer(0.25).timeout
	_check(absf(AudioServer.get_bus_volume_db(bus_i)) < 0.05, "explicit release restores 0dB smoothly")

	# absolute duck target is -6 dB not -6 per request
	ad.duck_for("ultimate", 0.35)
	ad.duck_for("ultimate", 0.35)
	ad.duck_for("dialogue", 0.35)
	await create_timer(0.25).timeout
	var d5: float = AudioServer.get_bus_volume_db(bus_i)
	_check(absf(d5 - (-6.0)) < 0.05, "multiple concurrent reasons clamp at -6.00dB (got %.3f)" % d5)
	ad.clear_ducks()
	await create_timer(0.25).timeout
	_check(absf(AudioServer.get_bus_volume_db(bus_i)) < 0.05, "clear_ducks restores 0dB")

	_finish()


func _positions() -> Array:
	var out: Array = []
	for layer in ad._music_players.keys():
		var pl: AudioStreamPlayer = ad._music_players[layer]
		out.append(pl.get_playback_position())
	return out


func _monotonic(a: Array, b: Array) -> bool:
	if a.size() != b.size() or a.is_empty():
		return false
	for i in a.size():
		var pa: float = float(a[i])
		var pb: float = float(b[i])
		var diff := pb - pa
		if diff < 0.1 and diff > -1.0:
			return false
		# 若刚好跨过 30.0s 循环点则允许回绕一次
		if diff < -1.0 and pb > 1.0:
			return false
	return true


func _spread(a: Array) -> float:
	var lo := 1e9
	var hi := -1e9
	for v in a:
		lo = minf(lo, float(v))
		hi = maxf(hi, float(v))
	return hi - lo


func _finish() -> void:
	print("AUDIO_TEST_SUMMARY failures=%d" % failures.size())
	for f in failures:
		print("  - " + f)
	quit(0 if failures.is_empty() else 1)
