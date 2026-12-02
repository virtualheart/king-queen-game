extends Node
##
## Procedural sound effects and original music for King Queen.
##
## The three music loops are synthesised by audio/generate_music.py and shipped
## as 16-bit WAVs, so starting a scene is instant and nothing is downloaded.
## Small interface sounds are still generated on demand at runtime.
##

signal music_state_changed(enabled: bool)

const SAMPLE_RATE := 22050
const MUSIC_DB := -15.0
const MUSIC_FADE_DB := -42.0
const SFX_DB := -7.0

var music_enabled := true

var _music_player: AudioStreamPlayer
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor := 0
var _tracks: Dictionary = {}
var _sfx_cache: Dictionary = {}
var _current_mood := ""
var _fade_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_music_bus()

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "Music"
	_music_player.bus = "Music"
	_music_player.volume_db = MUSIC_DB
	add_child(_music_player)

	for i in range(4):
		var player := AudioStreamPlayer.new()
		player.name = "Sfx%d" % i
		player.bus = "Master"
		player.volume_db = SFX_DB
		add_child(player)
		_sfx_players.append(player)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M:
			toggle_music()
			get_viewport().set_input_as_handled()


# ============================================================
# PUBLIC API
# ============================================================

func play_music(mood: String) -> void:
	if mood == _current_mood and _music_player.playing:
		return

	_current_mood = mood

	if mood.is_empty() or not music_enabled:
		_stop_music()
		return

	if not _tracks.has(mood):
		_tracks[mood] = _render_music(mood)

	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()

	if _music_player.playing:
		_fade_tween = create_tween()
		_fade_tween.tween_property(_music_player, "volume_db", MUSIC_FADE_DB, 0.55)
		_fade_tween.tween_callback(func() -> void:
			_music_player.stream = _tracks[mood]
			_music_player.volume_db = MUSIC_DB
			_music_player.play()
		)
		_fade_tween.tween_property(_music_player, "volume_db", MUSIC_DB, 0.55)
	else:
		_music_player.stream = _tracks[mood]
		_music_player.volume_db = MUSIC_DB
		_music_player.play()


func stop_music() -> void:
	_current_mood = ""
	_stop_music()


func toggle_music() -> void:
	music_enabled = not music_enabled

	if music_enabled:
		var mood := _current_mood
		_current_mood = ""
		play_music(mood if not mood.is_empty() else "lobby")
	else:
		_stop_music()

	music_state_changed.emit(music_enabled)


func play_sfx(sound: String) -> void:
	if not music_enabled:
		return

	if not _sfx_cache.has(sound):
		_sfx_cache[sound] = _render_sfx(sound)

	if _sfx_players.is_empty():
		return

	var player := _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	player.stream = _sfx_cache[sound]
	player.play()


func _stop_music() -> void:
	if _fade_tween and _fade_tween.is_valid():
		_fade_tween.kill()

	_music_player.stop()


func _setup_music_bus() -> void:
	var idx := AudioServer.get_bus_index("Music")

	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "Music")
		AudioServer.set_bus_send(idx, "Master")

		var reverb := AudioEffectReverb.new()
		reverb.room_size = 0.72
		reverb.damping = 0.55
		reverb.wet = 0.22
		reverb.dry = 1.0
		reverb.spread = 1.0
		reverb.predelay_msec = 35.0
		AudioServer.add_bus_effect(idx, reverb)


# ============================================================
# MUSIC
# ============================================================

func _render_music(mood: String) -> AudioStreamWAV:
	var paths := {
		"lobby": "res://audio/music_lobby.wav",
		"game": "res://audio/music_game.wav",
		"tension": "res://audio/music_tension.wav",
	}
	var path: String = paths.get(mood, paths["lobby"])
	var stream := load(path) as AudioStreamWAV

	if stream == null:
		push_warning("Missing music track: %s" % path)
		return AudioStreamWAV.new()

	# The WAV files are rendered as seamless loops. Enforce the loop here too,
	# so the behaviour does not depend on importer settings.
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(round(stream.get_length() * float(stream.mix_rate)))
	return stream


func _add_echo(mix: PackedFloat32Array) -> void:
	var taps := [
		[int(0.31 * SAMPLE_RATE), 0.18],
		[int(0.47 * SAMPLE_RATE), 0.12],
		[int(0.73 * SAMPLE_RATE), 0.07],
	]

	for i in range(mix.size()):
		for tap in taps:
			var delay: int = tap[0]
			if i >= delay:
				mix[i] += mix[i - delay] * float(tap[1])


func _normalize(mix: PackedFloat32Array, target: float) -> void:
	var peak := 0.0
	for value in mix:
		peak = maxf(peak, absf(value))

	if peak <= 0.0001:
		return

	var gain := target / peak
	for i in range(mix.size()):
		mix[i] *= gain


func _edge_fade(mix: PackedFloat32Array, seconds: float) -> void:
	var count := int(seconds * SAMPLE_RATE)
	var total := mix.size()

	for i in range(count):
		var fade := float(i) / float(count)
		mix[i] *= fade
		mix[total - 1 - i] *= fade


func _mix_to_stream(mix: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false

	var data := PackedByteArray()
	data.resize(mix.size() * 2)

	for i in range(mix.size()):
		var sample := int(clampf(mix[i], -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, sample)

	stream.data = data

	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = mix.size()

	return stream


# ============================================================
# SOUND EFFECTS
# ============================================================

func _render_sfx(sound: String) -> AudioStreamWAV:
	match sound:
		"click":
			return _sfx_blip(880.0, 1320.0, 0.075, 0.5, 0.0)
		"deal":
			return _sfx_noise(0.22, 0.35, 3000.0, 0.8)
		"reveal":
			return _sfx_chime([880.0, 1174.7, 1568.0], 0.55, 0.55)
		"reaction":
			return _sfx_blip(520.0, 980.0, 0.17, 0.5, 0.15)
		"tick":
			return _sfx_blip(1450.0, 1250.0, 0.055, 0.32, 0.0)
		"win":
			return _sfx_chime([523.3, 659.3, 784.0, 1046.5], 1.15, 0.62)
		"lose":
			return _sfx_chime([392.0, 329.6, 261.6], 1.0, 0.5)
		"start":
			return _sfx_chime([392.0, 523.3, 659.3, 784.0], 1.3, 0.6)
		_:
			return _sfx_blip(660.0, 660.0, 0.08, 0.3, 0.0)


func _sfx_blip(start_freq: float, end_freq: float, duration: float, gain: float, noise_mix: float) -> AudioStreamWAV:
	var total := int(duration * SAMPLE_RATE)
	var mix := PackedFloat32Array()
	mix.resize(total)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 991

	for i in range(total):
		var p := float(i) / float(total)
		var freq := lerpf(start_freq, end_freq, p)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := pow(1.0 - p, 2.2)
		var value := sin(phase) * env
		value += sin(phase * 2.0) * env * 0.25
		if noise_mix > 0.0:
			value += rng.randf_range(-1.0, 1.0) * env * noise_mix
		mix[i] = value * gain

	_normalize(mix, 0.8)
	_edge_fade(mix, 0.004)
	return _mix_to_stream(mix, false)


func _sfx_chime(freqs: Array, duration: float, gain: float) -> AudioStreamWAV:
	var total := int(duration * SAMPLE_RATE)
	var mix := PackedFloat32Array()
	mix.resize(total)

	for i in range(total):
		var t := float(i) / float(SAMPLE_RATE)
		var value := 0.0

		for n in range(freqs.size()):
			var start := float(n) * 0.085
			if t < start:
				continue
			var local := t - start
			var env := exp(-3.0 * local) * smoothstep(0.0, 0.012, local)
			var freq: float = float(freqs[n])
			value += sin(TAU * freq * local) * env
			value += 0.28 * sin(TAU * freq * 2.0 * local) * env
			value += 0.12 * sin(TAU * freq * 3.01 * local) * env

		mix[i] = value * gain

	_add_echo(mix)
	_normalize(mix, 0.82)
	_edge_fade(mix, 0.008)
	return _mix_to_stream(mix, false)


func _sfx_noise(duration: float, gain: float, cutoff: float, sweep: float) -> AudioStreamWAV:
	var total := int(duration * SAMPLE_RATE)
	var mix := PackedFloat32Array()
	mix.resize(total)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4771
	var smooth := 0.0

	for i in range(total):
		var p := float(i) / float(total)
		var env := sin(PI * p) * (1.0 - p * 0.4)
		var alpha := clampf(cutoff / float(SAMPLE_RATE), 0.02, 0.9)
		smooth = lerpf(smooth, rng.randf_range(-1.0, 1.0), alpha)
		var tone := smooth * env
		var sweep_tone := sin(TAU * lerpf(180.0, 620.0 * sweep, p) * float(i) / float(SAMPLE_RATE)) * env * 0.15
		mix[i] = (tone + sweep_tone) * gain

	_normalize(mix, 0.72)
	_edge_fade(mix, 0.01)
	return _mix_to_stream(mix, false)
