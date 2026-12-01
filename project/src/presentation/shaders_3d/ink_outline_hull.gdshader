shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 ink_color : source_color = vec4(0.06, 0.07, 0.09, 1.0);
uniform float outline_width = 0.016;
uniform float alpha_mul = 1.0;

void vertex() {
	float weight = mix(0.45, 1.05, COLOR.a);
	VERTEX += NORMAL * (outline_width * weight);
}

void fragment() {
	if (alpha_mul < 0.99) {
		// Screen-door dither for smooth fade without depth sorting artifacts
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (alpha_mul < bayer) {
			discard;
		}
	}
	ALBEDO = ink_color.rgb;
}
