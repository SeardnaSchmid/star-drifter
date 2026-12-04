shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled;

uniform vec4 plasma_color : source_color = vec4(0.25, 0.79, 1.0, 1.0);
uniform float glow = 1.0;
uniform float entry_pulse : hint_range(0.0, 1.0) = 0.0;
varying vec2 arc_position;

void vertex() {
	arc_position = normalize(VERTEX.xz);
}

void fragment() {
	float arc = atan(arc_position.y, arc_position.x);
	float currents = 0.5 + 0.5 * sin(arc * 9.0 - TIME * 3.2 + sin(arc * 23.0 + TIME * 1.8));
	float sparks = pow(0.5 + 0.5 * sin(arc * 31.0 + TIME * 5.0), 6.0);
	float facing = max(dot(normalize(NORMAL), VIEW), 0.0);
	vec3 plasma = mix(plasma_color.rgb, vec3(0.80, 0.97, 1.0), sparks * 0.68);
	ALBEDO = mix(plasma, vec3(0.87, 0.98, 1.0), entry_pulse);
	ALPHA = min(1.0, glow * (1.0 + 5.0 * entry_pulse) * mix(0.46, 0.95, currents)
		* (0.25 + 0.75 * facing));
}
