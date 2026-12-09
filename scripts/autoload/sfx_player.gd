extends Node

const SAMPLE_RATE := 22050
const POOL_SIZE := 4

var streams := {}
var pool: Array = []
var pool_idx := 0
var muted := false
var headless_mode := false


func _ready() -> void:
	headless_mode = DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() == "Dummy"
	var ms := get_node_or_null("/root/MetaState")
	if ms != null and ms.data.has("muted"):
		muted = bool(ms.data.get("muted", false))
	_build_all_streams()
	if not headless_mode:
		for _i in POOL_SIZE:
			var p := AudioStreamPlayer.new()
			p.volume_db = -8.0
			add_child(p)
			pool.append(p)


func is_muted() -> bool:
	return muted


func set_muted(value: bool) -> void:
	muted = value
	if muted:
		for p in pool:
			if p is AudioStreamPlayer and p.playing:
				p.stop()


func play(id: String) -> void:
	if muted or headless_mode or pool.is_empty():
		return
	var stream = streams.get(id)
	if stream == null:
		return
	var player: AudioStreamPlayer = pool[pool_idx % pool.size()]
	pool_idx += 1
	player.stream = stream
	player.play()


func _build_all_streams() -> void:
	streams["click"] = _synth_tone(640.0, 520.0, 0.055, "square", 0.35)
	streams["fire"] = _synth_tone(420.0, 140.0, 0.095, "saw", 0.45)
	streams["crit"] = _synth_chord([660.0, 990.0], 0.14, "square", 0.48)
	streams["hurt"] = _synth_tone(180.0, 72.0, 0.15, "noise_mix", 0.52)
	streams["armor"] = _synth_tone(520.0, 760.0, 0.10, "triangle", 0.40)
	streams["corrupt"] = _synth_tone(230.0, 115.0, 0.18, "saw", 0.42)
	streams["reward"] = _synth_arpeggio([523.25, 659.25, 783.99], 0.24, 0.42)
	streams["victory"] = _synth_arpeggio([440.0, 554.37, 659.25, 880.0], 0.40, 0.45)
	streams["defeat"] = _synth_arpeggio([293.66, 246.94, 196.0, 146.83], 0.45, 0.45)
	streams["dash"] = _synth_tone(320.0, 680.0, 0.08, "triangle", 0.35)
	streams["melee"] = _synth_tone(240.0, 85.0, 0.12, "saw", 0.50)
	streams["mutate"] = _synth_chord([190.0, 275.0, 395.0], 0.22, "saw", 0.44)


func _synth_tone(f0: float, f1: float, dur: float, wave: String, gain: float) -> AudioStreamWAV:
	var n := maxi(int(round(dur * float(SAMPLE_RATE))), 64)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(f0 * 100.0)
	for i in n:
		var u := float(i) / float(n)
		var freq := lerpf(f0, f1, u)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := pow(1.0 - u, 1.5)
		var sample := 0.0
		match wave:
			"square":
				sample = 1.0 if sin(phase) >= 0.0 else -1.0
			"saw":
				sample = fmod(phase / TAU, 1.0) * 2.0 - 1.0
			"triangle":
				sample = absf(fmod(phase / TAU, 1.0) * 4.0 - 2.0) - 1.0
			"noise_mix":
				sample = sin(phase) * 0.55 + rng.randf_range(-0.45, 0.45)
			_:
				sample = sin(phase)
		_write_pcm16(bytes, i, sample * env * gain)
	return _wrap_wav(bytes)


func _synth_chord(freqs: Array, dur: float, wave: String, gain: float) -> AudioStreamWAV:
	var n := maxi(int(round(dur * float(SAMPLE_RATE))), 64)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var phases: Array = []
	for _f in freqs:
		phases.append(0.0)
	for i in n:
		var u := float(i) / float(n)
		var env := pow(1.0 - u, 1.4)
		var acc := 0.0
		for k in freqs.size():
			var p: float = float(phases[k]) + TAU * float(freqs[k]) / float(SAMPLE_RATE)
			phases[k] = p
			acc += (1.0 if sin(p) >= 0.0 else -1.0) if wave == "square" else sin(p)
		_write_pcm16(bytes, i, (acc / maxf(float(freqs.size()), 1.0)) * env * gain)
	return _wrap_wav(bytes)


func _synth_arpeggio(freqs: Array, dur: float, gain: float) -> AudioStreamWAV:
	var n := maxi(int(round(dur * float(SAMPLE_RATE))), 128)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var phase := 0.0
	var count := maxi(freqs.size(), 1)
	for i in n:
		var u := float(i) / float(n)
		var seg := mini(int(u * float(count)), count - 1)
		var seg_u := fmod(u * float(count), 1.0)
		var freq := float(freqs[seg])
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := pow(1.0 - seg_u, 1.2) * (1.0 - u * 0.25)
		var sample := sin(phase) * 0.7 + (1.0 if sin(phase * 2.0) >= 0.0 else -1.0) * 0.3
		_write_pcm16(bytes, i, sample * env * gain)
	return _wrap_wav(bytes)


func _write_pcm16(bytes: PackedByteArray, idx: int, val: float) -> void:
	var clamped := clampi(int(round(val * 32767.0)), -32767, 32767)
	bytes.encode_s16(idx * 2, clamped)


func _wrap_wav(bytes: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = bytes
	return wav
