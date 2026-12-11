shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform sampler2D needles_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D earth_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ground_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D road_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D road_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 edge_fog_color : source_color = vec3(0.09, 0.14, 0.18);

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

float fbm2(vec2 p) {
	float v = value_noise(p) * 0.68;
	v += value_noise(p * 2.17 + vec2(7.4, 3.1)) * 0.32;
	return v;
}

vec2 rot_uv(vec2 uv, float angle) {
	float s = sin(angle);
	float c = cos(angle);
	return mat2(vec2(c, -s), vec2(s, c)) * uv;
}

void fragment() {
	vec2 warp = vec2(value_noise(UV * 0.19), value_noise(UV * 0.19 + vec2(13.7, 8.2))) * 0.55;
	float macro = fbm2(UV * 0.17 + warp);
	float micro = fbm2(UV * 0.85 - warp * 0.6);
	float detail = value_noise(UV * 3.4);

	vec2 uv_litter_a = UV * 0.62;
	vec2 uv_litter_b = rot_uv(UV, 0.72) * 0.36 + vec2(0.31, 0.67);
	vec2 uv_soil_a = rot_uv(UV, -0.45) * 0.54 + vec2(0.14, 0.18);
	vec2 uv_soil_b = rot_uv(UV, 1.18) * 1.15 + vec2(0.52, 0.29);

	vec3 litter_a = texture(needles_map, uv_litter_a).rgb;
	vec3 litter_b = texture(needles_map, uv_litter_b).rgb;
	vec3 dirt_a = texture(earth_map, uv_soil_a).rgb;
	vec3 dirt_b = texture(earth_map, uv_soil_b).rgb;

	vec3 litter = mix(litter_a, litter_b, smoothstep(0.32, 0.74, macro));
	// Rich Kerala red-ochre laterite earth (Chengaallu soil) and mossy tropical humus
	vec3 laterite_earth = mix(dirt_a, dirt_b, 0.45) * vec3(1.18, 0.66, 0.44);
	float hollow_wet = smoothstep(0.42, 0.80, COLOR.g * 0.78 + (1.0 - macro) * 0.35);
	float trail = COLOR.a;
	float dirt_mix = clamp(max(trail * 0.94, hollow_wet * 0.68 + (micro - 0.5) * 0.25), 0.0, 1.0);

	vec3 tropical_moss = mix(vec3(0.56, 0.84, 0.42), vec3(1.14, 0.74, 0.48), trail);
	vec3 ground = mix(litter * tropical_moss, laterite_earth * vec3(1.08, 0.92, 0.80), dirt_mix);
	float ao = mix(0.78, 1.12, COLOR.r) * mix(0.86, 1.12, detail);
	float soil_wetness = clamp(hollow_wet * 0.72 + trail * 0.32 * (1.0 - detail * 0.4), 0.0, 0.85);
	vec3 soil_albedo = ground * ao * mix(1.18, 0.84, soil_wetness * 0.55);

	// Crisp normal relief for laterite earth and tropical litter.
	vec3 n_a = texture(ground_normal, uv_litter_a).rgb;
	vec3 n_b = texture(ground_normal, uv_soil_b).rgb;
	vec3 soil_norm = mix(n_a, n_b, 0.42);

	// Wet monsoon Kerala asphalt road with red laterite mud shoulders and white-yellow lane markings.
	float road_mask = COLOR.b;
	float gravel_band = smoothstep(0.04, 0.24, road_mask) * (1.0 - smoothstep(0.32, 0.44, road_mask));
	float asphalt_mask = smoothstep(0.32, 0.42, road_mask);
	vec3 road_tex = texture(road_map, UV * 0.48).rgb;
	vec3 gravel_col = mix(laterite_earth * 1.04, road_tex * vec3(0.68, 0.42, 0.30), 0.48) * mix(0.88, 1.12, detail);
	vec3 asphalt_col = road_tex * vec3(0.22, 0.23, 0.25) * mix(0.86, 1.10, micro);
	float dash = step(0.45, fract((UV.x + UV.y) * 0.16));
	float stripe = smoothstep(0.945, 0.985, road_mask) * dash * smoothstep(0.30, 0.72, micro);
	asphalt_col = mix(asphalt_col, vec3(0.82, 0.76, 0.54), stripe * 0.82);
	vec3 road_norm_sample = texture(road_normal, UV * 0.55).rgb;

	vec3 surface_albedo = mix(soil_albedo, gravel_col, gravel_band);
	surface_albedo = mix(surface_albedo, asphalt_col, asphalt_mask);
	vec3 surface_norm = mix(soil_norm, road_norm_sample, clamp(asphalt_mask * 0.9 + gravel_band * 0.5, 0.0, 1.0));
	float road_puddle = smoothstep(0.45, 0.78, fbm2(UV * 0.28 + vec2(3.2, -7.1)));
	float final_rough = mix(mix(0.92, 0.34, soil_wetness), mix(0.58, 0.22, road_puddle), asphalt_mask);
	float final_spec = mix(mix(0.18, 0.56, soil_wetness), mix(0.42, 0.72, road_puddle), asphalt_mask);

	// Far outer horizon fog fade matching 10x expanded territory bounds.
	float edge_x = smoothstep(392.0, 510.0, abs(UV.x));
	float edge_n = smoothstep(-572.0, -690.0, UV.y);
	float edge_s = smoothstep(82.0, 200.0, UV.y);
	float edge_fade = clamp(max(edge_x, max(edge_n, edge_s)), 0.0, 1.0);

	ALBEDO = mix(surface_albedo, edge_fog_color, edge_fade * 0.92);
	EMISSION = edge_fog_color * edge_fade * 0.35;
	NORMAL_MAP = mix(surface_norm, vec3(0.5, 0.5, 1.0), edge_fade);
	NORMAL_MAP_DEPTH = mix(1.28, 0.95, asphalt_mask) * (1.0 - edge_fade);
	ROUGHNESS = mix(final_rough, 0.98, edge_fade);
	SPECULAR = mix(final_spec, 0.0, edge_fade);
}
