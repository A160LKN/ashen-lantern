shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Interface materials from docs/ART_DIRECTION.md section 7: sooted paper, thread, bone, dull metal.

uniform vec2 image_size = vec2(768.0, 512.0);
uniform vec2 extent = vec2(384.0, 256.0);
uniform int who = 0; // 0 sheet, 1 thread, 2 bone tag, 3 needle, 4 key cap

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
float fbm(vec2 p) { return noise(p) * 0.5 + noise(p * 2.1 + 3.1) * 0.28 + noise(p * 4.4 + 7.7) * 0.15 + noise(p * 9.1) * 0.07; }
float slab(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
vec3 to_srgb(vec3 c) { return clamp(c, 0.0, 1.0); }

void fragment() {
	vec2 p = FRAGCOORD.xy / image_size * extent;
	vec2 c = p - extent * 0.5;
	vec4 o = vec4(0.0);
	if (who == 0) {
		float d = slab(c, extent * 0.5 - 7.0, 3.0) + (fbm(p * 0.09) - 0.5) * 9.0 + (noise(p * 0.7) - 0.5) * 1.6;
		float fibre = noise(vec2(p.x * 0.05 + p.y * 0.4, p.y * 0.9)) * 0.5 + noise(p * 0.8) * 0.5;
		vec3 col = mix(vec3(0.064, 0.066, 0.08), vec3(0.092, 0.09, 0.096), fbm(p * 0.03) * 0.7 + fibre * 0.3);
		// The torn rim is where the paper is still pale.
		float rim = smoothstep(-5.5, -0.8, d);
		col = mix(col, vec3(0.4, 0.37, 0.32) * (0.6 + fibre * 0.6), rim * 0.8);
		col = mix(col, vec3(0.03), smoothstep(-13.0, -5.0, d) * (1.0 - smoothstep(-5.0, -3.0, d)) * 0.6);
		float scratch = step(0.982, noise(vec2(p.x * 0.02 + p.y * 1.7, p.y * 0.3 + 9.0)));
		col += scratch * 0.03;
		o = vec4(col, smoothstep(0.6, -0.6, d) * 0.97);
	} else if (who == 1) {
		// Running stitch, repeats every 32 pixels.
		float x = mod(p.x, 32.0) - 16.0;
		vec2 q = vec2(x, c.y + x * 0.05);
		float d = slab(q, vec2(10.0, 1.3), 1.3);
		float twist = 0.75 + 0.25 * sin((q.x + q.y * 2.0) * 2.4);
		float hole = length(vec2(abs(x) - 11.5, c.y)) - 1.7;
		o = vec4(vec3(0.73, 0.69, 0.6) * twist, smoothstep(0.5, -0.5, d));
		if (hole < 0.5) { o = vec4(vec3(0.02), smoothstep(0.5, -0.5, hole)); }
	} else if (who == 2) {
		float d = slab(c, extent * 0.5 - 4.0, 9.0) + (fbm(p * 0.12) - 0.5) * 3.5;
		float grain = noise(vec2(p.x * 0.06, p.y * 1.1)) * 0.6 + noise(p * 0.5) * 0.4;
		vec3 col = mix(vec3(0.6, 0.56, 0.48), vec3(0.77, 0.73, 0.65), grain);
		col *= 1.0 - 0.45 * smoothstep(-5.0, 0.0, d);
		col += 0.09 * smoothstep(4.0, -4.0, c.y + extent.y * 0.3);
		float crack = abs(p.y - extent.y * 0.62 - (noise(vec2(p.x * 0.09, 2.0)) - 0.5) * 12.0);
		col *= 1.0 - 0.45 * smoothstep(1.1, 0.0, crack) * step(extent.x * 0.72, p.x);
		float hole = length(c - vec2(-extent.x * 0.5 + 16.0, 0.0)) - 4.0;
		col = mix(vec3(0.2, 0.17, 0.14), col, smoothstep(0.0, 2.0, hole));
		o = vec4(col, smoothstep(0.6, -0.6, max(d, -hole)));
	} else if (who == 3) {
		float along = (c.x + extent.x * 0.5) / extent.x;
		float width = mix(2.6, 0.5, smoothstep(0.25, 1.0, along));
		float d = max(abs(c.y) - width, abs(c.x) - extent.x * 0.5 + 2.0);
		float eye = slab(c - vec2(-extent.x * 0.5 + 9.0, 0.0), vec2(3.6, 0.9), 0.9);
		vec3 col = mix(vec3(0.3, 0.31, 0.34), vec3(0.68, 0.68, 0.7), smoothstep(1.5, -1.5, c.y));
		o = vec4(col, smoothstep(0.5, -0.5, max(d, -eye)));
	} else {
		float d = slab(c, extent * 0.5 - 2.0, 6.0) + (noise(p * 0.3) - 0.5) * 1.2;
		float bevel = smoothstep(-5.0, -1.0, d);
		float up = clamp(-c.y / extent.y * 2.0, -1.0, 1.0);
		vec3 col = vec3(0.2, 0.205, 0.23) * (0.8 + 0.35 * noise(p * 0.35) + 0.12 * noise(vec2(p.x * 0.08, p.y * 2.0)));
		col += bevel * up * 0.16;
		o = vec4(col, smoothstep(0.6, -0.6, d));
	}
	COLOR = vec4(to_srgb(o.rgb), o.a);
}
