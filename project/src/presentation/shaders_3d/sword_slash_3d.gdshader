shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

// 子系统 6（AB-12 / TA-07）：电影级宋明水墨飞白剑气与可控线性 HDR 锋芒微光着色器
// 1. 全程经 fwidth() 屏幕空间导数抗锯齿滤波，彻底消除弧形剑气边缘与飞白纹理锯齿闪烁；
// 2. 浓墨拖尾（ink_tail_col）压住暗部分量，唯有最外侧一线剑意寒芒（hdr_core_boost = 1.28）温和越过
//    Filmic HDR Bloom 阈值（1.16），严禁整片刀光糊成刺眼白团或高饱和霓虹（NeonPx == 0）。

uniform vec4 core_col : source_color = vec4(0.84, 0.89, 0.88, 1.0);
uniform vec4 edge_col : source_color = vec4(0.32, 0.62, 0.60, 1.0);
uniform vec4 ink_tail_col : source_color = vec4(0.07, 0.12, 0.15, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.35;
uniform float opacity : hint_range(0.0, 1.0) = 0.92;
uniform float hdr_core_boost : hint_range(1.0, 1.45) = 1.26;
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

float aa_smoothstep(float e0, float e1, float x) {
	float fw = max(fwidth(x) * 0.85, 0.004);
	return smoothstep(e0 - fw, e1 + fw, x);
}

vec3 clamp_sword_hdr(vec3 c, float max_hdr) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (sat > 0.68) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.68 / sat);
	}
	if (cmax > max_hdr) {
		c *= max_hdr / cmax;
	}
	return max(c, vec3(0.0));
}

void fragment() {
	// UV.x = 0 (tail) -> 1 (leading sword tip); UV.y = 0 (inner ink wake) -> 1 (outer razor edge)
	float head_pos = clamp(0.24 + progress * 0.74, 0.0, 1.04);
	float fw_u = max(fwidth(UV.x), 0.004);
	float fw_v = max(fwidth(UV.y), 0.004);

	float sweep_mask = smoothstep(head_pos + 0.07 + fw_u, head_pos - 0.04 - fw_u, UV.x)
		* smoothstep(max(0.0, progress - 0.54), min(1.0, progress + 0.16), UV.x + 0.24);
	float arc_window = smoothstep(0.0, 0.14 + fw_u, UV.x) * smoothstep(1.0, 0.90 - fw_u, UV.x);
	float life_fade = (1.0 - pow(progress, 1.35) * 0.72) * opacity;

	// Derivative-attenuated calligraphic feibai streaks (smoothly converges when sub-pixel!)
	vec2 streak_uv = vec2(UV.x * 9.0 - progress * 4.5, UV.y * 16.0);
	float streak_fw = length(fwidth(streak_uv));
	float streak_atten = 1.0 - smoothstep(0.35, 1.15, streak_fw);
	float streak = mix(0.55, vnoise(streak_uv), streak_atten);

	float razor_crest = aa_smoothstep(0.84, 0.96, UV.y) * smoothstep(1.0, 0.96 - fw_v, UV.y) * aa_smoothstep(0.32, 0.86, UV.x);

	vec3 col = edge_col.rgb;
	float alpha = 0.0;
	if (use_slash_tex) {
		vec4 st = texture(slash_tex, clamp(UV, vec2(0.01), vec2(0.99)));
		float dyn_streak = 0.84 + 0.24 * streak;
		col = mix(ink_tail_col.rgb, edge_col.rgb, clamp(st.g * 1.18 + UV.x * 0.32, 0.0, 1.0));
		col = mix(col, core_col.rgb * hdr_core_boost, clamp(st.r * 0.85 + razor_crest * 0.95, 0.0, 1.0));
		alpha = st.a * dyn_streak * sweep_mask * arc_window * life_fade * 1.18;
	} else {
		float radial = aa_smoothstep(0.08, 0.70, UV.y) * smoothstep(1.0, 0.91 - fw_v, UV.y);
		float feibai = aa_smoothstep(0.24, 0.74, streak + UV.y * 0.44);
		alpha = (arc_window * radial * feibai * 0.85 + arc_window * razor_crest) * sweep_mask * life_fade;
		col = mix(ink_tail_col.rgb, edge_col.rgb, aa_smoothstep(0.16, 0.74, UV.x));
		col = mix(col, core_col.rgb * hdr_core_boost, razor_crest);
	}

	ALBEDO = clamp_sword_hdr(col, hdr_core_boost);
	ALPHA = clamp(alpha * 1.08, 0.0, 0.95);
}
