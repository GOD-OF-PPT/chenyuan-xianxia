shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec4 deep_col : source_color = vec4(0.08, 0.19, 0.23, 1.0);
uniform vec4 shallow_col : source_color = vec4(0.17, 0.34, 0.36, 1.0);
uniform vec4 foam_col : source_color = vec4(0.56, 0.68, 0.67, 1.0);
uniform float anim_time = 0.0;

varying vec3 v_wpos;
varying float v_edge;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

// 黄金角旋转多倍频连续水波（彻底根除轴对齐正方形马赛克方块伪影！）
float smooth_water_wave(vec2 p, float t) {
	const mat2 rot1 = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	const mat2 rot2 = mat2(vec2(0.48, 0.877), vec2(-0.877, 0.48));
	vec2 q1 = rot1 * p * 1.35 + vec2(t * 0.42, -t * 0.28);
	vec2 q2 = rot2 * p * 2.45 + vec2(-t * 0.34, t * 0.51);
	vec2 q3 = rot1 * (rot2 * p) * 4.20 + vec2(t * 0.65, t * 0.22);

	float w = 0.0;
	w += 0.50 * (0.5 + 0.5 * sin(q1.x + 0.7 * cos(q1.y)));
	w += 0.32 * (0.5 + 0.5 * sin(q2.y + 0.8 * sin(q2.x)));
	w += 0.18 * (0.5 + 0.5 * cos(q3.x - q3.y));
	return w;
}

vec3 clamp_mineral(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	if (cmax > 0.82) {
		c *= 0.82 / cmax;
	}
	return clamp(c, vec3(0.0), vec3(0.82));
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_edge = COLOR.r;
	float wave = sin(v_wpos.x * 1.4 + anim_time * 1.6) * cos(v_wpos.z * 1.1 - anim_time * 1.2) * 0.025;
	VERTEX.y += wave;
}

void fragment() {
	float h0 = smooth_water_wave(v_wpos.xz, anim_time);
	float hx = smooth_water_wave(v_wpos.xz + vec2(0.08, 0.0), anim_time);
	float hz = smooth_water_wave(v_wpos.xz + vec2(0.0, 0.08), anim_time);
	vec3 wave_n = normalize(vec3((h0 - hx) * 2.2, 1.0, (h0 - hz) * 2.2));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(wave_n, 0.0)).xyz, 0.65));

	// 雨滴落水细密随机涟漪圈（每格随机偏移与稀疏触发，杜绝棋盘阵感！）
	vec2 rcell = floor(v_wpos.xz * 1.15);
	vec2 rjit = (vec2(hash21(rcell + vec2(3.1, 7.9)), hash21(rcell + vec2(19.7, 11.3))) - 0.5) * 0.48;
	vec2 rf = fract(v_wpos.xz * 1.15) - 0.5 - rjit;
	float r_active = step(0.40, hash21(rcell + vec2(5.7, 23.1)));
	float rphase = fract(anim_time * (0.62 + 0.25 * hash21(rcell)) + hash21(rcell + vec2(13.0, 2.0)));
	float rain_ring = r_active * smoothstep(0.028, 0.0, abs(length(rf) - rphase * 0.34)) * (1.0 - rphase);

	// 沿岸白墙黛瓦与乌篷红灯的水波拉丝倒影
	float shore_prox = clamp(1.0 - abs(v_wpos.z - 5.8) * 0.22, 0.0, 1.0);
	float wall_shimmer = smoothstep(0.48, 0.78, sin(v_wpos.x * 0.9 + (h0 - 0.5) * 3.6) * 0.5 + 0.5) * shore_prox;
	float lantern_glint = smoothstep(0.76, 0.96, sin(v_wpos.x * 2.1 + (h0 - 0.5) * 5.2) * 0.5 + 0.5) * shore_prox;

	float shimmer_band = smoothstep(0.64, 0.80, h0);
	float bank_foam = smoothstep(0.76, 0.97, v_edge + (h0 - 0.5) * 0.22);

	vec3 col = mix(deep_col.rgb, shallow_col.rgb, h0 * 0.62 + v_edge * 0.28);
	col = mix(col, vec3(0.32, 0.42, 0.44), wall_shimmer * 0.24);
	col += vec3(0.42, 0.20, 0.10) * lantern_glint * 0.22;
	col = mix(col, foam_col.rgb, shimmer_band * 0.18 + bank_foam * 0.44 + rain_ring * 0.24);

	ALBEDO = clamp_mineral(col);
	ROUGHNESS = 0.16;
	SPECULAR = 0.58;
}

void light() {
	float ndotl = max(0.0, dot(NORMAL, LIGHT));
	vec3 half_v = normalize(LIGHT + VIEW);
	float spec = pow(max(0.0, dot(NORMAL, half_v)), 36.0) * 0.22;
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += (LIGHT_COLOR * 0.34) * (0.58 + 0.42 * ndotl) * mix(0.65, 1.0, ATTENUATION);
		SPECULAR_LIGHT += clamp_mineral((LIGHT_COLOR * 0.34) * spec);
	} else {
		float falloff = ATTENUATION * (0.45 + 0.55 * ndotl);
		DIFFUSE_LIGHT += min((LIGHT_COLOR * 0.22), vec3(0.75, 0.52, 0.38)) * falloff;
		SPECULAR_LIGHT += clamp_mineral(min((LIGHT_COLOR * 0.22) * spec * 1.4, vec3(0.36, 0.20, 0.08)) * falloff);
	}
}
