shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, cull_disabled, world_vertex_coords;

// Dust the hull has ploughed through. Motes rest in space; a mote is lit once
// the ship's silhouette has swept over it, so it shows up behind the stern
// and fades out slowly. Motes the hull missed never show here. Paths are
// straight: nothing bends around the ship.
// INSTANCE_CUSTOM = (tile x, tile z, brightness, share rank).
const int OUTLINE_SIZE = 10;
uniform vec3 ship;
uniform vec3 side = vec3(1.0, 0.0, 0.0);
uniform vec3 back = vec3(0.0, 0.0, 1.0);
// Hull silhouette in metres: x = starboard, y = toward the stern.
uniform vec2 outline[OUTLINE_SIZE];
uniform vec3 direction = vec3(0.0, 0.0, -1.0);
uniform float streak_length = 1.0;
uniform float width = 0.5;
uniform float visibility = 0.0;
uniform float tile = 200.0;
// Below the hull, so the hull hides motes it is still passing over.
uniform float depth = -3.0;
// Metres the ship travels between the impact and the mote fading out.
uniform float life = 150.0;
// Motes ranked above this share stay dark (keeps the wake density even).
uniform float keep = 1.0;

varying float alpha;

// How far the ship has moved since its silhouette first touched the point,
// or -1 if the silhouette never swept over it.
float swept_since(vec2 point, vec2 forward) {
	float since = -1.0;
	for (int index = 0; index < OUTLINE_SIZE; index++) {
		vec2 a = outline[index];
		vec2 edge = outline[(index + 1) % OUTLINE_SIZE] - a;
		float denominator = forward.x * edge.y - forward.y * edge.x;
		if (abs(denominator) < 1e-6) {
			continue;
		}
		vec2 to_edge = a - point;
		float t = (to_edge.x * edge.y - to_edge.y * edge.x) / denominator;
		float u = (to_edge.x * forward.y - to_edge.y * forward.x) / denominator;
		if (u >= 0.0 && u <= 1.0 && t >= 0.0) {
			since = max(since, t);
		}
	}
	return since;
}

void vertex() {
	// Wrap the world-fixed mote into the tile around the ship.
	vec2 origin = ship.xz - tile * 0.5;
	vec2 at = origin + mod(INSTANCE_CUSTOM.xy * tile - origin, tile);
	vec2 forward = normalize(direction.xz + vec2(1e-5, 0.0));
	vec2 offset = at - ship.xz;
	vec2 local = vec2(dot(offset, side.xz), dot(offset, back.xz));
	vec2 local_forward = vec2(dot(forward, side.xz), dot(forward, back.xz));
	float since = swept_since(local, local_forward);
	float glow = since < 0.0 ? 0.0 : pow(1.0 - clamp(since / life, 0.0, 1.0), 1.3);
	glow *= step(INSTANCE_CUSTOM.w, keep);
	float shown = step(0.002, INSTANCE_CUSTOM.z * visibility * glow);
	// s = 0 at the mote, 1 at the tail; the tail points back toward the impact
	// and is cut off there, so nothing glows before the hit.
	float s = VERTEX.z + 0.5;
	float tail_length = min(streak_length, max(since, 0.0));
	alpha = INSTANCE_CUSTOM.z * visibility * glow * pow(1.0 - s, 1.2);
	vec2 point = forward * tail_length * s + vec2(-forward.y, forward.x) * VERTEX.x * width;
	VERTEX = vec3(at.x, depth, at.y) + vec3(point.x, 0.0, point.y) * shown;
}

void fragment() {
	// Soft edges across the strip and at the mote end.
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = vec3(0.80, 0.92, 1.0);
	ALPHA = alpha * smoothstep(0.0, 0.7, across) * smoothstep(0.0, 0.04, UV.y);
}
