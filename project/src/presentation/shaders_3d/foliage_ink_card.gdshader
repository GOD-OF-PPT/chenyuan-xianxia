shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform sampler2D foliage_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roof_alpha : hint_range(0.15, 1.0) = 1.0;
uniform float sway_strength : hint_range(0.0, 0.25) = 0.055;
uniform float anim_time = 0.0;

varying vec3 v_vert_col;
varying float v_height_ao;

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
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// 烟雨微风拂叶摆动（树冠外缘与柳丝下端随风轻摇）
	float flex = clamp(1.0 - UV.y, 0.15, 1.0);
	float wave = sin(anim_time * 1.85 + wpos.x * 0.9 + wpos.z * 0.7) * sway_strength * flex;
	VERTEX.x += wave;
	VERTEX.z += wave * 0.45;
	v_vert_col = COLOR.rgb;
	v_height_ao = COLOR.a;
}

void fragment() {
	vec4 tex_c = texture(foliage_tex, UV);
	ALPHA = tex_c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.36;

	if (roof_alpha < 0.99) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (roof_alpha < bayer) {
			discard;
		}
	}

	vec3 base = tex_c.rgb * v_vert_col * tint_color.rgb * mix(0.66, 1.06, v_height_ao);
	ALBEDO = clamp_mineral(base);
	ROUGHNESS = 0.78;
	SPECULAR = 0.12;
	BACKLIGHT = vec3(0.18, 0.28, 0.22);
}

void light() {
	// 球面法线传递体积受光：无论正背面叶片均呈现温润青绿团簇层次，绝无交叉纸片死黑伪影
	float ndotl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float wrap = smoothstep(-0.32, 0.28, ndotl);
		float tip_hi = smoothstep(0.52, 0.85, ndotl);
		vec3 shade_col = vec3(0.46, 0.58, 0.60);
		vec3 lit = mix(shade_col * 0.58, vec3(0.98, 1.0, 0.96), wrap) + vec3(0.07, 0.10, 0.08) * tip_hi;
		DIFFUSE_LIGHT += (LIGHT_COLOR * 0.34) * lit * mix(0.52, 1.0, ATTENUATION);
	} else {
		float falloff = ATTENUATION * (0.45 + 0.55 * max(0.0, ndotl));
		DIFFUSE_LIGHT += min((LIGHT_COLOR * 0.18), vec3(0.65, 0.52, 0.42)) * falloff;
	}
}
