shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// 子系统 2（AB-12 / TA-07）：多尺度非整数旋转预烘焙青石板与草苔夯土地表着色器
// 1. 宏观层（18m–36m，黄金角非整数旋转）：大块干湿斑块、冷暖矿物漂移、树荫青苔聚落
// 2. 中观层（2.8m–5.2m，顺街微曲率预烘焙 1024² 多通道图集）：错缝大条青石板、逐砖色相/明度差、局部积水洼、路缘压边条石
// 3. 微观层（0.08m–0.4m）：预烘焙錾纹、灰缝腔体 AO（A 通道）、世界→视图空间 TBN 正确法线转换、fwidth() 抗锯齿与几何高光抗锯齿（Specular AA）

uniform vec4 stone_light : source_color = vec4(0.50, 0.52, 0.50, 1.0);
uniform vec4 stone_dark : source_color = vec4(0.31, 0.34, 0.35, 1.0);
uniform vec4 moss_col : source_color = vec4(0.30, 0.38, 0.26, 1.0);
uniform float tile_scale = 0.136;
uniform float wetness : hint_range(0.0, 1.0) = 0.72;
uniform float anim_time = 0.0;
uniform float gobo_strength : hint_range(0.0, 1.0) = 1.0;

uniform sampler2D slab_albedo_ao_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D slab_norm_mask_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_weather_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D gobo_tex : filter_linear_mipmap, repeat_enable;

varying vec3 v_wpos;
varying vec3 v_wnorm;
varying vec3 v_vcol;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

// 严格基于 fwidth() 屏幕导数的盒式滤波平滑过渡（小于 1 像素时自动收敛至均值，彻底消灭硬边锯齿与闪烁）
float aa_smooth_threshold(float val, float edge, float feather_min) {
	float fw = max(fwidth(val), feather_min);
	return smoothstep(edge - fw, edge + fw, val);
}

// 周期性信号抗锯齿余弦（高频缩小至亚像素时自动衰减振幅至 0，消灭摩尔纹）
float aa_periodic_bar(float u, float duty) {
	float fw = fwidth(u);
	float atten = 1.0 - smoothstep(0.18, 0.55, fw);
	float d = abs(fract(u) - 0.5);
	float edge = smoothstep(duty - max(fw, 0.015), duty + max(fw, 0.015), d);
	return mix(1.0 - duty * 2.0, edge, atten);
}

vec3 clamp_mineral(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (cmax > 0.88) {
		c *= 0.88 / cmax;
	}
	if (sat > 0.76) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.76 / sat);
	}
	return clamp(c, vec3(0.02), vec3(0.88));
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_vcol = COLOR.rgb;
}

void fragment() {
	float road_w = clamp(v_vcol.r, 0.0, 1.0);
	float moss_bias = clamp(v_vcol.g, 0.0, 1.0);
	float loam_w = clamp(v_vcol.b, 0.0, 1.0);

	// ==================== 1. 三层以上非整数倍旋转空间尺度采样 ====================
	// 尺度 A（宏观层 22m–38m，旋转 23.7° 与 -51.3°）：打破全图平铺感
	const mat2 rot_macro1 = mat2(vec2(0.91566, 0.40195), vec2(-0.40195, 0.91566));
	const mat2 rot_macro2 = mat2(vec2(0.62524, -0.78043), vec2(0.78043, 0.62524));
	vec4 macro_a = texture(macro_weather_tex, (rot_macro1 * v_wpos.xz) * 0.031);
	vec4 macro_b = texture(macro_weather_tex, (rot_macro2 * v_wpos.xz) * 0.068 + vec2(0.37, 0.61));

	float macro_wet_basin = mix(macro_a.r, macro_b.r, 0.45);
	float macro_temp = mix(macro_a.g, macro_b.g, 0.42);
	float macro_moss = mix(macro_a.b, macro_b.b, 0.48);

	// 尺度 B（中观层 3.8m–5.2m，顺街微曲率旋转 8.2° 采样 1024² 预烘焙错缝大条青石板 + 37.9° 次级矿物水渍）
	const mat2 rot_meso = mat2(vec2(0.98978, 0.14263), vec2(-0.14263, 0.98978));
	const mat2 rot_patina = mat2(vec2(0.78908, 0.61429), vec2(-0.61429, 0.78908));
	vec2 curve_warp = vec2(sin(v_wpos.z * 0.085) * 0.32, cos(v_wpos.x * 0.072) * 0.26);
	vec2 slab_uv = (rot_meso * (v_wpos.xz + curve_warp)) * tile_scale;

	vec4 slab_alb_ao = texture(slab_albedo_ao_tex, slab_uv);
	vec4 slab_nrm_mk = texture(slab_norm_mask_tex, slab_uv);
	vec4 meso_patina = texture(macro_weather_tex, (rot_patina * v_wpos.xz) * 0.157);

	// 尺度 C（微观层 0.12m–0.45m，旋转 -29.3° 细砂錾纹与碎石颗粒）
	const mat2 rot_micro = mat2(vec2(0.87207, -0.48938), vec2(0.48938, 0.87207));
	vec4 micro_tex = texture(macro_weather_tex, (rot_micro * v_wpos.xz) * 1.68);

	float cavity_ao = slab_alb_ao.a;
	float mortar_mask = slab_nrm_mk.b;
	float slab_micro_rough = slab_nrm_mk.a;

	// ==================== 2. 青石板色调微差、细窄灰缝与雨后天青镜面水洼 ====================
	// 严格对齐 Master A 温润天青灰大石板明度（人物深衣站在湿润浅青石板上清晰跳出！）
	vec3 stone_tint = mix(stone_dark.rgb * 1.56, stone_light.rgb * 1.52, 0.32 + 0.68 * macro_temp);
	float fine_mortar = smoothstep(0.38, 0.88, mortar_mask);
	float soft_cavity = mix(0.80, 1.04, cavity_ao);
	vec3 slab_raw = mix(vec3(0.24, 0.27, 0.28), slab_alb_ao.rgb * 1.18, 1.0 - fine_mortar * 0.58);
	vec3 slab_col = slab_raw * stone_tint * (0.92 + 0.18 * meso_patina.g) * soft_cavity;

	// 树荫与街边砖缝自然生出湿润青苔毛边
	float joint_moss = fine_mortar * smoothstep(0.38, 0.76, macro_moss + (1.0 - road_w) * 0.42);
	slab_col = mix(slab_col, moss_col.rgb * 0.92, joint_moss * 0.52);

	// 街心局部雨后积水洼（映出天青水光，拒绝死黑或满街油光）
	float center_road = smoothstep(0.55, 0.92, road_w);
	float puddle_raw = macro_wet_basin * 0.62 + meso_patina.r * 0.38 + center_road * 0.14;
	float puddle = smoothstep(0.50, 0.74, puddle_raw) * wetness * road_w * (1.0 - loam_w);

	// 雨滴涟漪（经 fwidth 距离衰减滤波，远处平滑消失绝不闪烁）
	vec2 rcell = floor(v_wpos.xz * 1.25);
	vec2 rf = fract(v_wpos.xz * 1.25) - 0.5;
	float r_fw = length(fwidth(v_wpos.xz * 1.25));
	float r_atten = 1.0 - smoothstep(0.06, 0.22, r_fw);
	float phase = fract(anim_time * 0.78 + hash21(rcell));
	float r_dist = abs(length(rf) - phase * 0.38);
	float ring = (1.0 - smoothstep(0.0, max(0.028, r_fw * 1.5), r_dist)) * (1.0 - phase) * puddle * r_atten;

	// ==================== 3. 药庐温润米灰夯砂庭院土 & 江南岸坡芳草苔地 ====================
	vec3 loam_dry = vec3(0.64, 0.60, 0.48);
	vec3 loam_damp = vec3(0.50, 0.47, 0.37);
	vec3 loam_col = mix(loam_damp, loam_dry, 0.38 + 0.48 * macro_temp + 0.14 * micro_tex.a);
	float yard_tuft = smoothstep(0.56, 0.84, macro_moss * 0.65 + meso_patina.b * 0.35);
	loam_col = mix(loam_col, moss_col.rgb * 1.02, yard_tuft * 0.38);

	// 岸坡与街外芳草苔痕（深苔 + 嫩草 + 散落碎青石）
	vec3 turf_deep = moss_col.rgb * 0.72;
	vec3 turf_mid = moss_col.rgb * 1.08;
	vec3 turf_warm = vec3(0.41, 0.47, 0.31);
	vec3 meadow_col = mix(turf_deep, turf_mid, macro_moss * 0.55 + meso_patina.a * 0.45);
	meadow_col = mix(meadow_col, turf_warm, smoothstep(0.45, 0.82, macro_temp * 0.6 + micro_tex.g * 0.4) * 0.44);
	float pebble = smoothstep(0.80, 0.90, micro_tex.a);
	meadow_col = mix(meadow_col, stone_dark.rgb * 1.18, pebble * 0.34);

	float yard_mask = smoothstep(0.25, 0.72, loam_w);
	vec3 non_road_col = mix(meadow_col, loam_col, yard_mask);

	// ==================== 4. fwidth() 滤波路缘压边长条石（仅街巷外沿，不侵入药庐夯土院内） ====================
	float eff_road = road_w * (1.0 - yard_mask);
	float edge_band = eff_road + (meso_patina.r - 0.5) * 0.10;
	float road_mask = aa_smooth_threshold(edge_band, 0.42, 0.045);
	float curb_in = aa_smooth_threshold(edge_band, 0.35, 0.035);
	float curb_out = 1.0 - aa_smooth_threshold(edge_band, 0.50, 0.035);
	float curb_band = curb_in * curb_out * (1.0 - yard_mask);
	float curb_joint = aa_periodic_bar((v_wpos.x * 0.72 + v_wpos.z * 0.55), 0.042);
	vec3 curb_col = mix(stone_dark.rgb * 0.72, stone_light.rgb * 1.16, curb_joint) * (0.94 + 0.12 * micro_tex.r);

	vec3 col = mix(non_road_col, slab_col, road_mask);
	col = mix(col, curb_col, curb_band * 0.82);
	col *= 1.0 - 0.16 * exp(-pow((edge_band - 0.35) * 10.0, 2.0)) * (1.0 - yard_mask);
	col = mix(col, moss_col.rgb * 0.88, moss_bias * 0.18 * (1.0 - road_mask) * (1.0 - yard_mask));

	// 积水洼映出清透天青与暖白墙微影（对齐 Master A 脚底水光！）
	vec3 sky_refl = mix(vec3(0.62, 0.68, 0.69), vec3(0.68, 0.66, 0.59), macro_temp * 0.40);
	col = mix(col, sky_refl, puddle * 0.38 + ring * 0.24);

	// ==================== 5. 世界→视图空间正确 TBN 法线转换与几何高光抗锯齿（Specular AA） ====================
	// rot_meso 对应的世界空间切线 T_w 与副切线 B_w
	vec3 world_n = normalize(v_wnorm);
	vec3 t_raw = vec3(0.98978, 0.0, -0.14263);
	vec3 world_t = normalize(t_raw - world_n * dot(world_n, t_raw));
	vec3 world_b = normalize(cross(world_n, world_t));

	vec2 tn_xy = (slab_nrm_mk.rg * 2.0 - 1.0) * road_mask;
	// 夯土与草地叠加柔和微起伏，积水洼水面自动抚平法线
	vec2 turf_xy = (micro_tex.rg - 0.5) * 0.35 * (1.0 - road_mask);
	tn_xy = mix(tn_xy + turf_xy, vec2(0.0), puddle * 0.88);
	vec3 tn = normalize(vec3(tn_xy * 0.85, 1.0));
	vec3 perturbed_world_n = normalize(world_t * tn.x + world_b * tn.y + world_n * tn.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(perturbed_world_n, 0.0)).xyz);

	float base_rough = mix(mix(0.90, 0.86, loam_w), slab_micro_rough, road_mask);
	base_rough = mix(base_rough, 0.11, puddle);

	// Kaplanyan / Toksvig 屏幕法线方差几何高光抗锯齿（消除镜头移动时的砖棱白点闪烁）
	vec3 dndu = dFdx(NORMAL);
	vec3 dndv = dFdy(NORMAL);
	float norm_variance = dot(dndu, dndu) + dot(dndv, dndv);
	float aa_rough = clamp(sqrt(base_rough * base_rough + min(0.28, norm_variance * 0.65)), 0.08, 0.98);

	// 同源空气透视：前中景 <= 35.5m 保持 100% 锐利零雾，仅远景与深谷叠入青岚谷雾
	float view_dist = length(VERTEX);
	float depth_mist = smoothstep(35.5, 56.0, view_dist) * 0.28 + smoothstep(-0.45, -3.2, v_wpos.y) * 0.34;
	col = mix(col, vec3(0.68, 0.72, 0.68), clamp(depth_mist, 0.0, 0.42) * gobo_strength);

	ALBEDO = clamp_mineral(col);
	ROUGHNESS = aa_rough;
	SPECULAR = mix(0.12, 0.58, puddle);
}

void light() {
	vec3 world_l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
	float ndotl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		if (world_l.y > 0.0) {
			vec2 sun_proj = v_wpos.xz - v_wpos.y * vec2(-0.62, -0.58);
			float cloud_g = texture(gobo_tex, sun_proj * 0.032 + vec2(anim_time * 0.007, anim_time * 0.004)).r;
			float leaf_g = texture(gobo_tex, sun_proj * 0.135 + vec2(-anim_time * 0.009, anim_time * 0.006)).g;
			float dapple = mix(0.56, 1.12, cloud_g) * mix(0.72, 1.08, leaf_g);
			float gobo = mix(1.0, dapple, gobo_strength);
			float shd_factor = clamp(ATTENUATION * gobo, 0.0, 1.15);
			float sun_vis = clamp(ndotl, 0.0, 1.0) * shd_factor;
			vec3 cool_sky_shd = vec3(0.04, 0.09, 0.14) * (1.0 - clamp(shd_factor, 0.0, 1.0));
			vec3 half_v = normalize(LIGHT + VIEW);
			float spec_exp = mix(12.0, 72.0, 1.0 - ROUGHNESS);
			float spec = min(0.85, pow(max(0.0, dot(NORMAL, half_v)), spec_exp) * (1.0 - ROUGHNESS) * SPECULAR_AMOUNT * 0.62);
			DIFFUSE_LIGHT += LIGHT_COLOR * (0.62 * sun_vis) + cool_sky_shd;
			SPECULAR_LIGHT += LIGHT_COLOR * spec * sun_vis;
		} else {
			float bounce_w = 0.35 + 0.65 * clamp(ndotl * 0.5 + 0.5, 0.0, 1.0);
			DIFFUSE_LIGHT += LIGHT_COLOR * 0.40 * bounce_w;
		}
	} else {
		float falloff = pow(ATTENUATION, 1.08) * (0.35 + 0.65 * max(0.0, ndotl));
		vec3 norm_l = LIGHT_COLOR * 0.32;
		vec3 add_d = min(norm_l * 1.12, vec3(0.92, 0.62, 0.42)) * falloff;
		DIFFUSE_LIGHT += add_d / (vec3(1.0) + DIFFUSE_LIGHT * 0.45);
		if (LIGHT_COLOR.r > LIGHT_COLOR.b * 1.25) {
			vec3 half_p = normalize(LIGHT + VIEW);
			float p_spec = min(0.65, pow(max(0.0, dot(NORMAL, half_p)), 28.0) * (1.0 - ROUGHNESS) * 0.55);
			SPECULAR_LIGHT += min(norm_l * p_spec, vec3(0.42, 0.22, 0.08)) * falloff;
		}
	}
}
