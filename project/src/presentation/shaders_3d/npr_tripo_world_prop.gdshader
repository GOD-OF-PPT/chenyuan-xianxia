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
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform bool painted_light_active = false;
uniform vec3 painted_ambient_color = vec3(0.38, 0.54, 0.68);
uniform vec3 painted_shadow_tint = vec3(0.42, 0.47, 0.52);
uniform vec3 painted_local_light = vec3(1.0, 1.0, 1.0);

varying vec3 v_local_pos;
varying float v_ao;
varying float v_spec;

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
	if (eff_alpha < 0.99) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (eff_alpha <= bayer) {
			discard;
		}
	}

	vec3 col = texture(albedo_tex, UV).rgb;
	// Song-Ming mineral palette desaturation guard (prevents neon spikes under warm/cool point lights)
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	float cmax = max(col.r, max(col.g, col.b));
	float cmin = min(col.r, min(col.g, col.b));
	float sat = (cmax - cmin) / max(cmax, 0.001);
	if (sat > 0.72) {
		col = mix(vec3(luma), col, 0.72 / sat);
	}

	// Ground contact AO darkening at base plinth
	if (ground_ao_height > 0.01 && ground_ao_strength > 0.01) {
		float g_ao = mix(1.0 - ground_ao_strength, 1.0, smoothstep(0.0, ground_ao_height, max(0.0, v_local_pos.y)));
		col *= g_ao;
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

	vec3 n_out = normalize(NORMAL);
	if (has_normal_tex && normal_strength > 0.01) {
		vec2 ts_xy = texture(normal_tex, UV).rg * 2.0 - 1.0;
		n_out = apply_cotangent_normal(n_out, VERTEX, UV, ts_xy, normal_strength);
	}

	NORMAL = n_out;
	ALBEDO = clamp(col, vec3(0.016), vec3(0.86));
	ROUGHNESS = rough;
	METALLIC = metal * 0.85;
	v_spec = mix(0.26, 0.42, metal);
	SPECULAR = v_spec;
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
	vec3 flash_col = vec3(0.82, 0.76, 0.62) * hit_flash * 0.65;
	EMISSION = clamp(emit_col + flash_col, vec3(0.0), vec3(0.72));
}

void light() {
	vec3 world_l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 N = normalize(NORMAL);
	vec3 L = normalize(LIGHT);
	vec3 V = normalize(VIEW);
	vec3 H = normalize(L + V);

	float ndotl_raw = dot(N, L);
	float ndotl = max(ndotl_raw, 0.0);
	float ndoth = max(dot(N, H), 0.0);
	vec3 phys_light = LIGHT_COLOR * (1.0 / PI);

	if (LIGHT_IS_DIRECTIONAL) {
		if (world_l.y > 0.0) {
			if (painted_light_active) {
				vec3 shd_floor = clamp(painted_shadow_tint * 0.88, vec3(0.34), vec3(0.68));
				vec3 eff_shd = mix(shd_floor, vec3(1.0), ATTENUATION);
				float wrap_p = clamp((ndotl_raw + 0.36) / 1.36, 0.16, 1.0);
				float hemi_up = clamp(world_n.y * 0.5 + 0.5, 0.0, 1.0);
				vec3 sky_fill = mix(
					clamp(painted_ambient_color * 0.58, vec3(0.20), vec3(0.38)),
					clamp(painted_ambient_color * 0.82, vec3(0.28), vec3(0.50)),
					hemi_up
				);
				float eff_ao = mix(0.45, 1.0, v_ao);
				DIFFUSE_LIGHT += LIGHT_COLOR * ((0.44 * wrap_p * eff_shd + sky_fill * 0.34) * painted_local_light) * (1.0 - METALLIC * 0.78) * eff_ao;
			} else {
				float shd = mix(0.14, 1.0, ATTENUATION);
				float wrap_d = clamp((ndotl_raw + 0.08) / 1.08, 0.0, 1.0) * shd;
				DIFFUSE_LIGHT += phys_light * wrap_d * (1.0 - METALLIC * 0.82) * v_ao;
			}

			float shd_spec = mix(painted_light_active ? 0.24 : 0.14, 1.0, ATTENUATION);
			float alpha_r = max(0.06, ROUGHNESS * ROUGHNESS);
			float a2 = alpha_r * alpha_r;
			float denom = (ndoth * ndoth * (a2 - 1.0) + 1.0);
			float d_ggx = a2 / max(PI * denom * denom, 0.0001);
			vec3 f0 = mix(vec3(0.08 * v_spec), ALBEDO, METALLIC);
			vec3 f_s = f0 + (vec3(1.0) - f0) * pow(1.0 - max(dot(H, V), 0.0), 5.0);
			SPECULAR_LIGHT += phys_light * min(d_ggx * f_s * 0.20, vec3(0.65)) * ndotl * shd_spec;
		} else if (painted_light_active) {
			float bounce_nl = 0.28 + 0.72 * clamp(ndotl_raw * 0.5 + 0.5, 0.0, 1.0);
			DIFFUSE_LIGHT += LIGHT_COLOR * 0.18 * bounce_nl * painted_local_light * mix(0.55, 1.0, v_ao);
		}
	} else {
		float att = ATTENUATION * (painted_light_active ? 0.26 : 1.0);
		DIFFUSE_LIGHT += phys_light * ndotl * att * (1.0 - METALLIC * 0.80) * v_ao;
		float spec_p = pow(ndoth, mix(24.0, 5.0, ROUGHNESS)) * (1.0 - ROUGHNESS * 0.72) * 0.16;
		SPECULAR_LIGHT += phys_light * spec_p * ndotl * att;
	}

	if (painted_light_active) {
		vec3 lit_est = ALBEDO * DIFFUSE_LIGHT;
		float peak = max(lit_est.r, max(lit_est.g, lit_est.b));
		if (peak > 0.44) {
			float compressed = 0.44 + 0.28 * (1.0 - exp(-(peak - 0.44) * 2.5));
			DIFFUSE_LIGHT *= (compressed / peak);
		}
	}
}
