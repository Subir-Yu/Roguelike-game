extends RefCounted
## 孤刃长夜 · 多层配乐（全部运行时合成）
##
## 曲式：D 羽调式（中国五声音阶为主，辅以变宫/清角色彩），128 BPM，4/4，16 小节，30.0 秒无缝循环。
## 六条等长音轨共享同一时间轴，全部同时起播、永不重启，只改变各轨音量：
##   pad            —— 古琴散音/泛音 + 洞箫（软竹笛）长音 + 暖色铺底
##   pluck          —— 古筝主旋律 + 八分/十六分琶音 + 刮奏 + 摇指
##   bass           —— EDM 滚动贝斯（十六分律动、正拍侧链泵感）
##   combat_drums   —— EDM 四拍底鼓、反拍拍手、开镲/闭镲与梆子点缀
##   boss_drums     —— 中国大鼓、军鼓/拍手叠层、过门、噪声抬升与锣/镲重音
##   boss_lead      —— 竹笛主奏（叠音、颤音、倚音、回声）+ EDM 超级锯齿琶音
## 所有音符尾音都环绕写回循环开头，所以首尾没有空隙也没有爆音。

const Synth = preload("res://scripts/audio/audio_synth.gd")

const LAYER_ORDER: Array = ["pad", "pluck", "bass", "combat_drums", "boss_drums", "boss_lead"]
const LAYER_LABELS: Dictionary = {
	"pad": "古琴洞箫铺底",
	"pluck": "古筝主旋律与琶音",
	"bass": "EDM 滚动贝斯",
	"combat_drums": "EDM 四拍鼓组",
	"boss_drums": "大鼓重拍与过门",
	"boss_lead": "竹笛主奏与合成器琶音",
}

const SR: float = 24000.0
const BPM: float = 128.0
const BEAT: float = 11250.0        # 24000 * 60 / 128
const SIXTEENTH: float = 2812.5    # 十六分音符（采样），起点四舍五入到整数采样
const CHORD_SAMPLES: int = 90000   # 8 拍 = 2 小节
const LOOP_SAMPLES: int = 720000   # 16 小节 × 4 拍 × 11250 = 30.0 秒

# 每 2 小节一个和弦，共 8 个和弦（64 拍）；均为 6 个上行和弦音。
const CHORD_NOTES: Array = [
	[50, 57, 62, 65, 69, 74], # Dm：D3 A3 D4 F4 A4 D5
	[46, 53, 58, 62, 65, 70], # Bbmaj7：Bb2 F3 Bb3 D4 F4 Bb4
	[41, 48, 53, 57, 60, 65], # F：F2 C3 F3 A3 C4 F4
	[48, 55, 60, 64, 67, 72], # C：C3 G3 C4 E4 G4 C5
	[50, 57, 62, 65, 69, 74], # Dm：D3 A3 D4 F4 A4 D5
	[46, 53, 58, 62, 65, 70], # Bbmaj7：Bb2 F3 Bb3 D4 F4 Bb4
	[43, 50, 55, 58, 62, 67], # Gm7：G2 D3 G3 Bb3 D4 G4
	[45, 52, 57, 60, 62, 69], # A7sus4：A2 E3 A3 C4 D4 A4
]
const CHORD_ROOTS: Array = [38, 34, 41, 36, 38, 34, 43, 33] # 贝斯根音 D2 Bb1 F2 C2 D2 Bb1 G2 A1

# 古琴散音指法：[和弦内起始拍, 和弦音序号, 力度]
const GUQIN_PATTERN: Array = [
	[0.0, 0, 0.50], [1.0, 1, 0.28], [2.5, 3, 0.30],
	[4.0, 4, 0.27], [5.25, 2, 0.32], [6.75, 3, 0.26],
]

# 洞箫（软竹笛）长音：[起始拍, 时值(拍), MIDI 音高, 力度]
const XIAO_MELODY: Array = [
	[0.0, 2.2, 62, 0.20], [2.8, 2.0, 69, 0.18], [5.2, 2.3, 67, 0.17],
	[8.0, 2.2, 65, 0.20], [10.6, 2.0, 62, 0.17], [12.9, 2.3, 69, 0.18],
	[16.0, 2.2, 69, 0.20], [18.6, 2.0, 72, 0.18], [21.1, 2.4, 69, 0.17],
	[24.0, 2.2, 67, 0.20], [26.6, 2.0, 64, 0.18], [29.0, 2.4, 67, 0.17],
	[32.0, 2.2, 65, 0.20], [34.6, 2.0, 69, 0.18], [37.1, 2.3, 74, 0.18],
	[40.0, 2.2, 74, 0.20], [42.5, 2.0, 72, 0.18], [44.8, 2.4, 69, 0.17],
	[48.0, 2.2, 67, 0.20], [50.6, 2.0, 70, 0.18], [53.0, 2.4, 74, 0.17],
	[56.0, 2.0, 64, 0.20], [58.2, 2.0, 69, 0.18], [61.0, 1.6, 74, 0.17], [62.8, 1.1, 72, 0.16],
]

# 古筝主旋律：[起始拍, 时值(拍), MIDI 音高]
const GUZHENG_MELODY: Array = [
	# Dm
	[0.0, 0.5, 74], [0.5, 0.25, 77], [0.75, 0.25, 79], [1.0, 0.75, 81], [1.75, 0.25, 79], [2.0, 0.5, 77], [2.5, 0.5, 74], [3.0, 0.5, 72], [3.5, 0.5, 74],
	[4.0, 0.5, 77], [4.5, 0.25, 79], [4.75, 0.25, 81], [5.0, 0.75, 84], [5.75, 0.25, 81], [6.0, 0.5, 79], [6.5, 0.5, 77], [7.0, 0.85, 74],
	# Bb
	[8.0, 0.5, 77], [8.5, 0.5, 74], [9.0, 0.5, 77], [9.5, 0.25, 79], [9.75, 0.25, 81], [10.0, 0.75, 82], [10.75, 0.25, 81], [11.0, 0.5, 79], [11.5, 0.5, 77],
	[12.0, 0.5, 74], [12.5, 0.5, 77], [13.0, 0.5, 79], [13.5, 0.5, 81], [14.0, 0.5, 77], [14.5, 0.5, 74], [15.0, 0.75, 77],
	# F
	[16.0, 0.5, 81], [16.5, 0.25, 79], [16.75, 0.25, 81], [17.0, 0.75, 84], [17.75, 0.25, 81], [18.0, 0.5, 79], [18.5, 0.5, 81], [19.0, 0.5, 77], [19.5, 0.5, 79],
	[20.0, 0.5, 81], [20.5, 0.5, 84], [21.0, 0.75, 86], [21.75, 0.25, 84], [22.0, 0.5, 81], [22.5, 0.5, 79], [23.0, 0.5, 77], [23.5, 0.5, 79],
	# C
	[24.0, 0.5, 79], [24.5, 0.5, 76], [25.0, 0.5, 79], [25.5, 0.5, 84], [26.0, 0.75, 81], [26.75, 0.25, 79], [27.0, 0.5, 76], [27.5, 0.5, 79],
	[28.0, 0.5, 84], [28.5, 0.25, 81], [28.75, 0.25, 79], [29.0, 0.5, 76], [29.5, 0.5, 79], [30.0, 0.5, 81], [30.5, 0.5, 84], [31.0, 0.5, 86], [31.5, 0.5, 84],
	# Dm（高八度冲刺）
	[32.0, 0.5, 86], [32.5, 0.5, 81], [33.0, 0.5, 77], [33.5, 0.25, 79], [33.75, 0.25, 81], [34.0, 0.5, 74], [34.5, 0.5, 77], [35.0, 0.75, 81], [35.75, 0.25, 79],
	[36.0, 0.5, 77], [36.5, 0.5, 79], [37.0, 0.5, 81], [37.5, 0.5, 84], [38.0, 0.75, 86], [38.75, 0.25, 84], [39.0, 0.5, 81], [39.5, 0.5, 79],
	# Bb
	[40.0, 0.5, 82], [40.5, 0.5, 81], [41.0, 0.5, 77], [41.5, 0.5, 79], [42.0, 0.5, 81], [42.5, 0.5, 82], [43.0, 0.5, 84], [43.5, 0.5, 86],
	[44.0, 0.5, 84], [44.5, 0.5, 82], [45.0, 0.5, 81], [45.5, 0.5, 79], [46.0, 0.5, 77], [46.5, 0.5, 79], [47.0, 0.5, 81], [47.5, 0.5, 82],
	# Gm
	[48.0, 0.5, 79], [48.5, 0.5, 81], [49.0, 0.5, 82], [49.5, 0.5, 86], [50.0, 0.5, 84], [50.5, 0.5, 82], [51.0, 0.5, 81], [51.5, 0.5, 79],
	[52.0, 0.5, 82], [52.5, 0.5, 81], [53.0, 0.5, 79], [53.5, 0.5, 77], [54.0, 0.5, 79], [54.5, 0.5, 81], [55.0, 0.5, 82], [55.5, 0.5, 81],
	# A7sus4
	[56.0, 0.5, 81], [56.5, 0.5, 79], [57.0, 0.5, 76], [57.5, 0.5, 81], [58.0, 0.5, 84], [58.5, 0.5, 81], [59.0, 0.5, 79], [59.5, 0.5, 76],
	[60.0, 0.5, 81], [60.5, 0.5, 84], [61.0, 0.5, 88], [61.5, 0.5, 86], [62.0, 0.5, 84], [62.5, 0.5, 81], [63.0, 0.5, 79], [63.5, 0.5, 81],
]

# 竹笛主旋律：[起始拍, 时值(拍), MIDI 音高]
const DIZI_MELODY: Array = [
	# Dm
	[0.0, 1.0, 81], [1.0, 0.25, 84], [1.25, 0.75, 86], [2.0, 0.25, 84], [2.25, 0.5, 81], [2.75, 0.5, 79], [3.25, 0.6, 81],
	[4.0, 0.5, 77], [4.5, 0.5, 79], [5.0, 0.75, 81], [5.75, 0.25, 86], [6.0, 0.75, 84], [6.75, 0.9, 81],
	# Bb
	[8.0, 0.5, 77], [8.5, 0.5, 79], [9.0, 0.5, 81], [9.5, 0.5, 82], [10.0, 1.0, 86], [11.0, 0.5, 84], [11.5, 0.5, 82],
	[12.0, 0.75, 81], [12.75, 0.25, 79], [13.0, 0.75, 77], [13.75, 0.25, 79], [14.0, 0.5, 81], [14.5, 1.1, 77],
	# F
	[16.0, 0.75, 81], [16.75, 0.25, 84], [17.0, 0.75, 86], [17.75, 0.25, 84], [18.0, 0.75, 81], [18.75, 0.25, 79], [19.0, 0.75, 81], [19.75, 0.25, 84],
	[20.0, 1.0, 86], [21.0, 0.5, 89], [21.5, 0.5, 86], [22.0, 0.75, 84], [22.75, 0.25, 81], [23.0, 0.8, 79],
	# C
	[24.0, 0.5, 79], [24.5, 0.5, 81], [25.0, 0.75, 84], [25.75, 0.25, 81], [26.0, 0.75, 79], [26.75, 0.25, 76], [27.0, 0.75, 79], [27.75, 0.25, 81],
	[28.0, 0.75, 84], [28.75, 0.25, 86], [29.0, 0.75, 88], [29.75, 0.25, 86], [30.0, 0.5, 84], [30.5, 0.5, 81], [31.0, 0.75, 79],
	# Dm（副歌高潮）
	[32.0, 0.75, 86], [32.75, 0.25, 84], [33.0, 0.5, 81], [33.5, 0.5, 84], [34.0, 0.75, 86], [34.75, 0.25, 89], [35.0, 1.0, 86],
	[36.0, 0.5, 81], [36.5, 0.25, 84], [36.75, 0.25, 86], [37.0, 0.5, 84], [37.5, 0.5, 81], [38.0, 0.5, 79], [38.5, 0.5, 81], [39.0, 0.85, 86],
	# Bb
	[40.0, 0.75, 82], [40.75, 0.25, 81], [41.0, 0.5, 79], [41.5, 0.5, 81], [42.0, 0.5, 82], [42.5, 0.5, 84], [43.0, 1.0, 86],
	[44.0, 0.75, 89], [44.75, 0.25, 86], [45.0, 0.5, 84], [45.5, 0.5, 82], [46.0, 0.75, 81], [46.75, 0.25, 79], [47.0, 0.75, 81],
	# Gm
	[48.0, 0.5, 79], [48.5, 0.5, 82], [49.0, 0.75, 86], [49.75, 0.25, 84], [50.0, 0.5, 82], [50.5, 0.5, 81], [51.0, 0.75, 79], [51.75, 0.25, 81],
	[52.0, 0.5, 82], [52.5, 0.5, 84], [53.0, 0.75, 86], [53.75, 0.25, 89], [54.0, 0.5, 86], [54.5, 0.5, 84], [55.0, 0.8, 82],
	# A7sus4
	[56.0, 0.5, 81], [56.5, 0.5, 84], [57.0, 0.75, 88], [57.75, 0.25, 86], [58.0, 0.5, 84], [58.5, 0.5, 81], [59.0, 0.75, 79], [59.75, 0.25, 76],
	[60.0, 0.5, 81], [60.5, 0.5, 84], [61.0, 0.5, 86], [61.5, 0.5, 88], [62.0, 0.5, 86], [62.5, 0.5, 84], [63.0, 1.0, 81],
]

const DIZI_AMPS: Array = [1.0, 0.46, 0.30, 0.17, 0.09, 0.05]
const XIAO_AMPS: Array = [1.0, 0.26, 0.11, 0.04]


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


static func _beat_sample(beat: float) -> int:
	return int(roundf(beat * BEAT))


# ================================================================ 弹拨音色：古筝 / 古琴
## 用分数延迟反馈梳状（Karplus-Strong 的分数延迟实现）合成拨弦：
## 逐采样线性插值读取 D=SR/f 采样前的反馈，因此高音也保持准确音高；
## bright 控制拨片噪声亮度，click 为义甲触弦的瞬态；slur_cents 模拟古琴/古筝的绰注滑音。
static func _add_pluck(
	buf: PackedFloat32Array,
	start: int,
	midi: float,
	amp: float,
	rng: RandomNumberGenerator,
	ring_sec: float = 0.7,
	tau: float = 0.5,
	bright: float = 0.6,
	click: float = 0.15,
	slur_cents: float = 0.0,
	slur_time: float = 0.0
) -> void:
	var freq: float = Synth.midi_hz(midi)
	var base_delay: float = SR / freq
	var ring_len: int = int(ceil(base_delay)) + 6
	var delay_buf := PackedFloat32Array()
	delay_buf.resize(ring_len)
	var total: int = mini(int(roundf(ring_sec * SR)), int(3.2 * SR))
	if total <= 8:
		return
	var excite_len: int = mini(total, maxi(8, int(roundf(base_delay))))
	var decay: float = exp(-1.0 / (freq * maxf(tau, 0.02)))
	var fade_len: int = mini(total, int(0.022 * SR))
	var slur_len: int = int(slur_time * SR)
	var lp_ex: float = 0.0
	var lp_click: float = 0.0
	var excite := PackedFloat32Array()
	excite.resize(excite_len)
	var excite_mean: float = 0.0
	for i in excite_len:
		var noise: float = rng.randf() * 2.0 - 1.0
		lp_ex += (noise - lp_ex) * bright
		lp_click += (noise - lp_click) * 0.06
		var hp_click: float = noise - lp_click
		var e: float = lp_ex * 0.85 + hp_click * click * exp(-float(i) / (0.0018 * SR))
		# 单周期半余弦窗：去掉激励两端突变，拨弦更干净。
		e *= 0.5 - 0.5 * cos(PI * (float(i) + 0.5) / float(excite_len))
		excite[i] = e
		excite_mean += e
	excite_mean /= float(excite_len)
	for i in excite_len:
		excite[i] -= excite_mean
	# 反馈环内的直流跟踪器：否则高张力弦的直流分量会被 1/(1-decay) 放大，
	# 既吃掉归一化峰值预算，又让整轨混入听不见的次声/直流。
	var dc_state: float = 0.0
	var w: int = 0
	for i in total:
		var x: float = excite[i] if i < excite_len else 0.0
		var d: float = base_delay
		if slur_len > 0 and i < slur_len:
			var cents: float = slur_cents * (1.0 - float(i) / float(slur_len))
			d = base_delay / (1.0 + cents * 0.00057762)
		var p: float = float(w) - d
		if p < 0.0:
			p += float(ring_len)
		var i0: int = int(p)
		var frac: float = p - float(i0)
		var i1: int = i0 + 1
		if i1 >= ring_len:
			i1 = 0
		var delayed: float = delay_buf[i0] + (delay_buf[i1] - delay_buf[i0]) * frac
		dc_state += (delayed - dc_state) * 0.0015
		var y: float = x + decay * (delayed - dc_state)
		delay_buf[w] = y
		w += 1
		if w >= ring_len:
			w = 0
		var env: float = 1.0
		if i >= total - fade_len:
			var k: float = float(total - 1 - i) / float(fade_len)
			env = k * k * (3.0 - 2.0 * k)
		var idx: int = start + i
		if idx >= LOOP_SAMPLES:
			idx -= LOOP_SAMPLES
		buf[idx] += y * amp * env


# ================================================================ 竹笛 / 洞箫音色
## 加法合成：基频 + 5 个谐波（竹笛膜振动明亮、洞箫柔和），叠气声噪声、延迟颤音、
## 倚音（开头滑入）与指颤；竹笛带点八分/附点四分回声。
static func _add_bamboo(
	buf: PackedFloat32Array,
	start: int,
	dur_beats: float,
	midi: float,
	amp: float,
	rng: RandomNumberGenerator,
	soft: bool = false,
	grace_semitones: float = 0.0,
	trill_semitones: float = 0.0,
	echo: bool = true
) -> void:
	var freq: float = Synth.midi_hz(midi)
	var body: int = maxi(16, int(roundf(dur_beats * BEAT)))
	var attack: int = int((0.18 if soft else 0.014) * SR)
	var release: int = int((0.24 if soft else 0.040) * SR)
	var total: int = body + release
	var amps: Array = XIAO_AMPS if soft else DIZI_AMPS
	var count: int = amps.size()
	var breath_amp: float = 0.16 if soft else 0.10
	var vib_rate: float = 4.7 if soft else 5.7
	var vib_depth: float = 0.0045 if soft else 0.013
	var grace_len: int = 0 if grace_semitones == 0.0 else mini(total, int(0.045 * SR))
	var grace_mul: float = pow(2.0, grace_semitones / 12.0)
	var trill_mul: float = pow(2.0, trill_semitones / 12.0) - 1.0 if trill_semitones > 0.0 else 0.0
	var trill_start: int = int(float(body) * 0.40)
	var trill_end: int = int(float(body) * 0.86)
	var echo1: int = int(roundf(0.75 * BEAT))
	var echo2: int = int(roundf(1.5 * BEAT))
	var phase: float = 0.0
	var vib_phase: float = rng.randf() * TAU
	var nl: float = 0.0
	var base_step: float = TAU * freq / SR
	for i in total:
		var t: float = float(i) / SR
		var mul: float = 1.0
		if i < grace_len:
			var gpos: float = float(i) / float(grace_len)
			var glide: float = clampf((gpos - 0.72) / 0.28, 0.0, 1.0)
			mul *= 1.0 + (grace_mul - 1.0) * (1.0 - glide)
		if trill_mul > 0.0 and i >= trill_start and i < trill_end:
			var tw: float = 0.5 - 0.5 * cos(TAU * 11.5 * t)
			mul *= 1.0 + trill_mul * tw
		var vib_on: float = clampf(t / 0.12, 0.0, 1.0)
		mul *= 1.0 + vib_depth * vib_on * sin(vib_phase + TAU * vib_rate * t)
		phase += base_step * mul
		if phase >= TAU:
			phase -= TAU
		var s1: float = sin(phase)
		var c1: float = cos(phase)
		# 谐波用切比雪夫递推 sin(kφ)=2cosφ·sin((k-1)φ)-sin((k-2)φ)，减少每采样 sin 调用。
		var sp2: float = 0.0
		var sp1: float = s1
		var w: float = float(amps[0]) * s1
		for k in range(2, count + 1):
			var sc: float = 2.0 * c1 * sp1 - sp2
			w += float(amps[k - 1]) * sc
			sp2 = sp1
			sp1 = sc
		var white: float = rng.randf() * 2.0 - 1.0
		nl += (white - nl) * 0.40
		var breath: float = (white - nl) * breath_amp
		if not soft and t < 0.02:
			breath += white * exp(-t * 110.0) * 0.09
		var env: float = 1.0
		if i < attack:
			env = 0.5 - 0.5 * cos(PI * float(i) / float(attack))
		if i >= body:
			var r: float = float(i - body) / float(release)
			env *= 0.5 + 0.5 * cos(PI * clampf(r, 0.0, 1.0))
		var v: float = (w + breath) * env * amp
		_add(buf, start, i, v)
		if echo and not soft:
			_add(buf, start + echo1, i, v * 0.16)
			_add(buf, start + echo2, i, v * 0.045)


# ================================================================ 合成器 / 贝斯
## EDM 滚动贝斯：两把轻微失谐锯齿 + 正弦超低频，双极点低通包络与软饱和。
static func _add_edm_bass(
	buf: PackedFloat32Array,
	start: int,
	dur_sec: float,
	freq: float,
	amp: float,
	rng: RandomNumberGenerator,
	cut_from: float = 0.34,
	cut_to: float = 0.105,
	drive: float = 1.25
) -> void:
	var n: int = int(dur_sec * SR)
	if n <= 2:
		return
	var ph1: float = rng.randf()
	var ph2: float = rng.randf()
	var phs: float = 0.0
	var dt1: float = freq / SR
	var dt2: float = freq * 1.006 / SR
	var lp1: float = 0.0
	var lp2: float = 0.0
	var fade: int = mini(n, int(0.008 * SR))
	for i in n:
		var t: float = float(i) / SR
		ph1 += dt1
		if ph1 >= 1.0:
			ph1 -= 1.0
		ph2 += dt2
		if ph2 >= 1.0:
			ph2 -= 1.0
		var saw: float = (2.0 * ph1 - 1.0) + 0.7 * (2.0 * ph2 - 1.0)
		phs += dt1
		if phs >= 1.0:
			phs -= 1.0
		var sub: float = sin(TAU * phs)
		var c: float = cut_from + (cut_to - cut_from) * minf(1.0, t / 0.085)
		var raw: float = saw * 0.42 + sub * 0.82
		lp1 += (raw - lp1) * c
		lp2 += (lp1 - lp2) * c
		var env: float = minf(1.0, t / 0.002) * exp(-t * 4.2)
		var rem: int = n - i
		if rem < fade:
			env *= float(rem) / float(fade)
		var v: float = lp2 * env
		v = v / (1.0 + absf(v) * 0.7) * drive
		_add(buf, start, i, v * amp)


## EDM 拨弦合成器：PolyBLEP 抗混叠锯齿 ×2 微失谐，快速滤波包络。
static func _add_synth_pluck(
	buf: PackedFloat32Array,
	start: int,
	dur_sec: float,
	midi: float,
	amp: float,
	cut_peak: float = 0.42,
	detune: float = 0.006
) -> void:
	var n: int = int(dur_sec * SR)
	if n <= 2:
		return
	var freq: float = Synth.midi_hz(midi)
	var dt1: float = freq / SR
	var dt2: float = dt1 * (1.0 + detune)
	var ph1: float = 0.0
	var ph2: float = 0.31
	var lp1: float = 0.0
	var lp2: float = 0.0
	var fade: int = mini(n, int(0.012 * SR))
	for i in n:
		var t: float = float(i) / SR
		ph1 += dt1
		if ph1 >= 1.0:
			ph1 -= 1.0
		var s1: float = 2.0 * ph1 - 1.0
		if ph1 < dt1:
			var b1: float = ph1 / dt1
			s1 -= b1 + b1 - b1 * b1 - 1.0
		elif ph1 > 1.0 - dt1:
			var b2: float = (ph1 - 1.0) / dt1
			s1 -= b2 * b2 + b2 + b2 + 1.0
		ph2 += dt2
		if ph2 >= 1.0:
			ph2 -= 1.0
		var s2: float = 2.0 * ph2 - 1.0
		if ph2 < dt2:
			var b3: float = ph2 / dt2
			s2 -= b3 + b3 - b3 * b3 - 1.0
		elif ph2 > 1.0 - dt2:
			var b4: float = (ph2 - 1.0) / dt2
			s2 -= b4 * b4 + b4 + b4 + 1.0
		var raw: float = s1 + 0.72 * s2
		var c: float = clampf(cut_peak * (0.46 + 0.54 * exp(-t * 12.0)), 0.04, 0.9)
		lp1 += (raw - lp1) * c
		lp2 += (lp1 - lp2) * c
		var env: float = minf(1.0, t / 0.0015) * exp(-t * 6.5)
		var rem: int = n - i
		if rem < fade:
			env *= float(rem) / float(fade)
		_add(buf, start, i, lp2 * env * amp)


# ================================================================ 打击乐工具
static func _add_edm_kick(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator, tight: bool = false) -> void:
	var dur: float = 0.30 if tight else 0.38
	var n: int = int(dur * SR)
	var ph: float = 0.0
	var lp_clk: float = 0.0
	var decay_rate: float = 11.5 if tight else 8.6
	var f_span: float = 108.0 if tight else 148.0
	var fade: int = mini(n, int(0.03 * SR))
	for i in n:
		var t: float = float(i) / SR
		var f: float = 43.0 + f_span * exp(-t * 34.0) + 18.0 * exp(-t * 8.0)
		ph += TAU * f / SR
		var env: float = minf(1.0, t / 0.0012) * exp(-t * decay_rate)
		var body: float = sin(ph) * env + 0.22 * sin(ph * 2.0 + 0.3) * exp(-t * decay_rate * 2.2)
		var white: float = rng.randf() * 2.0 - 1.0
		lp_clk += (white - lp_clk) * 0.25
		var click: float = (white - lp_clk) * exp(-t * 190.0) * 0.35
		var v: float = body + click
		v = v / (1.0 + absf(v) * 0.35)
		var rem: int = n - i
		if rem < fade:
			v *= float(rem) / float(fade)
		_add(buf, start, i, v * amp)


static func _add_clap(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator) -> void:
	var n: int = int(0.27 * SR)
	var lp_a: float = 0.0
	var lp_b: float = 0.0
	var starts: Array = [0.0, 0.012, 0.026, 0.039]
	var amps: Array = [1.0, 0.85, 0.8, 0.78]
	var decays: Array = [150.0, 160.0, 150.0, 27.0]
	var fade: int = mini(n, int(0.02 * SR))
	for i in n:
		var t: float = float(i) / SR
		var white: float = rng.randf() * 2.0 - 1.0
		lp_a += (white - lp_a) * 0.42
		lp_b += (white - lp_b) * 0.06
		var band: float = lp_a - lp_b
		var env: float = 0.0
		for k in 4:
			var dt: float = t - float(starts[k])
			if dt >= 0.0:
				env += float(amps[k]) * exp(-dt * float(decays[k]))
		var body: float = sin(TAU * 185.0 * t) * exp(-t * 28.0) * 0.25
		var v: float = band * env * 1.35 + body
		var rem: int = n - i
		if rem < fade:
			v *= float(rem) / float(fade)
		_add(buf, start, i, v * amp)


static func _add_snare_edm(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator) -> void:
	var n: int = int(0.22 * SR)
	var lp_lo: float = 0.0
	var lp_hi: float = 0.0
	var ph: float = 0.0
	var fade: int = mini(n, int(0.02 * SR))
	for i in n:
		var t: float = float(i) / SR
		var white: float = rng.randf() * 2.0 - 1.0
		lp_lo += (white - lp_lo) * 0.08
		lp_hi += (white - lp_hi) * 0.58
		var band: float = lp_hi - lp_lo
		var f: float = 185.0 + 62.0 * exp(-t * 36.0)
		ph += TAU * f / SR
		var env: float = minf(1.0, t / 0.0012) * exp(-t * 24.0)
		var body: float = sin(ph) * exp(-t * 33.0) * 0.55
		var v: float = band * env * 1.15 + body
		var rem: int = n - i
		if rem < fade:
			v *= float(rem) / float(fade)
		_add(buf, start, i, v * amp)


static func _add_hat(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator, open: bool = false) -> void:
	var dur: float = 0.30 if open else 0.055
	var n: int = int(dur * SR)
	var lp: float = 0.0
	var ph1: float = 0.0
	var ph2: float = 0.0
	var fade: int = mini(n, int(0.01 * SR))
	for i in n:
		var t: float = float(i) / SR
		var white: float = rng.randf() * 2.0 - 1.0
		lp += (white - lp) * 0.20
		var hp: float = white - lp
		ph1 += TAU * 7400.0 / SR
		ph2 += TAU * 9700.0 / SR
		var metal: float = (sin(ph1) + 0.6 * sin(ph2)) * 0.05
		var env: float = minf(1.0, t / 0.001) * exp(-t * (10.5 if open else 62.0))
		var v: float = (hp + metal) * env
		var rem: int = n - i
		if rem < fade:
			v *= float(rem) / float(fade)
		_add(buf, start, i, v * amp)


static func _add_rim(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator) -> void:
	# 梆子/响木：两个固定高木腔共振 + 很短的敲击噪声。
	var n: int = int(0.075 * SR)
	for i in n:
		var t: float = float(i) / SR
		var v: float = (sin(TAU * 1900.0 * t) + 0.55 * sin(TAU * 2850.0 * t)) * exp(-t * 70.0)
		v += (rng.randf() * 2.0 - 1.0) * exp(-t * 130.0) * 0.5
		_add(buf, start, i, v * amp)


static func _add_crash(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator) -> void:
	var n: int = int(1.6 * SR)
	var lp: float = 0.0
	var fade: int = mini(n, int(0.06 * SR))
	for i in n:
		var t: float = float(i) / SR
		var white: float = rng.randf() * 2.0 - 1.0
		lp += (white - lp) * 0.10
		var hp: float = white - lp
		var env: float = minf(1.0, t / 0.004) * exp(-t * 3.6)
		var v: float = hp * env * 0.7
		v += sin(TAU * 210.0 * t) * exp(-t * 3.0) * 0.22 + sin(TAU * 317.0 * t) * exp(-t * 3.6) * 0.16
		var rem: int = n - i
		if rem < fade:
			v *= float(rem) / float(fade)
		_add(buf, start, i, v * amp)


static func _add_dagu(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator, pitch: float = 98.0) -> void:
	# 中国大鼓：皮膜音高下滑 + 鼓腔二次模态 + 鼓皮噪声。
	var n: int = int(0.40 * SR)
	var ph: float = 0.0
	var lp: float = 0.0
	var fade: int = mini(n, int(0.035 * SR))
	for i in n:
		var t: float = float(i) / SR
		var f: float = pitch * (1.0 + 0.50 * exp(-t * 30.0))
		ph += TAU * f / SR
		var env: float = minf(1.0, t / 0.0015) * exp(-t * 12.0)
		var white: float = rng.randf() * 2.0 - 1.0
		lp += (white - lp) * 0.10
		var body: float = sin(ph) * env + 0.32 * sin(ph * 1.52 + 0.4) * minf(1.0, t / 0.0015) * exp(-t * 18.0)
		var skin: float = lp * exp(-t * 55.0)
		var v: float = body + skin
		v = v / (1.0 + absf(v) * 0.35)
		var rem: int = n - i
		if rem < fade:
			v *= float(rem) / float(fade)
		_add(buf, start, i, v * amp)


static func _add_gong(buf: PackedFloat32Array, start: int, amp: float, rng: RandomNumberGenerator) -> void:
	var n: int = int(2.0 * SR)
	var base_f: float = 112.0
	var ratios: Array = [1.0, 1.47, 2.0, 2.68, 3.54, 4.41]
	var pamps: Array = [0.62, 0.50, 0.40, 0.30, 0.20, 0.12]
	var pdecays: Array = [2.0, 2.6, 3.2, 3.8, 4.6, 5.4]
	var phases: Array = []
	for k in ratios.size():
		phases.append(rng.randf() * TAU)
	var lp: float = 0.0
	var fade: int = mini(n, int(0.10 * SR))
	for i in n:
		var t: float = float(i) / SR
		var v: float = 0.0
		for k in ratios.size():
			v += float(pamps[k]) * sin(TAU * base_f * float(ratios[k]) * t + float(phases[k])) * exp(-t * float(pdecays[k]))
		var white: float = rng.randf() * 2.0 - 1.0
		lp += (white - lp) * 0.35
		v += (white - lp) * exp(-t * 5.0) * 0.22
		var env: float = minf(1.0, t / 0.008)
		var rem: int = n - i
		if rem < fade:
			env *= float(rem) / float(fade)
		_add(buf, start, i, v * env * amp)


static func _add_noise_riser(buf: PackedFloat32Array, start: int, dur_sec: float, amp: float, rng: RandomNumberGenerator) -> void:
	var n: int = int(dur_sec * SR)
	if n <= 4:
		return
	var lp: float = 0.0
	var ph: float = 0.0
	var fade: int = mini(n, int(0.012 * SR))
	for i in n:
		var p: float = float(i) / float(n)
		var white: float = rng.randf() * 2.0 - 1.0
		var c: float = 0.02 + 0.58 * p * p
		lp += (white - lp) * c
		var hp: float = white - lp
		var f: float = 180.0 * (1.0 + 3.5 * p * p)
		ph += TAU * f / SR
		var env: float = p * p
		var rem: int = n - i
		if rem < fade:
			env *= float(rem) / float(fade)
		_add(buf, start, i, (hp * 0.9 + sin(ph) * 0.16) * env * amp)


# ================================================================ 古琴 + 洞箫 + 暖色铺底
static func _add_pad_note(buf: PackedFloat32Array, start: int, midi: float, amp: float, rng: RandomNumberGenerator) -> void:
	var f: float = Synth.midi_hz(midi)
	var attack: int = int(0.55 * SR)
	var release: int = int(0.90 * SR)
	var total: int = CHORD_SAMPLES + release
	var p1: float = rng.randf() * TAU
	var p2: float = rng.randf() * TAU
	var p3: float = rng.randf() * TAU
	var lfo_p: float = rng.randf() * TAU
	var step: float = TAU * f / SR
	var dstep: float = TAU * f * 1.006 / SR
	var ph: float = 0.0
	var dph: float = p1
	for i in total:
		var t: float = float(i) / SR
		var env: float = 1.0
		if i < attack:
			env = 0.5 - 0.5 * cos(PI * float(i) / float(attack))
		if i > CHORD_SAMPLES:
			var r: float = float(i - CHORD_SAMPLES) / float(release)
			env *= 0.5 + 0.5 * cos(PI * clampf(r, 0.0, 1.0))
		ph += step
		dph += dstep
		var lfo: float = 0.88 + 0.12 * sin(TAU * 0.11 * t + lfo_p)
		var w: float = sin(ph) + 0.55 * sin(dph + 0.4) + 0.20 * sin(2.0 * ph + p2) + 0.09 * sin(3.0 * ph + p3)
		_add(buf, start, i, w * env * lfo * amp)


## 轻量 tanh 饱和：峰值不变，把较小信号抬起来（压缩层内动态），让鼓组/拨弦在
## 同样的峰值预算下更满、更有冲击力；drive 越大压缩越强（0 为直通）。
static func _saturate(buf: PackedFloat32Array, drive: float) -> void:
	if drive <= 0.0:
		return
	var peak: float = 0.0
	for v in buf:
		peak = maxf(peak, absf(v))
	if peak < 0.0001:
		return
	var norm: float = peak / tanh(drive)
	var k: float = drive / peak
	for i in range(buf.size()):
		buf[i] = tanh(buf[i] * k) * norm


static func _build_pad(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	for c in range(CHORD_NOTES.size()):
		var chord: Array = CHORD_NOTES[c]
		var base: int = c * CHORD_SAMPLES
		# 暖色铺底（中高频段，避免与贝斯、古琴低频打架）
		_add_pad_note(buf, base, float(chord[2]), 0.115, rng)
		_add_pad_note(buf, base, float(chord[4]), 0.100, rng)
		_add_pad_note(buf, base, float(chord[5]), 0.082, rng)
		# 古琴散音：低音区、长余韵、绰注滑音
		for k in range(GUQIN_PATTERN.size()):
			var step: Array = GUQIN_PATTERN[k]
			var note: float = float(chord[int(step[1])])
			var slur: float = -38.0 if k == 0 else (24.0 if k == 4 else (-18.0 if k == 2 else 0.0))
			_add_pluck(
				buf, base + _beat_sample(float(step[0])), note, float(step[2]) * 4.6, rng,
				2.15, 1.15, 0.24, 0.08, slur, 0.075
			)
		# 古琴泛音：轻如钟磬，落在和弦高音上
		_add_pluck(buf, base + _beat_sample(3.5), float(chord[5]), 0.345, rng, 1.4, 0.55, 0.55, 0.04)
		_add_pluck(buf, base + _beat_sample(7.5), float(chord[5]) + 12.0, 0.230, rng, 1.0, 0.38, 0.60, 0.02)
	# 洞箫长音线条（同时出现在主菜单与 Boss 战中，音色柔和、不抢竹笛主奏）
	for nt in XIAO_MELODY:
		_add_bamboo(buf, _beat_sample(float(nt[0])), float(nt[1]), float(nt[2]), float(nt[3]), rng, true, 0.0, 0.0, false)


# ================================================================ 古筝
static func _build_pluck(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	for c in range(CHORD_NOTES.size()):
		var chord: Array = CHORD_NOTES[c]
		var base_beat: float = float(c) * 8.0
		if c < 4:
			# 前半段：八分音符琶音，留出空间给古筝旋律与洞箫
			var pat: Array = [0, 2, 4, 3, 2, 4, 3, 5]
			for k in range(16):
				var step: int = k * 2
				var beat: float = base_beat + float(step) * 0.25
				var midi: float = float(chord[int(pat[k % 8])]) + 12.0
				var acc: float = 1.15 if step % 8 == 0 else (1.0 if step % 4 == 0 else 0.82)
				var amp: float = 0.30 * acc * rng.randf_range(0.90, 1.08)
				_add_pluck(buf, _beat_sample(beat), midi, amp, rng, 0.50, 0.30, 0.55, 0.10)
		else:
			# 后半段：十六分琶音 + 扫弦，古筝密度翻倍
			var pat2: Array = [0, 2, 4, 5, 4, 2, 3, 4, 0, 3, 5, 4, 3, 2, 4, 3]
			for k in range(32):
				var step: int = k
				var beat: float = base_beat + float(step) * 0.25
				var midi: float = float(chord[int(pat2[k % 16])]) + 12.0
				var acc: float = 1.15 if step % 8 == 0 else (1.0 if step % 4 == 0 else 0.80)
				var amp: float = 0.38 * acc * rng.randf_range(0.90, 1.08)
				_add_pluck(buf, _beat_sample(beat), midi, amp, rng, 0.42, 0.26, 0.52, 0.10)
			# 每两小节起始的扫弦（提气）
			var strum_base: int = _beat_sample(base_beat)
			for j in range(4):
				_add_pluck(
					buf, strum_base + int(roundf(float(j) * 0.026 * BEAT)), float(chord[j]) + 12.0,
					0.22, rng, 0.95, 0.55, 0.55, 0.08
				)
	# 古筝主旋律（八分/十六分穿插，句尾摇指）
	for idx in range(GUZHENG_MELODY.size()):
		var nt: Array = GUZHENG_MELODY[idx]
		var beat: float = float(nt[0])
		var dur: float = float(nt[1])
		var midi: float = float(nt[2])
		var on_beat: bool = absf(beat - roundf(beat)) < 0.02
		var amp: float = 0.44 * (1.10 if on_beat else 0.92) * rng.randf_range(0.94, 1.05)
		var phrase_pos: float = fmod(beat, 8.0)
		var phrase_end: bool = dur >= 0.70 or phrase_pos + dur >= 7.35
		if beat >= 32.0 and phrase_end:
			# 摇指：句尾长音用 32 分音符连续快拨，产生古筝特有的颗粒光泽
			var trem_count: int = maxi(2, int(floor(dur * 8.0)))
			for j in range(trem_count):
				var ta: float = amp * (0.62 + 0.36 * (1.0 - float(j) / float(trem_count))) * rng.randf_range(0.90, 1.05)
				_add_pluck(buf, _beat_sample(beat + float(j) * 0.125), midi, ta, rng, 0.26, 0.22, 0.64, 0.07)
		else:
			_add_pluck(buf, _beat_sample(beat), midi, amp, rng, 0.85, 0.55, 0.66, 0.11)
		# 低八度加厚：前半段只在每 4 拍/小节头，后半段每拍都加
		var double_here: bool = (fmod(beat, 4.0) < 0.02) or (beat >= 32.0 and on_beat)
		if double_here:
			_add_pluck(buf, _beat_sample(beat), midi - 12.0, amp * 0.36, rng, 0.62, 0.42, 0.50, 0.05)
	# 刮奏：第 8 小节末与第 16 小节末上行扫过 D 羽五声音阶，推入高潮与循环点
	for g in range(2):
		var gliss_start: float = 31.0 if g == 0 else 63.05
		var scale: Array = [62, 65, 67, 69, 72, 74, 77, 79, 81, 84, 86]
		for j in range(scale.size()):
			var ga: float = 0.16 + 0.02 * float(j)
			_add_pluck(buf, _beat_sample(gliss_start + float(j) * 0.07), float(scale[j]), ga, rng, 0.45, 0.30, 0.68, 0.09)
	_saturate(buf, 0.8)


# ================================================================ EDM 滚动贝斯
static func _build_bass(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var beat_sec: float = 60.0 / BPM
	for c in range(CHORD_ROOTS.size()):
		var root: int = int(CHORD_ROOTS[c])
		for bar in range(2):
			for step in range(16):
				var beat: float = float(c) * 8.0 + float(bar) * 4.0 + float(step) * 0.25
				var midi: float = float(root)
				if step % 8 == 6:
					midi += 12.0
				elif c >= 4 and step % 8 == 6:
					midi += 12.0
				if c >= 2 and step == 14:
					midi += 12.0
				if c >= 4 and step == 11:
					midi += 7.0
				var acc: float = 0.56 if step % 4 == 0 else (1.0 if step % 4 == 2 else 0.70)
				var amp: float = 0.50 * acc * rng.randf_range(0.95, 1.03)
				_add_edm_bass(buf, _beat_sample(beat), 0.23 * beat_sec, Synth.midi_hz(midi), amp, rng)


# ================================================================ EDM 四拍鼓组（Boss 时的基础律动）
static func _build_combat_drums(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	for bar in range(Synth.MUSIC_BARS):
		var bar_beat: float = float(bar) * 4.0
		# 四拍底鼓：EDM 的“心跳”（略收底鼓峰值，给拍手与镲片留出中高频）
		for b in range(4):
			_add_edm_kick(buf, _beat_sample(bar_beat + float(b)), 0.82 if b == 0 else 0.74, rng)
		# 二、四拍拍手
		_add_clap(buf, _beat_sample(bar_beat + 1.0), 0.86, rng)
		_add_clap(buf, _beat_sample(bar_beat + 3.0), 0.90, rng)
		# 薄军鼓叠在拍手上，增加中高频的敲击感
		_add_snare_edm(buf, _beat_sample(bar_beat + 1.0), 0.34, rng)
		_add_snare_edm(buf, _beat_sample(bar_beat + 3.0), 0.38, rng)
		# 十六分踩镲；每拍反拍（2、6、10、14）开镲
		for step in range(16):
			var pos: int = _beat_sample(bar_beat + float(step) * 0.25)
			if step % 4 == 2:
				_add_hat(buf, pos, 0.54, rng, true)
			else:
				_add_hat(buf, pos, 0.25 if step % 2 == 0 else 0.13, rng, false)
		# 梆子/响木落在切分十六分上，保留中国戏曲锣鼓的骨架
		for s in [3, 7, 11, 15]:
			_add_rim(buf, _beat_sample(bar_beat + float(s) * 0.25), 0.32 if s % 8 == 3 else 0.21, rng)
		if bar == 0 or bar == 8:
			_add_crash(buf, _beat_sample(bar_beat), 0.34, rng)
		# 每 4 小节最后一拍前半加一个切分底鼓，衔接过门
		if bar % 4 == 3:
			_add_edm_kick(buf, _beat_sample(bar_beat + 3.5), 0.40, rng, true)
	_saturate(buf, 1.2)


# ================================================================ Boss 大鼓重拍 / 过门 / 锣镲
static func _build_boss_drums(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	for bar in range(Synth.MUSIC_BARS):
		var bar_beat: float = float(bar) * 4.0
		var dagu_steps: Array
		if bar % 2 == 0:
			dagu_steps = [[0, 0.54, 112.0], [3, 0.36, 136.0], [6, 0.45, 120.0], [8, 0.42, 110.0], [11, 0.37, 142.0], [14, 0.43, 124.0]]
		else:
			dagu_steps = [[0, 0.50, 112.0], [2, 0.32, 132.0], [4, 0.42, 118.0], [7, 0.40, 134.0], [10, 0.35, 144.0], [12, 0.39, 114.0], [15, 0.37, 128.0]]
		for d in dagu_steps:
			_add_dagu(buf, _beat_sample(bar_beat + float(d[0]) * 0.25), float(d[1]), rng, float(d[2]))
		# 军鼓叠在拍手之上，强化二、四拍
		_add_snare_edm(buf, _beat_sample(bar_beat + 1.0), 0.90, rng)
		_add_snare_edm(buf, _beat_sample(bar_beat + 3.0), 0.94, rng)
		# 后半段加入十六分鬼音军鼓与 32 分装饰，能量再抬一档
		if bar >= 8:
			for s in range(16):
				if s % 4 == 3:
					_add_snare_edm(buf, _beat_sample(bar_beat + float(s) * 0.25), 0.25, rng)
			for g in range(4):
				_add_snare_edm(buf, _beat_sample(bar_beat + 0.5 + float(g)), 0.12, rng)
		if bar % 4 == 0:
			_add_crash(buf, _beat_sample(bar_beat), 0.34 if (bar == 0 or bar == 8) else 0.24, rng)
		if bar == 0 or bar == 8:
			_add_gong(buf, _beat_sample(bar_beat), 0.30 if bar == 0 else 0.23, rng)
		# 每 4 小节最后一拍：大鼓/军鼓 32 分过门 + 噪声上扬
		if bar % 4 == 3:
			for f in range(8):
				var pos: int = _beat_sample(bar_beat + 3.0 + float(f) * 0.125)
				if f % 2 == 0:
					_add_snare_edm(buf, pos, 0.36 + 0.035 * float(f), rng)
				else:
					_add_dagu(buf, pos, 0.22 + 0.028 * float(f), rng, 142.0 + float(f) * 4.0)
			if bar == 7:
				_add_noise_riser(buf, _beat_sample(bar_beat + 3.0), BEAT / SR, 0.24, rng)
			elif bar == 15:
				_add_noise_riser(buf, _beat_sample(bar_beat + 2.0), 2.0 * BEAT / SR, 0.32, rng)
	_saturate(buf, 1.2)


# ================================================================ 竹笛主奏 + EDM 琶音
static func _upper_scale_step(midi: float) -> float:
	# D 自然小调/羽调式的上行邻音：优先 +2 半音，否则 +3，再否则 +1。
	var pc: int = int(roundf(midi)) % 12
	var allowed: Array = [2, 4, 5, 7, 9, 10, 0] # D E F G A Bb C
	for cand in [2, 3, 1]:
		if allowed.has((pc + int(cand)) % 12):
			return float(cand)
	return 0.0


static func _build_boss_lead(buf: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	# 1) 竹笛主旋律：叠音、倚音、指颤与回声
	for idx in range(DIZI_MELODY.size()):
		var nt: Array = DIZI_MELODY[idx]
		var beat: float = float(nt[0])
		var dur: float = float(nt[1])
		var midi: float = float(nt[2])
		var grace: float = 0.0
		var trill: float = 0.0
		if beat >= 32.0:
			if idx % 5 == 0:
				grace = _upper_scale_step(midi)
			if dur >= 0.75 and idx % 4 == 1:
				trill = _upper_scale_step(midi)
		elif idx % 7 == 2:
			grace = _upper_scale_step(midi)
		var amp: float = 0.36 + 0.04 * clampf(dur / 1.2, 0.0, 1.0) + (0.03 if beat >= 32.0 else 0.0)
		_add_bamboo(buf, _beat_sample(beat), dur, midi, amp, rng, false, grace, trill, true)
	# 2) EDM 合成器琶音：前半段八分音符铺陈，后半段十六分音符冲刺
	for c in range(CHORD_NOTES.size()):
		var chord: Array = CHORD_NOTES[c]
		var base_beat: float = float(c) * 8.0
		if c < 4:
			var pat_a: Array = [0, 2, 4, 3, 2, 4, 5, 3]
			for k in range(16):
				var step: int = k * 2
				var beat: float = base_beat + float(step) * 0.25
				var midi: float = float(chord[int(pat_a[k % 8])]) + 12.0
				var side: float = 0.55 if step % 4 == 0 else (1.0 if step % 4 == 2 else 0.80)
				_add_synth_pluck(buf, _beat_sample(beat), 0.24, midi, 0.80 * side * rng.randf_range(0.94, 1.04), 0.34, 0.005)
		else:
			var pat_b: Array = [0, 3, 5, 4, 2, 3, 5, 4, 1, 2, 4, 5, 3, 4, 2, 3]
			for k in range(32):
				var step: int = k
				var beat: float = base_beat + float(step) * 0.25
				var midi: float = float(chord[int(pat_b[k % 16])]) + 12.0
				var side: float = 0.50 if step % 4 == 0 else (1.0 if step % 4 == 2 else 0.80)
				_add_synth_pluck(buf, _beat_sample(beat), 0.155, midi, 1.05 * side * rng.randf_range(0.94, 1.04), 0.44, 0.006)
	_saturate(buf, 0.8)
