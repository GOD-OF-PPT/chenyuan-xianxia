shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never;

// 子系统 5（AB-13 / TA-10 R3.1 P0-1.1）：角色视距自适应工笔墨线反向外壳着色器（gl_compatibility）
// - 绘制背景模式（painted_light_active=true）下输出屏幕宽度 ~1.25-1.45px（处于 1.0-1.5px 规范区间）的反向外壳描边，
//   颜色取手绘底图深灰褐墨线色（#2C2623，禁用纯黑），不透明度 alpha ≈ 0.80；
// - 正面眼鼻唇内腔自动抑制，避免五官微距糊线；衣发二级摆动由 Skeleton3D 骨骼链同步驱动。

uniform vec4 ink_color : source_color = vec4(0.07, 0.09, 0.11, 1.0);
uniform vec4 painted_ink_color : source_color = vec4(0.172, 0.149, 0.137, 0.84);
uniform float outline_width = 0.0024;
uniform float max_screen_px = 0.78;
uniform float painted_screen_px : hint_range(0.6, 2.2) = 1.36;
uniform bool painted_light_active = false;
uniform bool is_humanoid_face_mask = true;
uniform float mesh_to_meter = 1.8147;
uniform float actor_height_m = 1.78;
uniform mat4 head_inv_skin_mat = mat4(1.0);

uniform vec3 head_center_world = vec3(0.0, 1.59, 0.04);
uniform vec3 head_forward_world = vec3(0.0, 0.0, 1.0);

uniform float sway_phase = 0.0;
uniform float sway_amp = 0.0;
uniform float sway_turn_lag = 0.0;
uniform float alpha_mul = 1.0;
uniform float actor_root_z_m = 0.0;

varying float v_face_suppress;
varying float v_inner_hem_discard;
varying float v_iron_wire_weight;

void vertex() {
	vec3 p_m = (head_inv_skin_mat * vec4(VERTEX, 1.0)).xyz * mesh_to_meter;
	float h_s = max(0.55, actor_height_m / 1.78);
	vec3 p_norm = p_m / h_s;
	float r_xz = length(p_norm.xz);
	vec3 n_loc = normalize(NORMAL);

	float lining_guard = 1.0;
	float face_suppress = 1.0;
	v_inner_hem_discard = 0.0;
	if (is_humanoid_face_mask) {
		vec2 rad_dir = (r_xz > 0.01) ? (p_norm.xz / r_xz) : vec2(0.0, 1.0);
		float radial_dot = dot(rad_dir, n_loc.xz);
		float outward_shell = smoothstep(0.15, 0.48, radial_dot);
		float garment_zone = 1.0 - smoothstep(1.35, 1.48, p_norm.y);
		lining_guard = painted_light_active
			? mix(1.0, mix(0.72, 1.0, outward_shell), garment_zone)
			: mix(1.0, outward_shell, garment_zone);
		float skirt_band = smoothstep(0.18, 0.24, p_norm.y) * (1.0 - smoothstep(0.88, 0.98, p_norm.y));
		v_inner_hem_discard = skirt_band * (1.0 - smoothstep(-0.28, -0.05, radial_dot));

		// Height-normalized rest-pose facial interior mask: suppresses outline on eyes, nose, and lips across all humanoid heights (Shen 1.66m, Gu 1.78m, Pei 1.82m)
		float fy_mask = smoothstep(1.480, 1.505, p_norm.y) * (1.0 - smoothstep(1.640, 1.668, p_norm.y));
		float fz_mask = smoothstep(0.036, 0.056, p_norm.z);
		float fx_mask = 1.0 - smoothstep(0.060, 0.078, abs(p_norm.x));
		float in_face_interior = fy_mask * fz_mask * fx_mask;
		face_suppress = 1.0 - in_face_interior;
	}
	v_face_suppress = face_suppress;

	vec4 v_view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n_view = normalize((MODELVIEW_MATRIX * vec4(n_loc, 0.0)).xyz);
	vec3 v_dir = (abs(PROJECTION_MATRIX[3][3]) > 0.5) ? vec3(0.0, 0.0, 1.0) : normalize(-v_view.xyz);
	// AB-18 Iron-Wire Calligraphy (铁线描): thicker crisp outer contour (1.20-1.45px) vs tapered inner folds (0.85-1.00px)
	float grazing = 1.0 - abs(dot(n_view, v_dir));
	float contour_w = smoothstep(0.32, 0.78, grazing);
	float iron_scale = mix(0.68, 1.04, contour_w);
	v_iron_wire_weight = contour_w;

	float persp_scale = (abs(PROJECTION_MATRIX[3][3]) > 0.5) ? 1.0 : max(0.15, -v_view.z);
	float proj_y = max(0.01, abs(PROJECTION_MATRIX[1][1]));
	float vp_h = (VIEWPORT_SIZE.y > 64.0) ? VIEWPORT_SIZE.y : 1080.0;
	float px_world_m = (2.0 * persp_scale) / max(1.0, proj_y * vp_h);
	float model_scale = max(0.2, length(MODEL_MATRIX[1].xyz));
	float w_local = 0.0;
	if (painted_light_active) {
		w_local = clamp(((px_world_m * painted_screen_px * iron_scale) / model_scale) * face_suppress * lining_guard, 0.0, 0.018);
	} else {
		float max_w_local = (px_world_m * min(max_screen_px, 0.60)) / model_scale;
		w_local = min(outline_width / model_scale, max_w_local) * face_suppress * lining_guard;
	}
	VERTEX += n_loc * w_local;
}

void fragment() {
	if (alpha_mul <= 0.001) {
		discard;
	}
	if (v_face_suppress < 0.25 || v_inner_hem_discard > 0.65) {
		discard;
	}
	vec4 c = painted_light_active ? painted_ink_color : ink_color;
	float wire_alpha = painted_light_active ? mix(0.72, 1.0, v_iron_wire_weight) : 1.0;
	ALBEDO = c.rgb;
	ALPHA = clamp(c.a * wire_alpha * alpha_mul, 0.0, 1.0);
}
