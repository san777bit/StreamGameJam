shader_type spatial;
render_mode specular_schlick_ggx;
// Procedural limestone: triplanar noise, strata, wet dark floor, baked vertex AO (COLOR.r).

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 wall_color : source_color = vec3(0.62, 0.56, 0.46);
uniform vec3 floor_color : source_color = vec3(0.30, 0.25, 0.19);
uniform vec3 tint = vec3(1.0);
uniform float ao_strength = 0.9;
uniform float bump_strength = 0.55;

varying vec3 wpos;
varying vec3 wnrm;
varying float vao;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vao = COLOR.r;
}

vec3 tri(vec3 p, vec3 w, float s) {
	return texture(noise_tex, p.zy * s).rgb * w.x
		+ texture(noise_tex, p.xz * s).rgb * w.y
		+ texture(noise_tex, p.xy * s).rgb * w.z;
}

void fragment() {
	vec3 w = pow(abs(wnrm), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 n1 = tri(wpos, w, 0.11);
	vec3 n2 = tri(wpos, w, 0.5);
	vec3 n3 = tri(wpos, w, 2.3);

	float floorness = smoothstep(0.5, 0.85, wnrm.y);
	float ceilness = smoothstep(-0.3, -0.8, wnrm.y);
	float strata = sin((wpos.y + (n1.g - 0.5) * 3.0) * 3.6);
	float band = smoothstep(0.5, 1.0, strata) * 0.13;
	float wet = smoothstep(0.42, 0.62, n1.r) * floorness;

	vec3 col = mix(wall_color, floor_color, floorness);
	col *= 0.62 + 0.75 * n1.g;
	col += (n2.r - 0.5) * 0.16 + (n3.b - 0.5) * 0.08;
	col -= band * (1.0 - floorness);
	col *= mix(1.0, 0.62, ceilness);
	col *= mix(1.0, 0.55, wet);
	// Vertical drip stains on walls.
	float streak = texture(noise_tex, vec2(wpos.x + wpos.z, wpos.y * 0.12) * 0.9).b;
	col *= mix(1.0, 0.8 + 0.4 * streak, 1.0 - floorness);

	float h = n1.r * 0.5 + n2.g * 0.35 + n3.r * 0.15;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhx = dFdx(h);
	float dhy = dFdy(h);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhx * r1 + dhy * r2);
	NORMAL = normalize(abs(det) * NORMAL - bump_strength * grad);

	ALBEDO = col * tint * mix(1.0, vao, ao_strength);
	ROUGHNESS = mix(0.92, 0.5, wet);
	SPECULAR = mix(0.2, 0.4, wet);
}
