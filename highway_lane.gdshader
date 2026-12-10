shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

// Highway lane band on the flight plane, below the ships: a faint glowing
// floor with diffuse edges, with slow shimmering filaments. Two waves
// run against each other, so the band shimmers without pointing one way.
// Mesh: plane, local X across the lane, local Z along it (centre at 0).
uniform vec4 lane_color : source_color = vec4(0.35, 0.74, 1.0, 1.0);
uniform float half_width = 92.0;
uniform float half_length = 6000.0;
// Fade-in at both ends, in metres, so the band starts inside the end rings.
uniform float end_fade = 260.0;
uniform float strength = 1.0;
varying vec2 lane;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	lane = VERTEX.xz;
}

void fragment() {
	float across = abs(lane.x) / half_width;  // 0 centre, 1 at the lane edge
	float along = lane.y;
	// Feather the outer light into space before the edge of the lane mesh.
	float mist = noise(vec2(lane.x * 0.045, along * 0.021 - TIME * 0.12));
	float edge_distance = across + (mist - 0.5) * 0.18;
	float inside = 1.0 - smoothstep(0.68, 1.36, edge_distance);
	float edge_haze = smoothstep(0.48, 0.95, edge_distance) * mix(0.035, 0.14, mist);
	float floor_fill = 0.04 + edge_haze;
	// Shimmer: long thin filaments drifting both ways, warped by noise.
	float warp = noise(vec2(lane.x * 0.025, along * 0.004 + TIME * 0.15)) * 6.0;
	float filament_a = pow(0.5 + 0.5 * sin(lane.x * 0.11 + warp + sin(along * 0.003 - TIME * 0.7) * 2.0), 18.0);
	float filament_b = pow(0.5 + 0.5 * sin(lane.x * 0.07 - warp * 0.8 + sin(along * 0.002 + TIME * 0.5) * 2.5), 22.0);
	float flicker = noise(vec2(along * 0.01 - TIME * 1.3, lane.x * 0.05)) * noise(vec2(along * 0.012 + TIME * 1.1, lane.x * 0.04 + 7.0));
	float shimmer = (filament_a + filament_b) * (0.15 + 0.85 * flicker) * 0.2;
	float ends = smoothstep(half_length, half_length - end_fade, abs(along));
	vec3 color = lane_color.rgb * (floor_fill + shimmer) * inside;
	color += vec3(0.80, 0.94, 1.0) * shimmer * flicker * 0.3 * inside;
	ALBEDO = color * ends * strength;
}
