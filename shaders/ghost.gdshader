shader_type spatial;
// Ghost shark: its own texture, lit by the scene (no rim glow: the user found the glow made it
// look worse), only the white eyes glow. Vertex animation in mesh space (ghost_shark.glb:
// one mesh, head at +Z, length along Z, about -0.48..0.48):
//  - tail wave: a travelling sine from head to tail, amplitude grows toward the tail;
//  - bend: the whole body curves into a turn;
//  - jaw: the lower jaw (below the mouth line) rotates down around a hinge behind the mouth.
render_mode blend_mix, depth_draw_always, cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float alpha = 0.97;
uniform float eye_glow = 2.5;
// Eyes = near-white texels (teeth are cream and stay unlit).
uniform float eye_threshold = 0.9;

uniform float z_head = 0.48;
uniform float z_tail = -0.48;
uniform float wave_phase = 0.0;   // accumulated by shark.gd (tail beats)
uniform float wave_amp = 0.05;    // sideways tail offset, mesh units
uniform float wave_len = 0.8;     // waves along the body
uniform float bend = 0.0;         // + bends the tail toward mesh +X
uniform float jaw_open = 0.0;     // radians
uniform float mouth_y = -0.03;
uniform vec2 jaw_hinge = vec2(-0.03, 0.24); // (y, z)

void vertex() {
	vec3 v = VERTEX;
	// Jaw first (in rest pose): lower jaw only, faded in behind the hinge so the throat stretches.
	float lower = 1.0 - smoothstep(mouth_y - 0.03, mouth_y + 0.02, v.y);
	float jw = lower * smoothstep(jaw_hinge.y - 0.04, jaw_hinge.y + 0.04, v.z);
	float a = jaw_open * jw;
	vec2 p = vec2(v.y, v.z) - jaw_hinge;
	float ca = cos(a);
	float sa = sin(a);
	v.y = jaw_hinge.x + p.x * ca - p.y * sa;
	v.z = jaw_hinge.y + p.x * sa + p.y * ca;
	// Body: 0 at the head, 1 at the tail tip. The head barely moves, the tail sweeps.
	float t = clamp((z_head - VERTEX.z) / (z_head - z_tail), 0.0, 1.0);
	float env = 0.08 + 0.92 * t * t;
	v.x += sin(wave_phase - t * 6.2831853 * wave_len) * wave_amp * env;
	v.x += bend * t * t;
	VERTEX = v;
}

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	ALBEDO = c;
	ROUGHNESS = 0.75;
	float eye = smoothstep(eye_threshold, 0.98, min(c.r, min(c.g, c.b)));
	EMISSION = vec3(1.0) * eye * eye_glow;
	ALPHA = alpha;
}
