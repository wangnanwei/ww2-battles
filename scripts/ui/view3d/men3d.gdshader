shader_type spatial;
// The soldiers of the 3D sample (scripts/ui/view3d/men_3d.gd): every vertex belongs to one part of the man (UV2.x) and
// is moved by that part's place in the current frame of the man's move, read from the picture `bones` (one row per
// frame, three texels per part). Each man (MultiMesh instance) says which rows he is at:
//   INSTANCE_CUSTOM.x  the first row of his pose's block
//   INSTANCE_CUSTOM.y  0: looping (breathing, walking) by `now`, his own moment in COLOR.a; 1: at row x + z
//   INSTANCE_CUSTOM.z  that row (it may be between two rows: the two are blended)
//   INSTANCE_CUSTOM.w  seconds of one loop
// COLOR is the colour of the vertex times the man's own (darker or lighter, and his moment in alpha).
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform highp sampler2D bones : filter_nearest, repeat_disable;
uniform float now = 0.0;
const int LOOP = 12;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

void vertex() {
	int part = int(UV2.x + 0.5);
	vec4 m = INSTANCE_CUSTOM;
	int first = int(m.x + 0.5);
	int r0;
	int r1;
	float t;
	if (m.y < 0.5) {
		float f = fract(now / max(m.w, 0.05) + COLOR.a) * float(LOOP);
		int f0 = int(floor(f));
		t = f - float(f0);
		r0 = first + f0 % LOOP;
		r1 = first + (f0 + 1) % LOOP;
	} else {
		float f = max(m.z, 0.0);
		int f0 = int(floor(f));
		t = f - float(f0);
		r0 = first + f0;
		r1 = t > 0.001 ? r0 + 1 : r0;
	}
	int x = part * 3;
	vec4 a = mix(texelFetch(bones, ivec2(x, r0), 0), texelFetch(bones, ivec2(x, r1), 0), t);
	vec4 b = mix(texelFetch(bones, ivec2(x + 1, r0), 0), texelFetch(bones, ivec2(x + 1, r1), 0), t);
	vec4 c = mix(texelFetch(bones, ivec2(x + 2, r0), 0), texelFetch(bones, ivec2(x + 2, r1), 0), t);
	vec4 p = vec4(VERTEX, 1.0);
	VERTEX = vec3(dot(a, p), dot(b, p), dot(c, p));
	vec3 n = vec3(dot(a.xyz, NORMAL), dot(b.xyz, NORMAL), dot(c.xyz, NORMAL));
	NORMAL = length(n) > 1e-6 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = srgb_to_linear(COLOR.rgb);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
	RIM = 0.1;          // a faint edge of light, so that a man stands out from the ground behind him
	RIM_TINT = 0.6;
}
