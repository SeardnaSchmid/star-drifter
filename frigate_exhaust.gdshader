shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled;

uniform float plume_length = 1.0;
varying float downstream;

void vertex() {
	downstream = clamp(VERTEX.y / plume_length + 0.5, 0.0, 1.0);
}

void fragment() {
	float facing = max(dot(normalize(NORMAL), VIEW), 0.0);
	float flicker = 0.84 + 0.10 * sin(downstream * 44.0 - TIME * 35.0)
		+ 0.06 * sin(downstream * 81.0 - TIME * 51.0);
	float fade = pow(1.0 - downstream, 1.4);
	ALBEDO = mix(vec3(0.89, 0.99, 1.0), vec3(0.11, 0.52, 1.0), smoothstep(0.0, 0.65, downstream));
	ALPHA = fade * smoothstep(0.0, 0.8, facing) * flicker;
}
