shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Every room but the well yard, grown from its plan, so a painted wall always stands where the game has one.
// Units and view are those of well_yard.gdshader: one tile, a point lands at (x, z - y).

uniform vec2 image_size = vec2(2560.0, 1408.0);
uniform sampler2D plan : filter_nearest, repeat_disable; // red kind of cell, green height of the wall, blue furniture, alpha distance to the floor
uniform int who = 0; // 0 house, 1 forest, 2 mine, 3 crypt, 4 village, 5 kilns
uniform int debug = 0; // 2 light normals
uniform float seed = 0.0;
uniform float wet = 0.0;
uniform float rails = 0.0;
uniform int prop = 0; // above 0: only this thing, two tiles by two, on nothing
uniform vec4 rug = vec4(0.0); // from and to, in tiles

const float FLOOR = 1.0;
const float WALL = 2.0;
const float TOP = 3.0;
const float TIMBER = 4.0;
const float STONE = 5.0;
const float CLOTH = 6.0;
const float COAL = 7.0;
const float IRON = 8.0;
const float FIRE = 9.0;
const float WATER = 10.0;
const float CUT = 11.0;
const float ROOT = 12.0;
const float VOID = 13.0;
const float ASH = 14.0;
const float MOSS = 15.0;
const float WAX = 16.0;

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
float smin_(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}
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

vec4 cell(ivec2 c) {
	c = clamp(c, ivec2(0), ivec2(19, 10));
	vec4 v = floor(texelFetch(plan, c, 0) * 255.0 + 0.5);
	// 16 marks a doorstep: it is floor like any other.
	return vec4(v.r, v.g / 100.0, v.b, v.a);
}

float trunk(vec3 q, float r, float h, float s) {
	q.x -= 0.07 * sin(q.y * 1.7 + s * 6.0) + q.y * (s - 0.5) * 0.16;
	float a = atan(q.x, q.z);
	float flare = r * (1.0 + 0.8 * exp(-max(q.y, 0.0) * 7.0) * (0.6 + 0.4 * cos(a * 5.0 + s * 9.0)));
	float groove = abs(fract(a * 1.9 + noise(vec2(a * 3.0, q.y * 3.0)) * 1.2) - 0.5) * 2.0;
	float d = max(length(q.xz) - flare - 0.03 * smoothstep(0.15, 0.7, groove), q.y - h - 0.16 * noise(q.xz * 14.0));
	return d;
}

// Things people touch. The numbers are given out in rooms.mjs.
vec2 thing(vec3 p, float kind) {
	vec2 r = vec2(9.0, STONE);
	if (kind == 20.0) { // stove of the refuge
		float brick = 0.012 * smoothstep(0.85, 1.0, max(abs(fract(p.y / 0.15) - 0.5), abs(fract(p.x * 3.0 + 0.5 * floor(p.y / 0.15)) - 0.5)) * 2.0);
		float d = box(p, vec3(-0.6, 0.0, -0.4), vec3(0.6, 0.78, 0.4), 0.03) + brick;
		d = min(d, box(p, vec3(-0.2, 0.7, -0.4), vec3(0.24, 1.02, -0.02), 0.02) + brick);
		d = max(d, -max(box(p, vec3(-0.27, 0.12, 0.0), vec3(0.27, 0.44, 0.6), 0.1), -0.3 - p.z));
		r = pick(r, vec2(d, STONE));
		r = pick(r, vec2(box(p, vec3(-0.66, 0.76, -0.44), vec3(0.66, 0.84, 0.46), 0.02), STONE));
		r = pick(r, vec2(box(p, vec3(-0.27, 0.1, 0.0), vec3(0.27, 0.2 + 0.12 * noise(p.xy * 12.0), 0.3), 0.04), FIRE));
		r = pick(r, vec2(max(length((p - vec3(0.38, 0.95, 0.12)) * vec3(1.0, 1.1, 1.0)) - 0.15, p.y - 1.02), IRON));
	} else if (kind == 21.0) { // a grave: a stone and a mound
		r = pick(r, vec2(max(box(p, vec3(-0.27, 0.0, -0.3), vec3(0.27, 0.72, -0.16), 0.03), length(p.xy - vec2(0.0, 0.42)) - 0.36) + 0.012 * noise(p.xy * 11.0), STONE));
		r = pick(r, vec2(box(p, vec3(-0.17, 0.46, -0.2), vec3(0.17, 0.49, -0.148), 0.0), VOID));
		r = pick(r, vec2(box(p, vec3(-0.17, 0.36, -0.2), vec3(0.1, 0.39, -0.148), 0.0), VOID));
		r = pick(r, vec2((length((p - vec3(0.0, 0.0, 0.2)) * vec3(1.0, 1.9, 0.85)) - 0.34 - 0.05 * noise(p.xz * 11.0)) * 0.5, ASH));
	} else if (kind == 22.0) { // ladder
		vec3 q = p - vec3(0.0, 0.0, -0.3 - p.y * 0.12);
		r = pick(r, vec2(box(vec3(abs(q.x) - 0.24, q.yz), vec3(-0.04, 0.0, -0.04), vec3(0.04, 1.0, 0.04), 0.01) * 0.9, TIMBER));
		r = pick(r, vec2(box(vec3(q.x, mod(q.y, 0.24) - 0.12, q.z), vec3(-0.24, -0.03, -0.03), vec3(0.24, 0.03, 0.03), 0.01) * 0.9 + 9.0 * step(0.96, q.y), CUT));
	} else if (kind == 23.0) { // clean bowls, one in another
		vec3 q = vec3(p.x, p.y - clamp(floor(p.y / 0.1), 0.0, 5.0) * 0.1, p.z);
		r = pick(r, vec2(max(length((q - vec3(0.0, 0.1, 0.0)) * vec3(1.0, 1.7, 1.0)) - 0.17, q.y - 0.1) * 0.6, STONE));
		r = pick(r, vec2(length((p - vec3(0.0, 0.66, 0.0)) * vec3(1.0, 5.0, 1.0)) - 0.11, IRON));
	} else if (kind == 24.0) { // a slab covered in scratches
		float d = box(p, vec3(-0.4, 0.0, -0.42), vec3(0.4, 0.95, -0.2), 0.08) - 0.05 * noise(p.xy * 4.0);
		r = pick(r, vec2(d * 0.8, STONE));
		vec2 q = vec2(mod(p.x + 0.02 * sin(p.y * 30.0), 0.09) - 0.045, mod(p.y, 0.2) - 0.1);
		r = pick(r, vec2(max(max(d - 0.012, max(abs(q.x) - 0.014, abs(q.y) - 0.065)), max(abs(p.x) - 0.32, abs(p.y - 0.52) - 0.33)), CUT));
	} else if (kind == 25.0) { // moss on a stone
		r = pick(r, vec2((length(p * vec3(1.0, 1.6, 1.1)) - 0.27 - 0.07 * noise(p.xz * 16.0)) * 0.6, MOSS));
	} else if (kind == 26.0) { // sticks
		for (int i = 0; i < 5; i++) {
			float a = float(i) * 0.37 - 0.7;
			vec3 h = vec3(cos(a), 0.0, sin(a)) * 0.36;
			vec3 up = vec3(0.0, 0.05 + 0.045 * float(i), 0.0);
			r = pick(r, vec2(cap(p, up - h, up + h + vec3(0.0, 0.05, 0.0), 0.038, 0.026), TIMBER));
		}
	} else if (kind == 27.0) { // a dropped shirt
		float d = box(p, vec3(-0.2, -0.02, -0.2), vec3(0.2, 0.09, 0.24), 0.05);
		d = min(d, box(vec3(abs(p.x), p.yz), vec3(0.12, -0.02, -0.2), vec3(0.4, 0.08, -0.04), 0.04));
		r = pick(r, vec2((d - 0.05 * noise(p.xz * 9.0)) * 0.6, WAX));
	} else if (kind == 28.0) { // a lump of fat in a rag
		r = pick(r, vec2((length(p * vec3(1.0, 1.4, 1.1)) - 0.2 - 0.05 * noise(p.xz * 8.0 + p.y * 6.0)) * 0.6, WAX));
		r = pick(r, vec2(box(p, vec3(-0.27, 0.0, -0.2), vec3(0.27, 0.05, 0.24), 0.02), CLOTH));
	} else if (kind == 29.0) { // a coil of rope
		for (int i = 0; i < 3; i++) {
			vec2 q = vec2(length(p.xz * vec2(1.0, 1.1)) - 0.25 + 0.02 * float(i), p.y - 0.05 - 0.085 * float(i));
			r = pick(r, vec2(length(q) - 0.052 - 0.01 * sin(atan(p.x, p.z) * 26.0 + p.y * 30.0), CUT));
		}
	} else if (kind == 30.0) { // what is left of a person who has a name
		r = pick(r, vec2((length((p - vec3(0.0, -0.02, 0.05)) * vec3(0.8, 1.9, 1.05)) - 0.33 - 0.06 * noise(p.xz * 9.0)) * 0.5, ASH));
		r = pick(r, vec2(cap(p, vec3(-0.18, 0.12, 0.12), vec3(0.12, 0.2, 0.16), 0.028, 0.028), WAX));
		r = pick(r, vec2(box(p, vec3(0.08, 0.1, -0.06), vec3(0.2, 0.28, -0.02), 0.01), IRON));
		r = pick(r, vec2((length(p - vec3(-0.05, 0.2, -0.02)) - 0.055), FIRE));
	} else if (kind == 31.0) { // jar of resin
		float a = length(p.xz);
		r = pick(r, vec2(max(a - 0.17 + 0.05 * smoothstep(0.22, 0.34, p.y), abs(p.y - 0.2) - 0.2), STONE));
		r = pick(r, vec2(max(a - 0.1, abs(p.y - 0.4) - 0.02), WAX));
	} else if (kind == 32.0) { // charcoal
		vec3 c = cobbles(vec2(p.x, p.z - p.y) * 7.0);
		r = pick(r, vec2((length(p * vec3(1.0, 1.5, 1.1)) - 0.26 - 0.07 * smoothstep(0.0, 0.4, c.x)) * 0.5, COAL));
	} else if (kind == 33.0) { // names burnt into boards
		r = pick(r, vec2(box(vec3(abs(p.x) - 0.36, p.yz), vec3(-0.05, 0.0, -0.05), vec3(0.05, 1.12, 0.05), 0.02), TIMBER));
		float boards = box(vec3(p.x, mod(p.y, 0.23) - 0.115, p.z), vec3(-0.46, -0.095, 0.04), vec3(0.46, 0.095, 0.09), 0.01);
		r = pick(r, vec2(max(boards, max(0.36 - p.y, p.y - 1.05)), CUT));
		vec2 q = vec2(mod(p.x, 0.1) - 0.05, mod(p.y, 0.23) - 0.115);
		r = pick(r, vec2(max(max(abs(q.x) - 0.03 * hash(floor(p.xy * vec2(10.0, 4.35))), abs(q.y) - 0.035), max(abs(p.z - 0.08) - 0.018, max(abs(p.x) - 0.38, max(0.4 - p.y, p.y - 1.0)))), VOID));
	} else if (kind == 34.0 || kind == 35.0) { // the way into the mine, fallen in or dug out
		r = pick(r, vec2(box(vec3(abs(p.x) - 0.52, p.yz), vec3(-0.09, 0.0, -0.3), vec3(0.09, 1.0, -0.1), 0.02), TIMBER));
		r = pick(r, vec2(box(p, vec3(-0.72, 0.98, -0.32), vec3(0.72, 1.17, -0.06), 0.02), TIMBER));
		r = pick(r, vec2(box(p, vec3(-0.45, 0.0, -0.4), vec3(0.45, 1.0, -0.24), 0.0), VOID));
		vec3 c = cobbles(vec2(p.x, p.z - p.y) * 3.6);
		vec3 q = kind == 34.0 ? p - vec3(0.0, 0.0, -0.1) : vec3(abs(p.x) - 0.62, p.y, p.z - 0.05);
		float heap = length(q * vec3(kind == 34.0 ? 0.75 : 1.3, kind == 34.0 ? 0.72 : 1.4, 1.1)) - (kind == 34.0 ? 0.46 : 0.24) - 0.09 * smoothstep(0.0, 0.4, c.x);
		r = pick(r, vec2(heap * 0.5, STONE));
	} else if (kind == 36.0) { // tally of the crew, nailed to a prop
		r = pick(r, vec2(trunk(p + vec3(0.0, 0.0, 0.2), 0.12, 1.1, 0.4) * 0.7, TIMBER));
		r = pick(r, vec2(box(p, vec3(-0.3, 0.42, -0.08), vec3(0.3, 0.92, -0.02), 0.01), CUT));
		vec2 q = vec2(mod(p.x, 0.075) - 0.0375, mod(p.y, 0.15) - 0.075);
		r = pick(r, vec2(max(max(abs(q.x) - 0.012, abs(q.y) - 0.05), max(abs(p.z + 0.02) - 0.015, max(abs(p.x) - 0.24, abs(p.y - 0.675) - 0.2))), VOID));
	} else if (kind == 37.0) { // a cradle of roots
		float d = 9.0;
		for (int i = 0; i < 8; i++) {
			float x = (float(i) - 3.5) * 0.11;
			vec2 q = vec2(length((p.yz - vec2(0.42, 0.0)) * vec2(1.0, 1.05)) - 0.29, p.x - x - 0.03 * sin(p.z * 14.0 + float(i)));
			d = min(d, max(length(q) - 0.035, p.y - 0.46));
		}
		d = min(d, length(vec2(length((p.xz) * vec2(0.66, 1.0)) - 0.29, p.y - 0.46)) - 0.05);
		r = pick(r, vec2(d * 0.7, ROOT));
		r = pick(r, vec2(box(p, vec3(-0.12, 0.2, -0.05), vec3(0.08, 0.34, 0.06), 0.05), CLOTH));
	} else if (kind == 38.0) { // a hole with a ladder's end in it
		float ring = length(p.xz * vec2(0.85, 1.15)) - 0.42;
		vec3 c = cobbles(vec2(p.x, p.z - p.y) * 4.4);
		r = pick(r, vec2(max(abs(ring) - 0.1, p.y - 0.07 - 0.1 * smoothstep(0.0, 0.4, c.x)) * 0.6, STONE));
		r = pick(r, vec2(max(ring, p.y - 0.02), VOID));
		r = pick(r, vec2(box(vec3(abs(p.x) - 0.17, p.y, p.z + 0.25), vec3(-0.035, 0.0, -0.035), vec3(0.035, 0.42, 0.035), 0.01), TIMBER));
		r = pick(r, vec2(box(p, vec3(-0.17, 0.2, -0.27), vec3(0.17, 0.25, -0.22), 0.01), CUT));
	} else if (kind == 39.0) { // plate on a low stone
		r = pick(r, vec2(box(p, vec3(-0.3, 0.0, -0.18), vec3(0.3, 0.24 - p.z * 0.4, 0.2), 0.03) * 0.8, STONE));
		r = pick(r, vec2(box(p, vec3(-0.22, 0.0, -0.11), vec3(0.22, 0.262 - p.z * 0.4, 0.14), 0.01) * 0.8, IRON));
	} else if (kind == 40.0) { // the door of the crypt, without a handle
		r = pick(r, vec2(box(p, vec3(-0.62, 0.0, -0.4), vec3(0.62, 1.42, -0.1), 0.02), STONE));
		float leaf = box(vec3(abs(p.x) - 0.23, p.yz), vec3(-0.215, 0.06, -0.2), vec3(0.215, 1.22, -0.05), 0.01);
		r = pick(r, vec2(leaf + 0.02 * smoothstep(0.1, 0.0, abs(length(p.xy - vec2(0.0, 0.72)) - 0.3)), IRON));
		r = pick(r, vec2(box(p, vec3(-0.75, 0.0, -0.2), vec3(0.75, 0.07, 0.14), 0.02), STONE));
	} else if (kind == 41.0) { // a threshold with the light of outside on it
		r = pick(r, vec2(box(p, vec3(-0.46, 0.0, -0.12), vec3(0.46, 0.07, 0.12), 0.02), TIMBER));
		r = pick(r, vec2(box(p, vec3(-0.42, -0.02, 0.14), vec3(0.42, 0.012, 0.4), 0.0), WAX));
	} else if (kind == 42.0) { // a handful of nameless ash
		r = pick(r, vec2((length(p * vec3(1.0, 1.9, 1.15)) - 0.22 - 0.04 * noise(p.xz * 14.0)) * 0.5, ASH));
	} else if (kind == 43.0) { // a pouch of salt
		r = pick(r, vec2((length((p - vec3(0.0, 0.1, 0.0)) * vec3(1.0, 1.15, 1.0)) - 0.17 - 0.03 * noise(p.xz * 11.0 + p.y * 9.0)) * 0.7, CLOTH));
		r = pick(r, vec2(length((p - vec3(0.0, 0.24, 0.03)) * vec3(1.0, 1.4, 1.0)) - 0.1, WAX));
	}
	return r;
}

// The middle of a group of two by two cells, seen from one of them.
vec2 to_middle(ivec2 c, float kind) {
	return vec2(cell(c + ivec2(1, 0)).b == kind ? 0.5 : -0.5, cell(c + ivec2(0, 1)).b == kind ? 0.5 : -0.5);
}

// What stands on a blocked floor cell. The kind is chosen for each room in rooms.mjs.
vec2 furniture(vec3 p, float kind, float s) {
	vec2 r = vec2(9.0, TIMBER);
	if (kind == 1.0) { // half of a long table, bowls on it
		r = pick(r, vec2(box(p, vec3(-0.5, 0.4, -0.34), vec3(0.5, 0.47, 0.36), 0.01) + 0.01 * step(0.9, fract(p.z * 5.0)), TIMBER));
		r = pick(r, vec2(box(vec3(abs(p.x) - 0.38, p.y, abs(p.z) - 0.26), vec3(-0.05, 0.0, -0.05), vec3(0.05, 0.4, 0.05), 0.01), TIMBER));
		float bowl = max(length((p - vec3(0.1, 0.53, 0.05)) * vec3(1.0, 1.3, 1.0)) - 0.12, p.y - 0.545);
		r = pick(r, vec2(max(bowl, -(length((p - vec3(0.1, 0.56, 0.05)) * vec3(1.0, 1.3, 1.0)) - 0.1)), IRON));
	} else if (kind == 2.0) { // shelves against the wall
		float d = box(p, vec3(-0.48, 0.0, -0.45), vec3(0.48, 1.25, -0.02), 0.01);
		d = max(d, -box(vec3(p.x, mod(p.y, 0.4) - 0.2, p.z), vec3(-0.42, -0.14, -0.38), vec3(0.42, 0.16, 0.2), 0.0));
		r = pick(r, vec2(d, TIMBER));
		vec3 q = vec3(mod(p.x, 0.22) - 0.11, mod(p.y, 0.4) - 0.14, p.z + 0.16);
		float jar = length(vec3(q.x, max(abs(q.y) - 0.05, 0.0), q.z)) - 0.045 - 0.03 * hash(floor(p.xy / vec2(0.22, 0.4)) + s);
		r = pick(r, vec2(max(jar, max(abs(p.x) - 0.4, p.y - 1.2)), hash(floor(p.xy / vec2(0.22, 0.4))) > 0.5 ? IRON : CLOTH));
	} else if (kind == 3.0) { // half of a bed
		r = pick(r, vec2(box(p, vec3(-0.5, 0.0, -0.4), vec3(0.5, 0.26, 0.4), 0.02), TIMBER));
		r = pick(r, vec2(box(p, vec3(-0.5, 0.24, -0.36), vec3(0.5, 0.39 + 0.05 * noise(p.xz * 5.0), 0.36), 0.05), CLOTH));
	} else if (kind == 4.0) { // chest
		r = pick(r, vec2(box(p, vec3(-0.38, 0.0, -0.24), vec3(0.38, 0.42, 0.24), 0.03), TIMBER));
		r = pick(r, vec2(box(vec3(abs(p.x) - 0.24, p.yz), vec3(-0.03, 0.0, -0.26), vec3(0.03, 0.44, 0.26), 0.01), IRON));
	} else if (kind == 5.0) { // charcoal kiln: turf over logs, a mouth and a vent
		float a = atan(p.x, p.z);
		float turf = 0.05 * smoothstep(0.0, 0.4, cobbles(vec2(a * 2.6, p.y * 3.6)).x) + 0.05 * noise(p.xz * 5.0 + p.y * 3.0);
		float d = length(p * vec3(1.0, 0.86, 1.05)) - 0.92 - turf;
		d = max(d, -(length(p.xz) - 0.17));
		d = max(d, -(length((p - vec3(0.0, 0.16, 0.95)) * vec3(1.0, 0.9, 0.7)) - 0.24));
		r = pick(r, vec2(d * 0.7, COAL));
		r = pick(r, vec2(max(length(p - vec3(0.0, 0.05, 0.7)) - 0.24, p.y - 0.14 - 0.05 * noise(p.xz * 20.0)), FIRE));
		r = pick(r, vec2(box(p, vec3(-0.34, 0.36, 0.84), vec3(0.34, 0.46, 1.0), 0.03), STONE));
	} else if (kind == 6.0) { // heap of stones
		vec3 c = cobbles(p.xz * 3.4 + p.y);
		r = pick(r, vec2((length(p * vec3(1.0, 1.5, 1.05)) - 0.44 - 0.08 * smoothstep(0.0, 0.4, c.x)) * 0.6, STONE));
	} else if (kind == 7.0) { // stacked logs
		vec3 q = p - vec3(0.0, 0.12, 0.0);
		float row = clamp(floor(q.y / 0.2 + 0.5), 0.0, 3.0);
		float col = clamp(floor((q.z - mod(row, 2.0) * 0.12) / 0.24 + 0.5), -1.0, 1.0);
		float d = length(vec2(q.y - row * 0.2, q.z - mod(row, 2.0) * 0.12 - col * 0.24)) - 0.1 - 0.015 * hash(vec2(row, col));
		r = pick(r, vec2(max(d, abs(p.x) - 0.47), abs(p.x) > 0.455 ? CUT : TIMBER));
	} else if (kind == 8.0) { // mine prop: two posts and a cap
		float d = trunk(p, 0.13, 0.86, s);
		r = pick(r, vec2(d * 0.7, TIMBER));
		r = pick(r, vec2(cap(p, vec3(-0.42, 0.9, 0.0), vec3(0.42, 0.93, 0.0), 0.09, 0.08), TIMBER));
	} else if (kind == 9.0) { // kneeling stone knight on a plinth
		r = pick(r, vec2(box(p, vec3(-0.36, 0.0, -0.32), vec3(0.36, 0.16, 0.34), 0.02), STONE));
		float d = cap(p, vec3(0.0, 0.2, -0.05), vec3(0.0, 0.62, 0.0), 0.24, 0.17);
		d = min(d, cap(vec3(abs(p.x), p.yz), vec3(0.17, 0.6, 0.0), vec3(0.06, 0.4, 0.24), 0.08, 0.06));
		d = min(d, length((p - vec3(0.0, 0.82, 0.06)) * vec3(1.1, 0.95, 1.0)) - 0.12);
		d = min(d, cap(p, vec3(0.0, 0.16, 0.27), vec3(0.0, 0.66, 0.25), 0.03, 0.03));
		d = min(d, cap(p, vec3(-0.1, 0.52, 0.255), vec3(0.1, 0.52, 0.255), 0.025, 0.025));
		r = pick(r, vec2(d - 0.012 * noise(p.xy * 17.0), STONE));
	} else if (kind == 10.0) { // broken burnt trunk
		r = pick(r, vec2(trunk(p, 0.2 + 0.08 * s, 0.5 + 0.35 * s, s) * 0.65, p.y > 0.48 + 0.35 * s ? CUT : TIMBER));
	} else if (kind == 11.0) { // rough pillar of rock
		r = pick(r, vec2((length(p.xz) - 0.36 - 0.13 * fbm(vec2(atan(p.x, p.z) * 1.6 + s * 9.0, p.y * 3.0)) + 0.1 * p.y) * 0.6, STONE));
		r.x = max(r.x, p.y - 0.85);
	} else if (kind == 12.0) { // fence post with a crossbeam and a rag
		r = pick(r, vec2(cap(p, vec3(0.0, -0.1, 0.0), vec3(0.03, 0.88, 0.0), 0.09, 0.075), TIMBER));
		r = pick(r, vec2(cap(p, vec3(-0.27, 0.68, 0.05), vec3(0.3, 0.74, 0.05), 0.04, 0.035), TIMBER));
		r = pick(r, vec2(box(p, vec3(0.1, 0.36, 0.06), vec3(0.26, 0.7, 0.085), 0.01) + 0.01 * sin(p.y * 40.0), CLOTH));
	} else if (kind == 13.0) { // roots grown out of the floor, thick as arms
		float d = 9.0;
		for (int i = 0; i < 7; i++) {
			float a = float(i) * 0.9 + s * 6.0;
			float reach = 0.34 + 0.16 * hash(vec2(float(i), s));
			vec3 foot = vec3(cos(a) * reach, -0.03, sin(a) * reach * 0.85);
			vec3 knee = vec3(cos(a + 0.5) * reach * 0.6, 0.2 + 0.16 * hash(vec2(s, float(i))), sin(a + 0.5) * reach * 0.5);
			d = smin_(d, cap(p, foot, knee, 0.035, 0.06), 0.05);
			d = smin_(d, cap(p, knee, vec3(cos(a) * 0.05, 0.72 + 0.2 * s, sin(a) * 0.05), 0.06, 0.075), 0.06);
		}
		d = smin_(d, length((p - vec3(0.02, 0.36, 0.06)) * vec3(1.0, 0.75, 1.0)) - 0.17, 0.08);
		r = pick(r, vec2((d - 0.014 * noise(vec2(atan(p.x, p.z) * 9.0, p.y * 5.0))) * 0.7, ROOT));
	}
	return r;
}

vec2 near_roof(vec3 p, float x0, float x1, float z, float eave) {
	float along = p.z - z;
	float course = along * 2.7;
	float row = floor(course);
	float tab = p.x * 2.3 + row * 0.5 + hash(vec2(row, x0)) * 0.5;
	float id = hash(vec2(floor(tab), row));
	float height = eave + max(along, 0.0) * 0.16 + (1.0 - fract(course)) * 0.13 + (id - 0.5) * 0.09;
	height -= 0.12 * smoothstep(0.1, 0.02, 0.5 - abs(fract(tab) - 0.5));
	height -= 0.2 * step(0.93, id);
	vec2 r = vec2(max(max((p.y - height) * 0.6, eave - 0.3 - p.y), max(-along, max(x0 - p.x, p.x - x1))), TOP);
	r = pick(r, vec2(box(p, vec3(x0 - 0.08, eave - 0.2, z - 0.12), vec3(x1 + 0.08, eave + 0.17 + 0.03 * noise(vec2(p.x * 2.0, 1.0)), z + 0.02), 0.03), TIMBER));
	for (int i = 0; i < 2; i++) {
		float x = i == 0 ? x0 : x1;
		r = pick(r, vec2(box(p, vec3(x - 0.09, eave - 0.2, z - 0.1), vec3(x + 0.09, eave + 0.3 + max(along, 0.0) * 0.16, z + 6.0), 0.03) * 0.9, TIMBER));
	}
	return r;
}

float ground_height(vec2 p) {
	if (who == 0) {
		float plank = abs(fract(p.y * 3.0) - 0.5) * 2.0;
		float butt = abs(fract(p.x * 0.42 + hash(vec2(floor(p.y * 3.0), seed)) * 3.0) - 0.5) * 2.0;
		return -0.02 * smoothstep(0.9, 1.0, plank) - 0.02 * smoothstep(0.985, 1.0, butt) + 0.006 * noise(p * vec2(3.0, 30.0));
	}
	if (who == 3) {
		vec2 q = p * vec2(1.25, 1.6) + vec2(0.5 * mod(floor(p.y * 1.6), 2.0), 0.0);
		vec2 e = abs(fract(q) - 0.5) * 2.0;
		return -0.05 * smoothstep(0.9, 1.0, max(e.x, e.y)) + (hash(floor(q)) - 0.5) * 0.045 + 0.03 * smoothstep(0.6, 0.8, fbm(p * 1.4 + seed));
	}
	vec3 c = cobbles(p * 3.3 + (noise(p * 1.3) - 0.5));
	float loose = smoothstep(0.0, 0.5, c.x) * 0.07 * step(who == 2 ? 0.35 : 0.72, hash(c.yz + seed));
	return loose + 0.12 * fbm(p * 1.6 + seed) + 0.03 * noise(p * 12.0);
}

vec2 scene(vec3 p) {
	if (prop > 0) { return thing(p, float(prop)); }
	float h = ground_height(p.xz);
	vec2 r = vec2((p.y - h) * 0.6, FLOOR);
	if (wet > 0.0) {
		float level = 0.012 + 0.1 * smoothstep(0.48, 0.66, fbm(p.xz * 0.55 + seed)) * wet;
		if (h < level) { r = vec2((p.y - level) * 0.7, WATER); }
	}
	ivec2 at = ivec2(floor(p.xz));
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 c = at + ivec2(x, y);
			vec4 v = cell(c);
			if (v.r == 0.0) { continue; }
			vec3 q = p - vec3(float(c.x) + 0.5, 0.0, float(c.y) + 0.5);
			float s = hash(vec2(c) + seed);
			if (v.r > 1.0) {
				if (v.b == 5.0) {
					q.xz -= to_middle(c, 5.0);
					s = 0.5;
				}
				r = pick(r, furniture(q, v.b, s));
				continue;
			}
			if (who == 4 && c.y > 8 && v.g > 1.0) { continue; }
			float d = box(q, vec3(-0.5, -0.3, -0.5), vec3(0.5, v.g, 0.5), 0.0);
			if (who == 4 && v.g > 1.0) {
				float course = (float(c.y) + 1.0 - p.z) * 2.7;
				float tab = p.x * 2.3 + floor(course) * 0.5;
				float slate = (1.0 - fract(course)) * 0.1 + 0.08 * hash(vec2(floor(tab), floor(course))) - 0.1 * step(0.46, abs(fract(tab) - 0.5));
				float lid = max(box(q, vec3(-0.5, v.g - 0.16, -0.5), vec3(0.5, v.g + 0.25, 0.68), 0.0), p.y - v.g - slate);
				r = pick(r, vec2(lid * 0.6, TOP));
			}
			if (who == 1) {
				// Undergrowth with trunks in it; deeper in there are only trunks.
				float bank = (d + 0.18 - 0.42 * fbm(p.xz * 2.3 + p.y * 1.6 + seed)) * 0.5;
				bank = max(bank, (p.y - 0.28 - 0.4 * noise(p.xz * 3.0)) * 0.6);
				r = pick(r, vec2(bank, TOP));
				vec3 t = q - vec3((s - 0.5) * 0.5, 0.0, (hash(vec2(c) + 5.0) - 0.5) * 0.5);
				r = pick(r, vec2(trunk(t, 0.13 + 0.1 * s, v.g * 1.25, s) * 0.6, WALL));
			} else if (who == 2 || who == 5) {
				float rough = 0.34 * fbm(vec2(p.x + p.z * 0.7, p.y * 1.3 + p.z * 0.4) * 1.5 + seed) + 0.09 * smoothstep(0.0, 0.5, cobbles(vec2(p.x + p.z, p.y * 1.4) * 2.6).x);
				r = pick(r, vec2((d + 0.24 - rough) * 0.5, p.y > v.g - 0.2 ? TOP : WALL));
			} else {
				float face = d;
				float mat = p.y > v.g - 0.11 ? TOP : WALL;
				if (who == 3 || who == 4 && v.g < 1.0) {
					float row = floor(p.y / 0.27);
					float along = (p.x + p.z) * 1.25 + row * 0.5;
					float joint = max(smoothstep(0.88, 1.0, abs(fract(along) - 0.5) * 2.0), smoothstep(0.84, 1.0, abs(fract(p.y / 0.27) - 0.5) * 2.0));
					joint *= step(p.y, v.g - 0.03);
					face += 0.03 * joint + 0.02 * hash(vec2(floor(along), row)) + 0.02 * noise(p.xy * 9.0 + p.z * 7.0);
					if (who == 4) { face += 0.06 + 0.12 * noise(p.xz * 2.0) * step(0.1, p.y); }
				}
				r = pick(r, vec2(face * 0.85, mat));
				if (v.g > 1.0 && who != 3) {
					// Posts and beams of the front.
					float z = q.z - 0.5;
					float post = max(abs(abs(q.x) - 0.5) - 0.07 * step(0.5, hash(vec2(float(c.x) + step(0.0, q.x), seed))), max(abs(z) - 0.06, p.y - v.g));
					float beam = max(min(abs(p.y - 0.12), min(abs(p.y - 1.02), abs(p.y - v.g + 0.08))) - 0.06, max(abs(z) - 0.055, abs(q.x) - 0.5));
					r = pick(r, vec2(min(post, beam), TIMBER));
					if (who == 4 && s > 0.62) {
						r = pick(r, vec2(box(vec3(q.x, p.y, z), vec3(-0.27, 0.5, -0.05), vec3(0.27, 0.95, 0.07), 0.01), TIMBER));
						r = pick(r, vec2(box(vec3(abs(q.x) - 0.105, abs(p.y - 0.725) - 0.09, z), vec3(-0.08, -0.07, -0.05), vec3(0.08, 0.07, 0.078), 0.0), VOID));
					} else if (who == 4 && s < 0.35) {
						r = pick(r, vec2(max(abs(q.x * 0.8 - (p.y - 0.58)) - 0.055, max(abs(z) - 0.05, max(abs(q.x) - 0.5, abs(p.y - 0.58) - 0.4))) * 0.8, TIMBER));
					}
					if (cell(c + ivec2(0, 1)).a > 15.0) {
						r = pick(r, vec2(box(vec3(q.x, p.y, z), vec3(-0.42, 0.0, -0.05), vec3(0.42, 1.12, 0.05), 0.01) + 0.015 * step(0.9, fract(p.x * 5.0)), TIMBER));
						r = pick(r, vec2(box(vec3(q.x, abs(p.y - 0.56) - 0.3, z), vec3(-0.38, -0.035, 0.0), vec3(0.3, 0.035, 0.075), 0.0), IRON));
					}
				}
			}
		}
	}
	if (who == 4) {
		r = pick(r, near_roof(p, -2.0, 8.7, 10.15, 0.4));
		r = pick(r, near_roof(p, 11.3, 22.0, 10.3, 0.4));
	}
	if (rails > 0.0) {
		vec3 q = p - vec3(0.0, 0.1, rails);
		r = pick(r, vec2(max(abs(abs(q.z) - 0.24) - 0.035, abs(q.y) - 0.045) * 0.8, IRON));
		r = pick(r, vec2(box(vec3(mod(p.x, 0.62) - 0.31, q.yz), vec3(-0.08, -0.1, -0.4), vec3(0.08, -0.02, 0.4), 0.02), TIMBER));
	}
	return r;
}
vec3 normal_at(vec3 p, float e) {
	vec2 k = vec2(1.0, -1.0);
	return normalize(k.xyy * scene(p + k.xyy * e).x + k.yyx * scene(p + k.yyx * e).x + k.yxy * scene(p + k.yxy * e).x + k.xxx * scene(p + k.xxx * e).x);
}

vec3 albedo(vec3 p, vec3 n, float m) {
	float grime = fbm(p.xz * 1.9 + p.y * 1.3 + seed);
	if (m == FLOOR) {
		if (who == 0) {
			float row = floor(p.z * 3.0);
			vec3 col = mix(vec3(0.23, 0.165, 0.125), vec3(0.4, 0.3, 0.225), hash(vec2(row, floor(p.x * 0.42 + hash(vec2(row, seed)) * 3.0))));
			vec2 edge = min(p.xz - rug.xy, rug.zw - p.xz);
			float border = min(edge.x, edge.y);
			if (border > 0.0) {
				float band = step(0.12, border) * step(border, 0.22) + step(0.8, fract((p.x + p.z) * 1.5)) * step(0.34, border);
				return mix(vec3(0.3, 0.13, 0.115), vec3(0.42, 0.34, 0.25), band) * (0.6 + grime * 0.6) * (0.85 + 0.15 * sin(p.z * 90.0));
			}
			return col * (0.62 + grime * 0.45 + 0.25 * noise(p.xz * vec2(3.0, 34.0)));
		}
		if (who == 3) { return mix(vec3(0.27, 0.275, 0.3), vec3(0.4, 0.395, 0.41), hash(floor(p.xz * vec2(1.25, 1.6)))) * (0.65 + grime * 0.6); }
		vec3 soil = who == 2 ? vec3(0.22, 0.21, 0.215) : vec3(0.235, 0.19, 0.155);
		vec3 ash = who == 5 ? vec3(0.13, 0.125, 0.13) : vec3(0.36, 0.36, 0.38);
		ash = mix(soil, ash, 0.62);
		vec3 col = mix(soil, ash, smoothstep(0.3, 0.75, fbm(p.xz * 1.2 + seed * 2.0) + 0.16 * (noise(p.xz * 7.0) - 0.5)));
		return col * (0.7 + 0.5 * noise(p.xz * 19.0));
	}
	if (m == WALL) {
		if (who == 1) { return mix(vec3(0.15, 0.125, 0.115), vec3(0.33, 0.28, 0.24), noise(vec2((p.x + p.z) * 22.0, p.y * 4.0))); }
		if (who == 0 || who == 4 && p.y > 0.4) {
			vec3 col = vec3(0.45, 0.42, 0.37) * (0.6 + grime * 0.45 + 0.2 * noise(vec2(p.x * 9.0, p.y)));
			col *= mix(0.5, 1.0, smoothstep(0.1, 0.7, p.y));
			return mix(col, vec3(0.27, 0.2, 0.16), smoothstep(0.66, 0.7, fbm(p.xy * vec2(2.2, 3.0) + seed)));
		}
		vec3 rock = who == 5 ? vec3(0.27, 0.215, 0.175) : (who == 2 ? vec3(0.27, 0.265, 0.28) : vec3(0.34, 0.335, 0.355));
		return rock * (0.6 + grime * 0.7);
	}
	if (m == TOP) {
		if (who == 0) { return vec3(0.045, 0.045, 0.055); }
		if (who == 1) { return mix(vec3(0.13, 0.135, 0.125), vec3(0.24, 0.24, 0.25), smoothstep(0.35, 0.75, fbm(p.xz * 3.0) + 0.2 * (noise(p.xz * 13.0) - 0.5))); }
		if (who == 4 && p.y > 1.0) { return mix(vec3(0.17, 0.17, 0.2), vec3(0.28, 0.26, 0.27), hash(floor(p.xz * vec2(3.6, 4.4)))); }
		return vec3(0.25, 0.25, 0.27) * (0.5 + grime * 0.6) * (who == 3 ? 0.55 : 1.0);
	}
	if (m == TIMBER) { return mix(vec3(0.16, 0.12, 0.095), vec3(0.32, 0.24, 0.18), noise(vec2((p.x + p.z) * 22.0, p.y * 4.0))); }
	if (m == CUT) { return vec3(0.47, 0.36, 0.26) * (0.75 + 0.25 * sin(length(fract(p.yz * 4.0) - 0.5) * 40.0)); }
	if (m == STONE) { return vec3(0.38, 0.375, 0.39) * (0.65 + grime * 0.6); }
	if (m == CLOTH) { return (who == 2 ? vec3(0.36, 0.22, 0.2) : mix(vec3(0.33, 0.3, 0.25), vec3(0.36, 0.17, 0.14), step(0.5, fract(p.x * 3.0)))) * (0.7 + grime * 0.5); }
	if (m == COAL) { return mix(vec3(0.09, 0.085, 0.09), vec3(0.25, 0.235, 0.23), smoothstep(0.4, 0.7, grime)); }
	if (m == IRON) { return mix(vec3(0.24, 0.25, 0.28), vec3(0.34, 0.19, 0.12), smoothstep(0.45, 0.7, noise(p.xz * 9.0 + p.y * 7.0))); }
	if (m == FIRE) { return vec3(0.5, 0.22, 0.09); }
	if (m == WATER) { return vec3(0.09, 0.1, 0.13) + 0.12 * smoothstep(0.62, 0.7, noise(p.xz * vec2(2.0, 9.0))); }
	if (m == ROOT) { return mix(vec3(0.17, 0.115, 0.11), vec3(0.38, 0.24, 0.21), noise(vec2((p.x - p.z) * 15.0, p.y * 6.0))); }
	if (m == ASH) { return mix(vec3(0.3, 0.29, 0.295), vec3(0.5, 0.49, 0.48), noise(p.xz * 15.0)); }
	if (m == MOSS) { return mix(vec3(0.15, 0.19, 0.12), vec3(0.34, 0.4, 0.23), noise(p.xz * 21.0 + p.y * 9.0)); }
	if (m == WAX) { return vec3(0.55, 0.47, 0.35) * (0.7 + grime * 0.5); }
	return vec3(0.02);
}

void fragment() {
	vec2 at = FRAGCOORD.xy / image_size * vec2(20.0, 11.0);
	if (prop > 0) { at = (FRAGCOORD.xy / image_size - vec2(0.5, 0.75)) * 2.0; }
	vec3 dir = normalize(vec3(0.0, -1.0, -1.0));
	vec3 ro = vec3(at.x, 3.2, at.y + 3.2);
	float px = (prop > 0 ? 2.0 : 20.0) / image_size.x;
	float t = 0.0;
	vec2 hit = vec2(1.0, 0.0);
	for (int i = 0; i < 200; i++) {
		hit = scene(ro + dir * t);
		if (hit.x < px * 0.35) { break; }
		t += min(hit.x, 0.4) * 0.85;
		if (t > 5.0) { break; }
	}
	vec3 p = ro + dir * t;
	vec3 n = normal_at(p, px * 2.0);
	COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	if (prop > 0 && (t > 5.0 || p.y < -0.05)) {
		COLOR = vec4(0.0);
	} else if (debug == 2) {
		COLOR.rgb = normalize(vec3(n.x, -n.z, n.y * 1.15 + max(n.z, 0.0) * 0.75 + 0.12)) * 0.5 + 0.5;
	} else {
		float ao = 0.0;
		for (int i = 1; i <= 5; i++) {
			float s = 0.045 * float(i) * (0.6 + 0.4 * float(i));
			ao += max(s - scene(p + n * s).x / 0.7, 0.0) / s * 0.2;
		}
		float light = clamp(dot(n, normalize(vec3(-0.5, 0.8, 0.45))) * 0.6 + 0.4, 0.0, 1.0);
		light = mix(light, smoothstep(0.38, 0.62, light), 0.45) * clamp(1.0 - ao * 0.95, 0.12, 1.0);
		vec3 col = albedo(p, n, hit.y) * (0.42 + light * 0.85);
		col *= 1.0 - 0.3 * step(0.56, fract((at.x * 0.6 + at.y) * 32.0 / 3.0)) * smoothstep(0.5, 0.25, light) * float(hit.y != WATER);
		col *= mix(0.35, 1.0, smoothstep(0.05, 0.3, -dot(n, dir)));
		// Away from the floor the drawing sinks into soot.
		vec2 g = p.xz - 0.5;
		ivec2 b = ivec2(floor(g));
		vec2 f = fract(g);
		vec4 around = vec4(cell(b).a, cell(b + ivec2(1, 0)).a, cell(b + ivec2(0, 1)).a, cell(b + ivec2(1, 1)).a);
		around *= step(around, vec4(15.5));
		float far = mix(mix(around.x, around.y, f.x), mix(around.z, around.w, f.x), f.y);
		if (prop == 0) { col *= mix(1.0, 0.12, smoothstep(1.0, 3.2, far)); }
		COLOR.rgb = pow(clamp(col, 0.0, 1.0), vec3(1.0 / 1.35));
	}
}
