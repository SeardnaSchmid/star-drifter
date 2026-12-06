shader_type spatial;
render_mode unshaded, blend_add, shadows_disabled;

uniform vec4 plasma_color : source_color = vec4(0.25, 0.79, 1.0, 1.0);
uniform float glow = 1.0;
uniform float entry_pulse : hint_range(0.0, 1.0) = 0.0;
// Chain of light pearls round the ring; they flare up as the camera closes in.
uniform float pearls = 26.0;
uniform float flare_far = 2600.0;
uniform float flare_near = 250.0;
// Sight range (sight_ranges.gd): faint contour far out, gone at sight_end.
uniform float sight_end = 1e7;
uniform float sight_margin = 800.0;
varying vec2 arc_position;

void vertex() {
	arc_position = normalize(VERTEX.xz);
}

void fragment() {
	float arc = atan(arc_position.y, arc_position.x);
	float currents = 0.5 + 0.5 * sin(arc * 9.0 - TIME * 3.2 + sin(arc * 23.0 + TIME * 1.8));
	float sparks = pow(0.5 + 0.5 * sin(arc * 31.0 + TIME * 5.0), 6.0);
	float pearl = pow(0.5 + 0.5 * cos(arc * pearls - TIME * 1.4), 10.0);
	float distance = length(VERTEX);
	float flare = smoothstep(flare_far, flare_near, distance);
	float sight = 1.0 - smoothstep(sight_end - sight_margin, sight_end, distance);
	float facing = max(dot(normalize(NORMAL), VIEW), 0.0);
	vec3 plasma = mix(plasma_color.rgb, vec3(0.80, 0.97, 1.0), sparks * 0.68);
	plasma = mix(plasma, vec3(0.78, 0.72, 1.0), flare * 0.45);
	plasma += vec3(1.0, 0.98, 1.0) * pearl * (0.25 + 1.95 * flare);
	ALBEDO = mix(plasma, vec3(0.87, 0.98, 1.0), entry_pulse);
	ALPHA = sight * min(1.0, glow * (0.55 + 5.0 * entry_pulse + 1.85 * flare) * mix(0.46, 0.95, max(currents, pearl))
		* (0.25 + 0.75 * facing));
}
