shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// 子系统 5（AB-13 / TA-08）：《尘缘问道》Tripo H3.5 角色专属宋明武侠风格化去面影着色器（gl_compatibility）
// 1. 保留 2K/4K Delight PBR 织物、牛皮、乌木与青玉微肌理，采用屏幕空间余切标架（Cotangent TBN）+ fwidth/Specular AA；
// 2. 头部空间球面 + 肤色色度双重遮罩（face_skin_mask）：屏蔽额前碎发投射在脸颊上的生硬阴影条纹，混合平滑球面朝向法线，呈现干净温润的武侠骨相受光；
// 3. 主光 2–3 档冷暖矿物色阶（暖阳受光 / 苍青中调 / 烟雨冷青背阴）+ 乌发丝绸微高光带；
// 4. 顶点级马尾与高开衩下摆阻尼弹簧风动（严格由逻辑时钟 sway_phase 驱动，Space 战术凝时 100% 定格）。

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap, repeat_enable;

uniform bool has_normal_tex = true;
uniform bool has_orm_tex = true;
uniform float normal_strength : hint_range(0.0, 1.5) = 0.72;
uniform float mesh_to_meter : hint_range(0.1, 10.0) = 1.8147;

// 由 TripoCharacterRig3D 每帧从 mixamorig:Head 同步的世界空间头部坐标与朝向（用于精准面部去碎发黑影与球面平滑法线）
uniform vec3 head_center_world = vec3(0.0, 1.59, 0.04);
uniform vec3 head_forward_world = vec3(0.0, 0.0, 1.0);
uniform vec3 head_up_world = vec3(0.0, 1.0, 0.0);
uniform vec3 head_right_world = vec3(-1.0, 0.0, 0.0);

// 宋明矿物色调与受光色阶控制
uniform float ink_celadon_grade : hint_range(0.0, 1.0) = 0.36;
uniform float face_smooth_normal_blend : hint_range(0.0, 1.0) = 0.66;
uniform float face_shadow_relief : hint_range(0.0, 1.0) = 0.92;
uniform float hair_sheen_strength : hint_range(0.0, 1.0) = 0.42;
uniform float blink_amount : hint_range(0.0, 1.0) = 0.0;

// 次级风动与惯性摆动（仅受 combat_delta 推进的逻辑相位驱动，严禁使用内置 TIME）
uniform float sway_phase = 0.0;
uniform float sway_amp : hint_range(0.0, 2.5) = 1.0;
uniform float sway_turn_lag : hint_range(-1.0, 1.0) = 0.0;

// 战斗受击闪白、隐身透明与屋檐遮挡青影（对齐 ProceduralActor3D 既有协议）
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform float occlusion_tint : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_rest_m;
varying float v_face_mask;
varying float v_hair_mask;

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
	float aa_atten = (1.0 - smoothstep(0.020, 0.085, uv_fw)) * strength;
	vec3 tsn = normalize(vec3(ts_xy * aa_atten, 1.0));
	return normalize(T * (tsn.x * invmax) + B * (tsn.y * invmax) + n_view * tsn.z);
}

vec3 clamp_mineral_palette(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (cmax > 0.91) {
		c *= 0.91 / cmax;
	}
	if (sat > 0.72) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.72 / sat);
	}
	return clamp(c, vec3(0.022), vec3(0.91));
}

void vertex() {
	vec3 p_m = VERTEX * mesh_to_meter;
	v_rest_m = p_m;

	// 1. 脑后马尾束发阻尼弹簧风动（发根 y>=1.55 或贴颈 z>=-0.052 处权重归零，杜绝脱节）
	float tail_w = smoothstep(-0.052, -0.140, p_m.z)
		* smoothstep(1.10, 1.25, p_m.y)
		* (1.0 - smoothstep(1.50, 1.59, p_m.y));

	// 2. 高开衩外袍下摆微风轻拂（内外层同相位平滑摆动，杜绝内衬剪切穿出外摆）
	float r_xz = length(p_m.xz);
	float hem_w = smoothstep(0.115, 0.145, r_xz)
		* (1.0 - smoothstep(0.24, 0.72, p_m.y))
		* smoothstep(0.16, 0.26, p_m.y);

	if (tail_w > 0.001 || hem_w > 0.001) {
		float tail_wave = sin(sway_phase * 2.5 - p_m.y * 5.8) * 0.012 * sway_amp + sway_turn_lag * 0.024;
		float hem_wave_x = sin(sway_phase * 2.0 - p_m.y * 3.0) * 0.0032 * sway_amp + sway_turn_lag * 0.006;
		float hem_wave_z = cos(sway_phase * 1.8 - p_m.y * 2.6) * 0.0024 * sway_amp;
		vec3 disp_m = vec3(
			tail_wave * tail_w + hem_wave_x * hem_w,
			0.0,
			-abs(tail_wave) * 0.28 * tail_w + hem_wave_z * hem_w
		);
		VERTEX += disp_m / max(0.05, mesh_to_meter);
	}

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (alpha_mul < 0.99) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (alpha_mul < bayer) {
			discard;
		}
	}

	vec4 alb_s = texture(albedo_tex, UV);
	vec3 raw_alb = alb_s.rgb;

	// 计算头部局部坐标与面部暖肤遮罩（精准区分面部皮肤 vs 黑色额发/眉毛/青玉发冠）
	vec3 rel_head = v_world_pos - head_center_world;
	float head_dist = length(rel_head);
	float head_fwd_d = dot(rel_head, normalize(head_forward_world));
	float head_up_d = dot(rel_head, normalize(head_up_world));
	float head_side_d = abs(dot(rel_head, normalize(head_right_world)));

	float in_head_front = (1.0 - smoothstep(0.115, 0.175, head_dist)) * smoothstep(-0.025, 0.030, head_fwd_d);
	float skin_chroma = smoothstep(0.052, 0.115, raw_alb.r - raw_alb.b) * smoothstep(0.24, 0.38, raw_alb.r);
	float face_mask = clamp(in_head_front * skin_chroma, 0.0, 1.0);
	v_face_mask = face_mask;

	float max_rgb = max(raw_alb.r, max(raw_alb.g, raw_alb.b));
	float hair_mask = (1.0 - smoothstep(0.12, 0.23, max_rgb)) * smoothstep(1.10, 1.24, v_rest_m.y) * (1.0 - face_mask);
	v_hair_mask = hair_mask;

	// 1. 宋明墨青矿物色谱微调（将偏鲜青绿外袍收敛为母版 A 沉稳深墨青灰，同时完整保留肤色、乌革与青铜）
	vec3 col = raw_alb;
	float teal_cloth_mask = smoothstep(0.015, 0.075, max(raw_alb.g, raw_alb.b) - raw_alb.r)
		* (1.0 - smoothstep(0.55, 0.78, max_rgb))
		* (1.0 - face_mask);
	if (teal_cloth_mask > 0.01 && ink_celadon_grade > 0.01) {
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 song_ink_teal = mix(vec3(luma), col, 0.72) * vec3(0.84, 0.90, 0.94);
		col = mix(col, song_ink_teal, teal_cloth_mask * ink_celadon_grade);
	}

	// 面部自然温润气色（克制提亮，保留鼻梁、眉弓与下颌立体明暗转折，不过曝发白）
	if (face_mask > 0.01) {
		vec3 warm_jade_skin = col * vec3(1.015, 0.995, 0.985) + vec3(0.006, 0.002, 0.001);
		col = mix(col, warm_jade_skin, face_mask * 0.42);
	}
	if (blink_amount > 0.02 && in_head_front > 0.45) {
		float eye_band_y = 1.0 - smoothstep(0.004, 0.015, abs(head_up_d - 0.018));
		float eye_band_x = smoothstep(0.014, 0.022, head_side_d) * (1.0 - smoothstep(0.048, 0.060, head_side_d));
		float eye_dark = (1.0 - skin_chroma) * eye_band_y * eye_band_x;
		vec3 lid_skin = vec3(0.58, 0.44, 0.39);
		col = mix(col, lid_skin, clamp(eye_dark * blink_amount * 0.92, 0.0, 0.92));
	}

	// 2. ORM 与切线法线（面部区域平滑抑制高频鼻翼/眼窝噪点，适度混合球面武侠骨相法线）
	float rough = 0.72;
	float metal = 0.0;
	float tex_ao = 1.0;
	if (has_orm_tex) {
		vec4 orm_s = texture(orm_tex, UV);
		rough = clamp(orm_s.g, 0.12, 0.96);
		metal = clamp(orm_s.b, 0.0, 0.92);
	}
	rough = mix(rough, clamp(rough * 1.08, 0.62, 0.90), face_mask);
	metal = mix(metal, 0.0, face_mask);

	vec3 n_geom = normalize(NORMAL);
	vec3 n_out = n_geom;
	if (has_normal_tex && normal_strength > 0.01) {
		vec2 ts_xy = texture(normal_tex, UV).rg * 2.0 - 1.0;
		float eff_nrm_str = normal_strength * mix(1.0, 0.32, face_mask);
		n_out = apply_cotangent_normal(n_out, VERTEX, UV, ts_xy, eff_nrm_str);
	}

	if (face_mask > 0.01 && face_smooth_normal_blend > 0.01) {
		vec3 proxy_center = head_center_world - normalize(head_forward_world) * 0.045;
		vec3 sphere_w = normalize(mix(normalize(head_forward_world), normalize(v_world_pos - proxy_center), 0.62));
		vec3 sphere_v = normalize((VIEW_MATRIX * vec4(sphere_w, 0.0)).xyz);
		n_out = normalize(mix(n_out, sphere_v, face_mask * face_smooth_normal_blend * 0.72));
	}

	// 单通道屏幕空间掠射角工笔墨线轮廓（随视距像素自适应收敛，彻底根除双层衣裤反向壳体穿插黑斑，且省去 9.4 万面二次Pass）
	float ndotv_geom = abs(dot(n_geom, normalize(VIEW)));
	float nv_fw = clamp(fwidth(ndotv_geom), 0.015, 0.16);
	float ink_edge = (1.0 - smoothstep(0.11, 0.11 + nv_fw * 1.45, ndotv_geom)) * (1.0 - face_mask * 0.92);
	col = mix(col, vec3(0.055, 0.070, 0.085), ink_edge * 0.78);

	// Kaplanyan 几何高光抗锯齿（Specular AA）
	vec3 dndu = dFdx(n_out);
	vec3 dndv = dFdy(n_out);
	float norm_var = dot(dndu, dndu) + dot(dndv, dndv);
	rough = clamp(sqrt(rough * rough + min(0.26, norm_var * 0.55)), 0.10, 0.98);

	if (occlusion_tint > 0.01) {
		col = mix(col, vec3(0.34, 0.52, 0.54), occlusion_tint * 0.45);
	}

	NORMAL = n_out;
	ALBEDO = clamp_mineral_palette(col);
	ROUGHNESS = rough;
	METALLIC = metal * 0.85;
	SPECULAR = mix(0.24, 0.09, face_mask);
	AO = tex_ao;

	vec3 flash_col = vec3(0.85, 0.79, 0.65) * hit_flash * 0.70;
	EMISSION = clamp(flash_col, vec3(0.0), vec3(1.2));
}

void light() {
	vec3 world_l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
	vec3 N = normalize(NORMAL);
	vec3 L = normalize(LIGHT);
	vec3 V = normalize(VIEW);
	vec3 H = normalize(L + V);

	float ndotl = dot(N, L);
	float ndotv = max(dot(N, V), 0.001);
	float ndoth = max(dot(N, H), 0.0);

	// 面部软包裹受光 + 碎发/手掌投射阴影柔化（消除额前碎发投脸黑条与衣摆手影死黑块）
	float wrap = mix(0.18, 0.30, v_face_mask);
	float nl_wrap = clamp((ndotl + wrap) / (1.0 + wrap), 0.0, 1.0);

	if (LIGHT_IS_DIRECTIONAL) {
		if (world_l.y > 0.0) {
			float shd_raw = mix(0.68, 1.0, ATTENUATION);
			float eff_shd = mix(shd_raw, max(shd_raw, face_shadow_relief), v_face_mask);
			float lit = nl_wrap * eff_shd;

			// 宋明工笔武侠 3 档柔和矿物色阶（背阴烟雨冷青 -> 中调原色 -> 暖阳亮部）
			float band_mid = smoothstep(0.24, 0.48, lit);
			float band_hi = smoothstep(0.66, 0.88, lit);
			float stepped_lit = mix(0.30, 0.66, band_mid) + 0.26 * band_hi;
			float final_lit = mix(lit, stepped_lit, mix(0.52, 0.62, v_face_mask));

			vec3 cool_shadow_tint = mix(vec3(0.06, 0.11, 0.15), vec3(0.12, 0.095, 0.095), v_face_mask);
			vec3 sss_warm = vec3(0.14, 0.06, 0.05) * v_face_mask * exp(-pow((ndotl + 0.05) * 2.8, 2.0)) * eff_shd;
			float key_mul = mix(0.72, 0.60, v_face_mask);

			DIFFUSE_LIGHT += LIGHT_COLOR * (key_mul * final_lit + sss_warm) * (1.0 - METALLIC * 0.72)
				+ cool_shadow_tint * (1.0 - final_lit) * (1.0 - METALLIC * 0.65);

			// 器物微高光 + 乌发丝绸冷青高光带 + 边缘青岚轮廓微逆光
			float spec_pow = exp2(mix(12.0, 3.0, ROUGHNESS));
			float ggx_approx = pow(ndoth, spec_pow) * (1.0 - ROUGHNESS * 0.78) * step(0.0, ndotl);
			vec3 spec_col = mix(vec3(0.22), ALBEDO, METALLIC) * ggx_approx * (1.0 - v_face_mask * 0.85);

			if (v_hair_mask > 0.02 && hair_sheen_strength > 0.01) {
				float shift_h = clamp(1.0 - abs(ndoth - 0.22) * 3.4, 0.0, 1.0);
				float hair_ribbon = pow(shift_h, 5.0) * smoothstep(-0.05, 0.25, ndotl);
				spec_col += vec3(0.16, 0.23, 0.27) * hair_ribbon * v_hair_mask * hair_sheen_strength;
			}
			float fresnel_rim = pow(1.0 - ndotv, 4.0) * smoothstep(0.15, 0.65, final_lit);
			DIFFUSE_LIGHT += vec3(0.08, 0.12, 0.14) * fresnel_rim * (1.0 - v_face_mask * 0.75);
			SPECULAR_LIGHT += LIGHT_COLOR * 0.44 * spec_col * eff_shd;
		} else {
			// 东南地面暖色漫反射辅光（Ground Bounce）
			float bounce_w = 0.36 + 0.64 * clamp(ndotl * 0.5 + 0.5, 0.0, 1.0);
			DIFFUSE_LIGHT += LIGHT_COLOR * 0.36 * bounce_w * (1.0 - v_face_mask * 0.35);
		}
	} else {
		float falloff = ATTENUATION * ATTENUATION * (0.35 + 0.65 * max(0.0, ndotl));
		vec3 add_d = min(LIGHT_COLOR * 0.30, vec3(0.86, 0.58, 0.38)) * falloff;
		DIFFUSE_LIGHT += add_d / (vec3(1.0) + DIFFUSE_LIGHT * 0.85);
	}
}
