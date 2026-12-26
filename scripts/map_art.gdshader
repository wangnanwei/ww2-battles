shader_type canvas_item;
// The small pictures on the battle map (scripts/ui/map_art.gd): each instance's custom data says where its sprite
// lies in the atlas (x, y, width, height, 0..1); its colour tints it. (The fragment's own COLOR already holds the
// texture at UV, the whole atlas, so the tint is carried over from the vertex.)
varying vec4 part;
varying vec4 tint;

void vertex() {
	part = INSTANCE_CUSTOM;
	tint = COLOR;
}

void fragment() {
	COLOR = texture(TEXTURE, part.xy + UV * part.zw) * tint;
}
