shader_type canvas_item;
// Sanity overlay (scripts/sanity.gd): vignette that closes in, desaturation, a heartbeat pulse
// on the vignette, slight colour fringe near zero, and a fade to black for the breakdown.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float vignette = 0.0;   // 0 none .. 1 tunnel vision
uniform float desat = 0.0;      // 0 .. 1
uniform float pulse = 0.0;      // 0 .. 1, heartbeat
uniform float fringe = 0.0;     // 0 .. 1
uniform float black = 0.0;      // 0 .. 1

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	vec2 off = c * fringe * 0.012;
	vec3 col;
	col.r = texture(screen_tex, uv + off).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - off).b;
	float g = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(g), desat);
	float r = length(c * vec2(1.25, 1.0));
	float inner = mix(0.9, 0.18, vignette) - pulse * 0.05;
	float v = smoothstep(inner, inner + 0.45, r);
	col *= 1.0 - v * clamp(0.35 + vignette * 0.65, 0.0, 1.0);
	col *= 1.0 - black;
	COLOR = vec4(col, 1.0);
}
