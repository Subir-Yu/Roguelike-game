extends RefCounted
## 孤刃长夜 · 音效目录与纯代码合成实现
##
## 每个音效由独立的确定性噪声种子生成，保证同一音效的“底子”稳定；
## 每次播放时的 ±10% 变速与 ±25 音分微调由 AudioDirector 用独立 RNG 叠加。
## 音效峰值统一归一化到 SFX_PEAK，再由 SFX 表中的 volume_db 决定相对响度。

const Synth = preload("res://scripts/audio/audio_synth.gd")

const MAX_CHANNELS: int = 4
const COOLDOWN_MS: int = 50
const COOLDOWN_USEC: int = 50_000
const SPEED_VARIATION: float = 0.10
const FINE_PITCH_CENTS: float = 25.0

const WEAPON_SFX: Dictionary = {
	"moon_slash": "weapon_moon_slash",
	"pear_rain": "weapon_pear_rain",
	"moon_ring": "weapon_moon_ring",
	"gourd_venom": "weapon_gourd_venom",
}

const FOOTSTEP_SFX: Array = ["footstep_a", "footstep_b"]

## label 用于调试与音效预览说明；volume_db 为峰值归一化后的相对响度。
const SFX: Dictionary = {
	"weapon_moon_slash": {"label": "残月斩", "volume_db": -5.0},
	"weapon_pear_rain": {"label": "梨花针", "volume_db": -5.5},
	"weapon_moon_ring": {"label": "月环", "volume_db": -5.0},
	"weapon_gourd_venom": {"label": "毒葫芦", "volume_db": -5.5},
	"footstep_a": {"label": "足音·甲", "volume_db": -22.0},
	"footstep_b": {"label": "足音·乙", "volume_db": -22.0},
	"enemy_hit": {"label": "命中", "volume_db": -12.0},
	"enemy_die": {"label": "敌亡", "volume_db": -10.0},
	"enemy_cast": {"label": "血刃术", "volume_db": -11.0},
	"player_hurt": {"label": "受伤", "volume_db": -3.5},
	"player_die": {"label": "陨落", "volume_db": -2.0},
	"pickup_xp": {"label": "拾取修为", "volume_db": -16.0},
	"pickup_heal": {"label": "拾取回春", "volume_db": -8.0},
	"level_up": {"label": "境界突破", "volume_db": -5.0},
	"upgrade_pick": {"label": "择取秘技", "volume_db": -8.0},
	"ultimate_ready": {"label": "孤月斩就绪", "volume_db": -7.0},
	"ultimate_cast": {"label": "孤月斩", "volume_db": -0.5},
	"boss_spawn": {"label": "Boss 现身", "volume_db": -1.5},
	"boss_cast": {"label": "Boss 冲锋", "volume_db": -4.0},
	"boss_enrage": {"label": "Boss 狂暴", "volume_db": -1.0},
	"boss_die": {"label": "Boss 伏诛", "volume_db": -1.5},
	"dialogue_open": {"label": "对话开启", "volume_db": -11.0},
	"dialogue_close": {"label": "对话结束", "volume_db": -13.0},
	"ui_hover": {"label": "悬停", "volume_db": -25.0},
	"ui_click": {"label": "点击", "volume_db": -13.0},
	"pause_sfx": {"label": "暂停", "volume_db": -12.0},
	"resume_sfx": {"label": "继续", "volume_db": -12.0},
}


static func build(sfx_id: String) -> AudioStreamWAV:
	if not SFX.has(sfx_id):
		push_error("AudioSfxLibrary: unknown sfx id '%s'" % sfx_id)
		return null
	var rng: RandomNumberGenerator = Synth.rng_for("sfx:" + sfx_id)
	var samples: PackedFloat32Array
	match sfx_id:
		"weapon_moon_slash": samples = _weapon_moon_slash(rng)
		"weapon_pear_rain": samples = _weapon_pear_rain(rng)
		"weapon_moon_ring": samples = _weapon_moon_ring(rng)
		"weapon_gourd_venom": samples = _weapon_gourd_venom(rng)
		"footstep_a": samples = _footstep(rng, 0)
		"footstep_b": samples = _footstep(rng, 1)
		"enemy_hit": samples = _enemy_hit(rng)
		"enemy_die": samples = _enemy_die(rng)
		"enemy_cast": samples = _enemy_cast(rng)
		"player_hurt": samples = _player_hurt(rng)
		"player_die": samples = _player_die(rng)
		"pickup_xp": samples = _pickup_xp(rng)
		"pickup_heal": samples = _pickup_heal(rng)
		"level_up": samples = _level_up(rng)
		"upgrade_pick": samples = _upgrade_pick(rng)
		"ultimate_ready": samples = _ultimate_ready(rng)
		"ultimate_cast": samples = _ultimate_cast(rng)
		"boss_spawn": samples = _boss_spawn(rng)
		"boss_cast": samples = _boss_cast(rng)
		"boss_enrage": samples = _boss_enrage(rng)
		"boss_die": samples = _boss_die(rng)
		"dialogue_open": samples = _dialogue_open(rng)
		"dialogue_close": samples = _dialogue_close(rng)
		"ui_hover": samples = _ui_hover(rng)
		"ui_click": samples = _ui_click(rng)
		"pause_sfx": samples = _pause_two_note(rng, 523.25, 392.0)
		"resume_sfx": samples = _pause_two_note(rng, 392.0, 523.25)
		_: samples = PackedFloat32Array()
	return Synth.to_wav(samples, Synth.SFX_RATE, false)


static func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(maxi(1, int(roundf(seconds * float(Synth.SFX_RATE)))))
	return b


# ============================================================ weapons
## 残月斩：从低频“呼”声一路扫到高频的拔刀清鸣，刀身泛音上扬后快速衰减。
static func _weapon_moon_slash(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.36)
	var lp_hi := 0.0
	var lp_lo := 0.0
	var ph := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		var fc: float
		if t < 0.10:
			fc = lerpf(900.0, 4300.0, clampf(t / 0.10, 0.0, 1.0))
		else:
			fc = lerpf(4300.0, 1500.0, clampf((t - 0.10) / 0.26, 0.0, 1.0))
		var a_hi: float = clampf(1.0 - exp(-TAU * (fc * 1.9) / sr), 0.01, 0.96)
		var a_lo: float = clampf(1.0 - exp(-TAU * (fc * 0.5) / sr), 0.01, 0.9)
		lp_hi += (n - lp_hi) * a_hi
		lp_lo += (n - lp_lo) * a_lo
		var band: float = lp_hi - lp_lo
		var env_whoosh: float = minf(1.0, t / 0.008) * exp(-t * 10.0)
		var f_ring: float = lerpf(2100.0, 4300.0, clampf(t / 0.12, 0.0, 1.0))
		ph += TAU * f_ring / sr
		var env_ring: float = minf(1.0, t / 0.004) * exp(-t * 16.0)
		var ring: float = (sin(ph) + 0.5 * sin(ph * 1.5 + 0.4) + 0.3 * sin(ph * 2.0)) * env_ring * 0.26
		var sub: float = sin(TAU * 110.0 * t) * exp(-t * 26.0) * 0.35
		buf[i] = band * env_whoosh * 1.2 + ring + sub
	return buf


## 梨花针：六枚细针连发，针针是高频短促的“咻/叮”，底部带点甩腕风的轻呼。
static func _weapon_pear_rain(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.36)
	var starts: Array = [0.0, 0.034, 0.07, 0.106, 0.142, 0.178]
	var hp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		hp += (n - hp) * 0.55
		var v: float = hp * minf(1.0, t / 0.012) * exp(-t * 8.0) * 0.07
		for k in range(starts.size()):
			var lt: float = t - float(starts[k])
			if lt >= 0.0 and lt < 0.085:
				var env: float = minf(1.0, lt / 0.0008) * exp(-lt * 75.0)
				var f: float = 5600.0 - float(k) * 140.0 - lt * 9000.0
				var ph: float = TAU * f * lt
				v += (sin(ph) + 0.45 * sin(ph * 1.6 + float(k) * 0.7)) * env * (0.5 - 0.035 * float(k))
				v += sin(TAU * (2100.0 - float(k) * 90.0) * lt) * env * 0.25
		v += sin(TAU * 240.0 * t) * minf(1.0, t / 0.006) * exp(-t * 24.0) * 0.35
		buf[i] = v
	return buf


## 月环：带颤鸣的环形钟磬，泛音彼此轻微失谐产生旋转感，尾部有向上的气旋。
static func _weapon_moon_ring(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.80)
	var partials: Array = [
		[146.83, 0.42, 2.2], [220.0, 0.36, 2.5], [293.66, 0.30, 3.0],
		[440.0, 0.26, 3.6], [523.25, 0.20, 4.2], [659.25, 0.18, 5.0],
		[880.0, 0.13, 6.0], [1174.66, 0.10, 7.2],
	]
	var hp := 0.0
	var g_ph := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var env: float = minf(1.0, t / 0.006)
		var trem: float = 0.8 + 0.2 * sin(TAU * 6.4 * t)
		var v := 0.0
		for pd in partials:
			var f: float = float(pd[0])
			var amp: float = float(pd[1])
			var dec: float = float(pd[2])
			v += amp * exp(-t * dec) * (sin(TAU * f * t) + 0.55 * sin(TAU * f * 1.006 * t + 0.5) + 0.22 * sin(TAU * f * 2.0 * t))
		v *= env * trem
		var n: float = rng.randf_range(-1.0, 1.0)
		hp += (n - hp) * 0.5
		v += hp * env * exp(-t * 9.0) * 0.18
		g_ph += TAU * lerpf(180.0, 560.0, clampf(t / 0.16, 0.0, 1.0)) / sr
		v += sin(g_ph) * env * exp(-t * 10.0) * 0.24
		buf[i] = v
	return buf


## 毒葫芦：低沉的葫芦闷响、黏稠的气泡咕噜与出瓶时的湿冷嘶气。
static func _weapon_gourd_venom(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.64)
	var bubble_times: Array = [0.10, 0.17, 0.25, 0.34, 0.42]
	var ph := 0.0
	var lp := 0.0
	var hp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.10
		hp += (n - hp) * 0.5
		var band: float = (n - hp) - lp
		var v: float = band * minf(1.0, t / 0.012) * exp(-t * 11.0) * 0.28
		var f: float = 82.0 + 150.0 * exp(-t * 14.0)
		ph += TAU * f / sr
		v += sin(ph) * minf(1.0, t / 0.006) * exp(-t * 7.5) * 0.8
		v += 0.3 * sin(ph * 2.0) * exp(-t * 11.0)
		v *= 0.8 + 0.2 * sin(TAU * 27.0 * t)
		for bi in range(bubble_times.size()):
			var lt: float = t - float(bubble_times[bi])
			if lt >= 0.0 and lt < 0.11:
				var fb: float = 480.0 + float(bi) * 55.0 + lt * 3200.0
				var envb: float = minf(1.0, lt / 0.004) * exp(-lt * 48.0)
				v += sin(TAU * fb * lt + 0.3 * float(bi)) * envb * 0.22
		v += hp * minf(1.0, t / 0.05) * exp(-t * 6.0) * 0.06
		buf[i] = v
	return buf


# ============================================================ footsteps & small feedback
static func _footstep(rng: RandomNumberGenerator, variant: int) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.20)
	var f0: float = 108.0 + float(variant) * 12.0
	var ph := 0.0
	var lp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		var f: float = 56.0 + (f0 - 56.0) * exp(-t * 48.0)
		ph += TAU * f / sr
		var env_thud: float = minf(1.0, t / 0.003) * exp(-t * (34.0 + float(variant) * 3.0))
		lp += (n - lp) * 0.10
		var grain: float = lp * minf(1.0, t / 0.002) * exp(-t * 58.0) * 1.4
		var v: float = sin(ph) * env_thud * 0.9 + grain
		if t > 0.04:
			var lt: float = t - 0.04
			v += lp * minf(1.0, lt / 0.002) * exp(-lt * 70.0) * 0.35
		buf[i] = v
	return buf


static func _enemy_hit(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.11)
	var ph := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var f: float = 100.0 + 110.0 * exp(-t * 30.0)
		ph += TAU * f / sr
		var env: float = minf(1.0, t / 0.001) * exp(-t * 46.0)
		var n: float = rng.randf_range(-1.0, 1.0)
		var crack: float = n * minf(1.0, t / 0.0005) * exp(-t * 82.0) * 0.55
		buf[i] = sin(ph) * env * 0.8 + crack
	return buf


static func _enemy_die(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.36)
	var ph := 0.0
	var lp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var f: float = lerpf(420.0, 70.0, clampf(t / 0.28, 0.0, 1.0))
		ph += TAU * f / sr
		var env: float = minf(1.0, t / 0.004) * exp(-t * 9.0)
		var n: float = rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.22
		var burst: float = (n - lp) * minf(1.0, t / 0.003) * exp(-t * 17.0) * 0.5
		buf[i] = (sin(ph) + 0.35 * sin(ph * 2.01)) * env * 0.8 + burst
	return buf


static func _enemy_cast(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.46)
	var ph := 0.0
	var lp_hi := 0.0
	var lp_lo := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var f: float = lerpf(520.0, 230.0, clampf(t / 0.36, 0.0, 1.0))
		ph += TAU * f / sr
		var env: float = minf(1.0, t / 0.012) * exp(-t * 5.2)
		var am: float = 0.75 + 0.25 * sin(TAU * 31.0 * t)
		var tone: float = (sin(ph) + 0.5 * sin(ph * 1.5 + 0.3) + 0.25 * sin(ph * 2.0)) * env * am * 0.8
		var n: float = rng.randf_range(-1.0, 1.0)
		var fc: float = lerpf(2600.0, 900.0, clampf(t / 0.4, 0.0, 1.0))
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.9)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 180.0 / sr), 0.01, 0.9)
		var whoosh: float = (lp_hi - lp_lo) * minf(1.0, t / 0.02) * exp(-t * 6.0) * 0.35
		buf[i] = tone + whoosh
	return buf


static func _player_hurt(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.42)
	var lp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.16
		var thud: float = sin(TAU * 72.0 * t) * minf(1.0, t / 0.004) * exp(-t * 17.0) * 0.75
		var slash: float = lp * minf(1.0, t / 0.004) * exp(-t * 24.0) * 1.2
		var ache: float = (sin(TAU * 196.0 * t) + 0.8 * sin(TAU * 207.65 * t)) * minf(1.0, t / 0.01) * exp(-t * 8.0) * 0.35
		buf[i] = thud + slash + ache
	return buf


static func _player_die(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(1.55)
	var notes: Array = [
		[0.0, 783.99, 0.32], [0.16, 698.46, 0.30], [0.32, 587.33, 0.28],
		[0.50, 493.88, 0.26], [0.72, 392.0, 0.24],
	]
	var lp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var v: float = 0.0
		for nt in notes:
			var lt: float = t - float(nt[0])
			if lt >= 0.0:
				var env: float = minf(1.0, lt / 0.008) * exp(-lt * 3.2)
				var f: float = float(nt[1])
				v += float(nt[2]) * env * (sin(TAU * f * lt) + 0.35 * sin(TAU * f * 2.0 * lt + 0.3) + 0.15 * sin(TAU * f * 3.0 * lt))
		v += sin(TAU * 73.42 * t) * minf(1.0, t / 0.05) * exp(-t * 1.6) * 0.35
		var n: float = rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.08
		v += lp * minf(1.0, t / 0.08) * exp(-t * 2.6) * 0.6
		buf[i] = v
	return buf


static func _pickup_xp(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.13)
	for i in buf.size():
		var t: float = float(i) / sr
		var env: float = minf(1.0, t / 0.001) * exp(-t * 32.0)
		var f: float = 1568.0
		var v: float = (sin(TAU * f * t) + 0.35 * sin(TAU * f * 1.5 * t) + 0.15 * sin(TAU * f * 2.0 * t)) * env
		v += sin(TAU * f * 2.0 * t) * exp(-t * 60.0) * 0.2
		buf[i] = v
	return buf


static func _pickup_heal(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.64)
	var notes: Array = [[0.0, 587.33, 0.36, 4.0], [0.09, 880.0, 0.32, 4.2], [0.18, 1174.66, 0.26, 4.8]]
	for i in buf.size():
		var t: float = float(i) / sr
		var v: float = 0.0
		for nt in notes:
			var lt: float = t - float(nt[0])
			if lt >= 0.0:
				var env: float = minf(1.0, lt / 0.006) * exp(-lt * float(nt[3]))
				var f: float = float(nt[1])
				v += float(nt[2]) * env * (sin(TAU * f * lt) + 0.35 * sin(TAU * f * 2.0 * lt + 0.2) + 0.12 * sin(TAU * f * 3.0 * lt))
		v += sin(TAU * 293.66 * t) * minf(1.0, t / 0.04) * exp(-t * 2.8) * 0.25
		buf[i] = v
	return buf


static func _level_up(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(1.35)
	var notes: Array = [
		[0.0, 293.66, 0.30], [0.06, 349.23, 0.30], [0.12, 440.0, 0.32],
		[0.18, 523.25, 0.33], [0.24, 587.33, 0.34], [0.32, 880.0, 0.38],
		[0.42, 1174.66, 0.24],
	]
	var hp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var v: float = 0.0
		for nt in notes:
			var lt: float = t - float(nt[0])
			if lt >= 0.0:
				var env: float = minf(1.0, lt / 0.005) * exp(-lt * 3.4)
				var f: float = float(nt[1])
				v += float(nt[2]) * env * (sin(TAU * f * lt) + 0.45 * sin(TAU * f * 2.0 * lt + 0.2) + 0.2 * sin(TAU * f * 3.0 * lt))
		var gt: float = t
		v += (sin(TAU * 146.83 * gt) * 0.22 + sin(TAU * 220.0 * gt) * 0.12) * exp(-gt * 2.2)
		var n: float = rng.randf_range(-1.0, 1.0)
		hp += (n - hp) * 0.5
		v += hp * exp(-t * 5.0) * 0.05
		buf[i] = v
	return buf


static func _upgrade_pick(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.48)
	for i in buf.size():
		var t: float = float(i) / sr
		var env: float = minf(1.0, t / 0.002) * exp(-t * 8.0)
		var f: float = 587.33
		var v: float = env * (sin(TAU * f * t) + 0.5 * sin(TAU * f * 2.0 * t + 0.2) + 0.25 * sin(TAU * f * 3.0 * t) + 0.12 * sin(TAU * f * 4.0 * t))
		v += 0.3 * env * sin(TAU * f * 1.4983 * t) * exp(-t * 3.0)
		v += rng.randf_range(-1.0, 1.0) * exp(-t * 95.0) * 0.2
		buf[i] = v
	return buf


static func _ultimate_ready(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.62)
	var notes: Array = [[0.0, 587.33, 0.36], [0.11, 880.0, 0.34], [0.22, 1174.66, 0.30]]
	for i in buf.size():
		var t: float = float(i) / sr
		var v: float = 0.0
		for nt in notes:
			var lt: float = t - float(nt[0])
			if lt >= 0.0:
				var env: float = minf(1.0, lt / 0.008) * exp(-lt * 5.0)
				var f: float = float(nt[1])
				v += float(nt[2]) * env * (sin(TAU * f * lt) + 0.3 * sin(TAU * f * 2.0 * lt))
		buf[i] = v
	return buf


static func _boss_cast(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.62)
	var lp_hi := 0.0
	var lp_lo := 0.0
	var ph := 0.0
	var ph_hi := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		var fc: float
		if t < 0.16:
			fc = lerpf(500.0, 2600.0, t / 0.16)
		else:
			fc = lerpf(2600.0, 600.0, clampf((t - 0.16) / 0.4, 0.0, 1.0))
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.93)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 230.0 / sr), 0.01, 0.9)
		var env: float = minf(1.0, t / 0.02) * exp(-t * 7.5)
		var whoosh: float = (lp_hi - lp_lo) * env * 1.1
		var f: float = lerpf(96.0, 58.0, clampf(t / 0.5, 0.0, 1.0))
		ph += TAU * f / sr
		var growl: float = sin(ph) * (0.7 + 0.3 * sin(TAU * 38.0 * t)) * minf(1.0, t / 0.02) * exp(-t * 8.5) * 0.5
		ph_hi += TAU * lerpf(1850.0, 1400.0, clampf(t / 0.4, 0.0, 1.0)) / sr
		var ring: float = sin(ph_hi) * minf(1.0, t / 0.01) * exp(-t * 14.0) * 0.12
		buf[i] = whoosh + growl + ring
	return buf


static func _ui_hover(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.075)
	var ph := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		ph += TAU * lerpf(1760.0, 1560.0, clampf(t / 0.06, 0.0, 1.0)) / sr
		var env: float = minf(1.0, t / 0.002) * exp(-t * 48.0)
		buf[i] = (sin(ph) + 0.25 * sin(ph * 2.0)) * env
	return buf


static func _ui_click(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.13)
	var ph := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		ph += TAU * lerpf(820.0, 620.0, clampf(t / 0.08, 0.0, 1.0)) / sr
		var env: float = minf(1.0, t / 0.001) * exp(-t * 42.0)
		var v: float = (sin(ph) + 0.35 * sin(ph * 2.01)) * env
		v += rng.randf_range(-1.0, 1.0) * exp(-t * 120.0) * 0.2
		buf[i] = v
	return buf


static func _pause_two_note(rng: RandomNumberGenerator, first: float, second: float) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.55)
	for i in buf.size():
		var t: float = float(i) / sr
		var v: float = 0.0
		for k in 2:
			var start: float = 0.0 if k == 0 else 0.11
			var lt: float = t - start
			if lt >= 0.0:
				var f: float = first if k == 0 else second
				var env: float = minf(1.0, lt / 0.006) * exp(-lt * 9.0)
				v += 0.5 * env * (sin(TAU * f * lt) + 0.3 * sin(TAU * f * 2.0 * lt))
		buf[i] = v
	return buf


static func _dialogue_open(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.44)
	var partials: Array = [[392.0, 0.4, 8.0], [588.0, 0.25, 10.0], [784.0, 0.16, 13.0], [1176.0, 0.08, 16.0]]
	var hp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var v: float = 0.0
		for pd in partials:
			var f: float = float(pd[0])
			v += float(pd[1]) * exp(-t * float(pd[2])) * sin(TAU * f * t)
		var n: float = rng.randf_range(-1.0, 1.0)
		hp += (n - hp) * 0.45
		v += hp * minf(1.0, t / 0.06) * exp(-t * 9.0) * 0.11
		buf[i] = v * minf(1.0, t / 0.004)
	return buf


static func _dialogue_close(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.36)
	for i in buf.size():
		var t: float = float(i) / sr
		var v: float = 0.0
		for k in 2:
			var lt: float = t - (0.0 if k == 0 else 0.07)
			if lt >= 0.0:
				var f: float = 293.66 if k == 0 else 440.0
				var env: float = minf(1.0, lt / 0.004) * exp(-lt * 9.0)
				v += 0.45 * env * (sin(TAU * f * lt) + 0.4 * sin(TAU * f * 2.0 * lt))
		buf[i] = v
	return buf


# ============================================================ cinematic boss / ultimate cues
static func _boss_spawn(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(2.25)
	var gong: Array = [
		[73.42, 0.5, 1.2], [110.0, 0.38, 1.5], [146.83, 0.34, 1.7], [196.0, 0.26, 2.0],
		[293.66, 0.2, 2.3], [440.0, 0.14, 2.8], [587.33, 0.1, 3.4], [880.0, 0.07, 4.0],
	]
	var horn_notes: Array = [73.42, 103.83, 146.83]
	var ph_sub := 0.0
	var lp_hi := 0.0
	var lp_lo := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var f_sub: float = 34.0 + 52.0 * exp(-t * 9.0)
		ph_sub += TAU * f_sub / sr
		var env_sub: float = minf(1.0, t / 0.012) * exp(-t * 2.4)
		var v: float = sin(ph_sub) * env_sub * 0.8
		var env_g: float = minf(1.0, t / 0.02) * exp(-t * 1.1)
		for g in gong:
			var f: float = float(g[0])
			v += float(g[1]) * env_g * exp(-t * float(g[2])) * (sin(TAU * f * t) + 0.5 * sin(TAU * f * 1.007 * t + 0.3))
		var vib: float = 1.0 + 0.004 * sin(TAU * 4.1 * t)
		var env_h: float = minf(1.0, t / 0.16) * exp(-t * 1.5)
		for hn in horn_notes:
			for h in range(1, 6):
				v += env_h * 0.11 * sin(TAU * float(hn) * float(h) * vib * t + float(h) * 0.2) / float(h)
		var n: float = rng.randf_range(-1.0, 1.0)
		var fc: float = lerpf(2600.0, 520.0, clampf(t / 1.5, 0.0, 1.0))
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.9)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 160.0 / sr), 0.01, 0.9)
		var env_w: float = minf(1.0, t / 0.25) * exp(-t * 2.4)
		v += (lp_hi - lp_lo) * env_w * 0.5
		buf[i] = v
	return buf


static func _boss_enrage(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(1.65)
	var gong: Array = [[98.0, 0.45, 2.0], [147.0, 0.34, 2.4], [196.0, 0.28, 2.8], [294.0, 0.2, 3.4]]
	var ph := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var f: float = lerpf(260.0, 940.0, clampf(t / 0.5, 0.0, 1.0))
		ph += TAU * f * (1.0 + 0.015 * sin(TAU * 15.0 * t)) / sr
		var env_s: float = minf(1.0, t / 0.03) * exp(-t * 2.2)
		var v: float = (sin(ph) + 0.5 * sin(ph * 2.0) + 0.3 * sin(ph * 3.0)) * env_s * 0.5
		v *= 0.75 + 0.25 * sin(TAU * 27.0 * t)
		var lt: float = t - 0.25
		if lt >= 0.0:
			var env_b: float = minf(1.0, lt / 0.008) * exp(-lt * 3.0)
			v += sin(TAU * (48.0 + 50.0 * exp(-lt * 12.0)) * lt) * env_b * 0.6
			var env_g: float = minf(1.0, lt / 0.02) * exp(-lt * 1.2)
			for g in gong:
				v += float(g[1]) * env_g * exp(-lt * float(g[2])) * sin(TAU * float(g[0]) * lt)
			v += rng.randf_range(-1.0, 1.0) * minf(1.0, lt / 0.01) * exp(-lt * 5.5) * 0.35
		buf[i] = v
	return buf


static func _boss_die(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(2.65)
	var gong: Array = [
		[73.42, 0.5, 1.0], [110.0, 0.4, 1.2], [146.83, 0.34, 1.4], [196.0, 0.28, 1.6],
		[293.66, 0.24, 1.9], [440.0, 0.18, 2.3], [587.33, 0.14, 2.8], [880.0, 0.1, 3.3],
	]
	var chord: Array = [587.33, 739.99, 880.0, 1174.66, 1479.98]
	var ph_sub := 0.0
	var lp_hi := 0.0
	var lp_lo := 0.0
	var hp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		ph_sub += TAU * (28.0 + 55.0 * exp(-t * 6.0)) / sr
		var env_sub: float = minf(1.0, t / 0.008) * exp(-t * 2.0)
		var v: float = sin(ph_sub) * env_sub * 0.9
		var env_g: float = minf(1.0, t / 0.015) * exp(-t * 1.2)
		for g in gong:
			v += float(g[1]) * env_g * exp(-t * float(g[2])) * (sin(TAU * float(g[0]) * t) + 0.4 * sin(TAU * float(g[0]) * 1.006 * t + 0.4))
		var n: float = rng.randf_range(-1.0, 1.0)
		lp_hi += (n - lp_hi) * 0.35
		lp_lo += (n - lp_lo) * 0.025
		v += (lp_hi - lp_lo) * minf(1.0, t / 0.003) * exp(-t * 3.0) * 0.9
		hp += (n - hp) * 0.6
		v += hp * minf(1.0, t / 0.1) * exp(-t * 2.2) * 0.09
		var lt: float = t - 0.55
		if lt >= 0.0:
			var env_c: float = minf(1.0, lt / 0.25) * exp(-lt * 1.5)
			for cf in chord:
				v += 0.16 * env_c * (sin(TAU * float(cf) * lt) + 0.3 * sin(TAU * float(cf) * 2.0 * lt + 0.3) + 0.1 * sin(TAU * float(cf) * 3.0 * lt))
		buf[i] = v
	return buf


static func _ultimate_cast(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(2.45)
	var gong: Array = [
		[98.0, 0.46, 1.1], [146.83, 0.4, 1.3], [196.0, 0.34, 1.5], [293.66, 0.28, 1.8],
		[392.0, 0.22, 2.1], [587.33, 0.18, 2.5], [784.0, 0.14, 3.0], [1174.66, 0.1, 3.6], [1568.0, 0.07, 4.4],
	]
	var chord: Array = [293.66, 440.0, 587.33, 880.0, 1174.66]
	var ph_sub := 0.0
	var ph_blade := 0.0
	var lp_hi := 0.0
	var lp_lo := 0.0
	var hp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		ph_sub += TAU * (34.0 + 60.0 * exp(-t * 7.0)) / sr
		var env_sub: float = minf(1.0, t / 0.01) * exp(-t * 2.6)
		var v: float = sin(ph_sub) * env_sub * 0.85
		ph_blade += TAU * lerpf(1700.0, 5200.0, clampf(t / 0.25, 0.0, 1.0)) / sr
		var env_blade: float = minf(1.0, t / 0.02) * exp(-t * 6.5)
		v += (sin(ph_blade) + 0.5 * sin(ph_blade * 1.5 + 0.3) + 0.25 * sin(ph_blade * 2.0)) * env_blade * 0.22
		var n: float = rng.randf_range(-1.0, 1.0)
		var fc: float = lerpf(400.0, 4200.0, clampf(t / 0.11, 0.0, 1.0))
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.94)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 180.0 / sr), 0.01, 0.9)
		v += (lp_hi - lp_lo) * minf(1.0, t / 0.01) * exp(-t * 9.0) * 0.9
		var gt: float = t - 0.09
		if gt >= 0.0:
			var env_g: float = minf(1.0, gt / 0.008) * exp(-gt * 0.9)
			for g in gong:
				v += float(g[1]) * env_g * exp(-gt * float(g[2])) * (sin(TAU * float(g[0]) * gt) + 0.45 * sin(TAU * float(g[0]) * 1.007 * gt + 0.3))
			var ct: float = gt - 0.01
			if ct >= 0.0:
				var env_c: float = minf(1.0, ct / 0.14) * exp(-ct * 1.45)
				for cf in chord:
					v += 0.16 * env_c * (sin(TAU * float(cf) * ct) + 0.35 * sin(TAU * float(cf) * 2.0 * ct + 0.2) + 0.15 * sin(TAU * float(cf) * 3.0 * ct))
		hp += (n - hp) * 0.55
		v += hp * minf(1.0, t / 0.1) * exp(-t * 3.2) * 0.08
		buf[i] = v
	return buf
