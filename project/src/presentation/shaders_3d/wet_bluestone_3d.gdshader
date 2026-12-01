shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec4 stone_light : source_color = vec4(0.33, 0.39, 0.40, 1.0);
uniform vec4 stone_dark : source_color = vec4(0.19, 0.24, 0.26, 1.0);
uniform vec4 moss_col : source_color = vec4(0.17, 0.28, 0.22, 1.0);
uniform float tile_scale = 0.92;
uniform float wetness : hint_range(0.0, 1.0) = 0.72;
uniform float anim_time = 0.0;

varying vec3 v_wpos;
varying vec3 v_vcol;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	float n = hash21(p);
	return vec2(n, hash21(p + n + 17.3));
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

// Voronoi irregular hand-laid ancient flagstones (eliminates ruler-straight graph-paper grid!)
vec2 voronoi_stone(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	vec2 mg = vec2(0.0);
	vec2 mr = vec2(0.0);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = 0.22 + 0.56 * hash22(n + g);
			vec2 r = g + o - f;
			// Slightly elongated stone aspect ratio
			float d = dot(r * vec2(0.85, 1.15), r * vec2(0.85, 1.15));
			if (d < md) {
				md = d;
				mr = r;
				mg = g;
			}
		}
	}
	float md2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 o = 0.22 + 0.56 * hash22(n + g);
			vec2 r = g + o - f;
			if (dot(mr - r, mr - r) > 0.0001) {
				md2 = min(md2, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}
	return vec2(md2, hash21(n + mg));
}

vec3 clamp_mineral(vec3 c) {
	float cmax = max(c.r, max(c.g, c.b));
	float cmin = min(c.r, min(c.g, c.b));
	float sat = (cmax > 0.001) ? ((cmax - cmin) / cmax) : 0.0;
	if (cmax > 0.82) {
		c *= 0.82 / cmax;
	}
	if (sat > 0.72) {
		float gray = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(gray), c, 0.72 / sat);
	}
	return clamp(c, vec3(0.0), vec3(0.82));
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_vcol = COLOR.rgb;
}

void fragment() {
	float road_w = clamp(v_vcol.r, 0.0, 1.0);
	float moss_bias = clamp(v_vcol.g, 0.0, 1.0);

	float macro = vnoise(v_wpos.xz * 0.24);
	float mid_n = vnoise(v_wpos.xz * 0.95 + vec2(4.2, 1.7));
	float micro = vnoise(v_wpos.xz * 3.6);

	// Hand-laid irregular Song-Ming flagstones with mossy mortar joints!
	vec2 warp_uv = v_wpos.xz * tile_scale + vec2(mid_n - 0.5) * 0.22;
	vec2 vor = voronoi_stone(warp_uv);
	float joint_mask = smoothstep(0.025, 0.095, vor.x);
	float slab_id = vor.y;

	float puddle = smoothstep(0.50, 0.72, vnoise(v_wpos.xz * 0.48 + vec2(3.1, 7.4))) * wetness * road_w;

	vec2 rcell = floor(v_wpos.xz * 1.35);
	vec2 rf = fract(v_wpos.xz * 1.35) - 0.5;
	float phase = fract(anim_time * 0.85 + hash21(rcell));
	float ring = smoothstep(0.038, 0.0, abs(length(rf) - phase * 0.42)) * (1.0 - phase) * puddle;

	vec3 slab_col = mix(stone_dark.rgb, stone_light.rgb, 0.24 + 0.52 * slab_id + 0.24 * micro);
	vec3 mortar_col = mix(stone_dark.rgb * 0.58, moss_col.rgb * 0.78, smoothstep(0.35, 0.80, mid_n + (1.0 - road_w) * 0.5));
	slab_col = mix(mortar_col, slab_col, joint_mask);

	// Rich layered mossy meadow & roadside stone-curb transition
	vec3 meadow_dark = moss_col.rgb * 0.68;
	vec3 meadow_light = vec3(0.24, 0.36, 0.28);
	vec3 meadow_col = mix(meadow_dark, meadow_light, macro * 0.58 + mid_n * 0.28 + micro * 0.14);

	float edge_band = road_w + (mid_n - 0.5) * 0.34 + (micro - 0.5) * 0.14;
	float soft_road = smoothstep(0.24, 0.74, edge_band);
	float curb_ao = 1.0 - 0.22 * exp(-pow((edge_band - 0.48) * 6.0, 2.0));

	vec3 col = mix(meadow_col, slab_col, soft_road) * curb_ao;
	col = mix(col, moss_col.rgb * 0.82, moss_bias * 0.25 * (1.0 - soft_road));

	vec3 sky_refl = vec3(0.42, 0.46, 0.47);
	col = mix(col, sky_refl, puddle * 0.24 + ring * 0.22);

	ALBEDO = clamp_mineral(col);
	ROUGHNESS = mix(0.88, 0.20, puddle);
	SPECULAR = mix(0.10, 0.52, puddle);
}

void light() {
	float ndotl = max(0.0, dot(NORMAL, LIGHT));
	if (LIGHT_IS_DIRECTIONAL) {
		float cel = smoothstep(0.04, 0.26, ndotl);
		vec3 half_v = normalize(LIGHT + VIEW);
		float spec = pow(max(0.0, dot(NORMAL, half_v)), 24.0) * (1.0 - ROUGHNESS) * 0.09;
		DIFFUSE_LIGHT += (LIGHT_COLOR * 0.34) * (0.44 + 0.56 * cel) * ATTENUATION;
		SPECULAR_LIGHT += clamp_mineral((LIGHT_COLOR * 0.34) * spec * ATTENUATION);
	} else {
		float falloff = pow(ATTENUATION, 0.65) * (0.42 + 0.58 * ndotl);
		vec3 norm_l = LIGHT_COLOR * 0.22;
		DIFFUSE_LIGHT += min(norm_l * 1.15, vec3(1.10, 0.72, 0.55)) * falloff;
		if (LIGHT_COLOR.r > LIGHT_COLOR.b * 1.25) {
			SPECULAR_LIGHT += clamp_mineral(min(norm_l * 0.42, vec3(0.30, 0.16, 0.03)) * falloff);
		}
	}
}
