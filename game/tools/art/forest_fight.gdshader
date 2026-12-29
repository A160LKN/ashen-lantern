shader_type canvas_item;
render_mode unshaded, blend_disabled;
// The forest behind a fight: burnt trunks, roots, ash and a path. Seen from the side, a little from above.

uniform vec2 image_size = vec2(2560.0, 960.0);
uniform float span = 1.09;
uniform float pitch = 0.3;
uniform int debug = 0; // 2 light normals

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
vec2 pick(vec2 a, vec2 b) { return a.x < b.x ? a : b; }
float cap(vec3 p, vec3 a, vec3 b, float ra, float rb) {
	float h = clamp(dot(p - a, b - a) / dot(b - a, b - a), 0.0, 1.0);
	return length(p - mix(a, b, h)) - mix(ra, rb, h);
}

const float GROUND = 1.0;
const float BARK = 2.0;
const float STONE = 3.0;
const float WOOD = 4.0;
const float TWIG = 5.0;

float bark(vec3 q) {
	float a = atan(q.x, q.z);
	float groove = abs(fract(a * 2.4 + noise(vec2(a * 3.0, q.y * 2.6)) * 1.3) - 0.5) * 2.0;
	return 0.035 * smoothstep(0.15, 0.7, groove) + 0.02 * noise(vec2(a * 9.0, q.y * 9.0));
}

vec2 trunk(vec3 p, vec3 at, float r, float seed) {
	vec3 q = p - at;
	q.x -= 0.09 * sin(q.y * 1.1 + seed * 6.0) + q.y * (seed - 0.5) * 0.14;
	float flare = r * (1.0 + 0.9 * exp(-max(q.y, 0.0) * 6.0) * (0.65 + 0.35 * cos(atan(q.x, q.z) * 5.0 + seed * 9.0)));
	float d = length(q.xz) - flare;
	if (d > 0.4) { return vec2(d - 0.2, BARK); }
	vec2 res = vec2((d - bark(q)) * 0.55, BARK);
	float y = 1.0 + seed * 0.7;
	float s = seed > 0.5 ? 1.0 : -1.0;
	res = pick(res, vec2(cap(q, vec3(0.0, y, 0.0), vec3(s * 0.42, y + 0.3, 0.1), r * 0.34, r * 0.13) * 0.8, BARK));
	res = pick(res, vec2(cap(q, vec3(s * 0.42, y + 0.3, 0.1), vec3(s * 0.62, y + 0.75, 0.05), r * 0.14, 0.008) * 0.8, TWIG));
	return pick(res, vec2(cap(q, vec3(s * 0.3, y + 0.2, 0.07), vec3(s * 0.72, y + 0.24, 0.16), r * 0.12, 0.006) * 0.8, TWIG));
}

vec2 scene(vec3 p) {
	float path = smoothstep(0.75, 0.25, abs(p.z - 0.05 + 0.25 * sin(p.x * 0.9)));
	float h = 0.17 * fbm(p.xz * 1.1) * (1.0 - path * 0.75) + 0.035 * noise(p.xz * 11.0) + 0.05 * smoothstep(0.5, 0.75, noise(p.xz * vec2(3.0, 4.5))) * (1.0 - path);
	h += smoothstep(-1.2, -4.0, p.z) * 0.25;
	vec2 r = vec2((p.y - h + 0.06) * 0.6, GROUND);
	// Trunks stand in uneven rows, thinner and closer together further back.
	for (int i = 0; i < 4; i++) {
		float row = float(i);
		float gap = 1.25 - row * 0.12;
		float base = floor(p.x / gap + row * 0.37);
		for (int k = -1; k <= 1; k++) {
			float id = base + float(k);
			float s = hash(vec2(id, row * 7.0 + 2.0));
			if (s < 0.16) { continue; }
			vec3 at = vec3((id + 0.5 - row * 0.37 + (s - 0.5) * 0.6) * gap, 0.0, -1.25 - row * 1.05 - hash(vec2(id, row + 40.0)) * 0.5);
			r = pick(r, trunk(p, at, mix(0.2, 0.1, row / 3.0) * (0.7 + s * 0.6), s));
		}
	}
	// A snapped stump and a fallen trunk near the viewer, stones on the path.
	vec3 q = p - vec3(2.3, 0.0, -0.55);
	float stump = max(length(q.xz) - 0.17 - 0.16 * exp(-max(q.y, 0.0) * 8.0) * (0.7 + 0.3 * cos(atan(q.x, q.z) * 6.0)) - bark(q), q.y - 0.42 - 0.22 * noise(q.xz * 13.0));
	r = pick(r, vec2(stump * 0.5, q.y > 0.4 ? WOOD : BARK));
	vec3 c = p - vec3(-2.35, 0.13, -0.7);
	c.z -= c.x * 0.22;
	r = pick(r, vec2(max(length(c.yz) - 0.15 - bark(c.yxz) * 0.8, abs(c.x) - 0.85 - 0.1 * noise(c.yz * 20.0)) * 0.55, abs(c.x) > 0.84 ? WOOD : BARK));
	r = pick(r, vec2(cap(c, vec3(0.35, 0.1, 0.0), vec3(0.6, 0.55, 0.06), 0.035, 0.01), TWIG));
	vec2 cell = floor(p.xz * 2.2);
	vec2 mid = (cell + 0.5 + (vec2(hash(cell), hash(cell + 9.0)) - 0.5) * 0.4) / 2.2;
	float size = 0.03 + 0.07 * hash(cell + 21.0);
	if (hash(cell + 3.0) > 0.72 && p.z > -1.6) { r = pick(r, vec2((length((p - vec3(mid.x, h - 0.05, mid.y)) * vec3(1.0, 1.35, 1.1)) - size - 0.012 * noise(p.xy * 30.0)) * 0.6, STONE)); }
	// Dead stalks.
	vec2 tuft = floor(p.xz * vec2(7.0, 5.0));
	if (hash(tuft + 5.0) > 0.84 && p.z < 0.75) {
		vec2 g = (tuft + 0.5) / vec2(7.0, 5.0);
		float bend = (hash(tuft) - 0.5) * 0.5;
		r = pick(r, vec2(cap(p, vec3(g.x, h - 0.1, g.y), vec3(g.x + bend * 0.4, h + 0.08 + 0.12 * hash(tuft + 1.0), g.y), 0.008, 0.002) * 0.7, TWIG));
	}
	return r;
}
vec3 normal_at(vec3 p, float e) {
	vec2 k = vec2(1.0, -1.0);
	return normalize(k.xyy * scene(p + k.xyy * e).x + k.yyx * scene(p + k.yyx * e).x + k.yxy * scene(p + k.yxy * e).x + k.xxx * scene(p + k.xxx * e).x);
}
vec3 albedo(vec3 p, float m, vec3 n) {
	float grime = fbm(p.xz * 2.1 + p.y);
	if (m == GROUND) {
		vec3 ash = vec3(0.33, 0.33, 0.35), soil = vec3(0.2, 0.165, 0.14);
		vec3 col = mix(soil, ash, smoothstep(0.36, 0.62, fbm(p.xz * 1.7 + 3.0)));
		return col * (0.7 + 0.5 * noise(p.xz * 24.0));
	}
	if (m == BARK) {
		vec3 col = mix(vec3(0.15, 0.125, 0.115), vec3(0.32, 0.27, 0.235), noise(vec2((p.x + p.z) * 22.0, p.y * 4.0)));
		return mix(col, vec3(0.4, 0.4, 0.42), smoothstep(0.5, 0.9, n.y) * 0.7) * (0.75 + grime * 0.4);
	}
	if (m == STONE) { return vec3(0.31, 0.31, 0.34) * (0.7 + 0.5 * grime); }
	if (m == WOOD) { return mix(vec3(0.38, 0.29, 0.2), vec3(0.55, 0.44, 0.31), noise(p.xz * 40.0)); }
	return vec3(0.27, 0.24, 0.21);
}

void fragment() {
	vec2 uv = (FRAGCOORD.xy / image_size) * 2.0 - 1.0;
	uv.x *= image_size.x / image_size.y;
	uv.y = -uv.y;
	vec3 fwd = -vec3(0.0, sin(pitch), cos(pitch));
	vec3 up = vec3(0.0, cos(pitch), -sin(pitch));
	vec3 ro = vec3(0.0, 0.9, 0.0) + vec3(uv.x * span, 0.0, 0.0) + up * uv.y * span - fwd * 3.0;
	float px = span * 2.0 / image_size.y;
	float t = 0.0;
	vec2 hit = vec2(1.0, 0.0);
	bool found = false;
	for (int i = 0; i < 260; i++) {
		hit = scene(ro + fwd * t);
		if (hit.x < px * 0.35) { found = true; break; }
		t += hit.x * 0.8;
		if (t > 9.5) { break; }
	}
	COLOR = vec4(debug == 2 ? vec3(0.5, 0.5, 1.0) : vec3(0.052, 0.058, 0.082), 1.0);
	if (found) {
		vec3 p = ro + fwd * t;
		vec3 n = normal_at(p, px * 1.5);
		float far = clamp((-p.z - 0.9) / 4.6, 0.0, 1.0);
		if (debug == 2) {
			// Far things turn away from the lantern: it cannot reach them.
			COLOR.rgb = normalize(vec3(n.x, dot(n, up), max(-dot(n, fwd), 0.0) * mix(1.0, 0.3, far) + 0.05)) * 0.5 + 0.5;
		} else {
			float occ = 0.0;
			for (int i = 1; i <= 4; i++) {
				float s = 0.045 * float(i);
				occ += max(s - scene(p + n * s).x / 0.7, 0.0) / s * 0.22;
			}
			float light = clamp(dot(n, normalize(vec3(-0.4, 0.75, 0.5))) * 0.65 + 0.35, 0.0, 1.0);
			light = mix(light, smoothstep(0.35, 0.62, light), 0.45) * clamp(1.0 - occ, 0.12, 1.0);
			vec3 col = albedo(p, hit.y, n) * (0.42 + light * 0.85);
			col *= 1.0 - 0.3 * step(0.56, fract((FRAGCOORD.x * 0.6 + FRAGCOORD.y) / 12.0)) * smoothstep(0.5, 0.25, light);
			col *= mix(0.35, 1.0, smoothstep(0.05, 0.3, -dot(n, fwd)));
			col = mix(col, vec3(0.028, 0.033, 0.052), smoothstep(0.0, 1.0, far) * 0.9);
			COLOR.rgb = pow(clamp(col, 0.0, 1.0), vec3(1.0 / 1.35));
		}
	}
}
