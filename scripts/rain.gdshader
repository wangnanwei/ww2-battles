shader_type canvas_item;
// Rain falling across the screen: streaks in three depths, slanted by the wind, and a grey veil that softens the light.
uniform float rain = 0.0;
uniform float clock = 0.0;
uniform float slant = 0.2;
uniform float night = 0.0;
uniform float flash = 0.0;      // a distant flash on a stormy night lights the falling rain

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float streaks(vec2 sp, float size, float speed, float many) {
	vec2 q = sp / size;
	q.x += q.y * slant;
	float col = floor(q.x);
	float y = q.y / 7.0 - clock * speed + hash(vec2(col, 1.7)) * 13.0;
	float cell = floor(y);
	float h = hash(vec2(col, cell));
	float fy = fract(y);
	float across = 1.0 - smoothstep(0.0, 0.09, abs(fract(q.x) - 0.25 - 0.5 * h));
	float along = smoothstep(0.0, 0.5, fy) * (1.0 - smoothstep(0.5, 0.56, fy));
	return across * along * step(h, many);
}

void fragment() {
	vec2 sp = FRAGCOORD.xy;
	float s = streaks(sp, 7.0, 1.9, 0.32 * rain) * 0.55
		+ streaks(sp + 31.0, 11.0, 2.5, 0.26 * rain) * 0.8
		+ streaks(sp + 77.0, 17.0, 3.2, 0.18 * rain);
	vec3 veil = mix(vec3(0.56, 0.58, 0.6), vec3(0.2, 0.25, 0.38), night);
	// at night the streaks catch what light there is: paler and a little stronger, so the rain is seen in the dark
	vec3 drop = mix(vec3(0.86, 0.88, 0.9), vec3(0.7, 0.77, 0.92), night);
	drop = mix(drop, vec3(0.95, 0.97, 1.0), flash);
	float a = mix(0.1, 0.14, night) * rain;
	float sa = clamp(s, 0.0, 1.0) * (mix(0.45, 0.6, night) + 0.35 * flash) * rain;
	COLOR = vec4(mix(veil, drop, sa / max(a + sa, 0.001)), clamp(a + sa, 0.0, 1.0));
}
