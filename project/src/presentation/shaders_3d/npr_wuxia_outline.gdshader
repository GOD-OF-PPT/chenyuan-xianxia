shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

// 子系统 5（AB-13 / TA-08）：Tripo H3.5 角色视距收敛工笔墨线轮廓着色器（gl_compatibility）
// - 实机 35° 正交视距保持 <= 0.80px 克制浓墨外轮廓；
// - 微距特写自动收敛，且在头部正面五官区域（head_center_world 正前方）自动归零，杜绝鼻翼/唇缝/眼睑翻黑线；
// - 同步跟随主材质的马尾与衣摆次级弹簧风动偏移，确保轮廓线与网格 100% 严丝合缝。

uniform vec4 ink_color : source_color = vec4(0.07, 0.09, 0.11, 1.0);
uniform float outline_width = 0.0026;
uniform float max_screen_px = 0.80;
uniform float mesh_to_meter = 1.8147;

uniform vec3 head_center_world = vec3(0.0, 1.59, 0.04);
uniform vec3 head_forward_world = vec3(0.0, 0.0, 1.0);

uniform float sway_phase = 0.0;
uniform float sway_amp = 1.0;
uniform float sway_turn_lag = 0.0;
uniform float alpha_mul = 1.0;

void vertex() {
	vec3 p_m = VERTEX * mesh_to_meter;
	float tail_w = smoothstep(-0.052, -0.140, p_m.z)
		* smoothstep(1.10, 1.25, p_m.y)
		* (1.0 - smoothstep(1.50, 1.59, p_m.y));
	float r_xz = length(p_m.xz);
	float hem_w = smoothstep(0.115, 0.145, r_xz)
		* (1.0 - smoothstep(0.24, 0.72, p_m.y))
		* smoothstep(0.16, 0.26, p_m.y);
	if (tail_w > 0.001 || hem_w > 0.001) {
		float tail_wave = sin(sway_phase * 2.5 - p_m.y * 5.8) * 0.012 * sway_amp + sway_turn_lag * 0.024;
		float hem_wave_x = sin(sway_phase * 2.0 - p_m.y * 3.0) * 0.0032 * sway_amp + sway_turn_lag * 0.006;
		float hem_wave_z = cos(sway_phase * 1.8 - p_m.y * 2.6) * 0.0024 * sway_amp;
		vec3 disp_m = vec3(
			tail_wave * tail_w + hem_wave_x * hem_w,
			0.0,
			-abs(tail_wave) * 0.28 * tail_w + hem_wave_z * hem_w
		);
		VERTEX += disp_m / max(0.05, mesh_to_meter);
	}

	vec3 n_loc = normalize(NORMAL);
	vec2 rad_dir = (r_xz > 0.01) ? (p_m.xz / r_xz) : vec2(0.0, 1.0);
	float outward_shell = smoothstep(0.05, 0.35, dot(rad_dir, n_loc.xz));
	float garment_zone = 1.0 - smoothstep(1.35, 1.48, p_m.y);
	float lining_guard = mix(1.0, outward_shell, garment_zone);

	vec3 w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 rel_h = w_pos - head_center_world;
	float in_face_interior = (1.0 - smoothstep(0.145, 0.195, length(rel_h)))
		* smoothstep(0.005, 0.045, dot(rel_h, normalize(head_forward_world)));
	float face_suppress = 1.0 - in_face_interior;

	vec4 v_view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float persp_scale = (PROJECTION_MATRIX[3][3] > 0.5) ? 1.0 : max(0.15, -v_view.z);
	float px_world_m = (2.0 * persp_scale) / max(1.0, PROJECTION_MATRIX[1][1] * max(480.0, VIEWPORT_SIZE.y));
	float model_scale = max(0.2, length(MODEL_MATRIX[1].xyz));
	float max_w_local = (px_world_m * min(max_screen_px, 0.62)) / model_scale;
	float w_local = min(outline_width / model_scale, max_w_local) * face_suppress * lining_guard;
	VERTEX += n_loc * w_local;
}

void fragment() {
	if (alpha_mul < 0.99) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (alpha_mul < bayer) {
			discard;
		}
	}
	ALBEDO = ink_color.rgb;
}
