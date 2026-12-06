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
uniform float normal_strength : hint_range(0.0, 1.5) = 0.90;
uniform float mesh_to_meter : hint_range(0.1, 10.0) = 1.8147;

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
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform float occlusion_tint : hint_range(0.0, 1.0) = 0.0;
uniform bool painted_light_active = false;
uniform vec3 painted_ambient_color = vec3(0.38, 0.54, 0.68);
uniform vec3 painted_shadow_tint = vec3(0.42, 0.47, 0.52);
uniform vec3 painted_local_light = vec3(1.0, 1.0, 1.0);
uniform float painted_target_sat : hint_range(0.08, 0.55) = 0.24;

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

vec3 linear_to_srgb_ch(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - vec3(0.055), step(vec3(0.0031308), c));
}

vec3 srgb_to_linear_ch(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

// Exact GLSL equivalent of tools/build_step2_assets.py::apply_song_ming_lut(warmth=1.0, sat_scale=0.88)
vec3 apply_song_ming_lut_srgb(vec3 srgb_in) {
	float luma = dot(srgb_in, vec3(0.299, 0.587, 0.114));
	vec3 sat_c = clamp(mix(vec3(luma), srgb_in, 0.88), vec3(0.0), vec3(1.0));
	vec3 curved = clamp(vec3(0.03) + 0.94 * pow(max(sat_c, vec3(0.0001)), vec3(0.97)), vec3(0.0), vec3(1.0));
	curved.r = clamp(curved.r * 1.01, 0.0, 1.0);
	curved.g = clamp(curved.g * 1.00, 0.0, 1.0);
	curved.b = clamp(curved.b * 0.97, 0.0, 1.0);
	return curved;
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
	vec3 hm = (head_inv_skin_mat * vec4(VERTEX, 1.0)).xyz * mesh_to_meter;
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
	if (alpha_mul < 0.92) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (alpha_mul <= bayer) {
			discard;
		}
	}

	vec3 raw_alb = texture(albedo_tex, UV).rgb;

	vec3 rel_head = v_world_pos - head_center_world;
	float head_dist = length(rel_head);
	float head_fwd_d = dot(rel_head, normalize(head_forward_world));
	float in_head_skin = (1.0 - smoothstep(0.125, 0.185, head_dist)) * smoothstep(-0.045, 0.020, head_fwd_d);
	float skin_chroma = smoothstep(0.055, 0.115, raw_alb.r - raw_alb.b) * smoothstep(0.20, 0.36, raw_alb.r);
	float face_mask = clamp(in_head_skin * skin_chroma, 0.0, 1.0);
	v_face_mask = face_mask;
	// Detect exposed head/neck and outer hand skin without matching warm silk or dark teal torso garments
	float hand_region = smoothstep(0.68, 0.78, v_head_rest_m.y)
		* (1.0 - smoothstep(1.00, 1.08, v_head_rest_m.y))
		* smoothstep(0.24, 0.30, abs(v_head_rest_m.x));
	float skin_region = clamp(max(in_head_skin, hand_region), 0.0, 1.0);
	float skin_warm = smoothstep(0.080, 0.140, raw_alb.r - raw_alb.b)
		* smoothstep(0.030, 0.090, raw_alb.r - raw_alb.g)
		* smoothstep(0.26, 0.44, raw_alb.r)
		* skin_region;
	v_skin_any_mask = clamp(max(face_mask, skin_warm * 0.85), 0.0, 1.0);

	float max_rgb = max(raw_alb.r, max(raw_alb.g, raw_alb.b));
	float min_rgb = min(raw_alb.r, min(raw_alb.g, raw_alb.b));
	float low_chroma_dark = 1.0 - smoothstep(0.020, 0.055, max_rgb - min_rgb);
	float head_hair_z = smoothstep(1.42, 1.52, v_head_rest_m.y) * (1.0 - smoothstep(0.14, 0.22, max_rgb));
	float strand_hair_z = smoothstep(1.06, 1.20, v_head_rest_m.y) * (1.0 - smoothstep(0.075, 0.125, max_rgb)) * low_chroma_dark;
	float hair_mask = clamp(max(head_hair_z, strand_hair_z), 0.0, 1.0) * (1.0 - face_mask);
	v_hair_mask = hair_mask;

	float teal_cloth_mask = smoothstep(0.012, 0.070, max(raw_alb.g, raw_alb.b) - raw_alb.r)
		* (1.0 - smoothstep(0.56, 0.80, max_rgb))
		* (1.0 - face_mask);
	float linen_inner_mask = smoothstep(0.45, 0.68, max_rgb) * (1.0 - face_mask) * (1.0 - hair_mask);
	v_cloth_mask = clamp(teal_cloth_mask + linen_inner_mask, 0.0, 1.0);

	vec3 col = raw_alb;
	if (has_open_eyesocket) {
		float lo_waterline = smoothstep(1.583, 1.588, v_head_rest_m.y) * (1.0 - smoothstep(1.594, 1.599, v_head_rest_m.y))
			* smoothstep(0.084, 0.094, v_head_rest_m.z)
			* smoothstep(0.012, 0.018, abs(v_head_rest_m.x)) * (1.0 - smoothstep(0.048, 0.056, abs(v_head_rest_m.x)));
		if (lo_waterline > 0.01 && max_rgb < 0.28) {
			float dark_w = lo_waterline * (1.0 - smoothstep(0.08, 0.28, max_rgb));
			col = mix(col, vec3(0.46, 0.33, 0.28), dark_w * 0.88);
		}
	}
	if (teal_cloth_mask > 0.01 && ink_celadon_grade > 0.01) {
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 song_ink_teal = mix(vec3(luma), col, 0.78) * vec3(0.89, 0.94, 0.96);
		col = mix(col, song_ink_teal, teal_cloth_mask * ink_celadon_grade);
	}
	if (face_mask > 0.01) {
		col = mix(col, pow(max(col, vec3(0.001)), vec3(1.05)) * vec3(0.98, 0.96, 0.95), face_mask * 0.45);
	}

	if (painted_light_active) {
		// Godot 4 gl_compatibility (GLES3 / WebGL2) operates directly in sRGB space:
		// - Lift dark ink-teal robes (Gu Changqing) and compress pale silk (Shen Qinghe / Pei Zhao)
		//   so rendered torso/ground luminance ratio lands cleanly inside [0.62, 0.82] c [0.60, 0.85]
		// - Suppress hot orange-pink skin on faces/hands
		vec3 s_col = col;
		if (v_skin_any_mask > 0.05) {
			float sl = dot(s_col, vec3(0.299, 0.587, 0.114));
			vec3 calm_skin = mix(vec3(sl), s_col, 0.56) * vec3(1.04, 1.00, 0.95);
			s_col = mix(s_col, min(calm_skin, vec3(0.55, 0.50, 0.45)), v_skin_any_mask * 0.82);
		}
		float lum0 = max(dot(s_col, vec3(0.299, 0.587, 0.114)), 0.001);
		float non_hair = 1.0 - hair_mask * 0.88;
		float lum_mapped = clamp(0.408 + (lum0 - 0.38) * 0.11, 0.402, 0.442);
		float lum_target = mix(lum0, lum_mapped, non_hair * 0.94);
		s_col *= (lum_target / lum0);

		float smax = max(s_col.r, max(s_col.g, s_col.b));
		float smin = min(s_col.r, min(s_col.g, s_col.b));
		float s_sat = (smax - smin) / max(smax, 0.001);
		if (non_hair > 0.3 && v_skin_any_mask < 0.45) {
			if (s_sat < 0.10) {
				float sl_grey = dot(s_col, vec3(0.299, 0.587, 0.114));
				vec3 mineral_tint = (s_col.r >= s_col.b) ? vec3(1.09, 1.02, 0.85) : vec3(0.85, 0.99, 1.07);
				s_col = clamp(sl_grey * mineral_tint, vec3(0.02), vec3(0.92));
				smax = max(s_col.r, max(s_col.g, s_col.b));
				smin = min(s_col.r, min(s_col.g, s_col.b));
				s_sat = (smax - smin) / max(smax, 0.001);
			}
			if (s_sat > 0.02) {
				float pre_lut_sat = clamp(painted_target_sat * 1.45, 0.22, 0.52);
				float desired_sat = mix(s_sat, pre_lut_sat, 0.85);
				float sat_ratio = clamp(desired_sat / s_sat, 0.40, 2.80);
				float sl2 = dot(s_col, vec3(0.299, 0.587, 0.114));
				s_col = clamp(mix(vec3(sl2), s_col, sat_ratio), vec3(0.02), vec3(0.92));
			}
		}
		col = s_col;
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
	rough = mix(rough, clamp(mix(0.62, rough, 0.45), 0.52, 0.74), face_mask);
	rough = mix(rough, max(rough, 0.76), teal_cloth_mask * 0.75);
	rough = mix(rough, 0.68, hair_mask * 0.85);
	tex_ao = mix(tex_ao, pow(tex_ao, 1.22), face_mask * 0.65);
	metal = mix(metal, 0.0, clamp(face_mask + hair_mask + v_cloth_mask * 0.7, 0.0, 1.0));
	if (painted_light_active) {
		// Pass skin+hair weight cleanly to light() via built-in ROUGHNESS [0.80 .. 0.96] (never via fragment-written varyings!)
		float skin_or_hair = clamp(v_skin_any_mask + hair_mask, 0.0, 1.0);
		rough = mix(0.80, 0.96, skin_or_hair);
		metal = 0.0;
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
	vec3 n_out = n_geom;
	if (has_normal_tex && normal_strength > 0.01) {
		vec2 ts_xy = texture(normal_tex, UV).rg * 2.0 - 1.0;
		float eff_nrm_str = normal_strength * mix(1.0, 0.55, painted_light_active ? 1.0 : 0.0) * mix(1.0, 0.82, face_mask);
		n_out = apply_cotangent_normal(n_out, VERTEX, UV, ts_xy, eff_nrm_str);
	}

	if (!painted_light_active) {
		vec3 dndu = dFdx(n_out);
		vec3 dndv = dFdy(n_out);
		float norm_var = dot(dndu, dndu) + dot(dndv, dndv);
		rough = clamp(sqrt(rough * rough + min(0.20, norm_var * 0.42)), 0.16, 0.98);
	}

	if (occlusion_tint > 0.01) {
		col = mix(col, vec3(0.34, 0.52, 0.54), occlusion_tint * 0.45);
	}

	float c_max_f = max(col.r, max(col.g, col.b));
	float c_min_f = min(col.r, min(col.g, col.b));
	float sat_f = (c_max_f - c_min_f) / max(c_max_f, 0.001);
	if (sat_f > 0.78) {
		float luma_f = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(vec3(luma_f), col, 0.78 / sat_f);
	}

	NORMAL = n_out;
	ALBEDO = clamp(col, vec3(0.014), vec3(0.89));
	ROUGHNESS = rough;
	METALLIC = metal * 0.88;
	v_specular = mix(mix(0.34, 0.24, face_mask), 0.18, v_cloth_mask * 0.8 + hair_mask * 0.6);
	SPECULAR = painted_light_active ? 0.02 : v_specular;
	AO = tex_ao;
	v_ao = tex_ao;

	vec3 flash_col = vec3(0.85, 0.79, 0.65) * hit_flash * 0.70;
	EMISSION = clamp(flash_col, vec3(0.0), vec3(1.2));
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
		float skin_or_hair_w = clamp((ROUGHNESS - 0.80) / 0.16, 0.0, 1.0);
		float garment_w = 1.0 - skin_or_hair_w;
		if (LIGHT_IS_DIRECTIONAL) {
			if (world_l.y > 0.0) {
				// 3-band gongbi cel/toon ramp
				float shade_driver = ndotl_raw * 0.72 + (v_ao - 0.68) * 0.50 - (1.0 - ATTENUATION) * 0.32;
				float band_mid = smoothstep(-0.20, -0.08, shade_driver);
				float band_lit = smoothstep(0.22, 0.34, shade_driver);

				// Subtle celadon-slate shadow shift so warm garments retain natural hue
				float st_mean = max(0.15, (painted_shadow_tint.r + painted_shadow_tint.g + painted_shadow_tint.b) / 3.0);
				vec3 cool_shd_hue = mix(vec3(1.0), clamp(painted_shadow_tint / st_mean, vec3(0.86), vec3(1.14)), 0.45);
				vec3 band0_col = cool_shd_hue * vec3(0.79, 0.82, 0.85) * mix(0.85, 1.0, v_ao);
				vec3 band1_col = vec3(0.96, 0.97, 0.96);
				vec3 band2_col = vec3(1.09, 1.07, 1.03);

				vec3 body_toon = mix(band0_col, band1_col, band_mid);
				body_toon = mix(body_toon, band2_col, band_lit);

				float skin_step = smoothstep(-0.14, 0.08, ndotl_raw);
				vec3 skin_toon = mix(cool_shd_hue * vec3(0.86, 0.86, 0.86), vec3(1.02, 0.99, 0.95), skin_step);
				vec3 toon_srgb_gain = mix(body_toon, skin_toon, skin_or_hair_w * 0.78);

				vec3 loc_mod = clamp(painted_local_light, vec3(0.74), vec3(1.25));
				vec3 shaded_srgb = clamp(ALBEDO * toon_srgb_gain * loc_mod, vec3(0.02), vec3(0.92));
				// Prevent cool shadow shift from pushing warm/teal cloth across into violet (g < min(r, b))
				if (ALBEDO.g >= min(ALBEDO.r, ALBEDO.b)) {
					shaded_srgb.g = max(shaded_srgb.g, min(shaded_srgb.r, shaded_srgb.b) + 0.003);
				}

				// Analytical pre-compensation before apply_song_ming_lut_srgb & GLES3 output curve
				float sh_max = max(shaded_srgb.r, max(shaded_srgb.g, shaded_srgb.b));
				float sh_min = min(shaded_srgb.r, min(shaded_srgb.g, shaded_srgb.b));
				float sh_span = sh_max - sh_min;
				if (sh_span > 0.003 && garment_w > 0.35) {
					vec3 u_hue = (shaded_srgb - vec3(sh_min)) / sh_span;
					float sh_sat_cur = sh_span / max(sh_max, 0.001);
					float s_linear_target = clamp(painted_target_sat * 1.76, 0.18, 0.58);
					float s_want = clamp(mix(sh_sat_cur, s_linear_target, 0.90 * garment_w), 0.16, 0.58);
					float sh_luma = clamp(dot(shaded_srgb, vec3(0.299, 0.587, 0.114)), 0.04, 0.90);
					float l_out = 0.03 + 0.94 * pow(sh_luma, 0.97);
					vec3 unit_want = mix(vec3(1.0 - s_want), vec3(1.0), u_hue);
					vec3 lut_want = unit_want * (l_out / max(dot(unit_want, vec3(0.299, 0.587, 0.114)), 0.04));
					vec3 un_tilt = lut_want / vec3(1.01, 1.00, 0.97);
					vec3 sat_c_inv = pow(max((un_tilt - vec3(0.03)) / 0.94, vec3(0.0001)), vec3(1.0 / 0.97));
					float l_sc = dot(sat_c_inv, vec3(0.299, 0.587, 0.114));
					shaded_srgb = clamp(mix(vec3(l_sc), sat_c_inv, 1.0 / 0.88), vec3(0.012), vec3(0.96));
				}

				vec3 lut_srgb = apply_song_ming_lut_srgb(shaded_srgb);
				DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, lut_srgb / max(ALBEDO, vec3(0.001)));
			}
		} else {
			// Gentle neutral-warm lantern/cauldron rim so point lights don't cancel cool garment saturation
			float falloff = ATTENUATION * (0.30 + 0.70 * ndotl);
			float pl_lum = dot(LIGHT_COLOR * (1.0 / PI), vec3(0.299, 0.587, 0.114));
			vec3 calm_pl = mix(vec3(pl_lum), LIGHT_COLOR * (1.0 / PI), 0.30);
			DIFFUSE_LIGHT += calm_pl * 0.018 * falloff * garment_w * mix(0.70, 1.0, v_ao);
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
