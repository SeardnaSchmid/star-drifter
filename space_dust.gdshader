shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, cull_disabled, world_vertex_coords;

// All placement happens here; the CPU only updates these values once a frame.
// INSTANCE_CUSTOM = (tile x, tile z, brightness, parity * 3 + band).
uniform vec3 focus;
uniform vec3 ship;
uniform vec3 direction = vec3(0.0, 0.0, -1.0);
uniform float streak_length = 1.0;
uniform float dot_size = 0.5;
uniform float visibility = 0.0;
uniform float depth = -4.0;
uniform float ring_fade = 0.15;
// Kept low so the dust the hull lit up stands out.
uniform float strength = 0.13;
// Tile edge per (parity, band); weight per parity; ring radius per band (0 = whole view).
uniform float tiles[6];
uniform float weights[2];
uniform float radii[3];

varying float alpha;

void vertex() {
	int id = int(INSTANCE_CUSTOM.w + 0.5);
	int band = id % 3;
	float tile = tiles[id];
	vec2 center = band == 0 ? focus.xz : ship.xz;
	// Wrap the world-fixed mote into the tile around its centre.
	vec2 origin = center - tile * 0.5;
	vec2 at = origin + mod(INSTANCE_CUSTOM.xy * tile - origin, tile);
	float from_ship = length(at - ship.xz);
	float radius = radii[band];
	float ring = radius <= 0.0 ? 1.0 : 1.0 - smoothstep(radius * (1.0 - ring_fade), radius, from_ship);
	alpha = INSTANCE_CUSTOM.z * visibility * weights[id / 3] * ring * strength;
	// Invisible motes collapse to nothing, so they cost no fill.
	float shown = step(0.002, alpha);
	vec3 side = normalize(cross(direction, vec3(0.0, 1.0, 0.0)));
	float width = dot_size * shown;
	// The streak trails ahead of the mote: where the ship saw it a moment ago.
	VERTEX = vec3(at.x, depth, at.y) + direction * streak_length * (0.5 + VERTEX.z) * shown
		+ side * VERTEX.x * width;
}

void fragment() {
	// Soft across the width, fading out toward the trailing end.
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.55, UV.y);
	ALBEDO = vec3(0.70, 0.82, 1.0);
	ALPHA = alpha * smoothstep(0.0, 0.6, across) * mix(0.35, 1.0, along);
}
