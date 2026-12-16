extends Node

## The clip of a local song a match plays (docs/LOCAL_MUSIC_PLAN.md, Phase 3): the window
## `ClipPicker` chooses, the cut of `Mp3File.cut` (frames only, no tag), and the host side of
## `TrackRelay` without a network: the public match card, per-match tokens, solo fetches and
## `AudioDirector` / `ArtCache` on a `relay://` url. The two-process transfer is
## `test_track_relay`.
##
## The MP3s are synthesised (tests/mp3_fixtures.gd); the scratch folder under user:// is removed.
##
## Run: godot --headless --path godot res://tests/test_mp3_clip.tscn

const Mp3Fixtures := preload("res://tests/mp3_fixtures.gd")
const SCRATCH_DIR: String = "user://test_mp3_clip"
const TITLE: String = "Titolo Nascosto"
const ARTIST: String = "Artista Nascosto"

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	AudioDirector.music_volume = 0.0
	_test_profile()
	_test_window()
	_test_cut()
	await _test_match_deck()
	await _test_timeline()
	await _test_clip_modal()
	print("MP3 CLIP TEST RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _profile(clip: float, jitter: float, manual: float) -> LocalClipProfile:
	var p: LocalClipProfile = LocalClipProfile.new()
	p.clip_seconds = clip
	p.jitter_seconds = jitter
	p.manual_jitter_seconds = manual
	return p


func _test_profile() -> void:
	print("\n[GROUP] clip profile")
	var shipped: LocalClipProfile = TrackRelay.CLIP_PROFILE
	check(shipped != null and shipped.resource_path == "res://data/local_music/default_clip.tres", "the relay plays the shipped profile")
	check(shipped.clip_seconds >= 30.0 and shipped.clip_seconds <= 45.0, "the clip is 30-45 s")
	check(shipped.jitter_seconds >= 15.0 and shipped.jitter_seconds <= 30.0, "the automatic offset is 15-30 s")


func _test_window() -> void:
	print("\n[GROUP] window")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var p: LocalClipProfile = _profile(30.0, 20.0, 0.0)
	var song: int = 240000
	var middle: int = (song - 30000) / 2
	var starts: Dictionary = {}
	var inside: bool = true
	for i in 200:
		var w: Dictionary = ClipPicker.window(song, -1, p, rng)
		inside = inside and int(w.length_ms) == 30000 and absi(int(w.start_ms) - middle) <= 20000
		starts[int(w.start_ms)] = true
	check(inside, "the automatic window is the clip length, within the offset of the middle")
	check(starts.size() > 100, "each draw moves it")
	var short_song: Dictionary = ClipPicker.window(40000, -1, p, rng)
	check(int(short_song.start_ms) >= 0 and int(short_song.start_ms) + int(short_song.length_ms) <= 40000, "the window stays inside a short song")
	var tiny: Dictionary = ClipPicker.window(20000, -1, p, rng)
	check(int(tiny.start_ms) == 0 and int(tiny.length_ms) == 20000, "a song shorter than the clip plays whole")
	check(int(ClipPicker.window(song, 60000, p, rng).start_ms) == 60000, "a hand-placed start is kept")
	check(int(ClipPicker.window(song, 235000, p, rng).start_ms) == song - 30000, "a hand-placed start near the end is clamped")
	var wobbly: LocalClipProfile = _profile(30.0, 20.0, 5.0)
	var manual_ok: bool = true
	for i in 50:
		manual_ok = manual_ok and absi(int(ClipPicker.window(song, 60000, wobbly, rng).start_ms) - 60000) <= 5000
	check(manual_ok, "the hand-placed jitter stays in its range")
	check(int(ClipPicker.window(song, -1, _profile(45.0, 15.0, 0.0), rng).length_ms) == 45000, "the clip length follows the profile")
	check(ClipPicker.intro_window(song, p) == {"start_ms": 0, "length_ms": 30000} and int(ClipPicker.intro_window(20000, p).length_ms) == 20000, "the intro window starts at 0:00 (Intro Flash)")
	TrackRelay.clips_from_start = true
	TrackRelay.begin_match(Deck.new())
	check(not TrackRelay.clips_from_start, "every new match plays the middle clips again")


func _test_cut() -> void:
	print("\n[GROUP] cut")
	var song: PackedByteArray = Mp3Fixtures.tagged_song(TITLE, ARTIST, 1000)
	var mp3: Mp3File = Mp3File.parse(song)
	check(mp3.valid and mp3.frame_offsets.size() == 1000, "the tagged song parses (Xing frame not counted)")
	var clip: PackedByteArray = Mp3File.cut(song, mp3, 5000, 10000)
	var frame: int = Mp3Fixtures.frame().size()
	var frame_ms: float = Mp3Fixtures.SPF * 1000.0 / Mp3Fixtures.RATE
	check(clip.size() == ceili(10000.0 / frame_ms) * frame, "the clip is whole frames covering the window")
	check(clip[0] == 0xFF and (clip[1] & 0xE0) == 0xE0, "it starts on a frame header")
	var markers: Array[String] = [TITLE, ARTIST, "ID3", "TAG", "APETAGEX", "Xing", "Info", "image/png", "1984"]
	var found: Array[String] = []
	for marker in markers:
		if _contains(clip, marker.to_utf8_buffer()):
			found.append(marker)
	check(found.is_empty(), "no tag, cover or info frame is left (found: %s)" % [found])
	var stream: AudioStreamMP3 = AudioStreamMP3.new()
	stream.data = clip
	check(absf(stream.get_length() - 10.0) < 0.05, "the clip loads as a 10 s AudioStreamMP3 (%.3f)" % stream.get_length())
	check(Mp3File.cut(song, mp3, 25000, 10000).size() == (1000 - floori(25000.0 / frame_ms)) * frame, "a window past the end stops at the last frame")
	check(Mp3File.cut(song, Mp3File.new(), 0, 1000).is_empty(), "an unparsed file gives no clip")
	var whole: PackedByteArray = TrackRelay.cut_clip(song, -1, _profile(30.0, 20.0, 0.0), RandomNumberGenerator.new())
	check(whole.size() == 1000 * frame, "a song shorter than the clip is relayed whole, without its tags")


func _test_match_deck() -> void:
	print("\n[GROUP] match deck and solo fetch")
	var root: String = ProjectSettings.globalize_path(SCRATCH_DIR)
	var path: String = root.path_join("song.mp3")
	Mp3Fixtures.write(path, Mp3Fixtures.tagged_song(TITLE, ARTIST, 1500))
	var local: Card = Card.new()
	local.source = Card.SOURCE_LOCAL
	local.local_path = path
	local.artist = ARTIST
	local.title = TITLE
	local.year = 1984
	local.isrc = "ITXX08400001"
	local.tag_year = 1990
	local.art_url = ArtCache.store_local_art(Mp3Fixtures.png())
	var itunes: Card = Card.from_dict({"artist": "A", "title": "B", "year": 1970, "url": "http://example.com/b.m4a"})
	var gone: Card = local.duplicate_full()
	gone.title = "Gone"
	gone.local_path = root.path_join("nope.mp3")
	var deck: Deck = Deck.new()
	deck.name = "Locale"
	deck.cards.assign([local, itunes, gone])

	var first: Deck = TrackRelay.begin_match(deck)
	var match_deck: Deck = TrackRelay.begin_match(deck)
	check(match_deck.name == "Locale" and match_deck.cards.size() == 2, "a missing file is left out of the match")
	var public: Card = match_deck.cards[0]
	check(match_deck.cards[1] == itunes, "an iTunes card is untouched")
	check(TrackRelay.is_relay_url(public.url) and TrackRelay.is_relay_url(public.art_url) and public.url != public.art_url, "a local card gets relay urls for its clip and cover")
	check(public.url != first.cards[0].url, "every match mints new tokens")
	check(public.to_dict().keys() == ["year", "artist", "title", "url", "artUrl"] and public.local_path.is_empty() and not public.is_local(), "the match card has the public fields only")
	check(deck.cards[0] == local and local.local_path == path, "the saved deck is not changed")

	var clip: PackedByteArray = await TrackRelay.fetch(public.url)
	check(not clip.is_empty() and not _contains(clip, TITLE.to_utf8_buffer()), "the host fetches its own clip without a network")
	check((await TrackRelay.fetch(first.cards[0].url)).is_empty(), "a token of the previous match is gone")
	check(await TrackRelay.fetch(public.art_url) == Mp3Fixtures.png(), "the host fetches its own cover")
	var textures: Array = []
	ArtCache.load_art_async(public.art_url, func(tex: Texture2D) -> void: textures.append(tex))
	await get_tree().process_frame
	check(textures.size() == 1 and textures[0] != null, "ArtCache shows a relay cover")

	AudioDirector.play_stream_url(public.url)
	# The clip is measured on a thread (TrackLevel) before it plays.
	if not AudioDirector.is_track_loaded():
		await AudioDirector.stream_started
	check(AudioDirector.current_track_url == public.url and absf(AudioDirector.get_track_length() - TrackRelay.CLIP_PROFILE.clip_seconds) < 0.1, "AudioDirector plays a relay url as a %d s clip" % TrackRelay.CLIP_PROFILE.clip_seconds)
	AudioDirector.seek(10.0)
	check(AudioDirector.get_track_length() > 0.0, "seeking a relayed clip keeps it")
	AudioDirector.stop_stream()

	var moved: Card = local.duplicate_full()
	moved.local_path = root.path_join("old/song.mp3")
	SongLibrary.songs[local.song_key] = local
	var relinked: Deck = TrackRelay.begin_match(_deck_of(moved))
	check(relinked.cards.size() == 1, "a moved file is found through the library")
	SongLibrary.songs.erase(local.song_key)

	TrackRelay.end_match()
	check((await TrackRelay.fetch(public.url)).is_empty() and not ArtCache.has_art(public.art_url), "the end of the match forgets tokens and relayed covers")
	_remove_tree(root)


func _test_timeline() -> void:
	print("\n[GROUP] clip timeline")
	var timeline: ClipTimeline = (load("res://scenes/ui/components/ClipTimeline.tscn") as PackedScene).instantiate() as ClipTimeline
	add_child(timeline)
	timeline.size = Vector2(1000, 56)
	await get_tree().process_frame
	timeline.setup(240000, 105400, 30000, 20000)
	check(timeline.get_window_start() == 105000, "the window snaps to whole seconds")
	check(timeline.time_at(500.0) == 120000 and timeline.time_at(-10.0) == 0, "a point of the bar is a time of the song")
	var moves: Array[int] = []
	timeline.window_moved.connect(func(start_ms: int) -> void: moves.append(start_ms))
	timeline._gui_input(_mouse_button(600.0, true))
	check(moves == [129000], "a click outside the window centres it there")
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = Vector2(1000.0, 20.0)
	timeline._gui_input(motion)
	check(timeline.get_window_start() == 210000, "dragging past the end keeps the window inside the song")
	timeline._gui_input(_mouse_button(1000.0, false))
	timeline._gui_input(motion)
	check(moves.size() == 2, "after the release, moving the mouse does nothing")
	timeline._gui_input(_action(&"ui_left"))
	check(timeline.get_window_start() == 209000 and moves.back() == 209000, "the left arrow moves it back one second")
	timeline.set_window_start(0)
	timeline._gui_input(_action(&"ui_left"))
	check(timeline.get_window_start() == 0 and moves.size() == 3, "it cannot leave the start of the song")
	timeline.set_playhead(110000)
	check(timeline._playhead_ms == 110000, "the playhead is shown")
	check(timeline.get_theme_color(&"window", ClipTimeline.THEME_TYPE) != Color.BLACK, "its colours come from the theme")
	timeline.queue_free()


func _test_clip_modal() -> void:
	print("\n[GROUP] clip modal and row chip")
	var root: String = ProjectSettings.globalize_path(SCRATCH_DIR)
	var path: String = root.path_join("modal.mp3")
	Mp3Fixtures.write(path, Mp3Fixtures.tagged_song(TITLE, ARTIST, 2000))
	var local: Card = Card.new()
	local.source = Card.SOURCE_LOCAL
	local.local_path = path
	local.artist = ARTIST
	local.title = TITLE
	local.year = 1984
	local.duration_ms = 1000 # a wrong estimate: the modal measures the file
	var chosen: Array = []
	var modal: ClipEditModal = ClipEditModal.edit(local, func(card: Card, start_ms: int) -> void: chosen.append([card, start_ms]))
	if not modal.is_inside_tree():
		add_child(modal) # no modal layer in a bare test scene
	await get_tree().process_frame
	var song_ms: int = 2000 * Mp3Fixtures.SPF * 1000 / Mp3Fixtures.RATE
	check(absi(modal._duration_ms - song_ms) <= 30, "the modal measures the song from the file (%d ms)" % modal._duration_ms)
	check(modal._timeline.get_window_start() == modal._timeline.clamp_start(ClipPicker.automatic_start(modal._duration_ms, TrackRelay.CLIP_PROFILE)), "an automatic clip is shown around the middle")
	check(modal._auto_btn.disabled and modal._hint_lbl.text.contains("%d" % roundi(TrackRelay.CLIP_PROFILE.jitter_seconds)), "AUTOMATICO is already on, and the hint says how far it moves")
	modal._on_window_moved(20000)
	check(not modal._auto_btn.disabled and modal._range_lbl.text.begins_with(tr("DB_CLIP_RANGE").split("%")[0]), "moving the window makes it hand-placed")
	modal._on_listen_pressed()
	check(AudioDirector.current_track_url == path and modal._listen_btn.text == tr("DB_CLIP_STOP"), "ASCOLTA plays the file")
	modal._on_listen_pressed()
	check(not AudioDirector.has_stream() and modal._listen_btn.text == tr("DB_CLIP_LISTEN"), "FERMA stops it")
	modal._on_confirm_pressed()
	check(chosen.size() == 1 and chosen[0][0] == local and chosen[0][1] == 20000, "CONFERMA hands the start back")
	await get_tree().process_frame

	var row: TrackRow = TrackRow.create(TrackRow.Mode.DECK)
	add_child(row)
	await get_tree().process_frame
	row.setup(local)
	check(row._clip_chip.visible and row._clip_chip.modulate.a == 1.0 and row._clip_text.text == tr("DB_CLIP_AUTO_SHORT"), "a local deck row shows AUTO")
	row.setup(local.with_clip_start(105000))
	check(row._clip_text.text == "1:45" and row._clip_chip.theme_type_variation == &"YearChipFixed", "a placed clip shows its start, in the hand-set look")
	row.setup(Card.from_dict({"artist": "A", "title": "B", "year": 1970, "url": "http://example.com/b.m4a"}))
	check(row._clip_chip.visible and row._clip_chip.modulate.a == 0.0 and row._clip_chip.mouse_filter == Control.MOUSE_FILTER_IGNORE, "an iTunes row keeps the slot but shows and takes nothing")
	var pressed: Array = []
	row.clip_pressed.connect(func(c: Card) -> void: pressed.append(c))
	row.setup(local)
	row._on_clip_chip_gui_input(_mouse_button(5.0, true))
	check(pressed == [local], "clicking the chip asks for the clip modal")
	row.queue_free()
	_remove_tree(root)


func _mouse_button(x: float, pressed: bool) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = Vector2(x, 20.0)
	return event


func _action(action: StringName) -> InputEventAction:
	var event: InputEventAction = InputEventAction.new()
	event.action = action
	event.pressed = true
	return event


func _deck_of(card: Card) -> Deck:
	var deck: Deck = Deck.new()
	deck.cards.append(card)
	return deck


static func _contains(haystack: PackedByteArray, needle: PackedByteArray) -> bool:
	var at: int = haystack.find(needle[0])
	while at >= 0 and at + needle.size() <= haystack.size():
		if haystack.slice(at, at + needle.size()) == needle:
			return true
		at = haystack.find(needle[0], at + 1)
	return false


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file_name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)
