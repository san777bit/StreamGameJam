shader_type spatial;
// Red/white barrier tape. UV.x runs along the tape in meters.
render_mode cull_disabled, specular_disabled;

uniform vec3 red : source_color = vec3(0.75, 0.08, 0.05);
uniform vec3 white : source_color = vec3(0.92, 0.9, 0.85);
uniform float stripe_len = 0.25;

void fragment() {
	float s = step(0.5, fract((UV.x + UV.y * 0.08) / (stripe_len * 2.0)));
	ALBEDO = mix(white, red, s);
	ROUGHNESS = 0.6;
}
