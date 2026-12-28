shader_type canvas_item;
render_mode unshaded, blend_disabled;
// The well yard as a distance field. One unit is one 32 px tile: x right, y up, z towards the viewer.
// Oblique view: a point lands at (x, z - y), so the floor stays a plain grid and walls show their full face.

uniform vec2 image_size = vec2(2560.0, 1408.0);
uniform vec2 origin = vec2(0.0);
uniform vec2 extent = vec2(20.0, 11.0);
uniform int who = 0; // 0 yard, 1 well, 2 grate, 3 rope, 4 ladder, 5 flasks
uniform int debug = 0; // 2 writes light normals

const float COBBLE = 1.0;
const float ASH = 2.0;
const float STONE = 3.0;
const float TIMBER = 4.0;
const float PLASTER = 5.0;
const float SHINGLE = 6.0;
const float BOARD = 7.0;
const float IRON = 8.0;
const float LOG = 9.0;
const float ROPE = 10.0;
const float VOID = 11.0;
const float WATER = 12.0;
const float BARK = 13.0;
const float PALE = 14.0;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
vec2 hash2(vec2 p) { return vec2(hash(p), hash(p + 17.7)); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.1 + 3.1) * 0.28 + noise(p * 4.3 + 7.7) * 0.17; }
vec2 pick(vec2 a, vec2 b) { return a.x < b.x ? a : b; }
float box(vec3 p, vec3 lo, vec3 hi, float r) {
	vec3 q = abs(p - (lo + hi) * 0.5) - (hi - lo) * 0.5 + r;
	return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}
float cap(vec3 p, vec3 a, vec3 b, float ra, float rb) {
	float h = clamp(dot(p - a, b - a) / dot(b - a, b - a), 0.0, 1.0);
	return length(p - mix(a, b, h)) - mix(ra, rb, h);
}

// Distance to the edge of the nearest cobble, and the id of that cobble.
vec3 cobbles(vec2 p) {
	vec2 cell = floor(p);
	float first = 9.0, second = 9.0;
	vec2 id = cell;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			float d = length(c + 0.5 + (hash2(c) - 0.5) * 0.62 - p);
			if (d < first) { second = first; first = d; id = c; } else { second = min(second, d); }
		}
	}
	return vec3(second - first, id);
}

float gutter(vec2 p) {
	float line = 9.45 + 0.18 * sin(p.y * 1.7) - 0.55 * smoothstep(8.0, 6.6, p.y);
	return abs(p.x - line) + step(p.y, 6.7) * 9.0;
}
// How much ash lies here: in the corners, along the walls and beyond the yard.
float ash_cover(vec2 p) {
	float wall = min(p.x - 3.0, 16.6 - p.x);
	wall = min(wall, min(p.y - 2.0, 8.0 - p.y));
	float cover = smoothstep(1.1, 0.0, wall + (fbm(p * 1.7) - 0.5) * 2.4);
	return clamp(cover - smoothstep(1.1, 0.5, abs(p.x - 9.5)) * step(6.5, p.y) * 0.8, 0.0, 1.0);
}
float puddle(vec2 p) { return length((p - vec2(10.55, 6.35)) * vec2(0.85, 1.5)) - 0.62 + (fbm(p * 3.0) - 0.5) * 0.5; }

vec2 ground(vec3 p) {
	float cover = ash_cover(p.xz);
	vec3 c = cobbles(p.xz * vec2(3.1, 3.5) + (noise(p.xz * 1.3) - 0.5) * 0.7);
	float stone = smoothstep(0.0, 0.45, c.x) * 0.075 + (hash(c.yz) - 0.5) * 0.035;
	stone -= smoothstep(0.2, 0.05, gutter(p.xz)) * 0.09;
	float ash = 0.035 + fbm(p.xz * 2.6) * 0.09;
	float h = mix(stone, max(stone * 0.6, ash), cover);
	float wet = puddle(p.xz);
	float mat = cover > 0.55 && ash > stone * 0.6 ? ASH : COBBLE;
	if (wet < 0.0) {
		float level = 0.022;
		if (h < level) { h = level; mat = WATER; }
	}
	return vec2((p.y - h) * 0.7, mat);
}

vec2 low_wall(vec3 p) {
	float top = 0.36 + 0.09 * noise(p.xz * 2.3) - 0.2 * smoothstep(0.62, 0.8, noise(p.xz * 0.9 + 4.0));
	float d = box(p, vec3(2.62, -0.2, 2.9), vec3(3.0, top, 7.36), 0.05);
	d = min(d, box(p, vec3(2.62, -0.2, 7.0), vec3(4.0, top, 7.36), 0.05));
	d = min(d, box(p, vec3(3.66, -0.2, 7.0), vec3(4.0, top, 8.36), 0.05));
	d = min(d, box(p, vec3(3.66, -0.2, 8.0), vec3(8.86, top, 8.36), 0.05));
	d = min(d, box(p, vec3(10.14, -0.2, 8.0), vec3(15.34, top, 8.36), 0.05));
	d = min(d, box(p, vec3(15.0, -0.2, 7.0), vec3(15.34, top, 8.36), 0.05));
	d = min(d, box(p, vec3(15.0, -0.2, 7.0), vec3(16.34, top, 7.36), 0.05));
	d = min(d, box(p, vec3(16.0, -0.2, 6.0), vec3(16.34, top, 7.36), 0.05));
	d = min(d, box(p, vec3(16.0, -0.2, 6.0), vec3(18.0, top, 6.36), 0.05));
	// Gateposts.
	d = min(d, box(p, vec3(8.62, -0.2, 7.94), vec3(9.0, 0.95, 8.42), 0.07));
	d = min(d, box(p, vec3(10.0, -0.2, 7.94), vec3(10.38, 0.72, 8.42), 0.07));
	vec3 c = cobbles(vec2(p.x + p.z, p.y * 1.5 + p.z * 0.5) * 3.1);
	return vec2((d - 0.03 * smoothstep(0.0, 0.3, c.x)) * 0.8, STONE);
}

// A half-timbered front: stone footing, posts and beams, dirty plaster between.
vec2 front(vec3 p, float x0, float x1, float z, float top, float seed) {
	float d = box(p, vec3(x0, -0.2, z - 3.0), vec3(x1, top, z), 0.01);
	if (d > 0.35) { return vec2(d - 0.2, PLASTER); }
	vec2 r = vec2(d + 0.015 * noise(p.xy * 7.0), PLASTER);
	vec3 c = cobbles(vec2(p.x * 2.4 + z, p.y * 4.2));
	r = pick(r, vec2(box(p, vec3(x0, -0.2, z - 3.0), vec3(x1, 0.42, z + 0.05), 0.02) - 0.03 * smoothstep(0.0, 0.3, c.x), STONE));
	float span = (x1 - x0) / max(1.0, floor((x1 - x0) / 1.25));
	float lx = mod(p.x - x0, span);
	lx = min(lx, span - lx) - 0.02 * sin(p.y * 5.0 + seed);
	float frame = max(lx - 0.075, abs(p.z - z) - 0.05);
	frame = min(frame, max(abs(p.y - 0.46) - 0.06, abs(p.z - z) - 0.06));
	frame = min(frame, max(abs(p.y - 1.28) - 0.05, abs(p.z - z) - 0.05));
	float brace = abs(dot(vec2(mod(p.x - x0, span) - span * 0.5, p.y - 0.87), normalize(vec2(1.0, mod(floor((p.x - x0) / span) + seed, 2.0) < 1.0 ? 1.2 : -1.2)))) - 0.045;
	frame = min(frame, max(max(brace, abs(p.z - z) - 0.035), abs(p.y - 0.87) - 0.4));
	r = pick(r, vec2(max(frame, max(max(p.y - top, 0.4 - p.y), max(x0 - p.x, p.x - x1))), TIMBER));
	return r;
}

vec2 roof(vec3 p, float x0, float x1, float z, float eave, float slope) {
	// Shingle courses step down towards the eave. Slope below zero rises to the north, above zero to the south.
	float along = (z - p.z) * sign(-slope);
	float height = eave + max(along, 0.0) * abs(slope);
	float course = along * 4.4;
	float row = floor(course);
	float tab = p.x * 3.6 + row * 0.5 + hash(vec2(row, x0)) * 0.4;
	height += (1.0 - fract(course)) * 0.055 + (hash(vec2(floor(tab), row)) - 0.5) * 0.045 - smoothstep(0.08, 0.0, abs(fract(tab) - 0.5) * -1.0 + 0.5) * 0.04;
	height -= 0.16 * smoothstep(0.7, 0.86, noise(vec2(p.x * 0.8, along * 1.2 + x0)));
	float d = max((p.y - height) * 0.62, max(height - 0.17 - p.y, -along));
	d = max(d, max(x0 - p.x, p.x - x1));
	return vec2(d, SHINGLE);
}

// A roof between the viewer and the yard: thick slabs stepping up, a gutter board along the eave, a verge board on each side.
vec2 near_roof(vec3 p, float x0, float x1, float z, float eave) {
	float along = p.z - z;
	float course = along * 2.7;
	float row = floor(course);
	float tab = p.x * 2.3 + row * 0.5 + hash(vec2(row, x0)) * 0.5;
	float id = hash(vec2(floor(tab), row));
	float height = eave + max(along, 0.0) * 0.16 + (1.0 - fract(course)) * 0.13 + (id - 0.5) * 0.09;
	height -= 0.12 * smoothstep(0.1, 0.02, 0.5 - abs(fract(tab) - 0.5));
	height -= 0.2 * step(0.93, id);
	vec2 r = vec2(max(max((p.y - height) * 0.6, eave - 0.3 - p.y), max(-along, max(x0 - p.x, p.x - x1))), SHINGLE);
	r = pick(r, vec2(box(p, vec3(x0 - 0.08, eave - 0.2, z - 0.12), vec3(x1 + 0.08, eave + 0.17 + 0.03 * noise(vec2(p.x * 2.0, 1.0)), z + 0.02), 0.03), TIMBER));
	for (int i = 0; i < 2; i++) {
		float x = i == 0 ? x0 : x1;
		r = pick(r, vec2(box(p, vec3(x - 0.09, eave - 0.2, z - 0.1), vec3(x + 0.09, eave + 0.3 + max(along, 0.0) * 0.16, z + 6.0), 0.03) * 0.9, TIMBER));
	}
	return r;
}

vec2 door(vec3 p, float x, float z) {
	vec2 r = vec2(box(p, vec3(x - 0.4, 0.0, z - 0.1), vec3(x + 0.4, 1.22, z + 0.02), 0.01) + 0.018 * smoothstep(0.1, 0.0, abs(fract(p.x * 5.0) - 0.5) * 2.0), BOARD);
	float frame = max(box(p, vec3(x - 0.49, 0.0, z - 0.1), vec3(x + 0.49, 1.33, z + 0.08), 0.015), -box(p, vec3(x - 0.38, -0.1, z - 1.0), vec3(x + 0.38, 1.21, z + 1.0), 0.0));
	r = pick(r, vec2(frame, TIMBER));
	r = pick(r, vec2(box(p, vec3(x - 0.38, 0.28, z), vec3(x + 0.2, 0.34, z + 0.05), 0.01), IRON));
	r = pick(r, vec2(box(p, vec3(x - 0.38, 0.9, z), vec3(x + 0.2, 0.96, z + 0.05), 0.01), IRON));
	r = pick(r, vec2(length(p - vec3(x + 0.27, 0.6, z + 0.05)) - 0.045, IRON));
	return pick(r, vec2(box(p, vec3(x - 0.52, -0.1, z), vec3(x + 0.52, 0.09, z + 0.2), 0.03), STONE));
}

vec2 window(vec3 p, float x, float z, float open) {
	vec2 r = vec2(box(p, vec3(x - 0.27, 0.66, z - 0.1), vec3(x + 0.27, 1.14, z + 0.015), 0.0), VOID);
	float frame = max(box(p, vec3(x - 0.34, 0.58, z - 0.1), vec3(x + 0.34, 1.2, z + 0.07), 0.01), -box(p, vec3(x - 0.25, 0.68, z - 1.0), vec3(x + 0.25, 1.12, z + 1.0), 0.0));
	r = pick(r, vec2(frame, TIMBER));
	r = pick(r, vec2(box(p, vec3(x - 0.02, 0.66, z), vec3(x + 0.02, 1.14, z + 0.04), 0.0), TIMBER));
	float shutter = box(p, vec3(x - 0.62, 0.6, z), vec3(x - 0.33, 1.18, z + 0.08), 0.01);
	shutter = min(shutter, open > 0.5 ? box(p, vec3(x + 0.33, 0.6, z), vec3(x + 0.62, 1.18, z + 0.08), 0.01) : box(p, vec3(x - 0.02, 0.6, z), vec3(x + 0.27, 1.18, z + 0.09), 0.01));
	return pick(r, vec2(shutter + 0.014 * step(0.8, fract(p.x * 9.0)), BOARD));
}

float barrel(vec3 p, vec3 at, float r, float h) {
	p -= at;
	float bulge = r * (1.0 + 0.22 * (1.0 - pow(abs(p.y / h * 2.0 - 1.0), 2.0)));
	float d = max(length(p.xz) - bulge, max(-p.y, p.y - h));
	return max(d, -max(length(p.xz) - r * 0.84, h - 0.07 - p.y)) + 0.012 * step(0.86, fract(atan(p.x, p.z) * 2.6));
}

vec2 yard(vec3 p) {
	vec2 r = ground(p);
	r = pick(r, low_wall(p));
	if (p.z < 3.6) {
		r = pick(r, front(p, 3.55, 9.3, 2.0, 2.3, 0.0));
		r = pick(r, front(p, 9.75, 14.7, 2.0, 2.2, 1.0));
		r = pick(r, vec2(box(p, vec3(9.2, -0.2, -1.0), vec3(9.85, 2.0, 0.9), 0.0), VOID));
		r = pick(r, roof(p, 3.2, 9.42, 2.3, 1.95, -0.75));
		r = pick(r, roof(p, 9.62, 15.0, 2.26, 1.82, -0.8));
		r = pick(r, door(p, 13.4, 2.0));
		r = pick(r, door(p, 7.55, 2.0));
		r = pick(r, window(p, 5.2, 2.0, 1.0));
		r = pick(r, window(p, 11.0, 2.0, 0.0));
		// Lean-to with barrels on the right, a wheel and a trough on the left.
		r = pick(r, vec2(box(p, vec3(14.7, -0.2, 0.0), vec3(18.0, 1.5, 2.0), 0.02) + 0.02 * step(0.88, fract(p.x * 4.0)), BOARD));
		r = pick(r, roof(p, 14.85, 17.2, 2.2, 1.35, -0.6));
		r = pick(r, vec2(barrel(p, vec3(15.38, 0.0, 2.56), 0.24, 0.62), BOARD));
		r = pick(r, vec2(barrel(p, vec3(15.98, 0.0, 2.5), 0.27, 0.7), BOARD));
		float hoop = max(abs(length((p - vec3(15.38, 0.0, 2.56)).xz) - 0.275) - 0.02, min(abs(p.y - 0.17), abs(p.y - 0.46)) - 0.028);
		hoop = min(hoop, max(abs(length((p - vec3(15.98, 0.0, 2.5)).xz) - 0.31) - 0.02, min(abs(p.y - 0.18), abs(p.y - 0.52)) - 0.028));
		r = pick(r, vec2(hoop, IRON));
		vec3 w = p - vec3(3.5, 0.46, 2.72 - (p.y - 0.46) * 0.35);
		float ring = max(abs(length(w.xy) - 0.4) - 0.045, abs(w.z) - 0.045);
		float a = atan(w.x, w.y) / 6.2832 * 8.0;
		float spoke = max(max(abs(fract(a) - 0.5) * length(w.xy) * 0.78 - 0.025, length(w.xy) - 0.4), abs(w.z) - 0.025);
		r = pick(r, vec2(min(ring, min(spoke, max(length(w.xy) - 0.09, abs(w.z) - 0.07))), TIMBER));
	}
	if (p.x > 15.6) {
		// The neighbour's gable and stacked logs under it.
		r = pick(r, front(p, 17.0, 24.0, 5.0, 2.1, 0.0));
		r = pick(r, roof(p, 16.75, 24.0, 5.28, 1.8, -0.7));
		if (p.z > 2.8 && p.z < 5.4) {
			vec3 q = p - vec3(0.0, 0.13, 3.15);
			float row = clamp(floor(q.y / 0.21 + 0.5), 0.0, 3.0);
			float shift = mod(row, 2.0) * 0.13;
			float col = clamp(floor((q.z - shift) / 0.26 + 0.5), 0.0, 5.0 - row);
			vec2 c = vec2(q.y - row * 0.21, q.z - shift - col * 0.26);
			float end = 16.1 + 0.12 * hash(vec2(row, col));
			r = pick(r, vec2(max(length(c) - 0.105 - 0.02 * hash(vec2(col, row)), max(end - p.x, p.x - 17.0)) * 0.8, LOG));
		}
	}
	if (p.x < 3.2) {
		// A dead tree behind the wall.
		vec3 t = p + vec3(0.04 * sin(p.y * 6.0), 0.0, 0.0);
		float tree = cap(t, vec3(1.35, -0.2, 6.6), vec3(1.55, 1.3, 6.5), 0.2, 0.13);
		tree = min(tree, cap(t, vec3(1.55, 1.3, 6.5), vec3(2.3, 2.5, 6.5), 0.12, 0.04));
		tree = min(tree, cap(t, vec3(1.55, 1.2, 6.5), vec3(0.8, 2.3, 6.4), 0.1, 0.035));
		tree = min(tree, cap(t, vec3(1.9, 1.85, 6.5), vec3(1.75, 3.0, 6.4), 0.06, 0.02));
		tree = min(tree, cap(t, vec3(1.15, 1.8, 6.45), vec3(0.3, 2.1, 6.4), 0.05, 0.02));
		tree = min(tree, cap(t, vec3(2.1, 2.2, 6.5), vec3(2.75, 2.35, 6.5), 0.04, 0.015));
		r = pick(r, vec2(tree * 0.8, BARK));
	}
	if (p.z > 8.4) {
		r = pick(r, near_roof(p, -2.0, 7.4, 9.1, 0.4));
		r = pick(r, near_roof(p, 11.7, 22.0, 9.35, 0.45));
	}
	if (p.x > 17.2 && p.z > 6.2) {
		r = pick(r, near_roof(p, 17.4, 24.0, 6.9, 0.35));
	}
	return r;
}

const vec2 WELL = vec2(8.0, 6.5);
float ring_distance(vec2 p) { return (length((p - WELL) / vec2(0.98, 0.62)) - 1.0) * 0.66; }

vec2 well(vec3 p) {
	float edge = ring_distance(p.xz);
	float around = atan((p.x - WELL.x) / 0.98, (p.z - WELL.y) / 0.62);
	float row = floor(p.y / 0.19);
	float joint = abs(fract(around * 1.75 + row * 0.5 + 0.13 * hash(vec2(row, 1.0))) - 0.5) * 2.0;
	float course = abs(fract(p.y / 0.19) - 0.5) * 2.0;
	float bump = 0.03 * smoothstep(1.0, 0.8, joint) * smoothstep(1.0, 0.75, course) + 0.02 * noise(vec2(around * 5.0, p.y * 9.0));
	float wall = max(edge, -edge - 0.2);
	wall = max(wall, p.y - 0.5) - bump;
	vec2 r = vec2(wall * 0.75, STONE);
	float lip = max(max(edge - 0.05, -edge - 0.24), abs(p.y - 0.53) - 0.05) + 0.03 * smoothstep(0.9, 1.0, abs(fract(around * 1.3) - 0.5) * 2.0);
	r = pick(r, vec2(lip * 0.75, STONE));
	r = pick(r, vec2(max(edge + 0.1, p.y - 0.12), VOID));
	// Posts, windlass and what is left of the rope.
	r = pick(r, vec2(box(p, vec3(6.98, 0.0, 6.4), vec3(7.13, 1.5, 6.58), 0.02), TIMBER));
	r = pick(r, vec2(box(p, vec3(8.87, 0.0, 6.4), vec3(9.02, 1.5, 6.58), 0.02), TIMBER));
	r = pick(r, vec2(cap(p, vec3(6.85, 1.36, 6.49), vec3(9.2, 1.36, 6.49), 0.055, 0.055), LOG));
	float drum = max(length(p.yz - vec2(1.36, 6.49)) - 0.1 - 0.015 * sin(p.x * 60.0), abs(p.x - 7.75) - 0.24);
	r = pick(r, vec2(drum * 0.8, ROPE));
	r = pick(r, vec2(cap(p, vec3(9.2, 1.36, 6.49), vec3(9.22, 1.12, 6.66), 0.03, 0.03), IRON));
	return pick(r, vec2(cap(p, vec3(9.2, 1.12, 6.66), vec3(9.34, 1.12, 6.66), 0.035, 0.035), IRON));
}

vec2 grate(vec3 p) {
	float edge = ring_distance(p.xz);
	float bars = min(abs(fract(p.x * 4.6) - 0.5) / 4.6, abs(fract((p.z - 6.5) * 4.0 + 0.5) - 0.5) / 4.0) - 0.028;
	float d = max(max(bars, abs(p.y - 0.62) - 0.03), edge + 0.06);
	d = min(d, max(abs(edge + 0.09) - 0.035, abs(p.y - 0.62) - 0.04));
	d = min(d, box(p, vec3(7.75, 0.6, 6.98), vec3(8.25, 0.7, 7.08), 0.015));
	return vec2(d * 0.7, IRON);
}

vec2 rope(vec3 p) {
	float knots = 0.012 * sin((p.y + p.x) * 45.0);
	float d = cap(p, vec3(7.75, 1.3, 6.55), vec3(7.8, 0.12, 6.55), 0.04, 0.04);
	d = min(d, cap(p, vec3(7.75, 1.3, 6.55), vec3(7.06, 1.0, 6.62), 0.035, 0.035));
	d = min(d, max(abs(length((p.xy - vec2(7.06, 0.98)) * vec2(1.0, 0.7)) - 0.11) - 0.035, abs(p.z - 6.62) - 0.05));
	return vec2((d - knots) * 0.7, ROPE);
}

vec2 ladder(vec3 p) {
	float d = cap(p, vec3(8.2, 0.1, 6.35), vec3(8.15, 1.15, 6.2), 0.032, 0.032);
	d = min(d, cap(p, vec3(8.6, 0.1, 6.35), vec3(8.55, 1.15, 6.2), 0.032, 0.032));
	for (int i = 0; i < 4; i++) {
		float y = 0.25 + 0.24 * float(i);
		d = min(d, cap(p, vec3(8.2, y, 6.32 - y * 0.1), vec3(8.58, y, 6.32 - y * 0.1), 0.026, 0.026));
	}
	return vec2(d, PALE);
}

vec2 flasks(vec3 p) {
	float d = 9.0;
	for (int i = 0; i < 2; i++) {
		vec3 q = p - vec3(7.9 + 0.22 * float(i), 0.0, 6.5 + 0.1 * float(i));
		float body = length(vec3(q.x, max(abs(q.y - 0.13) - 0.05, 0.0), q.z)) - 0.095;
		d = min(d, min(body, cap(q, vec3(0.0, 0.2, 0.0), vec3(0.0, 0.34, 0.0), 0.035, 0.04)));
	}
	return vec2(d, p.y > 0.31 ? ROPE : IRON);
}

vec2 scene(vec3 p) {
	if (who == 5) { return flasks(p); }
	if (who == 1) { return well(p); }
	if (who == 2) { return grate(p); }
	if (who == 3) { return rope(p); }
	if (who == 4) { return ladder(p); }
	return yard(p);
}

vec3 normal_at(vec3 p, float e) {
	vec2 k = vec2(1.0, -1.0);
	return normalize(k.xyy * scene(p + k.xyy * e).x + k.yyx * scene(p + k.yyx * e).x + k.yxy * scene(p + k.yxy * e).x + k.xxx * scene(p + k.xxx * e).x);
}

vec3 albedo(vec3 p, vec3 n, float m) {
	float grime = fbm(p.xz * 1.9 + p.y * 1.3);
	if (m == COBBLE) {
		vec3 c = cobbles(p.xz * vec2(3.1, 3.5) + (noise(p.xz * 1.3) - 0.5) * 0.7);
		vec3 col = mix(vec3(0.23, 0.24, 0.28), vec3(0.36, 0.36, 0.385), hash(c.yz + 3.0));
		col = mix(col, vec3(0.33, 0.28, 0.24), step(0.86, hash(c.yz + 9.0)) * 0.4);
		col *= 0.75 + grime * 0.5;
		col = mix(vec3(0.1, 0.095, 0.1), col, smoothstep(0.02, 0.2, c.x));
		return col * mix(0.62, 1.0, smoothstep(0.05, 0.3, min(gutter(p.xz), puddle(p.xz) + 0.1)));
	}
	if (m == ASH) { return vec3(0.255, 0.258, 0.275) * (0.72 + grime * 0.5); }
	if (m == WATER) { return vec3(0.09, 0.1, 0.13) + 0.12 * smoothstep(0.62, 0.7, noise(p.xz * vec2(2.0, 9.0))); }
	if (m == STONE) {
		vec3 c = cobbles(p.y > 0.3 && n.y > 0.7 ? p.xz * 2.6 : vec2((p.x + p.z) * 2.6, p.y * 4.5));
		return mix(vec3(0.25, 0.255, 0.28), vec3(0.37, 0.365, 0.38), hash(c.yz)) * (0.65 + grime * 0.6) + vec3(0.07) * smoothstep(0.6, 1.0, n.y);
	}
	if (m == TIMBER) { return mix(vec3(0.15, 0.115, 0.095), vec3(0.24, 0.18, 0.14), noise(vec2((p.x + p.z) * 24.0, p.y * 3.0))); }
	if (m == PLASTER) {
		float streak = noise(vec2(p.x * 9.0, p.y * 1.2));
		vec3 col = vec3(0.45, 0.43, 0.39) * (0.6 + grime * 0.45 + streak * 0.2);
		col *= mix(0.5, 1.0, smoothstep(0.42, 0.85, p.y + streak * 0.25));
		return mix(col, vec3(0.27, 0.2, 0.16), smoothstep(0.66, 0.7, fbm(p.xy * vec2(2.2, 3.0) + 5.0)));
	}
	if (m == SHINGLE) {
		vec3 col = mix(vec3(0.17, 0.17, 0.2), vec3(0.28, 0.26, 0.27), hash(floor(p.xz * vec2(3.6, 4.4))));
		return mix(col, vec3(0.33, 0.33, 0.35), smoothstep(0.55, 0.72, fbm(p.xz * vec2(1.1, 2.0) + 2.0)) * 0.6);
	}
	if (m == BOARD) { return mix(vec3(0.19, 0.14, 0.11), vec3(0.34, 0.26, 0.2), noise(vec2((p.x + p.z) * 21.0, p.y * 4.0))); }
	if (m == IRON) { return mix(vec3(0.2, 0.21, 0.24), vec3(0.32, 0.17, 0.11), smoothstep(0.45, 0.7, noise(p.xz * 9.0 + p.y * 7.0))); }
	if (m == LOG) {
		if (abs(n.x) > 0.7) { return vec3(0.47, 0.36, 0.26) * (0.75 + 0.25 * sin(length(fract(p.yz * 4.0) - 0.5) * 40.0)); }
		return mix(vec3(0.17, 0.13, 0.11), vec3(0.3, 0.23, 0.18), noise(vec2(p.x * 3.0, (p.y + p.z) * 20.0)));
	}
	if (m == ROPE) { return mix(vec3(0.33, 0.27, 0.19), vec3(0.52, 0.44, 0.32), step(0.5, fract((p.x + p.y) * 9.0))); }
	if (m == BARK) { return mix(vec3(0.16, 0.14, 0.14), vec3(0.32, 0.29, 0.28), noise(vec2(p.x * 22.0, p.y * 3.0))); }
	if (m == PALE) { return vec3(0.7, 0.7, 0.72); }
	return vec3(0.02, 0.02, 0.028);
}

void fragment() {
	vec2 at = origin + FRAGCOORD.xy / image_size * extent;
	vec3 dir = normalize(vec3(0.0, -1.0, -1.0));
	float top = 3.6;
	vec3 ro = vec3(at.x, top, at.y + top);
	float px = extent.x / image_size.x;
	float t = 0.0;
	vec2 hit = vec2(1.0, 0.0);
	bool found = false;
	for (int i = 0; i < 220; i++) {
		hit = scene(ro + dir * t);
		if (hit.x < px * 0.3) { found = true; break; }
		t += hit.x * 0.75;
		if (t > 5.6) { break; }
	}
	if (who == 0) { found = true; }
	COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	if (found) {
		vec3 p = ro + dir * t;
		vec3 n = normal_at(p, px * 2.0);
		if (debug == 2) {
			vec3 l = normalize(vec3(n.x, -n.z, n.y * 1.15 + max(n.z, 0.0) * 0.75 + 0.12));
			COLOR.rgb = l * 0.5 + 0.5;
		} else {
			float ao = 0.0;
			for (int i = 1; i <= 5; i++) {
				float s = 0.045 * float(i) * (0.6 + 0.4 * float(i));
				ao += max(s - scene(p + n * s).x / 0.75, 0.0) / s * 0.2;
			}
			vec3 sky = normalize(vec3(-0.5, 0.8, 0.45));
			float light = clamp(dot(n, sky) * 0.6 + 0.4, 0.0, 1.0);
			light = mix(light, smoothstep(0.38, 0.62, light), 0.45) * clamp(1.0 - ao * 0.95, 0.12, 1.0);
			vec3 col = albedo(p, n, hit.y) * (0.42 + light * 0.85);
			// Engraved strokes thicken where the light leaves the form.
			float stroke = step(0.56, fract((at.x * 0.6 + at.y) * 32.0 / 3.0));
			col *= 1.0 - 0.3 * stroke * smoothstep(0.5, 0.25, light) * float(hit.y != VOID && hit.y != WATER);
			col *= mix(0.35, 1.0, smoothstep(0.05, 0.3, -dot(n, dir)));
			// Beyond the yard the drawing sinks into soot.
			float out_x = max(2.6 - p.x, p.x - 17.6);
			float far = max(out_x, max(p.z - 8.7, 0.0));
			if (who == 0) { col *= mix(1.0, hit.y == SHINGLE || hit.y == TIMBER ? 0.5 : 0.2, smoothstep(0.0, 2.6, far)); }
			COLOR.rgb = pow(clamp(col, 0.0, 1.0), vec3(1.0 / 1.35));
		}
	}
}
