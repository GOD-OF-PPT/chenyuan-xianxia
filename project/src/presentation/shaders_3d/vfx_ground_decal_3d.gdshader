shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

// TA-11 ① / AB-16 ①: 三维地面贴花统一宋明水墨矿物着色器（深度测试开启、不写深度、render_priority = -2）
// 渲染于 GroundDecalRoot3D（layers = 1, y = ground_h + 0.035m），天然被 3D 角色双脚/衣袍与场景遮挡体遮挡，
// 绝不覆涂角色躯干且不污染双视口剪影遮罩（layers 4/8）。
// decal_mode:
//   0 = 圆形八卦危招预警（可打断琥珀金八方位刻 / 不可打断暗朱砂四镇角 + 充盈进度环）
//   1 = 扇形凶兽危招预警（双层墨线朱砂外框 + 进度填充 + 中央爪痕贴图）
//   2 = 纹理法阵（施法八卦阵盘 / 青囊八瓣玉莲 / 五行残印 / 火莲焦坑）
//   3 = 右键青玉灵泉三重同心水波

uniform int decal_mode = 0;
uniform sampler2D decal_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform bool use_tex = false;
uniform vec4 primary_col : source_color = vec4(0.74, 0.28, 0.21, 0.90);
uniform vec4 accent_col : source_color = vec4(0.86, 0.68, 0.34, 0.85);
uniform vec4 ink_col : source_color = vec4(0.14, 0.08, 0.07, 0.88);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float cone_half_rad : hint_range(0.05, 3.14159) = 0.83;
uniform float interruptible : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.92;
uniform float time_sec = 0.0;

float aa_step(float edge, float x) {
	float fw = max(fwidth(x) * 1.15, 0.004);
	return smoothstep(edge - fw, edge + fw, x);
}

float aa_band(float center, float half_w, float x) {
	float fw = max(fwidth(x) * 1.15, 0.004);
	return 1.0 - smoothstep(half_w - fw, half_w + fw, abs(x - center));
}

vec3 clamp_song_ming_decal(vec3 c, float max_val) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (sat > 0.66) {
		float luma = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(luma), c, 0.66 / sat);
	}
	if (cmax > max_val) {
		c *= max_val / cmax;
	}
	return max(c, vec3(0.0));
}

void fragment() {
	vec2 p = UV * 2.0 - vec2(1.0);
	float r = length(p);
	vec3 out_col = primary_col.rgb;
	float out_a = 0.0;

	if (decal_mode == 0) {
		// 圆形八卦危招预警：朱砂底盘 + 由内向外充盈进度 + 八卦贴图 + 墨金双环 + 无障碍双编码刻度
		if (r > 1.04) {
			discard;
		}
		float in_disk = 1.0 - aa_step(0.95, r);
		vec3 col_acc = primary_col.rgb * 0.85;
		float a_acc = in_disk * 0.14;

		if (progress > 0.015) {
			float fill_r = 0.93 * progress;
			float in_fill = 1.0 - aa_step(fill_r, r);
			float fill_rim = aa_band(fill_r, 0.014, r) * in_disk;
			col_acc = mix(col_acc, primary_col.rgb, in_fill * 0.65);
			a_acc = max(a_acc, in_fill * 0.26);
			col_acc = mix(col_acc, accent_col.rgb, fill_rim * 0.88);
			a_acc = max(a_acc, fill_rim * 0.72);
		}

		if (use_tex) {
			vec4 bt = texture(decal_tex, clamp(UV, vec2(0.005), vec2(0.995)));
			float bt_a = bt.a * 0.82 * (1.0 - aa_step(0.99, r));
			vec3 bt_rgb = bt.rgb * vec3(0.92, 0.86, 0.80);
			col_acc = mix(col_acc, bt_rgb, clamp(bt_a * 1.15, 0.0, 1.0));
			a_acc = max(a_acc, bt_a);
		}

		float ink_outer = aa_band(0.945, 0.018, r);
		float red_outer = aa_band(0.945, 0.010, r);
		float inner_ring = aa_band(0.865, 0.008, r);
		col_acc = mix(col_acc, ink_col.rgb, ink_outer * 0.82);
		a_acc = max(a_acc, ink_outer * 0.78);
		col_acc = mix(col_acc, primary_col.rgb, red_outer * 0.92);
		a_acc = max(a_acc, red_outer * 0.88);
		col_acc = mix(col_acc, primary_col.rgb * 0.95, inner_ring * 0.70);
		a_acc = max(a_acc, inner_ring * 0.60);

		// 无障碍双编码：可打断 8 道琥珀金断法刻，不可打断 4 道暗朱砂镇角
		float ang = atan(p.y, p.x);
		float tick_n = (interruptible > 0.5) ? 8.0 : 4.0;
		float sector = fract((ang / 6.2831853 + 1.0) * tick_n);
		float tick_ang_d = min(sector, 1.0 - sector) * 6.2831853 / tick_n;
		float tick_w = (interruptible > 0.5) ? 0.022 : 0.042;
		float tick_mask = (1.0 - aa_step(tick_w, tick_ang_d)) * aa_step(0.92, r) * (1.0 - aa_step(1.01, r));
		vec3 tick_col = (interruptible > 0.5) ? accent_col.rgb : primary_col.rgb * 0.85;
		col_acc = mix(col_acc, tick_col, tick_mask);
		a_acc = max(a_acc, tick_mask * 0.88);

		out_col = col_acc;
		out_a = a_acc * opacity;
	} else if (decal_mode == 1) {
		// 扇形危招预警：局部 +Z (p.y > 0) 为正前方向，半角 cone_half_rad
		float ang = abs(atan(p.x, p.y));
		if (r > 1.03 || ang > cone_half_rad + 0.08) {
			discard;
		}
		float in_r = 1.0 - aa_step(0.97, r);
		float in_ang = 1.0 - aa_step(cone_half_rad, ang);
		float in_sector = in_r * in_ang;

		// 到扇形两条侧边的垂直距离与弧边距离
		float side_dist = r * sin(max(cone_half_rad - ang, 0.0));
		float edge_d = min(0.97 - r, side_dist);
		float rim_ink = in_sector * (1.0 - aa_step(0.032, edge_d));
		float rim_red = in_sector * (1.0 - aa_step(0.017, edge_d));
		float rim_inner = in_sector * aa_band(0.068, 0.008, 0.97 - r);

		vec3 col_acc = primary_col.rgb * 0.86;
		float a_acc = in_sector * 0.18;

		if (progress > 0.015) {
			float fill_r = 0.95 * progress;
			float in_fill = in_sector * (1.0 - aa_step(fill_r, r));
			float fill_arc = in_sector * aa_band(fill_r, 0.015, r);
			col_acc = mix(col_acc, primary_col.rgb, in_fill * 0.55);
			a_acc = max(a_acc, in_fill * 0.34);
			col_acc = mix(col_acc, accent_col.rgb, fill_arc * 0.90);
			a_acc = max(a_acc, fill_arc * 0.78);
		}

		// 扇面中央叠加三道凶兽爪痕贴图
		if (use_tex && in_sector > 0.01) {
			vec2 claw_uv = vec2(p.x * 1.15 + 0.5, (p.y - 0.54) * 1.35 + 0.5);
			if (claw_uv.x >= 0.0 && claw_uv.x <= 1.0 && claw_uv.y >= 0.0 && claw_uv.y <= 1.0) {
				vec4 ct = texture(decal_tex, claw_uv);
				float ca = ct.a * 0.80 * in_sector;
				col_acc = mix(col_acc, ct.rgb * vec3(0.92, 0.82, 0.76), clamp(ca * 1.1, 0.0, 1.0));
				a_acc = max(a_acc, ca);
			}
		}

		col_acc = mix(col_acc, ink_col.rgb, rim_ink * 0.86);
		a_acc = max(a_acc, rim_ink * 0.84);
		col_acc = mix(col_acc, primary_col.rgb * 1.05, rim_red * 0.95);
		a_acc = max(a_acc, rim_red * 0.92);
		col_acc = mix(col_acc, primary_col.rgb, rim_inner * 0.72);
		a_acc = max(a_acc, rim_inner * 0.65);

		out_col = col_acc;
		out_a = a_acc * opacity;
	} else if (decal_mode == 2) {
		// 纹理地面阵盘（施法八卦 / 青囊莲华 / 五行残印 / 火莲焦坑）
		if (r > 1.0) {
			discard;
		}
		float radial_feather = 1.0 - smoothstep(0.86, 0.99, r);
		if (use_tex) {
			vec4 tx = texture(decal_tex, clamp(UV, vec2(0.005), vec2(0.995)));
			out_col = tx.rgb * primary_col.rgb;
			out_a = tx.a * primary_col.a * opacity * radial_feather;
		} else {
			float ring = aa_band(0.82, 0.04, r);
			out_col = mix(ink_col.rgb, primary_col.rgb, ring);
			out_a = (ring * 0.82 + (1.0 - aa_step(0.82, r)) * 0.18) * opacity * radial_feather;
		}
	} else if (decal_mode == 3) {
		// decal_mode == 3: 右键青玉灵泉三重同心水波
		if (r > 1.02) {
			discard;
		}
		float t = clamp(progress, 0.0, 1.0);
		float ease_main = 1.0 - pow(1.0 - t, 1.85);
		vec3 col_acc = primary_col.rgb;
		float a_acc = 0.0;

		if (use_tex) {
			float tex_scale = mix(0.22, 0.96, ease_main);
			vec2 ruv = (p / max(tex_scale, 0.08)) * 0.5 + vec2(0.5);
			if (ruv.x >= 0.0 && ruv.x <= 1.0 && ruv.y >= 0.0 && ruv.y <= 1.0) {
				vec4 rt = texture(decal_tex, ruv);
				float rta = rt.a * 0.76 * pow(1.0 - t, 1.05);
				col_acc = mix(col_acc, rt.rgb, clamp(rta, 0.0, 1.0));
				a_acc = max(a_acc, rta);
			}
		}

		// 中心玉泉水心初绽
		float core_flash = clamp(1.0 - t * 3.0, 0.0, 1.0);
		float core_m = (1.0 - aa_step(mix(0.32, 0.10, 1.0 - core_flash), r)) * core_flash;
		col_acc = mix(col_acc, accent_col.rgb, core_m * 0.9);
		a_acc = max(a_acc, core_m * 0.72);

		// 墨绿波谷衬底
		float basin_m = (1.0 - aa_step(mix(0.22, 0.92, ease_main), r)) * pow(1.0 - t, 1.25);
		col_acc = mix(col_acc, ink_col.rgb * 1.45, basin_m * 0.35);
		a_acc = max(a_acc, basin_m * 0.26);

		// 三重错落同心水波（深墨波谷 + 石绿波峰 + 白玉高光脊）
		for (int ri = 0; ri < 3; ri++) {
			float delay_f = float(ri) * 0.14;
			float raw_r = clamp((t - delay_f) / max(0.25, 1.0 - delay_f), 0.0, 1.0);
			if (raw_r > 0.005) {
				float ease_r = 1.0 - pow(1.0 - raw_r, 1.75);
				float rad_rp = mix(0.12, 0.95 - float(ri) * 0.12, ease_r);
				float fade_r = pow(1.0 - raw_r, 0.85) * (0.96 - float(ri) * 0.16);
				float ink_b = aa_band(rad_rp + 0.030, 0.036, r) * fade_r;
				float jade_b = aa_band(rad_rp, 0.025, r) * fade_r;
				float hi_b = aa_band(max(0.04, rad_rp - 0.016), 0.014, r) * fade_r * smoothstep(-0.2, 0.6, -p.y);
				col_acc = mix(col_acc, ink_col.rgb, ink_b * 0.75);
				a_acc = max(a_acc, ink_b * 0.68);
				col_acc = mix(col_acc, primary_col.rgb, jade_b * 0.95);
				a_acc = max(a_acc, jade_b * 0.90);
				col_acc = mix(col_acc, accent_col.rgb, hi_b * 0.95);
				a_acc = max(a_acc, hi_b * 0.86);
			}
		}

		out_col = col_acc;
		out_a = a_acc * opacity;
	} else {
		// decal_mode == 4: 角色 3D 贴地脚环（主控青玉罗盘环 / 锁定敌方朱砂环 / 悬停鎏金环，严守靴底零压小腿！）
		if (r > 1.02) {
			discard;
		}
		float ink_ring = aa_band(0.86, 0.052, r);
		float main_ring = aa_band(0.86, 0.028, r);
		float inner_ring = aa_band(0.71, 0.014, r);
		float soft_fill = (1.0 - aa_step(0.84, r)) * 0.11;
		vec3 col_acc = primary_col.rgb * 0.82;
		float a_acc = soft_fill;
		col_acc = mix(col_acc, ink_col.rgb, ink_ring * 0.76);
		a_acc = max(a_acc, ink_ring * 0.68);
		col_acc = mix(col_acc, primary_col.rgb, main_ring * 0.96);
		a_acc = max(a_acc, main_ring * 0.90);
		col_acc = mix(col_acc, accent_col.rgb, inner_ring * 0.82);
		a_acc = max(a_acc, inner_ring * 0.52);

		// interruptible > 0.5 绘制四方位罗盘针尖刻度（主控角色/锁定目标专属）
		if (interruptible > 0.5) {
			float ang4 = atan(p.y, p.x);
			float sec4 = fract((ang4 / 6.2831853 + 1.0) * 4.0);
			float td4 = min(sec4, 1.0 - sec4) * 6.2831853 / 4.0;
			float nib4 = (1.0 - aa_step(0.055, td4)) * aa_step(0.83, r) * (1.0 - aa_step(0.99, r));
			col_acc = mix(col_acc, accent_col.rgb, nib4 * 0.95);
			a_acc = max(a_acc, nib4 * 0.90);
		}
		out_col = col_acc;
		out_a = a_acc * opacity;
	}

	if (out_a <= 0.008) {
		discard;
	}
	ALBEDO = clamp_song_ming_decal(out_col, 1.02);
	ALPHA = clamp(out_a, 0.0, 0.92);
}
