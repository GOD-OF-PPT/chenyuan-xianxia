shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roof_alpha : hint_range(0.15, 1.0) = 1.0;
uniform float moss_height = 0.88;
uniform float moss_strength : hint_range(0.0, 1.0) = 0.58;

varying vec3 v_world_pos;
varying vec3 v_local_pos;
varying vec3 v_vert_col;
varying float v_mat_tag;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 clamp_mineral(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (cmax > 0.84) {
		c *= 0.84 / cmax;
	}
	if (sat > 0.74) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.74 / sat);
	}
	return clamp(c, vec3(0.0), vec3(0.84));
}

void vertex() {
	v_local_pos = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_vert_col = COLOR.rgb;
	v_mat_tag = COLOR.a;
}

void fragment() {
	if (roof_alpha < 0.99) {
		vec2 p = floor(FRAGCOORD.xy);
		float bayer = fract(dot(p, vec2(0.375, 0.125)) + p.x * p.y * 0.25);
		if (roof_alpha < bayer) {
			discard;
		}
	}
	float is_glow = step(0.96, v_mat_tag);
	float is_roof_tile = step(0.83, v_mat_tag) * (1.0 - step(0.87, v_mat_tag));

	float n1 = value_noise(v_world_pos.xz * 2.4 + vec2(v_world_pos.y * 1.9));
	float n2 = value_noise(v_world_pos.xz * 8.2 - vec2(v_world_pos.y * 5.1));
	float grain = 0.89 + 0.18 * (n1 * 0.62 + n2 * 0.38);

	vec3 col = v_vert_col * tint_color.rgb * grain;

	// Song-Ming curved clay tile ridges & horizontal overlapping course lines (黛瓦沟垄与叠瓦纹)
	if (is_roof_tile > 0.5) {
		float ridge = 0.5 + 0.5 * cos(v_local_pos.x * 26.0);
		float course = smoothstep(0.0, 0.18, fract(UV.y * 11.0));
		col *= mix(0.74, 1.12, ridge * 0.68 + course * 0.32);
		col = mix(col, vec3(0.18, 0.27, 0.24), (1.0 - ridge) * n1 * 0.24);
	}

	// Ground contact AO & rain-moss weathering skirt along base of walls/pillars/rocks
	float h = max(0.0, v_world_pos.y);
	float contact_ao = mix(0.48, 1.0, smoothstep(0.0, 0.62, h));
	float moss_mask = (1.0 - smoothstep(0.04, moss_height + n1 * 0.42, h)) * moss_strength * (1.0 - is_glow);
	vec3 moss_col = vec3(0.16, 0.26, 0.21);

	col *= contact_ao;
	col = mix(col, moss_col, moss_mask * 0.62);

	ALBEDO = clamp_mineral(col);
	ROUGHNESS = mix(0.86, 0.68, is_roof_tile);
	SPECULAR = 0.10;
	EMISSION = clamp_mineral(v_vert_col * is_glow * 0.36);
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float cel = smoothstep(-0.08, 0.14, ndotl);
		vec3 shade_col = vec3(0.58, 0.66, 0.72);
		vec3 lit = mix(shade_col * 0.48, vec3(0.96), cel);
		DIFFUSE_LIGHT += (LIGHT_COLOR * 0.34) * lit * ATTENUATION;
	} else {
		float falloff = ATTENUATION * (0.35 + 0.65 * max(0.0, ndotl));
		DIFFUSE_LIGHT += min((LIGHT_COLOR * 0.22) * 0.95, vec3(0.95, 0.68, 0.55)) * falloff;
	}
}
