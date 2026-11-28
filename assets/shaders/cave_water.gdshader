shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx, shadows_disabled;

uniform vec3 deep_color : source_color = vec3(0.02, 0.08, 0.11);
uniform float min_alpha = 0.6;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float t = TIME;
	vec2 g = vec2(
		cos(p.x * 1.7 + t * 0.8) * 0.5 + cos((p.x + p.y) * 3.1 - t * 1.3) * 0.3,
		cos(p.y * 1.9 - t * 0.7) * 0.5 + cos((p.x - p.y) * 2.7 + t * 1.1) * 0.3) * 0.07;
	vec3 n = normalize(vec3(g.x, 1.0, g.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = deep_color;
	ROUGHNESS = 0.04;
	SPECULAR = 0.9;
	ALPHA = mix(min_alpha, 0.95, fres);
}
