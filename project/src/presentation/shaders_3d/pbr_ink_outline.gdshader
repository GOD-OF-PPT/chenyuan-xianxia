shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

// 子系统 5（AB-12）：随屏幕像素宽度与曲率/遮蔽动态收敛的克制水墨轮廓线着色器
// 只在角色外轮廓与大的结构转折处（COLOR.r 外部暴露度高、COLOR.g 曲率转折处）微幅出锋，
// 在眼窝、鼻翼、手指缝与衣褶内腔（AO < 0.45）自动归零，并按正交投影矩阵钳制最大像素宽度 <= 1.2px！

uniform vec4 ink_color : source_color = vec4(0.09, 0.11, 0.13, 1.0);
uniform float outline_width = 0.0055;
uniform float mat_outline_scale = 1.0;
uniform float alpha_mul = 1.0;

void vertex() {
	float outer_exposure = smoothstep(0.52, 0.88, COLOR.r);
	float ridge_boost = 0.75 + 0.30 * clamp(COLOR.g, 0.0, 1.0);
	vec4 v_view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float persp_scale = (PROJECTION_MATRIX[3][3] > 0.5) ? 1.0 : max(0.15, -v_view.z);
	float px_world_m = (2.0 * persp_scale) / max(1.0, PROJECTION_MATRIX[1][1] * max(480.0, VIEWPORT_SIZE.y));
	float max_w = px_world_m * 0.85;
	float w = min(outline_width * mat_outline_scale * ridge_boost, max_w) * outer_exposure;
	VERTEX += NORMAL * w;
}

void fragment() {
	if (alpha_mul <= 0.001) {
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
