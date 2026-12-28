shader_type canvas_item;
render_mode unshaded, blend_disabled;
// The ember dog for the fight screen. It faces +Z. Every part is drawn in four states: whole, cut, torn, lost.

uniform vec2 image_size = vec2(896.0, 640.0);
uniform float yaw = 1.0;
uniform float pitch = 0.12;
uniform vec3 look = vec3(0.0, 0.55, 0.0);
uniform float span = 0.6;
uniform int who = 0; // the state: 0 whole, 1 cut, 2 torn, 3 lost
uniform int debug = 0; // 2 light normals, 3 part and glow
uniform float breath = 0.0;

const float TORSO = 1.0;
const float HEAD = 2.0;
const float LEGS = 3.0;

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
float fbm(vec2 p) { return noise(p) * 0.55 + noise(p * 2.1 + 3.1) * 0.28 + noise(p * 4.3 + 7.7) * 0.17; }
float smin(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}
vec3 pick(vec3 a, vec3 b) { return a.x < b.x ? a : b; }
float ell(vec3 p, vec3 r) {
	float k = length(p / r);
	return k * (k - 1.0) / max(length(p / (r * r)), 1e-4);
}
float cap(vec3 p, vec3 a, vec3 b, float ra, float rb) {
	float h = clamp(dot(p - a, b - a) / dot(b - a, b - a), 0.0, 1.0);
	return length(p - mix(a, b, h)) - mix(ra, rb, h);
}
// Long fur lies back along the body.
float fur(vec3 p) { return (noise(vec2(p.z * 9.0 + p.y * 16.0, p.y * 42.0 - p.z * 20.0 + p.x * 9.0)) - 0.5) * 0.03; }

// x distance, y part, z material: 0 hide, 1 tooth and bone, 2 eye, 3 flesh, 4 claw
vec3 torso(vec3 p) {
	vec3 q = vec3(abs(p.x), p.yz);
	float d = ell(p - vec3(0.0, 0.62, 0.13), vec3(0.145, 0.195, 0.27));
	d = smin(d, ell(p - vec3(0.0, 0.665, -0.2), vec3(0.085, 0.095, 0.24)), 0.13);
	d = smin(d, ell(p - vec3(0.0, 0.64, -0.42), vec3(0.115, 0.14, 0.15)), 0.09);
	d = smin(d, ell(p - vec3(0.0, 0.79, 0.24), vec3(0.075, 0.075, 0.16)), 0.08);
	d = smin(d, cap(p, vec3(0.0, 0.72, 0.3), vec3(0.0, 0.83, 0.55), 0.115, 0.075), 0.08);
	// Hackles.
	float mane = cap(p, vec3(0.0, 0.84, 0.08), vec3(0.0, 0.92, 0.5), 0.028, 0.03) - 0.035 * abs(sin(p.z * 46.0 + p.y * 16.0));
	d = smin(d, mane * 0.6, 0.04);
	d = smin(d, cap(p, vec3(0.0, 0.7, -0.54), vec3(0.03, 0.47, -0.76), 0.034, 0.024), 0.05);
	d = smin(d, cap(p, vec3(0.03, 0.47, -0.76), vec3(0.05, 0.36, -0.92), 0.026, 0.008), 0.03);
	// Ribs: the hide has burnt away between them.
	float rib = abs(fract((p.z + (p.y - 0.62) * 0.35) * 13.5) - 0.5) * 2.0;
	float flank = smoothstep(0.17, 0.08, length((p.zy - vec2(0.09, 0.6)) * vec2(0.68, 1.0))) * smoothstep(0.04, 0.09, q.x);
	d += flank * smoothstep(0.35, 0.75, rib) * 0.034;
	float mat = flank > 0.5 && rib < 0.45 ? 1.0 : 0.0;
	d += fur(p) * (1.0 - flank);
	if (who > 0) {
		// Three slashes behind the shoulder; when torn they open to the spine.
		float wide = who == 1 ? 0.012 : 0.026;
		for (int i = 0; i < (who == 1 ? 2 : 4); i++) {
			vec3 c = p - vec3(0.0, 0.7, -0.06 - 0.075 * float(i));
			float cut = max(abs(c.z + c.y * 0.55) - wide, abs(c.y) - 0.1);
			if (cut < 0.004 && d < 0.02) { mat = 3.0; }
			d = max(d, -max(cut, -d - (who == 1 ? 0.014 : 0.035)));
		}
		if (who == 3 && fbm(p.zy * 9.0) > 0.52 && mat == 0.0) { mat = 3.0; d += 0.02; }
	}
	return vec3(d * 0.6, TORSO, mat);
}

vec3 head(vec3 p) {
	// Low and forward. A lost head hangs with the jaw broken.
	if (who >= 2) { p.y += (p.z - 0.55) * (who == 3 ? 0.75 : 0.2); }
	vec3 q = vec3(abs(p.x), p.yz);
	float d = ell(p - vec3(0.0, 0.86, 0.645), vec3(0.076, 0.074, 0.105));
	d = smin(d, cap(p, vec3(0.0, 0.858, 0.7), vec3(0.0, 0.812, 0.905), 0.052, 0.031), 0.04);
	d = smin(d, cap(q, vec3(0.03, 0.9, 0.72), vec3(0.052, 0.905, 0.66), 0.016, 0.018), 0.02);
	d = smin(d, ell(q - vec3(0.058, 0.83, 0.65), vec3(0.028, 0.045, 0.06)), 0.03);
	float ear = max(cap(q, vec3(0.052, 0.91, 0.6), vec3(0.085, 1.0, 0.53), 0.033, 0.006), -cap(q, vec3(0.062, 0.93, 0.62), vec3(0.09, 1.0, 0.56), 0.02, 0.004));
	d = smin(d, ear, 0.012);
	d += fur(p) * 0.45 * smoothstep(0.86, 0.72, p.z);
	vec3 r = vec3(d, HEAD, 0.0);
	r = pick(r, vec3(ell(p - vec3(0.0, 0.832, 0.925), vec3(0.021, 0.018, 0.017)), HEAD, 4.0));
	float drop = who == 3 ? 0.1 : (who == 2 ? 0.035 : 0.0);
	float jaw = cap(p, vec3(0.0, 0.79, 0.67), vec3(drop * 0.5, 0.705 - drop, 0.85), 0.034, 0.017);
	r = pick(r, vec3(jaw, HEAD, 0.0));
	r = pick(r, vec3(ell(p - vec3(0.0, 0.775, 0.745), vec3(0.026, 0.03, 0.08)), HEAD, 3.0));
	for (int i = 0; i < 6; i++) {
		if (who >= 1 && i == 2 || who >= 2 && i == 1) { continue; }
		float k = float(i);
		float z = 0.885 - k * 0.03;
		float len = i == 1 ? 0.05 : 0.026;
		vec3 top = vec3(0.02 + k * 0.004, 0.795 + k * 0.006, z);
		r = pick(r, vec3(cap(q, top, top - vec3(0.0, len, -0.004), 0.0085, 0.001), HEAD, 1.0));
		vec3 low = vec3(0.012 + k * 0.004, 0.725 - drop + k * 0.0135, z - 0.045);
		r = pick(r, vec3(cap(q, low, low + vec3(0.0, len * 0.8, 0.004), 0.0075, 0.001), HEAD, 1.0));
	}
	r = pick(r, vec3(ell(q - vec3(0.053, 0.872, 0.707), vec3(0.015, 0.012, 0.018)), HEAD, 2.0));
	if (who > 0) {
		float wide = who == 1 ? 0.009 : 0.02;
		vec3 c = p - vec3(0.05, 0.85, 0.73);
		float cut = max(min(abs(c.z + c.y * 0.9) - wide, abs(c.z + 0.05 + c.y * 0.9) - wide * 0.8), abs(c.y) - 0.065);
		if (cut < 0.003 && r.x < 0.012 && r.z == 0.0) { r.z = who == 1 ? 3.0 : (abs(c.y) < 0.03 ? 1.0 : 3.0); }
		r.x = max(r.x, -max(cut, -r.x - 0.012));
	}
	return vec3(r.x * 0.75, r.yz);
}

vec3 legs(vec3 p) {
	vec3 r = vec3(9.0, LEGS, 0.0);
	for (int i = 0; i < 2; i++) {
		// The near side is on -X for the viewer of the fight.
		float side = i == 0 ? 1.0 : -1.0;
		float step_z = i == 0 ? 0.05 : -0.06;
		vec3 q = vec3(p.x * side, p.yz);
		float front = smin(cap(q, vec3(0.095, 0.62, 0.24), vec3(0.115, 0.36, 0.2 + step_z), 0.075, 0.04), cap(q, vec3(0.115, 0.36, 0.2 + step_z), vec3(0.115, 0.08, 0.27 + step_z), 0.036, 0.026), 0.03);
		float hind = smin(cap(q, vec3(0.085, 0.62, -0.42), vec3(0.12, 0.38, -0.32 - step_z), 0.09, 0.046), cap(q, vec3(0.12, 0.38, -0.32 - step_z), vec3(0.12, 0.23, -0.52 - step_z), 0.042, 0.025), 0.03);
		hind = smin(hind, cap(q, vec3(0.12, 0.23, -0.52 - step_z), vec3(0.12, 0.05, -0.46 - step_z), 0.025, 0.023), 0.02);
		front = min(front, ell(q - vec3(0.115, 0.035, 0.31 + step_z), vec3(0.038, 0.034, 0.062)));
		hind = min(hind, ell(q - vec3(0.12, 0.035, -0.42 - step_z), vec3(0.036, 0.032, 0.06)));
		float mat = 0.0;
		if (who == 3 && i == 0) {
			// The near foreleg ends above the wrist.
			float stump = 0.27 + 0.03 * noise(p.xz * 60.0);
			if (p.z > 0.0) {
				if (front < 0.02 && p.y < stump + 0.02) { mat = 3.0; }
				front = max(front, stump - p.y);
				front = min(front, cap(q, vec3(0.115, 0.3, 0.22 + step_z), vec3(0.115, 0.225, 0.235 + step_z), 0.014, 0.009));
				if (p.y < stump - 0.004) { mat = 1.0; }
			}
		}
		float d = min(front, hind) + fur(p) * 0.6 * smoothstep(0.1, 0.35, p.y);
		if (who > 0 && mat == 0.0 && i == 0) {
			float cut = min(max(abs(p.y - 0.47 + (p.z - 0.2) * 0.6) - (who == 1 ? 0.011 : 0.022), abs(p.z - 0.2) - 0.12), max(abs(p.y - 0.5 - (p.z + 0.38) * 0.5) - (who == 1 ? 0.012 : 0.024), abs(p.z + 0.38) - 0.13));
			if (who >= 2) { cut = min(cut, max(abs(p.y - 0.36 + (p.z - 0.2) * 0.4) - 0.016, abs(p.z - 0.2) - 0.1)); }
			if (cut < 0.003 && d < 0.012) { mat = 3.0; }
			d = max(d, -max(cut, -d - 0.014));
		}
		r = pick(r, vec3(d * 0.7, LEGS, mat));
		for (int c = 0; c < 3; c++) {
			float x = 0.093 + 0.022 * float(c);
			float claws = cap(q, vec3(x, 0.03, -0.375 - step_z), vec3(x, 0.006, -0.345 - step_z), 0.009, 0.002);
			if (!(who == 3 && i == 0)) { claws = min(claws, cap(q, vec3(x, 0.03, 0.36 + step_z), vec3(x, 0.006, 0.39 + step_z), 0.009, 0.002)); }
			r = pick(r, vec3(claws, LEGS, 4.0));
		}
	}
	return r;
}

vec3 scene(vec3 p) {
	p.y -= breath * smoothstep(0.35, 0.75, p.y);
	return pick(pick(torso(p), head(p)), legs(p));
}
vec3 normal_at(vec3 p, float e) {
	vec2 k = vec2(1.0, -1.0);
	return normalize(k.xyy * scene(p + k.xyy * e).x + k.yyx * scene(p + k.yyx * e).x + k.yxy * scene(p + k.yxy * e).x + k.xxx * scene(p + k.xxx * e).x);
}

// Fire still lives in the gaps between the ribs, in the throat, in the eyes and in the cracks of the hide.
float glow(vec3 p, vec3 hit) {
	if (hit.z == 2.0) { return who == 3 ? 0.0 : 1.0; }
	if (hit.y == HEAD && hit.z == 3.0 && p.z < 0.8 && p.y > 0.72) { return who == 3 ? 0.25 : smoothstep(0.83, 0.72, p.z); }
	if (hit.y != TORSO || hit.z == 1.0) { return 0.0; }
	float rib = abs(fract((p.z + (p.y - 0.62) * 0.35) * 13.5) - 0.5) * 2.0;
	float flank = smoothstep(0.17, 0.1, length((p.zy - vec2(0.09, 0.6)) * vec2(0.68, 1.0))) * smoothstep(0.04, 0.09, abs(p.x));
	float g = flank * smoothstep(0.62, 0.95, rib) * (0.45 + 0.75 * noise(p.zy * 21.0));
	float vein = smoothstep(0.045, 0.0, abs(fbm(p.zy * 6.0 + 2.0) - 0.5)) * smoothstep(0.26, 0.12, abs(p.z - 0.12));
	return clamp(max(g, vein * 0.4), 0.0, 1.0);
}

vec3 albedo(vec3 p, vec3 hit, vec3 n) {
	if (hit.z == 1.0) { return mix(vec3(0.42, 0.37, 0.29), vec3(0.68, 0.63, 0.52), noise(p.zy * 40.0)); }
	if (hit.z == 2.0) { return vec3(1.0, 0.7, 0.3); }
	if (hit.z == 3.0) { return mix(vec3(0.27, 0.055, 0.045), vec3(0.5, 0.13, 0.095), noise(p.zy * 55.0)); }
	if (hit.z == 4.0) { return vec3(0.09, 0.08, 0.08); }
	float strand = noise(vec2(p.z * 14.0 + p.y * 22.0, p.y * 70.0 - p.z * 34.0));
	vec3 col = mix(vec3(0.115, 0.1, 0.1), vec3(0.27, 0.235, 0.215), strand);
	col = mix(col, vec3(0.44, 0.43, 0.43), smoothstep(0.45, 0.95, n.y) * smoothstep(0.35, 0.65, fbm(p.xz * 8.0)) * 0.75);
	if (hit.y == HEAD) { col *= mix(1.25, 0.8, smoothstep(0.78, 0.9, p.z)); }
	// Blood runs down from the cuts.
	if (who > 0 && hit.y != HEAD) {
		float run = smoothstep(0.62, 0.72, noise(vec2(p.z * 30.0, p.y * 3.0))) * (who == 1 ? 0.5 : 0.9);
		float under = hit.y == TORSO ? smoothstep(0.1, 0.0, abs(p.z + 0.13) - (who == 1 ? 0.05 : 0.13)) * step(p.y, 0.68) : step(p.y, 0.47) * step(0.0, p.x);
		col = mix(col, vec3(0.3, 0.06, 0.05), run * under);
	}
	return col;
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
	vec3 hit = vec3(1.0, 0.0, 0.0);
	bool found = false;
	for (int i = 0; i < 260; i++) {
		hit = scene(ro + fwd * t);
		if (hit.x < px * 0.25) { found = true; break; }
		t += hit.x * 0.75;
		if (t > 4.2) { break; }
	}
	COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	if (found) {
		vec3 p = ro + fwd * t;
		vec3 n = normal_at(p, px);
		if (debug == 2) {
			COLOR.rgb = vec3(dot(n, right), dot(n, up), -dot(n, fwd)) * 0.5 + 0.5;
		} else if (debug == 3) {
			COLOR.rgb = vec3(hit.y / 4.0, glow(p, hit), 1.0);
		} else {
			float occ = 0.0;
			for (int i = 1; i <= 4; i++) {
				float s = 0.02 * float(i);
				occ += max(s - scene(p + n * s).x, 0.0) / s * 0.2;
			}
			float light = clamp(dot(n, normalize(right * -0.6 + up * 0.6 - fwd * 0.6)), 0.0, 1.0);
			light = mix(0.55, 1.15, smoothstep(0.3, 0.62, light)) * (1.0 - occ * 0.75);
			vec3 col = albedo(p, hit, n) * light * 1.15;
			// Engraved strokes in the shade.
			col *= 1.0 - 0.3 * step(0.56, fract((FRAGCOORD.x * 0.6 + FRAGCOORD.y) / 12.0)) * smoothstep(0.85, 0.5, light) * float(hit.z != 1.0);
			col *= mix(0.35, 1.0, smoothstep(0.08, 0.3, -dot(n, fwd)));
			COLOR.rgb = pow(clamp(col, 0.0, 1.0), vec3(1.0 / 1.5));
			COLOR.rgb = mix(COLOR.rgb, mix(vec3(0.55, 0.29, 0.12), vec3(1.0, 0.8, 0.45), glow(p, hit)), smoothstep(0.12, 0.5, glow(p, hit)));
		}
	}
}
