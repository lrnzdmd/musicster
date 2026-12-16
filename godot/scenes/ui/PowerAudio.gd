class_name PowerAudio
extends Node

## What the audio powers do to the track a player hears (Musicabanda, MusicQuiz). The
## authority decides who is hit and for how long; this component only renders that decision,
## never charges tokens or scores. How strong each effect is comes from
## `JuiceProfile.powers` (`data/juice/default.tres`).
##
## The track is routed through a bus of its own (pitch shift); the vuvuzela horn plays on a
## second bus so the pitch and the slowdown never touch it.
const PITCH: String = PowerCatalog.PITCH
const SLOWDOWN: String = PowerCatalog.SLOWDOWN
const VUVUZELA: String = PowerCatalog.VUVUZELA
const TAPE_JAM: String = PowerCatalog.TAPE_JAM
const BLACKOUT: String = PowerCatalog.BLACKOUT
const EFFECTS: Array[String] = [PITCH, SLOWDOWN, VUVUZELA, TAPE_JAM, BLACKOUT]
const HORN_STREAM: AudioStream = preload("res://audio/fart_debug.wav")

## Local juice for these effects only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

var bus_name: StringName
var pitch_effect: AudioEffectPitchShift
var horn_player: AudioStreamPlayer
var horn_bus_name: StringName
var original_bus: StringName = &"Master"
## Effects running right now (the ones with a timeline of their own: tape jam, blackout).
var _active: Dictionary = {}
var _jam_clock: float = 0.0
var _blackout_clock: float = 0.0
var _paused: bool = false

func _ready() -> void:
	bus_name = StringName("PowerAudio_%d" % get_instance_id())
	original_bus = AudioDirector.get_playback_bus()
	AudioServer.add_bus()
	var bus_index: int = AudioServer.bus_count - 1
	AudioServer.set_bus_name(bus_index, bus_name)
	AudioServer.set_bus_send(bus_index, original_bus)
	pitch_effect = AudioEffectPitchShift.new()
	AudioServer.add_bus_effect(bus_index, pitch_effect)
	AudioDirector.set_playback_bus(bus_name)
	horn_player = AudioStreamPlayer.new()
	# Its own bus keeps pitch/slowdown off the horn; it sends to SFX for output.
	horn_bus_name = StringName("%s_Horn" % bus_name)
	AudioServer.add_bus()
	var horn_bus: int = AudioServer.bus_count - 1
	AudioServer.set_bus_name(horn_bus, horn_bus_name)
	AudioServer.set_bus_send(horn_bus, &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master")
	var limiter: AudioEffectHardLimiter = AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(horn_bus, limiter)
	horn_player.bus = horn_bus_name
	var horn_stream: AudioStream = HORN_STREAM.duplicate()
	match horn_stream:
		AudioStreamOggVorbis:
			horn_stream.loop = true
		AudioStreamWAV:
			horn_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			horn_stream.loop_begin = 0
			horn_stream.loop_end = roundi(horn_stream.get_length() * horn_stream.mix_rate)
		_:
			pass
	horn_player.stream = horn_stream
	add_child(horn_player)
	clear_effects()

func _fx() -> PowerFxJuice:
	return JuiceProfile.resolve(juice).powers

func apply_effect(effect_name: String) -> void:
	var fx: PowerFxJuice = _fx()
	match effect_name:
		PITCH:
			pitch_effect.pitch_scale = fx.pitch_scale
		SLOWDOWN:
			AudioDirector.set_playback_rate(fx.slowdown_rate)
		VUVUZELA:
			# The horn tracks the music volume (not the SFX one): it is interference over
			# the track, and stays louder than a music track already ducked by the scene bus.
			var music: float = SettingsManager.music_volume
			horn_player.volume_db = linear_to_db(music) + fx.vuvuzela_gain_db if music > 0.0 else -80.0
			_set_music_db(-3.0)
			horn_player.stream_paused = false
			horn_player.play()
		TAPE_JAM:
			_active[TAPE_JAM] = true
			_jam_clock = 0.0
		BLACKOUT:
			_active[BLACKOUT] = true
			_blackout_clock = 0.0

func clear_effect(effect_name: String) -> void:
	match effect_name:
		PITCH:
			if pitch_effect != null:
				pitch_effect.pitch_scale = 1.0
		SLOWDOWN:
			AudioDirector.set_playback_rate(1.0)
		VUVUZELA:
			if is_instance_valid(horn_player):
				horn_player.stop()
			_set_music_db(0.0)
		TAPE_JAM:
			_active.erase(TAPE_JAM)
		BLACKOUT:
			_active.erase(BLACKOUT)
			_set_music_mute(false)

func clear_effects() -> void:
	for effect_name: String in EFFECTS:
		clear_effect(effect_name)

## *Bis*: the track starts over (the effects running on it keep running).
func restart() -> void:
	AudioDirector.seek(0.0)

func set_paused(value: bool) -> void:
	_paused = value
	if is_instance_valid(horn_player):
		horn_player.stream_paused = value

func _process(delta: float) -> void:
	if _active.is_empty() or _paused:
		return
	var fx: PowerFxJuice = _fx()
	if _active.has(TAPE_JAM):
		_jam_clock += delta
		if _jam_clock >= fx.tape_jam_interval:
			_jam_clock = 0.0
			AudioDirector.seek(AudioDirector.get_playback_position() + randf_range(-fx.tape_jam_jump, fx.tape_jam_jump))
	if _active.has(BLACKOUT):
		_blackout_clock = fmod(_blackout_clock + delta, fx.blackout_period)
		_set_music_mute(_blackout_clock < fx.blackout_gap)

func _set_music_db(db: float) -> void:
	var music_bus: int = AudioServer.get_bus_index(bus_name)
	if music_bus >= 0:
		AudioServer.set_bus_volume_db(music_bus, db)

func _set_music_mute(muted: bool) -> void:
	var music_bus: int = AudioServer.get_bus_index(bus_name)
	if music_bus >= 0:
		AudioServer.set_bus_mute(music_bus, muted)

func _exit_tree() -> void:
	clear_effects()
	AudioDirector.set_playback_bus(original_bus)
	var horn_index: int = AudioServer.get_bus_index(horn_bus_name)
	if horn_index >= 0:
		AudioServer.remove_bus(horn_index)
	var index: int = AudioServer.get_bus_index(bus_name)
	if index >= 0:
		AudioServer.remove_bus(index)
