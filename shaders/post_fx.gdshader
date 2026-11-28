shader_type canvas_item;
// Full-screen look presets over the 3D view (drawn under the HUD).
// mode: 1 PSX (low res, 15-bit colour, Bayer dither)
//       2 PSX + CRT (PSX, scanlines, RGB mask, vignette)
//       3 VHS camcorder (colour bleed, tape noise, wobble, soft)
//       4 16 mm film (warm grade, grain, flicker, gate weave, dust)
//       5 Pixel horror (160 px tall, 4-tone palette, dithered luma)

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D screen_tex_lin : hint_screen_texture, filter_linear;
uniform int mode = 1;
uniform float psx_height = 240.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float bayer4(vec2 px) {
	ivec2 p = ivec2(mod(px, 4.0));
	int i = p.x + p.y * 4;
	// 4x4 Bayer matrix, row-major.
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[i] / 16.0 - 0.5;
}

vec3 quantize(vec3 c, float levels, vec2 px, float dither) {
	c += bayer4(px) * dither / levels;
	return floor(c * levels + 0.5) / levels;
}

vec2 low_res(vec2 uv, float h, vec2 pixel) {
	float aspect = pixel.y / pixel.x;
	vec2 res = vec2(floor(h * aspect), h);
	return (floor(uv * res) + 0.5) / res;
}

vec3 vignette(vec3 c, vec2 uv, float k) {
	vec2 d = uv - 0.5;
	return c * clamp(1.0 - dot(d, d) * k, 0.0, 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 c;
	if (mode == 1 || mode == 2) {
		vec2 luv = low_res(uv, psx_height, px);
		c = texture(screen_tex, luv).rgb;
		vec2 lpx = floor(uv * vec2(floor(psx_height * px.y / px.x), psx_height));
		c = quantize(c, 31.0, lpx, 1.0);
		if (mode == 2) {
			float line = 0.82 + 0.18 * sin(uv.y / px.y * 3.14159);
			int sub = int(mod(FRAGCOORD.x, 3.0));
			vec3 mask = sub == 0 ? vec3(1.0, 0.85, 0.85) : (sub == 1 ? vec3(0.85, 1.0, 0.85) : vec3(0.85, 0.85, 1.0));
			c *= line * mask * 1.18;
			c = vignette(c, uv, 1.1);
		}
	} else if (mode == 3) {
		float t = TIME;
		float row = floor(uv.y / px.y / 2.0);
		float wob = (hash12(vec2(row, floor(t * 30.0))) - 0.5) * px.x * 2.0;
		wob += sin(uv.y * 12.0 + t * 3.0) * px.x * 0.8;
		// Tracking band rolling up the screen.
		float band = smoothstep(0.03, 0.0, abs(fract(uv.y + t * 0.07) - 0.5));
		wob += band * px.x * 10.0 * (hash12(vec2(row, t)) - 0.5);
		vec2 u = uv + vec2(wob, 0.0);
		float off = px.x * 3.0;
		float r = texture(screen_tex_lin, u + vec2(off, 0.0)).r;
		float g = texture(screen_tex_lin, u).g;
		float b = texture(screen_tex_lin, u - vec2(off, 0.0)).b;
		c = vec3(r, g, b);
		// Soft chroma: blur the colour a bit, keep luma.
		vec3 blur = (texture(screen_tex_lin, u + vec2(px.x * 4.0, 0.0)).rgb + texture(screen_tex_lin, u - vec2(px.x * 4.0, 0.0)).rgb) * 0.5;
		float y = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(c, y + (blur - dot(blur, vec3(0.299, 0.587, 0.114))), 0.6);
		c = mix(vec3(y), c, 0.8);
		float n = hash12(uv / px + t * 60.0);
		c += (n - 0.5) * 0.06 + band * n * 0.25;
		c *= 0.92 + 0.08 * sin(uv.y / px.y * 1.57);
		c = vignette(c, uv, 0.9);
	} else if (mode == 4) {
		float t = TIME;
		float fr = floor(t * 24.0);
		vec2 weave = (vec2(hash12(vec2(fr, 1.0)), hash12(vec2(fr, 2.0))) - 0.5) * px * 2.0;
		c = texture(screen_tex_lin, uv + weave).rgb;
		float y = dot(c, vec3(0.299, 0.587, 0.114));
		vec3 warm = vec3(y) * vec3(1.08, 0.97, 0.8);
		c = mix(c, warm, 0.55);
		c = (c - 0.5) * 1.12 + 0.5;
		c *= 0.94 + 0.06 * hash12(vec2(fr, 3.0));  // flicker
		float g = hash12(floor(uv / px / 1.5) + fr * 7.13) - 0.5;
		c += g * 0.09;
		// Dust specks and a vertical scratch now and then.
		float dust = step(0.9993, hash12(floor(uv / px / 3.0) + fr));
		c = mix(c, vec3(0.05), dust * 0.8);
		float sx = hash12(vec2(fr, 9.0));
		float scratch = step(0.75, hash12(vec2(fr, 11.0))) * smoothstep(px.x * 1.2, 0.0, abs(uv.x - sx));
		c += scratch * 0.18;
		c = vignette(c, uv, 1.6);
	} else if (mode == 5) {
		// 4-tone "old handheld" palette: ink blue, moss, fog, bone. Dither on luma only.
		vec2 luv = low_res(uv, 160.0, px);
		c = texture(screen_tex, luv).rgb;
		vec2 lpx = floor(uv * vec2(floor(160.0 * px.y / px.x), 160.0));
		float y = dot(c, vec3(0.299, 0.587, 0.114));
		y = pow(clamp(y * 1.35, 0.0, 1.0), 0.8) + bayer4(lpx) * 0.28;
		float lv = clamp(floor(y * 4.0), 0.0, 3.0);
		vec3 p0 = vec3(0.03, 0.035, 0.06);
		vec3 p1 = vec3(0.13, 0.2, 0.2);
		vec3 p2 = vec3(0.42, 0.47, 0.4);
		vec3 p3 = vec3(0.88, 0.84, 0.7);
		c = lv < 0.5 ? p0 : (lv < 1.5 ? p1 : (lv < 2.5 ? p2 : p3));
	} else {
		c = texture(screen_tex, uv).rgb;
	}
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
