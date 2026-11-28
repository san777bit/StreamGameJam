class_name Sfx
extends RefCounted
## Procedural sound effects (generated at startup, no external assets): shark drone, chase sting,
## radio static, digging scrape, tooth-found chime. All 16-bit mono WAV at 22050 Hz.

const RATE := 22050


static func _wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


## Low ghostly drone, 2 s seamless loop (all partials have whole cycles in 2 s).
static func shark_hum() -> AudioStreamWAV:
	var n := RATE * 2
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var swell := 0.6 + 0.4 * sin(TAU * 0.5 * t)
		var v := sin(TAU * 55.0 * t) * 0.45 + sin(TAU * 82.5 * t) * 0.25 + sin(TAU * 110.5 * t) * 0.1
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.03)  # dark rumble
		s[i] = (v * swell + lp * 0.9) * 0.6
	return _wav(s, true)


## Chase sting: descending screech with a sub hit, ~1.2 s.
static func chase_sting() -> AudioStreamWAV:
	var n := int(RATE * 1.2)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph1 := 0.0
	var ph2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var k := t / 1.2
		var env := minf(t / 0.02, 1.0) * pow(1.0 - k, 1.5)
		ph1 += TAU * lerpf(900.0, 260.0, k) / RATE
		ph2 += TAU * lerpf(947.0, 281.0, k) / RATE
		var screech := (sin(ph1) + sin(ph2)) * 0.35
		var sub := sin(TAU * 45.0 * t) * exp(-t * 4.0) * 0.8
		s[i] = (screech + sub) * env
	return _wav(s)


## Radio static burst with a broken voice-like tone in the middle, ~2.6 s.
static func radio_static() -> AudioStreamWAV:
	var n := int(RATE * 2.6)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var gate := 1.0
	var hp_prev := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		if i % 600 == 0:
			gate = 1.0 if rng.randf() < 0.75 else 0.15  # crackle dropouts
		var white := rng.randf_range(-1.0, 1.0)
		var hiss := white - hp_prev * 0.6
		hp_prev = white
		var env := minf(t / 0.05, 1.0) * minf((2.6 - t) / 0.3, 1.0)
		var voice := 0.0
		if t > 0.7 and t < 1.6:
			ph += TAU * (420.0 + 120.0 * sin(TAU * 6.0 * t) - (t - 0.7) * 180.0) / RATE
			voice = signf(sin(ph)) * 0.25 * sin(PI * (t - 0.7) / 0.9)
		s[i] = (hiss * 0.35 * gate + voice) * env
	return _wav(s)


## Digging: gritty scrape loop, 0.5 s (two strokes).
static func dig_scrape() -> AudioStreamWAV:
	var n := RATE / 2
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var stroke := absf(sin(TAU * 2.0 * t))  # 2 strokes per 0.5 s, zero at the seam
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.25)
		var grit := lp * (0.6 + 0.4 * float(rng.randf() < 0.1))
		s[i] = grit * stroke * 0.7
	return _wav(s, true)


## Tooth found: two soft bell notes.
static func chime() -> AudioStreamWAV:
	var n := int(RATE * 0.9)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var a := sin(TAU * 659.0 * t) * exp(-t * 5.0)
		var t2 := maxf(t - 0.14, 0.0)
		var b := sin(TAU * 988.0 * t2) * exp(-t2 * 4.0) * float(t >= 0.14)
		s[i] = (a + b) * 0.35
	return _wav(s)


## Deep boom for the ending (jaw closing).
static func boom() -> AudioStreamWAV:
	var n := int(RATE * 2.0)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * lerpf(70.0, 32.0, minf(t / 1.5, 1.0)) / RATE
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.05)
		s[i] = (sin(ph) * 0.8 + lp * exp(-t * 6.0) * 1.5) * exp(-t * 1.8)
	return _wav(s)


## Heartbeat for the dream: lub-dub at ~70 bpm, 0.857 s seamless loop.
static func heartbeat() -> AudioStreamWAV:
	var n := int(RATE * 0.857)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := 0.0
		for hit in [[0.0, 1.0], [0.16, 0.7]]:
			var dt: float = t - float(hit[0])
			if dt >= 0.0:
				v += sin(TAU * 52.0 * dt) * exp(-dt * 22.0) * float(hit[1])
		s[i] = v * 0.9
	return _wav(s, true)


## Hallucination: a few dry clicks, like something tapping rock, ~1.4 s.
static func clicks() -> AudioStreamWAV:
	var n := int(RATE * 1.4)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var t_hit := 0.05
	while t_hit < 1.3:
		var i0 := int(t_hit * RATE)
		var f := rng.randf_range(1800.0, 3200.0)
		var amp := rng.randf_range(0.5, 1.0)
		for k in int(RATE * 0.03):
			if i0 + k >= n:
				break
			var dt := float(k) / RATE
			s[i0 + k] += (sin(TAU * f * dt) * 0.6 + rng.randf_range(-0.4, 0.4)) * exp(-dt * 180.0) * amp
		t_hit += rng.randf_range(0.08, 0.32)
	return _wav(s)


## Hallucination: small rocks falling and rolling, dark (low-passed noise bursts), ~2.2 s.
static func rocks() -> AudioStreamWAV:
	var n := int(RATE * 2.2)
	var s := PackedFloat32Array()
	s.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 33
	var hits: Array = []
	var t := 0.0
	while t < 1.9:
		hits.append([t, rng.randf_range(0.3, 1.0) * (1.0 - t / 2.4)])
		t += rng.randf_range(0.03, 0.22)
	for h in hits:
		var i0 := int(float(h[0]) * RATE)
		var lp := 0.0
		var a: float = h[1]
		var decay := rng.randf_range(25.0, 60.0)
		for k in int(RATE * 0.12):
			if i0 + k >= n:
				break
			var dt := float(k) / RATE
			lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.18)
			s[i0 + k] += lp * exp(-dt * decay) * a * 1.6
	return _wav(s)


## Ringing in the ears: a thin high tone with a slow wobble, 4 s seamless loop.
static func tinnitus() -> AudioStreamWAV:
	var n := RATE * 4
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		# 7000 Hz and 7012.5 Hz: whole cycles in 4 s, the 12.5 Hz beat makes it shimmer.
		s[i] = (sin(TAU * 7000.0 * t) + sin(TAU * 7012.5 * t) * 0.6) * 0.18 * (0.8 + 0.2 * sin(TAU * 0.25 * t))
	return _wav(s, true)
