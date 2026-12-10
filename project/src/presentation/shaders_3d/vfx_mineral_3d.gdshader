shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

// TA-11 ② / AB-16 ②: 宋明矿物颜料与墨线飞白三维战斗特效着色器
// 用于三维五行法术（火莲/水龙/金剑阵/土岩柱/木莲风刃）、飞剑流光、武器实采样拖尾丝带、同伴协战法阵与破罡冲击环。
// 严格遵循宋明矿色色域（饱和度 <= 0.68，HDR 峰值可控 <= 1.14，0% 刺眼霓虹）与墨色外轮廓笔触。

uniform vec4 core_col : source_color = vec4(0.86, 0.88, 0.85, 1.0);
uniform vec4 mineral_col : source_color = vec4(0.34, 0.62, 0.60, 1.0);
uniform vec4 ink_col : source_color = vec4(0.09, 0.14, 0.17, 1.0);
uniform sampler2D fx_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool use_tex = false;
uniform bool is_ribbon = false;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.92;
uniform float feibai_strength : hint_range(0.0, 1.0) = 0.56;
uniform float ink_rim_strength : hint_range(0.0, 1.0) = 0.54;
uniform float scroll_speed = 2.8;
uniform float time_sec = 0.0;
uniform float hdr_cap : hint_range(0.85, 1.18) = 1.10;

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

vec3 clamp_mineral_gamut(vec3 c, float max_hdr) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (sat > 0.66) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.66 / sat);
	}
	if (cmax > max_hdr) {
		c *= max_hdr / cmax;
	}
	return max(c, vec3(0.0));
}

void fragment() {
	vec3 n_f = FRONT_FACING ? normalize(NORMAL) : -normalize(NORMAL);
	vec3 v_cam = (PROJECTION_MATRIX[3][3] > 0.5) ? vec3(0.0, 0.0, 1.0) : normalize(-VERTEX);
	float ndotv = clamp(abs(dot(n_f, v_cam)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 1.85);

	vec2 grain_uv = vec2(UV.x * 7.5 - time_sec * scroll_speed, UV.y * 14.0);
	float grain_fw = length(fwidth(grain_uv));
	float grain_atten = 1.0 - smoothstep(0.35, 1.25, grain_fw);
	float paper_grain = mix(0.55, vnoise(grain_uv), grain_atten);
	float feibai_mask = mix(1.0, smoothstep(0.18, 0.72, paper_grain + UV.y * 0.36), feibai_strength);

	vec3 col = mix(ink_col.rgb, mineral_col.rgb, clamp(UV.y * 0.78 + 0.22, 0.0, 1.0));
	col *= COLOR.rgb;
	float alpha = COLOR.a * opacity;

	if (is_ribbon) {
		// 真实剑尖-剑柄三维拖尾：UV.x = 0(尾) -> 1(最新剑刃), UV.y = 0(近剑柄墨尾) -> 1(剑尖锋芒)
		float tail_fade = smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.92, UV.x);
		float blade_edge = smoothstep(0.76, 0.96, UV.y) * smoothstep(0.20, 0.85, UV.x);
		float inner_ink = 1.0 - smoothstep(0.0, 0.34, UV.y);
		float edge_feather = smoothstep(0.0, 0.14, UV.y) * smoothstep(1.0, 0.92, UV.y);
		col = mix(mineral_col.rgb, ink_col.rgb, inner_ink * 0.78 + (1.0 - UV.x) * 0.45);
		col = mix(col, core_col.rgb * hdr_cap, blade_edge * 0.95);
		alpha = tail_fade * edge_feather * feibai_mask * opacity * (0.72 + 0.28 * blade_edge);
	} else {
		float core_band = smoothstep(0.58, 0.92, UV.y) * (0.65 + 0.35 * COLOR.r);
		col = mix(col, core_col.rgb * hdr_cap, core_band * 0.78);
		if (use_tex) {
			vec4 tx = texture(fx_tex, clamp(UV, vec2(0.005), vec2(0.995)));
			col = mix(col, tx.rgb * core_col.rgb, 0.55);
			alpha *= tx.a;
		}
		// 宋明浓墨勾边轮廓（Fresnel 轮廓或 UV 边缘墨线）
		float ink_edge = clamp(fresnel * ink_rim_strength * 1.15, 0.0, 0.82);
		col = mix(col, ink_col.rgb, ink_edge * (1.0 - core_band * 0.55));
		// 寿命后段墨晕飞白消散
		float dissolve_t = smoothstep(0.58, 1.0, progress);
		float dissolve_cut = smoothstep(dissolve_t - 0.18, dissolve_t + 0.12, paper_grain * 0.72 + 0.28);
		alpha *= mix(1.0, feibai_mask, 0.48) * mix(1.0, dissolve_cut, dissolve_t) * (1.0 - pow(progress, 1.65) * 0.88);
	}

	if (alpha <= 0.012) {
		discard;
	}
	ALBEDO = clamp_mineral_gamut(col, hdr_cap);
	ALPHA = clamp(alpha, 0.0, 0.92);
}
