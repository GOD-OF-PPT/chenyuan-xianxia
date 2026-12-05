shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

// 屏幕像素宽度钳制的克制水墨轮廓线（用于兵器、法宝与异兽附加件，严禁糊死细小结构！）
uniform vec4 ink_color : source_color = vec4(0.08, 0.10, 0.12, 1.0);
uniform float outline_width = 0.0055;
uniform float alpha_mul = 1.0;

void vertex() {
	float is_delicate_skin = step(0.38, COLOR.a) * (1.0 - step(0.55, COLOR.a));
	float is_hair_strand = step(0.59, COLOR.a) * (1.0 - step(0.65, COLOR.a));
	float weight = mix(0.50, 0.16, is_delicate_skin);
	weight = mix(weight, 0.30, is_hair_strand);
	float px_world_m = 2.0 / max(1.0, PROJECTION_MATRIX[1][1] * max(540.0, VIEWPORT_SIZE.y));
	float w = min(outline_width * weight, px_world_m * 1.10);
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
