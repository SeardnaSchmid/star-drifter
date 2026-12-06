shader_type canvas_item;
render_mode unshaded;

// Camera drift in screen units; the far layers move less than the near ones.
uniform vec2 drift = vec2(0.0);
// Travel view (0 = top-down, 1 = chase camera behind the ship). The far vista
// is fixed to world directions: yaw 0 looks north along the relay highway.
uniform float vista = 0.0;
uniform float view_yaw = 0.0;
uniform float view_pitch = 0.0;
uniform float tan_half_fov = 0.5;

float hash(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	local = local * local * (3.0 - 2.0 * local);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), local.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), local.x), local.y);
}

const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));

float fbm(vec2 point) {
	float sum = 0.0;
	float amplitude = 0.5;
	for (int octave = 0; octave < 5; octave++) {
		sum += noise(point) * amplitude;
		point = TURN * point * 2.03 + 17.0;
		amplitude *= 0.5;
	}
	return sum;
}

// Thin bright ridges where the noise crosses its midpoint: wispy strands.
float strands(vec2 point) {
	float sum = 0.0;
	float amplitude = 0.55;
	for (int octave = 0; octave < 4; octave++) {
		float ridge = 1.0 - abs(noise(point) * 2.0 - 1.0);
		sum += pow(ridge, 6.0) * amplitude;
		point = TURN * point * 2.1 + 9.0;
		amplitude *= 0.55;
	}
	return sum;
}

float star_field(vec2 point, float spacing, float radius) {
	vec2 grid = point * spacing;
	vec2 cell = floor(grid);
	vec2 center = vec2(hash(cell), hash(cell + 67.0)) * 0.68 + 0.16;
	float distance_to_star = length(fract(grid) - center);
	float size = radius * mix(0.55, 1.0, hash(cell + 23.0));
	return (1.0 - smoothstep(size * 0.30, size, distance_to_star))
		* mix(0.25, 1.0, hash(cell + 11.0));
}

// Direction (yaw left-positive, elevation) of a screen point in the chase view.
vec2 view_direction(vec2 uv, float aspect) {
	float across = (uv.x - 0.5) * aspect * 2.0 * tan_half_fov;
	float up = (0.5 - uv.y) * 2.0 * tan_half_fov;
	return vec2(view_yaw - atan(across), atan(up) - view_pitch);
}

vec3 far_vista(vec2 uv, float aspect) {
	vec2 d = view_direction(uv, aspect);
	vec3 add = vec3(0.0);
	// Faint violet haze along the horizon of the flight plane.
	add += vec3(0.07, 0.06, 0.14) * exp(-abs(d.y - 0.02) * 16.0);
	// Blue-violet nebula straight up the relay highway: long-lived goal of the view.
	vec2 n = vec2(d.x / 0.62, (d.y - 0.11) / 0.24);
	float body = exp(-dot(n, n) * 1.6);
	vec2 q = vec2(d.x * 4.2, d.y * 6.0);
	vec2 w = vec2(fbm(q + 3.7), fbm(q + 11.3));
	float cloud = smoothstep(0.30, 0.85, fbm(q + w * 1.8)) * body;
	float filament = strands(q * 1.4 + w) * body;
	float core = exp(-dot(n * vec2(2.6, 2.2), n * vec2(2.6, 2.2)));
	add += vec3(0.20, 0.17, 0.48) * cloud * 1.4;
	add += vec3(0.42, 0.36, 0.86) * filament * 0.55;
	add += vec3(0.55, 0.50, 0.95) * core * 0.35;
	add += vec3(0.85, 0.82, 1.0) * star_field(q * 0.35, 40.0, 0.05) * body;
	// Ringed gas giant half left, above the horizon.
	vec2 planet = vec2(0.28, 0.15);
	float radius = 0.085;
	vec2 local = (d - planet) / radius;
	float r = length(local);
	if (r < 1.0) {
		float light = clamp(dot(normalize(vec3(local, sqrt(1.0 - r * r))), normalize(vec3(0.55, 0.45, 0.70))), 0.0, 1.0);
		float bands = 0.5 + 0.5 * sin(local.y * 13.0 + fbm(local * 3.0) * 2.5);
		vec3 surface = mix(vec3(0.20, 0.24, 0.42), vec3(0.42, 0.40, 0.62), bands);
		add = mix(add, surface * (0.12 + 0.95 * light), smoothstep(1.0, 0.97, r));
	}
	add += vec3(0.30, 0.40, 0.85) * exp(-max(r - 1.0, 0.0) * 22.0) * step(1.0, r) * 0.35;
	float tilt = local.y + local.x * 0.22;
	float band = abs(length(vec2(local.x, tilt * 4.2)) - 1.7);
	if ((r > 1.0 || tilt < 0.0) && band < 0.22) {
		add += vec3(0.38, 0.36, 0.52) * smoothstep(0.22, 0.04, band) * 0.6;
	}
	return add;
}

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 screen = vec2((UV.x - 0.5) * aspect, UV.y);
	// In the chase view the sky turns with the camera instead of drifting with travel.
	vec2 turn = vec2(-view_yaw, -view_pitch) / (2.0 * tan_half_fov) * vista;
	screen += turn;
	vec2 far = screen + drift * 0.015 * (1.0 - vista);
	vec2 near = screen + drift * 0.04 * (1.0 - vista);

	// Domain-warped gas: large soft clouds, curled by a second noise field.
	vec2 p = near * 1.25;
	vec2 warp = vec2(fbm(p + vec2(1.7, 9.2)), fbm(p + vec2(8.3, 2.8)));
	float gas = fbm(p + warp * 2.4);
	float region = smoothstep(0.22, 0.66, fbm(far * 0.6 + vec2(3.1, 0.4)));
	float cloud = smoothstep(0.32, 0.82, gas) * region;
	// Stretched along one axis so the strands read as long flowing veils.
	vec2 veil = TURN * (p + warp * 2.6);
	float wisps = strands(vec2(veil.x * 0.55, veil.y * 1.3)) * smoothstep(0.2, 0.6, gas) * (0.3 + region);
	// Dark dust lanes cut through the bright parts.
	float dust = smoothstep(0.45, 0.75, fbm(p * 2.3 - warp * 1.8 + 40.0));

	vec3 color = vec3(0.010, 0.014, 0.026);
	color += vec3(0.105, 0.145, 0.245) * cloud;
	color += vec3(0.190, 0.250, 0.360) * wisps * 0.7;
	color *= 1.0 - dust * 0.6;
	color += vec3(0.030, 0.042, 0.075) * region * region;

	// Fine star dust gathers where the gas is densest.
	float cluster = smoothstep(0.55, 0.9, gas * region * 1.4) * (1.0 - dust);
	color += star_field(far + vec2(9.1, 2.3), 140.0, 0.09) * vec3(0.50, 0.60, 0.80) * cluster;
	color += star_field(far, 59.0, 0.057) * vec3(0.24, 0.29, 0.41);
	color += star_field(far + vec2(5.2, 3.8), 23.0, 0.047) * vec3(0.50, 0.59, 0.71);
	color += star_field(near + vec2(1.8, 7.6), 7.0, 0.025) * vec3(0.82, 0.79, 0.70);
	if (vista > 0.0) {
		color = mix(color, color + far_vista(UV, aspect), vista);
	}
	COLOR = vec4(color, 1.0);
}
