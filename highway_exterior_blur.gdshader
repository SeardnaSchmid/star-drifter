shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec3 left_edge;
uniform vec3 right_edge;
uniform vec2 viewport_size;

void fragment() {
	vec3 pixel = vec3(SCREEN_UV * viewport_size, 1.0);
	float outside = -min(dot(left_edge, pixel), dot(right_edge, pixel));
	float feather = smoothstep(0.0, 0.035 * viewport_size.y, outside);
	COLOR = vec4(textureLod(scene, SCREEN_UV, 2.0 * feather).rgb, 1.0);
}
