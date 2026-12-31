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
	"thunder_seal": "weapon_thunder_seal",
	"flame_talisman": "weapon_flame_talisman",
	"bamboo_swords": "weapon_bamboo_swords",
	"peach_boomerang": "weapon_peach_boomerang",
	"moon_eclipse": "weapon_moon_eclipse",
	"pear_storm": "weapon_pear_storm",
	"moon_singularity": "weapon_moon_singularity",
	"venom_abyss": "weapon_venom_abyss",
	"thunder_punish": "weapon_thunder_punish",
	"sun_blaze": "weapon_sun_blaze",
	"bamboo_domain": "weapon_bamboo_domain",
	"blossom_gale": "weapon_blossom_gale",
	"blood_blade": "weapon_blood_blade",
	"coin_darts": "weapon_coin_darts",
	"blood_river": "weapon_blood_river",
	"money_storm": "weapon_money_storm",
	"war_hammer": "weapon_war_hammer",
	"earth_breaker": "weapon_earth_breaker",
	"twin_fangs": "weapon_twin_fangs",
	"phantom_reapers": "weapon_phantom_reapers",
}

const FOOTSTEP_SFX: Array = ["footstep_a", "footstep_b"]

## label 用于调试与音效预览说明；volume_db 为峰值归一化后的相对响度。
const SFX: Dictionary = {
	"weapon_moon_slash": {"label": "残月斩", "volume_db": -5.0},
	"weapon_pear_rain": {"label": "梨花针", "volume_db": -5.5},
	"weapon_moon_ring": {"label": "月环", "volume_db": -5.0},
	"weapon_gourd_venom": {"label": "毒葫芦", "volume_db": -5.5},
	"weapon_thunder_seal": {"label": "雷符", "volume_db": -4.5},
	"weapon_flame_talisman": {"label": "烈焰符", "volume_db": -4.5},
	"weapon_bamboo_swords": {"label": "青竹剑", "volume_db": -5.5},
	"weapon_peach_boomerang": {"label": "桃花飞旋镖", "volume_db": -6.0},
	"weapon_moon_eclipse": {"label": "月蚀", "volume_db": -2.5},
	"weapon_pear_storm": {"label": "梨花暴雨", "volume_db": -3.5},
	"weapon_moon_singularity": {"label": "月之奇点", "volume_db": -2.5},
	"weapon_venom_abyss": {"label": "毒渊", "volume_db": -3.5},
	"weapon_thunder_punish": {"label": "天雷诛罚", "volume_db": -2.0},
	"weapon_sun_blaze": {"label": "大日金焰", "volume_db": -2.0},
	"weapon_bamboo_domain": {"label": "万竹剑域", "volume_db": -3.0},
	"weapon_blossom_gale": {"label": "落英花信", "volume_db": -4.0},
	"weapon_blood_blade": {"label": "血饮刀", "volume_db": -5.5},
	"weapon_coin_darts": {"label": "铜钱镖", "volume_db": -6.0},
	"weapon_blood_river": {"label": "血河", "volume_db": -2.5},
	"weapon_money_storm": {"label": "钱通神", "volume_db": -3.0},
	"weapon_war_hammer": {"label": "镇岳锤", "volume_db": -4.0},
	"weapon_earth_breaker": {"label": "崩天巨锤", "volume_db": -3.0},
	"weapon_twin_fangs": {"label": "追魂双匕", "volume_db": -6.0},
	"weapon_phantom_reapers": {"label": "无影双绝", "volume_db": -5.0},
	"footstep_a": {"label": "足音·甲", "volume_db": -22.0},
	"footstep_b": {"label": "足音·乙", "volume_db": -22.0},
	"enemy_hit": {"label": "命中", "volume_db": -12.0},
	"enemy_die": {"label": "敌亡", "volume_db": -10.0},
	"enemy_cast": {"label": "血刃术", "volume_db": -11.0},
	"player_hurt": {"label": "受伤", "volume_db": -3.5},
	"player_die": {"label": "陨落", "volume_db": -2.0},
	"pickup_xp": {"label": "拾取修为", "volume_db": -16.0},
	"pickup_heal": {"label": "拾取回春", "volume_db": -8.0},
	"pickup_magnet": {"label": "拾取聚灵符", "volume_db": -7.0},
	"level_up": {"label": "境界突破", "volume_db": -5.0},
	"upgrade_pick": {"label": "择取秘技", "volume_db": -8.0},
	"ultimate_ready": {"label": "孤月斩就绪", "volume_db": -7.0},
	"ultimate_cast": {"label": "孤月斩", "volume_db": -0.5},
	"ultimate_sunfire": {"label": "赤霄敕", "volume_db": -0.5},
	"ultimate_myriad": {"label": "万剑归宗", "volume_db": -0.5},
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
		"weapon_thunder_seal": samples = _weapon_thunder_seal(rng)
		"weapon_flame_talisman": samples = _weapon_flame_talisman(rng)
		"weapon_bamboo_swords": samples = _weapon_bamboo_swords(rng)
		"weapon_peach_boomerang": samples = _weapon_peach_boomerang(rng)
		"weapon_moon_eclipse": samples = _weapon_moon_eclipse(rng)
		"weapon_pear_storm": samples = _weapon_pear_storm(rng)
		"weapon_moon_singularity": samples = _weapon_moon_singularity(rng)
		"weapon_venom_abyss": samples = _weapon_venom_abyss(rng)
		"weapon_thunder_punish": samples = _weapon_thunder_punish(rng)
		"weapon_sun_blaze": samples = _weapon_sun_blaze(rng)
		"weapon_bamboo_domain": samples = _weapon_bamboo_domain(rng)
		"weapon_blossom_gale": samples = _weapon_blossom_gale(rng)
		"weapon_blood_blade": samples = _weapon_blood_blade(rng)
		"weapon_coin_darts": samples = _weapon_coin_darts(rng)
		"weapon_blood_river": samples = _weapon_blood_river(rng)
		"weapon_money_storm": samples = _weapon_money_storm(rng)
		"weapon_war_hammer": samples = _weapon_war_hammer(rng)
		"weapon_earth_breaker": samples = _weapon_earth_breaker(rng)
		"weapon_twin_fangs": samples = _weapon_twin_fangs(rng)
		"weapon_phantom_reapers": samples = _weapon_phantom_reapers(rng)
		"footstep_a": samples = _footstep(rng, 0)
		"footstep_b": samples = _footstep(rng, 1)
		"enemy_hit": samples = _enemy_hit(rng)
		"enemy_die": samples = _enemy_die(rng)
		"enemy_cast": samples = _enemy_cast(rng)
		"player_hurt": samples = _player_hurt(rng)
		"player_die": samples = _player_die(rng)
		"pickup_xp": samples = _pickup_xp(rng)
		"pickup_heal": samples = _pickup_heal(rng)
		"pickup_magnet": samples = _pickup_magnet(rng)
		"level_up": samples = _level_up(rng)
		"upgrade_pick": samples = _upgrade_pick(rng)
		"ultimate_ready": samples = _ultimate_ready(rng)
		"ultimate_cast": samples = _ultimate_cast(rng)
		"ultimate_sunfire": samples = _ultimate_sunfire(rng)
		"ultimate_myriad": samples = _ultimate_myriad(rng)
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


## 在缓冲区的指定起点叠加一组带指数衰减的泛音：[频率Hz, 振幅, 衰减率]。
## 末尾做短淡出，避免事件在残余振幅处被硬截断。
static func _stamp_partials(buf: PackedFloat32Array, start_s: float, dur_s: float, attack_s: float, partials: Array) -> void:
	var sr: float = float(Synth.SFX_RATE)
	var i0: int = maxi(0, int(roundf(start_s * sr)))
	var total: int = maxi(1, int(roundf(dur_s * sr)))
	var fade: int = maxi(1, int(roundf(0.012 * sr)))
	var atk: float = maxf(0.0005, attack_s)
	for k in total:
		var i: int = i0 + k
		if i >= buf.size():
			break
		var lt: float = float(k) / sr
		var env: float = minf(1.0, lt / atk) * minf(1.0, float(total - k) / float(fade))
		var v: float = 0.0
		for pd in partials:
			v += float(pd[1]) * exp(-lt * float(pd[2])) * sin(TAU * float(pd[0]) * lt)
		buf[i] += v * env


## 雷符：纸面炸开一声极短的引雷脆爆，电弧自高向低啸叫着游走，远端再回闪一道细雷。
static func _weapon_thunder_seal(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.58)
	var hp := 0.0
	var ph := 0.0
	var ph2 := 0.0
	var ph_sub := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		hp += (n - hp) * 0.62
		var bright: float = n - hp
		# 引雷初爆
		var v: float = bright * minf(1.0, t / 0.0006) * exp(-t * 78.0) * 1.15
		# 主电弧：带抖动调频的下行锯齿群
		var f: float = 190.0 + 1750.0 * exp(-t * 11.0)
		ph += TAU * f * (1.0 + 0.08 * sin(TAU * 93.0 * t)) / sr
		var env_arc: float = minf(1.0, t / 0.004) * exp(-t * 8.5)
		var am: float = 0.58 + 0.42 * sin(TAU * 71.0 * t)
		v += (sin(ph) + 0.42 * sin(ph * 2.0) + 0.3 * sin(ph * 3.0) + 0.18 * sin(ph * 5.0)) * env_arc * am * 0.46
		# 游走电火花
		v += bright * minf(1.0, t / 0.02) * exp(-t * 9.0) * (0.5 + 0.5 * sin(TAU * 43.0 * t)) * 0.24
		# 低频落地感
		ph_sub += TAU * (52.0 + 120.0 * exp(-t * 30.0)) / sr
		v += sin(ph_sub) * minf(1.0, t / 0.003) * exp(-t * 16.0) * 0.55
		# 远端回闪：更短更尖的第二道电弧
		var lt: float = t - 0.085
		if lt >= 0.0 and lt < 0.16:
			ph2 += TAU * (420.0 + 2900.0 * exp(-lt * 15.0)) / sr
			v += sin(ph2) * minf(1.0, lt / 0.002) * exp(-lt * 26.0) * 0.36
			v += bright * minf(1.0, lt / 0.001) * exp(-lt * 58.0) * 0.5
		buf[i] = v
	return buf


## 烈焰符：符纸“呼”地起燃，暖噪托着一声下沉的爆符闷响，火舌间不断炸开细碎噼啪。
static func _weapon_flame_talisman(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.72)
	var lp_hi := 0.0
	var lp_lo := 0.0
	var lp_warm := 0.0
	var ph_sub := 0.0
	var ph_roar := 0.0
	var pop := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		var fc: float
		if t < 0.07:
			fc = lerpf(320.0, 2900.0, clampf(t / 0.07, 0.0, 1.0))
		else:
			fc = lerpf(2900.0, 700.0, clampf((t - 0.07) / 0.55, 0.0, 1.0))
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.9)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 140.0 / sr), 0.01, 0.9)
		var band: float = lp_hi - lp_lo
		var env_fire: float = minf(1.0, t / 0.028) * exp(-t * 4.6)
		var v: float = band * env_fire * 1.5
		# 符纸起燃的暖噪
		lp_warm += (n - lp_warm) * 0.09
		v += lp_warm * minf(1.0, t / 0.012) * exp(-t * 9.0) * 0.9
		# 火焰低频轰鸣
		ph_roar += TAU * (58.0 + 36.0 * exp(-t * 9.0)) / sr
		v += (sin(ph_roar) + 0.3 * sin(ph_roar * 2.0)) * minf(1.0, t / 0.02) * exp(-t * 5.8) * (0.72 + 0.28 * sin(TAU * 26.0 * t)) * 0.62
		# 爆符瞬间的低频下潜
		var lt: float = t - 0.055
		if lt >= 0.0:
			ph_sub += TAU * (46.0 + 110.0 * exp(-lt * 22.0)) / sr
			v += sin(ph_sub) * minf(1.0, lt / 0.004) * exp(-lt * 10.0) * 0.7
		# 爆开的符纸脆裂声：随机小爆点
		pop *= 0.9965
		if t > 0.03 and rng.randf() < 0.028 and pop < 0.55:
			pop = 1.0
		v += (n - lp_warm) * pop * 0.5
		buf[i] = v
	return buf


## 青竹剑：四柄青竹剑错落相击——空心的木腔泛音、短促的竹节脆裂，以及剑身清越的余鸣。
static func _weapon_bamboo_swords(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.66)
	var starts: Array = [0.0, 0.068, 0.138, 0.212]
	var bases: Array = [452.0, 512.0, 478.0, 566.0]
	var rings: Array = [2380.0, 2710.0, 2950.0, 3260.0]
	for k in range(starts.size()):
		var b: float = float(bases[k])
		var rg: float = float(rings[k])
		_stamp_partials(buf, float(starts[k]), 0.43, 0.0025, [
			[b, 0.52, 21.0], [b * 2.02, 0.3, 27.0], [b * 3.94, 0.2, 34.0],
			[b * 6.36, 0.11, 47.0], [rg, 0.16, 8.0], [rg * 1.48, 0.08, 10.5],
		])
	var hp := 0.0
	var lp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		hp += (n - hp) * 0.62
		lp += (n - lp) * 0.22
		var click: float = 0.0
		for k in range(starts.size()):
			var lt: float = t - float(starts[k])
			if lt >= 0.0:
				click += (0.85 + 0.08 * float(k)) * minf(1.0, lt / 0.0007) * exp(-lt * 88.0)
		buf[i] += (n - hp) * click * 0.7 + lp * click * 1.5
	return buf


## 桃花回旋镖：去程与回程两次掠过，中段转速最高的哨音、桃木旋刃的扑动与归手时的一记脆响。
static func _weapon_peach_boomerang(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.86)
	_stamp_partials(buf, 0.795, 0.14, 0.0015, [[1568.0, 0.2, 42.0], [2352.0, 0.12, 55.0], [880.0, 0.16, 28.0]])
	var lp_hi := 0.0
	var lp_lo := 0.0
	var hp := 0.0
	var ph_wh := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		# 飞出去再旋回来的轨迹：中段最快、最高
		var sweep: float = sin(PI * clampf(t / 0.82, 0.0, 1.0))
		var fc: float = 380.0 + 1500.0 * sweep
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.92)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 130.0 / sr), 0.01, 0.9)
		var band: float = lp_hi - lp_lo
		var env: float = minf(1.0, t / 0.03) * pow(maxf(0.0, sweep), 0.75)
		# 两次掠过的风压峰值（去程与回程）
		var pass_amp: float = 0.55 + 0.45 * exp(-pow((t - 0.18) / 0.12, 2.0)) + 0.30 * exp(-pow((t - 0.55) / 0.11, 2.0))
		var v: float = band * env * pass_amp * 1.35
		# 桃木旋刃的哨音
		ph_wh += TAU * (250.0 + 660.0 * sweep) / sr
		v += (sin(ph_wh) + 0.3 * sin(ph_wh * 2.0)) * minf(1.0, t / 0.02) * pow(maxf(0.0, sweep), 0.9) * (0.72 + 0.28 * sin(TAU * 14.5 * t)) * 0.23
		# 木刃翻转的低频扑动
		var pulse: float = pow(maxf(0.0, sin(TAU * 7.2 * t)), 3.0)
		v += sin(TAU * 94.0 * t) * pulse * env * 0.42
		hp += (n - hp) * 0.6
		v += (n - hp) * env * pass_amp * 0.10
		buf[i] = v
	return buf


## 月蚀（残月斩进化）：吞月前的暗流倒吸，月中时刻暗潮低音沉沉下坠，蚀刃横扫，
## 随后是一口慢衰减的幽暗铜钟泛音与不散的隆隆余震。
static func _weapon_moon_eclipse(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(1.55)
	var hit_t := 0.16
	_stamp_partials(buf, hit_t, 1.37, 0.012, [
		[65.41, 0.42, 1.5], [98.0, 0.34, 1.8], [130.81, 0.3, 2.0], [196.0, 0.26, 2.3],
		[261.63, 0.22, 2.6], [392.0, 0.18, 3.0], [587.33, 0.14, 3.5], [880.0, 0.11, 4.2],
		[1318.51, 0.08, 5.2], [1975.53, 0.05, 6.5],
	])
	var lp_hi := 0.0
	var lp_lo := 0.0
	var hp := 0.0
	var ph_sub := 0.0
	var ph_swell := 0.0
	var ph_blade := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		var v: float = 0.0
		var fc: float
		if t < hit_t:
			var pre: float = t / hit_t
			fc = lerpf(140.0, 2600.0, pre * pre)
			# 吞月前奏：倒吸的暗流与上行气旋
			ph_swell += TAU * lerpf(34.0, 72.0, pre) / sr
			v += sin(ph_swell) * pre * 0.42
		else:
			fc = lerpf(2600.0, 520.0, clampf((t - hit_t) / 1.2, 0.0, 1.0))
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.93)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 120.0 / sr), 0.01, 0.9)
		var band: float = lp_hi - lp_lo
		if t < hit_t:
			var pre2: float = t / hit_t
			v += band * pre2 * pre2 * 0.95
		var lt: float = t - hit_t
		if lt >= 0.0:
			# 月蚀落地：下沉的暗潮低音
			ph_sub += TAU * (32.0 + 46.0 * exp(-lt * 5.0)) / sr
			v += sin(ph_sub) * minf(1.0, lt / 0.006) * exp(-lt * 2.2) * 0.95
			v += 0.25 * sin(ph_sub * 2.0) * exp(-lt * 3.2)
			# 蚀刃横扫
			ph_blade += TAU * (1300.0 + 3000.0 * clampf(lt / 0.16, 0.0, 1.0)) / sr
			var env_b: float = minf(1.0, lt / 0.008) * exp(-lt * 5.5)
			v += (sin(ph_blade) + 0.45 * sin(ph_blade * 1.5 + 0.4) + 0.28 * sin(ph_blade * 2.0)) * env_b * 0.26
			# 冲击噪声与不散的暗面余震
			hp += (n - hp) * 0.7
			v += (n - hp) * minf(1.0, lt / 0.001) * exp(-lt * 34.0) * 0.72
			v += band * minf(1.0, lt / 0.012) * exp(-lt * 1.7) * 0.5
		buf[i] = v
	return buf


## 梨花暴雨（梨花针进化）：三十枚飞针自高向低错落倾泻，两度甩袖的齐射气流，
## 高频“针雨”底噪托底，收束时三枚亮针定音。
static func _weapon_pear_storm(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(1.5)
	var times: Array = []
	var freqs: Array = []
	var gains: Array = []
	for k in 30:
		var tk: float = 0.012 + float(k) * 0.038 + rng.randf_range(-0.009, 0.011)
		times.append(maxf(0.0, tk))
		freqs.append(rng.randf_range(3300.0, 6400.0) * (1.0 - 0.3 * float(k) / 30.0))
		var gg: float = rng.randf_range(0.55, 1.0)
		if k % 5 == 0:
			gg *= 1.35
		gains.append(gg)
	for k in range(times.size()):
		var f: float = float(freqs[k])
		var a: float = 0.34 * float(gains[k])
		_stamp_partials(buf, float(times[k]), 0.085, 0.0005, [
			[f, a, 74.0], [f * 0.5, a * 0.55, 56.0], [f * 1.46, a * 0.32, 96.0],
		])
	# 收束时的亮针定音
	_stamp_partials(buf, 1.18, 0.31, 0.001, [[1568.0, 0.24, 11.0], [2093.0, 0.18, 13.0], [2637.02, 0.13, 16.0], [3135.96, 0.08, 20.0]])
	var hp := 0.0
	var lp_hi := 0.0
	var lp_lo := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		var v: float = 0.0
		# 暴雨般的针风底噪
		hp += (n - hp) * 0.72
		var env_rain: float = minf(1.0, t / 0.06) * (0.55 + 0.45 * sin(TAU * 16.0 * t)) * exp(-maxf(0.0, t - 0.22) * 2.4)
		v += (n - hp) * env_rain * 0.2
		# 两度甩袖齐射的气流
		var sw1: float = exp(-pow((t - 0.10) / 0.055, 2.0))
		var sw2: float = exp(-pow((t - 0.68) / 0.06, 2.0))
		var sw: float = sw1 * 0.95 + sw2 * 0.8
		var fc: float = 650.0 + 2500.0 * sw
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.92)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 160.0 / sr), 0.01, 0.9)
		v += (lp_hi - lp_lo) * sw * 1.15
		# 深沉的发力底音
		v += sin(TAU * 84.0 * t) * minf(1.0, t / 0.02) * exp(-t * 3.2) * 0.42
		v += sin(TAU * 42.0 * t) * minf(1.0, t / 0.025) * exp(-t * 2.0) * 0.3
		buf[i] = v
	return buf


## 月之奇点（月环进化）：月环泛音被吸向中心，音高上扬、旋转加速，最终坍缩成
## 极低频的慢下坠与一口不肯散去的高频星屑。
static func _weapon_moon_singularity(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(1.95)
	var hit_t := 0.86
	_stamp_partials(buf, hit_t, 1.08, 0.015, [
		[49.0, 0.4, 1.6], [73.42, 0.36, 1.7], [110.0, 0.3, 1.9], [164.81, 0.24, 2.2],
		[246.94, 0.18, 2.6], [369.99, 0.12, 3.0], [554.37, 0.08, 3.6],
	])
	var lp_hi := 0.0
	var lp_lo := 0.0
	var hp := 0.0
	var ph_sub := 0.0
	var ring: Array = [146.83, 220.0, 329.63, 466.16, 698.46]
	var shimmer: Array = [1174.66, 1567.98, 1975.53, 2637.02]
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		var v: float = 0.0
		var fc: float
		if t < hit_t:
			var pre: float = t / hit_t
			fc = lerpf(130.0, 3300.0, pre * pre)
			ph_sub += TAU * lerpf(34.0, 64.0, pre * pre) / sr
			v += sin(ph_sub) * (0.28 + 0.72 * pre * pre) * 0.62
			# 被奇点吸入的月环泛音：音高上扬、旋转加速
			var bend: float = 1.0 + 0.38 * pre * pre
			var env_r: float = minf(1.0, t / 0.12) * (0.22 + 0.78 * pre * pre)
			for k in range(ring.size()):
				var fk: float = float(ring[k])
				var swirl: float = 0.5 + 0.5 * sin(TAU * (3.0 + 1.7 * float(k)) * t * (0.45 + pre) + float(k) * 0.7)
				v += sin(TAU * fk * bend * t + float(k)) * env_r * (0.55 + 0.45 * swirl) * 0.2
		else:
			fc = lerpf(3300.0, 420.0, clampf((t - hit_t) / 1.0, 0.0, 1.0))
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.93)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 135.0 / sr), 0.01, 0.9)
		var band: float = lp_hi - lp_lo
		if t < hit_t:
			v += band * pow(clampf(t / hit_t, 0.0, 1.0), 3.0) * 0.55
		var lt: float = t - hit_t
		if lt >= 0.0:
			# 奇点坍缩：极低频缓慢下坠
			ph_sub += TAU * (26.0 + 54.0 * exp(-lt * 4.5)) / sr
			v += sin(ph_sub) * minf(1.0, lt / 0.008) * exp(-lt * 1.5) * 0.95
			v += 0.24 * sin(ph_sub * 2.0) * minf(1.0, lt / 0.008) * exp(-lt * 1.9)
			hp += (n - hp) * 0.72
			v += (n - hp) * minf(1.0, lt / 0.0008) * exp(-lt * 22.0) * 0.85
			v += band * minf(1.0, lt / 0.01) * exp(-lt * 1.5) * 0.55
			# 事件视界外不肯散去的高频星屑
			for k in range(shimmer.size()):
				var sf: float = float(shimmer[k])
				var env_s: float = minf(1.0, lt / 0.025) * exp(-lt * (1.7 + 0.34 * float(k)))
				v += sin(TAU * sf * lt + 0.3 * float(k)) * env_s * 0.085 * (0.62 + 0.38 * sin(TAU * (6.5 + 0.9 * float(k)) * lt))
		buf[i] = v
	return buf


## 毒渊（毒葫芦进化）：深渊暗流缓慢起伏，黏稠沼泽的闷响铺底，十八枚大小气泡
## 接连上浮破裂，结尾一口大泡将一切吞没。
static func _weapon_venom_abyss(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(1.65)
	# 气泡：起点、基频、上滑速率、时长、响度
	var bubbles: Array = []
	for k in 18:
		bubbles.append([rng.randf_range(0.06, 1.32), rng.randf_range(170.0, 600.0), rng.randf_range(1500.0, 4200.0), rng.randf_range(0.05, 0.095), rng.randf_range(0.28, 0.56)])
	# 结尾一口吞没的深渊大泡
	bubbles.append([1.30, 92.0, 1300.0, 0.24, 0.78])
	for b in bubbles:
		var start: float = float(b[0])
		var f0: float = float(b[1])
		var rate: float = float(b[2])
		var dur: float = float(b[3])
		var amp: float = float(b[4])
		var i0: int = maxi(0, int(roundf(start * sr)))
		var total: int = mini(buf.size() - i0, int(roundf(dur * sr)))
		for k in range(total):
			var lt: float = float(k) / sr
			var env: float = minf(1.0, lt / 0.004) * exp(-lt / (dur * 0.42)) * minf(1.0, float(total - k) / (0.01 * sr))
			buf[i0 + k] += sin(TAU * (f0 * lt + 0.5 * rate * lt * lt)) * env * amp
	var lp_hi := 0.0
	var lp_lo := 0.0
	var hp := 0.0
	var ph_sub := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		# 深渊暗流：缓慢起伏的低频
		ph_sub += TAU * (42.0 + 10.0 * sin(TAU * 0.8 * t)) / sr
		var env_d: float = minf(1.0, t / 0.12) * (0.72 + 0.28 * sin(TAU * 1.5 * t - 0.6)) * exp(-maxf(0.0, t - 1.05) * 2.5)
		var v: float = (sin(ph_sub) + 0.32 * sin(ph_sub * 2.0 + 0.4 * sin(TAU * 2.1 * t))) * env_d * 0.72
		# 黏稠沼泽的混响噪声
		lp_hi += (n - lp_hi) * 0.16
		lp_lo += (n - lp_lo) * 0.035
		var murk: float = lp_hi - lp_lo
		v += murk * minf(1.0, t / 0.22) * exp(-maxf(0.0, t - 0.7) * 2.3) * (0.72 + 0.28 * sin(TAU * 0.95 * t)) * 1.9
		# 开瓶泄出的毒雾嘶声
		hp += (n - hp) * 0.55
		v += (n - hp) * minf(1.0, t / 0.02) * exp(-t * 7.0) * 0.26
		# 互相不谐和的咽喉低鸣
		v += sin(TAU * 138.59 * t) * 0.2 * env_d
		v += sin(TAU * 146.83 * t + 0.5) * 0.18 * env_d
		buf[i] = v
	return buf


## 天雷诛罚（雷符进化）：三道天雷逐次加重——脆裂、电弧群与落地闷响层层叠加，
## 随后低通滚雷在雷云中缓慢翻涌，余留线圈嗡鸣久久不散。
static func _weapon_thunder_punish(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(1.95)
	# 三道天雷：时刻、力度、电弧基频
	var strikes: Array = [[0.0, 0.62, 2100.0], [0.26, 0.82, 2600.0], [0.50, 1.0, 1800.0]]
	var hp := 0.0
	var lp := 0.0
	var lp_mid := 0.0
	var ph_buzz := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		var crack: float = 0.0
		var sizzle: float = 0.0
		var boom: float = 0.0
		var arc: float = 0.0
		for s in strikes:
			var lt: float = t - float(s[0])
			if lt < 0.0:
				continue
			var amp: float = float(s[1])
			# 雷击脆裂
			if lt < 0.4:
				crack += amp * minf(1.0, lt / 0.0005) * exp(-lt * 55.0)
				sizzle += amp * minf(1.0, lt / 0.002) * exp(-lt * 10.0) * (0.55 + 0.45 * sin(TAU * 47.0 * lt))
			# 每一道雷的落地闷响（下坠扫频相位积分）
			boom += amp * sin(TAU * (38.0 * lt + 10.0 * (1.0 - exp(-lt * 7.0)))) * minf(1.0, lt / 0.006) * exp(-lt * 3.2)
			# 下滑电弧群
			if lt < 0.35:
				var f0: float = float(s[2])
				var ph_e: float = TAU * (f0 * (1.0 - exp(-lt * 10.0)) / 10.0 + 140.0 * lt)
				arc += amp * sin(ph_e) * minf(1.0, lt / 0.003) * exp(-lt * 14.0) * (0.6 + 0.4 * sin(TAU * 63.0 * lt))
		hp += (n - hp) * 0.68
		var bright: float = n - hp
		var v: float = bright * (crack * 1.0 + sizzle * 0.42) + boom * 0.62 + arc * 0.3
		# 漫天雷云的滚雷：低通噪声缓慢翻滚
		lp += (n - lp) * 0.025
		lp_mid += (n - lp_mid) * 0.07
		var env_rum: float = minf(1.0, t / 0.07) * (0.42 + 0.58 * clampf((t - 0.18) / 0.45, 0.0, 1.0)) * exp(-maxf(0.0, t - 0.62) * 1.5)
		var roll: float = 0.58 + 0.42 * sin(TAU * 3.1 * t + 0.7 * sin(TAU * 1.3 * t)) * sin(TAU * 1.7 * t + 0.4)
		v += (lp * 5.2 + (lp_mid - lp) * 1.5) * env_rum * roll * 1.35
		# 余留的电流线圈嗡鸣
		ph_buzz += TAU * (168.0 + 40.0 * sin(TAU * 2.3 * t)) / sr
		var env_b: float = minf(1.0, t / 0.08) * exp(-t * 2.4) * (0.55 + 0.45 * sin(TAU * 61.0 * t))
		v += (sin(ph_buzz) + 0.45 * sin(ph_buzz * 2.0) + 0.28 * sin(ph_buzz * 3.0)) * env_b * 0.16
		buf[i] = v
	return buf


## 大日金焰（烈焰符进化）：短暂的吸焰蓄势后，炽日坠落般的重击、日冕噪音洪流、
## 金乌灵光的回暖扫弦与持续爆燃的细碎噼啪，叠成一轮煌煌大日。
static func _weapon_sun_blaze(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(1.85)
	var hit_t := 0.12
	_stamp_partials(buf, hit_t, 1.7, 0.02, [
		[73.42, 0.34, 1.25], [110.0, 0.32, 1.35], [146.83, 0.3, 1.5], [220.0, 0.26, 1.7],
		[293.66, 0.24, 1.9], [369.99, 0.2, 2.2], [440.0, 0.18, 2.4], [587.33, 0.15, 2.8],
		[739.99, 0.12, 3.2], [880.0, 0.1, 3.6], [1174.66, 0.08, 4.2], [1479.98, 0.06, 4.8],
		[1975.53, 0.045, 5.6], [2637.02, 0.03, 6.4],
	])
	var lp_hi := 0.0
	var lp_lo := 0.0
	var hp := 0.0
	var lp_fire := 0.0
	var ph_sub := 0.0
	var ph_ray := 0.0
	var pop := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		var fc: float
		if t < hit_t:
			fc = lerpf(260.0, 3900.0, t / hit_t)
		else:
			fc = lerpf(3900.0, 900.0, clampf((t - hit_t) / 1.3, 0.0, 1.0))
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.93)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 160.0 / sr), 0.01, 0.9)
		var band: float = lp_hi - lp_lo
		var v: float = 0.0
		if t < hit_t:
			# 吸焰蓄势
			var pre: float = t / hit_t
			v += band * pre * pre * 0.85
			ph_ray += TAU * lerpf(380.0, 1760.0, pre) / sr
			v += sin(ph_ray) * pre * pre * 0.2
		var lt: float = t - hit_t
		if lt >= 0.0:
			# 炽日坠落的重击
			ph_sub += TAU * (30.0 + 58.0 * exp(-lt * 8.0)) / sr
			v += sin(ph_sub) * minf(1.0, lt / 0.006) * exp(-lt * 1.9) * 0.95
			# 日冕噪音洪流
			var env_roar: float = minf(1.0, lt / 0.012) * exp(-lt * 2.0)
			var flutter: float = 0.74 + 0.26 * sin(TAU * 8.3 * lt + 0.5 * sin(TAU * 2.1 * lt))
			v += band * env_roar * flutter * 1.5
			lp_fire += (n - lp_fire) * 0.07
			v += lp_fire * env_roar * flutter * 1.1
			# 金乌射线：上扬后回落的灵光
			ph_ray += TAU * (1760.0 + 1500.0 * exp(-lt * 6.0)) / sr
			v += (sin(ph_ray) + 0.4 * sin(ph_ray * 1.5 + 0.3)) * minf(1.0, lt / 0.01) * exp(-lt * 5.0) * 0.2
			# 持续爆燃的细碎噼啪
			pop *= 0.9955
			if rng.randf() < 0.02 and pop < 0.5:
				pop = 1.0
			hp += (n - hp) * 0.62
			v += (n - hp) * pop * exp(-lt * 0.8) * 0.42
		buf[i] = v
	return buf


## 万竹剑域（青竹剑进化）：十柄竹剑沿五声音阶次第出鞘，木腔清鸣层层叠开，
## 竹节脆响连成一片，竹海风声与深扎大地的竹根共鸣托起整座剑域。
static func _weapon_bamboo_domain(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(1.95)
	# 十柄竹剑依五声音阶次第出鞘：[起始时刻, 基频, 响度]
	var notes: Array = [
		[0.0, 220.0, 0.56], [0.13, 261.63, 0.5], [0.25, 293.66, 0.54], [0.36, 329.63, 0.5],
		[0.48, 440.0, 0.6], [0.62, 392.0, 0.5], [0.77, 523.25, 0.56], [0.94, 587.33, 0.5],
		[1.12, 659.25, 0.54], [1.34, 880.0, 0.44],
	]
	for nt in notes:
		var f: float = float(nt[1])
		var a: float = float(nt[2])
		var st: float = float(nt[0])
		_stamp_partials(buf, st, minf(0.9, 1.95 - st), 0.004, [
			[f, 0.5 * a, 5.4], [f * 2.0, 0.26 * a, 7.2], [f * 2.76, 0.22 * a, 8.6],
			[f * 4.12, 0.13 * a, 11.5], [f * 5.43, 0.08 * a, 15.0], [f * 4.0 + 980.0, 0.06 * a, 9.0],
		])
	var lp_hi := 0.0
	var lp_lo := 0.0
	var hp := 0.0
	var lp_wood := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		# 竹节相击的木质脆响
		var click: float = 0.0
		for nt in notes:
			var lt: float = t - float(nt[0])
			if lt >= 0.0:
				click += float(nt[2]) * minf(1.0, lt / 0.0008) * exp(-lt * 76.0)
		hp += (n - hp) * 0.6
		lp_wood += (n - lp_wood) * 0.2
		var v: float = (n - hp) * click * 0.55 + lp_wood * click * 1.6
		# 竹海风声：域展开时缓缓涌起又退去
		var fc: float = 640.0 + 420.0 * sin(TAU * 0.55 * t - 0.8)
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.9)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 190.0 / sr), 0.01, 0.9)
		var env_w: float = minf(1.0, t / 0.35) * (0.6 + 0.4 * sin(TAU * 0.8 * t - 1.0)) * exp(-maxf(0.0, t - 1.15) * 2.0)
		v += (lp_hi - lp_lo) * env_w * 0.85
		# 竹根深扎的大地共鸣
		var env_d: float = minf(1.0, t / 0.08) * exp(-t * 1.9)
		v += (sin(TAU * 110.0 * t) * 0.3 + sin(TAU * 82.41 * t) * 0.34 + sin(TAU * 55.0 * t) * 0.3) * env_d
		buf[i] = v
	return buf


## 落英花信（桃花回旋镖进化）：螺旋起伏的花信风穿林而过，清亮风哨盘旋其间，
## 八枚高音花铃随风次第绽放，低处是花枝轻颤的柔缓气垫。
static func _weapon_blossom_gale(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(1.6)
	# 随风旋舞的落英：八枚高音花铃 [起始时刻, 频率, 响度]
	var petals: Array = [
		[0.06, 1174.66, 0.19], [0.20, 1318.51, 0.17], [0.33, 1567.98, 0.18], [0.46, 1760.0, 0.16],
		[0.60, 2093.0, 0.15], [0.74, 2349.32, 0.14], [0.89, 2637.02, 0.13], [1.05, 3135.96, 0.11],
	]
	for p in petals:
		var f: float = float(p[1])
		var a: float = float(p[2])
		_stamp_partials(buf, float(p[0]), 0.52, 0.004, [
			[f, a, 3.6], [f * 1.004, a * 0.6, 4.0], [f * 2.0, a * 0.32, 5.4], [f * 2.76, a * 0.18, 7.5],
		])
	var lp_hi := 0.0
	var lp_lo := 0.0
	var lp := 0.0
	var ph_wh := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		# 回旋花信风：风声中心频率与响度都呈螺旋起伏
		var swirl: float = 0.5 + 0.5 * sin(TAU * 1.38 * t - 0.9)
		var fc: float = 560.0 + 2050.0 * swirl
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.92)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 210.0 / sr), 0.01, 0.9)
		var env_w: float = minf(1.0, t / 0.2) * (0.35 + 0.65 * swirl) * exp(-maxf(0.0, t - 0.95) * 2.1)
		var v: float = (lp_hi - lp_lo) * env_w * 1.25
		# 穿林而过的清亮风哨
		var f_wh: float = 760.0 + 560.0 * sin(TAU * 1.25 * t + 0.4) + 80.0 * sin(TAU * 5.2 * t)
		ph_wh += TAU * f_wh / sr
		v += (sin(ph_wh) + 0.3 * sin(ph_wh * 1.5 + 0.3)) * env_w * 0.2
		# 花枝低伏的柔缓气垫
		lp += (n - lp) * 0.05
		v += lp * env_w * 2.6
		# 落花拂过草尖的细碎沙沙
		v += (n - lp) * env_w * env_w * 0.08
		buf[i] = v
	return buf


# ============================================================ footsteps & small feedback
# ==================================================== expansion weapons (v2)
## 血饮刀：贴腕一抹的湿重刀风，伴随血珠坠地的低沉“嗒”声。
static func _weapon_blood_blade(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.36)
	_stamp_partials(buf, 0.0, 0.26, 0.002, [[520.0, 0.32, 18.0], [780.0, 0.22, 24.0], [1560.0, 0.12, 30.0]])
	_stamp_partials(buf, 0.055, 0.20, 0.001, [[1040.0, 0.24, 30.0], [2080.0, 0.15, 44.0]])
	var lp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.16
		var env: float = minf(1.0, t / 0.012) * exp(-t * 12.0)
		buf[i] += (lp * 1.8 + n * 0.34 * exp(-t * 34.0) * (0.6 + 0.4 * sin(TAU * 38.0 * t))) * env
	return buf


## 血河：成片血浪翻涌而过，四道刀光叠成一条悠长的暗红潮汐。
static func _weapon_blood_river(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.78)
	_stamp_partials(buf, 0.0, 0.64, 0.004, [[146.8, 0.34, 4.2], [220.0, 0.26, 5.2], [293.6, 0.2, 6.5], [440.0, 0.12, 8.5]])
	_stamp_partials(buf, 0.16, 0.46, 0.003, [[587.3, 0.24, 10.0], [880.0, 0.16, 16.0]])
	var lp_hi := 0.0
	var lp_lo := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		var swell: float = clampf(t / 0.68, 0.0, 1.0)
		var sweep: float = sin(PI * swell)
		var fc: float = 360.0 + 1900.0 * sweep
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.92)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 120.0 / sr), 0.01, 0.9)
		var env: float = minf(1.0, t / 0.02) * pow(maxf(0.0, sin(PI * swell)), 0.7)
		var pulse: float = 0.62 + 0.38 * pow(sin(TAU * 4.6 * t), 2.0)
		buf[i] += (lp_hi - lp_lo) * env * pulse * 1.55
	return buf


## 铜钱镖：两枚方孔铜钱先后甩出，清脆的金属相击伴着短促破空。
static func _weapon_coin_darts(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.34)
	_stamp_partials(buf, 0.0, 0.2, 0.0008, [[2480.0, 0.32, 28.0], [3720.0, 0.22, 34.0], [4960.0, 0.12, 42.0]])
	_stamp_partials(buf, 0.045, 0.19, 0.0008, [[2960.0, 0.3, 30.0], [4440.0, 0.2, 38.0], [5920.0, 0.1, 50.0]])
	var hp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		hp += (n - hp) * 0.72
		var tick: float = exp(-t * 66.0)
		if t >= 0.045:
			tick += 0.6 * exp(-(t - 0.045) * 82.0)
		buf[i] += (n - hp) * tick * 0.48
	return buf


## 钱通神：十数枚铜钱旋成金色钱雨，叮当连响、此起彼落。
static func _weapon_money_storm(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(1.02)
	for k in range(14):
		var st: float = float(k) * 0.058 + rng.randf_range(0.0, 0.014)
		var base: float = rng.randf_range(2100.0, 3900.0)
		_stamp_partials(buf, st, 0.25, 0.0008, [[base, 0.24, 30.0], [base * 1.5, 0.15, 38.0], [base * 2.02, 0.08, 52.0]])
	var lp_hi := 0.0
	var lp_lo := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		var swell: float = sin(PI * clampf(t / 0.96, 0.0, 1.0))
		var fc: float = 480.0 + 2600.0 * swell
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * fc / sr), 0.01, 0.94)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 400.0 / sr), 0.01, 0.9)
		buf[i] += (lp_hi - lp_lo) * swell * 1.0
	return buf


# ============================================================== dlc utility
## 聚灵符：一声清亮风铃般的符纸展开音。
static func _pickup_magnet(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.46)
	_stamp_partials(buf, 0.0, 0.4, 0.002, [[1174.7, 0.3, 8.5], [1568.0, 0.22, 10.0], [2349.3, 0.15, 15.0]])
	_stamp_partials(buf, 0.07, 0.34, 0.002, [[1760.0, 0.26, 10.0], [2637.0, 0.16, 16.0]])
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		buf[i] += n * exp(-t * 42.0) * 0.25
	return buf


## 赤霄敕：四道焚天敕令接连炸落，低频火雷裹着灼热风噪。
static func _ultimate_sunfire(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(1.7)
	for k in range(4):
		var st: float = float(k) * 0.4
		var accent: float = 1.0 if k == 0 else 0.72
		_stamp_partials(buf, st, 0.72, 0.003, [[62.0 * accent, 0.5, 3.0], [93.0, 0.36, 3.8], [124.5, 0.3, 4.6], [186.0, 0.2, 5.5], [372.0, 0.12, 7.5]])
		_stamp_partials(buf, st + 0.012, 0.42, 0.001, [[740.0, 0.16, 11.0], [1480.0, 0.12, 16.0]])
	var lp_warm := 0.0
	var lp_hi := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		lp_warm += (n - lp_warm) * 0.1
		lp_hi += (n - lp_hi) * 0.55
		var env: float = minf(1.0, t / 0.02) * exp(-t * 2.6)
		var crackle: float = (n - lp_hi) * 0.55 * (0.5 + 0.5 * sin(TAU * 11.0 * t)) * exp(-t * 5.5)
		buf[i] += (lp_warm * 0.85 + crackle) * env
	return buf


## 万剑归宗：十声剑鸣由低至高环列成阵，最后归于一记清越的长吟。
static func _ultimate_myriad(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(2.55)
	for k in range(10):
		var st: float = float(k) * 0.25
		var f: float = 146.8 * pow(2.0, float(k % 5) / 5.0) * 2.0
		_stamp_partials(buf, st, 0.86, 0.0015, [[f, 0.32, 5.5], [f * 2.01, 0.18, 8.0], [f * 3.97, 0.1, 12.0], [f * 6.02, 0.05, 18.0]])
		_stamp_partials(buf, st + 0.006, 0.18, 0.0008, [[f * 4.0, 0.16, 30.0]])
	_stamp_partials(buf, 2.25, 0.28, 0.002, [[293.6, 0.36, 9.0], [586.3, 0.28, 12.0], [1174.7, 0.16, 20.0]])
	var lp_hi := 0.0
	var lp_lo := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		var swell: float = sin(PI * clampf(t / 2.45, 0.0, 1.0))
		lp_hi += (n - lp_hi) * clampf(1.0 - exp(-TAU * (520.0 + 2200.0 * swell) / sr), 0.01, 0.93)
		lp_lo += (n - lp_lo) * clampf(1.0 - exp(-TAU * 150.0 / sr), 0.01, 0.9)
		buf[i] += (lp_hi - lp_lo) * swell * 0.95
	return buf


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


## 镇岳锤：低频落锤闷响，压着一层碎裂的土石震颤。
static func _weapon_war_hammer(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.44)
	var phase := 0.0
	var lp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var f: float = lerpf(118.0, 40.0, clampf(t / 0.24, 0.0, 1.0))
		phase += TAU * f / sr
		var body: float = sin(phase) * exp(-t * 8.5) * 0.6
		var n: float = rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.14
		var crunch: float = lp * exp(-t * 24.0) * 0.55
		buf[i] += body + crunch
	_stamp_partials(buf, 0.01, 0.24, 0.0005, [[880.0, 0.10, 30.0], [1460.0, 0.06, 38.0], [2310.0, 0.03, 46.0]])
	return buf


## 追魂双匕：细碎高频的刃啸，两连轻响。
static func _weapon_twin_fangs(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.26)
	_stamp_partials(buf, 0.0, 0.13, 0.0003, [[3200.0, 0.26, 42.0], [4800.0, 0.16, 52.0]])
	_stamp_partials(buf, 0.04, 0.12, 0.0003, [[3900.0, 0.22, 46.0], [6200.0, 0.12, 58.0]])
	var hp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		hp += (n - hp) * 0.85
		var tick: float = exp(-t * 48.0)
		if t >= 0.04:
			tick += 0.7 * exp(-(t - 0.04) * 60.0)
		buf[i] += (n - hp) * tick * 0.3
	return buf


## 崩天巨锤：比镇岳锤更沉更长的一击，低频下潜到 28Hz，尾音带着碎石垮塌。
static func _weapon_earth_breaker(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.64)
	var phase := 0.0
	var lp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var f: float = lerpf(92.0, 28.0, clampf(t / 0.34, 0.0, 1.0))
		phase += TAU * f / sr
		var body: float = sin(phase) * exp(-t * 6.5) * 0.78
		var n: float = rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.09
		var rubble: float = lp * exp(-t * 14.0) * 0.7
		buf[i] += body + rubble
		for k in 5:
			var st: float = 0.05 + float(k) * 0.045 + rng.randf_range(0.0, 0.02)
			if t >= st:
				buf[i] += rng.randf_range(-1.0, 1.0) * exp(-(t - st) * 55.0) * 0.16
	_stamp_partials(buf, 0.012, 0.34, 0.0005, [[620.0, 0.12, 24.0], [930.0, 0.08, 30.0], [1480.0, 0.05, 40.0]])
	return buf


## 无影双绝：幽影双刃，两道错开的破空声后拖着一层低频幽灵回声。
static func _weapon_phantom_reapers(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var sr: float = float(Synth.SFX_RATE)
	var buf := _buf(0.42)
	_stamp_partials(buf, 0.0, 0.2, 0.0004, [[2400.0, 0.24, 34.0], [5200.0, 0.14, 46.0]])
	_stamp_partials(buf, 0.045, 0.18, 0.0004, [[3100.0, 0.22, 40.0], [7100.0, 0.1, 56.0]])
	_stamp_partials(buf, 0.14, 0.26, 0.004, [[1760.0, 0.14, 16.0], [2637.02, 0.1, 18.0], [3951.0, 0.06, 22.0]])
	var bp := 0.0
	for i in buf.size():
		var t: float = float(i) / sr
		var n: float = rng.randf_range(-1.0, 1.0)
		bp += (n - bp) * 0.55
		var sweep: float = exp(-t * 26.0) * (0.5 + 0.5 * sin(t * 90.0))
		if t >= 0.045:
			sweep += 0.7 * exp(-(t - 0.045) * 34.0) * (0.5 + 0.5 * sin((t - 0.045) * 120.0))
		var ghost: float = 0.0
		if t >= 0.14:
			ghost = sin(TAU * 1760.0 * (t - 0.14)) * exp(-(t - 0.14) * 14.0) * 0.08
		buf[i] += (n - bp) * sweep * 0.28 + ghost
	return buf
