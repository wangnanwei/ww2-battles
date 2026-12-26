// The Yangtze in the 3D sample: a wide, slowly moving surface that catches the light (scripts/ui/view3d/ground_3d.gd).
shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx, cull_disabled;

uniform vec3 deep : source_color = vec3(0.2, 0.24, 0.24);
uniform float motion = 1.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * motion;
	vec2 q = wpos.xz * 0.012;
	vec3 n = normalize(vec3(
			sin(q.x * 3.1 + t * 0.5 + sin(q.y * 2.3 + t * 0.2)) * 0.06 + sin(q.y * 7.3 - t * 0.9) * 0.03,
			1.0,
			cos(q.y * 2.7 - t * 0.4 + sin(q.x * 1.9)) * 0.06 + cos(q.x * 6.1 + t * 0.7) * 0.03));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = deep;
	ROUGHNESS = 0.12;
	SPECULAR = 0.7;
}
