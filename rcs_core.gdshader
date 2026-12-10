shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled, cull_disabled, depth_draw_never;

// Hot cyan core of an attitude jet: short, bright at the nozzle, gone within
// a few metres. The white cold-gas puff around it carries the rest.
uniform float plume_length = 1.0;
uniform float power = 1.0;
varying float downstream;

void vertex() {
	downstream = clamp(VERTEX.y / plume_length + 0.5, 0.0, 1.0);
}

void fragment() {
	float facing = max(dot(normalize(NORMAL), VIEW), 0.0);
	float flicker = 0.88 + 0.12 * sin(TIME * 47.0 + downstream * 30.0);
	vec3 core = mix(vec3(0.85, 1.0, 1.0), vec3(0.15, 0.85, 1.0), smoothstep(0.0, 0.5, downstream));
	ALBEDO = core * 1.8;
	ALPHA = pow(1.0 - downstream, 1.4) * smoothstep(0.0, 0.7, facing) * flicker * clamp(power, 0.0, 1.0);
}
