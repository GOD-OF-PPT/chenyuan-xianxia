shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, fog_disabled;

// TA-10 / Painted Backdrop Spike (Spec 2.1, 2.6 & 2.7 / R3.1):
// Pure unshaded 1:1 map-pixel orthographic projection shader (shadow reception cancelled per R3.1 P0-1.4
// in favor of gl_compatibility blend_mul elliptical actor decals).
// Supports dynamic water/flicker/sway overlays, cauldron hearth PointLight2D sync, and P0-2a painted
// static interactable hover/proximity/Alt rim-glow highlight via `interact_lut_tex`.

const float METERS_PER_PX = 1.0 / 62.0;
const float SIN_PITCH = 0.573576436;
const float COS_PITCH = 0.819152044;

uniform sampler2D backdrop_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 bg_origin_px = vec2(0.0, 0.0);
uniform vec2 bg_size_px = vec2(2400.0, 1400.0);

uniform bool use_mask = false;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform float mask_threshold : hint_range(0.05, 0.95) = 0.45;
uniform float min_world_y = -99.0;
uniform bool use_contact_skirt_discard = false;
uniform bool has_alpha_tex = false;
uniform sampler2D alpha_tex : filter_linear;
uniform float alpha_cutoff : hint_range(0.05, 0.95) = 0.38;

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

// P0-2a Painted static interactable mask highlight (R=idx*32, G=rim ring, B=soft fill)
uniform bool has_interact_lut = false;
uniform sampler2D interact_lut_tex : filter_nearest, repeat_disable;
uniform vec4 interact_w_1_4 = vec4(0.0);
uniform vec4 interact_w_5_8 = vec4(0.0);
uniform float zoom_detail_w : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying float v_col_a;

float lookup_interact_weight(int idx) {
	if (idx == 1) return interact_w_1_4.x;
	if (idx == 2) return interact_w_1_4.y;
	if (idx == 3) return interact_w_1_4.z;
	if (idx == 4) return interact_w_1_4.w;
	if (idx == 5) return interact_w_5_8.x;
	if (idx == 6) return interact_w_5_8.y;
	if (idx == 7) return interact_w_5_8.z;
	if (idx == 8) return interact_w_5_8.w;
	return 0.0;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_col_a = COLOR.a;
}

void fragment() {
	if (v_world_pos.y <= min_world_y) {
		discard;
	}
	if (use_contact_skirt_discard && v_col_a < 0.09) {
		discard;
	}
	if (has_alpha_tex) {
		if (texture(alpha_tex, UV).a < alpha_cutoff) {
			discard;
		}
	}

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
				float edge_guard = smoothstep(0.02, 0.35, water_w);
				float wx = sin(anim_time * 1.85 + map_px.y * 0.075 + map_px.x * 0.022) * 2.4;
				float wy = cos(anim_time * 1.45 + map_px.x * 0.055 - map_px.y * 0.035) * 1.5;
				sample_px += vec2(wx, wy) * edge_guard;
			}
		}
		if (has_sway_mask) {
			float sway_w = texture(sway_mask_tex, base_uv).r;
			if (sway_w > 0.02) {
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
			vec3 unlit_hearth = col * mix(vec3(1.0), vec3(0.76, 0.79, 0.86), hearth_w);
			col = mix(unlit_hearth, col, fire_on);
			if (enable_overlays && cauldron_fire_ratio > 0.01) {
				col += vec3(0.022, 0.013, 0.004) * hearth_w * cauldron_fire_ratio * flicker_gain;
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

	if (has_interact_lut) {
		vec3 ilut = texture(interact_lut_tex, base_uv).rgb;
		int i_idx = int(round((ilut.r * 255.0) / 32.0));
		if (i_idx >= 1 && i_idx <= 8) {
			float w_hl = lookup_interact_weight(i_idx);
			if (w_hl > 0.01) {
				vec2 px_step = 1.0 / max(bg_size_px, vec2(1.0));
				float diff_inner = 0.0;
				float diff_outer = 0.0;
				vec2 offs1[8] = vec2[8](
					vec2(1.5, 0.0), vec2(-1.5, 0.0), vec2(0.0, 1.5), vec2(0.0, -1.5),
					vec2(1.2, 1.2), vec2(-1.2, 1.2), vec2(1.2, -1.2), vec2(-1.2, -1.2)
				);
				for (int k = 0; k < 8; k++) {
					int n_id = int(round((texture(interact_lut_tex, clamp(base_uv + offs1[k] * px_step, vec2(0.0), vec2(1.0))).r * 255.0) / 32.0));
					if (n_id != i_idx) {
						diff_inner += 1.0;
					}
					int n_id2 = int(round((texture(interact_lut_tex, clamp(base_uv + offs1[k] * 1.9 * px_step, vec2(0.0), vec2(1.0))).r * 255.0) / 32.0));
					if (n_id2 != i_idx) {
						diff_outer += 1.0;
					}
				}
				float rim_aa = clamp(smoothstep(0.0, 2.2, diff_inner) * 0.92 + smoothstep(0.0, 4.0, diff_outer) * 0.36, 0.0, 1.0);
				float pulse = enable_overlays ? (0.90 + 0.10 * sin(anim_time * 3.4)) : 1.0;
				vec3 rim_jade_gold = mix(vec3(0.42, 0.78, 0.66), vec3(0.92, 0.80, 0.48), clamp(w_hl, 0.0, 1.0));
				col = mix(col, rim_jade_gold, clamp(rim_aa * w_hl * pulse * 0.78, 0.0, 0.84));
				col += vec3(0.025, 0.026, 0.020) * w_hl * pulse;
			}
		}
	}

	if (zoom_detail_w > 0.005) {
		float gx = sin(map_px.x * 1.45 + cos(map_px.y * 0.72) * 1.8);
		float gy = cos(map_px.y * 1.65 - sin(map_px.x * 0.64) * 1.6);
		float grain = (gx * gy) * 0.018 * zoom_detail_w;
		col *= (1.0 + grain);
	}

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
}
