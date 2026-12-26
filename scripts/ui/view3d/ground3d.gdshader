// The ground of the 3D sample: the painted battle map laid over the gently rolling ground (scripts/ui/view3d/ground_3d.gd).
// The creeks and the river glint in the sun; their banks are darker. Works in the Compatibility renderer.
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_back;

uniform sampler2D far_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D near_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D water_tex : filter_linear_mipmap, repeat_disable;
uniform vec2 map_size = vec2(9920.0, 8314.0);
uniform vec2 tile_origin = vec2(0.0);
uniform float near_on = 0.0;
uniform vec2 near_size = vec2(1032.0);
uniform float wet = 0.0;          // rain: darker ground, duller water
uniform float motion = 1.0;       // 0 when the player switched moving water off

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz / map_size;
	vec3 col = texture(far_tex, uv).rgb;
	if (near_on > 0.5) {
		col = texture(near_tex, (wpos.xz - tile_origin) / near_size).rgb;
	}
	float w = texture(water_tex, uv).r;
	float water = smoothstep(0.4, 0.62, w);
	float wide = textureLod(water_tex, uv, 2.5).r;
	float bank = clamp(wide * 1.8, 0.0, 1.0) * (1.0 - water);
	col *= 1.0 - bank * 0.28;                       // damp, darker banks
	col *= 1.0 - wet * 0.18;
	vec3 deep = vec3(0.12, 0.17, 0.18);
	vec3 wc = mix(col * 0.6, deep, 0.6);
	ALBEDO = mix(col, wc, water);
	ROUGHNESS = mix(0.96, mix(0.06, 0.25, wet), water);
	SPECULAR = mix(0.12, 0.85, water);
	float t = TIME * motion;
	vec2 q = wpos.xz * 0.045;
	vec3 n = normalize(vec3(
			sin(q.x * 2.3 + t * 0.9 + sin(q.y * 1.7 + t * 0.4)) * 0.11 + sin(q.y * 4.1 - t * 1.3) * 0.05,
			1.0,
			cos(q.y * 2.1 - t * 0.7 + sin(q.x * 1.3)) * 0.11 + cos(q.x * 3.7 + t * 1.1) * 0.05));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(n, 0.0)).xyz, water));
}
