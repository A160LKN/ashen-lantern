// A silhouette cut out of soot: the lamp catches the outline, the hair and one spark in the eye.
uniform vec3 lamp_dir = vec3(0.75, 0.15, -0.1); // seen by the viewer: right, up, towards the viewer
uniform float power = 1.0;
uniform float spread = 0.0; // how far the light creeps from the outline over the form
uniform vec3 flame = vec3(1.0, 0.7, 0.36);

// kind: 0 cloth, 1 skin, 2 hair, 3 metal. line: the engraved stroke coordinate, one stroke per unit.
vec3 silhouette(vec3 view_n, float line, float kind, float open_air) {
	vec3 l = normalize(lamp_dir);
	float turned_away = 1.0 - clamp(view_n.z, 0.0, 1.0);
	float reach = mix(0.62, 0.15, clamp(spread + (kind == 2.0 ? 0.35 : 0.0), 0.0, 1.0));
	float lit = clamp(dot(view_n, l) + 0.12, 0.0, 1.0) * smoothstep(reach, 1.0, turned_away + 0.12);
	lit = clamp(lit * power * (kind == 1.0 ? 1.15 : (kind == 2.0 ? 1.9 : 1.0)) * mix(0.35, 1.0, open_air), 0.0, 1.0);
	float s = abs(fract(line) - 0.5) * 2.0;
	float cut = smoothstep(1.0 - lit - 0.25, 1.0 - lit + 0.25, s) * smoothstep(0.02, 0.2, lit);
	vec3 tint = kind == 2.0 ? mix(flame, vec3(1.0, 0.93, 0.82), 0.6) : flame;
	vec3 col = vec3(0.0085, 0.0095, 0.014) + tint * cut * (0.25 + lit * 0.75) * (kind == 3.0 ? 1.15 : 1.0);
	// The far side keeps a thin cold line, so the shape never dissolves in the dark.
	float cold = smoothstep(0.55, 0.95, turned_away) * clamp(0.25 - dot(view_n.xy, l.xy), 0.0, 1.0);
	col += vec3(0.085, 0.11, 0.17) * cold * mix(0.5, 1.0, s) * (kind == 2.0 ? 2.2 : 1.2);
	return col;
}

vec3 eye_spark(vec3 view_n, vec3 iris) {
	vec3 to_lamp = normalize(vec3(sign(lamp_dir.x) * 0.45, 0.35, 0.82));
	float spark = smoothstep(0.955, 0.985, dot(view_n, to_lamp));
	return vec3(0.012) + iris * 0.1 * smoothstep(0.8, 0.95, view_n.z) * power + vec3(1.0, 0.85, 0.6) * spark * min(power, 1.0);
}

vec4 framed(vec3 col, vec2 uv, float aspect) {
	float fade = smoothstep(1.0, 0.86, abs(uv.x) / aspect) * smoothstep(-1.0, -0.86, uv.y);
	return vec4(pow(clamp(col, 0.0, 1.0), vec3(1.0 / 1.9)), fade);
}
