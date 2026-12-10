shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// 子系统 5（AB-13 / TA-08 v0.8.2）：《尘缘问道》独立三维眼球与湿润角膜着色器（gl_compatibility）
// 仅负责温润巩膜、墨珀虹膜漫反射与湿润角膜微高光，视线由 Eye_L / Eye_R 骨骼旋转，闭眼由真实眼睑网格遮挡。

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D orm_tex : filter_linear_mipmap;
uniform float lid_occlusion : hint_range(0.0, 1.0) = 0.22;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform float occlusion_tint : hint_range(0.0, 1.0) = 0.0;
uniform bool painted_light_active = false;
uniform vec3 painted_local_light = vec3(1.0, 1.0, 1.0);
uniform float actor_root_z_m = 0.0;

varying float v_ao;

vec3 linear_to_srgb_e(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - vec3(0.055), step(vec3(0.0031308), c));
}

vec3 srgb_to_linear_e(vec3 c) {
	c = max(c, vec3(0.0));
	return mix(c / 12.92, pow((c + vec3(0.055)) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	if (alpha_mul <= 0.001) {
		discard;
	}
	float dither_thresh = painted_light_active ? 0.85 : 0.90;
	if (alpha_mul < dither_thresh) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (alpha_mul <= bayer) {
			discard;
		}
	}
	vec3 col = texture(albedo_tex, UV).rgb;
	vec4 orm_s = texture(orm_tex, UV);
	// 上眼睑自然投射在眼球上半部的柔和环境暗晕（UV 中心 0.5,0.5 平面映射，上方 V < 0.5 / UV.y 对应眼睑上方）
	float upper_grad = clamp((0.55 - UV.y) * 2.2, 0.0, 1.0);
	float lid_ao = 1.0 - lid_occlusion * upper_grad;

	if (!painted_light_active && occlusion_tint > 0.01) {
		col = mix(col, vec3(0.34, 0.52, 0.54), occlusion_tint * 0.45);
	}

	ALBEDO = clamp(col, vec3(0.01), vec3(0.88));
	ROUGHNESS = clamp(orm_s.g, 0.055, 0.35);
	METALLIC = 0.0;
	SPECULAR = painted_light_active ? 0.28 : 0.62;
	v_ao = clamp(orm_s.r * lid_ao, 0.30, 1.0);
	AO = v_ao;
	EMISSION = clamp(vec3(0.85, 0.79, 0.65) * hit_flash * 0.70, vec3(0.0), vec3(1.2));
}

void light() {
	vec3 world_l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
	vec3 N = normalize(NORMAL);
	vec3 L = normalize(LIGHT);
	vec3 V = normalize(VIEW);
	vec3 H = normalize(L + V);
	float ndotl = max(dot(N, L), 0.0);
	float ndoth = max(dot(N, H), 0.0);
	vec3 phys_light = LIGHT_COLOR * (1.0 / PI);

	if (painted_light_active) {
		if (LIGHT_IS_DIRECTIONAL && world_l.y > 0.0) {
			vec3 alb_srgb = linear_to_srgb_e(ALBEDO);
			float loc_s = clamp(mix(1.0, dot(painted_local_light, vec3(0.299, 0.587, 0.114)), 0.45), 0.86, 1.12);
			float soft_band = mix(0.90, 1.06, smoothstep(-0.15, 0.35, dot(N, L)));
			vec3 lit_srgb = clamp(alb_srgb * soft_band * loc_s * mix(0.82, 1.0, v_ao), vec3(0.0), vec3(0.94));
			vec3 fin_lin = srgb_to_linear_e(lit_srgb);
			DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, fin_lin / max(ALBEDO, vec3(0.001)));
			// Crisp Gongbi wet corneal catchlight dot
			float glint = smoothstep(0.965, 0.992, ndoth) * 0.24;
			SPECULAR_LIGHT += vec3(0.96, 0.94, 0.88) * glint;
		}
	} else {
		if (LIGHT_IS_DIRECTIONAL) {
			if (world_l.y > 0.0) {
				float shd = mix(0.32, 1.0, ATTENUATION);
				float wrap_nl = clamp((dot(N, L) + 0.22) / 1.22, 0.0, 1.0);
				DIFFUSE_LIGHT += phys_light * wrap_nl * shd * v_ao;

				float alpha_r = max(0.008, ROUGHNESS * ROUGHNESS);
				float a2 = alpha_r * alpha_r;
				float denom = (ndoth * ndoth * (a2 - 1.0) + 1.0);
				float d_ggx = a2 / max(PI * denom * denom, 0.0001);
				vec3 spec_c = min(vec3(d_ggx * 0.045), vec3(1.8)) * smoothstep(0.0, 0.25, wrap_nl) * shd;
				SPECULAR_LIGHT += phys_light * spec_c;
			} else {
				DIFFUSE_LIGHT += phys_light * clamp(dot(N, L) * 0.5 + 0.5, 0.0, 1.0) * v_ao * 0.45;
			}
		} else {
			DIFFUSE_LIGHT += phys_light * ATTENUATION * ndotl * v_ao;
		}
	}
}
