shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

// TA-11 ② / G-C6: 对象池化 3D 水墨残影着色器（瞬身零实例化、水墨飞白消散、零霓虹）

uniform vec4 ink_col : source_color = vec4(0.08, 0.16, 0.19, 1.0);
uniform vec4 rim_col : source_color = vec4(0.42, 0.72, 0.68, 1.0);
uniform float fade_progress : hint_range(0.0, 1.0) = 0.0;
uniform float base_alpha : hint_range(0.0, 0.9) = 0.56;

varying float v_local_y;
varying vec2 v_world_xz;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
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

vec3 clamp_ink_gamut(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (sat > 0.64) {
		float luma = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(luma), c, 0.64 / sat);
	}
	return clamp(c, vec3(0.0), vec3(0.95));
}

void vertex() {
	v_local_y = VERTEX.y;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_xz = wp.xz;
}

void fragment() {
	vec3 n_f = FRONT_FACING ? normalize(NORMAL) : -normalize(NORMAL);
	vec3 v_cam = (PROJECTION_MATRIX[3][3] > 0.5) ? vec3(0.0, 0.0, 1.0) : normalize(-VERTEX);
	float ndotv = clamp(abs(dot(n_f, v_cam)), 0.0, 1.0);
	float rim = pow(1.0 - ndotv, 1.75);

	float height_t = clamp(v_local_y / 1.75, 0.0, 1.0);
	float n_grain = vnoise(vec2(v_local_y * 6.5 + fade_progress * 3.0, (v_world_xz.x + v_world_xz.y) * 4.5));
	float ink_pattern = n_grain * 0.62 + height_t * 0.24 + rim * 0.24;
	float dissolve_edge = smoothstep(0.26, 1.0, fade_progress) * 0.90;
	float dissolve = smoothstep(dissolve_edge - 0.18, dissolve_edge + 0.14, ink_pattern);
	float foot_fade = smoothstep(0.02, 0.20, v_local_y);
	float life_fade = pow(clamp(1.0 - fade_progress, 0.0, 1.0), 0.75);
	float life_a = life_fade * base_alpha * foot_fade * mix(0.68, 1.0, rim) * dissolve;

	if (life_a <= 0.01) {
		discard;
	}
	vec3 col = mix(ink_col.rgb, rim_col.rgb * 1.12, clamp(rim * 0.92 + 0.22, 0.0, 1.0));
	ALBEDO = clamp_ink_gamut(col);
	ALPHA = clamp(life_a, 0.0, 0.82);
}
