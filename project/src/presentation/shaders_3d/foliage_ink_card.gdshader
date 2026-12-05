shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// 子系统 4（AB-12 / TA-07）：去塑料化宋明矿物青绿植被着色器
// 1. 采样 512×512 RGB 外扩 + 保覆盖率 Mipmap 枝叶贴图（拉远绝不变稀、不断线、无黑/白毛边）；
// 2. 球面树冠发散法线（Crown Normal）在两面保持一致（绝不随背面翻转产生碎纸片阴阳脸！）；
// 3. 根暗尖亮渐变（v_height_ao）+ 株间苍翠/嫩竹/老叶矿物绿微差 + 迎光温润透射（Translucency）+ 同源云影 Gobo。

uniform sampler2D foliage_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roof_alpha : hint_range(0.15, 1.0) = 1.0;
uniform float sway_strength : hint_range(0.0, 0.25) = 0.050;
uniform float alpha_ref : hint_range(0.20, 0.60) = 0.38;
uniform bool use_gobo = false;
uniform sampler2D gobo_tex : filter_linear_mipmap, repeat_enable;
uniform float anim_time = 0.0;

varying vec3 v_world_pos;
varying vec3 v_crown_view_n;
varying vec3 v_vert_col;
varying float v_height_ao;

vec3 grade_song_mineral_green(vec3 c) {
	// 严格收敛至宋画《听雨镇母版 A》低饱和冷灰石绿/苍苔墨绿（拒绝鲜艳黄绿草坪色！）
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 song_slate_olive = vec3(luma * 0.86, luma * 1.03, luma * 0.84);
	c = mix(c, song_slate_olive, 0.44);
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (sat > 0.30) {
		c = mix(vec3(luma), c, 0.30 / sat);
	}
	if (cmax > 0.56) {
		c *= 0.56 / cmax;
	}
	return clamp(c, vec3(0.03, 0.05, 0.04), vec3(0.56));
}

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float flex = clamp(1.0 - UV.y * 0.75, 0.18, 1.0);
	float wave = sin(anim_time * 1.65 + wpos.x * 0.85 + wpos.z * 0.68) * sway_strength * flex;
	VERTEX.x += wave;
	VERTEX.z += wave * 0.45;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// 锁定树冠球面发散法线到视图空间，防止 cull_disabled 背面自动翻转破坏树冠整体体积球感！
	vec3 world_crown_n = normalize((MODEL_NORMAL_MATRIX * NORMAL));
	v_crown_view_n = normalize((VIEW_MATRIX * vec4(world_crown_n, 0.0)).xyz);
	v_vert_col = COLOR.rgb;
	v_height_ao = COLOR.a;
}

void fragment() {
	vec4 tex_c = texture(foliage_tex, UV);
	ALPHA = tex_c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_ref;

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

	// 强制使用连续球冠法线（无论正反面片均共享树冠体积受光）
	NORMAL = v_crown_view_n;

	// 根暗尖亮渐变（内膛枝叶温润烟青 0.64 -> 外冠迎光嫩梢清亮 1.12，绝不死黑！）
	float tip_grad = clamp(1.0 - UV.y, 0.0, 1.0);
	float cavity_grad = mix(0.64, 1.12, v_height_ao) * mix(0.90, 1.08, tip_grad);
	vec3 raw_col = tex_c.rgb * v_vert_col * tint_color.rgb * cavity_grad;

	float view_dist = length(VERTEX);
	float mist = smoothstep(35.5, 56.0, view_dist) * 0.28;
	vec3 graded = mix(grade_song_mineral_green(raw_col), vec3(0.66, 0.71, 0.67), mist);

	ALBEDO = graded;
	ROUGHNESS = 0.84;
	SPECULAR = 0.10;
}

void light() {
	vec3 world_l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
	float ndotl = dot(NORMAL, LIGHT);
	float canopy_exposure = smoothstep(0.20, 0.95, v_height_ao);
	if (LIGHT_IS_DIRECTIONAL) {
		if (world_l.y > 0.0) {
			float gobo = 1.0;
			if (use_gobo) {
				vec2 sun_proj = v_world_pos.xz - v_world_pos.y * vec2(-0.62, -0.58);
				float cloud_g = texture(gobo_tex, sun_proj * 0.032 + vec2(anim_time * 0.007, anim_time * 0.004)).r;
				gobo = mix(0.72, 1.08, cloud_g);
			}
			float sun_wrap = clamp((ndotl + 0.38) / 1.38, 0.0, 1.0);
			float shd_att = mix(0.52, 1.0, ATTENUATION) * gobo;
			// 树冠背阴面吃进充足冷青蓝天空散射光（对齐母版 A 烟雨温润暗部）
			vec3 cool_sky_shd = vec3(0.08, 0.13, 0.15) * (1.0 - sun_wrap * shd_att);
			// 迎光/侧逆光薄叶片汁绿温润透射（Translucency），只在外缘高处枝叶透亮！
			float back_align = clamp(-dot(VIEW, LIGHT) * 0.45 + 0.55, 0.0, 1.0);
			float edge_thin = clamp(0.62 - abs(ndotl) * 0.55, 0.0, 0.62);
			vec3 trans_glow = vec3(0.12, 0.18, 0.13) * back_align * edge_thin * canopy_exposure * shd_att;
			DIFFUSE_LIGHT += LIGHT_COLOR * (0.62 * sun_wrap * shd_att) + cool_sky_shd + trans_glow;
		} else {
			// 暖色地面二次反弹光柔化树冠下腹死黑
			float bounce_f = 0.36 + 0.64 * clamp(ndotl * 0.5 + 0.5, 0.0, 1.0);
			DIFFUSE_LIGHT += LIGHT_COLOR * 0.42 * bounce_f;
		}
	} else {
		float falloff = ATTENUATION * ATTENUATION * (0.38 + 0.62 * max(0.0, ndotl));
		vec3 add_d = min(LIGHT_COLOR * 0.26, vec3(0.76, 0.52, 0.34)) * falloff;
		DIFFUSE_LIGHT += add_d / (vec3(1.0) + DIFFUSE_LIGHT * 0.85);
	}
}
