extends RefCounted
## 孤刃长夜 · 多层配乐（全部运行时合成）
##
## 曲式：D 小调（加入降九与升七的江湖调式色彩），100 BPM，4/4，16 小节，38.4 秒无缝循环。
## 六条等长音轨共享同一时间轴，全部同时起播、永不重启，只改变各轨音量：
##   pad / pluck / bass      —— 月夜行路：铺底、古筝拨弦、低沉弓弦低音
##   combat_drums            —— 遇敌：战鼓与梆子，进入战斗时淡入
##   boss_drums / boss_lead  —— Boss：双倍密集的鼓阵、奔涌的低音固定音型、激昂主旋律
## 所有音符尾音都环绕写回循环开头，所以首尾没有空隙也没有爆音。

const Synth = preload("res://scripts/audio/audio_synth.gd")

const LAYER_ORDER: Array = ["pad", "pluck", "bass", "combat_drums", "boss_drums", "boss_lead"]
const LAYER_LABELS: Dictionary = {
	"pad": "月夜铺底",
	"pluck": "古筝拨弦",
	"bass": "低音弓弦",
	"combat_drums": "战斗战鼓",
	"boss_drums": "Boss 鼓阵",
	"boss_lead": "Boss 激昂主奏",
}

const SR: float = 24000.0
const LOOP_SAMPLES: int = 921600
const BEAT: float = 14400.0
const SIXTEENTH: float = 3600.0
const CHORD_SAMPLES: int = 115200 # 8 拍

# 每 2 小节一个和弦，共 8 个和弦（64 拍）。
const CHORD_NOTES: Array = [
	[50, 57, 64, 65], # Dm(add9): D3 A3 E4 F4
	[50, 53, 57, 62], # Bbmaj7: D3 F3 A3 D4
	[48, 53, 57, 60], # Fadd9: C3 F3 A3 C4
	[48, 55, 62, 64], # Cadd9: C3 G3 D4 E4
	[53, 57, 60, 64], # Dm9: F3 A3 C4 E4
	[50, 53, 57, 62], # Bbmaj7
	[55, 58, 62, 65], # Gm7: G3 Bb3 D4 F4
	[57, 62, 64, 67], # A7sus4: A3 D4 E4 G4
]
const CHORD_ROOTS: Array = [38, 34, 41, 36, 38, 34, 43, 33] # D2 Bb1 F2 C2 D2 Bb1 G2 A1

# 古筝旋律：[起始拍, 时值(拍), MIDI 音高, 力度]
const PLUCK_MELODY: Array = [
	[0.0, 0.75, 69, 0.50], [1.0, 0.5, 72, 0.45], [1.5, 1.25, 74, 0.56], [3.0, 0.55, 77, 0.52],
	[3.6, 0.5, 74, 0.42], [4.25, 0.75, 72, 0.48], [5.25, 0.5, 69, 0.42], [5.9, 0.5, 67, 0.40],
	[6.5, 1.3, 69, 0.52],
	[8.0, 0.75, 74, 0.50], [9.0, 0.9, 77, 0.55], [10.0, 0.55, 74, 0.44], [10.6, 0.65, 72, 0.46],
	[11.5, 0.6, 69, 0.42], [12.25, 0.65, 67, 0.42], [13.0, 0.7, 65, 0.44], [14.0, 1.6, 62, 0.50],
	[16.0, 0.75, 72, 0.50], [17.0, 0.55, 77, 0.55], [17.55, 0.7, 79, 0.48], [18.4, 1.05, 81, 0.52],
	[19.75, 0.5, 79, 0.42], [20.4, 0.55, 77, 0.48], [21.2, 1.4, 72, 0.50], [22.9, 0.85, 69, 0.45],
	[24.0, 0.75, 79, 0.50], [25.0, 0.5, 81, 0.46], [25.6, 0.75, 79, 0.44], [26.5, 0.75, 74, 0.46],
	[27.4, 0.75, 72, 0.44], [28.2, 0.5, 74, 0.42], [29.1, 0.65, 67, 0.40], [29.9, 1.5, 72, 0.50],
	[32.0, 0.5, 74, 0.46], [32.55, 0.5, 77, 0.48], [33.15, 1.2, 81, 0.56], [34.5, 0.5, 79, 0.42],
	[35.1, 0.5, 77, 0.44], [35.75, 0.75, 74, 0.46], [36.6, 0.5, 72, 0.42], [37.2, 0.95, 69, 0.46],
	[38.3, 1.3, 74, 0.52],
	[40.0, 0.75, 77, 0.50], [41.0, 0.5, 74, 0.44], [41.6, 0.5, 77, 0.46], [42.2, 1.1, 81, 0.55],
	[43.5, 0.5, 79, 0.44], [44.1, 0.7, 77, 0.48], [45.0, 0.5, 74, 0.42], [45.65, 0.5, 72, 0.42],
	[46.4, 1.5, 74, 0.52],
	[48.0, 0.75, 79, 0.50], [49.0, 0.5, 77, 0.46], [49.6, 0.55, 74, 0.44], [50.3, 0.7, 72, 0.44],
	[51.2, 0.75, 70, 0.46], [52.1, 0.55, 67, 0.42], [53.0, 0.75, 74, 0.48], [54.0, 0.55, 77, 0.46],
	[54.65, 1.3, 79, 0.52],
	[56.0, 0.75, 81, 0.52], [57.0, 0.5, 79, 0.46], [57.65, 0.7, 76, 0.48], [58.5, 0.75, 74, 0.46],
	[59.4, 0.7, 72, 0.44], [60.3, 0.75, 69, 0.46], [61.3, 0.5, 67, 0.42], [62.0, 1.8, 69, 0.52],
]
const PLUCK_LOW_ACCENTS: Array = [
	[0.0, 50], [8.0, 46], [16.0, 53], [24.0, 48], [32.0, 50], [40.0, 46], [48.0, 43], [56.0, 45],
]

# Boss 主旋律：[起始拍, 时值(拍), MIDI 音高]
const BOSS_MELODY: Array = [
	[0.0, 1.5, 74], [1.5, 0.5, 77], [2.0, 1.0, 81], [3.0, 0.5, 79], [3.5, 0.5, 77],
	[4.0, 1.5, 76], [5.5, 0.5, 74], [6.0, 0.5, 72], [6.5, 1.3, 74],
	[8.0, 1.5, 77], [9.5, 0.5, 79], [10.0, 1.0, 81], [11.0, 1.0, 82], [12.0, 1.5, 81],
	[13.5, 0.5, 77], [14.0, 0.5, 74], [14.5, 1.3, 77],
	[16.0, 1.5, 81], [17.5, 0.5, 84], [18.0, 1.0, 81], [19.0, 0.5, 79], [19.5, 0.5, 77],
	[20.0, 1.0, 76], [21.0, 1.0, 77], [22.0, 0.75, 79], [22.75, 1.0, 81],
	[24.0, 2.0, 79], [26.0, 1.0, 76], [27.0, 0.5, 79], [27.5, 0.75, 84], [28.25, 0.75, 81],
	[29.0, 1.0, 79], [30.0, 0.5, 76], [30.5, 0.5, 74], [31.0, 0.8, 76],
	[32.0, 0.75, 74], [32.75, 0.25, 76], [33.0, 0.75, 77], [33.75, 0.25, 81], [34.0, 1.5, 86],
	[35.5, 0.5, 84], [36.0, 1.0, 81], [37.0, 1.0, 77], [38.0, 0.75, 76], [38.75, 1.0, 74],
	[40.0, 0.5, 74], [40.5, 0.5, 77], [41.0, 1.5, 82], [42.5, 0.5, 81], [43.0, 1.0, 79],
	[44.0, 1.0, 77], [45.0, 0.5, 79], [45.5, 0.5, 81], [46.0, 0.75, 82], [46.75, 1.0, 81],
	[48.0, 1.5, 79], [49.5, 0.5, 82], [50.0, 1.0, 81], [51.0, 0.5, 79], [51.5, 0.5, 77],
	[52.0, 1.0, 74], [53.0, 0.75, 77], [53.75, 0.25, 79], [54.0, 0.75, 81], [54.75, 1.0, 82],
	[56.0, 1.5, 81], [57.5, 0.5, 79], [58.0, 1.0, 76], [59.0, 1.0, 73], [60.0, 1.0, 74],
	[61.0, 0.5, 76], [61.5, 0.5, 77], [62.0, 0.75, 76], [62.75, 0.25, 73], [63.0, 0.8, 76],
]


static func build(layer_name: String) -> AudioStreamWAV:
	if not LAYER_ORDER.has(layer_name):
		push_error("AudioMusicLibrary: unknown layer '%s'" % layer_name)
		return null
	var rng: RandomNumberGenerator = Synth.rng_for("music:" + layer_name)
	var buf := _zero_loop()
	match layer_name:
		"pad": _build_pad(buf, rng)
		"pluck": _build_pluck(buf, rng)
		"bass": _build_bass(buf, rng)
		"combat_drums": _build_combat_drums(buf, rng)
		"boss_drums": _build_boss_drums(buf, rng)
		"boss_lead": _build_boss_lead(buf, rng)
	return Synth.to_wav(buf, Synth.MUSIC_RATE, true, Synth.MUSIC_PEAK, 0.0, 0.0)


static func _zero_loop() -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(LOOP_SAMPLES)
	return b


static func _add(buf: PackedFloat32Array, start: int, i: int, v: float) -> void:
	var idx: int = start + i
	if idx >= LOOP_SAMPLES:
		idx -= LOOP_SAMPLES
	buf[idx] += v


# ================================================================ 氛围铺底
static func _build_pad(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var attack: int = int(0.9 * SR)
	var release: int = int(1.6 * SR)
	var total: int = CHORD_SAMPLES + release
	for c in range(CHORD_NOTES.size()):
		var notes: Array = CHORD_NOTES[c]
		var start: int = c * CHORD_SAMPLES
		for ni in range(notes.size()):
			var m: float = float(notes[ni])
			var f: float = Synth.midi_hz(m)
			var det1: float = 1.0 + (0.0018 if ni % 2 == 0 else -0.0014)
			var det2: float = 1.0 - (0.0022 if ni % 2 == 0 else -0.0010)
			var p1: float = rng.randf() * TAU
			var p2: float = rng.randf() * TAU
			var amp: float = 0.150 if m < 60.0 else 0.118
			var lfo_phase: float = rng.randf() * TAU
			for i in total:
				var t: float = float(i) / SR
				var env: float = 1.0
				if i < attack:
					env = 0.5 - 0.5 * cos(PI * float(i) / float(attack))
				if i > CHORD_SAMPLES:
					var r: float = float(i - CHORD_SAMPLES) / float(release)
					env *= 0.5 + 0.5 * cos(PI * clampf(r, 0.0, 1.0))
				var lfo: float = 0.86 + 0.14 * sin(TAU * 0.095 * t + lfo_phase)
				var w: float = sin(TAU * f * det1 * t + p1) + 0.62 * sin(TAU * f * det2 * t + p2)
				w += 0.24 * sin(TAU * f * 2.0 * t + p1 * 0.5) + 0.10 * sin(TAU * f * 3.0 * t + p2 * 0.7)
				_add(buf, start, i, w * env * lfo * amp)


# ================================================================ 低音弓弦
static func _build_bass(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var release: int = int(0.55 * SR)
	var attack: int = int(0.10 * SR)
	var total: int = CHORD_SAMPLES + release
	for c in range(CHORD_ROOTS.size()):
		var f: float = Synth.midi_hz(float(CHORD_ROOTS[c]))
		var start: int = c * CHORD_SAMPLES
		var phase: float = rng.randf() * TAU
		var lfo_phase: float = rng.randf() * TAU
		for i in total:
			var t: float = float(i) / SR
			var env: float = 1.0
			if i < attack:
				env = 0.5 - 0.5 * cos(PI * float(i) / float(attack))
			if i > CHORD_SAMPLES:
				var r: float = float(i - CHORD_SAMPLES) / float(release)
				env *= 0.5 + 0.5 * cos(PI * clampf(r, 0.0, 1.0))
			var ph: float = TAU * f * t + phase
			var w: float = sin(ph) + 0.36 * sin(2.0 * ph + 0.2) + 0.18 * sin(3.0 * ph + 0.4)
			w += 0.10 * sin(4.0 * ph + 0.6) + 0.28 * sin(2.0 * ph + 0.1)
			var swell: float = 0.82 + 0.18 * sin(TAU * 0.13 * t + lfo_phase)
			_add(buf, start, i, w * env * swell * 0.22)


# ================================================================ 古筝拨弦（Karplus-Strong）
static func _add_pluck(
	buf: PackedFloat32Array,
	start: int,
	dur_beats: float,
	freq_hz: float,
	amp: float,
	rng: RandomNumberGenerator,
	tau: float = 0.62
) -> void:
	var n: int = int(roundf(SR / freq_hz))
	if n < 8:
		return
	var ring := PackedFloat32Array()
	ring.resize(n)
	var lp: float = 0.0
	var mx: float = 0.0
	for k in n:
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.5
		ring[k] = lp
		mx = maxf(mx, absf(lp))
	if mx < 0.0001:
		return
	var mean: float = 0.0
	for k in n:
		mean += ring[k]
	mean /= float(n)
	for k in n:
		ring[k] = (ring[k] - mean) / mx
	# 每次绕环衰减一次；按音高补偿，让高低音都有相近的余韵时间。
	var damp: float = exp(-float(n) / (tau * SR))
	var half_damp: float = 0.5 * damp
	var body: int = int(roundf(dur_beats * BEAT))
	var tail: int = int(0.72 * SR)
	var total: int = body + tail
	var fade_tail: int = int(0.14 * SR)
	var pos: int = 0
	for i in total:
		var nxt: int = pos + 1
		if nxt >= n:
			nxt = 0
		var cur: float = ring[pos]
		ring[pos] = (cur + ring[nxt]) * half_damp
		var env: float = 1.0
		if i < 24:
			env = float(i) / 24.0
		var rem: int = total - i
		if rem < fade_tail:
			env *= float(rem) / float(fade_tail)
		var idx: int = start + i
		if idx >= LOOP_SAMPLES:
			idx -= LOOP_SAMPLES
		buf[idx] += cur * amp * env
		pos = nxt


static func _build_pluck(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	for nt in PLUCK_LOW_ACCENTS:
		var low_start: int = int(roundf(float(nt[0]) * BEAT))
		var low_f: float = Synth.midi_hz(float(nt[1]))
		_add_pluck(buf, low_start, 0.95, low_f, 0.30, rng, 0.80)
	for nt in PLUCK_MELODY:
		var start: int = int(roundf(float(nt[0]) * BEAT))
		var dur: float = float(nt[1])
		var f: float = Synth.midi_hz(float(nt[2]))
		var amp: float = float(nt[3])
		_add_pluck(buf, start, dur, f, amp, rng, 0.58)


# ================================================================ 鼓组工具
static func _add_kick(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator, tight: bool = false) -> void:
	var dur: float = 0.27 if tight else 0.36
	var n: int = int(dur * SR)
	var ph: float = 0.0
	var decay: float = 15.0 if tight else 10.5
	var f_span: float = 78.0 if tight else 96.0
	for i in n:
		var t: float = float(i) / SR
		var f: float = 46.0 + f_span * exp(-t * 19.0)
		ph += TAU * f / SR
		var env: float = minf(1.0, t / 0.0015) * exp(-t * decay)
		var v: float = (sin(ph) + 0.25 * sin(ph * 2.0)) * env
		v += rng.randf_range(-1.0, 1.0) * exp(-t * 95.0) * 0.10
		_add(buf, start, i, v * amp)


static func _add_tom(buf: PackedFloat32Array, start: int, amp: float, pitch: float, rng: RandomNumberGenerator) -> void:
	var n: int = int(0.34 * SR)
	var ph: float = 0.0
	var nlp: float = 0.0
	for i in n:
		var t: float = float(i) / SR
		var f: float = pitch * (0.70 + 0.30 * exp(-t * 25.0))
		ph += TAU * f / SR
		var env: float = minf(1.0, t / 0.002) * exp(-t * 11.5)
		var v: float = (sin(ph) + 0.3 * sin(ph * 1.5 + 0.2)) * env
		var noise: float = rng.randf_range(-1.0, 1.0)
		nlp += (noise - nlp) * 0.12
		v += nlp * exp(-t * 38.0) * 1.4
		_add(buf, start, i, v * amp)


static func _add_rim(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator) -> void:
	var n: int = int(0.075 * SR)
	for i in n:
		var t: float = float(i) / SR
		var v: float = (sin(TAU * 1900.0 * t) + 0.55 * sin(TAU * 2850.0 * t)) * exp(-t * 70.0)
		v += rng.randf_range(-1.0, 1.0) * exp(-t * 130.0) * 0.5
		_add(buf, start, i, v * amp)


static func _add_snare(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator) -> void:
	var n: int = int(0.20 * SR)
	var lp_hi: float = 0.0
	var lp_lo: float = 0.0
	for i in n:
		var t: float = float(i) / SR
		var noise: float = rng.randf_range(-1.0, 1.0)
		lp_hi += (noise - lp_hi) * 0.55
		lp_lo += (noise - lp_lo) * 0.08
		var band: float = lp_hi - lp_lo
		var env_n: float = minf(1.0, t / 0.0015) * exp(-t * 24.0)
		var body: float = sin(TAU * 190.0 * t * (0.9 + 0.1 * exp(-t * 20.0))) * exp(-t * 32.0) * 0.65
		_add(buf, start, i, (band * env_n * 1.1 + body) * amp)


static func _add_shaker(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator, open: bool = false) -> void:
	var dur: float = 0.12 if open else 0.075
	var n: int = int(dur * SR)
	var lp: float = 0.0
	for i in n:
		var t: float = float(i) / SR
		var noise: float = rng.randf_range(-1.0, 1.0)
		lp += (noise - lp) * 0.30
		var hp: float = noise - lp
		var env: float = minf(1.0, t / 0.004) * exp(-t * (19.0 if open else 36.0))
		_add(buf, start, i, hp * env * amp)


static func _add_crash(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator) -> void:
	var n: int = int(1.5 * SR)
	var lp: float = 0.0
	for i in n:
		var t: float = float(i) / SR
		var noise: float = rng.randf_range(-1.0, 1.0)
		lp += (noise - lp) * 0.10
		var hp: float = noise - lp
		var env: float = minf(1.0, t / 0.004) * exp(-t * 3.4)
		var v: float = hp * env * 0.7
		v += sin(TAU * 210.0 * t) * exp(-t * 3.0) * 0.22 + sin(TAU * 317.0 * t) * exp(-t * 3.6) * 0.16
		_add(buf, start, i, v * amp)


# ================================================================ 战斗战鼓（进战斗时淡入）
static func _build_combat_drums(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	for bar in range(Synth.MUSIC_BARS):
		var base: int = bar * 4 * int(BEAT)
		var fill: bool = bar % 4 == 3
		# 沉厚的大鼓：一、二拍之间与反拍穿插，留出呼吸。
		var kicks: Array = [[0, 0.95], [6, 0.48], [8, 0.82], [11, 0.42], [14, 0.52]]
		if fill:
			kicks = [[0, 0.95], [6, 0.48], [8, 0.82], [11, 0.42]]
		for k in kicks:
			_add_kick(buf, base + int(float(k[0]) * SIXTEENTH), float(k[1]), rng)
		# 中高音战鼓点缀。
		var tom_steps: Array = [[3, 0.34, 150.0], [7, 0.40, 128.0], [10, 0.32, 160.0], [13, 0.42, 120.0], [15, 0.28, 142.0]]
		if fill:
			tom_steps = [[3, 0.34, 150.0], [7, 0.40, 128.0], [10, 0.32, 160.0]]
			for f in range(4):
				_add_tom(buf, base + int(float(12 + f) * SIXTEENTH), 0.40 + 0.10 * float(f), 172.0 - 16.0 * float(f), rng)
		for ts in tom_steps:
			_add_tom(buf, base + int(float(ts[0]) * SIXTEENTH), float(ts[1]), float(ts[2]), rng)
		# 梆子/响木框定二、四拍。
		_add_rim(buf, base + int(4.0 * SIXTEENTH), 0.42, rng)
		_add_rim(buf, base + int(12.0 * SIXTEENTH), 0.46 if not fill else 0.28, rng)
		# 沙锤八分音符摆动。
		for s in range(0, 16, 2):
			_add_shaker(buf, base + int(float(s) * SIXTEENTH), 0.15 if s % 4 == 0 else 0.10, rng, s % 4 == 0)
		if bar % 8 == 0:
			_add_crash(buf, base, 0.26, rng)


# ================================================================ Boss 鼓阵（双倍密度）
static func _build_boss_drums(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	for bar in range(Synth.MUSIC_BARS):
		var base: int = bar * 4 * int(BEAT)
		var fill: bool = bar % 4 == 3
		# 每拍重擂大鼓，反拍补小鼓，形成双倍推进感。
		var big_amps: Array = [1.0, 0.72, 0.95, 0.78]
		for b in range(4):
			_add_kick(buf, base + b * int(BEAT), float(big_amps[b]), rng)
		for s in [2, 6, 10]:
			_add_kick(buf, base + int(float(s) * SIXTEENTH), 0.42, rng, true)
		if not fill:
			_add_kick(buf, base + int(14.0 * SIXTEENTH), 0.38, rng, true)
		_add_snare(buf, base + int(4.0 * SIXTEENTH), 0.52, rng)
		_add_snare(buf, base + int(12.0 * SIXTEENTH), 0.56 if not fill else 0.30, rng)
		# 十六分音符战鼓跑动。
		var accent: Array = [0.40, 0.30, 0.36, 0.32, 0.42, 0.30, 0.34, 0.32]
		if fill:
			for s in range(0, 12):
				if s % 4 == 0:
					continue
				_add_tom(buf, base + int(float(s) * SIXTEENTH), float(accent[s % 8]) * 0.92, 138.0 - float(s % 4) * 11.0, rng)
			for f in range(4):
				_add_tom(buf, base + int(float(12 + f) * SIXTEENTH), 0.52 + 0.10 * float(f), 178.0 - 20.0 * float(f), rng)
		else:
			for s in range(16):
				if s % 4 == 0:
					continue
				_add_tom(buf, base + int(float(s) * SIXTEENTH), float(accent[s % 8]), 138.0 - float(s % 4) * 11.0, rng)
		# 十六分沙锤细浪。
		for s in range(16):
			_add_shaker(buf, base + int(float(s) * SIXTEENTH), 0.085 if s % 4 == 0 else 0.055, rng, s % 8 == 4)
		if bar % 4 == 0:
			_add_crash(buf, base, 0.36, rng)
		if bar == Synth.MUSIC_BARS - 1:
			_add_crash(buf, base + 3 * int(BEAT), 0.30, rng)


# ================================================================ Boss 激昂主奏
static func _add_bass_pulse(buf: PackedFloat32Array, start: int, freq_hz: float, amp: float) -> void:
	var n: int = int(0.17 * SR)
	var ph: float = 0.0
	var lp: float = 0.0
	for i in n:
		var t: float = float(i) / SR
		ph += TAU * freq_hz / SR
		var w: float = sin(ph) + 0.5 * sin(2.0 * ph) + 0.33 * sin(3.0 * ph) + 0.22 * sin(4.0 * ph) + 0.15 * sin(5.0 * ph)
		lp += (w - lp) * 0.30
		var env: float = minf(1.0, t / 0.004) * exp(-t * 9.5)
		env *= clampf((0.17 - t) / 0.025, 0.0, 1.0)
		_add(buf, start, i, lp * env * amp)


static func _add_lead_note(
	buf: PackedFloat32Array,
	start: int,
	dur_beats: float,
	midi: float,
	amp: float,
	rng: RandomNumberGenerator
) -> void:
	var freq: float = Synth.midi_hz(midi)
	var body: int = int(roundf(dur_beats * BEAT))
	var tail: int = int(0.17 * SR)
	var total: int = body + tail
	var attack: int = int(0.026 * SR)
	var fade: int = int(0.025 * SR)
	var vib_phase: float = rng.randf() * TAU
	var ph: float = 0.0
	var lp: float = 0.0
	var echo_delay: int = int(0.45 * SR)
	for i in total:
		var t: float = float(i) / SR
		var depth: float = 0.0065 * clampf((t - 0.06) / 0.13, 0.0, 1.0)
		var f: float = freq * (1.0 + depth * sin(TAU * 5.6 * t + vib_phase))
		ph += TAU * f / SR
		var w: float = sin(ph) + 0.50 * sin(2.0 * ph + 0.2) + 0.28 * sin(3.0 * ph + 0.4) + 0.15 * sin(4.0 * ph + 0.1)
		lp += (w - lp) * 0.66
		var env: float = 1.0
		if i < attack:
			env = 0.5 - 0.5 * cos(PI * float(i) / float(attack))
		if i > body:
			env *= exp(-float(i - body) / (0.055 * SR))
		var rem: int = total - i
		if rem < fade:
			env *= float(rem) / float(fade)
		var v: float = lp * env * amp
		_add(buf, start, i, v)
		_add(buf, start, i + echo_delay, v * 0.22)
		_add(buf, start, i + echo_delay * 2, v * 0.06)


static func _build_boss_lead(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	# 1) 奔涌的十六分音符低音固定音型：根音-根音-高八度-根音的“马蹄”律动。
	for c in range(CHORD_ROOTS.size()):
		var root: int = int(CHORD_ROOTS[c])
		var chord_start: int = c * CHORD_SAMPLES
		for step in range(32):
			if step % 16 == 15:
				continue
			var midi: float = float(root)
			if step % 4 == 2:
				midi += 12.0
			var amp: float = 0.50 if step % 4 == 0 else (0.38 if step % 4 == 2 else 0.30)
			_add_bass_pulse(buf, chord_start + int(float(step) * SIXTEENTH), Synth.midi_hz(midi), amp)
	# 2) 激昂主旋律：带延迟颤音与空谷回声，高音区在两轮里逐步推高。
	for nt in BOSS_MELODY:
		var start: int = int(roundf(float(nt[0]) * BEAT))
		var dur: float = float(nt[1])
		var midi: float = float(nt[2])
		var amp: float = 0.30 + 0.05 * clampf(dur / 1.5, 0.0, 1.0)
		_add_lead_note(buf, start, dur, midi, amp, rng)
