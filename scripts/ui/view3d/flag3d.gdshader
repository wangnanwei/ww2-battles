// A flag in the 3D sample that waves a little in the wind (scripts/ui/view3d/troops_3d.gd).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap;

void vertex() {
	float k = clamp(VERTEX.x / 30.0, 0.0, 1.0);
	VERTEX.z += sin(TIME * 4.0 + VERTEX.x * 0.25) * 2.2 * k;
	VERTEX.y += sin(TIME * 3.1 + VERTEX.x * 0.18) * 0.8 * k;
}

void fragment() {
	ALBEDO = texture(tex, UV).rgb;
	ROUGHNESS = 0.9;
}
