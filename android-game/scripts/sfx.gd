extends Node
## Every sound is synthesised at start-up, so nothing here needs a licence.
var bank := {}
var pool: Array[AudioStreamPlayer] = []
var next := 0
var music: AudioStreamPlayer

func _ready() -> void:
	bank = SoundBank.make()
	for i in 14: var p := AudioStreamPlayer.new(); add_child(p); pool.append(p)
	music = AudioStreamPlayer.new(); music.stream = SoundBank.ambience(); add_child(music)
	apply()
func apply() -> void:
	var v: float = Prefs.data.music
	music.volume_db = linear_to_db(maxf(v * 0.35, 0.0001))
	if v > 0.0 and not music.playing: music.play()
	elif v <= 0.0: music.stop()
## `gain` falls with distance; `pan` is not used on phone speakers.
func play(id: String, gain := 1.0) -> void:
	var v: float = Prefs.data.sound * gain
	if v < 0.02 or not bank.has(id): return
	var p := pool[next]; next = (next + 1) % pool.size()
	p.stream = bank[id]; p.volume_db = linear_to_db(v * 0.6); p.pitch_scale = randf_range(0.95, 1.05); p.play()
func buzz(ms: int) -> void: if Prefs.data.vibrate: Input.vibrate_handheld(ms)
