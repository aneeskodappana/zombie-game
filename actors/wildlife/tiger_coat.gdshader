shader_type spatial;
render_mode cull_disabled, diffuse_burley;

varying vec3 rest_pos;

float hash31(vec3 p) {
	p = fract(p * vec3(127.1, 311.7, 74.7));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float value_noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);
	return mix(mix(nx00, nx10, f.y), mix(nx01, nx11, f.y), f.z);
}

float fbm3(vec3 p) {
	float v = value_noise3(p) * 0.65;
	v += value_noise3(p * 2.13 + vec3(5.3, 1.7, 9.1)) * 0.35;
	return v;
}

void vertex() {
	rest_pos = vec3(COLOR.r - 0.5, COLOR.g, (COLOR.b - 0.5) * 2.0);
}

void fragment() {
	float x = rest_pos.x;
	float y = rest_pos.y;
	float z = rest_pos.z;

	// Centerline shifts gently from torso (~+0.025) to head (~-0.01).
	float x_mid = mix(0.025, -0.010, smoothstep(0.18, 0.38, z));
	float cx = x - x_mid;

	float fur_fine = value_noise3(vec3(cx * 110.0, y * 95.0, z * 45.0));
	float fur_med = fbm3(vec3(cx * 24.0, y * 22.0, z * 16.0));
	float fur_edge = (fur_med - 0.5) * 0.055;

	// Base Bengal/Siberian tiger tawny-orange fur with richer spine and warmer flanks.
	vec3 col_spine = vec3(0.56, 0.19, 0.035);
	vec3 col_orange = vec3(0.77, 0.31, 0.060);
	vec3 col_flank = vec3(0.84, 0.40, 0.105);
	float back_t = smoothstep(0.36, 0.60, y + fur_edge * 0.6);
	vec3 base_coat = mix(col_flank, col_orange, smoothstep(0.28, 0.44, y));
	base_coat = mix(base_coat, col_spine, back_t * smoothstep(0.14, 0.02, abs(cx)));

	// Cream-white underbelly, chest bib, inner legs, chin, and cheek ruff.
	float belly_mask = smoothstep(0.33, 0.21, y + fur_edge) * smoothstep(0.26, -0.22, z) * smoothstep(-0.36, -0.22, z);
	float chest_mask = smoothstep(0.12, 0.28, z) * smoothstep(0.49, 0.34, y + fur_edge) * smoothstep(0.105, 0.035, abs(cx));
	float inner_leg = smoothstep(0.31, 0.15, y + fur_edge) * smoothstep(0.068, 0.022, abs(cx));
	float paw_tips = smoothstep(0.065, 0.02, y + fur_edge * 0.3);
	float cheek_chin = smoothstep(0.32, 0.40, z) * smoothstep(0.60, 0.49, y + fur_edge) * smoothstep(0.015, 0.085, abs(cx) + max(0.0, 0.54 - y) * 0.7);
	float white_mask = clamp(max(max(belly_mask, chest_mask), max(max(inner_leg, paw_tips * 0.75), cheek_chin)), 0.0, 1.0);

	vec3 col_cream = vec3(0.87, 0.82, 0.73);
	vec3 fur_col = mix(base_coat, col_cream, white_mask);

	// Swept organic tiger stripes along body flanks, legs, tail, and forehead.
	float stripe_warp = (fbm3(vec3(cx * 7.5, y * 6.5, z * 5.0)) - 0.5) * 0.075;
	float z_swept = z + stripe_warp - (0.58 - y) * 0.11;
	float body_wave = sin(z_swept * 56.0 + sin(y * 13.0) * 0.65);
	float fork_mod = (value_noise3(vec3(cx * 12.0, y * 10.0, z * 16.0)) - 0.5) * 0.42;
	float body_region = smoothstep(0.05, 0.14, y) * smoothstep(0.36, 0.24, z) * smoothstep(-0.39, -0.30, z);
	float body_stripes = smoothstep(0.34, 0.60, body_wave + fork_mod) * body_region * (1.0 - white_mask * 0.90);

	// Leg bands on outer limbs.
	float leg_wave = sin((y + z * 0.24 + fur_edge * 0.7) * 52.0);
	float leg_region = smoothstep(0.32, 0.22, y) * smoothstep(0.05, 0.10, y);
	float leg_stripes = smoothstep(0.42, 0.68, leg_wave + fork_mod * 0.5) * leg_region * (1.0 - white_mask * 0.85);

	// Tail rings and dark tail tip.
	float tail_region = smoothstep(-0.32, -0.39, z) * smoothstep(0.28, 0.36, y);
	float tail_rings = smoothstep(0.24, 0.54, sin((z + fur_edge * 0.4) * 60.0)) * tail_region;
	float tail_tip = smoothstep(-0.47, -0.53, z) * tail_region;

	// Forehead & cheek tiger markings.
	float head_region = smoothstep(0.26, 0.34, z) * smoothstep(0.55, 0.62, y);
	float brow_bars = smoothstep(0.40, 0.66, sin((y * 1.15 - abs(cx) * 0.55 + fur_edge * 0.4) * 76.0)) * head_region * smoothstep(0.11, 0.04, abs(cx));
	float cheek_bars = smoothstep(0.45, 0.70, sin((y * 0.8 + z * 0.9) * 65.0)) * smoothstep(0.31, 0.38, z) * smoothstep(0.61, 0.54, y) * smoothstep(0.04, 0.08, abs(cx));

	float stripe_mask = clamp(max(max(body_stripes, leg_stripes), max(max(tail_rings, tail_tip), max(brow_bars, cheek_bars))), 0.0, 1.0);
	vec3 col_stripe = vec3(0.055, 0.042, 0.038);
	fur_col = mix(fur_col, col_stripe, stripe_mask * 0.94);

	// Black ear backs with classic white tiger ear-spots.
	float ear_region = smoothstep(0.66, 0.70, y) * smoothstep(0.03, 0.055, abs(cx)) * smoothstep(0.41, 0.36, z);
	float ear_spot = smoothstep(0.034, 0.015, length(vec2(abs(cx) - 0.078, (y - 0.725) * 1.15))) * smoothstep(0.37, 0.32, z);
	fur_col = mix(fur_col, col_stripe, ear_region * 0.92);
	fur_col = mix(fur_col, col_cream, ear_region * ear_spot * 0.95);

	// Dark nose leather on snout tip.
	float nose_mask = smoothstep(0.445, 0.475, z) * smoothstep(0.515, 0.545, y) * smoothstep(0.605, 0.575, y) * smoothstep(0.032, 0.016, abs(cx));
	fur_col = mix(fur_col, vec3(0.24, 0.12, 0.11), nose_mask * 0.90);

	// Subtle amber-gold eyes with dark rims.
	float eye_dist = length(vec2((abs(cx) - 0.046) * 1.1, (y - 0.635) * 1.35)) + max(0.0, 0.40 - z) * 2.0;
	float eye_rim = smoothstep(0.024, 0.015, eye_dist);
	float eye_iris = smoothstep(0.014, 0.008, eye_dist);
	float eye_pupil = smoothstep(0.007, 0.003, eye_dist);
	fur_col = mix(fur_col, vec3(0.03, 0.025, 0.02), eye_rim);
	fur_col = mix(fur_col, vec3(0.84, 0.58, 0.14), eye_iris);
	fur_col = mix(fur_col, vec3(0.02, 0.02, 0.02), eye_pupil);

	// Micro fur strand variation so coat reads tactile under forest moonlight and flashlight.
	float fur_shade = mix(0.86, 1.14, fur_fine * 0.65 + fur_med * 0.35);
	ALBEDO = clamp(fur_col * fur_shade, vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(0.84, 0.93, fur_fine) * (1.0 - eye_iris * 0.72);
	SPECULAR = mix(0.22, 0.75, eye_iris);
}
