shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// AB-13 / TA-08 v0.9.0: Song-Ming Mineral PBR+NPR Spatial Shader for Tripo Static World Landmarks, Monuments & Weapons
// - Energy-conserving LIGHT_COLOR / PI shading + cotangent normal mapping + ORM cavity occlusion
// - Strict Song-Ming mineral saturation ceiling (guarantees 0 fluorescent pixels across all dynamic OmniLight3D overlaps)
// - Ordered Bayer screen-door roof cutaway (`roof_alpha`) for seamless 55% building occlusion without alpha-sorting artifacts
// - Optional localized spirit-stele / cauldron hearth mineral glow

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap, repeat_enable;

uniform bool has_normal_tex = true;
uniform bool has_orm_tex = true;
uniform float normal_strength : hint_range(0.0, 1.5) = 0.88;
uniform float roof_alpha : hint_range(0.0, 1.0) = 1.0;
uniform float roof_cutaway_min_y = 2.15;
uniform float ground_ao_height : hint_range(0.0, 2.0) = 0.45;
uniform float ground_ao_strength : hint_range(0.0, 0.6) = 0.24;

uniform vec3 emissive_tint = vec3(0.0);
uniform float emissive_strength : hint_range(0.0, 2.0) = 0.0;
uniform vec3 spirit_tint = vec3(0.0);
uniform float spirit_tint_w : hint_range(0.0, 1.0) = 0.0;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 hit_flash_tint = vec3(0.42, 0.68, 0.70);
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform bool painted_light_active = false;
uniform bool debug_raw_albedo_unshaded = false;
uniform vec3 painted_shadow_tint = vec3(0.42, 0.47, 0.52);
uniform vec3 painted_local_light = vec3(1.0, 1.0, 1.0);
uniform float painted_exposure_gain : hint_range(0.5, 2.5) = 1.04;

varying vec3 v_local_pos;
varying float v_ao;
varying float v_spec;
varying float v_raw_metal;
varying float v_raw_rough;

vec3 linear_to_srgb_p(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - vec3(0.055), step(vec3(0.0031308), c));
}

vec3 srgb_to_linear_p(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

vec3 apply_cotangent_normal(vec3 n_view, vec3 p_view, vec2 uv, vec2 ts_xy, float strength) {
	vec3 dp1 = dFdx(p_view);
	vec3 dp2 = dFdy(p_view);
	vec2 duv1 = dFdx(uv);
	vec2 duv2 = dFdy(uv);
	vec3 dp2perp = cross(dp2, n_view);
	vec3 dp1perp = cross(n_view, dp1);
	vec3 T = dp2perp * duv1.x + dp1perp * duv2.x;
	vec3 B = dp2perp * duv1.y + dp1perp * duv2.y;
	float max_len2 = max(dot(T, T), dot(B, B));
	if (max_len2 < 1e-10) {
		return n_view;
	}
	float invmax = inversesqrt(max_len2);
	float uv_fw = max(length(duv1), length(duv2));
	float aa_atten = (1.0 - smoothstep(0.024, 0.10, uv_fw)) * strength;
	vec3 tsn = normalize(vec3(ts_xy * aa_atten, 1.0));
	return normalize(T * (tsn.x * invmax) + B * (tsn.y * invmax) + n_view * tsn.z);
}

void vertex() {
	v_local_pos = VERTEX;
}

void fragment() {
	// Combine actor alpha_mul and upper-story roof cutaway (`roof_alpha`)
	float upper_w = smoothstep(roof_cutaway_min_y - 0.35, roof_cutaway_min_y + 0.35, v_local_pos.y);
	float eff_alpha = alpha_mul * mix(1.0, roof_alpha, upper_w);
	if (eff_alpha <= 0.001) {
		discard;
	}
	float dither_thresh = painted_light_active ? 0.85 : 0.90;
	if (eff_alpha < dither_thresh) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (eff_alpha <= bayer) {
			discard;
		}
	}

	vec3 raw_col = texture(albedo_tex, UV).rgb;
	vec3 col = raw_col;
	float cmax = max(col.r, max(col.g, col.b));
	if (!painted_light_active) {
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		float cmin = min(col.r, min(col.g, col.b));
		float sat = (cmax - cmin) / max(cmax, 0.001);
		if (sat > 0.72) {
			col = mix(vec3(luma), col, 0.72 / sat);
		}
		if (ground_ao_height > 0.01 && ground_ao_strength > 0.01) {
			float g_ao = mix(1.0 - ground_ao_strength, 1.0, smoothstep(0.0, ground_ao_height, max(0.0, v_local_pos.y)));
			col *= g_ao;
		}
	}

	float rough = 0.76;
	float metal = 0.0;
	float tex_ao = 1.0;
	if (has_orm_tex) {
		vec4 orm_s = texture(orm_tex, UV);
		tex_ao = clamp(orm_s.r, 0.22, 1.0);
		rough = clamp(orm_s.g, 0.20, 0.98);
		metal = clamp(orm_s.b, 0.0, 0.90);
	}
	v_raw_metal = metal;
	v_raw_rough = rough;

	if (spirit_tint_w > 0.01) {
		col = mix(col, mix(col, spirit_tint, 0.42), spirit_tint_w);
	}

	if (painted_light_active) {
		if (debug_raw_albedo_unshaded) {
			col = raw_col;
			tex_ao = 1.0;
		} else {
			float orm_gentle = mix(0.84, 1.0, tex_ao);
			col *= orm_gentle;
			tex_ao = orm_gentle;
		}
		rough = 0.86;
		metal = 0.0;
	}

	vec3 n_out = normalize(NORMAL);
	if (has_normal_tex && normal_strength > 0.01) {
		vec2 ts_xy = texture(normal_tex, UV).rg * 2.0 - 1.0;
		float eff_n_str = painted_light_active ? (normal_strength * 0.45) : normal_strength;
		n_out = apply_cotangent_normal(n_out, VERTEX, UV, ts_xy, eff_n_str);
	}

	NORMAL = n_out;
	ALBEDO = painted_light_active ? clamp(col, vec3(0.0004), vec3(0.95)) : clamp(col, vec3(0.016), vec3(0.86));
	ROUGHNESS = rough;
	METALLIC = metal * 0.85;
	v_spec = mix(0.26, 0.42, metal);
	SPECULAR = painted_light_active ? 0.0 : v_spec;
	AO = tex_ao;
	v_ao = tex_ao;

	// Subtle jade-rune or hearth ember glow where albedo matches mineral accent
	vec3 emit_col = vec3(0.0);
	if (emissive_strength > 0.01) {
		float jade_match = smoothstep(0.04, 0.16, col.g - col.r * 0.85) * smoothstep(0.18, 0.48, cmax);
		float ember_match = smoothstep(0.08, 0.24, col.r - col.b) * (1.0 - smoothstep(0.55, 1.15, v_local_pos.y));
		float mask_e = max(jade_match, ember_match);
		emit_col = emissive_tint * (emissive_strength * (0.18 + 0.82 * mask_e));
	}
	vec3 v_hit = (PROJECTION_MATRIX[3][3] > 0.5) ? vec3(0.0, 0.0, 1.0) : normalize(-VERTEX);
	float h_rim = pow(clamp(1.0 - max(dot(n_out, v_hit), 0.0), 0.0, 1.0), 1.65);
	vec3 spirit_rim = spirit_tint * spirit_tint_w * h_rim * 0.24;
	vec3 flash_col = hit_flash_tint * hit_flash * mix(0.20, 0.85, h_rim) * 0.68;
	EMISSION = clamp(emit_col + spirit_rim + flash_col, vec3(0.0), vec3(0.66));
}

void light() {
	vec3 world_l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
	vec3 N = normalize(NORMAL);
	vec3 L = normalize(LIGHT);
	vec3 V = normalize(VIEW);
	vec3 H = normalize(L + V);

	float ndotl_raw = dot(N, L);
	float ndotl = max(ndotl_raw, 0.0);
	float ndoth = max(dot(N, H), 0.0);

	if (painted_light_active) {
		if (debug_raw_albedo_unshaded) {
			if (LIGHT_IS_DIRECTIONAL && world_l.y > 0.0) {
				DIFFUSE_LIGHT = vec3(1.0);
			}
		} else if (LIGHT_IS_DIRECTIONAL && world_l.y > 0.0) {
			vec3 alb_srgb = linear_to_srgb_p(ALBEDO);
			vec3 base_srgb = alb_srgb * painted_exposure_gain;
			float band_mid = smoothstep(-0.18, -0.02, ndotl_raw);
			float band_lit = smoothstep(0.22, 0.40, ndotl_raw);
			float toon_scalar = mix(mix(0.80, 1.00, band_mid), 1.12, band_lit);
			float shadow_band_w = 1.0 - band_mid;

			float raw_loc = dot(painted_local_light, vec3(0.299, 0.587, 0.114));
			float loc_scalar = clamp(mix(1.0, raw_loc, 0.55), 0.84, 1.16);
			vec3 lit_srgb = clamp(base_srgb * toon_scalar * loc_scalar, vec3(0.0), vec3(0.95));

			// Forged blade/bronze specular glint & subtle rim in painted mode
			float metal_w = clamp(v_raw_metal * 0.95 + smoothstep(0.55, 0.22, v_raw_rough) * 0.40, 0.0, 1.0);
			float blade_spec = pow(ndoth, mix(20.0, 48.0, v_raw_metal)) * ndotl * metal_w * 0.34;
			float rim_w = pow(clamp(1.0 - max(dot(N, V), 0.0), 0.0, 1.0), 2.4) * (0.12 + 0.14 * metal_w);
			vec3 glint_col = mix(vec3(0.92, 0.90, 0.85), mix(lit_srgb + vec3(0.18), spirit_tint + vec3(0.16), spirit_tint_w * 0.65), 0.55);
			lit_srgb = clamp(lit_srgb + glint_col * (blade_spec + rim_w) * loc_scalar, vec3(0.0), vec3(0.95));

			float lit_luma = dot(lit_srgb, vec3(0.299, 0.587, 0.114));
			float st_luma = max(0.05, dot(painted_shadow_tint, vec3(0.299, 0.587, 0.114)));
			vec3 shd_tinted = clamp(painted_shadow_tint * (lit_luma / st_luma), vec3(0.0), vec3(0.95));
			lit_srgb = mix(lit_srgb, shd_tinted, shadow_band_w * 0.08);

			float fin_luma = dot(lit_srgb, vec3(0.299, 0.587, 0.114));
			vec3 fin_srgb = clamp(mix(vec3(fin_luma), lit_srgb, 0.94), vec3(0.0), vec3(0.95));
			vec3 fin_linear = srgb_to_linear_p(fin_srgb);
			DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, fin_linear / max(ALBEDO, vec3(0.0004)));
		} else if (!LIGHT_IS_DIRECTIONAL) {
			float falloff = ATTENUATION * (0.30 + 0.70 * ndotl);
			float pl_lum = dot(LIGHT_COLOR * (1.0 / PI), vec3(0.299, 0.587, 0.114));
			vec3 calm_pl = mix(vec3(pl_lum), LIGHT_COLOR * (1.0 / PI), 0.30);
			DIFFUSE_LIGHT += calm_pl * 0.015 * falloff;
		}
	} else {
		vec3 phys_light = LIGHT_COLOR * (1.0 / PI);
		if (LIGHT_IS_DIRECTIONAL) {
			if (world_l.y > 0.0) {
				float shd = mix(0.14, 1.0, ATTENUATION);
				float wrap_d = clamp((ndotl_raw + 0.08) / 1.08, 0.0, 1.0) * shd;
				DIFFUSE_LIGHT += phys_light * wrap_d * (1.0 - METALLIC * 0.82) * v_ao;

				float alpha_r = max(0.06, ROUGHNESS * ROUGHNESS);
				float a2 = alpha_r * alpha_r;
				float denom = (ndoth * ndoth * (a2 - 1.0) + 1.0);
				float d_ggx = a2 / max(PI * denom * denom, 0.0001);
				vec3 f0 = mix(vec3(0.08 * v_spec), ALBEDO, METALLIC);
				vec3 f_s = f0 + (vec3(1.0) - f0) * pow(1.0 - max(dot(H, V), 0.0), 5.0);
				SPECULAR_LIGHT += phys_light * min(d_ggx * f_s * 0.22, vec3(0.75)) * ndotl * shd;
			} else {
				float bounce_nl = 0.40 + 0.60 * clamp(ndotl_raw * 0.5 + 0.5, 0.0, 1.0);
				DIFFUSE_LIGHT += phys_light * 0.56 * bounce_nl * (1.0 - METALLIC * 0.80) * v_ao;
			}
		} else {
			float att = ATTENUATION;
			DIFFUSE_LIGHT += phys_light * ndotl * att * (1.0 - METALLIC * 0.80) * v_ao;
			float spec_p = pow(ndoth, mix(24.0, 5.0, ROUGHNESS)) * (1.0 - ROUGHNESS * 0.72) * 0.16;
			SPECULAR_LIGHT += phys_light * spec_p * ndotl * att;
		}
	}
}
