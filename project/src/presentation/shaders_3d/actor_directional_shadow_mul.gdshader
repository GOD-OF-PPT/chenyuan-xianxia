shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

// R3.1 P0-1.4: Elongated elliptical cast-shadow decal along zone sun_dir (opacity 0.35-0.50).
// Uses feathered translucent cool-slate ink darkening compatible across OpenGL3 & WebGL2 (avoids Mesa GLES3
// blend_mul clamping while preserving painted bluestone cracks and moss details underneath).

uniform vec3 shadow_tint = vec3(0.42, 0.47, 0.52);
uniform float shadow_opacity : hint_range(0.0, 0.85) = 0.42;
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - vec2(1.0);
	// Anchor peak darkness near the heels (p.y ~ -0.22) and taper smoothly outward along sun_dir (p.y -> +1.0)
	float width_profile = mix(0.62, 0.94, smoothstep(-0.85, 0.05, p.y)) * (1.0 - 0.30 * smoothstep(0.32, 1.0, p.y));
	float qy = (p.y >= -0.22) ? ((p.y + 0.22) / 1.22) : ((p.y + 0.22) / 0.78);
	vec2 q = vec2(p.x / max(0.25, width_profile), qy);
	float r = length(q);
	float mask = pow(clamp(1.0 - r, 0.0, 1.0), 1.48);
	float eff_op = clamp(shadow_opacity * alpha_mul * mask, 0.0, 0.48);
	if (eff_op <= 0.005) {
		discard;
	}
	vec3 shd_hue = clamp(shadow_tint / max(0.20, (shadow_tint.r + shadow_tint.g + shadow_tint.b) / 3.0), vec3(0.82), vec3(1.18));
	ALBEDO = shd_hue * vec3(0.07, 0.09, 0.11);
	ALPHA = eff_op;
}
