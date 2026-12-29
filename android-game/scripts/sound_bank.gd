class_name SoundBank
extends RefCounted
## Generates every sound from maths, so there are no audio files to license.
const RATE := 22050

static func make() -> Dictionary:
	# Voices are tonal on purpose: short bursts of plain noise sound like coughing on phone speakers.
	return {
		"rifle": mix(thump(0.2, 210, 60, 22), bell(0.09, [1900, 2650, 3370], 60), 0.5), "smg": mix(thump(0.14, 260, 90, 30), bell(0.07, [2300, 3100], 70), 0.45), "pistol": mix(thump(0.18, 240, 70, 26), bell(0.1, [1500, 2350], 55), 0.5),
		"shotgun": mix(thump(0.45, 150, 40, 11), crackle(0.3, 9.0), 0.55), "sniper": mix(thump(0.9, 170, 34, 5.5), bell(0.5, [880, 1310, 1760], 12), 0.35),
		"light": laser(0.16, 2100, 520, 1.5, 2.0, 22), "heavy": mix(laser(0.5, 760, 60, 0.5, 5.0, 8), thump(0.5, 110, 38, 8)), "zap": laser(0.15, 900, 1500, 3.0, 2.5, 18), "launch": laser(0.4, 160, 520, 2.0, 2.5, 8),
		"flame": crackle(0.22), "boom": mix(thump(1.0, 95, 26, 4.5), crackle(0.8, 5.0), 0.45), "hit": bell(0.12, [2400, 3600], 34), "hurt": mix(thump(0.22, 170, 70, 16), bell(0.18, [330, 392], 18), 0.5),
		"armour": bell(0.28, [1180, 1893, 2741], 15), "shield": bell(0.35, [660, 990, 1325], 9), "dash": laser(0.28, 260, 1250, 0.5, 1.2, 9), "ability": laser(0.75, 180, 1300, 1.01, 3.0, 4),
		"pickup": chord([784, 1175], 0.4), "kill": chord([523, 784, 1046], 0.7), "death": laser(0.9, 520, 42, 0.5, 3.0, 3.5), "tap": bell(0.06, [1250], 55),
		"win": chord([523, 659, 784, 1046], 1.6), "wave": chord([220, 277, 330], 1.2)}
static func wav(f: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var b := PackedByteArray(); b.resize(f.size() * 2)
	for i in f.size(): b.encode_s16(i * 2, int(clampf(f[i], -1, 1) * 32000))
	var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = RATE; w.data = b
	if loop: w.loop_mode = AudioStreamWAV.LOOP_FORWARD; w.loop_end = f.size()
	return w
static func voice(sec: float, sample: Callable) -> PackedFloat32Array:
	var f := PackedFloat32Array(); f.resize(int(sec * RATE))
	var top := 0.001
	for i in f.size():
		# Soft start and end, so nothing clicks.
		f[i] = sample.call(float(i) / RATE) * minf(1.0, i / 60.0) * minf(1.0, (f.size() - i) / 200.0); top = maxf(top, absf(f[i]))
	for i in f.size(): f[i] *= 0.85 / top
	return f
## Pitch sweep with a second oscillator bending it, the classic ray-gun sound.
static func laser(sec: float, from: float, to: float, ratio: float, depth: float, decay: float) -> AudioStreamWAV:
	var k := log(to / from) / sec
	return wav(voice(sec, func(t): var ph := TAU * from * (exp(k * t) - 1.0) / k; return sin(ph + sin(ph * ratio) * depth * exp(-t * decay)) * exp(-t * decay)))
## Deep falling thud.
static func thump(sec: float, from: float, to: float, decay: float) -> AudioStreamWAV:
	var k := log(to / from) / sec * 2.0
	return wav(voice(sec, func(t): return tanh(sin(TAU * from * (exp(k * t) - 1.0) / k) * 2.2) * exp(-t * decay)))
static func bell(sec: float, notes: Array, decay: float) -> AudioStreamWAV:
	return wav(voice(sec, _ring.bind(notes, decay)))
## Fire: separate tiny pops over a low rumble, never one breathy burst.
static func crackle(sec: float, decay := 0.0) -> AudioStreamWAV:
	var pops := []
	for i in int(sec * 70): pops.append([randf() * sec, randf_range(700, 2600), randf_range(0.2, 1.0)])
	var pop := func(t: float) -> float:
		var v := sin(TAU * 62 * t) * 0.35
		for p in pops:
			if t > p[0] and t < p[0] + 0.012: v += sin(TAU * p[1] * (t - p[0])) * exp(-(t - p[0]) * 420) * p[2]
		return v * exp(-t * decay)
	return wav(voice(sec, pop))
static func mix(a: AudioStreamWAV, b: AudioStreamWAV, amount := 0.7) -> AudioStreamWAV:
	var x := a.data; var y := b.data; var f := PackedFloat32Array(); f.resize(maxi(x.size(), y.size()) / 2)
	for i in f.size(): f[i] = ((x.decode_s16(i * 2) if i * 2 < x.size() else 0) + (y.decode_s16(i * 2) if i * 2 < y.size() else 0) * amount) / 32000.0 / (1.0 + amount)
	return wav(f)
static func chord(notes: Array, sec: float) -> AudioStreamWAV:
	var f := PackedFloat32Array(); f.resize(int(sec * RATE))
	for i in f.size():
		var t := float(i) / RATE
		for k in notes.size(): if t > k * 0.09: f[i] += sin(t * TAU * notes[k]) * exp(-(t - k * 0.09) * 3.5) * 0.3
		f[i] *= minf(1.0, (f.size() - i) / 400.0)
	return wav(f)
static func ambience() -> AudioStreamWAV:
	# Whole cycles over 8 seconds, so the loop has no click.
	var f := PackedFloat32Array(); f.resize(RATE * 8)
	for i in f.size():
		var t := float(i) / RATE
		var bar := int(t / 2.0)
		var root: float = [55.0, 65.5, 49.0, 73.5][bar]
		var swell := sin(fmod(t, 2.0) / 2.0 * PI)
		f[i] = (sin(t * TAU * root) * 0.35 + sin(t * TAU * root * 1.5) * 0.16 + sin(t * TAU * root * 4.0 + sin(t * TAU * 0.5)) * 0.07) * swell
	return wav(f, true)
## Opening music: slow low strings that swell and fade. Nothing above 700 Hz, no drums, no sudden starts.
static func opening() -> AudioStreamWAV:
	var f := PackedFloat32Array(); f.resize(RATE * 11); var top := 0.001
	var chords := [[0.0, [55.0, 110.0, 164.81, 220.0, 261.63]], [2.9, [43.65, 87.31, 174.61, 220.0, 261.63]], [5.8, [55.0, 110.0, 164.81, 261.63, 329.63]]]
	for i in f.size():
		var t := float(i) / RATE; var v := 0.0
		for c in chords:
			var u: float = t - c[0]
			if u <= 0.0 or u > 5.4: continue
			var swell := pow(sin(PI * u / 5.4), 1.4); var k := 0
			for hz in c[1]: k += 1; v += (sin(TAU * hz * u) + 0.55 * sin(TAU * hz * 1.0035 * u + k) + 0.18 * sin(TAU * hz * 2.0 * u + 0.12 * sin(TAU * 4.6 * u))) * swell / (1.4 + k * 0.7)
		f[i] = v * minf(1.0, t / 1.2) * minf(1.0, (11.0 - t) / 2.5); top = maxf(top, absf(f[i]))
	for i in f.size(): f[i] *= 0.6 / top
	return wav(f)
static func _ring(t: float, notes: Array, decay: float) -> float:
	var v := 0.0
	for n in notes.size(): v += sin(TAU * notes[n] * t) * exp(-t * decay * (1.0 + n * 0.5)) / (n + 1)
	return v
