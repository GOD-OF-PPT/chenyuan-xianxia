shader_type canvas_item;
// Intentionally shaded (WITHOUT render_mode unshaded) so Stage C PointLight2D and CanvasModulate illuminate actors naturally.

uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform float occlusion_alpha : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.96, 0.88, 1.0);
uniform bool use_normal_tex = false;
uniform sampler2D normal_tex : filter_linear;
uniform float flip_nx = 1.0;
uniform float rim_strength : hint_range(0.0, 0.4) = 0.08;
uniform float relief_strength : hint_range(0.0, 0.5) = 0.10;
uniform float ground_ao_strength : hint_range(0.0, 0.30) = 0.0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex_col = texture(TEXTURE, UV);
	float out_alpha = tex_col.a * v_modulate.a;
	vec3 base_rgb = tex_col.rgb * v_modulate.rgb;

	vec3 n = vec3(0.0, 0.0, 1.0);
	if (use_normal_tex) {
		vec3 nt = texture(normal_tex, UV).rgb;
		n = normalize(vec3((nt.x * 2.0 - 1.0) * flip_nx, -(nt.y * 2.0 - 1.0), max(0.32, nt.z * 2.0 - 1.0)));
	} else {
		vec2 px = TEXTURE_PIXEL_SIZE * 2.8;
		float a_r = texture(TEXTURE, UV + vec2(px.x, 0.0)).a;
		float a_l = texture(TEXTURE, UV - vec2(px.x, 0.0)).a;
		float a_d = texture(TEXTURE, UV + vec2(0.0, px.y)).a;
		float a_u = texture(TEXTURE, UV - vec2(0.0, px.y)).a;
		n = normalize(vec3((a_l - a_r) * 1.25 * flip_nx, (a_u - a_d) * 1.25, 1.0));
	}
	NORMAL = n;

	vec3 sky_l = normalize(vec3(-0.55, 0.62, 0.78));
	float sky_ndl = clamp(dot(n, sky_l), -1.0, 1.0);
	float relief = mix(1.0 - relief_strength * 0.65, 1.0 + relief_strength * 0.38, smoothstep(-0.35, 0.55, sky_ndl));
	float v_ao = mix(1.0 + ground_ao_strength * 0.16, 1.0 - ground_ao_strength, smoothstep(0.46, 0.83, UV.y));
	float rim = pow(clamp(1.0 - n.z, 0.0, 1.0), 2.8) * rim_strength * step(0.20, tex_col.a);
	base_rgb = base_rgb * relief * v_ao + vec3(0.66, 0.84, 0.80) * rim * v_modulate.rgb;

	float occ = clamp(occlusion_alpha, 0.0, 1.0);
	if (occ > 0.01) {
		base_rgb = mix(base_rgb, vec3(0.18, 0.28, 0.27), occ * 0.24);
	}
	float f = clamp(hit_flash, 0.0, 1.0) * flash_color.a;
	// Blend 88% toward warm mineral white-gold + 12% lift so Song-Ming Gongbi ink lines remain subtly legible
	vec3 flashed_rgb = mix(base_rgb, flash_color.rgb, f * 0.88) + flash_color.rgb * (f * 0.12);
	COLOR = vec4(clamp(flashed_rgb, vec3(0.0), vec3(1.0)), out_alpha);
}

void light() {
	vec3 l_dir = normalize(vec3(LIGHT_DIRECTION.xy, max(0.68, LIGHT_DIRECTION.z)));
	float ndl = clamp(dot(NORMAL, l_dir) * 1.18, 0.62, 1.26);
	LIGHT = vec4(LIGHT_COLOR.rgb * COLOR.rgb * LIGHT_ENERGY * ndl, LIGHT_COLOR.a);
}
