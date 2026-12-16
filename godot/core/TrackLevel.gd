class_name TrackLevel
extends RefCounted

## How loud a decoded track is and where its sound starts, measured once in RAM right after the
## decode (docs/ARCHITECTURE.md §2 "Audio Streaming"). Pure: an AudioStream in, numbers out; it
## reads the stream through a playback of its own and writes nothing anywhere. `AudioDirector`
## runs it on its decode thread.
##
## - `gain_db` brings the track to `TARGET_RMS_DB` (loudness normalisation, GAME_AUDIT §4.2). It is
##   clamped to `MIN_GAIN_DB`..`MAX_GAIN_DB`, and a boost never lifts the loudest peak past
##   `PEAK_CEILING_DB`.
## - `lead_in` is the silence before the first sound, in seconds. Intro Flash starts its fragments
##   there (GAME_AUDIT §3.9).
##
## These are measurement constants of the audio pipeline, not the feel of an animation, so they
## are not `JuiceProfile` fields.

## One analysis window, in output frames (about 46 ms at 44.1 kHz).
const WINDOW_FRAMES: int = 2048
## Every n-th frame of a window is read: enough for a level, at a quarter of the work.
const FRAME_STRIDE: int = 4
## Only the start of a track is measured: a preview or a match clip is 30 s, and a whole local
## song played in the deck builder does not need more to know its level.
const MAX_SECONDS: float = 45.0
## A window quieter than this (RMS, dBFS) is silence: it does not count for the loudness, and the
## lead-in lasts until the first window above it.
const SILENCE_DB: float = -45.0
## The level every track is brought to. Roughly what streaming services aim for (-14 LUFS).
const TARGET_RMS_DB: float = -14.0
const MIN_GAIN_DB: float = -12.0
const MAX_GAIN_DB: float = 6.0
const PEAK_CEILING_DB: float = -1.0
## The lead-in never skips more than this, however quiet the start is.
const MAX_LEAD_IN_SECONDS: float = 8.0
## The level of an empty or unreadable buffer.
const FLOOR_DB: float = -80.0


## {"gain_db", "lead_in", "rms_db", "peak_db"} of `stream`. `mix_rate` is the rate a playback
## mixes at (`AudioServer.get_mix_rate()`, read on the main thread by the caller).
static func measure(stream: AudioStream, mix_rate: float) -> Dictionary:
	if stream == null or mix_rate <= 0.0:
		return neutral()
	var probe: AudioStream = _without_loop(stream)
	var playback: AudioStreamPlayback = probe.instantiate_playback()
	if playback == null:
		return neutral()
	playback.start(0.0)
	var energies: PackedFloat32Array = PackedFloat32Array()
	var peak: float = 0.0
	var max_windows: int = ceili(MAX_SECONDS * mix_rate / float(WINDOW_FRAMES))
	while energies.size() < max_windows:
		var frames: PackedVector2Array = playback.mix_audio(1.0, WINDOW_FRAMES)
		if frames.is_empty():
			break
		var sum: float = 0.0
		var count: int = 0
		for i: int in range(0, frames.size(), FRAME_STRIDE):
			var frame: Vector2 = frames[i]
			sum += (frame.x * frame.x + frame.y * frame.y) * 0.5
			count += 1
			peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
		energies.append(sum / float(count))
		if frames.size() < WINDOW_FRAMES or not playback.is_playing():
			break
	playback.stop()
	return summarize(energies, float(WINDOW_FRAMES) / mix_rate, peak)


## The numbers of `measure` from the mean square of each window (`window_seconds` long) and the
## loudest sample (linear, 0..1). Pure, so a test can feed it a made-up track.
static func summarize(energies: PackedFloat32Array, window_seconds: float, peak: float) -> Dictionary:
	var silence: float = pow(db_to_linear(SILENCE_DB), 2.0)
	var first_sound: int = -1
	var loud_sum: float = 0.0
	var loud_windows: int = 0
	for i: int in energies.size():
		if energies[i] < silence:
			continue
		if first_sound < 0:
			first_sound = i
		loud_sum += energies[i]
		loud_windows += 1
	var peak_db: float = linear_to_db(peak) if peak > 0.0 else FLOOR_DB
	if loud_windows == 0:
		var quiet: Dictionary = neutral()
		quiet["peak_db"] = peak_db
		return quiet
	var rms_db: float = 10.0 * log(loud_sum / float(loud_windows)) / log(10.0)
	# One window of margin, so the onset of the first sound is not cut.
	var lead_in: float = clampf(float(first_sound - 1) * window_seconds, 0.0, MAX_LEAD_IN_SECONDS)
	return {"gain_db": gain_for(rms_db, peak_db), "lead_in": lead_in, "rms_db": rms_db, "peak_db": peak_db}


## The gain that brings a track of level `rms_db` to the target, clamped, and never pushing its
## peak (`peak_db`) over the ceiling.
static func gain_for(rms_db: float, peak_db: float) -> float:
	var gain: float = clampf(TARGET_RMS_DB - rms_db, MIN_GAIN_DB, MAX_GAIN_DB)
	if gain > 0.0:
		gain = minf(gain, maxf(0.0, PEAK_CEILING_DB - peak_db))
	return gain


## What a track gets when it cannot be measured: no change, no skip.
static func neutral() -> Dictionary:
	return {"gain_db": 0.0, "lead_in": 0.0, "rms_db": FLOOR_DB, "peak_db": FLOOR_DB}


## A copy that plays once and stops, so the measure reaches an end. The data is shared, not copied.
static func _without_loop(stream: AudioStream) -> AudioStream:
	var copy: AudioStream = stream.duplicate() as AudioStream
	if copy is AudioStreamWAV:
		(copy as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
	elif copy is AudioStreamMP3:
		(copy as AudioStreamMP3).loop = false
	elif copy is AudioStreamOggVorbis:
		(copy as AudioStreamOggVorbis).loop = false
	return copy
