extends Node
## Original procedurally-synthesised sounds (no external audio files / no licensing issues).

const RATE := 22050
var _cache: Dictionary = {}

func _make(id: String) -> AudioStreamWAV:
	if _cache.has(id):
		return _cache[id]
	var dur := 0.2
	var kind := "noise"
	var freq := 0.0
	var decay := 20.0
	var loop := false
	match id:
		"pistol": dur = 0.18; decay = 24.0
		"rifle": dur = 0.14; decay = 28.0
		"shotgun": dur = 0.35; decay = 14.0
		"reload": dur = 0.25; kind = "tone"; freq = 900.0; decay = 18.0
		"empty": dur = 0.06; kind = "tone"; freq = 1500.0; decay = 60.0
		"step": dur = 0.09; decay = 45.0
		"step_hard": dur = 0.07; kind = "tone"; freq = 320.0; decay = 55.0
		"hurt": dur = 0.25; kind = "tone"; freq = 150.0; decay = 10.0
		"hit": dur = 0.12; kind = "tone"; freq = 180.0; decay = 25.0
		"enemy_hit": dur = 0.1; kind = "tone"; freq = 260.0; decay = 30.0
		"door": dur = 0.3; kind = "tone"; freq = 110.0; decay = 9.0
		"pickup": dur = 0.2; kind = "tone"; freq = 1200.0; decay = 12.0
		"wind": dur = 2.0; decay = 0.0; loop = true
		"rain": dur = 1.5; decay = 0.0; loop = true
		"death": dur = 0.5; kind = "tone"; freq = 120.0; decay = 6.0
	var n := int(dur * RATE)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = id.hash()
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		var env := exp(-decay * t) if decay > 0.0 else 1.0
		var s := 0.0
		if kind == "tone":
			s = sin(TAU * freq * t * (1.0 - 0.3 * t / dur)) * env
		else:
			var w := rng.randf_range(-1.0, 1.0)
			if id == "wind":
				lp += (w - lp) * 0.02
				s = lp * 6.0 * (0.6 + 0.4 * sin(TAU * t / dur))
			elif id == "rain":
				lp += (w - lp) * 0.4
				s = lp * 0.5
			else:
				s = w * env
		var v := int(clampf(s, -1.0, 1.0) * 30000.0)
		bytes[i * 2] = v & 0xFF
		bytes[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = n
	_cache[id] = wav
	return wav

## Positional (3D) one-shot sound attached to the world.
func play_at(id: String, pos: Vector3, parent: Node, volume_db := 0.0) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = _make(id)
	p.volume_db = volume_db + linear_to_db(maxf(Settings.sfx_volume, 0.0001))
	p.max_distance = 60.0
	p.unit_size = 6.0
	parent.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()

## Non-positional one-shot (UI / player-own sounds).
func play_ui(id: String, volume_db := 0.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = _make(id)
	p.volume_db = volume_db + linear_to_db(maxf(Settings.sfx_volume, 0.0001))
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func make_loop(id: String, volume_db := -12.0) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _make(id)
	p.volume_db = volume_db
	return p
