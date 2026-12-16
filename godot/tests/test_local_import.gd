extends Node

## Importing the players' own MP3s (docs/LOCAL_MUSIC_PLAN.md, Phase 1): the file-name fallback,
## the ID3 tag reader, the MP3 frame walker, the folder scan, the new `Card` fields, the
## local-wins duplicate rule in the library and the deck, and the missing-file rules.
##
## The MP3s are synthesised here (silent Layer III frames with hand-built tags), so the suite
## needs no audio fixture and no licence. The scan writes only to a scratch folder under user://,
## which it removes; nothing here writes the song library file (`decks/library.json` is tracked).
##
## Run: godot --headless --path godot res://tests/test_local_import.tscn

const SCRATCH_DIR: String = "user://test_local_import"

const Mp3Fixtures := preload("res://tests/mp3_fixtures.gd")

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	# No network and no year cache: the scan must give the tag years whatever the developer looked up.
	MusicBrainzClient.enabled = false
	_test_file_names()
	_test_id3v23()
	_test_id3v24()
	_test_id3v1_only()
	_test_cbr()
	_test_vbr()
	_test_trailer_and_junk()
	_test_playable_stream()
	await _test_scan()
	_test_card_fields()
	_test_library_merge()
	_test_draft_upgrade()
	_test_missing_files()
	await _test_builder_rows()
	await _test_described_files()
	print("LOCAL IMPORT TEST RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


# --- cards ---

func _local_card(artist: String, title: String, year: int, path: String) -> Card:
	var c: Card = Card.new()
	c.source = Card.SOURCE_LOCAL
	c.artist = artist
	c.title = title
	c.year = year
	c.local_path = path
	return c


func _itunes_card(artist: String, title: String, year: int) -> Card:
	return Card.from_dict({"artist": artist, "title": title, "year": year, "url": "http://example.com/%s.m4a" % title.to_snake_case()})


# --- tests ---

func _test_file_names() -> void:
	print("\n[GROUP] file-name fallback")
	var a: Dictionary = TrackLineParser.from_file_name("C:/Music/Queen/01 - Queen - Bohemian Rhapsody.mp3")
	check(a.artist == "Queen" and a.title == "Bohemian Rhapsody", "a leading track number is dropped")
	var b: Dictionary = TrackLineParser.from_file_name("/m/50 Cent - In da Club.mp3")
	check(b.artist == "50 Cent" and b.title == "In da Club", "a number without a separator is part of the artist")
	var c: Dictionary = TrackLineParser.from_file_name("/m/Lucio Battisti/03 Emozioni.mp3")
	check(c.artist == "Lucio Battisti" and c.title == "Emozioni", "a name with no dash takes the artist from its folder")
	var d: Dictionary = TrackLineParser.from_file_name("/m/a-ha_-_Take_On_Me_-_1985.mp3")
	check(d.artist == "a-ha" and d.title == "Take On Me" and d.year == 1985, "underscores are spaces and a trailing year is read")


func _test_id3v23() -> void:
	print("\n[GROUP] ID3v2.3")
	var png: PackedByteArray = Mp3Fixtures.png()
	var head: PackedByteArray = Mp3Fixtures.id3v2(3, [
		["TIT2", Mp3Fixtures.utf16_bom("Perché no")],
		["TPE1", Mp3Fixtures.latin1("Lucio Battisti")],
		["TYER", Mp3Fixtures.latin1("1997")],
		["TORY", Mp3Fixtures.latin1("1971")],
		["TSRC", Mp3Fixtures.latin1("itb007100123")],
		["APIC", Mp3Fixtures.picture(PackedByteArray([1, 2, 3]), 0)],
		["APIC", Mp3Fixtures.picture(png, AudioTagReader.PICTURE_FRONT_COVER)],
	])
	head.append_array(Mp3Fixtures.frames(4))
	var tags: Dictionary = AudioTagReader.read(head)
	check(tags.title == "Perché no", "a UTF-16 title with a BOM is read")
	check(tags.artist == "Lucio Battisti", "a Latin-1 artist is read")
	check(tags.year == 1997 and tags.original_year == 1971, "the year and the original year are read apart")
	check(tags.isrc == "ITB007100123", "the ISRC is read, upper-case")
	check(tags.cover == png and tags.cover_mime == "image/png", "the front cover wins over another picture")


func _test_id3v24() -> void:
	print("\n[GROUP] ID3v2.4")
	var head: PackedByteArray = Mp3Fixtures.id3v2(4, [
		["TIT2", Mp3Fixtures.utf8("Smells Like Teen Spirit")],
		["TPE1", Mp3Fixtures.utf8("Nirvana")],
		["TDRC", Mp3Fixtures.utf8("2011-09-26")],
		["TDOR", Mp3Fixtures.utf8("1991-09-10")],
	])
	var tags: Dictionary = AudioTagReader.read(head)
	check(tags.title == "Smells Like Teen Spirit" and tags.artist == "Nirvana", "UTF-8 text with synchsafe frame sizes is read")
	check(tags.year == 2011 and tags.original_year == 1991, "dates give their year")


func _test_id3v1_only() -> void:
	print("\n[GROUP] ID3v1 only and no tags")
	var tail: PackedByteArray = Mp3Fixtures.frames(2)
	tail.append_array(Mp3Fixtures.id3v1("Take On Me", "a-ha", "1985"))
	var tags: Dictionary = AudioTagReader.read(Mp3Fixtures.frames(2), tail)
	check(tags.title == "Take On Me" and tags.artist == "a-ha" and tags.year == 1985, "an ID3v1 tag is read from the tail")
	var none: Dictionary = AudioTagReader.read(Mp3Fixtures.frames(2), Mp3Fixtures.frames(2))
	check(str(none.title).is_empty() and str(none.artist).is_empty() and none.year == 0, "a file without tags gives empty fields")


func _test_cbr() -> void:
	print("\n[GROUP] constant bitrate")
	var bytes: PackedByteArray = Mp3Fixtures.id3v2(3, [["TIT2", Mp3Fixtures.latin1("x")]])
	var tag_size: int = bytes.size()
	bytes.append_array(Mp3Fixtures.frames(100))
	var exact: int = 100 * Mp3Fixtures.SPF * 1000 / Mp3Fixtures.RATE
	var probed: Mp3File = Mp3File.probe(bytes.slice(0, tag_size + 4096), bytes.size())
	check(probed.valid and probed.audio_start == tag_size, "the first frame is right after the ID3v2 tag")
	check(absi(probed.duration_ms - exact) <= exact / 100, "the head-only duration of a CBR file is within 1%% (%d vs %d ms)" % [probed.duration_ms, exact])
	var parsed: Mp3File = Mp3File.parse(bytes)
	check(parsed.frame_offsets.size() == 100 and parsed.duration_ms == exact, "the full walk counts every frame")
	check(parsed.sample_rate == Mp3Fixtures.RATE and parsed.channels == 2, "sample rate and channels come from the header")


func _test_vbr() -> void:
	print("\n[GROUP] variable bitrate")
	var bytes: PackedByteArray = Mp3Fixtures.xing_frame(60)
	bytes.append_array(Mp3Fixtures.frames(30, Mp3Fixtures.BR_128))
	bytes.append_array(Mp3Fixtures.frames(30, Mp3Fixtures.BR_192))
	var exact: int = 60 * Mp3Fixtures.SPF * 1000 / Mp3Fixtures.RATE
	var probed: Mp3File = Mp3File.probe(bytes.slice(0, 2048), bytes.size())
	check(probed.duration_ms == exact, "a Xing header gives the exact duration from the head alone")
	check(probed.info_frame_offset == 0 and probed.audio_start == Mp3Fixtures.frame().size(), "the Xing frame is not audio")
	var parsed: Mp3File = Mp3File.parse(bytes)
	check(parsed.frame_offsets.size() == 60 and parsed.frame_offsets[0] == Mp3Fixtures.frame().size(), "the walk indexes the audio frames, not the Xing one")
	var no_header: PackedByteArray = Mp3Fixtures.frames(30, Mp3Fixtures.BR_128)
	no_header.append_array(Mp3Fixtures.frames(30, Mp3Fixtures.BR_192))
	check(Mp3File.parse(no_header).duration_ms == exact, "a VBR file without a header is exact after the full walk")


func _test_trailer_and_junk() -> void:
	print("\n[GROUP] trailers and damaged files")
	var audio: PackedByteArray = Mp3Fixtures.frames(10)
	var ape: PackedByteArray = "APETAGEX".to_ascii_buffer()
	ape.resize(32)
	ape.encode_u32(12, 32) # tag size: the footer alone
	var bytes: PackedByteArray = audio.duplicate()
	bytes.append_array(ape)
	bytes.append_array(Mp3Fixtures.id3v1("t", "a", "1999"))
	var parsed: Mp3File = Mp3File.parse(bytes)
	check(parsed.audio_end == audio.size() and parsed.frame_offsets.size() == 10, "APE and ID3v1 trailers are not audio")
	var damaged: PackedByteArray = Mp3Fixtures.frames(5)
	damaged.append_array(PackedByteArray([1, 2, 3, 0xFF, 0x00, 9, 9]))
	damaged.append_array(Mp3Fixtures.frames(5))
	check(Mp3File.parse(damaged).frame_offsets.size() == 10, "the walk resyncs after a damaged stretch")
	var junk: PackedByteArray = PackedByteArray()
	for i in 4000:
		junk.append((i * 37) % 251)
	check(not Mp3File.parse(junk).valid, "bytes that are not an MP3 are refused")


func _test_playable_stream() -> void:
	print("\n[GROUP] Godot plays the synthetic frames")
	var stream: AudioStreamMP3 = AudioStreamMP3.new()
	var bytes: PackedByteArray = Mp3Fixtures.id3v2(3, [["TIT2", Mp3Fixtures.latin1("x")]])
	bytes.append_array(Mp3Fixtures.frames(100))
	stream.data = bytes
	check(stream.get_length() > 2.0, "AudioStreamMP3 accepts a tagged file of silent frames (%.2fs)" % stream.get_length())


func _test_scan() -> void:
	print("\n[GROUP] folder scan")
	var root: String = ProjectSettings.globalize_path(SCRATCH_DIR)
	_remove_tree(root)
	var tagged: PackedByteArray = Mp3Fixtures.id3v2(4, [["TIT2", Mp3Fixtures.utf8("Song A")], ["TPE1", Mp3Fixtures.utf8("Band A")], ["TDRC", Mp3Fixtures.utf8("1980")]])
	tagged.append_array(Mp3Fixtures.frames(40))
	Mp3Fixtures.write(root.path_join("a.mp3"), tagged)
	Mp3Fixtures.write(root.path_join("Band B/02 - Song B.MP3"), Mp3Fixtures.frames(40))
	Mp3Fixtures.write(root.path_join("broken.mp3"), "not audio at all".to_ascii_buffer())
	Mp3Fixtures.write(root.path_join("notes.txt"), "ignored".to_ascii_buffer())
	Mp3Fixtures.write(root.path_join(".hidden/c.mp3"), Mp3Fixtures.frames(40))

	check(LocalMusicLibrary.list_audio_files(root).size() == 3, "MP3s are found in subfolders, any case, hidden folders skipped")
	var progress: Array[int] = []
	var on_progress: Callable = func(current: int, _total: int, _name: String) -> void: progress.append(current)
	LocalMusicLibrary.scan_progress.connect(on_progress)
	check(LocalMusicLibrary.scan_folder(root), "a scan starts")
	check(not LocalMusicLibrary.scan_folder(root), "a second scan is refused while one runs")
	var result: Array = await LocalMusicLibrary.scan_completed
	LocalMusicLibrary.scan_progress.disconnect(on_progress)
	var cards: Array[Card] = result[0]
	var failed: Array[String] = result[1]
	check(cards.size() == 2 and failed.size() == 1 and failed[0].ends_with("broken.mp3"), "two files are read, the broken one is reported")
	check(progress.size() == 3 and progress[0] == 1 and progress[2] == 3, "progress reaches every file")
	var by_title: Dictionary = {}
	for c in cards:
		by_title[c.title] = c
	var a: Card = by_title.get("Song A")
	check(a != null and a.artist == "Band A" and a.year == 1980 and a.year_source == "tag" and a.tag_year == 1980, "the tags make the card")
	var b: Card = by_title.get("Song B")
	check(b != null and b.artist == "Band B" and b.year == 0 and b.year_source.is_empty(), "a tagless file is named after its file and folder")
	check(a != null and a.is_local() and a.local_path == root.path_join("a.mp3") and a.url.is_empty(), "a local card has a path and no url")
	var exact: int = 40 * Mp3Fixtures.SPF * 1000 / Mp3Fixtures.RATE
	check(a != null and absi(a.duration_ms - exact) <= exact / 100, "the duration is stored (the scan reads only the head: within 1%)")
	check(not LocalMusicLibrary.scan_folder(root.path_join("nope")), "a folder that does not exist is refused")
	_remove_tree(root)


## A file MusicBrainz did not know, described by the player: who may describe what, the modal, and
## a rescan that keeps the description. SongLibrary is touched in memory only (never saved).
func _test_described_files() -> void:
	print("\n[GROUP] files the player describes")
	var found: Card = _local_card("Queen", "Bohemian Rhapsody", 1975, "C:/m/br.mp3")
	found.year_source = YearResolver.SOURCE_MUSICBRAINZ
	var memo: Card = _local_card("Audio WhatsApp 2025", "07 - 06 ore 19.55.34", 0, "C:/m/memo.mp3")
	var row: TrackRow = TrackRow.create(TrackRow.Mode.LIBRARY)
	add_child(row)
	await get_tree().process_frame
	row.setup(memo)
	check(row._year_chip.mouse_filter == Control.MOUSE_FILTER_STOP, "a library row of an unknown file offers to describe it")
	row.setup(found)
	check(row._year_chip.mouse_filter == Control.MOUSE_FILTER_IGNORE, "a file MusicBrainz recognised is locked, in the library")
	row.mode = TrackRow.Mode.DECK
	row.setup(found)
	check(row._year_chip.mouse_filter == Control.MOUSE_FILTER_IGNORE, "and in the deck, even its year")
	row.setup(_itunes_card("ABBA", "Mamma Mia", 1975))
	check(row._year_chip.mouse_filter == Control.MOUSE_FILTER_STOP, "an iTunes card in the deck keeps its year correction")
	row.queue_free()

	var chosen: Array = []
	var modal: TrackInfoModal = TrackInfoModal.edit(memo, func(card: Card, artist: String, title: String, year: int) -> void: chosen.append([card, artist, title, year]))
	if not modal.is_inside_tree():
		add_child(modal) # no modal layer in a bare test scene
	await get_tree().process_frame
	check(modal._title_edit.text == memo.title and modal._file_lbl.text.contains("memo.mp3"), "the modal starts from the file's own title and names the file")
	modal._title_edit.text = "   "
	modal._on_submitted(2021)
	check(chosen.is_empty() and modal._hint_lbl.text == tr("DB_INFO_MISSING_FIELDS"), "an empty title is refused")
	modal._title_edit.text = " Nino il Merdaccione "
	modal._artist_edit.text = "Curtis Schiumetta"
	modal._on_submitted(2021)
	check(chosen.size() == 1 and chosen[0][0] == memo and chosen[0][1] == "Curtis Schiumetta" and chosen[0][2] == "Nino il Merdaccione" and chosen[0][3] == 2021, "SALVA hands back the title, artist and year")
	await get_tree().process_frame

	var root: String = ProjectSettings.globalize_path(SCRATCH_DIR)
	_remove_tree(root)
	var path: String = root.path_join("memo.mp3")
	Mp3Fixtures.write(path, Mp3Fixtures.frames(40))
	var described: Card = _local_card("x", "x", 0, path).with_info("Curtis Schiumetta", "Nino il Merdaccione", 2021)
	SongLibrary.songs[described.song_key] = described
	LocalMusicLibrary.scan_folder(root)
	var result: Array = await LocalMusicLibrary.scan_completed
	SongLibrary.songs.erase(described.song_key)
	var rescanned: Array[Card] = result[0]
	check(rescanned.size() == 1 and rescanned[0].title == "Nino il Merdaccione" and rescanned[0].artist == "Curtis Schiumetta" and rescanned[0].year == 2021, "a rescan gives the file back the player's description, not its file name")
	check(rescanned.size() == 1 and rescanned[0].year_source == YearResolver.SOURCE_USER and rescanned[0].info_editable(), "it stays the player's, and editable")
	_remove_tree(root)


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file_name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)


func _test_card_fields() -> void:
	print("\n[GROUP] card fields")
	var old: Card = Card.from_dict({"artist": "A", "title": "T", "year": 1990, "url": "http://x/t.m4a"})
	check(not old.is_local() and old.clip_start_ms == -1 and old.duration_ms == 0, "an old deck entry loads as an iTunes card")
	check(old.to_dict().keys() == ["year", "artist", "title", "url", "artUrl"], "an iTunes card writes the same keys as before")
	var local: Card = _local_card("A", "T", 1990, "C:/m/t.mp3")
	local.duration_ms = 200000
	local.clip_start_ms = 60000
	local.year_source = "tag"
	var back: Card = Card.from_dict(local.to_dict())
	check(back.is_local() and back.local_path == "C:/m/t.mp3" and back.duration_ms == 200000 and back.clip_start_ms == 60000 and back.year_source == "tag", "a local card survives to_dict/from_dict")
	var copy: Card = local.with_year(1975)
	check(copy.is_local() and copy.local_path == local.local_path and copy.clip_start_ms == 60000, "a year correction keeps the local fields")
	check(local.audio_ref() == "C:/m/t.mp3" and old.audio_ref() == "http://x/t.m4a", "the audio of a card is its file or its url")


func _test_library_merge() -> void:
	print("\n[GROUP] library: the local file wins")
	var itunes: Card = _itunes_card("Queen", "Bohemian Rhapsody", 1975)
	var local: Card = _local_card("Queen", "Bohemian Rhapsody", 1975, "C:/m/br.mp3")
	check(SongLibrary._merge(itunes, local) == local, "a local file replaces an iTunes preview")
	check(SongLibrary._merge(local, itunes) == local, "an iTunes preview does not replace a local file")
	var moved: Card = _local_card("Queen", "Bohemian Rhapsody", 1975, "D:/m/br.mp3")
	check(SongLibrary._merge(local, moved) == moved, "a rescanned file replaces the old path")
	var fixed: Card = _itunes_card("Queen", "Bohemian Rhapsody", 2011).with_year(1975)
	var tagged: Card = _local_card("Queen", "Bohemian Rhapsody", 2011, "C:/m/br.mp3")
	var merged: Card = SongLibrary._merge(fixed, tagged)
	check(merged.is_local() and merged.year == 1975 and merged.year_fixed, "a hand-corrected year survives the local file")
	var kept: Card = SongLibrary._merge(local.with_year(1974), itunes.with_year(1976))
	check(kept.is_local() and kept.year == 1974, "a local card's own corrected year wins")


func _test_draft_upgrade() -> void:
	print("\n[GROUP] deck: the local file replaces the iTunes card")
	var draft: DeckDraft = DeckDraft.new()
	var first: Card = _itunes_card("A", "One", 1970)
	draft.reset([first, _itunes_card("B", "Two", 1980).with_year(1979)] as Array[Card])
	var local_two: Card = _local_card("B", "Two", 1999, "C:/m/two.mp3")
	check(draft.upgrades(local_two) and not draft.upgrades(_itunes_card("B", "Two", 1980)), "only a local file upgrades an iTunes card")
	var added: int = draft.add_many([local_two, _local_card("C", "Three", 1990, "C:/m/three.mp3")] as Array[Card])
	check(added == 2 and draft.size() == 3, "an upgrade and a new song are one add")
	check(draft.cards[1].is_local() and draft.cards[1].year == 1979 and draft.cards[1].year_fixed, "the upgrade keeps the deck order and the corrected year")
	check(draft.cards[0] == first, "the other cards are untouched")
	draft.undo()
	check(draft.size() == 2 and not draft.cards[1].is_local(), "one undo step takes the whole add back")
	draft.redo()
	check(not draft.upgrades(local_two) and draft.add(local_two) == false, "a local card already in is not added again")


func _test_missing_files() -> void:
	print("\n[GROUP] missing files")
	var gone: Card = _local_card("A", "Gone", 1990, ProjectSettings.globalize_path("user://no_such_dir/gone.mp3"))
	check(gone.is_missing_file() and not gone.can_play(), "a local card whose file is gone is missing")
	check(not _itunes_card("A", "T", 1990).is_missing_file(), "an iTunes card is never missing")
	var deck: Deck = Deck.new()
	for i in Deck.MIN_PLAYABLE_CARDS - 1:
		deck.cards.append(_itunes_card("A", "Song %d" % i, 1980))
	deck.cards.append(gone)
	check(deck.cards.size() == Deck.MIN_PLAYABLE_CARDS and deck.playable_count() == Deck.MIN_PLAYABLE_CARDS - 1, "a missing file does not count")
	check(deck.is_under_construction() and deck.get_max_players_supported() == 0, "a deck short of playable cards is under construction")
	_test_cards_without_year()


## A card with no year (a local MP3 nobody recognised) is not playable, and the match deck drops
## it, so the builder's count and the match agree (docs/GAME_AUDIT.md §2.4).
func _test_cards_without_year() -> void:
	print("\n[GROUP] cards without a year")
	var no_year: Card = _itunes_card("A", "No Year", 0)
	check(not Deck.is_playable_card(no_year) and Deck.is_playable_card(_itunes_card("A", "T", 1990)), "a card with year 0 is not playable")
	var deck: Deck = Deck.new()
	for i in Deck.MIN_PLAYABLE_CARDS:
		deck.cards.append(_itunes_card("A", "Song %d" % i, 1980 + i))
	deck.cards.append(no_year)
	check(deck.playable_count() == Deck.MIN_PLAYABLE_CARDS, "a card with no year does not count towards playability")
	var path: String = "user://test_no_year_deck.json"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(deck.to_dict()))
	file.close()
	var previous: String = GameSession.selected_deck_path
	GameSession.selected_deck_path = path
	var match_deck: Deck = GameSession.load_match_deck()
	GameSession.selected_deck_path = previous
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check(match_deck.cards.size() == Deck.MIN_PLAYABLE_CARDS and match_deck.cards.all(func(c: Card) -> bool: return c.year > 0), "the match deck leaves the card with no year out")


func _test_builder_rows() -> void:
	print("\n[GROUP] deck builder rows")
	var builder: DeckBuilderModal = (load("res://scenes/overlays/DeckBuilderModal.tscn") as PackedScene).instantiate()
	OverlayManager.push_modal(builder)
	if not builder.is_inside_tree():
		add_child(builder) # no modal layer in a bare test scene
	await get_tree().process_frame
	await get_tree().process_frame
	check(builder.tab_local_btn.text == "DECKBUILDER_TAB_LOCAL" and not builder.local_view.visible, "the MY FILES tab exists and starts closed")
	builder.tab_local_btn.button_pressed = true
	builder._switch_tab(DeckBuilderModal.Tab.LOCAL)
	check(builder.local_view.visible and not builder.library_view.visible, "the tab opens its view")
	var gone: Card = _local_card("A", "Gone", 0, ProjectSettings.globalize_path("user://no_such_dir/gone.mp3"))
	var warning: String = builder._deck_row_warning(gone)
	check(warning.contains(tr("DB_WARN_MISSING_FILE")) and warning.contains(tr("DB_WARN_NO_YEAR")), "a missing file and a missing year are badged")
	builder.draft.add(_itunes_card("B", "Two", 1980))
	check(builder._can_add(_local_card("B", "Two", 1980, "C:/m/two.mp3")) and not builder._can_add(_itunes_card("B", "Two", 1980)), "a local row can replace the iTunes card of the deck")
	# An empty answer list: nothing reaches SongLibrary, so the tracked library file is not written.
	builder._local_scan_status = "SCAN"
	builder._on_local_years_checked([] as Array[Card], true, false)
	check(builder.local_status_label.text.contains(tr("DB_LOCAL_YEARS_OFFLINE")) and builder.local_pick_btn.visible and not builder.local_progress_bar.visible, "an unreachable MusicBrainz is said and the tab is ready again")
	builder._close_now()
	await get_tree().process_frame
