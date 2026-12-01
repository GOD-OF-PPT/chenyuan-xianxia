shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec4 deep_col : source_color = vec4(0.10, 0.21, 0.25, 1.0);
uniform vec4 shallow_col : source_color = vec4(0.20, 0.37, 0.39, 1.0);
uniform vec4 foam_col : source_color = vec4(0.58, 0.70, 0.69, 1.0);
uniform float anim_time = 0.0;

varying vec3 v_wpos;
varying float v_edge;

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

vec3 clamp_mineral(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	if (cmax > 0.84) {
		c *= 0.84 / cmax;
	}
	return clamp(c, vec3(0.0), vec3(0.84));
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_edge = COLOR.r;
	float wave = sin(v_wpos.x * 1.6 + anim_time * 1.9) * cos(v_wpos.z * 1.3 - anim_time * 1.4) * 0.035;
	VERTEX.y += wave;
}

void fragment() {
	vec2 uv1 = v_wpos.xz * 0.85 + vec2(anim_time * 0.16, -anim_time * 0.11);
	vec2 uv2 = v_wpos.xz * 1.65 + vec2(-anim_time * 0.12, anim_time * 0.18);
	float w1 = vnoise(uv1);
	float w2 = vnoise(uv2);
	float ripple = w1 * 0.55 + w2 * 0.45;

	float caustic = smoothstep(0.62, 0.78, ripple);
	float bank_foam = smoothstep(0.72, 0.96, v_edge + ripple * 0.18);

	vec3 col = mix(deep_col.rgb, shallow_col.rgb, ripple * 0.75 + v_edge * 0.35);
	col = mix(col, foam_col.rgb, caustic * 0.28 + bank_foam * 0.52);

	ALBEDO = clamp_mineral(col);
	ROUGHNESS = 0.18;
	SPECULAR = 0.62;
}

void light() {
	vec3 half_v = normalize(LIGHT + VIEW);
	float spec = pow(max(0.0, dot(NORMAL, half_v)), 32.0) * 0.52;
	DIFFUSE_LIGHT += clamp_mineral((ALBEDO * 0.82 + LIGHT_COLOR * spec) * LIGHT_COLOR * mix(0.55, 1.0, ATTENUATION));
}
