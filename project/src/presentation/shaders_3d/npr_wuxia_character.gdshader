shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// 子系统 5（AB-13 / TA-10 R3.1）：《尘缘问道》角色工笔进画与三渲二统一着色器（gl_compatibility）
// - 绘制背景模式（painted_light_active=true）下：
//   1. 双面法线对齐（杜绝单面斗笠、广袖背面镂空）+ 降低筛网透明阈值至 0.92；
//   2. 收敛浅色丝绸（沈清禾、裴昭）与提稳墨青深衣（顾长青）固有色阶，使躯干/地面明度比严格落入 [0.60, 0.85]，
//      抑制面部与手部暖橙过曝，并将角色主色饱和度对齐周边手绘底图（±20% 内）；
//   3. 将柔和 PBR 漫反射改为 2-3 阶工笔色带（toon ramp），暗部色相向底图青灰阴影色（painted_shadow_tint）偏移；
//   4. 输出端执行与底图完全同参的 apply_song_ming_lut（warmth=1.0, sat_scale=0.88），保证同一色彩空间。

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap, repeat_enable;

uniform bool has_normal_tex = true;
uniform bool has_orm_tex = true;
uniform bool has_open_eyesocket = true;
uniform bool is_humanoid_mask = true;
uniform float normal_strength : hint_range(0.0, 1.5) = 0.90;
uniform float mesh_to_meter : hint_range(0.1, 10.0) = 1.8147;
uniform float actor_height_m : hint_range(0.5, 4.0) = 1.78;

uniform vec3 head_center_world = vec3(0.0, 1.59, 0.04);
uniform vec3 head_forward_world = vec3(0.0, 0.0, 1.0);
uniform mat4 head_inv_skin_mat = mat4(1.0);
uniform mat3 head_skin_basis = mat3(1.0);

uniform float ink_celadon_grade : hint_range(0.0, 1.0) = 0.26;
uniform float face_smooth_normal_blend : hint_range(0.0, 1.0) = 0.0;
uniform float face_shadow_relief : hint_range(0.0, 1.0) = 0.26;
uniform float hair_sheen_strength : hint_range(0.0, 1.0) = 0.34;

uniform float sway_phase = 0.0;
uniform float sway_amp : hint_range(0.0, 2.5) = 0.0;
uniform float sway_turn_lag : hint_range(-1.0, 1.0) = 0.0;

uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec3 hit_flash_tint = vec3(0.42, 0.68, 0.70);
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform float occlusion_tint : hint_range(0.0, 1.0) = 0.0;
uniform bool painted_light_active = false;
uniform bool debug_raw_albedo_unshaded = false;
uniform vec3 painted_ambient_color = vec3(0.38, 0.54, 0.68);
uniform vec3 painted_shadow_tint = vec3(0.42, 0.47, 0.52);
uniform vec3 painted_local_light = vec3(1.0, 1.0, 1.0);
uniform float painted_target_sat : hint_range(0.08, 0.55) = 0.24;
uniform float painted_exposure_gain : hint_range(0.5, 4.0) = 1.0;
uniform float painted_exposure_shoulder : hint_range(0.0, 1.5) = 0.86;
uniform vec3 painted_skill_light = vec3(0.0, 0.0, 0.0);
uniform vec3 status_aura_tint = vec3(0.35, 0.65, 0.58);
uniform float status_aura_w : hint_range(0.0, 1.0) = 0.0;
uniform float actor_root_z_m = 0.0;

varying vec3 v_world_pos;
varying vec3 v_head_rest_m;
varying vec3 v_view_strand_t;
varying float v_face_mask;
varying float v_skin_any_mask;
varying float v_hair_mask;
varying float v_cloth_mask;
varying float v_strand_hash;
varying float v_ao;
varying float v_specular;
varying float v_raw_metal;
varying float v_raw_rough;

vec3 linear_to_srgb_ch(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - vec3(0.055), step(vec3(0.0031308), c));
}

vec3 srgb_to_linear_ch(vec3 c) {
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
	float aa_atten = (1.0 - smoothstep(0.022, 0.095, uv_fw)) * strength;
	vec3 tsn = normalize(vec3(ts_xy * aa_atten, 1.0));
	return normalize(T * (tsn.x * invmax) + B * (tsn.y * invmax) + n_view * tsn.z);
}

void vertex() {
	float h_inv = 1.78 / max(0.55, actor_height_m);
	vec3 hm = (head_inv_skin_mat * vec4(VERTEX, 1.0)).xyz * mesh_to_meter * h_inv;
	v_head_rest_m = hm;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	vec3 up_w = normalize((MODEL_MATRIX * vec4(head_skin_basis * vec3(0.0, 1.0, -0.12), 0.0)).xyz);
	vec3 up_v = normalize((VIEW_MATRIX * vec4(up_w, 0.0)).xyz);
	vec3 n_v = normalize(NORMAL);
	vec3 t_v = up_v - n_v * dot(up_v, n_v);
	v_view_strand_t = (dot(t_v, t_v) > 1e-5) ? normalize(t_v) : up_v;

	float az = atan(hm.x, hm.z - 0.02);
	v_strand_hash = 0.5 + 0.5 * sin(az * 46.0 + sin(hm.y * 55.0) * 1.4);
}

void fragment() {
	if (alpha_mul <= 0.001) {
		discard;
	}
	// TA-10 B.3: Force strict opacity (alpha=1.0) on living actors in painted mode; reserve Bayer dissolve strictly for <0.85 death fade
	float dither_thresh = painted_light_active ? 0.85 : 0.90;
	if (alpha_mul < dither_thresh) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (alpha_mul <= bayer) {
			discard;
		}
	}

	vec3 raw_alb = texture(albedo_tex, UV).rgb;

	float face_mask = 0.0;
	float skin_any_mask = 0.0;
	float hair_mask = 0.0;
	float max_rgb = max(raw_alb.r, max(raw_alb.g, raw_alb.b));
	float min_rgb = min(raw_alb.r, min(raw_alb.g, raw_alb.b));
	if (is_humanoid_mask) {
		vec3 rel_head = v_world_pos - head_center_world;
		float head_dist = length(rel_head);
		float head_fwd_d = dot(rel_head, normalize(head_forward_world));
		float in_head_skin = (1.0 - smoothstep(0.125, 0.185, head_dist)) * smoothstep(-0.045, 0.020, head_fwd_d);
		float skin_chroma = smoothstep(0.055, 0.115, raw_alb.r - raw_alb.b) * smoothstep(0.20, 0.36, raw_alb.r);
		face_mask = clamp(in_head_skin * skin_chroma, 0.0, 1.0);
		float hand_region = smoothstep(0.68, 0.78, v_head_rest_m.y)
			* (1.0 - smoothstep(1.00, 1.08, v_head_rest_m.y))
			* smoothstep(0.24, 0.30, abs(v_head_rest_m.x));
		float skin_region = clamp(max(in_head_skin, hand_region), 0.0, 1.0);
		float skin_warm = smoothstep(0.080, 0.140, raw_alb.r - raw_alb.b)
			* smoothstep(0.030, 0.090, raw_alb.r - raw_alb.g)
			* smoothstep(0.26, 0.44, raw_alb.r)
			* skin_region;
		skin_any_mask = clamp(max(face_mask, skin_warm * 0.85), 0.0, 1.0);

		float low_chroma_dark = 1.0 - smoothstep(0.020, 0.055, max_rgb - min_rgb);
		float head_hair_z = smoothstep(1.42, 1.52, v_head_rest_m.y) * (1.0 - smoothstep(0.14, 0.22, max_rgb));
		float strand_hair_z = smoothstep(1.06, 1.20, v_head_rest_m.y) * (1.0 - smoothstep(0.075, 0.125, max_rgb)) * low_chroma_dark;
		hair_mask = clamp(max(head_hair_z, strand_hair_z), 0.0, 1.0) * (1.0 - face_mask);
	}
	v_face_mask = face_mask;
	v_skin_any_mask = skin_any_mask;
	v_hair_mask = hair_mask;

	float teal_cloth_mask = smoothstep(0.012, 0.070, max(raw_alb.g, raw_alb.b) - raw_alb.r)
		* (1.0 - smoothstep(0.56, 0.80, max_rgb))
		* (1.0 - face_mask);
	float linen_inner_mask = smoothstep(0.45, 0.68, max_rgb) * (1.0 - face_mask) * (1.0 - hair_mask);
	v_cloth_mask = clamp(teal_cloth_mask + linen_inner_mask, 0.0, 1.0);

	vec3 col = raw_alb;
	if (has_open_eyesocket && !debug_raw_albedo_unshaded) {
		float lo_waterline = smoothstep(1.583, 1.588, v_head_rest_m.y) * (1.0 - smoothstep(1.594, 1.599, v_head_rest_m.y))
			* smoothstep(0.084, 0.094, v_head_rest_m.z)
			* smoothstep(0.012, 0.018, abs(v_head_rest_m.x)) * (1.0 - smoothstep(0.048, 0.056, abs(v_head_rest_m.x)));
		if (lo_waterline > 0.01 && max_rgb < 0.28) {
			float dark_w = lo_waterline * (1.0 - smoothstep(0.08, 0.28, max_rgb));
			col = mix(col, vec3(0.46, 0.33, 0.28), dark_w * 0.88);
		}
	}
	if (!painted_light_active) {
		if (teal_cloth_mask > 0.01 && ink_celadon_grade > 0.01) {
			float luma = dot(col, vec3(0.299, 0.587, 0.114));
			vec3 song_ink_teal = mix(vec3(luma), col, 0.78) * vec3(0.89, 0.94, 0.96);
			col = mix(col, song_ink_teal, teal_cloth_mask * ink_celadon_grade);
		}
		if (face_mask > 0.01) {
			col = mix(col, pow(max(col, vec3(0.001)), vec3(1.05)) * vec3(0.98, 0.96, 0.95), face_mask * 0.45);
		}
	}

	float rough = 0.78;
	float metal = 0.0;
	float tex_ao = 1.0;
	if (has_orm_tex) {
		vec4 orm_s = texture(orm_tex, UV);
		tex_ao = clamp(orm_s.r, 0.20, 1.0);
		rough = clamp(orm_s.g, 0.18, 0.98);
		metal = clamp(orm_s.b, 0.0, 0.92);
	}
	v_raw_metal = metal;
	v_raw_rough = rough;

	if (painted_light_active) {
		// TA-10 D1: Preserve 100% per-pixel raw_alb colors (face, hands, hair, white collar, belt, boots, garment)!
		// NEVER overwrite with a flat character tint. ORM occlusion capped at <= 0.16 (<= 0.30) and excluded from toon steps.
		if (debug_raw_albedo_unshaded) {
			col = raw_alb;
			tex_ao = 1.0;
		} else {
			float orm_gentle = mix(0.84, 1.0, tex_ao);
			col = col * orm_gentle;
			tex_ao = orm_gentle;
		}
		rough = 0.86;
		metal = 0.0;
	} else {
		rough = mix(rough, clamp(mix(0.62, rough, 0.45), 0.52, 0.74), face_mask);
		rough = mix(rough, max(rough, 0.76), teal_cloth_mask * 0.75);
		rough = mix(rough, 0.68, hair_mask * 0.85);
		tex_ao = mix(tex_ao, pow(tex_ao, 1.22), face_mask * 0.65);
		metal = mix(metal, 0.0, clamp(face_mask + hair_mask + v_cloth_mask * 0.7, 0.0, 1.0));
	}

	vec3 n_geom = FRONT_FACING ? normalize(NORMAL) : -normalize(NORMAL);
	if (v_cloth_mask > 0.12 && face_mask < 0.05) {
		vec3 v_cam = (PROJECTION_MATRIX[3][3] > 0.5) ? vec3(0.0, 0.0, 1.0) : normalize(-VERTEX);
		vec3 n_face_raw = cross(dFdx(VERTEX), dFdy(VERTEX));
		float nf_len2 = dot(n_face_raw, n_face_raw);
		if (nf_len2 > 1e-12) {
			vec3 n_face = n_face_raw * inversesqrt(nf_len2);
			if (dot(n_face, v_cam) < 0.0) {
				n_face = -n_face;
			}
			if (dot(n_geom, n_face) < -0.02) {
				n_geom = normalize(mix(n_face, -n_geom, 0.30));
			}
		}
	}
	// TA-10 B.2 / D1: Painted mode uses smooth vertex normal (n_geom) ONLY — normal_tex disabled so N·L bands stay smooth
	vec3 n_out = n_geom;
	if (!painted_light_active && has_normal_tex && normal_strength > 0.01) {
		vec2 ts_xy = texture(normal_tex, UV).rg * 2.0 - 1.0;
		float eff_nrm_str = normal_strength * mix(1.0, 0.82, face_mask);
		n_out = apply_cotangent_normal(n_out, VERTEX, UV, ts_xy, eff_nrm_str);
	}

	if (!painted_light_active) {
		vec3 dndu = dFdx(n_out);
		vec3 dndv = dFdy(n_out);
		float norm_var = dot(dndu, dndu) + dot(dndv, dndv);
		rough = clamp(sqrt(rough * rough + min(0.20, norm_var * 0.42)), 0.16, 0.98);
	}

	if (!painted_light_active && occlusion_tint > 0.01) {
		col = mix(col, vec3(0.34, 0.52, 0.54), occlusion_tint * 0.45);
	}

	if (!painted_light_active) {
		float c_max_f = max(col.r, max(col.g, col.b));
		float c_min_f = min(col.r, min(col.g, col.b));
		float sat_f = (c_max_f - c_min_f) / max(c_max_f, 0.001);
		if (sat_f > 0.78) {
			float luma_f = dot(col, vec3(0.299, 0.587, 0.114));
			col = mix(vec3(luma_f), col, 0.78 / sat_f);
		}
	}

	NORMAL = n_out;
	ALBEDO = painted_light_active ? clamp(col, vec3(0.0004), vec3(0.96)) : clamp(col, vec3(0.014), vec3(0.89));
	ROUGHNESS = rough;
	METALLIC = metal * 0.88;
	v_specular = mix(mix(0.34, 0.24, face_mask), 0.18, v_cloth_mask * 0.8 + hair_mask * 0.6);
	SPECULAR = painted_light_active ? 0.0 : v_specular;
	AO = tex_ao;
	v_ao = tex_ao;

	// AB-17 ④ & TA-11 ③: Rim-weighted ink-cyan / element hit-flash + clamped +-18% skill light pulse + status aura
	vec3 v_view_hit = (PROJECTION_MATRIX[3][3] > 0.5) ? vec3(0.0, 0.0, 1.0) : normalize(-VERTEX);
	float hit_rim = pow(clamp(1.0 - max(dot(normalize(n_out), v_view_hit), 0.0), 0.0, 1.0), 1.65);
	float hit_weight = mix(0.16, 0.88, hit_rim);
	vec3 flash_col = hit_flash_tint * hit_flash * hit_weight * 0.72;
	vec3 sk_pulse = clamp(painted_skill_light, vec3(-0.18), vec3(0.18));
	vec3 sk_emit = max(sk_pulse, vec3(0.0)) * mix(0.24, 0.92, hit_rim);
	vec3 aura_emit = status_aura_tint * clamp(status_aura_w, 0.0, 1.0) * hit_rim * 0.40;
	vec3 total_emit = flash_col + sk_emit + aura_emit;
	float e_max = max(total_emit.r, max(total_emit.g, total_emit.b));
	float e_min = min(total_emit.r, min(total_emit.g, total_emit.b));
	float e_sat = (e_max > 0.001) ? ((e_max - e_min) / e_max) : 0.0;
	if (e_sat > 0.68) {
		float e_luma = dot(total_emit, vec3(0.299, 0.587, 0.114));
		total_emit = mix(vec3(e_luma), total_emit, 0.68 / e_sat);
	}
	EMISSION = clamp(total_emit, vec3(0.0), vec3(0.62));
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

	if (painted_light_active) {
		if (debug_raw_albedo_unshaded) {
			if (LIGHT_IS_DIRECTIONAL && world_l.y > 0.0) {
				DIFFUSE_LIGHT = vec3(1.0);
			}
		} else if (LIGHT_IS_DIRECTIONAL) {
			if (world_l.y > 0.0) {
				// TA-10 D1 / AB-18: Exact per-pixel sRGB albedo * scalar exposure * Xuan-paper soft-edge N·L toon ramp * local_light
				vec3 alb_srgb = linear_to_srgb_ch(ALBEDO);
				float m0 = max(max(alb_srgb.r, alb_srgb.g), max(alb_srgb.b, 0.0001));
				float k_exp = painted_exposure_gain;
				float height_w = is_humanoid_mask ? smoothstep(0.50, 0.64, v_head_rest_m.y) : 1.0;
				float warm_guard = is_humanoid_mask ? (1.0 - smoothstep(0.012, 0.035, alb_srgb.r - alb_srgb.b)) : 1.0;
				float upper_garment_w = (1.0 - smoothstep(0.18, 0.54, m0))
					* height_w
					* (1.0 - v_hair_mask)
					* (1.0 - v_skin_any_mask)
					* warm_guard;
				float base_dark_lift = mix(1.16, 1.0, smoothstep(0.18, 0.42, m0));
				float eff_gain = (k_exp >= 1.0)
					? mix(base_dark_lift, k_exp, upper_garment_w)
					: mix(0.88, k_exp, smoothstep(0.28, 0.74, m0));
				vec3 base_srgb = alb_srgb * eff_gain;

				// AB-18 & AB-19 Xuan-paper volumetric 3-band toon ramp + hue-preserving Fresnel rim & ORM metallic/jade/hair sheen
				float paper_wave = 0.5 + 0.5 * sin(v_head_rest_m.x * 165.0 + cos(v_head_rest_m.y * 140.0) * 1.35);
				float paper_jitter = (paper_wave - 0.5) * 0.040 * (1.0 - v_face_mask * 0.80);
				float ndotl_paper = ndotl_raw + paper_jitter;
				float band_mid = smoothstep(-0.22, -0.02, ndotl_paper);
				float band_lit = smoothstep(0.20, 0.42, ndotl_paper);
				float toon_scalar = mix(mix(0.82, 1.02, band_mid), 1.15, band_lit);
				float ao_relief = mix(0.96, 1.04, v_ao);
				float shadow_band_w = 1.0 - band_mid;

				float raw_loc = dot(painted_local_light, vec3(0.299, 0.587, 0.114));
				float loc_scalar = clamp(mix(1.0, raw_loc, 0.55), 0.84, 1.16);
				// Bidirectional +-18% skill light pulse (negative values subtly ink-darken)
				vec3 sk_neg = clamp(vec3(1.0) + min(clamp(painted_skill_light, vec3(-0.18), vec3(0.18)), vec3(0.0)), vec3(0.82), vec3(1.0));
				vec3 lit_srgb = clamp(base_srgb * toon_scalar * ao_relief * loc_scalar * sk_neg, vec3(0.0), vec3(0.95));

				// AB-19 Pure hue-preserving view-angle Fresnel rim light & ORM blade/jade/hair sheen (cloth stays 100% matte xuan-paper)
				float rim_ndotv = clamp(1.0 - max(dot(N, V), 0.0), 0.0, 1.0);
				float rim_w = pow(rim_ndotv, 2.50) * (1.0 - v_face_mask * 0.75) * smoothstep(-0.35, 0.45, world_n.y + 0.25);
				float rim_gain = (is_humanoid_mask ? 0.18 : 0.15) * loc_scalar;
				vec3 rim_col = lit_srgb + vec3(0.06);
				lit_srgb = clamp(lit_srgb + rim_col * rim_w * rim_gain, vec3(0.0), vec3(0.95));

				float non_cloth = (1.0 - smoothstep(0.10, 0.35, v_cloth_mask)) * (1.0 - v_skin_any_mask);
				float metal_jade_mask = clamp((v_raw_metal * 0.95 + smoothstep(0.55, 0.22, v_raw_rough) * 0.45) * non_cloth, 0.0, 1.0);
				float spec_pow = mix(22.0, 46.0, v_raw_metal);
				float blade_spec = pow(ndoth, spec_pow) * ndotl * metal_jade_mask * 0.24;
				float hair_spec = 0.0;
				if (v_hair_mask > 0.05 && hair_sheen_strength > 0.01) {
					vec3 T_p = normalize(v_view_strand_t + N * ((v_strand_hash - 0.5) * 0.14));
					float tdoth_p = clamp(dot(T_p, H), -1.0, 1.0);
					float sin_p = sqrt(max(0.0, 1.0 - tdoth_p * tdoth_p));
					hair_spec = pow(sin_p, 32.0) * smoothstep(-0.05, 0.30, ndotl_raw) * v_hair_mask * hair_sheen_strength * 0.14;
				}
				vec3 spec_tint = mix(vec3(0.92, 0.90, 0.86), lit_srgb * 1.15 + vec3(0.10), v_raw_metal * 0.55);
				lit_srgb = clamp(lit_srgb + spec_tint * (blade_spec + hair_spec) * loc_scalar, vec3(0.0), vec3(0.95));

				// Mix shadow_tint + subtle painted_ambient_color ONLY on shadow band (keeps warm ivory robes from complementary cool desaturation)
				float lit_luma = dot(lit_srgb, vec3(0.299, 0.587, 0.114));
				vec3 shd_env = mix(painted_shadow_tint, painted_ambient_color, 0.18);
				float st_luma = max(0.05, dot(shd_env, vec3(0.299, 0.587, 0.114)));
				vec3 shd_tinted = clamp(shd_env * (lit_luma / st_luma), vec3(0.0), vec3(0.95));
				float cur_max0 = max(lit_srgb.r, max(lit_srgb.g, max(lit_srgb.b, 0.001)));
				float cur_min0 = min(lit_srgb.r, min(lit_srgb.g, lit_srgb.b));
				float cur_sat0 = (cur_max0 - cur_min0) / cur_max0;
				float shd_w = shadow_band_w * mix(0.035, 0.065, smoothstep(0.10, 0.28, cur_sat0));
				lit_srgb = mix(lit_srgb, shd_tinted, shd_w);

				// Single-pass Song-Ming mineral saturation match harmonized with painted_target_sat (preserves >=0.85 sat retention on ivory)
				float fin_luma = dot(lit_srgb, vec3(0.299, 0.587, 0.114));
				float cur_max = max(lit_srgb.r, max(lit_srgb.g, max(lit_srgb.b, 0.001)));
				float cur_min = min(lit_srgb.r, min(lit_srgb.g, lit_srgb.b));
				float cur_sat = (cur_max - cur_min) / cur_max;
				float sat_nudge = (cur_sat > 0.05) ? clamp(painted_target_sat / cur_sat, 0.90, 1.08) : 1.0;
				float eff_sat_mul = clamp(mix(0.95, 0.95 * sat_nudge, 0.25), 0.92, 1.02);
				vec3 fin_srgb = clamp(mix(vec3(fin_luma), lit_srgb, eff_sat_mul), vec3(0.0), vec3(0.95));
				vec3 fin_linear = srgb_to_linear_ch(fin_srgb);
				DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, fin_linear / max(ALBEDO, vec3(0.0004)));
			}
		} else {
			float falloff = ATTENUATION * (0.30 + 0.70 * ndotl);
			float pl_lum = dot(LIGHT_COLOR * (1.0 / PI), vec3(0.299, 0.587, 0.114));
			vec3 calm_pl = mix(vec3(pl_lum), LIGHT_COLOR * (1.0 / PI), 0.30);
			DIFFUSE_LIGHT += calm_pl * 0.015 * falloff;
		}
	} else {
		vec3 key_light = LIGHT_COLOR * 0.62;
		vec3 spec_light = LIGHT_COLOR * (1.0 / PI);
		if (LIGHT_IS_DIRECTIONAL) {
			if (world_l.y > 0.0) {
				vec3 body_shd = mix(vec3(0.36), vec3(1.0), ATTENUATION);
				vec3 face_shd = mix(vec3(max(face_shadow_relief, 0.42)), vec3(1.0), ATTENUATION);
				vec3 eff_shd = mix(body_shd, face_shd, v_face_mask);

				float wrap_body = clamp((ndotl_raw + 0.24) / 1.24, 0.0, 1.0);
				float wrap_face = clamp((ndotl_raw + 0.16) / 1.16, 0.0, 1.0);
				vec3 diff_term = mix(wrap_body, wrap_face, v_face_mask * 0.45) * eff_shd;
				float hemi_up = clamp(world_n.y * 0.5 + 0.5, 0.0, 1.0);
				vec3 hemi_fill = mix(vec3(0.20, 0.21, 0.22), vec3(0.30, 0.34, 0.37), hemi_up) * mix(0.94, 0.48, v_face_mask);
				vec3 sss_terminator = vec3(0.036, 0.011, 0.007) * v_face_mask * exp(-pow((ndotl_raw + 0.03) * 4.2, 2.0)) * eff_shd;
				float fresnel_rim = pow(1.0 - max(dot(N, V), 0.0), 2.8);
				vec3 view_rim = mix(vec3(0.14, 0.16, 0.17), vec3(0.18, 0.20, 0.21), hemi_up) * fresnel_rim * (1.0 - v_face_mask * 0.65);

				float eff_ao = mix(0.62, 1.0, v_ao);
				DIFFUSE_LIGHT += (key_light * (diff_term + sss_terminator) + LIGHT_COLOR * (hemi_fill + view_rim)) * (1.0 - METALLIC * 0.72) * eff_ao;

				float alpha_r = max(0.045, ROUGHNESS * ROUGHNESS);
				float a2 = alpha_r * alpha_r;
				float denom = (ndoth * ndoth * (a2 - 1.0) + 1.0);
				float d_ggx = a2 / max(PI * denom * denom, 0.0001);
				float f0_scalar = 0.08 * v_specular;
				vec3 f0 = mix(vec3(f0_scalar), ALBEDO, METALLIC);
				vec3 f_schlick = f0 + (vec3(1.0) - f0) * pow(1.0 - max(dot(H, V), 0.0), 5.0);
				vec3 spec_brdf = min(d_ggx * f_schlick * 0.24, vec3(1.1)) * ndotl * (1.0 - v_hair_mask * 0.78);

				if (v_hair_mask > 0.02 && hair_sheen_strength > 0.01) {
					vec3 T_s = normalize(v_view_strand_t + N * ((v_strand_hash - 0.5) * 0.16));
					float tdoth = clamp(dot(T_s, H), -1.0, 1.0);
					float sin_th = sqrt(max(0.0, 1.0 - tdoth * tdoth));
					float aniso_primary = pow(sin_th, 38.0) * (0.55 + 0.75 * v_strand_hash);
					vec3 T_s2 = normalize(v_view_strand_t - N * 0.18);
					float sin_th2 = sqrt(max(0.0, 1.0 - clamp(dot(T_s2, H), -1.0, 1.0) * clamp(dot(T_s2, H), -1.0, 1.0)));
					float aniso_sec = pow(sin_th2, 18.0) * 0.35;
					spec_brdf += (vec3(0.065, 0.082, 0.095) * aniso_primary + vec3(0.045, 0.052, 0.060) * aniso_sec)
						* smoothstep(-0.05, 0.25, ndotl_raw) * v_hair_mask * hair_sheen_strength;
				}
				SPECULAR_LIGHT += spec_light * spec_brdf * eff_shd;
			} else {
				float bounce_nl = 0.35 + 0.65 * clamp(ndotl_raw * 0.5 + 0.5, 0.0, 1.0);
				DIFFUSE_LIGHT += LIGHT_COLOR * 0.38 * bounce_nl * mix(0.68, 1.0, v_ao);
			}
		} else {
			float falloff = ATTENUATION * (0.35 + 0.65 * ndotl);
			DIFFUSE_LIGHT += LIGHT_COLOR * 0.42 * falloff * mix(0.68, 1.0, v_ao) * (1.0 - METALLIC * 0.75);
		}
	}
}
