// The sheet of a painted enemy: columns are the states of a part, the mask says which part a pixel belongs to.
uniform sampler2D marks : filter_nearest;
uniform vec4 states = vec4(0.0); // for part 1, 2, 3 and 4: 0 whole, 1 cut, 2 torn, 3 lost
uniform float aimed = 0.0; // the part the player points at

// Where to read this pixel, and which part it is. Nearer parts win: head, legs, then the body.
vec3 part_at(vec2 uv) {
	int order[4] = { 1, 2, 3, 0 };
	for (int i = 0; i < 4; i++) {
		vec2 at = uv + vec2(states[order[i]] * 0.25, 0.0);
		vec4 mark = texture(marks, at);
		if (mark.a > 0.5 && abs(mark.r * 4.0 - float(order[i] + 1)) < 0.3) {
			return vec3(at, float(order[i] + 1));
		}
	}
	return vec3(uv, 0.0);
}
