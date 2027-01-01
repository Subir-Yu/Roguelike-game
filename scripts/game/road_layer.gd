class_name RoadLayer
extends Node2D
## 竹影血夜的蜿蜒土路：不用位图贴图，而是像 RiverLayer 一样沿路径多边形 + 程序化着色器实时绘制。
## 着色器直接在世界坐标里算土色、车辙、路肩与碎石，弯道顺着路心线自然延伸，
## 不会出现图片沿弧长铺贴时的拉伸、横向拼缝或木板状条纹。

const HALF_W := 50.0
const _CENTER_HALF := 420.0

var ground: Node = null
var _last_center: Vector2 = Vector2(1e12, 1e12)

const ROAD_SHADER := """
shader_type canvas_item;

uniform vec2 u_center = vec2(0.0);
uniform vec4 u_bridge = vec4(0.0);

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v;
}

float road_cy(float x) {
	float base = sin(x / 260.0) * 90.0 + sin(x / 90.0 + 1.3) * 20.0;
	float w = smoothstep(u_bridge.z, u_bridge.w, abs(x - u_bridge.x));
	return mix(u_bridge.y, base, w);
}

void fragment() {
	vec2 world = UV + u_center;
	world = floor(world / 2.0) * 2.0;
	float v = (world.y - road_cy(world.x)) / 50.0;
	float q = abs(v);

	// 路沿随路延伸自然起伏，避免两条死板的平行边
	float edge_n = vnoise(vec2(world.x * 0.016, 3.7));
	float edge_fine = vnoise(vec2(world.x * 0.060, 11.0));
	float edge_w = 0.80 + (edge_n - 0.5) * 0.16 + (edge_fine - 0.5) * 0.05;
	float alpha = 1.0 - smoothstep(edge_w - 0.035, edge_w + 0.025, q);
	if (alpha < 0.01) {
		discard;
	}

	float n_big = fbm(world * 0.013 + vec2(3.7, 8.2));
	float n_mid = fbm(world * 0.048 + vec2(11.0, 2.0));
	float n_fine = vnoise(world * 0.19 + vec2(5.0, 3.0));
	float n_grain = vnoise(world * 0.62 + vec2(17.0, 9.0));
	float n_speck = hash21(floor(world / 2.0) + vec2(23.0, 5.0));

	vec3 c_deep = vec3(0.165, 0.122, 0.090);
	vec3 c_base = vec3(0.295, 0.220, 0.150);
	vec3 c_mid = vec3(0.405, 0.310, 0.210);
	vec3 c_lit = vec3(0.525, 0.415, 0.290);

	// 中间被踩实的部分略亮，两侧偏暗偏潮
	float crown = 1.0 - smoothstep(0.0, 0.85, q);
	float shade = n_big * 0.62 + n_mid * 0.38 + crown * 0.18;
	vec3 col = mix(c_deep, c_base, smoothstep(0.26, 0.50, shade));
	col = mix(col, c_mid, smoothstep(0.46, 0.64, shade));
	col = mix(col, c_lit, smoothstep(0.64, 0.82, shade) * 0.60);

	// 被踩实的亮土带：边缘随噪声轻微摆动，不是笔直的亮条
	float worn_edge = 0.44 + (n_big - 0.5) * 0.16;
	float worn = 1.0 - smoothstep(worn_edge - 0.10, worn_edge, q);
	col = mix(col, c_lit, worn * 0.16);

	// 大块干湿土斑：阈值切出硬边，再靠细噪声打散
	float patch_n = n_mid * 0.62 + n_fine * 0.38;
	float dry_patch = smoothstep(0.52, 0.58, patch_n);
	col = mix(col, vec3(0.500, 0.395, 0.265), dry_patch * 0.24);
	float damp_patch = smoothstep(0.46, 0.40, patch_n) * smoothstep(0.10, 0.55, q);
	col = mix(col, vec3(0.190, 0.140, 0.100), damp_patch * 0.30);

	// 两道车辙：沿路心平行弯曲，但宽窄、深浅随路段起伏，不会像画上去的直线
	float rut_v = 0.44 + (vnoise(vec2(world.x * 0.012, 5.3)) - 0.5) * 0.10;
	float rd = (q - rut_v) / 0.075;
	float rut = exp(-rd * rd);
	float rut_break = smoothstep(0.22, 0.58, vnoise(vec2(world.x * 0.022, 21.0)));
	rut *= 0.45 + 0.55 * rut_break;
	col = mix(col, vec3(0.120, 0.090, 0.066), rut * 0.52);
	float rimd = (q - (rut_v - 0.095)) / 0.040;
	float rut_rim = exp(-rimd * rimd) * rut_break;
	col = mix(col, c_lit, rut_rim * 0.20);

	// 稀疏土粒与碎石：抖动网格，左上受光、带小暗边
	vec2 cell = floor(world / vec2(9.0, 8.0));
	vec2 f = fract(world / vec2(9.0, 8.0)) - 0.5;
	float rnd = hash21(cell + vec2(3.1, 7.7));
	vec2 off = (vec2(hash21(cell + 1.7), hash21(cell + 3.1)) - 0.5) * 0.5;
	vec2 lp = f - off;
	float pr = 0.13 + rnd * 0.13;
	float peb = 1.0 - smoothstep(pr * 0.72, pr, length(lp * vec2(1.0, 1.18)));
	float peb_on = step(0.72, rnd) * (1.0 - smoothstep(edge_w - 0.30, edge_w - 0.12, q));
	float peb_shadow = 1.0 - smoothstep(pr * 0.95, pr * 1.22, length((lp - vec2(0.045, 0.065)) * vec2(1.0, 1.18)));
	col = mix(col, vec3(0.105, 0.080, 0.065), peb_shadow * peb_on * 0.32);
	vec3 peb_col = mix(vec3(0.26, 0.23, 0.19), vec3(0.55, 0.47, 0.36), hash21(cell + 6.3));
	col = mix(col, peb_col, peb * peb_on * 0.70);
	float hi = 1.0 - smoothstep(pr * 0.30, pr * 0.80, length((lp + vec2(0.035, 0.045)) * vec2(1.0, 1.18)));
	col = mix(col, vec3(0.66, 0.56, 0.42), hi * peb * peb_on * 0.35);

	// 像素土粒：每 2px 一格，干土亮粒 / 湿土暗粒交替，保持像素美术质感
	col *= 0.86 + n_fine * 0.20 + (n_grain - 0.5) * 0.12 + (n_speck - 0.5) * 0.10;
	float bright_grain = step(0.945, n_speck) * (1.0 - smoothstep(edge_w - 0.20, edge_w - 0.06, q));
	float dark_grain = step(0.935, hash21(floor(world / 2.0) + vec2(47.0, 29.0)));
	col = mix(col, vec3(0.63, 0.52, 0.37), bright_grain * 0.45);
	col = mix(col, vec3(0.16, 0.12, 0.09), dark_grain * 0.35);

	// 路肩暗土与靠边苔痕
	float shoulder = smoothstep(edge_w - 0.16, edge_w + 0.03, q);
	col = mix(col, vec3(0.105, 0.088, 0.070), shoulder * 0.72);
	float moss_n = fbm(world * 0.065 + vec2(6.0, 13.0));
	float moss = smoothstep(0.56, 0.78, moss_n) * smoothstep(edge_w - 0.42, edge_w - 0.08, q);
	col = mix(col, vec3(0.155, 0.235, 0.155), moss * 0.55);

	COLOR = vec4(col, alpha);
}
"""


func setup(ground_ref: Node) -> void:
	ground = ground_ref
	z_index = 0
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = ROAD_SHADER
	mat.shader = sh
	mat.set_shader_parameter("u_center", Vector2.ZERO)
	mat.set_shader_parameter("u_bridge", Vector4(
		GameData.road_bridge_cx(),
		GameData.BRIDGE_ANCHOR_Y,
		GameData.BRIDGE_HALF_LENGTH,
		GameData.BRIDGE_HALF_LENGTH + GameData.ROAD_BRIDGE_FADE))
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
	var x0: float = floor((center.x - _CENTER_HALF) / 16.0) * 16.0
	var x1: float = center.x + _CENTER_HALF
	var step: float = 16.0
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	var top_uv := PackedVector2Array()
	var bottom_uv := PackedVector2Array()
	var x: float = x0
	while x <= x1 + 0.01:
		var cy: float = _road_cy(x)
		var p_top := Vector2(x, cy - HALF_W)
		var p_bot := Vector2(x, cy + HALF_W)
		top.append(p_top)
		bottom.append(p_bot)
		top_uv.append(p_top - center)
		bottom_uv.append(p_bot - center)
		x += step
	bottom.reverse()
	bottom_uv.reverse()
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	pts.append_array(top)
	pts.append_array(bottom)
	uvs.append_array(top_uv)
	uvs.append_array(bottom_uv)
	var cols := PackedColorArray()
	cols.resize(pts.size())
	cols.fill(Color.WHITE)
	draw_polygon(pts, cols, uvs)


## 与 arena_ground.gd::_path_y 保持同一路心线（着色器内 road_cy 亦同）。
func _road_cy(x: float) -> float:
	return GameData.road_y(x)
