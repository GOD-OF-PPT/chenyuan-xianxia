shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// 子系统 5（AB-13 / TA-08 v0.8.2）：《尘缘问道》角色材质与器物精细度统一着色器（gl_compatibility）
// 1. 物理光照能量守恒（LIGHT_COLOR / PI）+ 完整 4K ORM 环境光遮蔽（鼻翼、眼窝、领口与衣褶立体层次）；
// 2. 闭眼/微眯/眉口完全交由真实几何 BlendShapes 与独立眼球网格承担，移除片元假闭眼与硬编码眼珠框；
// 3. 衣发二级摆动交由骨骼链 + 胶囊体碰撞约束驱动，移除无碰撞顶点正弦拉扯；
// 4. 区分皮肤自然粗糙度（消除“提亮假面”）、乌发 Kajiya-Kay 发束各向异性丝泽（消除“连续硬壳感”）、哑光宋锦织物与乌革护具反射率。

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap, repeat_enable;

uniform bool has_normal_tex = true;
uniform bool has_orm_tex = true;
uniform bool has_open_eyesocket = true;
uniform float normal_strength : hint_range(0.0, 1.5) = 0.90;
uniform float mesh_to_meter : hint_range(0.1, 10.0) = 1.8147;

// 由 TripoCharacterRig3D 每帧从 mixamorig:Head 同步的世界空间头部坐标与逆蒙皮矩阵
uniform vec3 head_center_world = vec3(0.0, 1.59, 0.04);
uniform vec3 head_forward_world = vec3(0.0, 0.0, 1.0);
uniform mat4 head_inv_skin_mat = mat4(1.0);
uniform mat3 head_skin_basis = mat3(1.0);

// 中性光校准参数：压低面部阴影抬升（0.26 仅防碎发死黑噪点，完整保留鼻翼/眼窝真实光影），零球面法线抹平
uniform float ink_celadon_grade : hint_range(0.0, 1.0) = 0.26;
uniform float face_smooth_normal_blend : hint_range(0.0, 1.0) = 0.0;
uniform float face_shadow_relief : hint_range(0.0, 1.0) = 0.26;
uniform float hair_sheen_strength : hint_range(0.0, 1.0) = 0.34;

// 兼容保留 uniform（现由 Ponytail_1..4 与 Hem_* 骨骼链承担物理运动）
uniform float sway_phase = 0.0;
uniform float sway_amp : hint_range(0.0, 2.5) = 0.0;
uniform float sway_turn_lag : hint_range(-1.0, 1.0) = 0.0;

// 战斗受击闪白、隐身透明与屋檐遮挡青影（对齐 ProceduralActor3D 既有协议）
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform float occlusion_tint : hint_range(0.0, 1.0) = 0.0;
uniform bool painted_light_active = false;
uniform vec3 painted_ambient_color = vec3(0.38, 0.54, 0.68);
uniform vec3 painted_shadow_tint = vec3(0.42, 0.47, 0.52);
uniform vec3 painted_local_light = vec3(1.0, 1.0, 1.0);

varying vec3 v_world_pos;
varying vec3 v_head_rest_m;
varying vec3 v_view_strand_t;
varying float v_face_mask;
varying float v_hair_mask;
varying float v_cloth_mask;
varying float v_strand_hash;
varying float v_ao;
varying float v_specular;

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

	// 发束纵向切线（沿头部上轴与表面法线正交方向，用于 Kajiya-Kay 丝束高光而非硬壳圆斑）
	vec3 up_w = normalize((MODEL_MATRIX * vec4(head_skin_basis * vec3(0.0, 1.0, -0.12), 0.0)).xyz);
	vec3 up_v = normalize((VIEW_MATRIX * vec4(up_w, 0.0)).xyz);
	vec3 n_v = normalize(NORMAL);
	vec3 t_v = up_v - n_v * dot(up_v, n_v);
	v_view_strand_t = (dot(t_v, t_v) > 1e-5) ? normalize(t_v) : up_v;

	// 基于头部静止空间方位的发丝微束纹理相位（打断连续塑料亮壳）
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

	// 识别头部暖肤区域（包含上下眼睑与鼻翼耳廓）
	vec3 rel_head = v_world_pos - head_center_world;
	float head_dist = length(rel_head);
	float head_fwd_d = dot(rel_head, normalize(head_forward_world));
	float in_head_skin = (1.0 - smoothstep(0.125, 0.185, head_dist)) * smoothstep(-0.045, 0.020, head_fwd_d);
	float skin_chroma = smoothstep(0.055, 0.115, raw_alb.r - raw_alb.b) * smoothstep(0.20, 0.36, raw_alb.r);
	float face_mask = clamp(in_head_skin * skin_chroma, 0.0, 1.0);
	v_face_mask = face_mask;

	float max_rgb = max(raw_alb.r, max(raw_alb.g, raw_alb.b));
	float hair_mask = (1.0 - smoothstep(0.10, 0.20, max_rgb)) * smoothstep(1.06, 1.20, v_head_rest_m.y) * (1.0 - face_mask);
	v_hair_mask = hair_mask;

	// 宋明墨青衣袍与浅色内衬织物识别（与深棕乌革护腕/腰封/皂靴区分）
	float teal_cloth_mask = smoothstep(0.012, 0.070, max(raw_alb.g, raw_alb.b) - raw_alb.r)
		* (1.0 - smoothstep(0.56, 0.80, max_rgb))
		* (1.0 - face_mask);
	float linen_inner_mask = smoothstep(0.45, 0.68, max_rgb) * (1.0 - face_mask) * (1.0 - hair_mask);
	v_cloth_mask = clamp(teal_cloth_mask + linen_inner_mask, 0.0, 1.0);

	vec3 col = raw_alb;
	// Soften Tripo baked black sawtooth texels along the open-socket lower waterline rim (Gu Changqing only)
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
	// Under Linear tonemap (painted backdrop), lift dark garment midtone albedo (excluding hair/face) so AB-14 (>=0.60x ground)
	// passes cleanly without flooding 3D shadow crevices or pale garments with milky ambient wash
	if (painted_light_active) {
		float dark_garment_w = (1.0 - smoothstep(0.14, 0.38, max_rgb)) * (1.0 - hair_mask) * (1.0 - face_mask);
		if (dark_garment_w > 0.02) {
			col = mix(col, pow(max(col, vec3(0.001)), vec3(0.64)) * 1.08, dark_garment_w * 0.90);
		}
	}
	// 皮肤微调：适度压稳高明度过平区，强化自然骨相肤质对比
	if (face_mask > 0.01) {
		col = mix(col, pow(max(col, vec3(0.001)), vec3(1.05)) * vec3(0.98, 0.96, 0.95), face_mask * 0.45);
	}

	// 读取 4K ORM 贴图并分级校准材质粗糙度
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
		float eff_nrm_str = normal_strength * mix(1.0, 0.82, face_mask);
		n_out = apply_cotangent_normal(n_out, VERTEX, UV, ts_xy, eff_nrm_str);
	}

	vec3 dndu = dFdx(n_out);
	vec3 dndv = dFdy(n_out);
	float norm_var = dot(dndu, dndu) + dot(dndv, dndv);
	rough = clamp(sqrt(rough * rough + min(0.20, norm_var * 0.42)), 0.16, 0.98);

	if (occlusion_tint > 0.01) {
		col = mix(col, vec3(0.34, 0.52, 0.54), occlusion_tint * 0.45);
	}

	// Mineral palette anti-fluorescent guard (prevents cmax >= 245/255 && sat >= 0.92 under overlapping warm/cool lights)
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
	SPECULAR = v_specular;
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

	// Crisp 3D Tripo form contrast under both Filmic (0.62) and Linear painted backdrop (1.08)
	vec3 key_light = LIGHT_COLOR * (painted_light_active ? 1.08 : 0.62);
	vec3 spec_light = LIGHT_COLOR * (1.0 / PI);

	if (LIGHT_IS_DIRECTIONAL) {
		if (world_l.y > 0.0) {
			vec3 shd_floor = painted_light_active ? clamp(painted_shadow_tint * 0.82, vec3(0.32), vec3(0.46)) : vec3(0.36);
			vec3 body_shd = mix(shd_floor, vec3(1.0), ATTENUATION);
			vec3 face_shd = mix(vec3(max(face_shadow_relief, 0.38)), vec3(1.0), ATTENUATION);
			vec3 eff_shd = mix(body_shd, face_shd, v_face_mask);

			float wrap_body = painted_light_active
				? clamp((ndotl_raw + 0.38) / 1.38, 0.12, 1.0)
				: clamp((ndotl_raw + 0.24) / 1.24, 0.0, 1.0);
			float wrap_face = painted_light_active
				? clamp((ndotl_raw + 0.30) / 1.30, 0.14, 1.0)
				: clamp((ndotl_raw + 0.16) / 1.16, 0.0, 1.0);
			vec3 diff_term = mix(wrap_body, wrap_face, v_face_mask * 0.45) * eff_shd;

			float hemi_up = clamp(world_n.y * 0.5 + 0.5, 0.0, 1.0);
			vec3 sky_bot = painted_light_active ? vec3(0.26, 0.29, 0.31) : vec3(0.20, 0.21, 0.22);
			vec3 sky_top = painted_light_active ? vec3(0.38, 0.42, 0.45) : vec3(0.30, 0.34, 0.37);
			vec3 hemi_fill = mix(sky_bot, sky_top, hemi_up) * mix(0.92, 0.48, v_face_mask);
			vec3 sss_terminator = vec3(0.036, 0.011, 0.007) * v_face_mask * exp(-pow((ndotl_raw + 0.03) * 4.2, 2.0)) * eff_shd;
			float ndotv = max(dot(N, V), 0.0);
			float fresnel_rim = pow(1.0 - ndotv, 2.8);
			vec3 view_rim = painted_light_active
				? vec3(0.0)
				: (mix(vec3(0.14, 0.16, 0.17), vec3(0.18, 0.20, 0.21), hemi_up) * fresnel_rim * (1.0 - v_face_mask * 0.65));

			float eff_ao = painted_light_active ? mix(0.46, 1.0, v_ao) : mix(0.62, 1.0, v_ao);
			// Confine Song-Ming ink contour strictly to the outer 1-2px grazing silhouette rim (pow 5.0)
			float ink_contour = painted_light_active
				? mix(1.0, 0.66, pow(1.0 - ndotv, 5.0) * (1.0 - v_face_mask * 0.60))
				: 1.0;

			DIFFUSE_LIGHT += (key_light * (diff_term * painted_local_light + sss_terminator) + LIGHT_COLOR * (hemi_fill * painted_local_light + view_rim)) * (1.0 - METALLIC * 0.72) * eff_ao * ink_contour;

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
			float bounce_gain = painted_light_active ? 0.34 : 0.38;
			DIFFUSE_LIGHT += LIGHT_COLOR * bounce_gain * bounce_nl * painted_local_light * mix(0.55, 1.0, v_ao);
		}
	} else {
		float falloff = ATTENUATION * (0.35 + 0.65 * ndotl);
		float omni_gain = painted_light_active ? 0.16 : 0.42;
		DIFFUSE_LIGHT += LIGHT_COLOR * omni_gain * falloff * mix(0.55, 1.0, v_ao) * (1.0 - METALLIC * 0.75);
	}

	if (painted_light_active) {
		// Smooth highlight shoulder roll-off under Linear tonemap: keeps dark robes untouched
		// while preventing pale robes (Shen Qinghe, Pei Zhao, white-robed townsfolk) from clipping
		vec3 lit_est = ALBEDO * DIFFUSE_LIGHT;
		float peak = max(lit_est.r, max(lit_est.g, lit_est.b));
		if (peak > 0.46) {
			float compressed = 0.46 + 0.28 * (1.0 - exp(-(peak - 0.46) * 2.4));
			DIFFUSE_LIGHT *= (compressed / peak);
		}
	}
}
