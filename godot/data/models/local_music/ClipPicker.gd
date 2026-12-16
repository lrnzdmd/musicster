class_name ClipPicker
extends RefCounted

## The window of a local song a match plays (docs/LOCAL_MUSIC_PLAN.md, Phase 3). Pure: the song
## length, the card's hand-placed start and a `LocalClipProfile` in, a window out.
##
## The automatic window sits around the middle of the song, where the chorus usually is, moved
## by a random offset so the same card does not always play the same seconds. A hand-placed
## start (`Card.clip_start_ms`) replaces the middle. The window always stays inside the song.


## {"start_ms", "length_ms"} for a song of `duration_ms`. `clip_start_ms` is -1 for the automatic
## window. `rng` draws the offset (seeded by a test).
static func window(duration_ms: int, clip_start_ms: int, profile: LocalClipProfile, rng: RandomNumberGenerator) -> Dictionary:
	var length_ms: int = clip_length_ms(profile)
	if duration_ms <= length_ms:
		return {"start_ms": 0, "length_ms": maxi(duration_ms, 0)}
	var start_ms: int
	if clip_start_ms >= 0:
		start_ms = clip_start_ms + _offset_ms(profile.manual_jitter_seconds, rng)
	else:
		start_ms = automatic_start(duration_ms, profile) + _offset_ms(profile.jitter_seconds, rng)
	return {"start_ms": clampi(start_ms, 0, duration_ms - length_ms), "length_ms": length_ms}


## The window of a mode that plays the song's real intro (Intro Flash): from 0:00, no offset.
static func intro_window(duration_ms: int, profile: LocalClipProfile) -> Dictionary:
	return {"start_ms": 0, "length_ms": mini(clip_length_ms(profile), maxi(duration_ms, 0))}


## Where the automatic window starts before its random offset: centred on the middle of the song.
static func automatic_start(duration_ms: int, profile: LocalClipProfile) -> int:
	@warning_ignore("integer_division")
	return maxi(duration_ms - clip_length_ms(profile), 0) / 2


static func clip_length_ms(profile: LocalClipProfile) -> int:
	return roundi(profile.clip_seconds * 1000.0)


## How far the random offset of a window can move it either way: the automatic one, or one placed
## by hand (`clip_start_ms` >= 0).
static func reach_ms(clip_start_ms: int, profile: LocalClipProfile) -> int:
	return roundi((profile.manual_jitter_seconds if clip_start_ms >= 0 else profile.jitter_seconds) * 1000.0)


static func _offset_ms(jitter_seconds: float, rng: RandomNumberGenerator) -> int:
	if jitter_seconds <= 0.0:
		return 0
	return roundi(rng.randf_range(-jitter_seconds, jitter_seconds) * 1000.0)
