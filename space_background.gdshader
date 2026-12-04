shader_type canvas_item;
render_mode unshaded;

// Camera drift in screen units; the far layers move less than the near ones.
uniform vec2 drift = vec2(0.0);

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

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 screen = vec2((UV.x - 0.5) * aspect, UV.y);
	vec2 far = screen + drift * 0.015;
	vec2 near = screen + drift * 0.04;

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
	COLOR = vec4(color, 1.0);
}
