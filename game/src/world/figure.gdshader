shader_type canvas_item;
// A person next to a lantern: the light bends towards a ceiling instead of burning the face and hair out.

uniform float ceiling = 0.8;

void light() {
	vec3 amount = LIGHT_COLOR.rgb * LIGHT_ENERGY * max(dot(NORMAL, LIGHT_DIRECTION), 0.0);
	float level = max(amount.r, max(amount.g, amount.b));
	float bent = ceiling * (1.0 - exp(-level / ceiling));
	LIGHT = vec4(COLOR.rgb * amount * (bent / max(level, 0.0001)), 1.0);
}
