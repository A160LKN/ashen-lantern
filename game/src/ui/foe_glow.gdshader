shader_type canvas_item;
render_mode unshaded, blend_add;
#include "res://src/ui/foe_parts.gdshaderinc"
uniform float heat = 1.0;

// Embers shine without a lantern. The part under the needle gets a bone-coloured outline.
void fragment() {
	vec3 at = part_at(UV);
	float glow = at.z > 0.0 ? texture(marks, at.xy).g : 0.0;
	COLOR = vec4(texture(TEXTURE, at.xy).rgb * glow * heat, 1.0);
	if (aimed > 0.0) {
		bool inside = abs(at.z - aimed) < 0.3;
		bool edge = false;
		for (int i = 0; i < 4; i++) {
			vec2 way = vec2(i < 2 ? float(i * 2 - 1) : 0.0, i < 2 ? 0.0 : float(i * 2 - 5));
			edge = edge || abs(part_at(UV + way * TEXTURE_PIXEL_SIZE).z - aimed) < 0.3;
		}
		if (edge && !inside) { COLOR.rgb = vec3(0.72, 0.69, 0.63); }
		if (inside) { COLOR.rgb += vec3(0.07, 0.065, 0.055); }
	}
}
