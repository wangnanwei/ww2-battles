shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear;
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(l), c, 0.86);
	c = mix(c, c * c * (3.0 - 2.0 * c), 0.35) * vec3(1.02, 1.0, 0.965);
	vec2 v = SCREEN_UV - 0.5;
	c *= 1.0 - dot(v, v) * 0.62;
	c += (fract(sin(dot(FRAGCOORD.xy + fract(TIME) * 60.0, vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * 0.028;
	COLOR = vec4(c, 1.0);
}
