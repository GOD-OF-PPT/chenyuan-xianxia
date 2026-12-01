shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 rim_color : source_color = vec4(0.56, 0.78, 0.76, 0.30);
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform float occlusion_tint : hint_range(0.0, 1.0) = 0.0;
uniform float ground_ao_height = 0.72;

varying float v_local_y;
varying vec3 v_vert_col;
varying float v_emissive_hint;

vec3 clamp_mineral(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (cmax > 0.88) {
		c *= 0.88 / cmax;
	}
	if (sat > 0.80) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.80 / sat);
	}
	return clamp(c, vec3(0.0), vec3(0.88));
}

void vertex() {
	v_local_y = max(0.0, VERTEX.y);
	v_vert_col = COLOR.rgb;
	v_emissive_hint = step(0.97, COLOR.a);
}

void fragment() {
	if (alpha_mul < 0.99) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (alpha_mul < bayer) {
			discard;
		}
	}
	float ao = mix(0.62, 1.0, smoothstep(0.02, ground_ao_height, v_local_y));
	float weave = 0.97 + 0.03 * sin(UV.x * 90.0) * cos(UV.y * 90.0);
	vec3 base = v_vert_col * tint_color.rgb * ao * weave;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.8);
	base += rim_color.rgb * (fresnel * rim_color.a);
	if (occlusion_tint > 0.01) {
		base = mix(base, vec3(0.36, 0.54, 0.56), occlusion_tint * 0.45);
	}
	ALBEDO = clamp_mineral(base);
	ROUGHNESS = 0.88;
	SPECULAR = 0.08;
	vec3 flash_col = vec3(0.86, 0.80, 0.66) * hit_flash * 0.72;
	vec3 eye_glow = v_vert_col * v_emissive_hint * 0.35;
	EMISSION = clamp_mineral(flash_col + eye_glow);
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float cel_main = smoothstep(-0.08, 0.08, ndotl);
		float cel_hi = smoothstep(0.55, 0.72, ndotl);
		vec3 shadow_tint = vec3(0.66, 0.72, 0.78);
		vec3 lit_factor = mix(shadow_tint * 0.52, vec3(0.96), cel_main) + vec3(0.08) * cel_hi;
		DIFFUSE_LIGHT += (LIGHT_COLOR * 0.35) * lit_factor * ATTENUATION;
	} else {
		float falloff = ATTENUATION * (0.38 + 0.62 * max(0.0, ndotl));
		DIFFUSE_LIGHT += min((LIGHT_COLOR * 0.22), vec3(0.88, 0.65, 0.55)) * falloff;
	}
}
