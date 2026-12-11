shader_type sky;

// Lighting-only sky: never drawn (the visible backdrop is the canvas shader
// space_background.gdshader), but it feeds ambient light and hull reflections.
// Same palette as the backdrop, laid out in world directions so reflections
// shift as a ship turns. North (-Z) holds the violet relay nebula.

// Where the mood lights come from (flight.gd add_mood_lights), so the
// brightest reflections line up with the lit hull faces.
uniform vec3 key_from = vec3(-0.243, 0.819, 0.520);
uniform vec3 key_color : source_color = vec3(0.83, 0.89, 1.0);
uniform vec3 rim_from = vec3(0.321, 0.342, -0.883);
uniform vec3 rim_color : source_color = vec3(0.24, 0.49, 1.0);

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(cell), hash(cell + vec3(1, 0, 0)), f.x),
			mix(hash(cell + vec3(0, 1, 0)), hash(cell + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(cell + vec3(0, 0, 1)), hash(cell + vec3(1, 0, 1)), f.x),
			mix(hash(cell + vec3(0, 1, 1)), hash(cell + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float sum = 0.0;
	float amplitude = 0.5;
	for (int octave = 0; octave < 5; octave++) {
		sum += noise(p) * amplitude;
		p = p * 2.03 + vec3(17.0, 3.1, 9.4);
		amplitude *= 0.5;
	}
	return sum;
}

void sky() {
	vec3 dir = EYEDIR;
	vec3 color = vec3(0.012, 0.018, 0.034);

	// Blue gas clouds with dark dust lanes, like the backdrop.
	vec3 p = dir * 2.6;
	vec3 warp = vec3(fbm(p + 1.7), fbm(p + 8.3), fbm(p + 4.1));
	float gas = fbm(p + warp * 2.0);
	float cloud = smoothstep(0.35, 0.8, gas);
	float dust = smoothstep(0.5, 0.78, fbm(p * 2.2 - warp + 40.0));
	color += vec3(0.11, 0.15, 0.25) * cloud * (1.0 - dust * 0.6);

	// Violet relay nebula due north, just above the flight plane.
	float north = max(dot(dir, normalize(vec3(0.0, 0.11, -1.0))), 0.0);
	color += vec3(0.20, 0.17, 0.48) * pow(north, 6.0) * (0.6 + cloud);

	// Soft lobes where the key and rim lights sit.
	color += key_color * pow(max(dot(dir, normalize(key_from)), 0.0), 10.0) * 0.32;
	color += rim_color * pow(max(dot(dir, normalize(rim_from)), 0.0), 8.0) * 0.30;

	COLOR = color;
}
