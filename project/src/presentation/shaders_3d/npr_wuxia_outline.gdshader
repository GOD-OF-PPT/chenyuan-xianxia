shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

// 子系统 5（AB-13 / TA-08 v0.8.2）：角色视距自适应工笔墨线轮廓着色器（gl_compatibility）
// - 实机 35° 正交视距保持 <= 0.80px 克制浓墨外轮廓；
// - 微距特写自动收敛，头部正面五官/眼睑区域自动归零，杜绝眼睑闭合重线；
// - 衣发二级运动现统一由 Skeleton3D 辅助骨链驱动，轮廓与主网格天然 100% 同步。

uniform vec4 ink_color : source_color = vec4(0.07, 0.09, 0.11, 1.0);
uniform float outline_width = 0.0024;
uniform float max_screen_px = 0.78;
uniform float mesh_to_meter = 1.8147;

uniform vec3 head_center_world = vec3(0.0, 1.59, 0.04);
uniform vec3 head_forward_world = vec3(0.0, 0.0, 1.0);

uniform float sway_phase = 0.0;
uniform float sway_amp = 0.0;
uniform float sway_turn_lag = 0.0;
uniform float alpha_mul = 1.0;

varying float v_face_suppress;
varying float v_inner_hem_discard;

void vertex() {
	vec3 p_m = VERTEX * mesh_to_meter;
	float r_xz = length(p_m.xz);

	vec3 n_loc = normalize(NORMAL);
	vec2 rad_dir = (r_xz > 0.01) ? (p_m.xz / r_xz) : vec2(0.0, 1.0);
	float radial_dot = dot(rad_dir, n_loc.xz);
	float outward_shell = smoothstep(0.22, 0.52, radial_dot);
	float garment_zone = 1.0 - smoothstep(1.35, 1.48, p_m.y);
	float lining_guard = mix(1.0, outward_shell, garment_zone);
	float skirt_band = smoothstep(0.18, 0.24, p_m.y) * (1.0 - smoothstep(0.88, 0.98, p_m.y));
	v_inner_hem_discard = skirt_band * (1.0 - smoothstep(-0.08, 0.14, radial_dot));

	// Bind-pose facial feature mask (100% invariant to skeletal pose & camera):
	// Eyes, inner palpebral rims, nose, and lips lie inside y in [1.49..1.66], z > 0.040, |x| < 0.076.
	float fy_mask = smoothstep(1.485, 1.505, p_m.y) * (1.0 - smoothstep(1.645, 1.668, p_m.y));
	float fz_mask = smoothstep(0.035, 0.055, p_m.z);
	float fx_mask = 1.0 - smoothstep(0.066, 0.082, abs(p_m.x));
	float in_face_interior = fy_mask * fz_mask * fx_mask;
	float face_suppress = 1.0 - in_face_interior;
	v_face_suppress = face_suppress;

	vec4 v_view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float persp_scale = (PROJECTION_MATRIX[3][3] > 0.5) ? 1.0 : max(0.15, -v_view.z);
	float px_world_m = (2.0 * persp_scale) / max(1.0, PROJECTION_MATRIX[1][1] * max(480.0, VIEWPORT_SIZE.y));
	float model_scale = max(0.2, length(MODEL_MATRIX[1].xyz));
	float max_w_local = (px_world_m * min(max_screen_px, 0.60)) / model_scale;
	float w_local = min(outline_width / model_scale, max_w_local) * face_suppress * lining_guard;
	VERTEX += n_loc * w_local;
}

void fragment() {
	if (alpha_mul <= 0.001) {
		discard;
	}
	if (v_face_suppress < 0.25 || v_inner_hem_discard > 0.55) {
		discard;
	}
	if (alpha_mul < 0.99) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (alpha_mul <= bayer) {
			discard;
		}
	}
	ALBEDO = ink_color.rgb;
}
