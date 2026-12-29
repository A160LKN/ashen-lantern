shader_type canvas_item;
#include "res://src/ui/foe_parts.gdshaderinc"
uniform sampler2D bumps : filter_nearest;

void fragment() {
	vec3 at = part_at(UV);
	COLOR = at.z > 0.0 ? texture(TEXTURE, at.xy) : vec4(0.0);
	// A dark hide on a dark forest: wounds have to be seen from the far edge of the light.
	COLOR.rgb *= 1.55;
	NORMAL_MAP = texture(bumps, at.xy).rgb;
}
