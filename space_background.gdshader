shader_type canvas_item;
render_mode unshaded;

uniform vec2 flight_offset;

float hash(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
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
	vec2 point = vec2((UV.x - 0.5) * aspect, UV.y);
	vec3 color = mix(vec3(0.018, 0.034, 0.068), vec3(0.027, 0.060, 0.115), UV.x);
	float far_stars = star_field(point + flight_offset * 0.0045, 36.0, 0.065);
	float near_stars = star_field(point + flight_offset * 0.010, 15.0, 0.065);
	color += far_stars * vec3(0.30, 0.40, 0.54);
	color += near_stars * vec3(0.68, 0.81, 0.94);

	// The planet's centre sits just outside the right edge at the start.
	vec2 planet_center = vec2(aspect * 0.5 + 0.19, 0.67);
	vec2 disk = (point - planet_center + flight_offset * 0.0032) / 0.67;
	float radius = length(disk);
	float halo = exp(-max(radius - 1.0, 0.0) * 56.0);
	color += halo * vec3(0.035, 0.16, 0.24) * smoothstep(0.2, 0.95, -disk.x);
	if (radius < 1.0) {
		float depth = sqrt(1.0 - radius * radius);
		vec3 normal = vec3(disk.x, -disk.y, depth);
		float sun = max(dot(normal, normalize(vec3(-0.8, 0.53, -0.26))), 0.0);
		float latitude = disk.y + 0.23 * disk.x;
		float clouds = 0.5 + 0.5 * sin(latitude * 63.0 + sin(disk.x * 9.0 + depth * 7.0) * 2.2);
		float bands = 0.5 + 0.5 * sin(latitude * 23.0 + depth * 2.1);
		vec3 surface = mix(vec3(0.035, 0.095, 0.16), vec3(0.19, 0.39, 0.49), bands * 0.6 + clouds * 0.4);
		vec3 planet = surface * (0.15 + sun * 0.86);
		planet += pow(1.0 - depth, 3.0) * (sun + 0.12) * vec3(0.11, 0.38, 0.51);
		color = mix(planet, color, smoothstep(0.994, 1.0, radius));
	}
	COLOR = vec4(color, 1.0);
}
