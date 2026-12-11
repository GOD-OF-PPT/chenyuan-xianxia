shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// 子系统 3（AB-12 / TA-07）：预烘焙多通道建筑器物着色器 + 视图余切标架（Cotangent TBN）+ fwidth() 抗锯齿 + 局部腔体接触 AO
// 彻底消灭：
// 1. 视图空间（View Space）NORMAL 直接裸加 UV 偏移导致的镜头旋转法线错乱与檐口死白；
// 2. 片元裸写单层 sin()/step() 导致的纵向塑料瓦条纹与门窗锯齿闪烁；
// 3. 仅依赖全局 world_y 导致的二层屋檐下、高台踏步、石桥与丹炉底座悬空发飘。

uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roof_alpha : hint_range(0.15, 1.0) = 1.0;
uniform float moss_height = 0.52;
uniform float moss_strength : hint_range(0.0, 1.0) = 0.42;
uniform bool use_albedo_tex = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;

uniform bool use_baked_atlas = false;
uniform sampler2D roof_tile_alb_ao : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D roof_tile_nrm_mk : filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_alb_ao : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_nrm_mk : filter_linear_mipmap, repeat_enable;
uniform sampler2D timber_alb_h : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D thatch_alb_h : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D window_alb_emit : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D door_alb_rel : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D bronze_alb_rel : source_color, filter_linear_mipmap, repeat_enable;

uniform bool use_gobo = false;
uniform sampler2D gobo_tex : filter_linear_mipmap, repeat_enable;
uniform float anim_time = 0.0;
uniform bool painted_light_active = false;

varying vec3 v_world_pos;
varying vec3 v_view_pos;
varying vec3 v_vert_col;
varying float v_mat_tag;
varying float v_local_ao;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

// 严格屏幕导数盒式滤波（消除硬边 step 锯齿）
float aa_box_edge(float x, float edge, float min_w) {
	float w = max(fwidth(x), min_w);
	return smoothstep(edge - w, edge + w, x);
}

// 视图空间余切标架（Cotangent TBN）：将切线空间法线 map_n 精确映射至视图空间 NORMAL！
vec3 perturb_view_normal_cotangent(vec3 N, vec3 V_pos, vec2 uv, vec3 map_n) {
	vec3 dp1 = dFdx(V_pos);
	vec3 dp2 = dFdy(V_pos);
	vec2 duv1 = dFdx(uv);
	vec2 duv2 = dFdy(uv);
	vec3 dp2perp = cross(dp2, N);
	vec3 dp1perp = cross(N, dp1);
	vec3 T = dp2perp * duv1.x + dp1perp * duv2.x;
	vec3 B = dp2perp * duv1.y + dp1perp * duv2.y;
	float max_len2 = max(dot(T, T), dot(B, B));
	if (max_len2 < 1e-8) {
		return N;
	}
	float invmax = inversesqrt(max_len2);
	mat3 TBN = mat3(T * invmax, B * invmax, N);
	return normalize(TBN * map_n);
}

vec3 clamp_mineral(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (cmax > 0.88) {
		c *= 0.88 / cmax;
	}
	if (sat > 0.78) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.78 / sat);
	}
	return clamp(c, vec3(0.02), vec3(0.88));
}

vec3 grade_hdr_emission(vec3 e) {
	float cmax = max(e.r, max(e.g, e.b));
	float cmin = min(e.r, min(e.g, e.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (sat > 0.80) {
		float gray = dot(e, vec3(0.299, 0.587, 0.114));
		e = mix(vec3(gray), e, 0.80 / sat);
	}
	return clamp(e, vec3(0.0), vec3(2.25));
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_view_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_vert_col = COLOR.rgb;
	v_mat_tag = COLOR.a;
	// UV2.x 承载构件级烘焙局部腔体/檐下/台基接触 AO（默认未写入时 >= 0.99 保持无损，若为 0 则视作 1.0 兼容旧网格）
	v_local_ao = (UV2.y > 0.5) ? clamp(UV2.x, 0.22, 1.0) : 1.0;
}

void fragment() {
	if (roof_alpha <= 0.001) {
		discard;
	}
	if (roof_alpha < 0.99) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (roof_alpha <= bayer) {
			discard;
		}
	}

	float is_glow = step(0.96, v_mat_tag) * (1.0 - float(use_albedo_tex));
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
	float is_contact_skirt = (1.0 - step(0.09, v_mat_tag)) * (1.0 - float(use_albedo_tex));

	float n1 = value_noise(v_world_pos.xz * 1.8 + vec2(v_world_pos.y * 1.5));
	float n2 = value_noise(v_world_pos.xz * 7.2 - vec2(v_world_pos.y * 4.8));
	float grain = 0.92 + 0.14 * (n1 * 0.62 + n2 * 0.38);

	vec3 col = v_vert_col * tint_color.rgb * grain;
	float rough_out = 0.82;
	float spec_out = 0.12;
	float metallic_out = 0.0;
	vec3 emit_out = v_vert_col * is_glow * 1.30;
	vec3 tangent_n = vec3(0.0, 0.0, 1.0);
	vec2 active_uv = UV;
	float tex_cavity_ao = 1.0;

	if (is_contact_skirt > 0.5) {
		discard;
	} else if (use_albedo_tex) {
		vec4 tc = texture(albedo_tex, UV);
		col = tc.rgb * tint_color.rgb;
		rough_out = 0.54;
		spec_out = 0.18;
	} else if (is_roof_tile > 0.5 && use_baked_atlas) {
		// 1024² 预烘焙宋明仰合瓦多通道贴图 + fwidth 滤波鱼鳞横向叠瓦瓦口唇影（清晰呈现一排排叠瓦体积！）
		active_uv = UV * vec2(1.18, 0.92);
		vec4 t_alb = texture(roof_tile_alb_ao, active_uv);
		vec4 t_nrm = texture(roof_tile_nrm_mk, active_uv);
		float col_phase = fract(active_uv.x * 16.0);
		float scallop = sin(col_phase * PI) * 0.18;
		float course_v = active_uv.y * 11.0 - scallop;
		float course_f = fract(course_v);
		float course_fw = max(fwidth(course_v), 0.04);
		float lip_dark = 1.0 - smoothstep(0.0, 0.18 + course_fw, course_f) * (1.0 - smoothstep(0.84 - course_fw, 1.0, course_f));
		float lip_bright = smoothstep(0.16, 0.30 + course_fw, course_f) * (1.0 - smoothstep(0.42, 0.68, course_f));
		col = t_alb.rgb * mix(vec3(0.94, 0.98, 1.04), vec3(1.12, 1.08, 1.00), n1);
		col *= mix(1.0, 0.86, lip_dark * 0.24);
		col += vec3(0.012, 0.014, 0.016) * lip_bright;
		tex_cavity_ao = mix(0.48, 1.06, t_alb.a);
		vec2 t_xy = (t_nrm.rg * 2.0 - 1.0) * 1.05 + vec2(0.0, (lip_bright - lip_dark) * 0.12);
		tangent_n = normalize(vec3(t_xy, 1.0));
		rough_out = clamp(t_nrm.a, 0.36, 0.86);
		spec_out = 0.26;
	} else if (is_thatch > 0.5 && use_baked_atlas) {
		// 512² 预烘焙层叠芦苇茅草束 + 压茅竹篾横杆 + 檐口烟熏渐变
		active_uv = vec2(UV.x * 2.2, UV.y * 1.0);
		vec4 th = texture(thatch_alb_h, active_uv);
		float h_dx = dFdx(th.a);
		float h_dy = dFdy(th.a);
		col = th.rgb * (0.94 + 0.14 * n1);
		tex_cavity_ao = mix(0.72, 1.02, th.a);
		tangent_n = normalize(vec3(-h_dx * 3.2, -h_dy * 3.2, 1.0));
		rough_out = 0.90;
		spec_out = 0.08;
	} else if (is_plaster > 0.5 && use_baked_atlas) {
		// 1024² 预烘焙宣纸暖白粉墙（顶部檐下水渍垂痕 + 石灰镘刀肌理 + 底部倒角青石勒脚墙裙）
		active_uv = vec2(UV.x * 1.35, clamp(UV.y, 0.01, 0.99));
		vec4 pl_alb = texture(plaster_alb_ao, active_uv);
		vec4 pl_nrm = texture(plaster_nrm_mk, active_uv);
		col = pl_alb.rgb * v_vert_col * tint_color.rgb * (0.98 + 0.08 * n1);
		tex_cavity_ao = mix(0.74, 1.02, pl_alb.a);
		tangent_n = normalize(vec3((pl_nrm.rg * 2.0 - 1.0) * 0.68, 1.0));
		rough_out = pl_nrm.a;
		spec_out = 0.10;
	} else if (is_timber > 0.5 && use_baked_atlas) {
		// 512² 预烘焙老杉木/楠木年轮木纹
		active_uv = UV * vec2(1.5, 1.2);
		vec4 wd = texture(timber_alb_h, active_uv);
		col = mix(wd.rgb, v_vert_col * 1.18, 0.45) * (0.94 + 0.12 * n2);
		tex_cavity_ao = mix(0.80, 1.0, wd.a);
		tangent_n = normalize(vec3(-dFdx(wd.a) * 2.2, -dFdy(wd.a) * 2.2, 1.0));
		rough_out = 0.68;
		spec_out = 0.16;
	} else if (is_window > 0.5 && use_baked_atlas) {
		// 512² 矢量精绘宋明步步锦海棠花窗 + 温润透光宣纸烛火内芯
		active_uv = clamp(UV, vec2(0.01), vec2(0.99));
		vec4 wn = texture(window_alb_emit, active_uv);
		col = wn.rgb;
		emit_out = vec3(0.76, 0.52, 0.26) * wn.a * 0.34;
		rough_out = mix(0.58, 0.86, step(0.2, wn.a));
		spec_out = 0.14;
	} else if (is_door > 0.5 && use_baked_atlas) {
		// 512² 矢量精绘双扇雕花格扇门 + 双兽面黄铜铺首衔环
		active_uv = clamp(UV, vec2(0.01), vec2(0.99));
		vec4 dr = texture(door_alb_rel, active_uv);
		col = dr.rgb;
		tex_cavity_ao = mix(0.68, 1.04, dr.a);
		tangent_n = normalize(vec3(-dFdx(dr.a) * 3.5, -dFdy(dr.a) * 3.5, 1.0));
		float is_knocker = smoothstep(0.90, 0.98, dr.a);
		metallic_out = is_knocker * 0.52;
		rough_out = mix(0.64, 0.34, is_knocker);
		spec_out = mix(0.18, 0.48, is_knocker);
	} else if (is_masonry > 0.5) {
		// fwidth() 抗锯齿错缝青石台基/石桥侧壁砌石
		float row_v = v_world_pos.y * 3.2;
		float row = floor(row_v);
		float col_u = (v_world_pos.x + v_world_pos.z) * 1.35 + mod(row, 2.0) * 0.5;
		float fx = fract(col_u);
		float fy = fract(row_v);
		float joint_d = min(min(fx, 1.0 - fx), min(fy, 1.0 - fy));
		float mortar = aa_box_edge(joint_d, 0.055, 0.022);
		float blk_id = hash21(vec2(floor(col_u), row));
		vec3 blk_c = v_vert_col * (0.88 + 0.24 * blk_id) * grain;
		col = mix(vec3(0.16, 0.19, 0.20), blk_c, mortar);
		tex_cavity_ao = mix(0.68, 1.0, mortar);
		rough_out = 0.74;
		spec_out = 0.16;
	} else if (is_bronze > 0.5 && use_baked_atlas) {
		// 512² 温润赤褐紫铜/古陶丹鼎云雷纹包浆（哑光温润，杜绝刺眼黄铜塑料高光！）
		active_uv = UV * vec2(1.8, 1.4);
		vec4 bz = texture(bronze_alb_rel, active_uv);
		col = mix(v_vert_col, bz.rgb * vec3(1.06, 0.88, 0.78), 0.38) * (0.94 + 0.12 * n2);
		tex_cavity_ao = mix(0.76, 1.04, bz.a);
		tangent_n = normalize(vec3(-dFdx(bz.a) * 2.2, -dFdy(bz.a) * 2.2, 1.0));
		metallic_out = 0.24;
		rough_out = mix(0.62, 0.44, bz.a);
		spec_out = 0.34;
	} else if (is_sculpt > 0.5) {
		// 细錾青石踏步 / 望柱 / 鸱吻瓦当 / 古篆碑体 / 朱砂刻石
		float chisel = 0.94 + 0.12 * value_noise(v_world_pos.xz * 12.0 + vec2(v_world_pos.y * 9.0));
		col = v_vert_col * tint_color.rgb * chisel;
		rough_out = 0.58;
		spec_out = 0.22;
	} else if (is_fupi_cliff > 0.5) {
		// 宋明大斧劈皴山岩（全部经 fwidth 滤波，并经世界→视图空间正确转换法线！）
		float slash_coord = (v_world_pos.x + v_world_pos.z * 0.72) * 3.4 - v_world_pos.y * 1.9;
		float fupi_str = value_noise(vec2(slash_coord, v_world_pos.y * 1.3));
		float slash_fw = fwidth(slash_coord * 4.5);
		float fupi_fine = 0.5 + 0.5 * sin(slash_coord * 4.5 + fupi_str * 3.0) * (1.0 - smoothstep(0.25, 0.85, slash_fw));
		float strata_f = fract(v_world_pos.y * 1.55 + n1 * 0.25);
		float strata = aa_box_edge(strata_f, 0.11, 0.035);
		vec3 rock_deep = v_vert_col * 0.74;
		vec3 rock_mineral = mix(v_vert_col * 1.18, vec3(0.28, 0.44, 0.40), 0.26 * smoothstep(0.45, 0.85, n1));
		col = mix(rock_deep, rock_mineral, clamp(fupi_str * 0.52 + fupi_fine * 0.24 + strata * 0.24, 0.0, 1.0));
		vec3 rock_wn = normalize(vec3((fupi_fine - 0.5) * 0.22, (strata - 0.5) * 0.18, (fupi_str - 0.5) * 0.22));
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(rock_wn, 0.0)).xyz * 0.45);
		rough_out = 0.74;
		spec_out = 0.18;
	}

	// ==================== 局部腔体接触 AO（UV2.x）+ 墙根接地苔痕 ====================
	float skip_ao = max(is_glow, max(is_window, float(use_albedo_tex)));
	float ground_h = max(0.0, v_world_pos.y);
	float world_base_ao = mix(0.68, 1.0, smoothstep(0.0, 0.36, ground_h));
	// 组合：构件局部烘焙 AO（檐下、踏步内角、二层梁底、高台器物底）× 贴图腔体 AO × 地表根部微遮蔽
	float combined_ao = mix(v_local_ao * tex_cavity_ao * world_base_ao, 1.0, skip_ao);
	col *= combined_ao;

	float moss_mask = (1.0 - smoothstep(0.03, moss_height + n1 * 0.28, ground_h)) * moss_strength * (1.0 - skip_ao) * (1.0 - is_roof_tile) * (1.0 - is_thatch) * (1.0 - is_bronze);
	col = mix(col, vec3(0.21, 0.30, 0.22), moss_mask * 0.46);

	// 正确通过余切标架（Cotangent TBN）将切线空间法线转换至视图空间！
	if (length(tangent_n.xy) > 0.002) {
		NORMAL = perturb_view_normal_cotangent(normalize(NORMAL), v_view_pos, active_uv, tangent_n);
	}

	// 几何高光抗锯齿（Kaplanyan Specular AA）：细棱/瓦垄曲率剧烈处自动抬升粗糙度，根除镜头移动白点闪烁！
	vec3 dndu = dFdx(NORMAL);
	vec3 dndv = dFdy(NORMAL);
	float norm_var = dot(dndu, dndu) + dot(dndv, dndv);
	rough_out = clamp(sqrt(rough_out * rough_out + min(0.32, norm_var * 0.68)), 0.08, 0.98);

	float view_dist = length(VERTEX);
	float arch_mist = smoothstep(36.0, 58.0, view_dist) * 0.26 * (1.0 - is_glow);
	col = mix(col, vec3(0.68, 0.72, 0.68), arch_mist);

	ALBEDO = clamp(clamp_mineral(col), vec3(0.03), vec3(0.82));
	METALLIC = metallic_out;
	ROUGHNESS = rough_out;
	SPECULAR = spec_out;
	EMISSION = grade_hdr_emission(emit_out);
}

void light() {
	vec3 world_l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
	float ndotl = dot(NORMAL, LIGHT);
	float ao_shield = mix(0.35, 1.0, v_local_ao);
	if (painted_light_active) {
		if (LIGHT_IS_DIRECTIONAL && world_l.y > 0.0) {
			float b_mid = smoothstep(-0.22, 0.05, ndotl);
			float b_lit = smoothstep(0.28, 0.55, ndotl);
			float toon = mix(mix(0.76, 1.02, b_mid), 1.16, b_lit);
			vec3 warm_mineral = mix(vec3(0.42, 0.46, 0.44), vec3(1.0), 0.72);
			DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, warm_mineral * toon * mix(0.74, 1.04, v_local_ao));
		} else if (!LIGHT_IS_DIRECTIONAL) {
			float falloff_p = ATTENUATION * (0.30 + 0.70 * max(0.0, ndotl));
			DIFFUSE_LIGHT += LIGHT_COLOR * 0.08 * falloff_p;
		}
	} else if (LIGHT_IS_DIRECTIONAL) {
		if (world_l.y > 0.0) {
			float gobo = 1.0;
			if (use_gobo) {
				vec2 sun_proj = v_world_pos.xz - v_world_pos.y * vec2(-0.62, -0.58);
				float cloud_g = texture(gobo_tex, sun_proj * 0.032 + vec2(anim_time * 0.007, anim_time * 0.004)).r;
				float leaf_g = texture(gobo_tex, sun_proj * 0.135 + vec2(-anim_time * 0.009, anim_time * 0.006)).g;
				gobo = mix(0.60, 1.10, cloud_g) * mix(0.76, 1.06, leaf_g);
			}
			float diff_wrap = clamp((ndotl + 0.10) / 1.10, 0.0, 1.0);
			float shd_f = ATTENUATION * gobo * ao_shield;
			float sun_vis = diff_wrap * shd_f;
			vec3 cool_sky_shd = vec3(0.04, 0.09, 0.14) * (1.0 - clamp(shd_f * step(0.0, ndotl), 0.0, 1.0)) * ao_shield;
			vec3 half_v = normalize(LIGHT + VIEW);
			float spec_exp = mix(12.0, 68.0, 1.0 - ROUGHNESS);
			float spec = min(0.85, pow(max(0.0, dot(NORMAL, half_v)), spec_exp) * (1.0 - ROUGHNESS) * SPECULAR_AMOUNT * 0.58);
			DIFFUSE_LIGHT += LIGHT_COLOR * (0.60 * sun_vis) + cool_sky_shd;
			SPECULAR_LIGHT += LIGHT_COLOR * spec * sun_vis;
		} else {
			float bounce_w = 0.36 + 0.64 * clamp(ndotl * 0.55 + 0.45, 0.0, 1.0);
			DIFFUSE_LIGHT += LIGHT_COLOR * 0.44 * bounce_w * mix(0.55, 1.0, v_local_ao);
		}
	} else {
		float falloff = ATTENUATION * ATTENUATION * (0.35 + 0.65 * max(0.0, ndotl));
		vec3 add_d = min(LIGHT_COLOR * 0.30, vec3(0.86, 0.56, 0.36)) * falloff * ao_shield;
		DIFFUSE_LIGHT += add_d / (vec3(1.0) + DIFFUSE_LIGHT * 0.85);
		vec3 half_p = normalize(LIGHT + VIEW);
		float p_spec = min(0.70, pow(max(0.0, dot(NORMAL, half_p)), 28.0) * (1.0 - ROUGHNESS) * SPECULAR_AMOUNT * 0.52);
		SPECULAR_LIGHT += min(LIGHT_COLOR * 0.30 * p_spec, vec3(0.48, 0.28, 0.10)) * falloff * ao_shield;
	}
}
