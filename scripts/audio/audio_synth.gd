extends RefCounted
## 孤刃长夜 · 代码合成音频的公共 DSP 工具
##
## 所有音乐与音效都在运行时由 GDScript 逐采样生成，不依赖任何音频资源文件。
## 音乐统一使用 24 kHz 单声道 PCM16（足够覆盖合成音色，并显著降低内存与生成耗时），
## 音效使用 44.1 kHz 单声道 PCM16 以保留拔刀、飞针等高频细节。

const SFX_RATE: int = 44100
const MUSIC_RATE: int = 24000
const MUSIC_BPM: float = 100.0
const MUSIC_BARS: int = 16
const MUSIC_BEATS_PER_BAR: int = 4
const MUSIC_BEAT_SAMPLES: int = 14400 # 24000 * 60 / 100
const MUSIC_LOOP_SAMPLES: int = 921600 # 16 小节 × 4 拍 × 14400 采样 = 38.4 秒
const SFX_PEAK: float = 0.88
const MUSIC_PEAK: float = 0.80


static func midi_hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


static func rng_for(key: String, salt: int = 0) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s:%d" % [key, salt]).hash()
	return rng


## 把浮点采样渲染成可供 AudioStreamPlayer 播放的 16-bit PCM WAV。
## loop=true 时不做首尾淡入淡出（音乐各层在渲染阶段已经做了循环包裹），
## 并设置 LOOP_FORWARD 供无缝循环。
static func to_wav(
	samples: PackedFloat32Array,
	mix_rate: int,
	loop: bool = false,
	peak: float = SFX_PEAK,
	edge_fade_in_s: float = 0.002,
	edge_fade_out_s: float = 0.012
) -> AudioStreamWAV:
	var count: int = samples.size()
	if count <= 0:
		return null
	var peak_value: float = 0.0
	for i in count:
		var a: float = absf(samples[i])
		if a > peak_value:
			peak_value = a
	var gain: float = 0.0
	if peak_value > 0.000001:
		gain = peak / peak_value
	if not loop:
		var fade_in_samples: int = mini(count, int(roundf(edge_fade_in_s * float(mix_rate))))
		var fade_out_samples: int = mini(count, int(roundf(edge_fade_out_s * float(mix_rate))))
		for i in fade_in_samples:
			samples[i] *= float(i) / float(maxi(1, fade_in_samples))
		for i in fade_out_samples:
			var k: int = fade_out_samples - 1 - i
			samples[count - fade_out_samples + i] *= float(k) / float(maxi(1, fade_out_samples))
	var bytes := PackedByteArray()
	bytes.resize(count * 2)
	for i in count:
		var v: float = clampf(samples[i] * gain, -1.0, 1.0)
		bytes.encode_s16(i * 2, int(roundf(v * 32767.0)))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = count
	return wav
