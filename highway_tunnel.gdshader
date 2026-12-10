shader_type canvas_item;
render_mode blend_add, unshaded;

// Highway tunnel seen from the travel camera: light streaks race outward from
// the vanishing point, a violet vortex swirls round the lane, and every ring
// passed sends a shock ring across the screen.
uniform vec2 vanishing = vec2(0.5, 0.4);
uniform float aspect = 1.7778;
uniform float amount = 0.0;
uniform float travel = 0.0;
uniform float burst = 0.0;
uniform float ring_pulse = 0.0;
uniform vec2 ship_screen = vec2(0.5, 0.8);

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n = i.x + i.y * 57.0;
	return mix(mix(hash(n), hash(n + 1.0), f.x), mix(hash(n + 57.0), hash(n + 58.0), f.x), f.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float weight = 0.5;
	for (int octave = 0; octave < 4; octave++) {
		value += weight * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		weight *= 0.5;
	}
	return value;
}

void fragment() {
	vec2 p = (UV - vanishing) * vec2(aspect, 1.0);
	float r = max(length(p), 1e-4);
	vec2 dir = p / r;
	float depth = log(r);

	// Streaks: thin angular lanes, dashed along the radius, sliding outward.
	float turn = atan(p.y, p.x) / 6.2831853 + 0.5;
	float lanes = 72.0;
	float id = floor(turn * lanes);
	float across = abs(fract(turn * lanes) - 0.5) * 2.0;
	float seed = hash(id);
	float dash = fract(depth * (0.9 + hash(id + 31.0)) - travel * (0.7 + seed) + seed * 9.0);
	float streak = pow(1.0 - across, 3.0) * smoothstep(0.0, 0.08, dash) * smoothstep(0.85, 0.35, dash);
	streak *= step(0.5, seed) * smoothstep(0.12, 0.7, r) * (0.45 + 0.55 * hash(id + 7.0));
	// Keep the ship itself clear of streaks.
	float to_ship = length((UV - ship_screen) * vec2(aspect, 1.0));
	streak *= smoothstep(0.1, 0.22, to_ship);

	// Vortex wall: noise on the view direction, twisted with depth.
	float twist = depth * 1.8 + TIME * 0.35;
	vec2 swirl = vec2(dir.x * cos(twist) - dir.y * sin(twist), dir.x * sin(twist) + dir.y * cos(twist));
	float cloud = fbm(swirl * 2.2 + vec2(depth * 1.4 - travel * 0.25, 0.0));
	float wall = smoothstep(0.12, 0.42, r) * smoothstep(0.38, 0.8, cloud);
	float mouth = exp(-pow((r - 0.3) / 0.07, 2.0)) * (0.4 + 0.6 * cloud);
	float core = exp(-r * r / 0.004);

	vec3 violet = vec3(0.46, 0.30, 1.0);
	vec3 blue = vec3(0.30, 0.52, 1.0);
	vec3 white = vec3(0.92, 0.9, 1.0);
	vec3 color = mix(blue, violet, cloud) * wall * 0.42;
	color += mix(violet, white, cloud) * mouth * 0.32;
	color += white * streak * 0.75;
	color += white * core * 0.25;

	// Ring passed: a shock ring sweeps outward. Entry: a white-violet flash.
	float shock = 0.12 + (1.0 - ring_pulse) * 1.3;
	color += mix(violet, white, 0.5) * exp(-pow((r - shock) / 0.035, 2.0)) * ring_pulse * 0.55;
	vec3 flash = mix(white, violet, smoothstep(0.0, 1.0, r)) * burst * (0.3 + 0.7 * exp(-r * 2.5));

	COLOR = vec4(color * amount * 0.38 + flash * 0.40, 1.0);
}
