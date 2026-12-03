shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

uniform vec4 core_col : source_color = vec4(0.82, 0.86, 0.84, 1.0);
uniform vec4 edge_col : source_color = vec4(0.28, 0.64, 0.62, 1.0);
uniform vec4 ink_tail_col : source_color = vec4(0.08, 0.14, 0.17, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.35;
uniform float opacity : hint_range(0.0, 1.0) = 0.94;
uniform bool use_slash_tex = false;
uniform sampler2D slash_tex : source_color, filter_linear_mipmap, repeat_disable;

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
	// UV.x = 0 (tail) -> 1 (leading sword tip); UV.y = 0 (inner ink wake) -> 1 (outer razor edge)
	float head_pos = clamp(0.22 + progress * 0.76, 0.0, 1.05);
	float sweep_mask = smoothstep(head_pos + 0.08, head_pos - 0.04, UV.x) * smoothstep(max(0.0, progress - 0.52), min(1.0, progress + 0.18), UV.x + 0.25);
	float arc_window = smoothstep(0.0, 0.14, UV.x) * smoothstep(1.0, 0.90, UV.x);
	float life_fade = (1.0 - pow(progress, 1.35) * 0.72) * opacity;

	vec3 col = edge_col.rgb;
	float alpha = 0.0;
	if (use_slash_tex) {
		vec4 st = texture(slash_tex, clamp(UV, vec2(0.01), vec2(0.99)));
		float dyn_streak = 0.82 + 0.28 * vnoise(vec2(UV.x * 10.0 - progress * 5.0, UV.y * 22.0));
		col = mix(ink_tail_col.rgb, edge_col.rgb, clamp(st.g * 1.25 + UV.x * 0.35, 0.0, 1.0));
		col = mix(col, core_col.rgb, clamp(st.r * 1.45 + smoothstep(0.82, 0.97, UV.y) * 0.65, 0.0, 1.0));
		alpha = st.a * dyn_streak * sweep_mask * arc_window * life_fade * 1.28;
	} else {
		float streak = vnoise(vec2(UV.x * 8.0 - progress * 4.0, UV.y * 18.0));
		float radial = smoothstep(0.06, 0.72, UV.y) * smoothstep(1.0, 0.90, UV.y);
		float feibai = smoothstep(0.22, 0.75, streak + UV.y * 0.45);
		alpha = (arc_window * radial * feibai + arc_window * smoothstep(0.76, 0.96, UV.y) * smoothstep(1.0, 0.94, UV.y)) * sweep_mask * life_fade;
		col = mix(ink_tail_col.rgb, edge_col.rgb, smoothstep(0.15, 0.75, UV.x));
		col = mix(col, core_col.rgb, smoothstep(0.68, 0.94, UV.y) * smoothstep(0.35, 0.88, UV.x));
	}

	ALBEDO = clamp_mineral(col);
	ALPHA = clamp(alpha, 0.0, 0.95);
}
