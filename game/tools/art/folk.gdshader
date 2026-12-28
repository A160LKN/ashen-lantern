shader_type canvas_item;
render_mode unshaded;
// Villagers for the world map: one distance field per person, drawn like the heroine.

uniform vec2 image_size = vec2(512.0, 576.0);
uniform float yaw = 0.0;
uniform float pitch = 0.0;
uniform vec3 look = vec3(0.0, 0.9, 0.0);
uniform float span = 1.1;
uniform int who = 0; // 0 Bram, 1 Pim, 2 Lars
uniform int debug = 0; // 2 writes view normals on black
uniform float breath = 0.0;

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
vec2 head(vec3 p, float y, float s) {
	vec3 h = (p - vec3(0.0, y, 0.015)) / s;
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
	r = pick(r, vec2(cap(p, vec3(0.275, 0.0, 0.25), vec3(0.27, 1.74, 0.24), 0.017, 0.015), 9.0));
	r = pick(r, vec2(ell(p - vec3(0.27, 1.8, 0.24), vec3(0.03, 0.1, 0.012)), 5.0));
	r = pick(r, vec2(cone(p, 1.38, 1.5, vec2(0.13, 0.12), vec2(0.085, 0.085)), 6.0));
	r = pick(r, head(p, 1.6, 1.05));
	// A tired moustache.
	r = pick(r, vec2(ell(q - vec3(0.028, 1.545, 0.112), vec3(0.034, 0.014, 0.018)), 7.0));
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
	r = pick(r, vec2(arm, 6.0));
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
	float hair = max(ell(p - vec3(0.0, 1.485, 0.035), vec3(0.102, 0.128, 0.115)), min(p.z - 0.075, 1.535 - p.y));
	hair = min(hair, cap(q, vec3(0.085, 1.5, 0.04), vec3(0.09, 1.3, 0.05), 0.026, 0.012));
	return pick(r, vec2(hair, 7.0));
}

vec2 scene(vec3 p) {
	p.y -= breath * smoothstep(0.4, 1.2, p.y);
	return who == 0 ? bram(p) : (who == 1 ? pim(p) : lars(p));
}

vec3 normal_at(vec3 p, float e) {
	vec2 k = vec2(1.0, -1.0);
	return normalize(k.xyy * scene(p + k.xyy * e).x + k.yyx * scene(p + k.yyx * e).x + k.yxy * scene(p + k.yxy * e).x + k.xxx * scene(p + k.xxx * e).x);
}

vec3 albedo(vec3 p, float m) {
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
	if (found) {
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
