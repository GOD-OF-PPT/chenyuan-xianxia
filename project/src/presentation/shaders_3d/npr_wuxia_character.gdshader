shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// 子系统 5（AB-13 / TA-08）：《尘缘问道》Tripo H3.5 角色宋明武侠立体骨相、微表情与灵动双眸着色器（gl_compatibility）
// 1. 保留 2K/4K Delight PBR 织物、牛皮、乌木与青玉微肌理，采用屏幕空间余切标架（Cotangent TBN）+ fwidth/Specular AA；
// 2. 仅在方向光阴影接收项（ATTENUATION）上屏蔽额前碎发投射在脸颊上的生硬黑条，低权重混合平滑法线，完整保留鼻梁、眉弓、人中与下颌立体转折（消除白面假面感）；
// 3. 蒙皮前米制静止空间（UV 孤岛门控 100% 避开额前垂发）驱动三维上下眼睑眨眼/凝神微眯、剑眉舒蹙与唇颌微呼吸；
// 4. 片元/光照层按实测左右眼 2×2 UV 雅可比矩阵驱动虹膜注视/微扫视，并叠加湿润角膜眼神光；
// 5. 顶点级马尾与高开衩下摆阻尼弹簧风动（严格由逻辑时钟 sway_phase 驱动，Space 战术凝时 100% 定格）。

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap, repeat_enable;

uniform bool has_normal_tex = true;
uniform bool has_orm_tex = true;
uniform float normal_strength : hint_range(0.0, 1.5) = 0.74;
uniform float mesh_to_meter : hint_range(0.1, 10.0) = 1.8147;

// 由 TripoCharacterRig3D 每帧从 mixamorig:Head 同步的世界空间头部坐标与逆蒙皮矩阵（消除 GLES3 蒙皮位移，令微表情与虹膜视线全动作 100% 精准）
uniform vec3 head_center_world = vec3(0.0, 1.59, 0.04);
uniform vec3 head_forward_world = vec3(0.0, 0.0, 1.0);
uniform vec3 head_up_world = vec3(0.0, 1.0, 0.0);
uniform vec3 head_right_world = vec3(-1.0, 0.0, 0.0);
uniform mat4 head_inv_skin_mat = mat4(1.0);
uniform mat3 head_skin_basis = mat3(1.0);

// 宋明矿物色调与立体面部受光控制（低平滑混合保留立体五官骨相，高阴影释放消除额发黑条）
uniform float ink_celadon_grade : hint_range(0.0, 1.0) = 0.36;
uniform float face_smooth_normal_blend : hint_range(0.0, 1.0) = 0.18;
uniform float face_shadow_relief : hint_range(0.0, 1.0) = 0.88;
uniform float hair_sheen_strength : hint_range(0.0, 1.0) = 0.42;

// 3D 顶点微表情与双眸虹膜注视参数（全部由 combat_delta 推进）
uniform float blink_amount : hint_range(0.0, 1.0) = 0.0;
uniform float expr_brow : hint_range(-1.0, 1.0) = 0.0;   // >0 剑眉凛然微蹙，<0 清朗舒眉
uniform float expr_focus : hint_range(0.0, 1.0) = 0.0;   // 凝神微眯下睑卧蚕聚气
uniform float expr_smile : hint_range(0.0, 1.0) = 0.0;   // 温润浅笑嘴角与苹果肌微扬
uniform float jaw_open : hint_range(0.0, 1.0) = 0.0;     // 呼吸吐纳 / 挥剑沉气微启唇颌
uniform vec2 eye_gaze_xy = vec2(0.0, 0.0);               // 左右眼同步 3D 视线偏移（单位：米，约 ±0.0024）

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
varying vec3 v_head_rest_m;
varying float v_face_mask;
varying float v_hair_mask;
varying float v_eye_wet_mask;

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
	// 逆蒙皮还原头部静止空间米制坐标（GLES3 下 VERTEX 已蒙皮，经 head_inv_skin_mat 还原后全动作零漂移！）
	vec3 hm = (head_inv_skin_mat * vec4(VERTEX, 1.0)).xyz * mesh_to_meter;
	v_head_rest_m = hm;
	vec3 body_disp_m = vec3(0.0);
	vec3 head_disp_m = vec3(0.0);

	// 1. 脑后马尾束发阻尼弹簧风动（发根 hm.y>=1.54 或贴颈处权重归零，杜绝脱节）
	float tail_w = smoothstep(-0.052, -0.140, hm.z)
		* smoothstep(1.10, 1.25, hm.y)
		* (1.0 - smoothstep(1.48, 1.57, hm.y));

	// 2. 高开衩外袍下摆微风轻拂
	float r_xz = length(p_m.xz);
	float hem_w = smoothstep(0.115, 0.145, r_xz)
		* (1.0 - smoothstep(0.24, 0.72, p_m.y))
		* smoothstep(0.16, 0.26, p_m.y);

	if (tail_w > 0.001) {
		float tail_wave = sin(sway_phase * 2.5 - hm.y * 5.8) * 0.013 * sway_amp + sway_turn_lag * 0.026;
		head_disp_m += vec3(tail_wave * tail_w, 0.0, -abs(tail_wave) * 0.28 * tail_w);
	}
	if (hem_w > 0.001) {
		float hem_wave_x = sin(sway_phase * 2.0 - p_m.y * 3.0) * 0.0036 * sway_amp + sway_turn_lag * 0.007;
		float hem_wave_z = cos(sway_phase * 1.8 - p_m.y * 2.6) * 0.0028 * sway_amp;
		body_disp_m += vec3(hem_wave_x * hem_w, 0.0, hem_wave_z * hem_w);
	}

	// 3. 头部逆蒙皮精确空间 3D 微表情变形（眼眉 UV 孤岛门控 100% 排除额前垂落碎发，绝不牵连发丝变形）
	if (hm.y > 1.488 && hm.y < 1.632 && hm.z > 0.098) {
		float eye_brow_uv_gate = smoothstep(0.165, 0.178, UV.x)
			* (1.0 - smoothstep(0.282, 0.300, UV.x))
			* smoothstep(0.575, 0.590, UV.y)
			* (1.0 - smoothstep(0.695, 0.710, UV.y));

		if (eye_brow_uv_gate > 0.01) {
			float eye_cx = (hm.x >= 0.0) ? 0.0372 : -0.0365;
			// 宽缓眼眶皮肤微联动（大幅降低跨三角面剪切梯度，杜绝不规则三角网扭曲烘焙睫毛线；主闭眼交由片元 UV 雅可比上睑垂幕完成）
			float arch_x = clamp(1.0 - pow((hm.x - eye_cx) / 0.0185, 2.0), 0.0, 1.0) * eye_brow_uv_gate;

			float ulid_w = arch_x
				* smoothstep(1.5920, 1.6010, hm.y)
				* (1.0 - smoothstep(1.6080, 1.6180, hm.y));
			float llid_w = arch_x
				* smoothstep(1.5840, 1.5900, hm.y)
				* (1.0 - smoothstep(1.5935, 1.5975, hm.y));

			head_disp_m.y -= ulid_w * (0.0018 * blink_amount + 0.0014 * expr_focus);
			head_disp_m.y += llid_w * (0.0014 * blink_amount + 0.0015 * expr_focus + 0.0015 * expr_smile);

			// 剑眉三维舒蹙：克制儒雅的武侠剑眉（眉头微沉聚气、眉峰轻扬，避免夸张折角）
			float brow_y_w = eye_brow_uv_gate
				* smoothstep(1.6035, 1.6085, hm.y)
				* (1.0 - smoothstep(1.6210, 1.6300, hm.y));
			float abs_x = abs(hm.x);
			float in_brow_w = brow_y_w
				* smoothstep(0.006, 0.016, abs_x)
				* (1.0 - smoothstep(0.028, 0.042, abs_x));
			float out_brow_w = brow_y_w
				* smoothstep(0.030, 0.040, abs_x)
				* (1.0 - smoothstep(0.049, 0.058, abs_x));
			float sx = (hm.x >= 0.0) ? 1.0 : -1.0;

			head_disp_m.y -= in_brow_w * 0.0026 * expr_brow;
			head_disp_m.x -= sx * in_brow_w * 0.0014 * max(0.0, expr_brow);
			head_disp_m.z += in_brow_w * 0.0008 * max(0.0, expr_brow);
			head_disp_m.y += out_brow_w * 0.0016 * expr_brow;
			NORMAL = normalize(NORMAL + head_skin_basis * vec3(-sx * in_brow_w * 0.09 * expr_brow, -in_brow_w * 0.14 * expr_brow, 0.0));
		}

		// 嘴角温润微扬、苹果肌联动与下唇/下颌呼吸吐纳
		float abs_mx = abs(hm.x);
		float msx = (hm.x >= 0.0) ? 1.0 : -1.0;
		if (expr_smile > 0.005) {
			float corner_w = exp(-pow((abs_mx - 0.0205) / 0.0095, 2.0))
				* exp(-pow((hm.y - 1.5310) / 0.0085, 2.0))
				* smoothstep(0.104, 0.115, hm.z);
			float cheek_w = exp(-pow((abs_mx - 0.0330) / 0.0140, 2.0))
				* exp(-pow((hm.y - 1.5610) / 0.0155, 2.0))
				* smoothstep(0.102, 0.113, hm.z);
			head_disp_m.y += corner_w * 0.0046 * expr_smile + cheek_w * 0.0020 * expr_smile;
			head_disp_m.x += msx * corner_w * 0.0020 * expr_smile;
			head_disp_m.z += cheek_w * 0.0012 * expr_smile - corner_w * 0.0008 * expr_smile;
		}
		if (jaw_open > 0.005) {
			float jaw_w = (1.0 - smoothstep(0.018, 0.034, abs_mx))
				* smoothstep(1.490, 1.500, hm.y)
				* (1.0 - smoothstep(1.5275, 1.5312, hm.y))
				* smoothstep(0.106, 0.115, hm.z);
			head_disp_m.y -= jaw_w * 0.0040 * jaw_open;
			head_disp_m.z -= jaw_w * 0.0011 * jaw_open;
		}
	}

	vec3 total_disp_m = body_disp_m + head_skin_basis * head_disp_m;
	if (dot(total_disp_m, total_disp_m) > 1e-12) {
		VERTEX += total_disp_m / max(0.05, mesh_to_meter);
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

	vec2 sample_uv = UV;
	vec4 alb_s = texture(albedo_tex, sample_uv);
	vec3 raw_alb0 = alb_s.rgb;

	// 实测左右眼 2×2 UV 雅可比矩阵：基于逆蒙皮头部坐标 v_head_rest_m 精准命中眼裂非皮肤纹素，全动作同步注视与微扫视！
	float eye_uv_island = smoothstep(0.165, 0.178, UV.x)
		* (1.0 - smoothstep(0.282, 0.300, UV.x))
		* smoothstep(0.575, 0.590, UV.y)
		* (1.0 - smoothstep(0.695, 0.710, UV.y));
	float eye_cx = (v_head_rest_m.x >= 0.0) ? 0.0372 : -0.0365;
	float eye_dx = (v_head_rest_m.x - eye_cx) / 0.0145;
	float eye_arch = clamp(1.0 - eye_dx * eye_dx, 0.0, 1.0);
	float eye_ap_x = 1.0 - smoothstep(0.0095, 0.0152, abs(v_head_rest_m.x - eye_cx));
	float eye_ap_y = smoothstep(1.5905, 1.5926, v_head_rest_m.y) * (1.0 - smoothstep(1.6005, 1.6032, v_head_rest_m.y));
	float eye_ap_z = 1.0 - smoothstep(0.1150, 0.1178, v_head_rest_m.z);
	float eye_aperture = eye_uv_island * eye_ap_x * eye_ap_y * eye_ap_z;
	float non_skin_eye = 1.0 - smoothstep(0.085, 0.145, raw_alb0.r - raw_alb0.b);
	float eyeball_mask = clamp(eye_aperture * non_skin_eye, 0.0, 1.0);

	vec2 duv_dx = (v_head_rest_m.x >= 0.0) ? vec2(0.3495, 0.7162) : vec2(0.0201, 0.8016);
	vec2 duv_dy = (v_head_rest_m.x >= 0.0) ? vec2(0.9430, -0.5657) : vec2(1.1764, -0.1064);

	if (eyeball_mask > 0.02 && dot(eye_gaze_xy, eye_gaze_xy) > 1e-10) {
		vec2 gaze_duv = -(eye_gaze_xy.x * duv_dx + eye_gaze_xy.y * duv_dy) * eyeball_mask;
		vec4 shifted_alb = texture(albedo_tex, clamp(UV + gaze_duv, vec2(0.175, 0.585), vec2(0.285, 0.695)));
		float shifted_non_skin = 1.0 - smoothstep(0.095, 0.155, shifted_alb.r - shifted_alb.b);
		alb_s.rgb = mix(alb_s.rgb, shifted_alb.rgb, eyeball_mask * shifted_non_skin);
	}

	vec3 raw_alb = alb_s.rgb;
	v_eye_wet_mask = eyeball_mask * (1.0 - smoothstep(0.18, 0.55, blink_amount));

	// 计算头部局部坐标与面部暖肤遮罩（精准区分面部皮肤 vs 黑色额发/眉毛/眼球）
	vec3 rel_head = v_world_pos - head_center_world;
	float head_dist = length(rel_head);
	float head_fwd_d = dot(rel_head, normalize(head_forward_world));

	float in_head_front = (1.0 - smoothstep(0.115, 0.175, head_dist)) * smoothstep(-0.025, 0.030, head_fwd_d);
	float skin_chroma = smoothstep(0.052, 0.115, raw_alb.r - raw_alb.b) * smoothstep(0.24, 0.38, raw_alb.r);
	float face_mask = clamp(in_head_front * skin_chroma * (1.0 - eyeball_mask), 0.0, 1.0);
	v_face_mask = face_mask;

	float max_rgb = max(raw_alb.r, max(raw_alb.g, raw_alb.b));
	float hair_mask = (1.0 - smoothstep(0.12, 0.23, max_rgb)) * smoothstep(1.10, 1.24, v_head_rest_m.y) * (1.0 - face_mask) * (1.0 - eyeball_mask);
	v_hair_mask = hair_mask;

	// 1. 宋明墨青矿物色谱微调（将偏鲜青绿外袍收敛为母版 A 沉稳深墨青灰，同时完整保留真实五官骨相肤色）
	vec3 col = raw_alb;
	float teal_cloth_mask = smoothstep(0.015, 0.075, max(raw_alb.g, raw_alb.b) - raw_alb.r)
		* (1.0 - smoothstep(0.55, 0.78, max_rgb))
		* (1.0 - face_mask);
	if (teal_cloth_mask > 0.01 && ink_celadon_grade > 0.01) {
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 song_ink_teal = mix(vec3(luma), col, 0.72) * vec3(0.84, 0.90, 0.94);
		col = mix(col, song_ink_teal, teal_cloth_mask * ink_celadon_grade);
	}

	// 面部自然血色与眼窝柔化
	if (face_mask > 0.01) {
		float cheek_lip_warm = exp(-pow((v_head_rest_m.y - 1.548) / 0.026, 2.0)) * smoothstep(0.105, 0.125, v_head_rest_m.z);
		vec3 natural_vitality = col * mix(vec3(0.985, 0.978, 0.975), vec3(1.015, 0.972, 0.962), cheek_lip_warm * 0.55);
		col = mix(col, natural_vitality, face_mask * 0.55);
	}

	// 逐像素抛物线上睑闭眼垂幕：采样自身真实上眼睑暖肤色并勾勒柔和弧形下闭眼线（零三角面锯齿扭曲！）
	if (blink_amount > 0.08 && eye_aperture > 0.01) {
		vec3 upper_lid_sample = texture(albedo_tex, clamp(UV + duv_dy * 0.0082, vec2(0.175, 0.585), vec2(0.285, 0.695))).rgb;
		vec3 clean_lid_skin = mix(vec3(0.73, 0.56, 0.49), upper_lid_sample, step(0.10, upper_lid_sample.r - upper_lid_sample.b));
		float rim_y = mix(1.6018, 1.5922 + (1.0 - eye_arch) * 0.0016, clamp(blink_amount, 0.0, 1.0));
		float cover_w = smoothstep(rim_y - 0.0006, rim_y + 0.0014, v_head_rest_m.y) * eye_aperture;
		float closed_lash = exp(-pow((v_head_rest_m.y - rim_y) / 0.00085, 2.0)) * eye_aperture * eye_arch * smoothstep(0.25, 0.75, blink_amount);
		col = mix(col, clean_lid_skin, clamp(cover_w * smoothstep(0.08, 0.35, blink_amount), 0.0, 0.98));
		col = mix(col, vec3(0.13, 0.09, 0.08), clamp(closed_lash * 0.88, 0.0, 0.88));
		v_face_mask = max(v_face_mask, cover_w * 0.90);
	}

	// 2. ORM 与切线法线（保留鼻梁、眉弓、人中与下颌几何明暗，湿润角膜赋予清亮低粗糙度）
	float rough = 0.72;
	float metal = 0.0;
	float tex_ao = 1.0;
	if (has_orm_tex) {
		vec4 orm_s = texture(orm_tex, sample_uv);
		rough = clamp(orm_s.g, 0.12, 0.96);
		metal = clamp(orm_s.b, 0.0, 0.92);
	}
	rough = mix(rough, clamp(rough * 1.04, 0.56, 0.86), face_mask);
	rough = mix(rough, 0.08, v_eye_wet_mask);
	metal = mix(metal, 0.0, max(face_mask, eyeball_mask));

	vec3 n_geom = normalize(NORMAL);
	vec3 n_out = n_geom;
	if (has_normal_tex && normal_strength > 0.01) {
		vec2 ts_xy = texture(normal_tex, sample_uv).rg * 2.0 - 1.0;
		float eff_nrm_str = normal_strength * mix(1.0, 0.48, face_mask) * (1.0 - v_eye_wet_mask * 0.85);
		n_out = apply_cotangent_normal(n_out, VERTEX, sample_uv, ts_xy, eff_nrm_str);
	}

	// 低权重混合头部朝向球面法线（默认仅 0.18，柔化眼窝细碎折面而不抹平鼻梁与颧颌骨相！）
	if (face_mask > 0.01 && face_smooth_normal_blend > 0.01) {
		vec3 proxy_center = head_center_world - normalize(head_forward_world) * 0.055;
		vec3 sphere_w = normalize(mix(normalize(head_forward_world), normalize(v_world_pos - proxy_center), 0.78));
		vec3 sphere_v = normalize((VIEW_MATRIX * vec4(sphere_w, 0.0)).xyz);
		n_out = normalize(mix(n_out, sphere_v, face_mask * face_smooth_normal_blend));
	}

	// 湿润角膜凸球面法线，令虹膜产生灵动清亮的眼神光
	if (v_eye_wet_mask > 0.02) {
		vec2 eye_local = vec2((v_head_rest_m.x - eye_cx) / 0.012, (v_head_rest_m.y - 1.596) / 0.006);
		vec3 cornea_w = normalize(
			normalize(head_forward_world)
			- normalize(head_right_world) * (eye_local.x * 0.36)
			+ normalize(head_up_world) * (eye_local.y * 0.36)
		);
		vec3 cornea_v = normalize((VIEW_MATRIX * vec4(cornea_w, 0.0)).xyz);
		n_out = normalize(mix(n_out, cornea_v, v_eye_wet_mask * 0.78));
	}

	// 单通道屏幕空间掠射角工笔墨线轮廓（随视距像素自适应收敛，彻底根除双层衣裤反向壳体穿插黑斑）
	float ndotv_geom = abs(dot(n_geom, normalize(VIEW)));
	float nv_fw = clamp(fwidth(ndotv_geom), 0.015, 0.16);
	float ink_edge = (1.0 - smoothstep(0.11, 0.11 + nv_fw * 1.45, ndotv_geom)) * (1.0 - face_mask * 0.90) * (1.0 - v_eye_wet_mask);
	col = mix(col, vec3(0.055, 0.070, 0.085), ink_edge * 0.78);

	// Kaplanyan 几何高光抗锯齿（Specular AA，角膜湿润高光区豁免模糊）
	vec3 dndu = dFdx(n_out);
	vec3 dndv = dFdy(n_out);
	float norm_var = dot(dndu, dndu) + dot(dndv, dndv);
	float aa_rough = clamp(sqrt(rough * rough + min(0.24, norm_var * 0.50)), 0.08, 0.98);
	rough = mix(aa_rough, 0.08, v_eye_wet_mask);

	if (occlusion_tint > 0.01) {
		col = mix(col, vec3(0.34, 0.52, 0.54), occlusion_tint * 0.45);
	}

	NORMAL = n_out;
	ALBEDO = clamp_mineral_palette(col);
	ROUGHNESS = rough;
	METALLIC = metal * 0.85;
	SPECULAR = mix(mix(0.24, 0.14, face_mask), 0.55, v_eye_wet_mask);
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

	// 面部适度软包裹受光（保留鼻翼、眉弓、颧下与下颌清晰柔和的立体体积感，同时在 ATTENUATION 上屏蔽碎发黑条）
	float wrap = mix(0.18, 0.18, v_face_mask);
	float nl_wrap = clamp((ndotl + wrap) / (1.0 + wrap), 0.0, 1.0);

	if (LIGHT_IS_DIRECTIONAL) {
		if (world_l.y > 0.0) {
			float shd_raw = mix(0.68, 1.0, ATTENUATION);
			float eff_shd = mix(shd_raw, max(shd_raw, face_shadow_relief), max(v_face_mask, v_eye_wet_mask));
			float lit = nl_wrap * eff_shd;

			// 衣袍采用宋明工笔 3 档矿物色阶（0.52），面部仅轻混（0.16）以保留真实连续的五官立体明暗！
			float band_mid = smoothstep(0.24, 0.48, lit);
			float band_hi = smoothstep(0.66, 0.88, lit);
			float stepped_lit = mix(0.30, 0.66, band_mid) + 0.26 * band_hi;
			float final_lit = mix(lit, stepped_lit, mix(0.52, 0.16, v_face_mask));

			vec3 cool_shadow_tint = mix(vec3(0.06, 0.11, 0.15), vec3(0.115, 0.082, 0.082), v_face_mask);
			vec3 sss_warm = vec3(0.12, 0.048, 0.036) * v_face_mask * exp(-pow((ndotl + 0.06) * 2.9, 2.0)) * eff_shd;
			float key_mul = mix(0.72, 0.65, v_face_mask);

			DIFFUSE_LIGHT += LIGHT_COLOR * (key_mul * final_lit + sss_warm) * (1.0 - METALLIC * 0.72)
				+ cool_shadow_tint * (1.0 - final_lit) * (1.0 - METALLIC * 0.65);

			// 器物微高光 + 面部鼻梁/唇珠细腻微泽 + 湿润角膜清亮眼神光 + 乌发丝绸冷青高光带
			float spec_pow = exp2(mix(12.0, 3.0, ROUGHNESS));
			float ggx_approx = pow(ndoth, spec_pow) * (1.0 - ROUGHNESS * 0.78) * step(-0.05, ndotl);
			vec3 spec_col = mix(vec3(0.22), ALBEDO, METALLIC) * ggx_approx * (1.0 - v_face_mask * 0.68);

			if (v_eye_wet_mask > 0.02) {
				// 主光角膜高光 + 天光微眼神光点，赋予双眸清澈神采
				float eye_catch_main = smoothstep(0.965, 0.994, ndoth);
				vec3 sky_h = normalize(normalize(vec3(0.22, 0.48, 0.85)) + V);
				float eye_catch_sky = smoothstep(0.978, 0.996, max(dot(N, sky_h), 0.0));
				spec_col += (vec3(0.95, 0.94, 0.90) * eye_catch_main * 1.35 + vec3(0.55, 0.68, 0.78) * eye_catch_sky * 0.75) * v_eye_wet_mask;
			}

			if (v_hair_mask > 0.02 && hair_sheen_strength > 0.01) {
				float shift_h = clamp(1.0 - abs(ndoth - 0.22) * 3.4, 0.0, 1.0);
				float hair_ribbon = pow(shift_h, 5.0) * smoothstep(-0.05, 0.25, ndotl);
				spec_col += vec3(0.16, 0.23, 0.27) * hair_ribbon * v_hair_mask * hair_sheen_strength;
			}
			float fresnel_rim = pow(1.0 - ndotv, 4.0) * smoothstep(0.15, 0.65, final_lit);
			DIFFUSE_LIGHT += vec3(0.08, 0.12, 0.14) * fresnel_rim * (1.0 - v_face_mask * 0.72);
			SPECULAR_LIGHT += LIGHT_COLOR * 0.46 * spec_col * eff_shd;
		} else {
			// 东南地面暖色漫反射辅光（Ground Bounce）
			float bounce_w = 0.34 + 0.66 * clamp(ndotl * 0.5 + 0.5, 0.0, 1.0);
			DIFFUSE_LIGHT += LIGHT_COLOR * 0.34 * bounce_w * (1.0 - v_face_mask * 0.42);
		}
	} else {
		float falloff = ATTENUATION * ATTENUATION * (0.35 + 0.65 * max(0.0, ndotl));
		vec3 add_d = min(LIGHT_COLOR * 0.30, vec3(0.86, 0.58, 0.38)) * falloff;
		DIFFUSE_LIGHT += add_d / (vec3(1.0) + DIFFUSE_LIGHT * 0.85);
	}
}
