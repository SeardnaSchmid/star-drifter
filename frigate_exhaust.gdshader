shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled;

// Main fusion torch. power: 1 = full main thrust; cruise and boost push it
// past 1, which makes the core whiter and hotter.
uniform float plume_length = 1.0;
uniform float power = 1.0;
varying float downstream;

void vertex() {
	downstream = clamp(VERTEX.y / plume_length + 0.5, 0.0, 1.0);
}

void fragment() {
	float facing = max(dot(normalize(NORMAL), VIEW), 0.0);
	float heat = clamp((power - 1.0) / 2.0, 0.0, 1.0);
	float throttle = clamp(power, 0.0, 1.0);
	float flicker = 0.84 + 0.10 * sin(downstream * 44.0 - TIME * 35.0)
		+ 0.06 * sin(downstream * 81.0 - TIME * 51.0);
	float fade = pow(1.0 - downstream, mix(1.6, 0.9, heat));
	vec3 core = mix(vec3(0.89, 0.99, 1.0), vec3(1.0, 1.0, 1.0), heat);
	vec3 tail = mix(vec3(0.11, 0.52, 1.0), vec3(0.55, 0.45, 1.0), heat);
	ALBEDO = mix(core, tail, smoothstep(0.0, mix(0.55, 0.8, heat), downstream)) * mix(1.0, 1.6, heat);
	ALPHA = fade * smoothstep(0.0, 0.8, facing) * flicker * mix(0.55, 1.0, throttle);
}
