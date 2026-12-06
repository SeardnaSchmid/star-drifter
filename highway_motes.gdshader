shader_type canvas_item;
render_mode blend_add, unshaded;
// Near motes for the top-down travel view: a sparse layer that slides faster
// than the flight plane (drift, in pixels) and smears along its motion.

uniform vec2 drift = vec2(0.0);
uniform vec2 smear = vec2(0.0);
uniform float amount = 0.0;
uniform vec2 size = vec2(1280.0, 720.0);
const float CELL = 150.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float segment(vec2 p, vec2 a, vec2 b) {
	vec2 ab = b - a;
	float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
	return length(p - a - ab * t);
}

void fragment() {
	// Motes trail the screen motion, so they move opposite to drift.
	vec2 p = UV * size + drift;  // pixels, y down like unproject_position
	vec2 cell = floor(p / CELL);
	float light = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 c = cell + vec2(float(x), float(y));
			float seed = hash(c);
			if (seed < 0.72) {
				continue;
			}
			vec2 centre = (c + vec2(hash(c + 3.1), hash(c + 7.7))) * CELL;
			float radius = mix(1.1, 2.4, hash(c + 1.3));
			float d = segment(p, centre, centre + smear);
			float fade = 1.0 / (1.0 + length(smear) / 12.0);
			light += smoothstep(radius + 1.2, 0.0, d) * mix(0.35, 1.0, fade) * mix(0.4, 1.0, hash(c + 9.2));
		}
	}
	COLOR = vec4(vec3(0.72, 0.84, 1.0) * light * amount * 0.55, 1.0);
}
