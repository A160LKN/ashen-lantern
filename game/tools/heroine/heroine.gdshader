shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Ishtra, sculpted as a signed distance field. One model gives every view of the sheet.
// Metres. Y is up, she faces +Z, her left hand is on +X.

uniform vec2 image_size = vec2(800.0, 1200.0);
uniform float yaw = 0.0;
uniform float pitch = 0.0;
uniform vec3 look = vec3(0.0, 0.9, 0.0);
uniform float span = 1.0;
uniform int only = 0; // 0 all, 1 coat, 2 boots, 3 gloves, 4 lantern, 5 belts, 6 without coat, 7 book, 8 knife
uniform vec3 paper = vec3(0.71, 0.70, 0.68);
// Expression: brow inner, brow outer, frown, upper lid, lower lid, mouth open, corners, width, gaze x, gaze y
uniform float brow_in = 0.0;
uniform float brow_out = 0.0;
uniform float frown = 0.0;
uniform float lid_up = 0.0;
uniform float lid_low = 0.0;
uniform float mouth_open = 0.0;
uniform float corners = 0.0;
uniform float mouth_wide = 0.0;
uniform vec2 gaze = vec2(0.0);
uniform float corner_skew = 0.0;
uniform float tears = 0.0;
uniform int debug = 0; // 2 writes view normals on black
uniform float stride = 0.0; // walk: -1 to 1, which leg is in front
uniform float foot_lift = 0.0; // walk: -1 to 1, which foot is off the ground
uniform float bob = 0.0;
uniform float breath = 0.0;
uniform int figures = 1; // 2 is the fight pose: the lantern held out, the knife ready
// Portraits: a softer, narrower face with larger eyes, loose hair, lantern light and engraved lines.
uniform float portrait = 0.0;
uniform vec3 tilt = vec3(0.0); // nod, turn and lean of the head
uniform float cheeks = 0.0;
uniform vec3 lamp = vec3(0.2, 1.42, 0.45);
uniform float lamp_soft = 0.3;
#include "res://tools/art/silhouette.gdshaderinc"

const float SKIN = 1.0;
const float HAIR = 2.0;
const float COAT = 3.0;
const float LINING = 4.0;
const float TUNIC = 5.0;
const float LINEN = 6.0;
const float LEATHER = 7.0;
const float GLOVE = 8.0;
const float METAL = 9.0;
const float GLASS = 10.0;
const float EYE = 12.0;
const float LID = 13.0;
const float LIPS = 14.0;
const float SOLE = 15.0;
const float BOOK = 16.0;
const float TROUSERS = 17.0;
const float PAGES = 18.0;
const float MOUTH = 19.0;
const vec3 HEAD = vec3(0.0, 1.655, 0.012);

float smin(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}
float smax(float a, float b, float k) { return -smin(-a, -b, k); }
vec2 pick(vec2 a, vec2 b) { return a.x < b.x ? a : b; }
float ell(vec3 p, vec3 r) {
	float k0 = length(p / r);
	float k1 = length(p / (r * r));
	return k0 * (k0 - 1.0) / max(k1, 1e-5);
}
float cap(vec3 p, vec3 a, vec3 b, float ra, float rb) {
	vec3 pa = p - a;
	vec3 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h) - mix(ra, rb, h);
}
float box(vec3 p, vec3 b, float r) {
	vec3 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}
float cyl(vec3 p, float r, float h, float e) {
	vec2 d = abs(vec2(length(p.xz), p.y)) - vec2(r, h) + e;
	return min(max(d.x, d.y), 0.0) + length(max(d, 0.0)) - e;
}
float hex(vec3 p, float r, float h) {
	vec3 q = abs(p);
	return max(max(q.x * 0.866 + q.z * 0.5, q.z) - r, q.y - h);
}
float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + 0.5)) + 32768) * uvec2(1597334673u, 3812015801u);
	uint n = (q.x ^ q.y) * 1597334673u;
	n ^= n >> 15u;
	return float(n & 0xffffffu) / 16777215.0;
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float torso(vec3 p) {
	vec3 q = vec3(abs(p.x), p.yz);
	float d = ell(p - vec3(0.0, 1.265, -0.012), vec3(0.126, 0.175, 0.096));
	d = smin(d, ell(p - vec3(0.0, 1.09, -0.004), vec3(0.088, 0.13, 0.075)), 0.07);
	d = smin(d, ell(p - vec3(0.0, 0.94, -0.012), vec3(0.17, 0.125, 0.114)), 0.08);
	d = smin(d, ell(q - vec3(0.06, 1.27, 0.058), vec3(0.064, 0.068, 0.06)), 0.05);
	d = smin(d, ell(q - vec3(0.07, 0.9, -0.055), vec3(0.085, 0.1, 0.085)), 0.05);
	d = smin(d, cap(q, vec3(0.025, 1.452, -0.024), vec3(0.13, 1.408, -0.018), 0.034, 0.04), 0.05);
	return d;
}
float neck(vec3 p) {
	return cap(p, vec3(0.0, 1.42, -0.032), vec3(0.0, 1.61, -0.022), 0.049, 0.039);
}
float legs(vec3 p) {
	vec3 q = vec3(abs(p.x), p.yz);
	float d = cap(q, vec3(0.08, 0.9, -0.008), vec3(0.092, 0.5, 0.008), 0.09, 0.056);
	d = smin(d, cap(q, vec3(0.092, 0.49, 0.004), vec3(0.1, 0.1, -0.012), 0.052, 0.036), 0.03);
	return smin(d, ell(q - vec3(0.098, 0.36, -0.026), vec3(0.05, 0.12, 0.05)), 0.03);
}
const vec3 SHOULDER = vec3(0.142, 1.402, -0.018);
const vec3 ELBOW = vec3(0.252, 1.16, -0.03);
const vec3 WRIST = vec3(0.362, 0.942, 0.022);
float arms(vec3 q) {
	return smin(cap(q, SHOULDER, ELBOW, 0.042, 0.033), cap(q, ELBOW, WRIST, 0.036, 0.025), 0.02);
}

// Hand frame: y runs down the fingers, x is across the palm.
vec2 hand(vec3 q, float holding) {
	vec3 h = q - WRIST;
	h.xy = mat2(vec2(0.962, 0.274), vec2(-0.274, 0.962)) * h.xy;
	h.y = -h.y;
	float palm = box(h - vec3(0.0, 0.048, 0.004), vec3(0.014, 0.042, 0.036), 0.013);
	float d = smin(palm, cap(h, vec3(0.0, -0.02, 0.0), vec3(0.0, 0.03, 0.0), 0.024, 0.023), 0.02);
	float bend = mix(0.35, 1.45, holding);
	for (int i = 0; i < 4; i++) {
		float f = float(i);
		float len = 0.034 - abs(f - 1.3) * 0.0035;
		vec3 a = vec3(0.0, 0.086 - abs(f - 1.4) * 0.003, 0.031 - f * 0.018);
		float a1 = bend * 0.55 + f * 0.04;
		vec3 b = a + vec3(-sin(a1), cos(a1), 0.0) * len * 1.15;
		float a2 = bend * 1.5 + f * 0.05;
		vec3 c = b + vec3(-sin(a2), cos(a2), 0.0) * len * 0.85;
		float a3 = bend * 2.1;
		vec3 e = c + vec3(-sin(a3), cos(a3), 0.0) * len * 0.6;
		float finger = min(cap(h, a, b, 0.0095, 0.0088), min(cap(h, b, c, 0.0088, 0.0078), cap(h, c, e, 0.0078, 0.0066)));
		d = smin(d, finger, 0.006);
	}
	vec3 t1 = vec3(-0.006, 0.022, 0.034);
	vec3 t2 = vec3(-0.018, 0.052, 0.054);
	vec3 t3 = mix(vec3(-0.024, 0.082, 0.056), vec3(-0.04, 0.074, 0.036), holding);
	d = smin(d, min(cap(h, t1, t2, 0.0125, 0.01), cap(h, t2, t3, 0.01, 0.0075)), 0.012);
	return vec2(d, GLOVE);
}

vec2 boots(vec3 p) {
	vec3 q = vec3(abs(p.x), p.yz);
	vec3 f = q - vec3(0.102, 0.0, 0.0);
	f.xz = mat2(vec2(0.985, 0.174), vec2(-0.174, 0.985)) * f.xz;
	float foot = ell(f - vec3(0.0, 0.055, 0.012), vec3(0.04, 0.05, 0.07));
	foot = smin(foot, ell(f - vec3(0.0, 0.045, 0.1), vec3(0.043, 0.034, 0.075)), 0.05);
	foot = smin(foot, ell(f - vec3(0.0, 0.075, 0.03), vec3(0.036, 0.055, 0.055)), 0.04);
	float shaft = legs(p) - 0.014 - 0.002 * sin(q.y * 95.0 + q.z * 30.0) * smoothstep(0.24, 0.12, q.y);
	shaft = max(shaft, q.y - 0.42);
	float d = max(smin(foot, max(shaft, 0.06 - q.y), 0.035), 0.022 - q.y);
	vec2 r = vec2(d, LEATHER);
	float cuff = max(abs(legs(p) - 0.022) - 0.004, abs(q.y - 0.402 + q.z * 0.12) - 0.03);
	r = pick(r, vec2(cuff - 0.002, LEATHER));
	for (int i = 0; i < 3; i++) {
		float y = 0.135 + float(i) * 0.085;
		float strap = max(abs(legs(p) - 0.0185) - 0.003, abs(q.y - y - q.x * 0.1) - 0.009);
		r = pick(r, vec2(strap - 0.001, SOLE));
		r = pick(r, vec2(box(q - vec3(0.162 - float(1 - i) * 0.004, y + 0.016, -0.004), vec3(0.006, 0.013, 0.012), 0.002), METAL));
	}
	vec2 outline = vec2(length((f.xz - vec2(0.0, 0.055)) / vec2(0.043, 0.121)) - 1.0, 0.0) * 0.043;
	float sole = max(outline.x, abs(f.y - 0.013) - 0.013);
	sole = max(sole, -max(abs(f.z - 0.03) - 0.028, f.y - 0.011));
	return pick(r, vec2(sole, SOLE));
}

const vec3 LANTERN = vec3(0.318, 0.682, 0.026);
vec2 lantern(vec3 p) {
	vec3 q = p - LANTERN;
	vec2 r = vec2(hex(q, 0.036, 0.055), GLASS);
	vec3 a = q;
	float ang = atan(a.x, a.z);
	float sector = 1.0471976;
	float k = mod(ang + sector * 0.5, sector) - sector * 0.5;
	vec3 s = vec3(sin(k) * length(a.xz), a.y, cos(k) * length(a.xz));
	float cage = length(vec2(abs(s.x) - 0.0225, s.z - 0.039)) - 0.0035;
	cage = max(cage, abs(q.y) - 0.062);
	float metal = min(cage, max(hex(q - vec3(0.0, -0.068, 0.0), 0.05, 0.013), -hex(q - vec3(0.0, -0.068, 0.0), 0.046, 0.004)));
	metal = min(metal, hex(q - vec3(0.0, 0.066, 0.0), 0.05, 0.005));
	float roof = max(hex(q - vec3(0.0, 0.088, 0.0), 0.047 - (q.y - 0.071) * 0.72, 0.02), -1.0) * 0.8;
	metal = min(metal, roof);
	metal = min(metal, cyl(q - vec3(0.0, 0.114, 0.0), 0.014, 0.012, 0.003));
	metal = min(metal, cyl(q - vec3(0.0, 0.129, 0.0), 0.02, 0.003, 0.002));
	// Shutter plate, half open, on the outer side.
	metal = min(metal, max(abs(hex(q, 0.0435, 0.05)) - 0.0012, max(0.004 - q.x, abs(q.y) - 0.05)));
	vec3 g = q - vec3(0.0, 0.158, 0.0);
	metal = min(metal, length(vec2(length(g.zy * vec2(1.0, 0.8)) - 0.032, g.x)) - 0.0032);
	return pick(r, vec2(metal, METAL));
}

float skirt_opening(float y) { return mix(0.98, 0.34, smoothstep(0.3, 1.05, y)); }

vec2 coat(vec3 p) {
	vec3 q = vec3(abs(p.x), p.yz);
	float around = atan(q.x, p.z);
	vec2 r = vec2(1e3, COAT);
	// Bodice of the coat.
	float body = min(torso(p), 1e3);
	float shell = abs(body - 0.025) - 0.0045;
	shell = max(shell, 1.078 - p.y);
	float throat = max(length((p.xz - vec2(0.0, -0.022)) * vec2(1.0, 0.95)), 0.074 * smoothstep(1.425, 1.4, p.y));
	shell = max(shell, 0.074 - throat);
	float gap = 0.036 + smoothstep(1.34, 1.02, p.y) * 0.03 + smoothstep(1.36, 1.46, p.y) * 0.035;
	shell = max(shell, min(gap - q.x, p.z + 0.02));
	// Skirt with folds.
	float t = clamp((1.05 - p.y) / 0.78, 0.0, 1.0);
	vec2 e = mix(vec2(0.139, 0.12), vec2(0.206, 0.162), smoothstep(1.068, 0.95, p.y)) + vec2(0.114, 0.108) * smoothstep(0.0, 1.0, t * 0.9 + 0.05);
	float fold = sin(around * 9.0 + sin(p.y * 7.0) * 0.4) * 0.016 * t * t + sin(around * 4.0 + 1.0) * 0.01 * t;
	vec2 c = vec2(q.x, p.z + 0.012 + 0.02 * t);
	float ring = (length(c / e) - 1.0) * min(e.x, e.y) + fold;
	float skirt = abs(ring) * 0.8 - 0.005;
	float hem = 0.27 + 0.012 * sin(around * 9.0) + 0.02 * cos(around);
	skirt = smax(skirt, max(hem - p.y, p.y - 1.094), 0.006);
	skirt = max(skirt, (skirt_opening(p.y) - around) * length(c) * 0.8);
	float vent = min(0.004 + 0.022 * t - q.x, min(-p.z, 0.74 - p.y));
	skirt = max(skirt, vent);
	float d = smin(shell, skirt, 0.012);
	// Sleeves, turned back at the cuff.
	float sleeve_axis = clamp(dot(q - ELBOW, WRIST - ELBOW) / dot(WRIST - ELBOW, WRIST - ELBOW), -2.0, 2.0);
	float sleeve = arms(q) - 0.0145 - 0.0012 * sin(q.y * 120.0 + q.z * 40.0) * smoothstep(0.1, 0.0, abs(q.y - 1.165));
	sleeve = max(sleeve, sleeve_axis - 0.9);
	sleeve = max(sleeve, -(arms(q) - 0.01));
	d = smin(d, sleeve, 0.022);
	r = vec2(d, COAT);
	// Short mantle over the shoulders.
	float over = min(body, arms(q));
	over = smin(body, arms(q), 0.05);
	float drop = 1.345 + 0.02 * cos(around * 2.0) + 0.006 * sin(around * 14.0);
	float mantle = abs(over - 0.023 - 0.004 * sin(around * 14.0) * smoothstep(1.42, 1.3, p.y)) - 0.0045;
	mantle = max(mantle, max(drop - p.y, 0.075 - throat));
	mantle = max(mantle, min(0.082 + (1.44 - p.y) * 0.18 - q.x, p.z + 0.01));
	r = pick(r, vec2(mantle * 0.85, COAT));
	// Standing collar, open at the throat.
	vec3 n = p - vec3(0.0, 1.49, -0.022);
	float flare = 0.076 + clamp(n.y, -0.05, 0.08) * 0.32;
	float collar = abs(length(n.xz * vec2(1.0, 0.94)) - flare) - 0.0045;
	collar = max(collar, abs(n.y) - 0.056 + 0.028 * smoothstep(-0.05, 0.07, n.z));
	collar = max(collar, (0.62 - atan(q.x, n.z)) * 0.07);
	return pick(r, vec2(collar * 0.85, COAT));
}

vec2 belts(vec3 p) {
	vec3 q = vec3(abs(p.x), p.yz);
	float body = torso(p);
	vec2 r = vec2(max(abs(body - 0.036) - 0.004, abs(p.y - 1.085) - 0.019) - 0.001, LEATHER);
	// Buckle.
	vec3 b = p - vec3(0.0, 1.085, 0.128);
	float buckle = max(box(b, vec3(0.024, 0.025, 0.004), 0.004), -box(b, vec3(0.016, 0.017, 0.02), 0.002));
	r = pick(r, vec2(min(buckle, box(b, vec3(0.002, 0.02, 0.005), 0.001)), METAL));
	// Lantern harness: from the right shoulder to the left hip, over the tunic.
	float line = dot(p.xy - vec2(0.02, 1.23), normalize(vec2(0.8, 0.6)));
	float strap = max(abs(body - 0.0335) - 0.0035, abs(line) - 0.014);
	strap = max(strap, max(1.07 - p.y, p.y - 1.46));
	r = pick(r, vec2(strap - 0.001, LEATHER));
	r = pick(r, vec2(length(vec2(length(p.xy - vec2(0.105, 1.115)) - 0.014, p.z - 0.092)) - 0.0035, METAL));
	// The Register, on her right hip.
	vec3 k = p - vec3(-0.205, 0.9, 0.052);
	k.xz = mat2(vec2(0.36, 0.933), vec2(-0.933, 0.36)) * k.xz;
	k.xy = mat2(vec2(0.996, 0.087), vec2(-0.087, 0.996)) * k.xy;
	float cover = max(box(k, vec3(0.056, 0.077, 0.023), 0.005), -box(k - vec3(0.012, 0.0, 0.0), vec3(0.062, 0.09, 0.0175), 0.001));
	r = pick(r, vec2(cover, BOOK));
	r = pick(r, vec2(box(k - vec3(-0.001, 0.0, 0.0), vec3(0.051, 0.071, 0.018), 0.002), PAGES));
	r = pick(r, vec2(box(k - vec3(0.02, 0.0, 0.0), vec3(0.007, 0.0785, 0.0255), 0.002), LEATHER));
	vec3 corner = vec3(abs(k.x) - 0.049, abs(k.y) - 0.07, abs(k.z) - 0.0215);
	r = pick(r, vec2(box(corner, vec3(0.009, 0.009, 0.0035), 0.002), METAL));
	r = pick(r, vec2(cap(p, vec3(-0.142, 1.085, 0.05), vec3(-0.2, 0.97, 0.055), 0.006, 0.006), LEATHER));
	// The scribe's knife, on her left hip.
	vec3 ka = vec3(0.158, 0.985, 0.118);
	vec3 kd = normalize(vec3(0.13, -1.0, 0.1));
	vec3 kp = p - ka;
	float kl = dot(kp, kd);
	vec3 ko = kp - kd * kl;
	vec3 kn = normalize(vec3(0.75, 0.05, 0.66));
	float kt = dot(ko, kn);
	float kw = length(ko - kn * kt);
	float sheath = max(max(kw - 0.0135 + max(kl - 0.1, 0.0) * 0.22, abs(kt) - 0.0065), abs(kl - 0.07) - 0.07) - 0.002;
	r = pick(r, vec2(sheath, SOLE));
	r = pick(r, vec2(max(max(kw - 0.0145, abs(kt) - 0.0085), min(abs(kl - 0.008), abs(kl - 0.128)) - 0.007), METAL));
	if (figures < 2) { // else it is in her hand
		r = pick(r, vec2(max(length(vec2(kw * 0.8, kt)) - 0.0085 - 0.001 * sin(kl * 700.0), abs(kl + 0.042) - 0.036) * 0.7, LINEN));
		r = pick(r, vec2(length(kp + kd * 0.082) - 0.0105, METAL));
	}
	r = pick(r, vec2(cap(p, vec3(0.128, 1.085, 0.088), vec3(0.16, 0.975, 0.112), 0.005, 0.005), LEATHER));
	r = pick(r, vec2(box(p - vec3(-0.03, 1.064, 0.122), vec3(0.005, 0.028, 0.0065), 0.002), SOLE));
	r = pick(r, vec2(box(p - vec3(0.02, 1.062, 0.122), vec3(0.009, 0.026, 0.0065), 0.002), LEATHER));
	// Ink case and pouch beside it.
	r = pick(r, vec2(cyl(p - vec3(-0.03, 1.016, 0.126), 0.0105, 0.036, 0.004), METAL));
	r = pick(r, vec2(box(p - vec3(0.02, 1.022, 0.125), vec3(0.024, 0.03, 0.014), 0.012), LEATHER));
	return pick(r, vec2(box(p - vec3(0.02, 1.038, 0.131), vec3(0.0255, 0.015, 0.012), 0.006), SOLE));
}

float mouth_line(float x) {
	float w = 0.0228 + mouth_wide * 0.004;
	float u = clamp(x / w, -1.3, 1.3);
	return (corners + 0.42 + corner_skew * u) * 0.0075 * u * u - 0.0012 * (1.0 - u * u) * cos(u * 6.0);
}

#define EYE_SCALE (1.17 + 0.2 * portrait)
vec2 face(vec3 h) {
	vec3 q = vec3(abs(h.x), h.yz);
	// Skull, tapering jaw, small chin.
	float d = ell(h - vec3(0.0, 0.028, -0.014), vec3(0.068 - 0.004 * portrait, 0.087, 0.09));
	d = smin(d, ell(h - vec3(0.0, -0.03, 0.022), vec3(0.0385, 0.053, 0.05)), 0.055);
	d = smin(d, ell(h - vec3(0.0, 0.042, 0.022), vec3(0.052, 0.04, 0.048)), 0.03);
	float jaw = cap(q, vec3(0.0325 - 0.0055 * portrait, -0.038, -0.004), vec3(0.006 - 0.003 * portrait, -0.0865 + 0.004 * portrait - mouth_open * 0.008, 0.05), 0.009, 0.0085);
	d = smin(d, jaw, 0.042);
	d = smin(d, ell(h - vec3(0.0, -0.085 + 0.005 * portrait - mouth_open * 0.008, 0.06 - 0.002 * portrait), vec3(0.0105 - 0.002 * portrait, 0.0115, 0.0125)), 0.018 + 0.01 * portrait);
	d = smin(d, ell(q - vec3(0.0385 - 0.002 * portrait, -0.0105 + cheeks * 0.004, 0.0465 + cheeks * 0.004), vec3(0.0155, 0.0085 + cheeks * 0.003, 0.014)), 0.036);
	d = smin(d, cap(q, vec3(0.01, 0.0225 + brow_in * 0.002, 0.0705), vec3(0.037, 0.0245, 0.0555), 0.0055, 0.0035), 0.018);
	d = smax(d, -ell(q - vec3(0.0298, 0.0035, 0.0905), vec3(0.021, 0.0125, 0.015)), 0.016);
	// Nose.
	float nose = cap(h, vec3(0.0, 0.016, 0.0735), vec3(0.0, -0.0205, 0.0885), 0.0042, 0.0052);
	nose = smin(nose, ell(h - vec3(0.0, -0.0235, 0.0885), vec3(0.006, 0.0056, 0.0072)), 0.007);
	nose = smin(nose, ell(q - vec3(0.0074, -0.0262, 0.0812), vec3(0.0046, 0.0046, 0.0068)), 0.008);
	d = smin(d, nose, 0.013);
	d = smax(d, -ell(q - vec3(0.0052, -0.0318, 0.0848), vec3(0.0024, 0.0018, 0.0036)), 0.002);
	// Mouth.
	d = smin(d, ell(h - vec3(0.0, -0.053, 0.0565), vec3(0.019, 0.02, 0.0172)), 0.028);
	float ml = mouth_line(h.x);
	float w = 0.0228 + mouth_wide * 0.004;
	float u = clamp(abs(h.x) / w, 0.0, 1.0);
	float fall = pow(max(1.0 - u * u, 0.0005), 0.8);
	float open = mouth_open * 0.0085 * fall;
	float bend = 0.0792 - 19.0 * h.x * h.x;
	float bow = 0.0013 * cos(clamp(h.x / 0.007, -3.14, 3.14));
	float full = 1.0 + 0.22 * portrait;
	float up = length(vec2((h.y + 0.0505 - ml - open * 0.5 + bow * 0.6) * 1.3, h.z - bend + 0.0018)) - 0.0044 * fall * full;
	float low = length(vec2(h.y + 0.0583 - ml * 0.8 + open, h.z - bend + 0.002)) - 0.0053 * fall * full;
	float lips = smax(min(up, low), abs(h.x) - w * 0.88, 0.006);
	d = smax(d, -(length(vec2(h.y + 0.0545 - ml, (h.z - bend) * 0.45)) - 0.0006 * fall - open + smoothstep(w * 0.7, w * 0.95, abs(h.x)) * 0.006), 0.003);
	bool on_lips = lips < d + 0.0009;
	vec2 r = vec2(smin(d, lips, 0.0055), on_lips ? LIPS : SKIN);
	float seam = length(vec2(h.y + 0.0545 - ml, (h.z - bend) * 0.5)) - 0.0006 * fall - open;
	if (abs(h.x) < w * 0.86) { r.x = smax(r.x, -seam, 0.0012); }
	r = pick(r, vec2(ell(h - vec3(0.0, -0.055, 0.05), vec3(0.019, 0.013, 0.013)), MOUTH));
	// Eyes: a ball and two lids around an almond opening.
	vec3 c = (q - vec3(0.0305, 0.0025, 0.0595)) / EYE_SCALE;
	r = pick(r, vec2((length(c) - 0.0168) * EYE_SCALE, EYE));
	float ex = (c.x + 0.0006) / 0.0178;
	float lift = c.x * 0.27 + 12.0 * c.x * max(c.x, 0.0);
	float arch = max(1.0 - ex * ex, 0.0);
	float top = 0.0063 * (1.0 + lid_up) * pow(arch, 0.62) + lift;
	float bottom = -0.0052 * (1.0 + lid_low) * arch + lift;
	float hole = max(max(c.y - top, bottom - c.y), abs(c.x) - 0.0176);
	float lids = max(length(c) - 0.0176, max(-hole + 0.0004, -c.z)) * EYE_SCALE;
	if (r.y == EYE && lids < r.x) { r.y = SKIN; }
	r.x = r.y == EYE ? min(r.x, lids) : smin(r.x, lids, 0.005);
	float lash = max(abs(length(c) - 0.0179) - 0.001, max(abs(c.y - top - 0.0004) - 0.0009 - 0.0007 * smoothstep(0.0, 0.016, c.x), abs(c.x - 0.0012) - 0.0185));
	r = pick(r, vec2(max(lash, -c.z) * EYE_SCALE, LID));
	r.x += 0.0011 * smoothstep(0.0011, 0.0, abs(c.y - top - 0.0036)) * step(abs(c.x), 0.015) * step(0.0, c.z);
	// Long ears, swept back.
	vec3 e = q - vec3(0.064, -0.008, -0.014);
	vec3 tip = vec3(0.058, 0.044, -0.062);
	float along = clamp(dot(e, tip) / dot(tip, tip), 0.0, 1.0);
	vec3 off = e - tip * along;
	vec3 dirn = normalize(tip);
	vec3 side = normalize(cross(dirn, vec3(0.62, 0.0, 0.78)));
	vec3 thin = cross(dirn, side);
	float wide = dot(off, side);
	float width = mix(0.0165, 0.002, pow(along, 1.15));
	width *= 0.95;
	float ear = length(vec3(wide / width * 0.0045, dot(off, thin), dot(off, dirn))) - 0.0045;
	ear = smax(ear, -(length(vec3(wide / width * 0.0056, dot(off, thin) - 0.0052, dot(off, dirn))) - 0.0053), 0.003);
	r.x = smin(r.x, ear * 0.4, 0.007);
	return r;
}

// Returns distance and a coordinate that is constant along one strand.
vec2 hair_raw(vec3 p) {
	vec3 h = p - HEAD;
	float part = h.x + 0.012;
	// Cap: strands leave the parting and run down and back.
	float d = ell(h - vec3(0.0, 0.031, -0.014), vec3(0.0835, 0.0925, 0.102));
	d += 0.0038 * exp(-part * part * 16000.0) * smoothstep(-0.04, 0.05, h.z + h.y * 0.5);
	float line = 0.07 - 0.1 * abs(part) - 9.0 * part * part;
	line = mix(line, -0.02, smoothstep(0.068, 0.044, h.z));
	line = mix(line, -0.35, smoothstep(0.022, -0.03, h.z));
	d = smax(d, (line - h.y) * 0.45, 0.012);
	vec2 r = vec2(d, atan(h.y + 0.004, h.z + 0.122) * 0.15 + 3.0 * sign(part));
	vec2 k = vec2(ell(h - vec3(0.0, 0.01, -0.122), vec3(0.027, 0.02, 0.018)), h.y + 5.0);
	float mixed = smin(r.x, k.x, 0.018);
	r = vec2(mixed, k.x < r.x ? k.y : r.y);
	// Long back, bound low.
	float y = p.y;
	float t = clamp((1.66 - y) / 0.69, 0.0, 1.0);
	float width = mix(0.066, 0.06, smoothstep(0.0, 0.35, t));
	width = mix(0.068, 0.104, smoothstep(0.05, 0.5, t));
	width *= mix(1.0, 0.5, smoothstep(0.6, 1.0, t));
	float depth = mix(0.045, 0.028, smoothstep(0.0, 0.5, t)) * mix(1.0, 0.6, smoothstep(0.87, 1.0, t));
	float z = mix(-0.05, -0.118, smoothstep(0.0, 0.3, t)) - 0.052 * smoothstep(0.1, 0.42, t) + 0.028 * smoothstep(0.6, 1.0, t);
	vec2 c = vec2(p.x - 0.017 * t * sin(y * 15.0), p.z - z);
	float back = smax((length(c / vec2(width, depth)) - 1.0) * depth, 0.7 * max(0.955 + 0.13 * noise(vec2(c.x / width * 4.5 + 20.0, 3.0)) - y, y - 1.665 + 1.2 * abs(p.x)), 0.02) * 0.75;
	float before = r.x;
	r = vec2(smin(r.x, back, 0.028), back < before ? atan(c.x / width, -c.y / depth) * 0.085 + 9.0 : r.y);
	// Front locks start at the parting and frame the face.
	for (int i = 0; i < 2; i++) {
		float sgn = i == 0 ? 1.0 : -1.0;
		float end = i == 0 ? 1.275 : 1.33;
		float start = 1.728;
		float u = clamp((start - y) / (start - end), 0.0, 1.0);
		float x = sgn * (0.024 + 0.05 * sin(min(u * 3.4, 1.571)) + 0.007 * sin(u * 8.0) + 0.004 * smoothstep(0.1, 0.3, u)) - 0.008 * smoothstep(0.35, 0.0, u);
		float zz = 0.071 - 0.04 * smoothstep(0.05, 0.3, u) + 0.094 * smoothstep(0.3, 0.85, u);
		float rad = 0.0135 * smoothstep(0.0, 0.3, u + 0.08) * (1.0 - 0.92 * smoothstep(0.6, 1.0, u)) + 0.0008;
		vec3 o = vec3(p.x - x, max(max(end - y, y - start), 0.0), p.z - zz);
		float lock = (length(o * vec3(1.0, 1.0, 0.62)) - rad) * 0.62;
		before = r.x;
		r = vec2(smin(r.x, lock, 0.009), lock < before ? atan(o.x, o.z) * 0.014 + 13.0 + sgn : r.y);
	}
	return r;
}
float hair(vec3 p) {
	vec2 r = hair_raw(p);
	if (r.x > 0.02) { return r.x; }
	float s = noise(vec2(r.y * 190.0, p.y * 5.0)) - 0.5 + 0.5 * (noise(vec2(r.y * 520.0, p.y * 9.0)) - 0.5);
	if (portrait > 0.5) {
		// Separate locks with air between them instead of one smooth cap.
		float clump = noise(vec2(r.y * 62.0, p.y * 7.0)) - 0.5;
		return (r.x - s * 0.003 - clump * 0.011) * 0.6;
	}
	return (r.x - s * 0.0016) * 0.85;
}

// The head sits lower than on the sheets and turns on the neck.
vec3 turned(vec3 p) {
	if (portrait < 0.5) { return p; }
	float w = smoothstep(1.47, 1.565, p.y);
	p.y += 0.042 * w;
	vec3 pivot = vec3(0.0, 1.56, -0.02);
	vec3 q = p - pivot;
	vec3 a = -tilt * w;
	q.yz = mat2(vec2(cos(a.x), sin(a.x)), vec2(-sin(a.x), cos(a.x))) * q.yz;
	q.xz = mat2(vec2(cos(a.y), sin(a.y)), vec2(-sin(a.y), cos(a.y))) * q.xz;
	q.xy = mat2(vec2(cos(a.z), sin(a.z)), vec2(-sin(a.z), cos(a.z))) * q.xy;
	return q + pivot;
}
// Loose strands over the forehead, the cheeks and around the crown.
float wisps(vec3 p) {
	vec3 h = p - HEAD;
	if (length(h) > 0.22) { return length(h) - 0.2; }
	float d = 1.0;
	for (int i = 0; i < 9; i++) {
		float k = float(i);
		float sgn = mod(k, 2.0) < 1.0 ? 1.0 : -1.0;
		float a = hash(vec2(k, 3.0)), b = hash(vec2(k, 8.0));
		float u = clamp((0.105 - h.y) / (0.13 + 0.1 * a), 0.0, 1.0);
		float x = -0.012 + sgn * (0.012 + (0.045 + 0.035 * b) * sin(min(u * 2.6, 1.57)) + 0.006 * sin(u * 9.0 + k));
		float z = 0.05 + 0.047 * sin(min(u * 3.2, 1.57)) - 0.05 * smoothstep(0.3, 1.0, u) * (0.6 + b * 0.5);
		vec3 o = vec3(h.x - x, max(0.105 - u * (0.13 + 0.1 * a) - h.y, h.y - 0.105) , h.z - z);
		o.y = max(o.y, 0.0);
		d = min(d, (length(o) - 0.0024 * (1.0 - u * 0.75)) * 0.55);
	}
	return d;
}

vec2 rest_scene(vec3 p) {
	vec2 r = vec2(1e3, 0.0);
	float side = p.x > 0.0 ? 1.0 : -1.0;
	float low = clamp((0.98 - p.y) / 0.98, 0.0, 1.0);
	p.y -= bob + breath * smoothstep(0.7, 1.3, p.y);
	vec3 step_p = p - vec3(0.0, max(0.0, side * foot_lift) * 0.09, side * stride * 0.26) * low;
	// The free arm swings against the legs, the lantern arm much less.
	p.z += side * stride * (side > 0.0 ? 0.05 : 0.15) * smoothstep(0.17, 0.3, abs(p.x)) * clamp((1.4 - p.y) / 0.46, 0.0, 1.2);
	p.z += stride * 0.05 * low * low;
	vec3 q = vec3(abs(p.x), p.yz);
	float holding = p.x > 0.0 || figures > 1 ? 1.0 : 0.0;
	bool all = only == 0 || only == 6;
	if (all || only == 1) {
		if (only != 6) {
			r = pick(r, coat(p));
		}
	}
	if (all) {
		float body = torso(p);
		// Tunic: wrapped front, hem at mid-thigh.
		float t = clamp((1.0 - p.y) / 0.25, 0.0, 1.0);
		vec2 e = mix(vec2(0.158, 0.12), vec2(0.208, 0.154), smoothstep(0.0, 0.45, t));
		float hem = (length((p.xz + vec2(0.0, 0.01)) / e) - 1.0) * 0.118 + 0.005 * sin(atan(p.x, p.z) * 12.0) * t;
		hem = max(hem, max(0.79 + p.x * 0.12 - p.y, p.y - 1.0));
		float tunic = smin(max(body - 0.014, p.y - 1.475), hem, 0.02);
		float edge = p.x * 0.78 - (p.y - 1.32) * 0.62;
		tunic -= 0.0035 * smoothstep(0.004, -0.004, edge) * step(1.02, p.y) * step(0.0, p.z);
		float neckline = min((p.y - 1.352) * 0.5 - q.x, p.z);
		float opening = max(neckline, (p.y - 1.462) * 0.6);
		tunic = max(tunic, opening);
		r = pick(r, vec2(tunic * 0.9, TUNIC));
		r = pick(r, vec2(max(legs(step_p) - 0.007 - 0.0015 * sin(p.y * 80.0 + q.z * 50.0) * smoothstep(0.1, 0.0, abs(p.y - 0.5)), 0.38 - p.y), TROUSERS));
		// Skin of the throat and collarbones.
		r = pick(r, vec2(max(smin(neck(p), body, 0.045), max(1.3 - p.y, p.y - 1.52)), SKIN));
		r = pick(r, vec2(smin(max(arms(q) - 0.008, dot(q - WRIST, normalize(WRIST - ELBOW)) + 0.03), max(body - 0.013, opening), 0.03), TUNIC));
		vec3 chest = p;
		p = turned(p);
		float headd = length(p - HEAD) - 0.17;
		if (headd > 0.06) {
			r = pick(r, vec2(headd, SKIN));
		} else {
			vec2 f = face(p - HEAD);
			f.x = f.y == SKIN ? smin(f.x, max(neck(chest), 1.44 - chest.y), 0.012 + 0.01 * portrait) : f.x;
			r = pick(r, f);
		}
		r = pick(r, vec2(hair(p), HAIR));
		if (portrait > 0.5) { r = pick(r, vec2(wisps(p), HAIR)); }
		p = chest;
	}
	if (all || only == 2) {
		r = pick(r, boots(step_p));
	}
	if (all || only == 3) {
		r = pick(r, hand(q, holding));
		float axis = dot(q - ELBOW, WRIST - ELBOW) / dot(WRIST - ELBOW, WRIST - ELBOW);
		r = pick(r, vec2(max(abs(arms(q) - 0.0185) - 0.003, abs(axis - 0.8) * 0.22 - 0.03) - 0.001, METAL));
		float cuff = max(abs(arms(q) - 0.013) - 0.004, abs(axis - 0.97) * 0.22 - 0.012);
		r = pick(r, vec2(cuff, GLOVE));
	}
	if (all || only == 4) {
		float far = length(p - LANTERN - vec3(0.0, 0.05, 0.0)) - 0.16;
		r = pick(r, far > 0.05 ? vec2(far, METAL) : lantern(p));
	}
	if (all || only == 5) {
		r = pick(r, belts(p));
	}
	if (only == 7 || only == 8) {
		vec2 b = belts(p);
		float frame = only == 7 ? box(p - vec3(-0.205, 0.9, 0.052), vec3(0.1, 0.095, 0.1), 0.0) : box(p - vec3(0.17, 0.95, 0.125), vec3(0.036, 0.135, 0.045), 0.0);
		r = pick(r, vec2(max(b.x, frame), b.y));
	}
	return r;
}

// Fight pose. The arms are cut from the resting figure and turned forward at the shoulder and the elbow.
vec2 arm_turn(float x) { return x > 0.0 ? vec2(0.35, 0.6) : vec2(0.5, 0.9); }
vec3 turn_forward(vec3 v, float a) { return vec3(v.x, v.y * cos(a) + v.z * sin(a), v.z * cos(a) - v.y * sin(a)); }
vec3 arm_to_rest(vec3 p) {
	vec2 a = arm_turn(p.x);
	vec3 q = SHOULDER + turn_forward(p - vec3(0.0, SHOULDER.yz), -a.x) - vec3(SHOULDER.x, 0.0, 0.0);
	vec3 e = vec3(0.0, ELBOW.yz);
	float bent = smoothstep(-0.05, 0.05, dot(q - e, vec3(0.0, -cos(a.y * 0.5), sin(a.y * 0.5))));
	return e + turn_forward(q - e, -a.y * bent);
}
// Above zero where the arm is and not the body.
float arm_side(vec3 p, float low) {
	float line = clamp(0.072 + (1.402 - p.y) * 0.48, 0.135, 0.265);
	return min(abs(p.x) - line, min(p.y - low, 1.46 - p.y));
}
const vec3 GRIP = vec3(0.322, 0.842, 0.024);
vec3 lantern_shift() {
	vec3 s = vec3(0.0, SHOULDER.yz), e = vec3(0.0, ELBOW.yz);
	vec2 a = arm_turn(1.0);
	vec3 held = s + turn_forward(e + turn_forward(GRIP - e, a.y) - s, a.x);
	return held - GRIP;
}
vec2 knife(vec3 q) {
	vec3 k = q - GRIP;
	vec3 along = normalize(vec3(0.0, -0.5, 0.86));
	vec3 wide = normalize(vec3(0.0, 0.86, 0.5));
	float l = dot(k, along), w = dot(k, wide);
	vec2 r = vec2(max(length(vec2(w * 0.8, k.x)) - 0.011, abs(l) - 0.058), LINEN);
	r = pick(r, vec2(box(vec3(k.x, w, l - 0.06), vec3(0.01, 0.026, 0.006), 0.002), METAL));
	float blade = max(abs(w) - 0.017 * smoothstep(0.25, 0.17, l) - 0.001, abs(k.x) - 0.004);
	return pick(r, vec2(max(blade, abs(l - 0.155) - 0.095) * 0.8, GLASS + 0.5));
}
// x and y are the distance and the material, z tells the part: 0 body, 1 arm, 2 lantern.
// One loop with a uniform bound: two calls of the figure in every scene() choke the shader compiler.
vec3 posed(vec3 p) {
	vec3 best = vec3(1e3, 0.0, 0.0);
	for (int part = 0; part < figures; part++) {
		vec3 q = part == 0 ? p : arm_to_rest(p);
		vec3 mirrored = vec3(abs(q.x), q.yz);
		// Far from the arm a rough distance is enough and much cheaper.
		vec2 r = vec2(min(arms(mirrored), cap(mirrored, WRIST, GRIP, 0.1, p.x < 0.0 ? 0.26 : 0.1)) - 0.09, COAT);
		if (part == 0 || r.x < 0.03) {
			r = rest_scene(q);
			if (figures > 1) {
				float cut = arm_side(q, part == 0 ? 0.595 : 0.835);
				r.x = r.y == HAIR ? (part == 0 ? r.x : 0.03) : max(r.x, part == 0 ? cut : -cut);
				if (part == 1 && p.x < 0.0) { r = pick(r, knife(mirrored)); }
			}
		}
		if (r.x < best.x) { best = vec3(r, float(part)); }
	}
	if (figures > 1) {
		vec3 l = p - lantern_shift();
		float near_lamp = length(l - LANTERN - vec3(0.0, 0.05, 0.0)) - 0.16;
		vec2 held = near_lamp > 0.05 ? vec2(near_lamp, METAL) : lantern(l);
		if (held.x < best.x) { best = vec3(held, 2.0); }
	}
	return best;
}
vec2 scene(vec3 p) { return posed(p).xy; }
// Colours are painted on the resting figure.
vec3 painted_at(vec3 p, float part) {
	return part > 1.5 ? p - lantern_shift() : (part > 0.5 ? arm_to_rest(p) : p);
}

vec3 normal_at(vec3 p, float e) {
	vec3 n = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		vec3 s = 0.5773 * (2.0 * vec3(float(((i + 3) >> 1) & 1), float((i >> 1) & 1), float(i & 1)) - 1.0);
		n += s * scene(p + s * e).x;
	}
	return normalize(n);
}

// One sewn strip with a name on it. Returns coverage and ink.
vec2 name_strip(vec2 uv, vec2 size) {
	vec2 cell = floor(uv / size);
	vec2 f = fract(uv / size);
	float ragged = 0.03 * noise(vec2(f.x * 9.0, cell.y * 3.1));
	float on = step(0.1, f.y + ragged) * step(f.y, 0.86 + ragged) * step(0.06, f.x) * step(f.x, 0.94);
	float x = uv.x * 1000.0;
	float seed = cell.y * 13.0 + cell.x * 57.0;
	float tall = step(0.72, hash(vec2(floor(x / 3.1), seed)));
	float wave = 0.47 + (0.075 + 0.11 * tall) * sin(x * 2.03 + 1.6 * noise(vec2(x * 0.8, seed)));
	wave += 0.05 * (noise(vec2(x * 0.5, seed + 3.0)) - 0.5);
	float gap = step(0.2, hash(vec2(floor(x / 6.2), seed + 9.0)));
	float letters = smoothstep(0.085, 0.045, abs(f.y - wave)) * gap * step(0.14, f.x) * step(f.x, 0.66 + 0.2 * hash(cell));
	return vec2(on, letters * on);
}

vec3 albedo(vec3 p, vec3 n, float m, out float gloss) {
	gloss = 0.08;
	if (m == SKIN || m == LID || m == LIPS || m == EYE || m == HAIR || m == MOUTH) {
		if (p.y > 1.5) { p = turned(p); }
	}
	vec3 h = p - HEAD;
	float ax = abs(p.x);
	float grain = noise(p.xy * 420.0 + p.z * 300.0);
	float worn = noise(p.xy * 26.0 + p.z * 17.0);
	if (m == SKIN || m == LID || m == LIPS) {
		vec3 c = vec3(0.36, 0.2, 0.125);
		gloss = 0.22;
		vec3 q = vec3(abs(h.x), h.yz);
		// Brows.
		float bx = (q.x - 0.0125) / 0.037;
		float inner = 1.0 - smoothstep(0.0, 0.55, bx);
		float by = 0.0232 + 0.0062 * sin(clamp(bx, 0.0, 1.0) * 2.5) + brow_in * 0.0065 * inner + brow_out * 0.006 * (1.0 - inner) - frown * 0.0035 * inner;
		float bw = 0.0026 * (1.0 - 0.75 * clamp(bx, 0.0, 1.0)) * smoothstep(-0.06, 0.1, bx) * step(bx, 1.0);
		float brow = smoothstep(bw + 0.0006, bw - 0.0006, abs(q.y - by)) * step(0.02, h.z) * step(0.0004, bw);
		brow *= 0.72 + 0.28 * noise(vec2(q.x * 1500.0 + q.y * 900.0, q.y * 300.0));
		c = mix(c, portrait > 0.5 ? vec3(0.07, 0.055, 0.05) : vec3(0.6, 0.58, 0.58), brow * 0.95);
		// Tired shadow around the eyes and old soot on the cheekbones.
		float eye = length((q - vec3(0.0298, 0.0015, 0.08)) * vec3(1.0, 1.5, 0.6));
		c *= 1.0 - 0.1 * smoothstep(0.027, 0.012, eye);
		c = mix(c, vec3(0.42, 0.2, 0.14), 0.3 * smoothstep(0.02, 0.0, length(h - vec3(0.0, -0.027, 0.098))));
		c = mix(c, vec3(0.27, 0.27, 0.31), 0.0 * smoothstep(0.55, 0.8, worn) * smoothstep(0.03, 0.05, q.x));
		float crease = smoothstep(0.0012, 0.0, abs(q.x - 0.0042 - (q.y - 0.02) * 0.1)) * step(0.013, q.y) * step(q.y, 0.03);
		c *= 1.0 - 0.4 * max(frown, 0.0) * crease * step(0.05, h.z);
		float track = smoothstep(0.0011, 0.0003, abs(q.x - 0.031 - 0.0012 * sin(q.y * 130.0))) * step(-0.055, q.y) * step(q.y, -0.002) * step(0.03, h.z);
		c = mix(c, vec3(0.72, 0.74, 0.8), 0.5 * tears * track);
		float mu = clamp(h.x / (0.0222 + mouth_wide * 0.004), -1.0, 1.0);
		float taper = 1.0 - mu * mu;
		float my = h.y + 0.0545 - mouth_line(h.x);
		float mopen = mouth_open * 0.0085 * taper;
		float top = mopen * 0.6 + (0.006 - 0.0013 * cos(clamp(h.x / 0.0066, -3.14, 3.14))) * pow(taper, 0.75);
		float low = -mopen - 0.0086 * pow(taper, 0.7);
		float lip = smoothstep(0.0007, -0.0007, max(my - top, low - my)) * step(0.045, h.z) * step(abs(h.x), 0.0222 + mouth_wide * 0.004);
		c = mix(c, vec3(0.3, 0.105, 0.085), 0.85 * lip);
		gloss = mix(gloss, 0.35, lip);
		float inside = step(h.z, 0.0776 - 19.0 * h.x * h.x - 0.0035) * step(abs(my + mopen * 0.2), mopen * 1.1) * step(0.04, h.z);
		c = mix(c, vec3(0.1, 0.055, 0.07), inside);
		if (m == LID) { c = vec3(0.07, 0.07, 0.09); }
		return c;
	}
	if (m == EYE) {
		vec3 c = vec3(sign(h.x) * (abs(h.x) - 0.0305), h.y - 0.0025, h.z - 0.0595) / EYE_SCALE;
		vec2 g = c.xy - gaze * 0.0055 - vec2(0.0, 0.0008);
		float r = length(g);
		gloss = 1.0;
		vec3 white = vec3(0.66, 0.63, 0.6) * (0.62 + 0.38 * smoothstep(0.005, -0.004, c.y));
		vec3 iris = mix(vec3(1.0, 0.68, 0.2), vec3(0.42, 0.17, 0.03), smoothstep(0.002, 0.0076, r));
		iris *= 0.82 + 0.3 * noise(vec2(atan(g.x, g.y) * 9.0, r * 300.0));
		white *= 1.0 + 0.35 * portrait;
		vec3 col = mix(iris, white, smoothstep(0.0075, 0.0081, r));
		col = mix(col, vec3(0.09), smoothstep(0.0009, 0.0, abs(r - 0.0076)) * 0.9);
		col = mix(col, vec3(0.03), smoothstep(0.0032, 0.0026, r));
		return mix(col, vec3(0.97), smoothstep(0.0014, 0.0009, length(g - vec2(0.0024, 0.0028))));
	}
	if (m == MOUTH) { return vec3(0.09, 0.05, 0.065); }
	if (m == HAIR) {
		float along = hair_raw(p).y;
		float s = noise(vec2(along * 700.0, p.y * 8.0)) - 0.5 + 0.7 * (noise(vec2(along * 260.0, p.y * 4.0)) - 0.5);
		gloss = 0.45;
		return mix(vec3(0.5, 0.51, 0.56), vec3(0.83, 0.84, 0.88), clamp(0.55 + s * 0.8, 0.0, 1.0)) * (0.86 + 0.14 * smoothstep(1.0, 1.35, p.y));
	}
	if (m == COAT || m == LINING) {
		float around = atan(ax, p.z);
		vec3 c = mix(vec3(0.088, 0.093, 0.114), vec3(0.128, 0.133, 0.156), worn) * (0.86 + 0.24 * grain);
		if (m == LINING) { c = mix(vec3(0.19, 0.165, 0.155), vec3(0.25, 0.22, 0.2), worn); }
		// The inside of the skirt is lining with rows of names.
		float facing_in = dot(normalize(vec3(p.x, 0.0, p.z + 0.02)), n);
		float edge = (around - skirt_opening(p.y)) * length(p.xz);
		vec2 strip = vec2(0.0);
		if (arms(vec3(ax, p.yz)) < 0.03) {
			// Sleeves carry no names.
		} else if (p.y < 1.0 && facing_in < -0.05) {
			c = mix(vec3(0.21, 0.185, 0.17), vec3(0.27, 0.24, 0.22), worn);
			strip = name_strip(vec2(around * 0.26, p.y), vec2(0.085, 0.034));
		} else if (p.y < 1.0 && edge > 0.004 && edge < 0.046 && p.z > -0.02) {
			strip = name_strip(vec2(edge - 0.004, p.y), vec2(0.042, 0.03));
		} else if (p.y < 0.79 && p.z < 0.0 && ax < 0.062 + (0.8 - p.y) * 0.04 && ax > 0.012 + (0.8 - p.y) * 0.04) {
			strip = name_strip(vec2(ax - 0.012 - (0.8 - p.y) * 0.04, p.y), vec2(0.05, 0.034));
		}
		if (m == COAT && p.y > 1.325 && p.y < 1.37 + 0.02 * cos(around * 2.0)) {
			c = mix(c, vec3(0.62, 0.42, 0.16), smoothstep(0.0035, 0.002, abs(p.y - 1.362 - 0.02 * cos(around * 2.0))));
		}
		c = mix(c, vec3(0.64, 0.6, 0.5) * (0.82 + 0.25 * worn), strip.x);
		c = mix(c, vec3(0.13, 0.11, 0.11), strip.y);
		// Ash on the hem.
		return mix(c, vec3(0.42, 0.41, 0.4), 0.45 * smoothstep(0.5, 0.28, p.y + 0.09 * worn));
	}
	if (m == TUNIC) {
		vec3 c = vec3(0.15, 0.052, 0.075) * (0.9 + 0.2 * noise(vec2(p.x * 500.0, p.y * 900.0)));
		float edge = p.x * 0.78 - (p.y - 1.32) * 0.62;
		vec3 gold = vec3(0.62, 0.42, 0.16);
		c = mix(c, gold, smoothstep(0.0045, 0.003, abs(ax - (p.y - 1.352) * 0.5 - 0.004)) * step(0.0, p.z) * step(1.34, p.y));
		float vine = min(abs(edge + 0.022 + 0.006 * sin(p.y * 110.0)), abs(edge + 0.022 - 0.006 * sin(p.y * 110.0)));
		c = mix(c, gold, smoothstep(0.0017, 0.0008, vine) * step(1.06, p.y) * step(p.y, 1.4) * step(0.0, p.z));
		return mix(c, gold, smoothstep(0.003, 0.001, abs(edge + 0.006)) * step(1.06, p.y) * step(0.0, p.z));
	}
	if (m == LINEN) { return mix(vec3(0.5, 0.47, 0.4), vec3(0.64, 0.6, 0.51), worn) * (0.86 + 0.2 * grain); }
	if (m == LEATHER) { gloss = 0.3; return mix(vec3(0.105, 0.062, 0.05), vec3(0.165, 0.098, 0.075), worn) * (0.88 + 0.2 * grain); }
	if (m == SOLE) { gloss = 0.2; return vec3(0.1, 0.08, 0.07) * (0.9 + 0.3 * worn); }
	if (m == GLOVE) {
		gloss = 0.22;
		float ash = smoothstep(0.93, 0.83, p.y + 0.05 * worn);
		return mix(vec3(0.13, 0.115, 0.115), vec3(0.43, 0.42, 0.41), ash * 0.8) * (0.88 + 0.2 * grain);
	}
	if (m == METAL) { gloss = 0.75; return mix(vec3(0.24, 0.235, 0.225), vec3(0.38, 0.35, 0.3), worn); }
	if (m == GLASS) {
		float core = length((p - LANTERN + vec3(0.0, 0.015, 0.0)) * vec3(1.0, 0.55, 1.0));
		return mix(vec3(1.5, 1.2, 0.7), vec3(0.95, 0.5, 0.18), smoothstep(0.0, 0.045, core));
	}
	if (m == GLASS + 0.5) { gloss = 1.0; return vec3(0.6, 0.61, 0.62) * (0.85 + 0.2 * grain); }
	if (m == BOOK) { gloss = 0.25; return mix(vec3(0.2, 0.09, 0.075), vec3(0.28, 0.135, 0.1), worn); }
	if (m == PAGES) { return vec3(0.62, 0.57, 0.46) * (0.75 + 0.3 * step(0.5, fract(p.x * 260.0 + p.z * 260.0))); }
	return vec3(0.12, 0.125, 0.145) * (0.85 + 0.3 * grain);
}

// Where no lantern light falls, thin cold lines keep the form.
float line_cold(float s) { return smoothstep(0.62, 0.95, s); }

// White-line engraving: light cuts lines out of soot. The brighter the form, the wider the cut.
vec4 engraved(vec3 p, float m, vec3 fwd, vec3 right, vec3 up, float px) {
	vec3 n = normal_at(p, max(px * 0.7, 0.0004));
	float gloss;
	vec3 base = albedo(p, n, m, gloss);
	vec3 to_lamp = lamp - p;
	float far = length(to_lamp);
	vec3 l = to_lamp / far;
	float ao = 0.0;
	for (int i = 1; i <= 5; i++) {
		float s = 0.0035 * float(i * i);
		ao += max(s - scene(p + n * s).x / 0.7, 0.0) / s * 0.2;
	}
	float shadow = 1.0;
	float st = 0.01;
	for (int i = 0; i < 26; i++) {
		float s = scene(p + n * 0.003 + l * st).x;
		shadow = min(shadow, mix(16.0, 5.0, lamp_soft) * s / st);
		st += clamp(s, 0.005, 0.04);
		if (shadow < 0.01 || st > far) { break; }
	}
	shadow = clamp(shadow, 0.0, 1.0);
	float wrap = lamp_soft * 0.6;
	float kd = clamp((dot(n, l) + wrap) / (1.0 + wrap), 0.0, 1.0) * mix(lamp_soft * 0.35, 1.0, shadow);
	kd *= clamp(0.2 / (far * far), 0.0, 1.7) * clamp(1.0 - ao * 1.1, 0.0, 1.0);
	float rim = pow(1.0 - clamp(-dot(n, fwd), 0.0, 1.0), 2.5) * clamp(dot(n, right) * -0.6 + n.y * 0.5 + 0.2, 0.0, 1.0);
	bool eye = m == EYE;
	bool skin = m == SKIN || m == LIPS || m == LID;
	float value = dot(base, vec3(0.3, 0.55, 0.15));
	float tone = kd * (skin ? 1.0 : (m == HAIR ? 1.0 : 0.8));
	// Lines wrap around the form: flat cuts would read as a grid.
	float pitch_px = skin ? 4.6 : (m == HAIR ? 4.0 : 6.5);
	float across = m == HAIR ? hair_raw(turned(p)).y * 0.5 + dot(p, right) * 0.35 : dot(p, normalize(up + right * 0.25)) + dot(n, right) * 0.022;
	float s1 = abs(fract(across / (px * pitch_px * 2.0)) - 0.5) * 2.0;
	float cut = clamp(tone * 1.25, 0.0, 1.0);
	float line = smoothstep(1.0 - cut - 0.22, 1.0 - cut + 0.22, s1);
	float s2 = abs(fract((dot(p, normalize(up - right * 0.9)) + dot(n, up) * 0.02) / (px * pitch_px * 2.3)) - 0.5) * 2.0;
	line *= mix(smoothstep(0.1, 0.4, s2), 1.0, smoothstep(0.1, 0.42, tone));
	float fill = smoothstep(0.35, 0.95, tone) * 0.75 + tone * 0.25;
	float ink = mix(line, 1.0, fill * (skin ? 0.8 : 0.5));
	vec3 warm = mix(vec3(1.0, 0.56, 0.25), vec3(1.0, 0.8, 0.55), smoothstep(0.2, 1.0, tone));
	vec3 col = base * warm * (0.35 + tone * 2.3) * ink * smoothstep(0.0, 0.12, tone);
	col += vec3(0.1, 0.12, 0.17) * (0.25 + value) * line_cold(s1) * (0.35 + 0.65 * clamp(dot(n, normalize(up - fwd)), 0.0, 1.0)) * clamp(1.0 - ao, 0.0, 1.0);
	col += rim * vec3(0.2, 0.24, 0.33) * (m == HAIR ? 0.9 : 0.5) * step(0.4, s1);
	vec3 half_way = normalize(l - fwd);
	float spec = pow(clamp(dot(n, half_way), 0.0, 1.0), mix(18.0, 60.0, gloss)) * gloss * shadow;
	col += spec * warm * (skin ? 0.35 : 0.5);
	if (eye) {
		col = base * mix(vec3(0.5, 0.42, 0.36), warm, clamp(kd * 1.6 + 0.25, 0.0, 1.0)) * (0.2 + clamp(kd, 0.0, 0.8) * 1.6);
	}
	if (m == MOUTH) { col = vec3(0.02, 0.012, 0.012); }
	float facing = clamp(-dot(n, fwd), 0.0, 1.0);
	col *= mix(m == HAIR ? 0.5 : 0.12, 1.0, smoothstep(0.08, 0.28, facing));
	// The bust dissolves into the dark at the bottom.
	float fade = smoothstep(1.33, 1.43, p.y);
	float sideways = abs(dot(p - look, right)) / span;
	fade *= smoothstep(0.8, 0.62, sideways + 0.03 * sin(p.y * 900.0));
	return vec4(pow(clamp(col / (1.0 + max(col - 0.8, 0.0) * 0.6), 0.0, 1.0), vec3(1.0 / 1.9)) * fade, fade);
}

void fragment() {
	vec2 uv = (FRAGCOORD.xy / image_size) * 2.0 - 1.0;
	uv.x *= image_size.x / image_size.y;
	uv.y = -uv.y;
	float cy = cos(yaw), sy = sin(yaw), cp = cos(pitch), sp = sin(pitch);
	vec3 fwd = -vec3(sy * cp, sp, cy * cp);
	vec3 right = vec3(cy, 0.0, -sy);
	vec3 up = cross(right, fwd);
	vec3 ro = look + (right * uv.x + up * uv.y) * span - fwd * 2.2;
	float t = 0.4;
	vec2 hit = vec2(1.0, 0.0);
	float nearest = 1e3;
	float px = span * 2.0 / image_size.y;
	bool found = false;
	float part_hit = 0.0;
	for (int i = 0; i < 260; i++) {
		vec3 found_part = posed(ro + fwd * t);
		hit = found_part.xy;
		part_hit = found_part.z;
		nearest = min(nearest, hit.x);
		if (hit.x < px * 0.25) { found = true; break; }
		t += hit.x * 0.6;
		if (t > 4.2) { break; }
	}
	vec3 col = paper;
	float alpha = 0.0;
	if (found) {
		vec3 p = ro + fwd * t;
		vec3 n = normal_at(p, max(px * 0.6, 0.00025));
		float gloss;
		vec3 base = albedo(painted_at(p, part_hit), n, hit.y, gloss);
		// Even studio light fixed to the camera.
		vec3 key = normalize(right * -0.45 + up * 0.65 - fwd * 0.75);
		vec3 fill = normalize(right * 0.8 + up * 0.15 - fwd * 0.6);
		float ao = 0.0;
		float w = 1.0;
		for (int i = 1; i <= 5; i++) {
			float s = 0.006 * float(i * i) * 0.6 + 0.002;
			ao += w * max(s - scene(p + n * s).x, 0.0) / s;
			w *= 0.72;
		}
		float occ = clamp(1.0 - ao * 0.27, 0.0, 1.0);
		float shadow = 1.0;
		float st = 0.012;
		for (int i = 0; i < 22; i++) {
			float s = scene(p + n * 0.003 + key * st).x;
			shadow = min(shadow, 9.0 * s / st);
			st += clamp(s, 0.008, 0.05);
			if (shadow < 0.01 || st > 0.6) { break; }
		}
		shadow = clamp(shadow, 0.0, 1.0);
		float kd = clamp(dot(n, key) * 0.8 + 0.2, 0.0, 1.0) * mix(0.45, 1.0, shadow);
		float light = kd * 1.15 + clamp(dot(n, fill), 0.0, 1.0) * 0.38 + 0.36 + 0.14 * n.y;
		light *= occ;
		bool soft = hit.y == SKIN || hit.y == LIPS || hit.y == LID;
		float edge_at = soft ? 0.66 : 0.8;
		float cel = mix(soft ? 0.74 : 0.6, 1.0, smoothstep(edge_at - 0.03, edge_at + 0.03, light));
		cel = mix(cel, soft ? 1.2 : 1.38, smoothstep(1.4, 1.46, light));
		light = mix(light, cel, soft ? 0.85 : 0.72);
		vec3 half_way = normalize(key - fwd);
		float spec = pow(clamp(dot(n, half_way), 0.0, 1.0), mix(14.0, 70.0, gloss)) * gloss * 0.55 * shadow;
		if (hit.y == GLASS) { light = 1.0; spec = 0.0; }
		col = base * light * vec3(1.02, 1.0, 0.97) + spec * vec3(0.9, 0.92, 1.0) * 0.6;
		float rim = pow(1.0 - clamp(-dot(n, fwd), 0.0, 1.0), 3.0);
		col += rim * 0.07 * vec3(0.7, 0.78, 1.0) * occ;
		// Engraved hatching follows the form and thickens in shade.
		float tone = clamp(light, 0.0, 1.4);
		float scale = 2.0 / max(px * 6.5, 0.0004);
		float lines = sin((dot(p, up) + dot(p, right) * 0.35 + n.x * 0.012) * scale);
		if (hit.y != EYE && hit.y != GLASS) {
			col *= 1.0 - 0.0 * smoothstep(0.1, 0.9, lines) * smoothstep(0.95, 0.35, tone) * (hit.y == COAT || hit.y == TUNIC || hit.y == TROUSERS || hit.y == SKIN ? 0.5 : (hit.y == HAIR ? 0.25 : 1.0));
		}
		// Ink contour.
		float facing = clamp(-dot(n, fwd), 0.0, 1.0);
		col *= mix(hit.y == HAIR ? 0.45 : 0.22, 1.0, smoothstep(0.1, 0.27, facing));
		alpha = 1.0;
	} else {
		col = mix(col * 0.45, col, smoothstep(0.0, px * 1.6, nearest));
	}
	col = col / (1.0 + max(col - 0.75, 0.0) * 0.5);
	col *= found ? 0.92 : 1.0;
	if (debug == 1 && found) {
		col = vec3(hit.y / 20.0, fract(hit.x * 5000.0), step(3.9, t));
	}
	if (portrait > 1.5) {
		COLOR = vec4(0.0);
		if (found) {
			vec3 p = ro + fwd * t;
			vec3 n = normal_at(p, max(px * 0.7, 0.0004));
			vec3 view_n = vec3(dot(n, right), dot(n, up), -dot(n, fwd));
			bool soft = hit.y == SKIN || hit.y == LIPS || hit.y == LID || hit.y == MOUTH;
			float kind = soft ? 1.0 : (hit.y == HAIR ? 2.0 : (hit.y == METAL ? 3.0 : 0.0));
			float line = hit.y == HAIR ? (hair_raw(turned(p)).y * 0.5 + dot(p, right) * 0.35) / (px * 7.0) : (dot(p, normalize(up + right * 0.25)) + dot(n, right) * 0.02) / (px * (soft ? 9.0 : 13.0));
			float open_air = clamp(scene(p + n * 0.02).x / 0.012, 0.0, 1.0);
			COLOR = framed(hit.y == EYE ? eye_spark(view_n, vec3(1.0, 0.6, 0.12)) : silhouette(view_n, line, kind, open_air), uv, image_size.x / image_size.y);
		}
	} else if (portrait > 0.5) {
		COLOR = vec4(0.0);
		if (found) { COLOR = engraved(ro + fwd * t, hit.y, fwd, right, up, px); }
	} else if (debug == 2) {
		vec3 n = found ? normal_at(ro + fwd * t, px) : vec3(0.0);
		COLOR = found ? vec4(vec3(dot(n, right), dot(n, up), -dot(n, fwd)) * 0.5 + 0.5, 1.0) : vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		COLOR = vec4(pow(clamp(col, 0.0, 1.0), vec3(1.0 / 1.8)), 1.0);
	}
}
