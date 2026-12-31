class_name RiverLayer
extends Node2D
## 第一张地图的蜿蜒夜河：河面与两岸不依赖拉伸贴图，而是用同一份河心线几何配合着色器实时绘制。
## 水面：深浅水色渐变 + 沿流向滚动的波纹 + 月光碎金；两岸：苔藓草带 + 卵石 + 湿泥水线 + 泡沫。
## 像素网格锚定世界 2px，河心线/水深/岸线全部由世界坐标解析计算，弯道处不会出现拉伸或接缝。

var ground: Node = null
var _last_center: Vector2 = Vector2(1e12, 1e12)

const RIVER_SHADER := """
shader_type canvas_item;

uniform vec2 u_center = vec2(0.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float river_cx(float y) {
	return 430.0 + sin(y / 220.0) * 70.0 + sin(y / 85.0 + 0.7) * 16.0;
}

void fragment() {
	vec3 col = vec3(0.0);
	float alpha = 1.0;
	// 三张多边形共用一个材质：UV.x 携带 kind*16384 + 相机局部 x（kind: 0水面 1左岸 2右岸）。
	float kind = floor((UV.x + 8192.0) / 16384.0);
	vec2 world = vec2(UV.x - kind * 16384.0, UV.y) + u_center;
	world = floor(world / 2.0) * 2.0;
	if (kind < 0.5) {
		// ================= 河面
		float cx = river_cx(world.y);
		float d = clamp((world.x - cx) / 62.0, -1.0, 1.0);
		float depth = 1.0 - abs(d);
		float t = TIME;
		float flow1 = vnoise(vec2(world.x * 0.028 + sin(world.y * 0.018) * 1.2, world.y * 0.070 - t * 0.55));
		float flow2 = vnoise(vec2(world.x * 0.090 + 13.0, world.y * 0.180 - t * 1.00));
		float wave = flow1 * 0.68 + flow2 * 0.32;
		vec3 deep = vec3(0.020, 0.060, 0.100);
		vec3 mid = vec3(0.036, 0.122, 0.170);
		vec3 shallow = vec3(0.062, 0.200, 0.235);
		col = mix(shallow, mid, smoothstep(0.0, 0.45, depth));
		col = mix(col, deep, smoothstep(0.30, 0.95, depth));
		float band = smoothstep(0.58, 0.80, wave);
		col = mix(col, vec3(0.10, 0.31, 0.37), band * 0.45);
		float fine = smoothstep(0.72, 0.88, flow2) * smoothstep(0.45, 0.75, flow1);
		col = mix(col, vec3(0.26, 0.50, 0.54), fine * 0.35);
		// 月光碎金：稀疏像素随机闪烁，集中在流纹高光带
		vec2 gp = floor(world / 2.0);
		float h = hash21(gp);
		float tw = 0.5 + 0.5 * sin(t * 2.0 + h * 6.2831);
		float glint = step(0.9925, h) * smoothstep(0.35, 0.75, tw) * smoothstep(0.42, 0.78, flow1);
		col = mix(col, vec3(0.96, 0.80, 0.52), glint * 0.78);
		// 近岸浅水泛青
		float rim = 1.0 - smoothstep(0.0, 0.16, depth);
		col = mix(col, vec3(0.085, 0.255, 0.295), rim * 0.55);
	} else {
		// ================= 河岸（左岸 kind=1 / 右岸 kind=2 用 kind 区分内外侧）
		float cx = river_cx(world.y);
		float side = (kind > 1.5) ? 1.0 : -1.0;
		float q = abs(world.x - cx);
		float wave_l = sin(world.y * 0.041) * 1.4 + sin(world.y * 0.093 + 1.3) * 1.0;
		float wave_r = sin(world.y * 0.047 + 2.1) * 1.4 + sin(world.y * 0.089 + 0.4) * 1.0;
		float q_in = (side < 0.0) ? (60.0 - wave_l) : (60.0 + wave_r);
		float q_out = 118.0;
		float s = clamp((q - q_in) / (q_out - q_in), 0.0, 1.0);
		float t = TIME;
		vec3 grass_dark = vec3(0.075, 0.155, 0.155);
		vec3 grass_mid = vec3(0.105, 0.215, 0.200);
		vec3 grass_hi = vec3(0.165, 0.300, 0.245);
		vec3 moss = vec3(0.235, 0.320, 0.155);
		vec3 moss_hi = vec3(0.390, 0.470, 0.225);
		float n1 = vnoise(world * 0.090);
		float n2 = vnoise(world * vec2(0.21, 0.28) + 5.0);
		float n3 = vnoise(world * vec2(0.40, 0.35) + 11.0);
		col = mix(grass_dark, grass_mid, smoothstep(0.30, 0.72, n1));
		col = mix(col, grass_hi, smoothstep(0.70, 0.90, n2) * 0.55);
		float shore = 1.0 - smoothstep(0.15, 0.78, s);
		vec3 shore_col = mix(vec3(0.055, 0.105, 0.095), vec3(0.16, 0.235, 0.135), smoothstep(0.35, 0.75, n1));
		shore_col = mix(shore_col, moss, smoothstep(0.55, 0.85, n2) * 0.65);
		shore_col = mix(shore_col, moss_hi, smoothstep(0.80, 0.93, n3) * 0.45);
		col = mix(col, shore_col, shore);
		// 卵石层：抖动网格 + 圆润轮廓 + 左上受光
		vec2 cs = vec2(13.0, 9.0);
		vec2 cell = floor(world / cs);
		vec2 lc = fract(world / cs) - 0.5;
		float rnd = hash21(cell + 7.0);
		vec2 off = (vec2(hash21(cell + 1.7), hash21(cell + 3.1)) - 0.5) * 0.35;
		vec2 p = lc - off;
		float rr = 0.26 + rnd * 0.13;
		float shape = length(p * vec2(1.0, 1.25));
		float pebble = (1.0 - smoothstep(rr * 0.80, rr, shape)) * step(0.48, rnd);
		pebble *= smoothstep(0.02, 0.10, s) * (1.0 - smoothstep(0.55, 0.88, s));
		vec3 stone_col = mix(vec3(0.13, 0.19, 0.21), vec3(0.28, 0.35, 0.35), hash21(cell + 9.4));
		float lit = 1.0 - smoothstep(rr * 0.55, rr * 0.82, length((p + vec2(0.05, 0.06)) * vec2(1.0, 1.25)));
		stone_col = mix(stone_col, vec3(0.40, 0.47, 0.44), lit * 0.55);
		col = mix(col, stone_col, pebble * 0.92);
		// 水线泡沫
		float foam_band = 1.0 - smoothstep(0.0, 0.055, s);
		float foam_wave = 0.5 + 0.5 * sin(world.y * 0.23 + side * 1.0 + t * 1.6 + n2 * 2.0);
		float foam = foam_band * smoothstep(0.45, 0.85, foam_wave);
		col = mix(col, vec3(0.55, 0.73, 0.74), foam * 0.50);
		// 外缘平滑淡出到地面砖
		alpha = 1.0 - smoothstep(0.58, 1.0, s);
	}
	COLOR = vec4(col, alpha);
}
"""


func setup(ground_ref: Node) -> void:
	ground = ground_ref
	z_index = 1
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = RIVER_SHADER
	mat.shader = sh
	mat.set_shader_parameter("u_center", Vector2.ZERO)
	material = mat


func _process(_delta: float) -> void:
	if ground == null:
		return
	var center: Vector2 = ground._last_center if ground._last_center.x < 1e11 else Vector2.ZERO
	if center.distance_squared_to(_last_center) > 0.25:
		_last_center = center
		(material as ShaderMaterial).set_shader_parameter("u_center", center)
		queue_redraw()


func _draw() -> void:
	var center: Vector2 = _last_center if _last_center.x < 1e11 else Vector2.ZERO
	var y0: float = center.y - 380.0
	var y1: float = center.y + 380.0
	var water_half: float = GameData.RIVER_WATER_HALF
	var visual_half: float = GameData.RIVER_VISUAL_HALF
	var step: float = 24.0
	var y: float = floor(y0 / step) * step
	var w_left: Array = []
	var w_right: Array = []
	var l_out: Array = []
	var l_in: Array = []
	var r_in: Array = []
	var r_out: Array = []
	while y <= y1 + step:
		var cx: float = GameData.river_x(y)
		w_left.append(Vector2(cx - water_half, y))
		w_right.append(Vector2(cx + water_half, y))
		var wave_l: float = sin(y * 0.041) * 1.4 + sin(y * 0.093 + 1.3) * 1.0
		var wave_r: float = sin(y * 0.047 + 2.1) * 1.4 + sin(y * 0.089 + 0.4) * 1.0
		l_out.append(Vector2(cx - visual_half, y))
		l_in.append(Vector2(cx - (water_half - 2.0) + wave_l, y))
		r_in.append(Vector2(cx + (water_half - 2.0) + wave_r, y))
		r_out.append(Vector2(cx + visual_half, y))
		y += step
	# 水面（kind=0）
	w_right.reverse()
	var water_pts: Array = []
	water_pts.append_array(w_left)
	water_pts.append_array(w_right)
	_draw_part(water_pts, 0.0, center)
	# 左岸（kind=1）
	l_in.reverse()
	var left_pts: Array = []
	left_pts.append_array(l_out)
	left_pts.append_array(l_in)
	_draw_part(left_pts, 1.0, center)
	# 右岸（kind=2）
	r_out.reverse()
	var right_pts: Array = []
	right_pts.append_array(r_in)
	right_pts.append_array(r_out)
	_draw_part(right_pts, 2.0, center)


func _draw_part(pts_world: Array, kind: float, center: Vector2) -> void:
	var n: int = pts_world.size()
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	pts.resize(n)
	uvs.resize(n)
	for i in range(n):
		var p: Vector2 = pts_world[i]
		# 几何保持世界坐标（相机负责平移），仅 UV 转为相机局部坐标供着色器避免大坐标精度问题。
		pts[i] = p
		uvs[i] = Vector2(kind * 16384.0 + (p.x - center.x), p.y - center.y)
	var cols := PackedColorArray()
	cols.resize(n)
	cols.fill(Color.WHITE)
	draw_polygon(pts, cols, uvs)
