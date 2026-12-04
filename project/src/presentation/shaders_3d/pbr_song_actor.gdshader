shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// 子系统 5（AB-12 / TA-07）：电影级宋明器理、离线预烘焙多通道织理/法线贴图与异质受光角色着色器
// 1. 支持离线预烘焙 1024x1024 四分区服饰/压线回云织边/斜纹束带/乌革多通道图集（Albedo+AO + TangentNormal+Roughness）与 512x512 骨相肤色/工笔晶丝双眸贴图；
// 2. 切线法线严格通过屏幕空间余切标架（Cotangent TBN）转换至视图空间，严禁视图空间裸加 UV 偏移；
// 3. 全程施加 fwidth(UV) 盒式滤波与 Kaplanyan 几何高光抗锯齿（Specular AA），彻底消灭摩尔纹与白点闪烁；
// 4. 严格对齐左上 45° 暖色主天光 + 背阴冷青蓝天空补光 + 暖色地面反弹光（Ground Bounce）。

uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 albedo_base : source_color = vec4(0.30, 0.39, 0.38, 1.0);
uniform vec4 albedo_crevice : source_color = vec4(0.14, 0.19, 0.20, 1.0);
uniform vec4 albedo_wear : source_color = vec4(0.38, 0.48, 0.47, 1.0);

uniform float roughness_base : hint_range(0.04, 1.0) = 0.80;
uniform float roughness_wear : hint_range(0.04, 1.0) = 0.62;
uniform float metallic_base : hint_range(0.0, 1.0) = 0.0;
uniform float specular_base : hint_range(0.0, 1.0) = 0.22;

uniform float sss_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 sss_tint : source_color = vec4(0.86, 0.56, 0.48, 1.0);
uniform float cloth_sheen : hint_range(0.0, 1.0) = 0.0;
uniform float aniso_hair : hint_range(0.0, 1.0) = 0.0;
uniform float rain_damp_strength : hint_range(0.0, 1.0) = 0.18;
uniform float emissive_boost : hint_range(0.0, 2.0) = 0.0;
uniform int micro_grain_type = 0;

uniform bool use_garment_tex = false;
uniform sampler2D garment_albedo_ao_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D garment_norm_rough_tex : filter_linear_mipmap, repeat_enable;
uniform float tex_normal_strength : hint_range(0.0, 1.5) = 0.46;

uniform bool use_face_iris_tex = false;
uniform bool is_eye_iris_surface = false;
uniform sampler2D face_iris_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D face_norm_rough_tex : filter_linear_mipmap, repeat_disable;

uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform float occlusion_tint : hint_range(0.0, 1.0) = 0.0;

varying float v_ao;
varying float v_wear;
varying float v_rain;
varying vec3 v_world_pos;

float aa_wave(float phase, float freq) {
	float fw = fwidth(phase * freq);
	float atten = 1.0 - smoothstep(0.22, 0.85, fw);
	return sin(phase * freq) * atten;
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
	float aa_atten = (1.0 - smoothstep(0.018, 0.080, uv_fw)) * strength;
	vec3 tsn = normalize(vec3(ts_xy * aa_atten, 1.0));
	return normalize(T * (tsn.x * invmax) + B * (tsn.y * invmax) + n_view * tsn.z);
}

vec3 clamp_mineral(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (cmax > 0.90) {
		c *= 0.90 / cmax;
	}
	if (sat > 0.74) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.74 / sat);
	}
	return clamp(c, vec3(0.02), vec3(0.90));
}

void vertex() {
	v_ao = clamp(COLOR.r, 0.0, 1.0);
	v_wear = clamp(COLOR.g, 0.0, 1.0);
	v_rain = clamp(COLOR.b, 0.0, 1.0);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (alpha_mul <= 0.001) {
		discard;
	}
	if (alpha_mul < 0.99) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (alpha_mul <= bayer) {
			discard;
		}
	}

	float local_ao = v_ao;
	vec3 tex_tint = vec3(1.0);
	float tex_rough_delta = 0.0;
	vec3 n_out = normalize(NORMAL);

	if (use_garment_tex) {
		vec4 g_alb = texture(garment_albedo_ao_tex, UV);
		vec4 g_nrm = texture(garment_norm_rough_tex, UV);
		local_ao = clamp(v_ao * mix(1.0, g_alb.a, 0.75), 0.06, 1.0);
		tex_tint = clamp(g_alb.rgb / 0.80, vec3(0.74), vec3(1.22));
		tex_rough_delta = (g_nrm.b - 0.5) * 0.30;
		if (tex_normal_strength > 0.01) {
			n_out = apply_cotangent_normal(n_out, VERTEX, UV, g_nrm.rg * 2.0 - 1.0, tex_normal_strength);
		}
	}

	// 1. 三维射线烘焙接触 AO + 针脚腔体 AO + 凸棱微磨亮
	float crevice_factor = 1.0 - smoothstep(0.16, 0.88, local_ao);
	vec3 col = mix(albedo_base.rgb, albedo_crevice.rgb, crevice_factor * 0.68);
	col = mix(col, albedo_wear.rgb, v_wear * 0.36);
	col *= tex_tint;

	float rough = mix(roughness_base, roughness_wear, v_wear * 0.72);
	rough = clamp(rough + crevice_factor * 0.12 + tex_rough_delta, 0.06, 0.98);

	// 2. 五官骨相肤色微晕、切线空间微毛孔/剑眉/唇纹法线与 2x 工笔晶丝双眸采样
	if (use_face_iris_tex) {
		vec4 fi_s = texture(face_iris_tex, UV);
		vec4 fn_s = texture(face_norm_rough_tex, UV);
		if (is_eye_iris_surface) {
			col = mix(fi_s.rgb, fi_s.rgb * 0.76, crevice_factor * 0.35);
			rough = 0.08;
		} else {
			vec3 skin_mod = clamp(fi_s.rgb / 0.80, vec3(0.42), vec3(1.16));
			col *= skin_mod;
			rough = clamp(rough + (fn_s.b - 0.5) * 0.28, 0.24, 0.92);
			if (tex_normal_strength > 0.01) {
				n_out = apply_cotangent_normal(n_out, VERTEX, UV, fn_s.rg * 2.0 - 1.0, tex_normal_strength);
			}
		}
	} else if (!use_garment_tex) {
		if (micro_grain_type == 1) {
			float weave = aa_wave(v_world_pos.x + v_world_pos.z, 180.0) * aa_wave(v_world_pos.y, 190.0);
			col *= (0.985 + 0.015 * weave);
		} else if (micro_grain_type == 2) {
			float grain = aa_wave(v_world_pos.x + v_world_pos.z * 0.7, 130.0);
			rough = clamp(rough + grain * 0.03, 0.22, 0.86);
		} else if (micro_grain_type == 3) {
			float wood = aa_wave(v_world_pos.y + v_world_pos.x * 0.5, 52.0);
			col *= (0.96 + 0.04 * wood);
			rough = clamp(rough - wood * 0.03, 0.22, 0.72);
		} else if (micro_grain_type == 4) {
			float forge = aa_wave(v_world_pos.z + v_world_pos.y, 95.0);
			rough = clamp(rough + forge * 0.02, 0.12, 0.65);
		}
	}

	// 3. 江南烟雨下摆潮气与靴沿微湿
	if (rain_damp_strength > 0.01 && v_rain > 0.01) {
		float damp = v_rain * rain_damp_strength;
		col = mix(col, col * vec3(0.78, 0.81, 0.83), damp);
		rough = mix(rough, max(0.32, rough * 0.76), damp * 0.55);
	}

	if (aniso_hair > 0.01) {
		col = mix(col, albedo_wear.rgb, v_wear * 0.28);
	}

	col *= tint_color.rgb;
	if (occlusion_tint > 0.01) {
		col = mix(col, vec3(0.34, 0.52, 0.54), occlusion_tint * 0.45);
	}

	NORMAL = n_out;

	// 4. 几何高光抗锯齿（Specular AA）
	vec3 dndu = dFdx(n_out);
	vec3 dndv = dFdy(n_out);
	float norm_var = dot(dndu, dndu) + dot(dndv, dndv);
	rough = clamp(sqrt(rough * rough + min(0.30, norm_var * 0.65)), 0.08, 0.98);

	ALBEDO = clamp_mineral(col);
	ROUGHNESS = rough;
	METALLIC = metallic_base;
	SPECULAR = specular_base;

	vec3 flash_col = vec3(0.85, 0.79, 0.65) * hit_flash * 0.70;
	vec3 self_glow = albedo_wear.rgb * emissive_boost;
	EMISSION = clamp(flash_col + self_glow, vec3(0.0), vec3(1.45));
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
	float vdoth = max(dot(V, H), 0.0);

	float shadow_ao = mix(0.30, 1.0, smoothstep(0.10, 0.86, v_ao));
	float spec_ao = smoothstep(0.34, 0.86, v_ao);

	float wrap = 0.16 + sss_strength * 0.34;
	float diff_wrapped = clamp((ndotl + wrap) / (1.0 + wrap), 0.0, 1.0);
	vec3 sss_band = sss_tint.rgb * sss_strength * exp(-pow((ndotl + 0.05) * 3.0, 2.0)) * 0.34;

	float a = max(0.06, ROUGHNESS * ROUGHNESS);
	float a2 = a * a;
	float denom = (ndoth * ndoth * (a2 - 1.0) + 1.0);
	float D = a2 / max(0.0001, PI * denom * denom);
	vec3 F0 = mix(vec3(0.08 * SPECULAR_AMOUNT), ALBEDO, METALLIC);
	vec3 F = F0 + (vec3(1.0) - F0) * pow(1.0 - vdoth, 5.0);
	float k = (ROUGHNESS + 1.0) * (ROUGHNESS + 1.0) * 0.125;
	float G1_l = max(ndotl, 0.0) / (max(ndotl, 0.0) * (1.0 - k) + k + 0.0001);
	float G1_v = ndotv / (ndotv * (1.0 - k) + k + 0.0001);
	vec3 spec_brdf = min((D * F * G1_l * G1_v) / max(0.02, 4.0 * ndotv), vec3(0.82)) * step(0.0, ndotl) * spec_ao;

	float fresnel_rim = pow(1.0 - ndotv, 3.6);
	vec3 sheen_contrib = ALBEDO * cloth_sheen * fresnel_rim * max(0.18, diff_wrapped) * 0.38 * shadow_ao;
	if (aniso_hair > 0.01) {
		float hair_band = pow(clamp(1.0 - abs(ndoth - 0.18) * 3.2, 0.0, 1.0), 6.0) * step(0.0, ndotl);
		spec_brdf += vec3(0.13, 0.18, 0.21) * hair_band * aniso_hair * spec_ao;
	}

	if (LIGHT_IS_DIRECTIONAL) {
		if (world_l.y > 0.0) {
			float shd_att = mix(0.38, 1.0, ATTENUATION);
			float sun_vis = diff_wrapped * shd_att * shadow_ao;
			vec3 cool_sky_shd = vec3(0.05, 0.10, 0.14) * (1.0 - sun_vis) * shadow_ao * (1.0 - METALLIC * 0.70);
			DIFFUSE_LIGHT += LIGHT_COLOR * (0.65 * sun_vis + sss_band * shd_att) * (1.0 - METALLIC * 0.80) + cool_sky_shd + sheen_contrib * LIGHT_COLOR * 0.45;
			SPECULAR_LIGHT += LIGHT_COLOR * 0.42 * spec_brdf * shd_att;
		} else {
			float bounce_w = 0.38 + 0.62 * clamp(ndotl * 0.5 + 0.5, 0.0, 1.0);
			DIFFUSE_LIGHT += LIGHT_COLOR * 0.44 * bounce_w * mix(0.55, 1.0, v_ao);
		}
	} else {
		float falloff = ATTENUATION * ATTENUATION * (0.35 + 0.65 * max(0.0, ndotl));
		vec3 add_d = min(LIGHT_COLOR * 0.30, vec3(0.86, 0.58, 0.38)) * falloff * shadow_ao;
		DIFFUSE_LIGHT += add_d / (vec3(1.0) + DIFFUSE_LIGHT * 0.85);
		SPECULAR_LIGHT += min(LIGHT_COLOR * 0.26 * spec_brdf, vec3(0.45, 0.30, 0.14)) * falloff;
	}
}

