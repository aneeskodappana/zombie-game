shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform float wind_strength : hint_range(0.0, 0.25) = 0.065;
uniform float wind_speed : hint_range(0.0, 5.0) = 1.75;

varying vec3 v_tint;
varying float v_height;

void vertex() {
	v_tint = COLOR.rgb;
	v_height = clamp(UV.y, 0.0, 1.0);
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = TIME * wind_speed + world_origin.x * 0.38 + world_origin.z * 0.31;
	float gust = sin(phase) * 0.65 + sin(phase * 2.17 + world_origin.z * 0.72) * 0.35;
	float bend = v_height * v_height * wind_strength;
	VERTEX.x += gust * bend;
	VERTEX.z += cos(phase * 0.91 + 0.85) * bend * 0.58;
}

void fragment() {
	vec3 root_col = vec3(0.06, 0.15, 0.04);
	vec3 mid_col = vec3(0.16, 0.34, 0.09);
	vec3 tip_col = vec3(0.34, 0.52, 0.16);
	vec3 base_col = mix(root_col, mid_col, smoothstep(0.0, 0.48, v_height));
	base_col = mix(base_col, tip_col, smoothstep(0.45, 1.0, v_height));
	ALBEDO = base_col * v_tint * 1.42;
	ROUGHNESS = mix(0.88, 0.68, v_height);
	SPECULAR = 0.22;
	BACKLIGHT = vec3(0.18, 0.30, 0.08) * v_height;
}
