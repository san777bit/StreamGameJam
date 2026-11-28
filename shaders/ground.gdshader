shader_type spatial;
// Procedural night-camp ground: dirt / sand / dark patches, rocky on slopes. No textures.

uniform vec3 dirt : source_color = vec3(0.16, 0.12, 0.085);
uniform vec3 sand : source_color = vec3(0.36, 0.3, 0.2);
uniform vec3 dark : source_color = vec3(0.06, 0.05, 0.04);
uniform vec3 rock : source_color = vec3(0.24, 0.23, 0.22);

varying vec3 wpos;
varying vec3 wnormal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float large = fbm(wpos.xz * 0.12);
	float mid = fbm(wpos.xz * 0.7);
	float fine = vnoise(wpos.xz * 7.0);
	vec3 c = mix(dirt, sand, smoothstep(0.38, 0.62, large));
	float patch = smoothstep(0.55, 0.72, fbm(wpos.xz * 0.3 + 17.0));
	c = mix(c, dark, patch * 0.75);
	c *= 0.75 + 0.5 * mid;
	float slope = 1.0 - clamp(wnormal.y, 0.0, 1.0);
	c = mix(c, rock * (0.7 + 0.6 * mid), smoothstep(0.22, 0.5, slope));
	c *= 0.88 + 0.24 * fine;
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
