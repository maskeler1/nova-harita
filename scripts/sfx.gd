extends Node
## Sound effects and a quiet music loop, made in code (no sound files).

const RATE := 22050
const SETTINGS := "user://ayarlar.cfg"

var sound_on := true
var music_on := true
var _players: Array = []
var _music: AudioStreamPlayer
var _cache := {}


func _ready() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		sound_on = bool(cf.get_value("ses", "efekt", true))
		music_on = bool(cf.get_value("ses", "muzik", true))
	for i in 6:
		var p := AudioStreamPlayer.new()
		p.volume_db = -6.0
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -20.0
	add_child(_music)
	if DisplayServer.get_name() != "headless":
		WorkerThreadPool.add_task(_make_music)


func _save() -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("ses", "efekt", sound_on)
	cf.set_value("ses", "muzik", music_on)
	cf.save(SETTINGS)


func set_sound(on: bool) -> void:
	sound_on = on
	_save()


func set_music(on: bool) -> void:
	music_on = on
	_save()
	if on and _music.stream and not _music.playing:
		_music.play()
	elif not on:
		_music.stop()


func play(kind: String) -> void:
	if not sound_on or DisplayServer.get_name() == "headless":
		return
	if not _cache.has(kind):
		_cache[kind] = _make(kind)
	var s: AudioStream = _cache[kind]
	for p in _players:
		if not p.playing:
			p.stream = s
			p.play()
			return
	_players[0].stream = s
	_players[0].play()


static func _wav(samples: PackedFloat32Array, rate: int, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


## A short note: frequency, start time, length, loudness, tone (0 sine .. 1 brighter).
static func _note(buf: PackedFloat32Array, f: float, t0: float, len_s: float, amp: float, bright := 0.3) -> void:
	var i0 := int(t0 * RATE)
	var n := int(len_s * RATE)
	for k in n:
		var i := i0 + k
		if i >= buf.size():
			break
		var t := float(k) / RATE
		var env := minf(t / 0.008, 1.0) * exp(-3.5 * t / len_s)
		var ph := TAU * f * t
		buf[i] += amp * env * (sin(ph) + bright * 0.5 * sin(2.0 * ph) + bright * 0.25 * sin(3.0 * ph))


func _make(kind: String) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	match kind:
		"click":
			buf.resize(int(0.06 * RATE))
			_note(buf, 1320.0, 0.0, 0.05, 0.25, 0.1)
		"capture":
			buf.resize(int(0.9 * RATE))
			var notes := [523.25, 659.25, 783.99, 1046.5]
			for k in notes.size():
				_note(buf, notes[k], k * 0.09, 0.5, 0.28, 0.4)
		"war":
			buf.resize(int(0.9 * RATE))
			var rng := RandomNumberGenerator.new()
			rng.seed = 3
			for hit in [0.0, 0.32]:
				var i0 := int(hit * RATE)
				for k in int(0.35 * RATE):
					var t := float(k) / RATE
					var f := 90.0 - 40.0 * t
					var env := exp(-9.0 * t)
					if i0 + k < buf.size():
						buf[i0 + k] += env * (0.6 * sin(TAU * f * t) + 0.15 * rng.randf_range(-1.0, 1.0))
		"alert":
			buf.resize(int(0.45 * RATE))
			_note(buf, 659.25, 0.0, 0.2, 0.3, 0.6)
			_note(buf, 523.25, 0.17, 0.25, 0.3, 0.6)
		"peace":
			buf.resize(int(1.2 * RATE))
			_note(buf, 783.99, 0.0, 1.1, 0.25, 0.05)
			_note(buf, 1174.66, 0.12, 1.0, 0.18, 0.05)
		"lose":
			buf.resize(int(1.2 * RATE))
			_note(buf, 440.0, 0.0, 0.4, 0.3, 0.5)
			_note(buf, 349.23, 0.3, 0.4, 0.3, 0.5)
			_note(buf, 261.63, 0.6, 0.6, 0.3, 0.5)
		_:
			buf.resize(10)
	return _wav(buf, RATE)


## 64 seconds of slow chords in two progressions, with a soft arpeggio on top,
## made on a worker thread.
func _make_music() -> void:
	var rate := 11025
	var chords := [
		[220.0, 261.63, 329.63], [174.61, 220.0, 261.63], [130.81, 196.0, 261.63], [196.0, 246.94, 293.66],
		[174.61, 220.0, 261.63], [196.0, 246.94, 293.66], [164.81, 196.0, 246.94], [220.0, 261.63, 329.63],
	]
	var bar := 8.0
	var secs := bar * chords.size()
	var buf := PackedFloat32Array()
	buf.resize(int(secs * rate))
	for c in chords.size():
		var start := int(c * bar * rate)
		var n := int(bar * rate)
		for k in n:
			var t := float(k) / rate
			var env := minf(t / 2.0, 1.0) * minf((bar - t) / 2.0, 1.0)
			var s := 0.0
			for f in chords[c]:
				s += sin(TAU * f * t) + 0.3 * sin(TAU * f * 0.5 * t)
			buf[start + k] = s * env * 0.11
		# a quiet plucked arpeggio, one note a second, an octave up
		var tones: Array = chords[c]
		for step in 8:
			var f2: float = tones[[0, 1, 2, 1, 0, 2, 1, 2][step]] * 2.0
			var i0 := start + int(step * rate)
			var len_n := int(0.9 * rate)
			for k in len_n:
				if i0 + k >= buf.size():
					break
				var t2 := float(k) / rate
				buf[i0 + k] += 0.05 * minf(t2 / 0.01, 1.0) * exp(-4.0 * t2) * sin(TAU * f2 * t2)
	var w := _wav(buf, rate, true)
	call_deferred("_music_ready", w)


func _music_ready(w: AudioStreamWAV) -> void:
	_music.stream = w
	if music_on:
		_music.play()
