shader_type canvas_item;
// The low sun of dusk and dawn over the map, and a distant flash on a stormy night (scripts/ui/day_light.gd).
// Dusk: orange-red from the west (left), the east already in violet shadow; dawn: pale gold from the east (right),
// cool blue-grey in the west. A flash is a faint pale glow from one point beyond the edge of the view.
uniform float warm = 0.0;
uniform float dawn = 0.0;
uniform float flash = 0.0;
uniform vec2 flash_at = vec2(0.5, 0.0);

vec4 over(vec4 top, vec4 under) {
	float a = top.a + under.a * (1.0 - top.a);
	return vec4((top.rgb * top.a + under.rgb * under.a * (1.0 - top.a)) / max(a, 0.0001), a);
}

void fragment() {
	float sun = mix(1.0 - UV.x, UV.x, dawn);          // 1 on the side of the sun
	float high = 1.0 - UV.y * 0.35;                    // a little stronger towards the top: the far side of the sky
	vec3 glow = mix(vec3(1.0, 0.5, 0.22), vec3(1.0, 0.9, 0.66), dawn);
	vec3 shade = mix(vec3(0.16, 0.1, 0.24), vec3(0.3, 0.38, 0.55), dawn);
	vec4 near = vec4(glow, mix(0.36, 0.34, dawn) * warm * pow(sun, 1.4) * high);
	vec4 far = vec4(shade, mix(0.5, 0.3, dawn) * warm * pow(1.0 - sun, 1.1));
	vec4 c = over(near, far);
	float d = distance(UV, flash_at);
	vec4 f = vec4(0.82, 0.87, 1.0, 0.16 * flash * clamp(1.0 - d * 0.9, 0.0, 1.0));
	COLOR = over(f, c);
}
