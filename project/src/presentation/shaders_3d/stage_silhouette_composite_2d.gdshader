shader_type canvas_item;
render_mode unshaded;

// TA-10 / Painted Backdrop Spike (Spec 2.5):
// 2D occluded-character silhouette compositor for gl_compatibility (no stencil buffer required).
// Computes occluded_mask = clamp(full_mask - visible_mask, 0.0, 1.0) from two synced low-res SubViewports
// and overlays a semi-transparent monochrome silhouette when characters walk behind eaves, canopies, or walls.

uniform bool silhouette_enabled = false;
uniform sampler2D mask_full_tex : filter_linear, repeat_disable;
uniform sampler2D mask_vis_tex : filter_linear, repeat_disable;
uniform vec4 silhouette_color : source_color = vec4(0.30, 0.60, 0.58, 0.44);

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	if (silhouette_enabled) {
		float full_m = texture(mask_full_tex, UV).r;
		float vis_m = texture(mask_vis_tex, UV).r;
		// E1: Strictly per-pixel silhouette — zero bleed onto directly visible pixels (vis_m >= 0.46)
		float occ = smoothstep(0.36, 0.74, full_m - vis_m) * (1.0 - smoothstep(0.20, 0.46, vis_m));
		if (occ > 0.005) {
			// Subtle edge rim on silhouette so limb contours stay legible over dark roof tiles
			vec2 px = vec2(1.0) / vec2(textureSize(mask_full_tex, 0));
			float n_sum = (
				texture(mask_full_tex, UV + vec2(px.x, 0.0)).r +
				texture(mask_full_tex, UV - vec2(px.x, 0.0)).r +
				texture(mask_full_tex, UV + vec2(0.0, px.y)).r +
				texture(mask_full_tex, UV - vec2(0.0, px.y)).r
			) * 0.25;
			float rim = clamp(abs(full_m - n_sum) * 3.2, 0.0, 1.0);
			vec3 sil_rgb = mix(silhouette_color.rgb, silhouette_color.rgb * 1.32, rim);
			base.rgb = mix(base.rgb, sil_rgb, occ * silhouette_color.a);
		}
	}
	COLOR = base;
}
