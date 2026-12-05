shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// 子系统 2（AB-12 / TA-07）：去塑料化浅岸透底与深水青黛水体着色器
// - 浅岸透现水下青苔卵石底色，向河心平滑过渡至深邃青黛水色
// - 基于 fwidth(v_wpos.xz) 将远处高频涟漪平滑折叠入粗糙度（消除水波摩尔纹与高光白点闪烁）
// - 纵向拉丝天光与沿岸粉墙/乌篷红灯倒影

uniform vec4 deep_col : source_color = vec4(0.08, 0.19, 0.23, 1.0);
uniform vec4 shallow_col : source_color = vec4(0.22, 0.36, 0.34, 1.0);
uniform vec4 foam_col : source_color = vec4(0.62, 0.70, 0.68, 1.0);
uniform float anim_time = 0.0;
uniform sampler2D bottom_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D gobo_tex : filter_linear_mipmap, repeat_enable;

varying vec3 v_wpos;
varying float v_shore;
varying float v_vcoord;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float smooth_water_wave(vec2 p, float t, float hi_atten) {
	const mat2 rot1 = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	const mat2 rot2 = mat2(vec2(0.48, 0.877), vec2(-0.877, 0.48));
	vec2 q1 = rot1 * p * 1.15 + vec2(t * 0.36, -t * 0.22);
	vec2 q2 = rot2 * p * 2.35 + vec2(-t * 0.28, t * 0.42);
	vec2 q3 = rot1 * (rot2 * p) * 4.40 + vec2(t * 0.55, t * 0.18);

	float w = 0.54 * (0.5 + 0.5 * sin(q1.x + 0.65 * cos(q1.y)));
	w += 0.30 * (0.5 + 0.5 * sin(q2.y + 0.75 * sin(q2.x))) * mix(0.45, 1.0, hi_atten);
	w += 0.16 * (0.5 + 0.5 * cos(q3.x - q3.y)) * hi_atten;
	return w;
}

vec3 clamp_mineral(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (cmax > 0.86) {
		c *= 0.86 / cmax;
	}
	if (sat > 0.76) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.76 / sat);
	}
	return clamp(c, vec3(0.02), vec3(0.86));
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_shore = clamp(COLOR.r, 0.0, 1.0);
	v_vcoord = clamp(COLOR.g, 0.0, 1.0);
	float wave = sin(v_wpos.x * 1.2 + anim_time * 1.4) * cos(v_wpos.z * 0.95 - anim_time * 1.1) * 0.018;
	VERTEX.y += wave;
}

void fragment() {
	// 屏幕空间导数抗锯齿：远处高频涟漪自动衰减并转入粗糙度
	float px_footprint = length(fwidth(v_wpos.xz));
	float hi_atten = 1.0 - smoothstep(0.04, 0.20, px_footprint);

	float h0 = smooth_water_wave(v_wpos.xz, anim_time, hi_atten);
	float hx = smooth_water_wave(v_wpos.xz + vec2(0.09, 0.0), anim_time, hi_atten);
	float hz = smooth_water_wave(v_wpos.xz + vec2(0.0, 0.09), anim_time, hi_atten);
	vec3 wave_world_n = normalize(vec3((h0 - hx) * 1.85 * hi_atten, 1.0, (h0 - hz) * 2.15 * hi_atten));
	NORMAL = normalize((VIEW_MATRIX * vec4(wave_world_n, 0.0)).xyz);

	// 1) 浅岸透底（水下青石苔藓卵石肌理）vs 深水青黛色
	vec4 bed = texture(bottom_tex, v_wpos.xz * 0.26 + (wave_world_n.xz) * 0.06);
	vec3 submerged_stone = mix(vec3(0.18, 0.25, 0.21), vec3(0.32, 0.37, 0.31), bed.a);
	float depth_f = smoothstep(0.05, 0.78, 1.0 - v_shore);
	vec3 water_body = mix(mix(submerged_stone, shallow_col.rgb, 0.56), deep_col.rgb, depth_f);

	// 2) 纵向拉丝天光倒影与沿岸白墙/红灯暖影（Z 轴拉长、X 轴随横波微晃）
	float ripple_x = v_wpos.x + wave_world_n.x * 2.4;
	float sky_streak = smoothstep(0.35, 0.85, texture(gobo_tex, vec2(ripple_x * 0.045, v_wpos.z * 0.012)).r);
	float wall_refl = exp(-max(0.0, v_vcoord - 0.04) * 3.8) * (0.55 + 0.45 * sin(ripple_x * 0.85));
	float lantern_streak = exp(-max(0.0, v_vcoord - 0.02) * 3.2) * pow(0.5 + 0.5 * sin(ripple_x * 1.95 + 0.8), 6.0);

	vec3 col = mix(water_body, vec3(0.42, 0.50, 0.51), sky_streak * 0.24 * depth_f);
	col = mix(col, vec3(0.46, 0.48, 0.45), wall_refl * 0.22);
	col += vec3(0.52, 0.26, 0.12) * lantern_streak * 0.28;

	// 3) 经 fwidth 滤波的雨滴微圈与驳岸柔沫（拒绝粗白线）
	vec2 rcell = floor(v_wpos.xz * 1.10);
	vec2 rjit = (vec2(hash21(rcell + vec2(3.1, 7.9)), hash21(rcell + vec2(19.7, 11.3))) - 0.5) * 0.46;
	vec2 rf = fract(v_wpos.xz * 1.10) - 0.5 - rjit;
	float r_active = step(0.42, hash21(rcell + vec2(5.7, 23.1))) * hi_atten;
	float rphase = fract(anim_time * (0.60 + 0.22 * hash21(rcell)) + hash21(rcell + vec2(13.0, 2.0)));
	float r_fw = max(0.026, px_footprint * 1.4);
	float rain_ring = r_active * (1.0 - smoothstep(0.0, r_fw, abs(length(rf) - rphase * 0.34))) * (1.0 - rphase);

	float bank_edge = v_shore + (h0 - 0.5) * 0.14;
	float bank_foam = smoothstep(0.84 - max(fwidth(bank_edge), 0.03), 0.96, bank_edge);
	col = mix(col, foam_col.rgb, bank_foam * 0.28 + rain_ring * 0.20);

	// 驳岸下沿接触暗影（Embankment Contact AO）
	col *= mix(0.72, 1.0, smoothstep(0.0, 0.18, v_vcoord));

	// 几何法线方差高光抗锯齿（远处波纹自动转为微粗糙度）
	vec3 dndu = dFdx(NORMAL);
	vec3 dndv = dFdy(NORMAL);
	float n_var = dot(dndu, dndu) + dot(dndv, dndv);
	float base_r = mix(0.14, 0.28, 1.0 - hi_atten);

	ALBEDO = clamp_mineral(col);
	ROUGHNESS = clamp(sqrt(base_r * base_r + min(0.22, n_var * 0.55)), 0.10, 0.65);
	SPECULAR = 0.56;
}

void light() {
	vec3 world_l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
	float ndotl = max(0.0, dot(NORMAL, LIGHT));
	vec3 half_v = normalize(LIGHT + VIEW);
	float spec_exp = mix(18.0, 64.0, 1.0 - ROUGHNESS);
	float spec = min(0.75, pow(max(0.0, dot(NORMAL, half_v)), spec_exp) * (1.0 - ROUGHNESS) * 0.55);
	if (LIGHT_IS_DIRECTIONAL) {
		if (world_l.y > 0.0) {
			DIFFUSE_LIGHT += LIGHT_COLOR * (0.30 + 0.44 * ndotl) * mix(0.50, 1.0, ATTENUATION);
			SPECULAR_LIGHT += clamp_mineral(LIGHT_COLOR * spec * ATTENUATION);
		} else {
			DIFFUSE_LIGHT += LIGHT_COLOR * 0.34;
		}
	} else {
		float falloff = ATTENUATION * (0.42 + 0.58 * ndotl);
		DIFFUSE_LIGHT += min(LIGHT_COLOR * 0.28, vec3(0.82, 0.56, 0.38)) * falloff;
		SPECULAR_LIGHT += clamp_mineral(min(LIGHT_COLOR * spec * 1.5, vec3(0.50, 0.26, 0.10)) * falloff);
	}
}
