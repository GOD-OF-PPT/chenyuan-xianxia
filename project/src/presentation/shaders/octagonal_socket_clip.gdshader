shader_type canvas_item;

uniform vec4 bevel_tint : source_color = vec4(0.62, 0.88, 0.78, 0.45);

void fragment() {
	vec2 p = abs(UV - vec2(0.5));
	float oct_d = max(max(p.x, p.y), (p.x + p.y) * 0.70710678);
	float mask = 1.0 - smoothstep(0.455, 0.485, oct_d);
	vec4 tex = texture(TEXTURE, UV) * COLOR;
	float luma = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	float max_c = max(tex.r, max(tex.g, tex.b));
	float min_c = min(tex.r, min(tex.g, tex.b));
	float sat = max_c - min_c;
	// Key out flat near-black square icon backgrounds so the painted celadon/amber jade socket recess shines through!
	float fg_alpha = smoothstep(0.065, 0.165, luma + sat * 1.15);
	// Gently lift dark iron/herb relic contrast and add a delicate jade/gold rim highlight
	vec3 lifted = min(vec3(1.0), pow(max(tex.rgb, vec3(0.0)), vec3(0.76)) * 1.24 + bevel_tint.rgb * 0.12);
	float inner_rim = smoothstep(0.35, 0.45, oct_d);
	vec3 rgb = mix(lifted, lifted * 0.86 + bevel_tint.rgb * 0.36, inner_rim * bevel_tint.a);
	COLOR = vec4(rgb, tex.a * fg_alpha * mask);
}
