shader_type canvas_item;
// Ishtra in a fight: the lantern light bends towards a ceiling, wounds bleed through the coat.

uniform float ceiling = 0.8;
uniform bool shut = false; // the plate is closed: no light in the glass
uniform float wounds[6]; // head, torso, left arm, right arm, left leg, right leg

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec4 areas[6] = { vec4(66, 24, 8, 10), vec4(60, 62, 14, 20), vec4(94, 76, 11, 8), vec4(50, 66, 8, 15), vec4(71, 176, 9, 20), vec4(54, 178, 10, 22) };
	vec2 at = mod(floor(UV / TEXTURE_PIXEL_SIZE), vec2(120.0, 208.0));
	if (shut && at.x > 103.0 && at.y > 95.0 && at.y < 116.0 && COLOR.r > 0.6 && COLOR.r > COLOR.b * 1.5) {
		COLOR.rgb = vec3(0.2, 0.19, 0.18);
	}
	for (int i = 0; i < 6; i++) {
		vec2 q = (at - areas[i].xy) / areas[i].zw;
		float blot = noise(at * vec2(0.42, 0.2) + float(i) * 7.0) * 0.6 + noise(at * 0.6) * 0.4;
		if (wounds[i] > 0.0 && blot > 0.62 - 0.12 * wounds[i] + 0.35 * dot(q, q)) {
			COLOR.rgb = mix(vec3(0.24, 0.07, 0.06), vec3(0.44, 0.19, 0.15), step(0.6, noise(at * 0.9)));
		}
	}
}

void light() {
	vec3 amount = LIGHT_COLOR.rgb * LIGHT_ENERGY * max(dot(NORMAL, LIGHT_DIRECTION), 0.0);
	float level = max(amount.r, max(amount.g, amount.b));
	float bent = ceiling * (1.0 - exp(-level / ceiling));
	LIGHT = vec4(COLOR.rgb * amount * (bent / max(level, 0.0001)), 1.0);
}
