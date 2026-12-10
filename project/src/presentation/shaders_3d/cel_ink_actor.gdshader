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
uniform bool use_brocade_tex = false;
uniform sampler2D brocade_tex : filter_linear_mipmap, repeat_enable;
uniform bool painted_light_active = false;
uniform vec3 painted_shadow_tint = vec3(0.42, 0.47, 0.52);
uniform vec3 painted_local_light = vec3(1.0, 1.0, 1.0);

varying float v_local_y;
varying vec3 v_vert_col;
varying float v_tag;
varying float v_skin_flag;

vec3 linear_to_srgb_c(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - vec3(0.055), step(vec3(0.0031308), c));
}

vec3 srgb_to_linear_c(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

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
	v_skin_flag = step(0.38, COLOR.a) * (1.0 - step(0.54, COLOR.a));
}

void fragment() {
	if (alpha_mul <= 0.001) {
		discard;
	}
	float dither_thresh = painted_light_active ? 0.85 : 0.99;
	if (alpha_mul < dither_thresh) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (alpha_mul <= bayer) {
			discard;
		}
	}

	float is_hand_skin = step(0.38, v_tag) * (1.0 - step(0.44, v_tag));
	float is_face = step(0.48, v_tag) * (1.0 - step(0.53, v_tag));
	float is_hair = step(0.60, v_tag) * (1.0 - step(0.64, v_tag));
	float is_silk_brocade = step(0.72, v_tag) * (1.0 - step(0.78, v_tag));
	float is_metal_blade = step(0.84, v_tag) * (1.0 - step(0.88, v_tag));
	float is_emissive = step(0.97, v_tag);

	float ao = mix(0.78, 1.0, smoothstep(0.02, ground_ao_height, v_local_y));
	ao = mix(ao, 1.0, max(is_face, is_hand_skin * 0.65));
	vec3 base = v_vert_col * tint_color.rgb * ao;
	float rough_out = 0.80;
	float spec_out = 0.10;

	if (is_face > 0.5 && use_face_tex) {
		vec4 fc = texture(face_tex, clamp(UV, vec2(0.015), vec2(0.985)));
		base = fc.rgb * tint_color.rgb * 0.78;
		rough_out = 0.78;
		spec_out = 0.04;
	} else if (is_hand_skin > 0.5) {
		float knuckle_warm = 0.92 + 0.08 * cos(UV.y * 18.85);
		base = v_vert_col * tint_color.rgb * 0.76 * vec3(1.0, knuckle_warm * 0.97, knuckle_warm * 0.94);
		rough_out = 0.76;
		spec_out = 0.05;
	} else if (is_hair > 0.5) {
		float fw_h = fwidth(UV.x * 84.0);
		float strand = 0.5 + 0.5 * sin(UV.x * 84.0) * (1.0 - smoothstep(0.25, 0.85, fw_h));
		float halo = exp(-pow((UV.y - 0.30) * 5.0, 2.0)) * (0.55 + 0.45 * strand);
		base = v_vert_col * (0.92 + 0.10 * strand) + vec3(0.11, 0.16, 0.19) * halo;
		rough_out = 0.48;
		spec_out = 0.26;
	} else if (is_silk_brocade > 0.5) {
		if (use_brocade_tex) {
			vec4 bt = texture(brocade_tex, UV * 3.0);
			float motif = bt.r;
			float twill = bt.g;
			base *= (0.93 + 0.11 * motif + 0.04 * twill);
		}
		rough_out = 0.62;
		spec_out = 0.20;
	} else if (is_metal_blade > 0.5) {
		float fuller = 0.92 + 0.16 * exp(-pow((UV.x - 0.5) * 5.5, 2.0));
		base *= fuller;
		rough_out = 0.28;
		spec_out = 0.52;
	} else {
		float fw_l = fwidth(UV.x * 72.0);
		float leather_grain = 0.97 + 0.03 * sin(UV.x * 72.0) * cos(UV.y * 72.0) * (1.0 - smoothstep(0.25, 0.85, fw_l));
		base *= leather_grain;
		rough_out = 0.84;
		spec_out = 0.08;
	}

	if (!painted_light_active) {
		float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.4);
		base += rim_color.rgb * (fresnel * rim_color.a * 0.65 * (1.0 - max(is_face, is_hand_skin) * 0.85));
		if (occlusion_tint > 0.01) {
			base = mix(base, vec3(0.36, 0.54, 0.56), occlusion_tint * 0.45);
		}
	}

	vec3 dndu = dFdx(NORMAL);
	vec3 dndv = dFdy(NORMAL);
	float norm_var = dot(dndu, dndu) + dot(dndv, dndv);
	rough_out = clamp(sqrt(rough_out * rough_out + min(0.30, norm_var * 0.65)), 0.10, 0.98);

	ALBEDO = clamp_mineral(base);
	ROUGHNESS = painted_light_active ? 0.88 : rough_out;
	SPECULAR = painted_light_active ? 0.0 : spec_out;
	vec3 flash_col = vec3(0.86, 0.80, 0.66) * hit_flash * 0.72;
	vec3 eye_glow = v_vert_col * is_emissive * 0.42;
	EMISSION = clamp_mineral(flash_col + eye_glow);
}

void light() {
	vec3 world_l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
	float ndotl = dot(NORMAL, LIGHT);
	if (painted_light_active) {
		if (LIGHT_IS_DIRECTIONAL && world_l.y > 0.0) {
			vec3 alb_srgb = linear_to_srgb_c(ALBEDO);
			float band_mid = smoothstep(-0.18, -0.04, ndotl);
			float band_lit = smoothstep(0.24, 0.38, ndotl);
			float toon_s = mix(mix(0.84, 0.99, band_mid), 1.06, band_lit);
			float loc_s = clamp(mix(1.0, dot(painted_local_light, vec3(0.299, 0.587, 0.114)), 0.55), 0.84, 1.16);
			vec3 lit_srgb = clamp(alb_srgb * toon_s * loc_s, vec3(0.0), vec3(0.94));
			float lit_l = dot(lit_srgb, vec3(0.299, 0.587, 0.114));
			float st_l = max(0.05, dot(painted_shadow_tint, vec3(0.299, 0.587, 0.114)));
			lit_srgb = mix(lit_srgb, clamp(painted_shadow_tint * (lit_l / st_l), vec3(0.0), vec3(0.94)), (1.0 - band_mid) * 0.08);
			float fl = dot(lit_srgb, vec3(0.299, 0.587, 0.114));
			vec3 fin_lin = srgb_to_linear_c(clamp(mix(vec3(fl), lit_srgb, 0.92), vec3(0.0), vec3(0.94)));
			DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, fin_lin / max(ALBEDO, vec3(0.001)));
		}
	} else {
		if (LIGHT_IS_DIRECTIONAL) {
			if (world_l.y > 0.0) {
				if (v_skin_flag > 0.5) {
					float skin_wrap = clamp((ndotl + 0.36) / 1.36, 0.0, 1.0) * mix(0.42, 1.0, ATTENUATION);
					vec3 sss_warm = vec3(0.14, 0.08, 0.07) * (1.0 - skin_wrap);
					DIFFUSE_LIGHT += LIGHT_COLOR * (0.66 * skin_wrap) + sss_warm;
				} else {
					float cloth_wrap = clamp((ndotl + 0.22) / 1.22, 0.0, 1.0) * mix(0.36, 1.0, ATTENUATION);
					vec3 cool_shd = vec3(0.05, 0.08, 0.12) * (1.0 - cloth_wrap);
					vec3 half_v = normalize(LIGHT + VIEW);
					float spec = pow(max(0.0, dot(NORMAL, half_v)), mix(12.0, 48.0, 1.0 - ROUGHNESS)) * (1.0 - ROUGHNESS) * SPECULAR_AMOUNT * 0.45;
					DIFFUSE_LIGHT += LIGHT_COLOR * (0.66 * cloth_wrap) + cool_shd;
					SPECULAR_LIGHT += LIGHT_COLOR * spec * cloth_wrap;
				}
			} else {
				float bounce_w = 0.40 + 0.60 * clamp(ndotl * 0.5 + 0.5, 0.0, 1.0);
				DIFFUSE_LIGHT += LIGHT_COLOR * 0.46 * bounce_w;
			}
		} else {
			float falloff = ATTENUATION * ATTENUATION * (0.38 + 0.62 * max(0.0, ndotl));
			DIFFUSE_LIGHT += min(LIGHT_COLOR * 0.32, vec3(0.95, 0.68, 0.50)) * falloff;
		}
	}
}
