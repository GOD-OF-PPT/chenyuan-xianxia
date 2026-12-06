shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

// 连续平滑接地接触暗影着色器（AB-12 / TA-07 / R3.1 P0-1.4）
// 为建筑台基、院墙、古树盘根与角色脚底提供肉眼清晰可见（painted 模式下不透明度 0.40-0.55）的柔和接触遮蔽。

uniform int shape_mode = 0; // 0 = 沿 UV.y(0..1) 衰减的建筑裙边, 1 = 沿圆盘半径衰减的器物/古树/角色脚底圆影
uniform vec4 shadow_color : source_color = vec4(0.05, 0.08, 0.10, 0.48);
uniform float roof_alpha : hint_range(0.0, 1.0) = 1.0;

varying float v_strength;

void vertex() {
	v_strength = COLOR.a;
}

void fragment() {
	float falloff = 0.0;
	if (shape_mode == 1) {
		float r = length(UV * 2.0 - vec2(1.0));
		falloff = pow(clamp(1.0 - r, 0.0, 1.0), 1.72);
	} else {
		falloff = pow(clamp(1.0 - UV.y, 0.0, 1.0), 2.15);
	}
	ALBEDO = shadow_color.rgb;
	ALPHA = clamp(shadow_color.a * v_strength * falloff * roof_alpha, 0.0, 0.78);
}
