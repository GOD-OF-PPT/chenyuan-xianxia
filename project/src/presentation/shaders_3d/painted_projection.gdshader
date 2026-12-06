shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, fog_disabled, ambient_light_disabled;

// TA-10 / Painted Backdrop Spike (Spec 2.1, 2.4 & 2.6):
// Exact 1:1 map-pixel orthographic projection shader with real 3D character/prop cast-shadow reception.
// Maps any 3D world vertex `w` directly to 2D gameplay map pixels via QinglanStage3D.pos_3d_to_2d(w):
//   map_px = vec2(w.x, w.z * SIN_PITCH - w.y * COS_PITCH) / METERS_PER_PX
// Outside 3D character/prop shadows (ATTENUATION == 1.0), DIFFUSE_LIGHT == vec3(1.0), producing bit-exact
// unshaded backdrop colors; inside 3D character/prop shadows, tints ground smoothly with `shadow_tint`.

const float METERS_PER_PX = 1.0 / 62.0;
const float SIN_PITCH = 0.573576436;
const float COS_PITCH = 0.819152044;

uniform sampler2D backdrop_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 bg_origin_px = vec2(0.0, 0.0);
uniform vec2 bg_size_px = vec2(2400.0, 1400.0);
uniform vec3 shadow_tint = vec3(0.42, 0.47, 0.52);
uniform bool receive_actor_shadows = true;

uniform bool use_mask = false;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform float mask_threshold : hint_range(0.05, 0.95) = 0.45;

// Dynamic overlays (Spec 2.6: water <= 3 px, lantern flicker 0.5-2 Hz, canopy sway <= 2 px)
uniform bool enable_overlays = false;
uniform float anim_time = 0.0;
uniform float flicker_gain : hint_range(0.75, 1.35) = 1.0;
uniform bool has_cauldron_fire = false;
uniform vec2 cauldron_fire_px = vec2(1385.0, 642.0);
uniform float cauldron_fire_ratio : hint_range(0.0, 1.5) = 1.0;
uniform bool has_water_mask = false;
uniform sampler2D water_mask_tex : filter_linear, repeat_disable;
uniform bool has_flicker_mask = false;
uniform sampler2D flicker_mask_tex : filter_linear, repeat_disable;
uniform bool has_sway_mask = false;
uniform sampler2D sway_mask_tex : filter_linear, repeat_disable;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz + MODEL_MATRIX[3].xyz;
}

void fragment() {
	vec2 map_px = vec2(
		v_world_pos.x,
		v_world_pos.z * SIN_PITCH - v_world_pos.y * COS_PITCH
	) / METERS_PER_PX;

	vec2 base_uv = clamp((map_px - bg_origin_px) / max(bg_size_px, vec2(1.0)), vec2(0.0), vec2(1.0));

	if (use_mask) {
		float m = texture(mask_tex, base_uv).r;
		if (m < mask_threshold) {
			discard;
		}
	}

	vec2 sample_px = map_px;
	float water_w = 0.0;
	float flicker_w = 0.0;

	if (enable_overlays) {
		if (has_water_mask) {
			water_w = texture(water_mask_tex, base_uv).r;
			if (water_w > 0.02) {
				// Strictly <= 3.0 px displacement, attenuated near mask boundary to prevent seam bleed
				float edge_guard = smoothstep(0.02, 0.35, water_w);
				float wx = sin(anim_time * 1.85 + map_px.y * 0.075 + map_px.x * 0.022) * 2.4;
				float wy = cos(anim_time * 1.45 + map_px.x * 0.055 - map_px.y * 0.035) * 1.5;
				sample_px += vec2(wx, wy) * edge_guard;
			}
		}
		if (has_sway_mask) {
			float sway_w = texture(sway_mask_tex, base_uv).r;
			if (sway_w > 0.02) {
				// Strictly <= 2.0 px displacement, spatially phase-staggered per tree cluster
				float tree_phase = floor(map_px.x / 220.0) * 1.73 + floor(map_px.y / 220.0) * 2.41;
				float edge_guard_s = smoothstep(0.02, 0.32, sway_w);
				float sx = sin(anim_time * 1.35 + tree_phase + map_px.y * 0.018) * 1.75;
				float sy = cos(anim_time * 1.05 + tree_phase * 1.3 + map_px.x * 0.015) * 0.85;
				sample_px += vec2(sx, sy) * edge_guard_s;
			}
		}
		if (has_flicker_mask) {
			flicker_w = texture(flicker_mask_tex, base_uv).r;
		}
	}

	vec2 final_uv = clamp((sample_px - bg_origin_px) / max(bg_size_px, vec2(1.0)), vec2(0.0), vec2(1.0));
	vec3 col = texture(backdrop_tex, final_uv).rgb;

	if (has_cauldron_fire) {
		vec2 df = map_px - cauldron_fire_px;
		float hearth_w = exp(-dot(df, df) / (2.0 * 96.0 * 96.0));
		if (hearth_w > 0.01) {
			float fire_on = clamp(cauldron_fire_ratio, 0.0, 1.0);
			vec3 unlit_hearth = col * mix(vec3(1.0), vec3(0.82, 0.84, 0.90), hearth_w);
			col = mix(unlit_hearth, col, fire_on);
			if (enable_overlays && cauldron_fire_ratio > 0.01) {
				col += vec3(0.020, 0.012, 0.004) * hearth_w * cauldron_fire_ratio * flicker_gain;
			}
		}
	}

	if (enable_overlays) {
		if (water_w > 0.08) {
			float glint = pow(0.5 + 0.5 * sin(anim_time * 2.3 + map_px.x * 0.11 - map_px.y * 0.09), 6.0);
			col += vec3(0.035, 0.048, 0.052) * glint * water_w;
		}
		if (flicker_w > 0.02) {
			float warm_boost = (flicker_gain - 1.0) * flicker_w;
			col += vec3(1.0, 0.68, 0.32) * warm_boost * 0.38;
		}
	}

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}

void light() {
	vec3 world_l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
	if (LIGHT_IS_DIRECTIONAL && world_l.y > 0.0) {
		vec3 shd_mul = vec3(1.0);
		if (receive_actor_shadows) {
			vec3 shd_col = clamp(shadow_tint * 1.48, vec3(0.56), vec3(0.74));
			shd_mul = mix(shd_col, vec3(1.0), ATTENUATION);
		}
		DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, shd_mul);
	}
}
