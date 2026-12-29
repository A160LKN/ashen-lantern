shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Villagers for the world map: one distance field per person, drawn like the heroine.

uniform vec2 image_size = vec2(512.0, 576.0);
uniform float yaw = 0.0;
uniform float pitch = 0.0;
uniform vec3 look = vec3(0.0, 0.9, 0.0);
uniform float span = 1.1;
uniform int who = 0; // 0 Bram, 1 Pim, 2 Lars, 3 Vedan, 4 Oska, 5 Hald
uniform int debug = 0; // 2 writes view normals on black
uniform float breath = 0.0;
uniform float stride = 0.0; // -1 to 1, one leg ahead of the other
uniform float bob = 0.0;
uniform float bust = 0.0; // 1 draws the silhouette for a talk, with a finer head
uniform vec3 tilt = vec3(0.0); // nod, turn and lean of the head
uniform float shrug = 0.0;
#include "res://tools/art/silhouette.gdshaderinc"

float smin(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}
vec2 pick(vec2 a, vec2 b) { return a.x < b.x ? a : b; }
float ell(vec3 p, vec3 r) {
	float k = length(p / r);
	return k * (k - 1.0) / max(length(p / (r * r)), 1e-4);
}
float cap(vec3 p, vec3 a, vec3 b, float ra, float rb) {
	float h = clamp(dot(p - a, b - a) / dot(b - a, b - a), 0.0, 1.0);
	return length(p - mix(a, b, h)) - mix(ra, rb, h);
}
float cone(vec3 p, float y0, float y1, vec2 r0, vec2 r1) {
	float t = clamp((p.y - y0) / (y1 - y0), 0.0, 1.0);
	vec2 r = mix(r0, r1, t);
	return max((length(p.xz / r) - 1.0) * min(r.x, r.y), max(y0 - p.y, p.y - y1));
}
float cyl(vec3 p, float r, float h) { return max(length(p.xz) - r, abs(p.y) - h); }

// Materials: 1 skin, 2 coat, 3 trousers, 4 leather, 5 metal, 6 cloth, 7 hair, 8 dark, 9 wood
vec2 fine_head(vec3 h, float s) {
	vec3 q = vec3(abs(h.x), h.yz);
	float d = ell(h - vec3(0.0, 0.022, -0.012), vec3(0.079, 0.1, 0.1));
	d = smin(d, ell(h - vec3(0.0, -0.052, 0.026), vec3(0.056, 0.062, 0.062)), 0.05);
	d = smin(d, ell(h - vec3(0.0, -0.102, 0.058), vec3(0.022, 0.016, 0.02)), 0.035);
	d = smin(d, cap(q, vec3(0.012, 0.036, 0.086), vec3(0.052, 0.034, 0.066), 0.009, 0.007), 0.025);
	d = smin(d, ell(q - vec3(0.045, -0.02, 0.06), vec3(0.022, 0.018, 0.022)), 0.03);
	d = -smin(-d, ell(q - vec3(0.032, 0.012, 0.098), vec3(0.02, 0.012, 0.018)), 0.016);
	d = smin(d, cap(h, vec3(0.0, 0.026, 0.088), vec3(0.0, -0.022, 0.114), 0.007, 0.011), 0.014);
	d = smin(d, ell(h - vec3(0.0, -0.054, 0.09), vec3(0.021, 0.0055, 0.01)), 0.009);
	d = smin(d, ell(h - vec3(0.0, -0.066, 0.087), vec3(0.018, 0.006, 0.01)), 0.009);
	d = smin(d, ell(q - vec3(0.081, -0.004, -0.012), vec3(0.01, 0.03, 0.019)), 0.008);
	return pick(vec2(d * s * 0.85, 1.0), vec2((length(q - vec3(0.032, 0.012, 0.071)) - 0.0145) * s, 8.0));
}
vec2 head(vec3 p, float y, float s) {
	vec3 h = (p - vec3(0.0, y, 0.015)) / s;
	if (bust > 0.5) { return fine_head(h, s); }
	float d = smin(ell(h, vec3(0.085, 0.112, 0.095)), ell(h - vec3(0.0, -0.06, 0.02), vec3(0.062, 0.06, 0.07)), 0.05);
	d = smin(d, ell(h - vec3(0.0, -0.012, 0.098), vec3(0.014, 0.03, 0.022)), 0.02);
	vec2 r = vec2(d * s, 1.0);
	vec3 e = vec3(abs(h.x) - 0.034, h.y - 0.012, h.z - 0.083);
	return pick(r, vec2(ell(e, vec3(0.013, 0.008, 0.014)) * s, 8.0));
}

vec2 bram(vec3 p) {
	vec3 q = vec3(abs(p.x), p.yz);
	// A quilted guard's coat, heavy shoulders, a kettle hat and a staff he leans on.
	float quilt = 0.006 * abs(sin(p.x * 34.0)) + 0.004 * abs(sin(p.y * 26.0));
	float coat = cone(p, 0.5, 1.06, vec2(0.235, 0.19), vec2(0.17, 0.14));
	coat = smin(coat, ell(p - vec3(0.0, 1.22, 0.0), vec3(0.215, 0.27, 0.15)), 0.08) - quilt;
	vec2 r = vec2(coat * 0.8, 2.0);
	r = pick(r, vec2(cap(q, vec3(0.1, 0.55, 0.0), vec3(0.11, 0.1, 0.0), 0.075, 0.055), 3.0));
	r = pick(r, vec2(ell(q - vec3(0.115, 0.05, 0.04), vec3(0.06, 0.055, 0.12)), 4.0));
	r = pick(r, vec2(cap(q, vec3(0.115, 0.3, 0.0), vec3(0.115, 0.08, 0.0), 0.066, 0.06), 4.0));
	float left = cap(p, vec3(0.2, 1.36, 0.0), vec3(0.27, 1.12, 0.03), 0.066, 0.052);
	left = smin(left, cap(p, vec3(0.27, 1.12, 0.03), vec3(0.27, 1.1, 0.2), 0.05, 0.04), 0.03);
	float right = cap(p, vec3(-0.2, 1.36, 0.0), vec3(-0.25, 1.08, 0.0), 0.066, 0.05);
	right = smin(right, cap(p, vec3(-0.25, 1.08, 0.0), vec3(-0.2, 0.86, 0.06), 0.048, 0.04), 0.03);
	r = pick(r, vec2(min(left, right), 2.0));
	r = pick(r, vec2(min(ell(p - vec3(0.27, 1.11, 0.235), vec3(0.042)), ell(p - vec3(-0.19, 0.82, 0.07), vec3(0.04, 0.052, 0.04))), 1.0));
	r = pick(r, vec2(max(abs(cone(p, 0.96, 1.03, vec2(0.196, 0.166), vec2(0.192, 0.162))) - 0.008, 0.96 - p.y), 4.0));
	if (bust < 0.5) {
		r = pick(r, vec2(cap(p, vec3(0.275, 0.0, 0.25), vec3(0.27, 1.74, 0.24), 0.017, 0.015), 9.0));
		r = pick(r, vec2(ell(p - vec3(0.27, 1.8, 0.24), vec3(0.03, 0.1, 0.012)), 5.0));
	} else {
		r = pick(r, vec2(smin(cap(q, vec3(0.0, 1.45, -0.01), vec3(0.2, 1.36, 0.0), 0.05, 0.068), coat, 0.06), 2.0));
	}
	r = pick(r, vec2(cone(p, 1.38, 1.5, vec2(0.13, 0.12), vec2(0.085, 0.085)), 6.0));
	r = pick(r, head(p, 1.6, 1.05));
	// A tired moustache.
	r = pick(r, vec2(bust > 0.5 ? cap(q, vec3(0.006, 1.558, 0.122), vec3(0.052, 1.532, 0.095), 0.011, 0.004) : ell(q - vec3(0.028, 1.545, 0.112), vec3(0.034, 0.014, 0.018)), 7.0));
	float hat = max(ell(p - vec3(0.0, 1.655, 0.0), vec3(0.118, 0.13, 0.125)), 1.655 - p.y);
	hat = smin(hat, ell(p - vec3(0.0, 1.658, 0.0), vec3(0.195, 0.02, 0.2)), 0.03);
	return pick(r, vec2(hat, 5.0));
}

vec2 pim(vec3 p) {
	vec3 q = vec3(abs(p.x), p.yz);
	// Nine years old: a coat cut down from a grown-up's and a hat that belongs to someone else.
	vec2 r = vec2(smin(cone(p, 0.36, 0.86, vec2(0.17, 0.145), vec2(0.105, 0.09)), ell(p - vec3(0.0, 0.84, 0.0), vec3(0.125, 0.12, 0.095)), 0.06) * 0.8, 6.0);
	r = pick(r, vec2(cap(q, vec3(0.06, 0.4, 0.0), vec3(0.062, 0.08, 0.0), 0.045, 0.035), 3.0));
	r = pick(r, vec2(ell(q - vec3(0.065, 0.04, 0.03), vec3(0.045, 0.043, 0.082)), 4.0));
	float arm = cap(p, vec3(0.115, 0.88, 0.0), vec3(0.165, 0.7, 0.03), 0.044, 0.044);
	arm = min(arm, cap(p, vec3(0.165, 0.7, 0.03), vec3(0.13, 0.62, 0.1), 0.044, 0.046));
	arm = min(arm, cap(p, vec3(-0.115, 0.88, 0.0), vec3(-0.17, 0.66, 0.0), 0.044, 0.046));
	r = pick(r, vec2(bust > 0.5 ? smin(arm, cap(q, vec3(0.0, 0.93, 0.0), vec3(0.11, 0.88, 0.0), 0.05, 0.048), 0.05) : arm, 6.0));
	r = pick(r, vec2(cap(p, vec3(0.12, 0.6, 0.12), vec3(0.09, 0.62, 0.17), 0.012, 0.01), 8.0));
	r = pick(r, vec2(ell(p - vec3(0.125, 0.6, 0.115), vec3(0.028)), 1.0));
	r = pick(r, vec2(cone(p, 0.88, 0.98, vec2(0.1, 0.09), vec2(0.07, 0.07)), 2.0));
	r = pick(r, head(p, 1.07, 0.98));
	float hat = ell(p - vec3(0.0, 1.165, -0.012), vec3(0.14, 0.105, 0.14));
	hat = smin(max(hat, 1.115 - p.y), ell(p - vec3(0.0, 1.118, 0.015), vec3(0.17, 0.024, 0.18)), 0.03);
	hat = smin(hat, ell(p - vec3(0.07, 1.23, -0.06), vec3(0.08, 0.05, 0.07)), 0.05);
	return pick(r, vec2(hat, 4.0));
}

vec2 lars(vec3 p) {
	vec3 q = vec3(abs(p.x), p.yz);
	// Thin, wrapped in a blanket, head down.
	float fold = 0.012 * sin(atan(p.x, p.z) * 11.0 + p.y * 4.0);
	float wrap = smin(cone(p, 0.26, 1.2, vec2(0.2, 0.17), vec2(0.15, 0.12)), ell(p - vec3(0.0, 1.26, 0.0), vec3(0.18, 0.16, 0.13)), 0.1) + fold * smoothstep(1.35, 0.6, p.y);
	vec2 r = vec2(wrap * 0.75, 6.0);
	r = pick(r, vec2(cap(q, vec3(0.07, 0.4, 0.0), vec3(0.075, 0.05, 0.0), 0.05, 0.036), 3.0));
	r = pick(r, vec2(ell(q - vec3(0.078, 0.035, 0.035), vec3(0.04, 0.036, 0.09)), 1.0));
	r = pick(r, vec2(ell(p - vec3(0.02, 1.14, 0.135), vec3(0.055, 0.035, 0.03)), 1.0));
	r = pick(r, head(p - vec3(0.0, 0.0, 0.05), 1.47, 0.98));
	float locks = bust > 0.5 ? 0.007 * sin(atan(p.x, p.z - 0.035) * 14.0) * smoothstep(1.62, 1.5, p.y) : 0.0;
	float hair = max(ell(p - vec3(0.0, 1.485, 0.035), vec3(0.102, 0.128, 0.115)) + locks, min(p.z - 0.075, 1.535 - p.y));
	hair = min(hair, cap(q, vec3(0.085, 1.5, 0.04), vec3(0.09, 1.3, 0.05), 0.026, 0.012));
	return pick(r, vec2(hair, 7.0));
}

vec2 vedan(vec3 p) {
	// Stooped, an apron over a wool shirt, hands too large for the sleeves.
	float bend = smoothstep(0.85, 1.5, p.y);
	p.z -= 0.13 * bend * bend;
	vec3 q = vec3(abs(p.x), p.yz);
	float body = smin(cone(p, 0.42, 1.04, vec2(0.2, 0.16), vec2(0.165, 0.135)), ell(p - vec3(0.0, 1.17, -0.015), vec3(0.2, 0.26, 0.15)), 0.09);
	vec2 r = vec2(body * 0.8, 6.0);
	float apron = max(max(body - 0.012, -p.z + 0.03), max(q.x - mix(0.16, 0.1, smoothstep(0.95, 1.2, p.y)), p.y - 1.27));
	r = pick(r, vec2(apron * 0.8, 9.0));
	r = pick(r, vec2(cap(q, vec3(0.06, 1.4, 0.045), vec3(0.085, 1.26, 0.12), 0.012, 0.012), 9.0));
	r = pick(r, vec2(cap(q, vec3(0.09, 0.5, 0.0), vec3(0.1, 0.1, 0.0), 0.07, 0.05), 3.0));
	r = pick(r, vec2(ell(q - vec3(0.105, 0.045, 0.04), vec3(0.055, 0.05, 0.115)), 4.0));
	float arm = smin(cap(q, vec3(0.185, 1.32, -0.01), vec3(0.245, 1.07, 0.0), 0.06, 0.046), cap(q, vec3(0.245, 1.07, 0.0), vec3(0.13, 0.95, 0.17), 0.046, 0.04), 0.03);
	arm = smin(arm, cap(q, vec3(0.0, 1.41, 0.0), vec3(0.18, 1.33, -0.01), 0.05, 0.062), 0.06);
	r = pick(r, vec2(arm, 6.0));
	r = pick(r, vec2(ell(q - vec3(0.085, 0.93, 0.2), vec3(0.06, 0.045, 0.045)), 1.0));
	r = pick(r, vec2(cap(p, vec3(0.0, 1.35, 0.0), vec3(0.0, 1.47, 0.03), 0.055, 0.05), 1.0));
	vec3 hp = p - vec3(0.0, 0.0, 0.045);
	r = pick(r, head(hp, 1.55, 1.04));
	vec3 h = (hp - vec3(0.0, 1.55, 0.015)) / 1.04;
	vec3 hq = vec3(abs(h.x), h.yz);
	// Hair only at the sides and the back, and a beard cut with a kitchen knife.
	float hair = ell(hq - vec3(0.05, -0.012, -0.045), vec3(0.05, 0.066, 0.07)) + 0.004 * sin(h.y * 190.0 + h.x * 60.0);
	hair = max(hair, h.z - 0.03);
	float beard = smin(ell(h - vec3(0.0, -0.112, 0.05), vec3(0.05, 0.055, 0.045)), ell(hq - vec3(0.052, -0.07, 0.02), vec3(0.018, 0.05, 0.034)), 0.03) + 0.0025 * sin(h.x * 330.0 + h.y * 40.0);
	beard = min(beard, ell(hq - vec3(0.018, -0.041, 0.1), vec3(0.024, 0.009, 0.012)));
	return pick(r, vec2(min(hair, beard) * 0.7, 7.0));
}

vec2 oska(vec3 p) {
	vec3 q = vec3(abs(p.x), p.yz);
	// Small and round under a shawl; two cups held against the chest.
	float skirt = cone(p, 0.06, 0.8, vec2(0.25, 0.22), vec2(0.15, 0.13)) + 0.008 * sin(atan(p.x, p.z) * 13.0);
	vec2 r = vec2(skirt * 0.75, 3.0);
	float shawl = smin(cone(p, 0.72, 1.14, vec2(0.22, 0.19), vec2(0.1, 0.09)), ell(p - vec3(0.0, 1.06, 0.0), vec3(0.185, 0.14, 0.13)), 0.08) + 0.006 * sin(p.y * 60.0 + q.x * 40.0);
	r = pick(r, vec2(shawl * 0.75, 6.0));
	r = pick(r, vec2(ell(q - vec3(0.06, 0.9, 0.185), vec3(0.035, 0.04, 0.032)), 1.0));
	float cups = max(cyl(q - vec3(0.055, 0.955, 0.215), 0.036, 0.034), -cyl(q - vec3(0.055, 0.975, 0.215), 0.029, 0.034));
	r = pick(r, vec2(cups, 5.0));
	r = pick(r, vec2(ell(q - vec3(0.07, 0.03, 0.06), vec3(0.045, 0.035, 0.08)), 4.0));
	r = pick(r, head(p, 1.27, 0.95));
	vec3 h = (p - vec3(0.0, 1.27, 0.015)) / 0.95;
	// The kerchief frames the face and is knotted under the chin.
	float cloth = ell(h - vec3(0.0, 0.012, -0.018), vec3(0.112, 0.142, 0.13)) + 0.0035 * sin(h.y * 95.0 + h.z * 60.0);
	cloth = smin(cloth, ell(h - vec3(0.0, -0.09, -0.12), vec3(0.075, 0.09, 0.05)), 0.05);
	cloth = -smin(-cloth, ell(h - vec3(0.0, -0.016, 0.115), vec3(0.074, 0.104, 0.1)), 0.006);
	cloth = smin(cloth, cap(vec3(abs(h.x), h.yz), vec3(0.074, -0.05, 0.035), vec3(0.012, -0.128, 0.062), 0.017, 0.016), 0.02);
	cloth = smin(cloth, cap(vec3(abs(h.x), h.yz), vec3(0.008, -0.13, 0.066), vec3(0.04, -0.19, 0.085), 0.012, 0.018), 0.01);
	return pick(r, vec2(cloth * 0.8 * 0.95, 2.0));
}

vec2 hald(vec3 p) {
	vec3 q = vec3(abs(p.x), p.yz);
	// Broad, in what is left of a cuirass. The left forearm is splinted and tied to the chest.
	float mail = cone(p, 0.62, 1.06, vec2(0.225, 0.18), vec2(0.185, 0.15)) - 0.003 * abs(sin(p.x * 90.0) * sin(p.y * 90.0));
	vec2 r = vec2(mail * 0.75, 3.0);
	float plate = ell(p - vec3(0.0, 1.24, 0.0), vec3(0.235, 0.27, 0.17));
	plate = smin(plate, ell(p - vec3(0.0, 1.2, 0.05), vec3(0.17, 0.2, 0.15)), 0.05);
	r = pick(r, vec2(plate * 0.8, 5.0));
	r = pick(r, vec2(cap(q, vec3(0.1, 0.65, 0.0), vec3(0.12, 0.1, 0.0), 0.085, 0.06), 3.0));
	r = pick(r, vec2(cap(q, vec3(0.115, 0.46, 0.012), vec3(0.12, 0.1, 0.01), 0.075, 0.066), 5.0));
	r = pick(r, vec2(ell(q - vec3(0.125, 0.05, 0.04), vec3(0.06, 0.055, 0.125)), 5.0));
	float pauldron = 1.0;
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		vec3 c = q - vec3(0.225 + k * 0.018, 1.4 - k * 0.055, 0.0);
		pauldron = min(pauldron, max(abs(ell(c, vec3(0.105, 0.085, 0.105)) + 0.006) - 0.007, -c.y - 0.02));
	}
	r = pick(r, vec2(pauldron * 0.7, 5.0));
	r = pick(r, vec2(smin(cap(p, vec3(-0.25, 1.36, 0.0), vec3(-0.31, 1.08, 0.0), 0.066, 0.052), cap(p, vec3(-0.31, 1.08, 0.0), vec3(-0.29, 0.84, 0.08), 0.052, 0.044), 0.03), 2.0));
	r = pick(r, vec2(ell(p - vec3(-0.285, 0.79, 0.095), vec3(0.045, 0.055, 0.045)), 4.0));
	r = pick(r, vec2(cap(p, vec3(0.25, 1.36, 0.0), vec3(0.3, 1.1, 0.03), 0.066, 0.052), 2.0));
	r = pick(r, vec2(cap(p, vec3(0.3, 1.1, 0.04), vec3(0.03, 1.17, 0.215), 0.05, 0.042) + 0.004 * sin(p.x * 120.0), 7.0));
	r = pick(r, vec2(min(cap(p, vec3(0.33, 1.13, 0.06), vec3(0.0, 1.21, 0.245), 0.011, 0.011), cap(p, vec3(0.32, 1.06, 0.07), vec3(0.0, 1.13, 0.255), 0.011, 0.011)), 9.0));
	r = pick(r, vec2(cap(p, vec3(0.12, 1.16, 0.2), vec3(-0.12, 1.47, 0.03), 0.02, 0.018), 7.0));
	r = pick(r, vec2(cone(p, 1.45, 1.54, vec2(0.105, 0.1), vec2(0.09, 0.09)), 5.0));
	r = pick(r, head(p, 1.67, 1.08));
	vec3 h = (p - vec3(0.0, 1.67, 0.015)) / 1.08;
	vec3 hq = vec3(abs(h.x), h.yz);
	float hair = max(ell(h - vec3(0.0, 0.03, -0.018), vec3(0.093, 0.113, 0.113)) + 0.003 * sin(h.x * 160.0 + h.z * 90.0), min(h.z - 0.045, 0.075 - h.y));
	float stubble = max(ell(h - vec3(0.0, -0.06, 0.026), vec3(0.06, 0.062, 0.062)), max(h.y + 0.07, 0.0 - h.z));
	return pick(r, vec2(min(hair, max(stubble, hq.x - 0.055)) * 0.8, 7.0));
}

float neck_of() {
	return who == 0 ? 1.47 : (who == 1 ? 0.95 : (who == 2 ? 1.35 : (who == 3 ? 1.44 : (who == 4 ? 1.15 : 1.55))));
}
vec3 posed(vec3 p) {
	if (bust < 0.5) { return p; }
	float neck = neck_of();
	p.y -= shrug * smoothstep(neck - 0.4, neck - 0.12, p.y) * smoothstep(neck + 0.03, neck - 0.07, p.y);
	float w = smoothstep(neck - 0.05, neck + 0.05, p.y);
	vec3 q = p - vec3(0.0, neck, 0.0);
	vec3 a = -tilt * w;
	q.yz = mat2(vec2(cos(a.x), sin(a.x)), vec2(-sin(a.x), cos(a.x))) * q.yz;
	q.xz = mat2(vec2(cos(a.y), sin(a.y)), vec2(-sin(a.y), cos(a.y))) * q.xz;
	q.xy = mat2(vec2(cos(a.z), sin(a.z)), vec2(-sin(a.z), cos(a.z))) * q.xy;
	return q + vec3(0.0, neck, 0.0);
}

vec2 scene(vec3 p) {
	p = posed(p);
	p.y -= bob;
	p.z -= sign(p.x) * stride * 0.2 * (1.0 - smoothstep(0.05, 0.85, p.y));
	p.y -= breath * smoothstep(0.4, 1.2, p.y);
	if (who == 3) { return vedan(p); }
	if (who == 4) { return oska(p); }
	if (who == 5) { return hald(p); }
	return who == 0 ? bram(p) : (who == 1 ? pim(p) : lars(p));
}

vec3 normal_at(vec3 p, float e) {
	vec2 k = vec2(1.0, -1.0);
	return normalize(k.xyy * scene(p + k.xyy * e).x + k.yyx * scene(p + k.yyx * e).x + k.yxy * scene(p + k.yxy * e).x + k.xxx * scene(p + k.xxx * e).x);
}

vec3 albedo(vec3 p, float m) {
	if (who == 3) {
		if (m == 6.0) { return vec3(0.3, 0.27, 0.24); }
		if (m == 7.0) { return vec3(0.5, 0.49, 0.47); }
		if (m == 9.0) { return vec3(0.36, 0.33, 0.27) * (0.8 + 0.2 * step(0.0, sin(p.x * 60.0) * sin(p.y * 45.0))); }
	}
	if (who == 4) {
		if (m == 2.0) { return vec3(0.42, 0.2, 0.16); }
		if (m == 6.0) { return mix(vec3(0.25, 0.23, 0.25), vec3(0.34, 0.3, 0.28), step(0.0, sin(p.y * 60.0))); }
		if (m == 5.0) { return vec3(0.52, 0.48, 0.4); }
	}
	if (who == 5) {
		if (m == 5.0) { return vec3(0.33, 0.34, 0.37); }
		if (m == 2.0) { return vec3(0.18, 0.19, 0.24); }
		if (m == 7.0) { return vec3(0.36, 0.31, 0.26); }
	}
	if (m == 1.0) { return who == 2 ? vec3(0.45, 0.33, 0.27) : vec3(0.47, 0.33, 0.26); }
	if (m == 2.0) { return who == 0 ? mix(vec3(0.17, 0.19, 0.24), vec3(0.24, 0.24, 0.27), step(0.0, sin(p.y * 26.0))) : vec3(0.36, 0.16, 0.13); }
	if (m == 3.0) { return vec3(0.13, 0.12, 0.13); }
	if (m == 4.0) { return who == 1 ? vec3(0.22, 0.15, 0.11) : vec3(0.15, 0.1, 0.08); }
	if (m == 5.0) { return vec3(0.36, 0.37, 0.4); }
	if (m == 6.0) {
		if (who == 0) { return vec3(0.33, 0.16, 0.13); }
		if (who == 1) { return vec3(0.33, 0.29, 0.22) * (step(0.55, abs(p.y - 0.55) * 8.0) * 0.25 + 0.75); }
		return mix(vec3(0.33, 0.32, 0.3), vec3(0.21, 0.2, 0.22), step(0.6, sin(p.y * 30.0)));
	}
	if (m == 7.0) { return who == 0 ? vec3(0.4, 0.38, 0.36) : vec3(0.2, 0.17, 0.15); }
	if (m == 9.0) { return vec3(0.2, 0.14, 0.1); }
	return vec3(0.03);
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
	float px = span * 2.0 / image_size.y;
	float t = 0.4;
	vec2 hit = vec2(1.0, 0.0);
	bool found = false;
	for (int i = 0; i < 200; i++) {
		hit = scene(ro + fwd * t);
		if (hit.x < px * 0.25) { found = true; break; }
		t += hit.x * 0.7;
		if (t > 4.2) { break; }
	}
	COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	if (bust > 0.5) {
		COLOR = vec4(0.0);
		if (found) {
			vec3 p = ro + fwd * t;
			vec3 n = normal_at(p, px * 0.7);
			vec3 view_n = vec3(dot(n, right), dot(n, up), -dot(n, fwd));
			float kind = hit.y == 1.0 ? 1.0 : (hit.y == 7.0 ? 2.0 : (hit.y == 5.0 ? 3.0 : 0.0));
			float line = kind == 2.0 ? (dot(p, right) + dot(n, up) * 0.02 + dot(p, up) * 0.3) / (px * 8.0) : (dot(p, normalize(up + right * 0.25)) + dot(n, right) * 0.02) / (px * (kind == 1.0 ? 9.0 : 13.0));
			float open_air = clamp(scene(p + n * 0.02).x / 0.012, 0.0, 1.0);
			COLOR = framed(hit.y == 8.0 ? eye_spark(view_n, vec3(0.4, 0.38, 0.34)) : silhouette(view_n, line, kind, open_air), uv, image_size.x / image_size.y);
		}
	} else if (found) {
		vec3 p = ro + fwd * t;
		vec3 n = normal_at(p, px);
		if (debug == 2) {
			COLOR.rgb = vec3(dot(n, right), dot(n, up), -dot(n, fwd)) * 0.5 + 0.5;
		} else {
			float occ = 0.0;
			for (int i = 1; i <= 4; i++) {
				float s = 0.02 * float(i);
				occ += max(s - scene(p + n * s).x, 0.0) / s * 0.2;
			}
			float light = clamp(dot(n, normalize(right * -0.45 + up * 0.65 - fwd * 0.75)), 0.0, 1.0);
			light = mix(0.62, 1.1, smoothstep(0.42, 0.52, light)) * (1.0 - occ * 0.7);
			vec3 col = albedo(p, hit.y) * light * 1.1;
			col *= mix(0.35, 1.0, smoothstep(0.08, 0.3, -dot(n, fwd)));
			COLOR.rgb = pow(clamp(col, 0.0, 1.0), vec3(1.0 / 1.8));
		}
	}
}
