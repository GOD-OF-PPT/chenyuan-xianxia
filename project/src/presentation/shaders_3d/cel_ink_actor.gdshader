shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 rim_color : source_color = vec4(0.56, 0.78, 0.76, 0.26);
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform float occlusion_tint : hint_range(0.0, 1.0) = 0.0;
uniform float ground_ao_height = 0.68;
uniform bool use_face_tex = false;
uniform sampler2D face_tex : source_color, filter_linear_mipmap, repeat_disable;

varying float v_local_y;
varying vec3 v_vert_col;
varying float v_tag;

vec3 clamp_mineral(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (cmax > 0.88) {
		c *= 0.88 / cmax;
	}
	if (sat > 0.80) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.80 / sat);
	}
	return clamp(c, vec3(0.0), vec3(0.88));
}

void vertex() {
	v_local_y = max(0.0, VERTEX.y);
	v_vert_col = COLOR.rgb;
	v_tag = COLOR.a;
}

void fragment() {
	if (alpha_mul < 0.99) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (alpha_mul < bayer) {
			discard;
		}
	}

	float is_face = step(0.48, v_tag) * (1.0 - step(0.52, v_tag));
	float is_hair = step(0.60, v_tag) * (1.0 - step(0.64, v_tag));
	float is_silk_brocade = step(0.72, v_tag) * (1.0 - step(0.78, v_tag));
	float is_metal_blade = step(0.84, v_tag) * (1.0 - step(0.88, v_tag));
	float is_emissive = step(0.97, v_tag);

	float ao = mix(0.66, 1.0, smoothstep(0.02, ground_ao_height, v_local_y));
	ao = mix(ao, 1.0, is_face);
	vec3 base = v_vert_col * tint_color.rgb * ao;
	float rough_out = 0.82;
	float spec_out = 0.10;

	if (is_face > 0.5 && use_face_tex) {
		vec4 fc = texture(face_tex, clamp(UV, vec2(0.02), vec2(0.98)));
		base = fc.rgb * tint_color.rgb;
		rough_out = 0.78;
		spec_out = 0.06;
	} else if (is_hair > 0.5) {
		// 水墨乌发丝缕纹理与青丝环状柔光（杜绝死黑一团）
		float strand = 0.5 + 0.5 * sin(UV.x * 96.0);
		float halo = exp(-pow((UV.y - 0.34) * 5.2, 2.0)) * (0.65 + 0.35 * strand);
		base = v_vert_col * (0.92 + 0.12 * strand) + vec3(0.11, 0.16, 0.18) * halo;
		rough_out = 0.48;
		spec_out = 0.28;
	} else if (is_silk_brocade > 0.5) {
		// 宋明云锦暗花织纹（细腻菱格与祥云丝光）
		float damask = sin(UV.x * 42.0 + sin(UV.y * 28.0) * 1.4) * cos(UV.y * 42.0);
		float weave = 0.95 + 0.07 * smoothstep(-0.2, 0.6, damask);
		base *= weave;
		rough_out = 0.64;
		spec_out = 0.20;
	} else if (is_metal_blade > 0.5) {
		// 寒铁双刃剑脊亮泽
		float fuller = 0.88 + 0.22 * exp(-pow((UV.x - 0.5) * 6.0, 2.0));
		base *= fuller;
		rough_out = 0.26;
		spec_out = 0.62;
	} else {
		float weave_f = 0.97 + 0.03 * sin(UV.x * 80.0) * cos(UV.y * 80.0);
		base *= weave_f;
	}

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	base += rim_color.rgb * (fresnel * rim_color.a * (1.0 - is_face * 0.82));
	if (occlusion_tint > 0.01) {
		base = mix(base, vec3(0.36, 0.54, 0.56), occlusion_tint * 0.45);
	}

	ALBEDO = clamp_mineral(base);
	ROUGHNESS = rough_out;
	SPECULAR = spec_out;
	vec3 flash_col = vec3(0.86, 0.80, 0.66) * hit_flash * 0.72;
	vec3 eye_glow = v_vert_col * is_emissive * 0.35;
	EMISSION = clamp_mineral(flash_col + eye_glow);
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float cel_main = smoothstep(-0.10, 0.14, ndotl);
		float cel_hi = smoothstep(0.55, 0.76, ndotl);
		vec3 shadow_tint = vec3(0.68, 0.74, 0.80);
		vec3 lit_factor = mix(shadow_tint * 0.56, vec3(0.97), cel_main) + vec3(0.08) * cel_hi * (1.0 - ROUGHNESS);
		DIFFUSE_LIGHT += (LIGHT_COLOR * 0.35) * lit_factor * ATTENUATION;
	} else {
		float falloff = ATTENUATION * ATTENUATION * (0.38 + 0.62 * max(0.0, ndotl));
		DIFFUSE_LIGHT += min((LIGHT_COLOR * 0.20), vec3(0.82, 0.60, 0.48)) * falloff;
	}
}
