shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform vec4 core_col : source_color = vec4(0.76, 0.84, 0.80, 1.0);
uniform vec4 edge_col : source_color = vec4(0.28, 0.62, 0.60, 1.0);
uniform vec4 ink_tail_col : source_color = vec4(0.10, 0.16, 0.19, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.35;
uniform float opacity : hint_range(0.0, 1.0) = 0.92;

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
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (cmax > 0.86) {
		c *= 0.86 / cmax;
	}
	if (sat > 0.78) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.78 / sat);
	}
	return clamp(c, vec3(0.0), vec3(0.86));
}

void fragment() {
	// UV.x = 0 (tail) -> 1 (leading sword tip); UV.y = 0 (inner radius) -> 1 (outer blade edge)
	float sweep_head = smoothstep(1.0, 0.78, abs(UV.x - (0.25 + progress * 0.65)) * 1.45);
	float arc_window = smoothstep(0.0, 0.18, UV.x) * smoothstep(1.0, 0.86, UV.x);
	float streak = vnoise(vec2(UV.x * 8.0 - progress * 4.0, UV.y * 18.0));

	float radial = smoothstep(0.06, 0.72, UV.y) * smoothstep(1.0, 0.90, UV.y);
	float feibai = smoothstep(0.22, 0.75, streak + UV.y * 0.45);
	float alpha = arc_window * radial * feibai * (1.0 - progress * 0.65) * opacity * sweep_head +
		arc_window * smoothstep(0.76, 0.96, UV.y) * smoothstep(1.0, 0.94, UV.y) * (1.0 - progress * 0.55) * opacity;

	vec3 col = mix(ink_tail_col.rgb, edge_col.rgb, smoothstep(0.15, 0.75, UV.x));
	col = mix(col, core_col.rgb, smoothstep(0.68, 0.94, UV.y) * smoothstep(0.35, 0.88, UV.x));

	ALBEDO = clamp_mineral(col);
	ALPHA = clamp(alpha, 0.0, 0.94);
}
