shader_type spatial;
// Stylized grass card: crossed quads, blades cut out of UV by alpha scissor, no textures.
// UV.x across the card, UV.y = 0 at the root, 1 at the top.
// INSTANCE_CUSTOM.r = kind / 4 (0 lush, 1 tall thin, 2 dry short, 3 broad curved, 4 dense low tuft),
// INSTANCE_CUSTOM.g = random 0..1.
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform vec3 root_color : source_color = vec3(0.06, 0.09, 0.045);
uniform vec3 lush_tip : source_color = vec3(0.36, 0.5, 0.18);
uniform vec3 wild_tip : source_color = vec3(0.46, 0.5, 0.24);
uniform vec3 dry_tip : source_color = vec3(0.58, 0.5, 0.27);
uniform vec3 broad_tip : source_color = vec3(0.26, 0.44, 0.17);
uniform float wind_strength = 0.08;

varying vec3 wpos;
varying float kind;
varying float rnd;

float hash(float n) {
	return fract(sin(n) * 43758.5453);
}

void vertex() {
	kind = floor(INSTANCE_CUSTOM.r * 4.0 + 0.5);
	rnd = INSTANCE_CUSTOM.g;
	if (kind == 1.0) {
		VERTEX.y *= 1.7;
	} else if (kind == 2.0) {
		VERTEX.y *= 0.75;
	} else if (kind == 3.0) {
		VERTEX.y *= 1.15;
	} else if (kind == 4.0) {
		VERTEX.y *= 0.55;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = UV.y * UV.y;
	float w = sin(TIME * 1.7 + wpos.x * 0.35 + wpos.z * 0.27) + 0.4 * sin(TIME * 3.1 + wpos.x * 1.3);
	float ws = wind_strength * (kind == 1.0 ? 1.8 : (kind == 4.0 ? 0.4 : 1.0));
	VERTEX.x += w * ws * h;
	VERTEX.z += w * ws * 0.6 * h;
	NORMAL = vec3(0.0, 1.0, 0.0);  // flat-lit like the ground, no dark backfaces
}

void fragment() {
	// per-kind blade count, base width, bend and tip shape
	float blades = 7.0;
	float bw = 0.46;
	float bend = 0.3;
	float round_tip = 0.0;
	vec3 tip = lush_tip;
	if (kind == 1.0) { blades = 3.0; bw = 0.28; bend = 0.25; tip = wild_tip; }
	else if (kind == 2.0) { blades = 5.0; bw = 0.42; bend = 0.5; tip = dry_tip; }
	else if (kind == 3.0) { blades = 3.0; bw = 0.62; bend = 1.1; round_tip = 1.0; tip = broad_tip; }
	else if (kind == 4.0) { blades = 10.0; bw = 0.5; bend = 0.15; }
	float x = UV.x * blades;
	float id = floor(x);
	float f = fract(x) - 0.5;
	float tall = 0.5 + 0.5 * hash(id * 13.7 + rnd * 91.0);
	float side = hash(id * 7.1 + rnd * 13.0) - 0.5;
	float t = clamp(UV.y / tall, 0.0, 1.0);
	float lean = side * bend * t * t;  // curved blades bend more toward the tip
	float prof = round_tip > 0.5 ? sqrt(max(1.0 - t * t, 0.0)) * (1.0 - 0.3 * t) : (1.0 - t);
	float width = bw * prof;
	float a = step(abs(f - lean), width) * step(UV.y, tall);
	tip *= 0.85 + 0.3 * rnd;
	vec3 col = mix(root_color, tip, smoothstep(0.0, 0.9, t));
	// a darker midrib on broad leaves
	if (kind == 3.0) {
		col *= 0.85 + 0.15 * smoothstep(0.0, 0.08, abs(f - lean));
	}
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
