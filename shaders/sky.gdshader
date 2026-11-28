shader_type sky;
// Camp sky: day (sun, cumulus, haze) <-> night (moon, stars, milky way, dark clouds).
// day = 1 at noon, 0 at night. dread 0..1 grows with every missing friend: the horizon
// smoulders red and the moon turns the colour of rust.
// The first DirectionalLight3D is the sun by day and the moon by night (LIGHT0_DIRECTION).

uniform float day : hint_range(0.0, 1.0) = 1.0;
uniform float dread : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_cover : hint_range(0.0, 1.0) = 0.45;
uniform float star_density : hint_range(0.0, 1.0) = 0.55;

const vec3 DAY_ZENITH = vec3(0.20, 0.40, 0.78);
const vec3 DAY_HORIZON = vec3(0.72, 0.80, 0.88);
const vec3 NIGHT_ZENITH = vec3(0.003, 0.006, 0.022);
const vec3 NIGHT_HORIZON = vec3(0.028, 0.045, 0.09);
const vec3 DREAD_HORIZON = vec3(0.22, 0.035, 0.02);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return v;
}

// One star per grid cell on a direction-scaled grid; sharp core, slow twinkle.
float stars(vec3 dir, float scale, float threshold) {
	vec3 p = dir * scale;
	vec3 cell = floor(p);
	float h = hash13(cell);
	if (h < threshold) {
		return 0.0;
	}
	vec3 center = cell + 0.5 + (vec3(hash13(cell + 7.0), hash13(cell + 13.0), hash13(cell + 29.0)) - 0.5) * 0.6;
	// Distance across the view ray only: the sphere cuts the cell at any depth.
	vec3 q = p - center;
	float d = length(q - dir * dot(q, dir));
	float core = smoothstep(0.32, 0.0, d);
	float tw = 0.65 + 0.35 * sin(TIME * (1.5 + h * 4.0) + h * 60.0);
	return core * core * tw * (0.4 + 0.6 * (h - threshold) / (1.0 - threshold));
}

void sky() {
	vec3 dir = EYEDIR;
	float up = clamp(dir.y, -1.0, 1.0);
	float above = max(up, 0.0);

	// --- base gradient
	float hz = pow(1.0 - above, 4.0);
	vec3 day_col = mix(DAY_ZENITH, DAY_HORIZON, hz);
	vec3 night_horizon = mix(NIGHT_HORIZON, DREAD_HORIZON, dread * 0.8);
	vec3 night_col = mix(NIGHT_ZENITH, night_horizon, pow(1.0 - above, 6.0));
	vec3 col = mix(night_col, day_col, day);

	vec3 L = LIGHT0_ENABLED ? normalize(LIGHT0_DIRECTION) : normalize(vec3(-0.3, 0.4, -0.8));
	float cosL = dot(dir, L);

	// --- clouds: fbm on a flat ceiling, drifting slowly
	vec2 cuv = dir.xz / (above + 0.12);
	float cn = fbm(cuv * 0.9 + vec2(TIME * 0.006, TIME * 0.002));
	float cover = mix(0.62, 0.38, cloud_cover);
	float cloud = smoothstep(cover, cover + 0.22, cn) * smoothstep(0.0, 0.12, above);
	float cloud_shade = fbm(cuv * 1.7 - vec2(TIME * 0.004, 0.0));

	if (day > 0.001) {
		// Sun: small hot disc, wide warm glow.
		float sun = smoothstep(0.9993, 0.9996, cosL);
		vec3 sun_glow = vec3(1.0, 0.85, 0.6) * (pow(max(cosL, 0.0), 12.0) * 0.35 + pow(max(cosL, 0.0), 300.0) * 0.8);
		col += (sun_glow + vec3(1.0, 0.95, 0.85) * sun * 6.0) * day;
	}

	// --- night: stars, milky way, moon
	float night = 1.0 - day;
	if (night > 0.001) {
		float horizon_fade = smoothstep(0.02, 0.25, above);
		float s = stars(dir, 140.0, 1.0 - 0.004 * star_density * 2.0);
		s += stars(dir, 320.0, 1.0 - 0.003 * star_density * 2.0) * 0.6;
		vec3 star_col = mix(vec3(0.75, 0.85, 1.0), vec3(1.0, 0.9, 0.75), hash13(floor(dir * 140.0)));
		// Milky way: a faint noisy band across the sky.
		vec3 band_n = normalize(vec3(0.35, 0.25, 0.9));
		float band = exp(-pow(dot(dir, band_n) * 3.2, 2.0));
		float mw = band * fbm(dir.xy * 6.0 + dir.z * 3.0) * 0.06;
		float mw_stars = stars(dir, 520.0, 1.0 - 0.02 * band) * band;
		col += (star_col * (s * 2.4 + mw_stars * 0.9) + vec3(0.55, 0.6, 0.8) * mw) * horizon_fade * night * (1.0 - cloud * 0.95);

		// Moon: big pale disc with dark maria, soft halo.
		float moon_r = 0.9985;
		vec3 moon_tint = mix(vec3(0.95, 0.97, 1.0), vec3(1.0, 0.55, 0.42), dread);
		if (cosL > moon_r - 0.0006) {
			vec3 t = normalize(cross(L, vec3(0.0, 1.0, 0.0)));
			vec3 b = cross(t, L);
			vec2 mp = vec2(dot(dir, t), dot(dir, b)) / sqrt(1.0 - moon_r * moon_r);
			float maria = fbm(mp * 2.2 + 3.0);
			float craters = smoothstep(0.55, 0.75, fbm(mp * 7.0));
			float shade = 0.75 + 0.25 * sqrt(max(1.0 - dot(mp, mp), 0.0));
			float lum = (0.95 - smoothstep(0.45, 0.7, maria) * 0.35 - craters * 0.12) * shade;
			float edge = smoothstep(moon_r - 0.0006, moon_r + 0.0002, cosL);
			col = mix(col, moon_tint * lum * 1.6, edge * night);
		}
		float halo = pow(max(cosL, 0.0), 900.0) * 0.5 + pow(max(cosL, 0.0), 40.0) * 0.12 + pow(max(cosL, 0.0), 6.0) * 0.03;
		col += moon_tint * vec3(0.55, 0.65, 0.9) * halo * night;
	}

	// --- cloud colour on top: white-grey by day, moonlit grey-blue edges by night
	vec3 day_cloud = mix(vec3(0.62, 0.66, 0.72), vec3(1.0, 0.99, 0.96), smoothstep(0.3, 0.7, cloud_shade));
	day_cloud += vec3(1.0, 0.9, 0.7) * pow(max(cosL, 0.0), 6.0) * 0.25;
	vec3 night_cloud = mix(vec3(0.012, 0.015, 0.028), vec3(0.075, 0.085, 0.12), smoothstep(0.35, 0.8, cloud_shade));
	night_cloud += vec3(0.25, 0.3, 0.4) * pow(max(cosL, 0.0), 30.0) * 0.5 * cloud_shade;
	night_cloud = mix(night_cloud, night_cloud + DREAD_HORIZON * 0.35 * (1.0 - above), dread);
	col = mix(col, mix(night_cloud, day_cloud, day), cloud * 0.92);

	// --- below the horizon: dark ground haze (hidden by the forest anyway)
	vec3 ground = mix(vec3(0.01, 0.013, 0.025), vec3(0.32, 0.36, 0.38), day);
	col = mix(col, ground, smoothstep(0.0, -0.08, up));

	COLOR = col;
}
