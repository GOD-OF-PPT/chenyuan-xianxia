shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec4 stone_light : source_color = vec4(0.36, 0.43, 0.45, 1.0);
uniform vec4 stone_dark : source_color = vec4(0.22, 0.28, 0.30, 1.0);
uniform vec4 moss_col : source_color = vec4(0.17, 0.29, 0.23, 1.0);
uniform float tile_scale = 1.15;
uniform float wetness : hint_range(0.0, 1.0) = 0.72;
uniform float anim_time = 0.0;

varying vec3 v_wpos;
varying vec3 v_vcol;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

// 江南烟雨错缝条石青石板（Running-Bond Cut Bluestone Slabs，彻底消灭黄色 Voronoi 长颈鹿斑块！）
vec3 eval_cut_bluestone(vec2 w_xz, float scale_mul, float micro_n) {
	vec2 p = w_xz * scale_mul;
	// 微量手工铺石自然弧度扰动，避免工业死板直线但保持真实江南长条青石板规制
	float wobble = (vnoise(p * 0.65) - 0.5) * 0.08;
	float row_y = p.y * 2.15 + wobble;
	float row_id = floor(row_y);
	float fy = fract(row_y);

	// 奇偶行错缝 0.5 + 每行微幅随机错位
	float row_shift = mod(row_id, 2.0) * 0.5 + hash21(vec2(row_id, 11.7)) * 0.18;
	float col_x = p.x * 1.05 + row_shift + wobble * 0.6;
	float col_id = floor(col_x);
	float fx = fract(col_x);

	float edge_x = min(fx, 1.0 - fx) * 1.9;
	float edge_y = min(fy, 1.0 - fy);
	float edge_d = min(edge_x, edge_y);

	float joint_mask = smoothstep(0.035, 0.095, edge_d);
	float bevel_hi = smoothstep(0.09, 0.16, edge_d) * (1.0 - smoothstep(0.16, 0.26, edge_d));
	float slab_hash = hash21(vec2(col_id, row_id));

	// 铁錾斜凿细纹
	float chisel = 0.5 + 0.5 * sin((w_xz.x * 26.0 + w_xz.y * 19.0) + slab_hash * 6.28);
	return vec3(joint_mask, slab_hash * 0.78 + chisel * 0.14 + bevel_hi * 0.18 + micro_n * 0.08, edge_d);
}

vec3 clamp_mineral(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (cmax > 0.82) {
		c *= 0.82 / cmax;
	}
	if (sat > 0.72) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.72 / sat);
	}
	return clamp(c, vec3(0.0), vec3(0.82));
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_vcol = COLOR.rgb;
}

void fragment() {
	float road_w = clamp(v_vcol.r, 0.0, 1.0);
	float moss_bias = clamp(v_vcol.g, 0.0, 1.0);

	float macro = vnoise(v_wpos.xz * 0.28);
	float mid_n = vnoise(v_wpos.xz * 1.15 + vec2(4.2, 1.7));
	float micro = vnoise(v_wpos.xz * 4.8);
	float grass_blades = vnoise(vec2(v_wpos.x * 16.0, v_wpos.z * 5.5));

	vec3 bs = eval_cut_bluestone(v_wpos.xz, tile_scale, micro);
	float joint_mask = bs.x;
	float slab_tone = clamp(bs.y, 0.0, 1.0);

	float puddle = smoothstep(0.52, 0.74, vnoise(v_wpos.xz * 0.52 + vec2(3.1, 7.4))) * wetness * road_w;

	// 雨滴落入积水洼的同心涟漪细圈
	vec2 rcell = floor(v_wpos.xz * 1.45);
	vec2 rf = fract(v_wpos.xz * 1.45) - 0.5;
	float phase = fract(anim_time * 0.85 + hash21(rcell));
	float ring = smoothstep(0.034, 0.0, abs(length(rf) - phase * 0.40)) * (1.0 - phase) * puddle;

	vec3 slab_col = mix(stone_dark.rgb, stone_light.rgb, 0.22 + 0.66 * slab_tone);
	vec3 mortar_col = mix(stone_dark.rgb * 0.52, moss_col.rgb * 0.82, smoothstep(0.32, 0.78, mid_n + (1.0 - road_w) * 0.55));
	slab_col = mix(mortar_col, slab_col, joint_mask);

	// 江南岸坡芳草苔痕细肌理（拒绝平涂塑料绿）
	vec3 turf_deep = moss_col.rgb * 0.62;
	vec3 turf_mid = vec3(0.20, 0.33, 0.26);
	vec3 turf_tip = vec3(0.28, 0.41, 0.31);
	vec3 meadow_col = mix(turf_deep, turf_mid, macro * 0.55 + mid_n * 0.45);
	meadow_col = mix(meadow_col, turf_tip, smoothstep(0.45, 0.85, grass_blades) * 0.42);
	// 散落细碎卵石点缀
	float pebble = smoothstep(0.84, 0.92, vnoise(v_wpos.xz * 7.8));
	meadow_col = mix(meadow_col, stone_dark.rgb * 1.05, pebble * 0.38);

	// 街巷路缘压边长条石（Roadside Stone Curb）与接地暗缝
	float edge_band = road_w + (mid_n - 0.5) * 0.16;
	float road_mask = smoothstep(0.36, 0.52, edge_band);
	float curb_band = smoothstep(0.34, 0.41, edge_band) * (1.0 - smoothstep(0.49, 0.56, edge_band));
	float curb_joint = smoothstep(0.04, 0.11, fract((v_wpos.x + v_wpos.z) * 1.1));
	vec3 curb_col = mix(stone_dark.rgb * 0.62, stone_light.rgb * 1.08, curb_joint);

	vec3 col = mix(meadow_col, slab_col, road_mask);
	col = mix(col, curb_col, curb_band * 0.82);
	col *= 1.0 - 0.18 * exp(-pow((edge_band - 0.36) * 9.0, 2.0));
	col = mix(col, moss_col.rgb * 0.80, moss_bias * 0.22 * (1.0 - road_mask));

	// 雨水天青镜面微光
	vec3 sky_refl = vec3(0.44, 0.52, 0.54);
	col = mix(col, sky_refl, puddle * 0.28 + ring * 0.26);

	ALBEDO = clamp_mineral(col);
	ROUGHNESS = mix(0.86, 0.18, puddle);
	SPECULAR = mix(0.10, 0.56, puddle);
}

void light() {
	float ndotl = max(0.0, dot(NORMAL, LIGHT));
	if (LIGHT_IS_DIRECTIONAL) {
		float cel = smoothstep(0.04, 0.26, ndotl);
		vec3 half_v = normalize(LIGHT + VIEW);
		float spec = pow(max(0.0, dot(NORMAL, half_v)), 28.0) * (1.0 - ROUGHNESS) * 0.12;
		DIFFUSE_LIGHT += (LIGHT_COLOR * 0.34) * (0.46 + 0.54 * cel) * ATTENUATION;
		SPECULAR_LIGHT += clamp_mineral((LIGHT_COLOR * 0.34) * spec * ATTENUATION);
	} else {
		// 收敛街灯暖光漫溢半径（防止整条街变黄泥色），同时完整保留丹炉近距暖火光晕！
		float falloff = pow(ATTENUATION, 1.05) * (0.42 + 0.58 * ndotl);
		vec3 norm_l = LIGHT_COLOR * 0.22;
		DIFFUSE_LIGHT += min(norm_l * 1.18, vec3(1.08, 0.70, 0.52)) * falloff;
		if (LIGHT_COLOR.r > LIGHT_COLOR.b * 1.25) {
			SPECULAR_LIGHT += clamp_mineral(min(norm_l * 0.45, vec3(0.32, 0.17, 0.03)) * falloff);
		}
	}
}
