shader_type sky;

uniform sampler2D night_map : source_color, filter_linear;
uniform sampler2D day_map : source_color, filter_linear;
uniform float daylight : hint_range(0.0, 1.0) = 0.0;
uniform float moon_strength : hint_range(0.0, 1.0) = 1.0;
uniform float lightning : hint_range(0.0, 1.0) = 0.0;
uniform vec3 moon_direction = vec3(0.2, 0.45, -0.87);

void sky() {
	vec3 color = mix(texture(night_map, SKY_COORDS).rgb, texture(day_map, SKY_COORDS).rgb, daylight);
	float facing = dot(normalize(moon_direction), EYEDIR);
	float disk = smoothstep(0.99976, 0.99983, facing);
	float halo = pow(clamp(facing, 0.0, 1.0), 410.0) * 0.19;
	vec3 offset = EYEDIR - moon_direction;
	float detail = sin(offset.x * 320.0 + sin(offset.y * 219.0) * 1.7) * 0.09
		+ sin(offset.z * 678.0 - offset.y * 339.0) * 0.045
		+ sin(offset.y * 127.0 + offset.x * 187.0) * 0.12;
	color += vec3(0.68, 0.79, 0.97) * moon_strength * (halo + disk * (0.78 + detail));
	float flash_glow = min(lightning, 1.15);
	color += vec3(0.28, 0.39, 0.64) * flash_glow * (0.30 + 0.70 * smoothstep(-0.05, 0.55, EYEDIR.y));
	COLOR = color;
}
