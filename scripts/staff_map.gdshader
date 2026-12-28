shader_type canvas_item;
// The title screen's map as an old printed staff map: the painted map below turns into ink on aged paper,
// with a little of its colour left as if coloured by hand, and the light falling off towards the edges.
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform sampler2D paper : repeat_enable, filter_linear;      // Look.paper(): the same paper as the panels
uniform float tile = 192.0;
uniform float light = 0.78;          // how bright the sheet lies under the lamp

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	vec3 sheet = texture(paper, FRAGCOORD.xy / tile).rgb;
	vec3 ink = vec3(0.17, 0.135, 0.095);
	float t = smoothstep(0.04, 0.5, l);
	vec3 print = mix(ink, sheet, t);
	vec3 hue = c / max(l, 0.04);                       // the map's own colour, at the print's lightness
	print = mix(print, print * clamp(hue, 0.6, 1.5), 0.42);
	vec2 v = SCREEN_UV - vec2(0.5);
	print *= light * (1.0 - dot(v, v) * 0.75);
	COLOR = vec4(print, 1.0);
}
