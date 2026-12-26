shader_type canvas_item;
// Over the painted map, read from map/water.png (white where the water is, a quarter of the picture's size):
// a slow glint on the creeks and rivers, silver under the moon at night; in rain, rings on the water, and wet ground
// that is darker, with a sheen where puddles stand. Drawn below everything else that lies on the map.
uniform vec2 map_size;
uniform float night = 0.0;
uniform float rain = 0.0;
uniform float clock = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float w = smoothstep(0.3, 0.7, texture(TEXTURE, UV).r);
	if (w < 0.002 && rain <= 0.0) {
		discard;          // dry land on a dry day: nothing to add
	}
	vec2 p = UV * map_size;
	float px = length(fwidth(p));            // picture pixels under one screen pixel
	float near = 1.0 - smoothstep(1.5, 5.0, px);
	float t = clock;
	vec4 water = vec4(0.0);
	if (w > 0.002) {
		float a = vnoise(p * vec2(0.085, 0.2) + vec2(t * 0.32, t * 0.1));
		float b = vnoise(p * vec2(0.19, 0.075) + vec2(-t * 0.16, t * 0.27));
		float glint = smoothstep(0.74, 0.97, a * 0.55 + b * 0.55) * near;
		float broad = vnoise(p * 0.006 + vec2(t * 0.025, -t * 0.018));
		float alpha = glint * mix(0.3, 0.3, night) * (1.0 - rain * 0.6) + broad * 0.06;
		if (rain > 0.0) {         // drops: rings that grow and fade
			vec2 id = floor(p / 16.0);
			float h = hash(id);
			float ph = fract(t * 0.9 + h);
			vec2 c = (id + 0.2 + 0.6 * vec2(hash(id + 3.1), hash(id + 7.7))) * 16.0;
			float ring = (1.0 - smoothstep(0.0, 1.1, abs(length(p - c) - ph * 7.0))) * (1.0 - ph);
			alpha += ring * step(hash(id + 1.3), rain * 0.9) * 0.4 * near;
		}
		vec3 col = mix(vec3(0.88, 0.93, 0.9), vec3(0.72, 0.8, 1.0), night);
		water = vec4(col, clamp(alpha, 0.0, 1.0));
	}
	vec4 land = vec4(0.0);
	if (rain > 0.0 && w < 0.998) {           // wet earth, and puddles in the low places
		float pud = vnoise(p * 0.035) * 0.55 + vnoise(p * 0.11 + 3.7) * 0.45;
		float sheen = smoothstep(0.76, 0.84, pud);
		float shine = 0.75 + 0.25 * vnoise(p * 0.05 + vec2(t * 0.05, 0.0));
		vec3 sky = mix(vec3(0.68, 0.72, 0.74), vec3(0.45, 0.52, 0.7) * 1.4, night);
		land = mix(vec4(0.03, 0.04, 0.06, 0.16 * rain), vec4(sky, 0.24 * rain * shine), sheen);
	}
	COLOR = mix(land, water, w);
}
