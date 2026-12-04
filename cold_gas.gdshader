shader_type spatial;
render_mode unshaded, blend_mix, shadows_disabled, cull_disabled, depth_draw_never;

// Cold-gas attitude thruster: a pale, translucent puff that widens and thins
// out quickly, like hard sci-fi RCS jets (no flame, no glow).
uniform float plume_length = 1.0;
uniform float power = 1.0;
varying float downstream;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	downstream = clamp(VERTEX.y / plume_length + 0.5, 0.0, 1.0);
}

void fragment() {
	float facing = max(dot(normalize(NORMAL), VIEW), 0.0);
	// Turbulent streaks drifting outward along the puff.
	float swirl = hash(floor(vec2(UV.x * 18.0, downstream * 6.0 - TIME * 14.0)));
	float fade = pow(1.0 - downstream, 2.2);
	ALBEDO = vec3(0.86, 0.90, 0.95);
	ALPHA = fade * smoothstep(0.0, 0.9, facing) * mix(0.7, 1.0, swirl)
		* 0.55 * clamp(power, 0.0, 1.0);
}
