shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roof_alpha : hint_range(0.15, 1.0) = 1.0;
uniform float moss_height = 0.78;
uniform float moss_strength : hint_range(0.0, 1.0) = 0.55;
uniform bool use_albedo_tex = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;

varying vec3 v_world_pos;
varying vec3 v_local_pos;
varying vec3 v_vert_col;
varying float v_mat_tag;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 clamp_mineral(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (cmax > 0.84) {
		c *= 0.84 / cmax;
	}
	if (sat > 0.74) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.74 / sat);
	}
	return clamp(c, vec3(0.0), vec3(0.84));
}

void vertex() {
	v_local_pos = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_vert_col = COLOR.rgb;
	v_mat_tag = COLOR.a;
}

void fragment() {
	if (roof_alpha < 0.99) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (roof_alpha < bayer) {
			discard;
		}
	}

	// Material ID tags encoded via vertex COLOR.a:
	// >=0.96: Emissive lantern silk / jade rune / fire ember
	// 0.85: Dark clay Song-Ming roof tiles (黛瓦筒瓦叠瓦)
	// 0.78: Layered golden reed thatch (层叠茅草棚顶)
	// 0.72: Weathered Jiangnan whitewash plaster wall (斑驳粉墙雨痕)
	// 0.65: Aged cedar/walnut timber grain (老杉木梁柱木纹)
	// 0.58: Carved lattice Xuan-paper window with warm indoor glow (步步锦暖光支摘窗)
	// 0.52: Carved double-leaf Geshan wooden door with brass knockers (雕花双扇格扇门+铜铺首)
	// 0.45: Cut ashlar bluestone plinth / bridge masonry (错缝青石台基砌石)
	// 0.35: Patinated antique bronze / gilt brass (古铜包浆与错金器物)
	// 0.25: Smooth chiseled stone / glazed celadon ceramic (细錾青石望柱踏步与青瓷釉面)
	float is_glow = step(0.96, v_mat_tag);
	float is_roof_tile = step(0.83, v_mat_tag) * (1.0 - step(0.87, v_mat_tag));
	float is_thatch = step(0.76, v_mat_tag) * (1.0 - step(0.80, v_mat_tag));
	float is_plaster = step(0.70, v_mat_tag) * (1.0 - step(0.74, v_mat_tag));
	float is_timber = step(0.63, v_mat_tag) * (1.0 - step(0.67, v_mat_tag));
	float is_window = step(0.56, v_mat_tag) * (1.0 - step(0.60, v_mat_tag));
	float is_door = step(0.50, v_mat_tag) * (1.0 - step(0.54, v_mat_tag));
	float is_masonry = step(0.43, v_mat_tag) * (1.0 - step(0.47, v_mat_tag));
	float is_bronze = step(0.33, v_mat_tag) * (1.0 - step(0.37, v_mat_tag));
	float is_sculpt = step(0.23, v_mat_tag) * (1.0 - step(0.27, v_mat_tag));
	float is_fupi_cliff = step(0.12, v_mat_tag) * (1.0 - step(0.18, v_mat_tag));

	float n1 = value_noise(v_world_pos.xz * 2.6 + vec2(v_world_pos.y * 2.1));
	float n2 = value_noise(v_world_pos.xz * 9.4 - vec2(v_world_pos.y * 6.3));
	float grain = 0.90 + 0.16 * (n1 * 0.62 + n2 * 0.38);

	vec3 col = v_vert_col * tint_color.rgb * grain;
	float rough_out = 0.84;
	float spec_out = 0.10;
	vec3 emit_out = v_vert_col * is_glow * 0.34;
	vec3 norm_perturb = vec3(0.0);

	if (use_albedo_tex) {
		vec4 tc = texture(albedo_tex, UV);
		col = tc.rgb * tint_color.rgb;
		rough_out = 0.62;
	} else if (is_roof_tile > 0.5) {
		// 宋明青黛筒瓦沟垄 + 13 层叠瓦横缝 + 每片瓦微色差 + 雨水湿润光泽 + 真实法线扰动
		float tile_u = UV.x * 22.0;
		float tile_v = UV.y * 13.0;
		float rib = cos(tile_u * 6.2831853);
		float rib_slope = -sin(tile_u * 6.2831853);
		float course_f = fract(tile_v + step(0.0, rib) * 0.12);
		float lip_shadow = smoothstep(0.0, 0.18, course_f);
		float tile_id = hash21( vec2(floor(tile_u), floor(tile_v)) );
		vec3 slate_hi = vec3(0.23, 0.30, 0.35);
		vec3 slate_lo = vec3(0.11, 0.15, 0.19);
		col = mix(slate_lo, slate_hi, (0.5 + 0.5 * rib) * 0.68 + lip_shadow * 0.22 + tile_id * 0.16);
		// 瓦沟青苔微渍
		float valley_moss = (1.0 - (0.5 + 0.5 * rib)) * smoothstep(0.55, 0.85, n1) * 0.35;
		col = mix(col, vec3(0.16, 0.26, 0.21), valley_moss);
		norm_perturb = vec3(rib_slope * 0.26, (1.0 - lip_shadow) * 0.18, 0.0);
		rough_out = 0.42;
		spec_out = 0.32;
	} else if (is_thatch > 0.5) {
		// 细密芦苇茅草纤维束 + 四道压茅竹篾层阶 + 檐口烟熏深褐渐变
		float reed = value_noise(vec2(UV.x * 95.0, UV.y * 6.5));
		float reed_fine = 0.5 + 0.5 * sin(UV.x * 240.0 + reed * 5.0);
		float tier_f = fract(UV.y * 4.0);
		float tier_lip = smoothstep(0.0, 0.14, tier_f);
		vec3 straw_lit = vec3(0.58, 0.50, 0.34);
		vec3 straw_shd = vec3(0.35, 0.29, 0.19);
		col = mix(straw_shd, straw_lit, reed * 0.48 + reed_fine * 0.32 + tier_lip * 0.24);
		col *= mix(1.02, 0.74, smoothstep(0.75, 1.0, UV.y));
		norm_perturb = vec3((reed_fine - 0.5) * 0.22, (1.0 - tier_lip) * 0.20, 0.0);
		rough_out = 0.92;
	} else if (is_plaster > 0.5) {
		// 江南宣纸粉墙：檐下雨水垂痕 + 石灰斑驳暗影 + 底部青砖勒脚线（温润米灰，绝不惨白过曝）
		float drip = value_noise(vec2(UV.x * 18.0, UV.y * 2.2));
		float eave_stain = (1.0 - smoothstep(0.0, 0.32, UV.y)) * drip * 0.24;
		float mottle = value_noise(UV * 7.5) * 0.14;
		col = v_vert_col * (0.90 - eave_stain - mottle + n2 * 0.05);
		// 底部 16% 青石墙裙勒脚
		if (UV.y > 0.84) {
			vec2 brick_uv = vec2(UV.x * 9.0 + floor((UV.y - 0.84) * 24.0) * 0.5, (UV.y - 0.84) * 24.0);
			float b_joint = smoothstep(0.04, 0.12, min(fract(brick_uv.x), fract(brick_uv.y)));
			col = mix(vec3(0.18, 0.21, 0.22), vec3(0.32, 0.36, 0.37), b_joint);
		}
		rough_out = 0.90;
	} else if (is_timber > 0.5) {
		// 老杉木纵向年轮木纹
		float wgrain = value_noise(vec2(UV.x * 28.0, UV.y * 3.5));
		float rings = 0.5 + 0.5 * sin(UV.x * 65.0 + wgrain * 6.0);
		col = v_vert_col * mix(0.80, 1.14, wgrain * 0.6 + rings * 0.4);
		rough_out = 0.68;
		spec_out = 0.18;
	} else if (is_window > 0.5) {
		// 步步锦雕花木窗棂 + 温润透光宣纸窗芯（雨夜室内的柔和烛火暖意）
		vec2 u = UV;
		float outer_frame = step(0.07, u.x) * step(u.x, 0.93) * step(0.07, u.y) * step(u.y, 0.93);
		float mullion_v = smoothstep(0.016, 0.024, abs(fract(u.x * 4.0) - 0.5));
		float mullion_h = smoothstep(0.018, 0.026, abs(fract(u.y * 5.0) - 0.5));
		float inner_ring = 1.0;
		if (abs(u.x - 0.5) < 0.24 && abs(u.y - 0.5) < 0.26) {
			float d_box = max(abs(u.x - 0.5) / 0.24, abs(u.y - 0.5) / 0.26);
			inner_ring = smoothstep(0.06, 0.11, abs(d_box - 0.85));
		}
		float paper_mask = outer_frame * mullion_v * mullion_h * inner_ring;
		vec3 wood_c = vec3(0.22, 0.14, 0.10) * (0.9 + 0.2 * n2);
		float glow_grad = (0.65 + 0.35 * sin(u.y * 3.14159)) * (0.85 + 0.15 * n1);
		vec3 paper_c = mix(vec3(0.68, 0.58, 0.42), vec3(0.84, 0.68, 0.44), glow_grad);
		col = mix(wood_c, paper_c, paper_mask);
		emit_out = vec3(0.76, 0.52, 0.26) * paper_mask * glow_grad * 0.28;
		rough_out = mix(0.65, 0.85, paper_mask);
	} else if (is_door > 0.5) {
		// 双扇雕花格扇门：中缝 + 上格心花棂 + 中绦环雕板 + 下裙板 + 双黄铜铺首门环
		vec2 u = UV;
		float center_seam = smoothstep(0.008, 0.016, abs(u.x - 0.5));
		float leaf_u = fract(u.x * 2.0);
		float stile = step(0.10, leaf_u) * step(leaf_u, 0.90) * step(0.04, u.y) * step(u.y, 0.96);
		vec3 dark_wood = vec3(0.19, 0.12, 0.08) * (0.9 + 0.18 * n2);
		vec3 panel_wood = vec3(0.31, 0.20, 0.13) * (0.88 + 0.22 * value_noise(vec2(u.x * 40.0, u.y * 4.0)));
		col = mix(dark_wood, panel_wood, stile) * mix(0.55, 1.0, center_seam);
		// 上半部格心花格 (u.y < 0.46)
		if (stile > 0.5 && u.y < 0.46) {
			float gx = smoothstep(0.05, 0.08, abs(fract(leaf_u * 3.0) - 0.5));
			float gy = smoothstep(0.04, 0.07, abs(fract(u.y * 9.0) - 0.5));
			col = mix(dark_wood * 0.88, vec3(0.46, 0.38, 0.28), gx * gy);
		}
		// 中腰绦环板线框 (0.48..0.60)
		if (abs(u.y - 0.54) < 0.06 && stile > 0.5) {
			col = dark_wood * 1.12;
		}
		// 左右双铜铺首门环
		float d_knocker = min(length((u - vec2(0.42, 0.54)) * vec2(1.0, 1.6)), length((u - vec2(0.58, 0.54)) * vec2(1.0, 1.6)));
		if (d_knocker < 0.042) {
			float ring_k = smoothstep(0.012, 0.020, abs(d_knocker - 0.026));
			col = mix(vec3(0.76, 0.62, 0.30), vec3(0.48, 0.38, 0.18), ring_k);
			spec_out = 0.55;
			rough_out = 0.32;
		}
	} else if (is_masonry > 0.5) {
		// 错缝青石台基/石桥侧壁砖缝
		float row = floor(v_world_pos.y * 3.4);
		float col_u = (v_world_pos.x + v_world_pos.z) * 1.45 + mod(row, 2.0) * 0.5;
		float fx = fract(col_u);
		float fy = fract(v_world_pos.y * 3.4);
		float mortar = smoothstep(0.03, 0.09, min(min(fx, 1.0 - fx), min(fy, 1.0 - fy)));
		float blk_id = hash21(vec2(floor(col_u), row));
		vec3 blk_c = v_vert_col * (0.86 + 0.26 * blk_id) * grain;
		col = mix(vec3(0.14, 0.18, 0.19), blk_c, mortar);
		rough_out = 0.78;
	} else if (is_bronze > 0.5) {
		// 商周汉宋古铜丹鼎与错金弦纹：温润紫铜泥金包浆 + 局部孔雀石绿锈微纹 + 金属柔光
		float fret = 0.5 + 0.5 * sin(UV.x * 36.0) * cos(UV.y * 28.0);
		float patina_f = smoothstep(0.58, 0.86, n1) * 0.28;
		col = v_vert_col * (0.92 + 0.16 * fret) * (0.94 + 0.12 * n2);
		col = mix(col, vec3(0.22, 0.38, 0.33), patina_f);
		rough_out = 0.34;
		spec_out = 0.48;
	} else if (is_sculpt > 0.5) {
		// 细錾青石望柱踏步 / 鸱吻瓦当 / 青瓷酒坛：细腻锤纹或温润瓷釉，绝不叠黑砖网格！
		float chisel = 0.94 + 0.12 * value_noise(v_world_pos.xz * 14.0 + vec2(v_world_pos.y * 11.0));
		col = v_vert_col * tint_color.rgb * chisel;
		rough_out = 0.56;
		spec_out = 0.22;
	} else if (is_fupi_cliff > 0.5) {
		// 宋明青绿山水【大斧劈皴】岩壁肌理：斜向劈裂石纹 + 层积岩横缝 + 石青石绿矿物微晕 + 凹凸法线
		float slash_coord = (v_world_pos.x + v_world_pos.z * 0.72) * 3.8 - v_world_pos.y * 2.1;
		float fupi_str = value_noise(vec2(slash_coord, v_world_pos.y * 1.4));
		float fupi_fine = 0.5 + 0.5 * sin(slash_coord * 5.2 + fupi_str * 3.4);
		float strata = smoothstep(0.06, 0.22, fract(v_world_pos.y * 1.65 + n1 * 0.28));
		vec3 rock_deep = v_vert_col * 0.74;
		vec3 rock_mineral = mix(v_vert_col * 1.16, vec3(0.24, 0.44, 0.42), 0.28 * smoothstep(0.45, 0.85, n1));
		col = mix(rock_deep, rock_mineral, clamp(fupi_str * 0.52 + fupi_fine * 0.26 + strata * 0.24, 0.0, 1.0));
		norm_perturb = vec3((fupi_fine - 0.5) * 0.24, (strata - 0.5) * 0.16, (fupi_str - 0.5) * 0.20);
		rough_out = 0.72;
		spec_out = 0.18;
	}

	// 接地环境光遮蔽（Contact AO）与墙根湿润青苔裙边
	float h = max(0.0, v_world_pos.y);
	float skip_ao = max(is_glow, max(is_window, max(is_bronze, float(use_albedo_tex))));
	float contact_ao = mix(mix(0.54, 1.0, smoothstep(0.0, 0.58, h)), 1.0, skip_ao);
	float moss_mask = (1.0 - smoothstep(0.04, moss_height + n1 * 0.36, h)) * moss_strength * (1.0 - skip_ao) * (1.0 - is_roof_tile) * (1.0 - is_thatch);
	vec3 moss_col = vec3(0.16, 0.27, 0.21);

	col *= contact_ao;
	col = mix(col, moss_col, moss_mask * 0.56);

	if (length(norm_perturb) > 0.001) {
		NORMAL = normalize(NORMAL + norm_perturb);
	}

	ALBEDO = clamp_mineral(col);
	ROUGHNESS = rough_out;
	SPECULAR = spec_out;
	EMISSION = clamp_mineral(emit_out);
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float cel = smoothstep(-0.10, 0.18, ndotl);
		vec3 shade_col = vec3(0.58, 0.67, 0.73);
		vec3 lit = mix(shade_col * 0.50, vec3(0.93), cel);
		DIFFUSE_LIGHT += (LIGHT_COLOR * 0.33) * lit * ATTENUATION;
	} else {
		float falloff = ATTENUATION * ATTENUATION * (0.35 + 0.65 * max(0.0, ndotl));
		DIFFUSE_LIGHT += min((LIGHT_COLOR * 0.20), vec3(0.78, 0.56, 0.42)) * falloff;
	}
}
