extends Node

## The audio pipeline of GAME_AUDIT §2.5 / §4.2: `TrackLevel` (loudness gain and leading silence of
## a decoded buffer) and `AudioDirector`'s cache (prefetch, instant switch, eviction, failure, the
## gain on the player and the "Normalizza volume" setting). The buffers are generated; the tracks
## are relayed by `TrackRelay` on this host, so no network is needed.
##
## Run: godot --headless --path godot res://tests/test_track_level.tscn

const Mp3Fixtures := preload("res://tests/mp3_fixtures.gd")
const SCRATCH_DIR: String = "user://test_track_level"

var failures: int = 0


func check(value: bool, label: String) -> void:
	print("[ok] " if value else "[FAIL] ", label)
	if not value:
		failures += 1


func _ready() -> void:
	SettingsManager.persistence_enabled = false
	SettingsManager.reset_to_defaults()
	_check_pure()
	_check_measure()
	await _check_cache()
	_check_setting()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH_DIR).path_join("a.mp3"))
	print("TRACK LEVEL RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


## `seconds_silent` of silence, then `seconds_tone` of a sine of `amplitude` (0..1), mono 16-bit.
func _tone(rate: int, seconds_silent: float, seconds_tone: float, amplitude: float) -> AudioStreamWAV:
	var silent: int = roundi(rate * seconds_silent)
	var total: int = silent + roundi(rate * seconds_tone)
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(total * 2)
	for i: int in total:
		var sample: float = 0.0 if i < silent else sin(TAU * 440.0 * float(i) / float(rate)) * amplitude
		pcm.encode_s16(i * 2, roundi(sample * 32767.0))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = pcm
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = total
	return wav


func _check_pure() -> void:
	print("\n[GROUP] TrackLevel, pure")
	check(is_equal_approx(TrackLevel.gain_for(TrackLevel.TARGET_RMS_DB - 3.0, -20.0), 3.0), "a quiet track is lifted to the target")
	check(is_equal_approx(TrackLevel.gain_for(TrackLevel.TARGET_RMS_DB + 4.0, -0.5), -4.0), "a loud track is lowered to the target")
	check(TrackLevel.gain_for(-60.0, -40.0) == TrackLevel.MAX_GAIN_DB, "the boost is capped")
	check(TrackLevel.gain_for(0.0, 0.0) == TrackLevel.MIN_GAIN_DB, "the cut is capped")
	check(is_equal_approx(TrackLevel.gain_for(-30.0, -3.0), 2.0), "a boost never lifts the peak past the ceiling")
	var silent_energy: float = pow(db_to_linear(TrackLevel.SILENCE_DB - 10.0), 2.0)
	var loud_energy: float = pow(db_to_linear(-20.0), 2.0)
	var energies: PackedFloat32Array = PackedFloat32Array([silent_energy, silent_energy, silent_energy, loud_energy, loud_energy])
	var level: Dictionary = TrackLevel.summarize(energies, 0.5, 0.2)
	check(is_equal_approx(level["lead_in"], 1.0), "the lead-in stops one window before the first sound (%.2f)" % level["lead_in"])
	check(absf(float(level["rms_db"]) + 20.0) < 0.01, "the silent windows do not count for the loudness")
	check(TrackLevel.summarize(PackedFloat32Array([silent_energy]), 0.5, 0.0) == TrackLevel.neutral(), "a silent track is left as it is")
	var long_silence: PackedFloat32Array = PackedFloat32Array()
	for i: int in 40:
		long_silence.append(silent_energy)
	long_silence.append(loud_energy)
	check(TrackLevel.summarize(long_silence, 0.5, 0.2)["lead_in"] == TrackLevel.MAX_LEAD_IN_SECONDS, "the lead-in never skips more than its cap")


func _check_measure() -> void:
	print("\n[GROUP] TrackLevel, generated buffers")
	var mix_rate: float = AudioServer.get_mix_rate()
	var quiet: Dictionary = TrackLevel.measure(_tone(22050, 1.5, 2.0, 0.25), mix_rate)
	check(absf(float(quiet["lead_in"]) - 1.5) < 0.15, "1.5 s of silence is skipped (%.3f s), at any sample rate" % quiet["lead_in"])
	# A sine of amplitude a has an RMS of a / sqrt(2).
	var expected_db: float = linear_to_db(0.25 / sqrt(2.0))
	check(absf(float(quiet["rms_db"]) - expected_db) < 0.5, "the loudness is the tone's RMS (%.2f dB)" % quiet["rms_db"])
	check(absf(float(quiet["gain_db"]) - (TrackLevel.TARGET_RMS_DB - expected_db)) < 0.5, "and the gain brings it to the target (%.2f dB)" % quiet["gain_db"])
	var loud: Dictionary = TrackLevel.measure(_tone(44100, 0.0, 2.0, 0.9), mix_rate)
	check(float(loud["lead_in"]) == 0.0 and float(loud["gain_db"]) < -8.0, "a loud track from the first sample: no skip, a cut (%.2f dB)" % loud["gain_db"])
	var faint: Dictionary = TrackLevel.measure(_tone(44100, 0.0, 2.0, 0.02), mix_rate)
	check(float(faint["gain_db"]) == TrackLevel.MAX_GAIN_DB, "a faint track gets the largest boost")
	check(TrackLevel.measure(_tone(44100, 2.0, 0.0, 0.0), mix_rate) == TrackLevel.neutral(), "silence is left as it is")


## A relayed local clip (host side, no network): its url.
func _relay_url(deck: Deck, index: int) -> String:
	return deck.cards[index].url


func _check_cache() -> void:
	print("\n[GROUP] AudioDirector cache")
	AudioDirector.music_volume = 0.5
	var path: String = ProjectSettings.globalize_path(SCRATCH_DIR).path_join("a.mp3")
	Mp3Fixtures.write(path, Mp3Fixtures.tagged_song("T", "A", 400))
	var deck: Deck = Deck.new()
	for i: int in 5:
		var local: Card = Card.new()
		local.source = Card.SOURCE_LOCAL
		local.local_path = path
		local.artist = "A%d" % i
		local.title = "T%d" % i
		local.year = 1990 + i
		deck.cards.append(local)
	var match_deck: Deck = TrackRelay.begin_match(deck)
	var first: String = _relay_url(match_deck, 0)
	AudioDirector.prefetch(first)
	check(not AudioDirector.has_stream(), "a prefetch plays nothing")
	var start: int = Time.get_ticks_msec()
	while not AudioDirector.is_cached(first) and Time.get_ticks_msec() - start < 5000:
		await get_tree().process_frame
	check(AudioDirector.is_cached(first), "the prefetched clip is decoded and measured in RAM")
	AudioDirector.play_stream_url(first)
	check(AudioDirector.is_track_loaded() and AudioDirector.current_track_url == first, "playing a prefetched track switches to it at once")
	var answers: Array = []
	AudioDirector.notify_when_loaded(first, func(ok: bool) -> void: answers.append(ok))
	await get_tree().process_frame
	check(answers == [true], "a loaded track answers a ready request at once")

	# The gain rides on the volume setting of the stream and follows the setting.
	var base_db: float = linear_to_db(0.5 * AudioDirector.TRACK_GAIN_RATIO)
	AudioDirector._wanted.gain_db = 4.0
	AudioDirector.normalize_volume = true
	check(is_equal_approx(AudioDirector._player.volume_db, base_db + 4.0), "normalised, the player adds the track's gain to the volume")
	AudioDirector.normalize_volume = false
	check(is_equal_approx(AudioDirector._player.volume_db, base_db) and AudioDirector.get_track_gain_db() == 0.0, "off, the track plays at the volume setting alone")
	AudioDirector.normalize_volume = true
	AudioDirector.music_volume = 0.0
	AudioDirector.update_stream_volume()
	check(AudioDirector._player.volume_db <= -80.0, "a muted volume stays muted, whatever the gain")
	AudioDirector.music_volume = 0.5

	for i: int in range(1, 5):
		AudioDirector.prefetch(_relay_url(match_deck, i))
	check(AudioDirector._tracks.size() <= AudioDirector.CACHE_LIMIT and AudioDirector._tracks.has(first), "the cache stays bounded and keeps the track playing")
	AudioDirector.stop_stream()
	check(not AudioDirector.has_stream(), "stop plays nothing")

	var failed: Array = []
	var on_failed: Callable = func(url: String) -> void: failed.append(url)
	AudioDirector.stream_failed.connect(on_failed)
	var unknown: String = TrackRelay.SCHEME + "0000"
	var ready_answer: Array = []
	AudioDirector.play_stream_url(unknown)
	AudioDirector.notify_when_loaded(unknown, func(ok: bool) -> void: ready_answer.append(ok))
	start = Time.get_ticks_msec()
	while failed.is_empty() and Time.get_ticks_msec() - start < 2000:
		await get_tree().process_frame
	check(failed == [unknown] and not AudioDirector.has_stream(), "a track that cannot load stops and says so")
	check(ready_answer == [false], "and answers a ready request with a failure")
	check(not AudioDirector._tracks.has(unknown), "a failed track leaves the cache, so a later request tries again")
	AudioDirector.stream_failed.disconnect(on_failed)
	answers.clear()
	AudioDirector.notify_when_loaded("", func(ok: bool) -> void: answers.append(ok))
	await get_tree().process_frame
	check(answers == [true], "an empty url has nothing to wait for")
	TrackRelay.end_match()


func _check_setting() -> void:
	print("\n[GROUP] Normalizza volume")
	check(SettingsManager.normalize_volume and AudioDirector.normalize_volume, "on by default")
	var modal: SettingsModal = (load("res://scenes/overlays/SettingsModal.tscn") as PackedScene).instantiate() as SettingsModal
	add_child(modal)
	check(modal.normalize_check != null and modal.normalize_check.button_pressed, "the settings show it on")
	modal.normalize_check.button_pressed = false
	check(not SettingsManager.normalize_volume and not AudioDirector.normalize_volume, "turning it off applies at once")
	modal._on_cancel_pressed()
	check(SettingsManager.normalize_volume and AudioDirector.normalize_volume, "ESC / ANNULLA puts it back")
	modal.queue_free()
