shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

// 连续平滑接地接触暗影着色器（AB-12 / TA-07）
// 彻底取代会产生棋盘噪点的不透明 Bayer discard，为建筑台基、院墙、丹炉、古树盘根与角色脚底提供丝滑柔和的接触遮蔽。

uniform int shape_mode = 0; // 0 = 沿 UV.y(0..1) 衰减的建筑裙边, 1 = 沿圆盘半径衰减的器物/古树/角色脚底圆影
uniform vec4 shadow_color : source_color = vec4(0.05, 0.08, 0.10, 0.46);
uniform float roof_alpha : hint_range(0.0, 1.0) = 1.0;

varying float v_strength;

void vertex() {
	v_strength = COLOR.a;
}

void fragment() {
	float falloff = 0.0;
	if (shape_mode == 1) {
		float r = length(UV * 2.0 - vec2(1.0));
		falloff = pow(clamp(1.0 - r, 0.0, 1.0), 2.25);
	} else {
		falloff = pow(clamp(1.0 - UV.y, 0.0, 1.0), 2.15);
	}
	ALBEDO = shadow_color.rgb;
	ALPHA = clamp(shadow_color.a * v_strength * falloff * roof_alpha, 0.0, 0.72);
}
