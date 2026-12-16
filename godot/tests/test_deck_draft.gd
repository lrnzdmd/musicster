extends Node

## The deck-builder overhaul (2026-10-18): the `DeckDraft` model, card helpers, library merge,
## `DecksManager` file rules, `DecadeChips`, and the builder flows that must ask before losing work.
## Nothing here writes the song library file (`decks/library.json` is tracked).
##
## Run: godot --headless --path godot res://tests/test_deck_draft.tscn

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	_test_card_helpers()
	_test_draft_edits()
	_test_draft_undo()
	_test_draft_years()
	_test_draft_clips()
	_test_library_merge()
	_test_random_selection()
	_test_decks_manager()
	await _test_decade_chips()
	await _test_builder_flows()
	print("DECK DRAFT TEST RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _card(artist: String, title: String, year: int) -> Card:
	return Card.from_dict({"artist": artist, "title": title, "year": year, "url": "http://example.com/%s.m4a" % title.to_snake_case()})


func _cards(count: int, year: int = 1980) -> Array[Card]:
	var list: Array[Card] = []
	for i in count:
		list.append(_card("Artist %d" % i, "Song %d" % i, year + i))
	return list


func _test_card_helpers() -> void:
	print("\n[GROUP] card helpers")
	check(_card("A", "T", 1987).decade == 1980 and _card("A", "T", 2020).decade == 2020, "decade rounds down to the decade start")
	check(_card("Queen", "Bohemian Rhapsody (Remastered 2011)", 2011).version_tag().to_lower() == "remastered", "a remaster is tagged")
	check(_card("Queen", "Love of My Life - Live", 1979).version_tag().to_lower() == "live", "a live version is tagged")
	check(_card("Queen", "Somebody to Love", 1976).version_tag().is_empty(), "a plain title has no tag")
	check(_card("A", "Olive Tree", 1990).version_tag().is_empty(), "the tag matches whole words only (Olive is not Live)")
	var fixed: Card = _card("A", "T", 2011).with_year(1975)
	check(fixed.year == 1975 and fixed.year_fixed, "with_year returns a corrected copy")
	var round_trip: Card = Card.from_dict(fixed.to_dict())
	check(round_trip.year_fixed and round_trip.year == 1975, "a corrected year survives to_dict/from_dict")
	check(not _card("A", "T", 1990).to_dict().has("yearFixed"), "an uncorrected card writes no yearFixed key")


func _test_draft_edits() -> void:
	print("\n[GROUP] draft edits")
	var draft: DeckDraft = DeckDraft.new()
	draft.reset(_cards(3))
	check(draft.size() == 3 and not draft.is_dirty(), "reset loads the saved state, not dirty")
	check(not draft.add(_card("Artist 0", "Song 0", 1980)), "the same song is never added twice")
	check(not draft.add(_card("ARTIST 0 ", "song 0", 1999)), "duplicates match case- and space-insensitively")
	check(draft.add(_card("New", "Tune", 1999)) and draft.is_dirty(), "a new song is added and dirties the deck")
	check(draft.add_many(_cards(5)) == 2 and draft.size() == 6, "add_many adds only the missing songs")
	check(draft.remove(_card("New", "Tune", 0)) and draft.size() == 5, "remove finds the song by key")
	var stats: Dictionary = draft.stats()
	check(int(stats.decades.get(1980, 0)) == 5 and int(stats.total) == 5, "stats count decades")
	draft.replace([_card("X", "1", 1960), _card("X", "1", 1961), _card("Y", "2", 1970)] as Array[Card])
	check(draft.size() == 2, "replace drops duplicates")
	draft.mark_saved()
	check(not draft.is_dirty(), "mark_saved clears dirty")


func _test_draft_undo() -> void:
	print("\n[GROUP] draft undo/redo")
	var draft: DeckDraft = DeckDraft.new()
	draft.reset(_cards(2))
	var emitted: Array[int] = [0]
	draft.changed.connect(func() -> void: emitted[0] += 1)
	draft.add_many(_cards(6))
	check(draft.size() == 6 and draft.can_undo(), "a multi-card add is one step")
	draft.undo()
	check(draft.size() == 2 and not draft.is_dirty(), "one undo walks back the whole add")
	draft.redo()
	check(draft.size() == 6, "redo replays it")
	draft.clear()
	check(draft.is_empty(), "clear empties the deck")
	draft.undo()
	check(draft.size() == 6 and draft.has(_card("Artist 5", "Song 5", 0)), "undo restores a cleared deck intact (snapshots are not aliased)")
	draft.undo()
	draft.redo()
	check(draft.size() == 6, "undo/redo/undo chains stay consistent")
	draft.add(_card("Z", "Z", 2000))
	check(not draft.can_redo(), "a new edit drops the redo history")
	# add_many, undo, redo, clear, undo, undo, redo, add
	check(emitted[0] == 8, "every edit, undo and redo emits changed (got %d)" % emitted[0])
	for i in DeckDraft.MAX_UNDO + 10:
		draft.add(_card("Bulk", "Song %d" % i, 1990))
	var undone: int = 0
	while draft.can_undo():
		draft.undo()
		undone += 1
	check(undone == DeckDraft.MAX_UNDO, "the undo history is capped at %d steps" % DeckDraft.MAX_UNDO)


func _test_draft_years() -> void:
	print("\n[GROUP] draft year corrections and refreshed previews")
	var draft: DeckDraft = DeckDraft.new()
	var original: Card = _card("Queen", "Bohemian Rhapsody (Remastered 2011)", 2011)
	draft.reset([original] as Array[Card])
	var fixed: Card = draft.set_year(original, 1975)
	check(fixed != null and draft.cards[0].year == 1975 and draft.cards[0].year_fixed, "set_year swaps in a corrected card")
	check(original.year == 2011 and not original.year_fixed, "the original card is not mutated")
	draft.undo()
	check(draft.cards[0].year == 2011, "undo restores the iTunes year")
	draft.redo()
	var fresh: Card = _card("Queen", "Bohemian Rhapsody (Remastered 2011)", 2011)
	fresh.url = "http://example.com/new-link.m4a"
	check(draft.refresh_cards([fresh] as Array[Card]) == 1, "refresh_cards swaps the card of the same song")
	check(draft.cards[0].url.ends_with("new-link.m4a") and draft.cards[0].year == 1975 and draft.cards[0].year_fixed,
		"a refreshed card keeps the hand-corrected year")


func _local(title: String, year: int, path: String) -> Card:
	var c: Card = _card("Band", title, year)
	c.source = Card.SOURCE_LOCAL
	c.local_path = path
	return c


func _test_draft_clips() -> void:
	print("\n[GROUP] clips placed by hand (local files)")
	var draft: DeckDraft = DeckDraft.new()
	var original: Card = _local("Song", 1980, "C:/m/song.mp3")
	draft.reset([original] as Array[Card])
	var placed: Card = draft.set_clip_start(original, 61000)
	check(placed != null and draft.cards[0].clip_start_ms == 61000 and original.clip_start_ms == -1, "set_clip_start swaps in a copy, the card itself is not mutated")
	check(draft.set_clip_start(draft.cards[0], 61000) == null and draft.can_undo(), "the same start again is no edit")
	draft.undo()
	check(draft.cards[0].clip_start_ms == -1 and not draft.is_dirty(), "one undo step takes the clip back")
	draft.redo()
	check(draft.set_clip_start(draft.cards[0], -1) != null and draft.cards[0].clip_start_ms == -1, "AUTOMATICO sets it back to -1")
	draft.undo()
	var rescanned: Card = _local("Song", 1975, "D:/m/song.mp3")
	check(draft.refresh_cards([rescanned] as Array[Card]) == 1 and draft.cards[0].local_path == "D:/m/song.mp3" and draft.cards[0].year == 1975, "a relinked or re-dated file is swapped in")
	check(draft.cards[0].clip_start_ms == 61000, "and keeps the clip placed by hand")
	var merged: Card = SongLibrary._merge(_local("Song", 1980, "C:/m/song.mp3").with_clip_start(30000), rescanned)
	check(merged.local_path == "D:/m/song.mp3" and merged.clip_start_ms == 30000, "the library keeps a hand-placed clip over a rescan")
	check(SongLibrary._merge(_card("Band", "Song", 1980), rescanned) == rescanned, "nothing changes when no clip was placed")
	check(Card.from_dict(placed.to_dict()).clip_start_ms == 61000 and not _local("Song", 1980, "x").to_dict().has("clipStartMs"), "the clip is saved only when placed")

	print("\n[GROUP] a file described by the player")
	var memo: Card = _local("07 - 06 ore 19.55.34", 0, "C:/m/memo.mp3")
	var other: Card = _local("Glorius", 2019, "C:/m/glorius.mp3")
	var described_draft: DeckDraft = DeckDraft.new()
	described_draft.reset([memo, other] as Array[Card])
	var described: Card = memo.with_info("Curtis Schiumetta", "Nino il Merdaccione", 2021)
	check(described_draft.replace_card(memo, described) and described_draft.cards[0] == described, "the described song takes the file's place")
	check(not described_draft.has(memo) and described_draft.has(described) and described_draft.size() == 2, "the deck knows it by its new title and artist")
	check(not described_draft.replace_card(described, described.with_info("Band", "Glorius", 2019)), "a description that is another song of the deck is refused")
	described_draft.undo()
	check(described_draft.cards[0] == memo, "one undo step brings the old card back")
	check(not described_draft.replace_card(_local("Absent", 1990, "x"), described), "a card that is not in the deck is not replaced")


func _test_library_merge() -> void:
	print("\n[GROUP] the library keeps hand-corrected years")
	var corrected: Card = _card("A", "Song", 2005).with_year(1971)
	var itunes: Card = _card("A", "Song", 2005)
	itunes.url = "http://example.com/fresh.m4a"
	var merged: Card = SongLibrary._merge(corrected, itunes)
	check(merged.year == 1971 and merged.year_fixed and merged.url.ends_with("fresh.m4a"), "fresher iTunes metadata keeps the corrected year")
	check(SongLibrary._merge(itunes, corrected) == corrected, "a correction replaces an iTunes year")
	check(SongLibrary._merge(null, itunes) == itunes, "a new song is taken as is")


func _test_random_selection() -> void:
	print("\n[GROUP] balanced random selection (in memory)")
	var saved: Dictionary = SongLibrary.songs.duplicate()
	SongLibrary.songs.clear()
	for decade: int in [1960, 1970, 1980, 1990]:
		for i in 10:
			var c: Card = _card("Band %d" % decade, "Hit %d" % i, decade + i)
			SongLibrary.songs[c.song_key] = c
	SongLibrary.refresh_indices()
	var counts: Dictionary = SongLibrary.decade_counts()
	check(int(counts.get(1980, 0)) == 10 and counts.size() == 4, "decade_counts reports each decade")
	var only_80s: Array[Card] = SongLibrary.get_random_balanced_selection(5, [1980] as Array[int])
	check(only_80s.size() == 5 and only_80s.all(func(c: Card) -> bool: return c.decade == 1980), "decades limit the selection")
	var exclude: Dictionary = {}
	for c: Card in SongLibrary.get_all_cards():
		if c.decade != 1990:
			exclude[c.song_key] = true
	var rest: Array[Card] = SongLibrary.get_random_balanced_selection(20, [] as Array[int], exclude)
	check(rest.size() == 10 and rest.all(func(c: Card) -> bool: return not exclude.has(c.song_key)), "excluded songs are never drawn")
	var spread: Array[Card] = SongLibrary.get_random_balanced_selection(8)
	var per_decade: Dictionary = {}
	for c: Card in spread:
		per_decade[c.decade] = int(per_decade.get(c.decade, 0)) + 1
	check(per_decade.values().all(func(n: int) -> bool: return n == 2), "the selection is spread evenly: %s" % per_decade)
	SongLibrary.songs = saved
	SongLibrary.refresh_indices()


func _test_decks_manager() -> void:
	print("\n[GROUP] decks folder rules")
	check(DecksManager.deck_slug("I Miei Classici!") == "i_miei_classici_", "deck_slug keeps a safe file stem")
	check(DecksManager.deck_slug("   ") == "mazzo_personalizzato", "an empty name gets a default stem")
	check(Deck.from_json_text("not json at all") == null, "garbage text is not a deck")
	var parsed: Deck = Deck.from_json_text('{"name": "Shared", "cards": [{"artist": "A", "title": "T", "year": 1990}]}')
	check(parsed != null and parsed.name == "Shared" and parsed.cards.size() == 1, "a shared deck parses")
	check(DecksManager.import_deck_text('{"name": "Empty", "cards": []}').is_empty(), "a deck without songs is not imported")
	var imported: String = DecksManager.import_deck_text('{"name": "Collaudo Import", "cards": [{"artist": "A", "title": "T", "year": 1990}]}')
	check(not imported.is_empty() and DecksManager.load_deck(imported).cards.size() == 1, "an exported deck imports as a new file")
	var copy: String = DecksManager.duplicate_deck(imported)
	check(not copy.is_empty() and copy != imported and DecksManager.load_deck(copy).name == tr("DM_COPY_NAME") % "Collaudo Import",
		"duplicate_deck saves a renamed copy next to it")
	check(DecksManager.delete_deck(DecksManager.get_library_path()) == ERR_UNAUTHORIZED, "the library file can never be deleted as a deck")
	check(DecksManager.delete_deck(OS.get_user_data_dir().path_join("x.json")) == ERR_UNAUTHORIZED, "files outside the decks folder are refused")
	check(DecksManager.delete_deck(imported) == OK and DecksManager.delete_deck(copy) == OK, "decks of the folder delete")


func _test_decade_chips() -> void:
	print("\n[GROUP] DecadeChips")
	var single: DecadeChips = (load("res://scenes/ui/components/DecadeChips.tscn") as PackedScene).instantiate()
	single.show_counts = true
	single.disable_empty = true
	add_child(single)
	await get_tree().process_frame
	check(single.chips.size() == DecadeChips.decades().size() + 1 and single.selected() == -1, "single choice starts on ALL")
	var picked: Array[int] = [0]
	single.decade_selected.connect(func(d: int) -> void: picked[0] = d)
	single.set_counts({1980: 12})
	(single.chips[1980] as Button).button_pressed = true
	check(picked[0] == 1980 and single.selected() == 1980, "pressing a decade selects it")
	check((single.chips[1980] as Button).text.contains("12"), "counts show on the chips")
	check((single.chips[1950] as Button).disabled, "an empty decade is disabled")
	single.select(1970)
	var pressed_count: int = single.chips.values().filter(func(b: Button) -> bool: return b.button_pressed).size()
	check(single.selected() == 1970 and pressed_count == 1, "select() leaves exactly one chip pressed (got %d)" % pressed_count)
	single.queue_free()

	var multi: DecadeChips = (load("res://scenes/ui/components/DecadeChips.tscn") as PackedScene).instantiate()
	multi.multi_select = true
	multi.disable_empty = true
	add_child(multi)
	await get_tree().process_frame
	check(multi.selected_decades().size() == DecadeChips.decades().size(), "multiple choice starts with every decade on")
	multi.set_counts({1970: 3, 1990: 4})
	var with_songs: Array[int] = [1970, 1990]
	check(multi.selected_decades() == with_songs, "empty decades switch off when counts arrive")
	multi.set_all(false)
	check(multi.selected_decades().is_empty(), "set_all(false) switches everything off")
	multi.set_all(true)
	check(multi.selected_decades() == with_songs, "set_all(true) skips disabled decades")
	multi.queue_free()


## The modal on top of the overlay stack. Headless tests have no overlay container, so a pushed
## modal is put in the tree here.
func _top_modal() -> Node:
	var top: Node = OverlayManager.modal_stack.back()
	if not top.is_inside_tree():
		add_child(top)
	return top


func _test_builder_flows() -> void:
	print("\n[GROUP] builder flows ask before losing work")
	var builder: DeckBuilderModal = (load("res://scenes/overlays/DeckBuilderModal.tscn") as PackedScene).instantiate()
	OverlayManager.push_modal(builder)
	_top_modal()
	await get_tree().process_frame
	await get_tree().process_frame
	check(not builder.close_on_backdrop, "a click beside the builder does not close it")
	check(not builder._has_unsaved_changes(), "a new builder starts clean")

	builder.draft.add_many(_cards(4))
	await get_tree().process_frame
	check(builder._has_unsaved_changes() and not builder.undo_btn.disabled, "an edit is unsaved and can be undone")
	check(builder._deck_view.size() == 4, "the deck list shows the cards")

	builder.deck_filter_edit.text = "song 2"
	builder._queue_deck_ui()
	await get_tree().process_frame
	check(builder._deck_view.size() == 1, "the deck search filters the list")
	builder.deck_filter_edit.text = ""
	builder.deck_sort_option.select(DeckBuilderModal.Sort.YEAR)
	builder.draft.add(_card("Old", "Timer", 1950))
	await get_tree().process_frame
	check(builder._deck_view[0].year == 1950 and builder.draft.cards[0].year != 1950, "sorting orders the list, not the deck")

	var stack_before: int = OverlayManager.modal_stack.size()
	builder._on_clear_deck_pressed()
	check(OverlayManager.modal_stack.size() == stack_before + 1 and OverlayManager.modal_stack.back() is ConfirmModal, "emptying the deck asks first")
	var confirm: ConfirmModal = _top_modal() as ConfirmModal
	confirm.confirm_btn.pressed.emit()
	check(builder.draft.is_empty(), "confirming empties the deck")
	await get_tree().create_timer(0.6).timeout
	builder.draft.undo()
	check(builder.draft.size() == 5, "the emptied deck comes back with one undo")

	var target: Card = builder.draft.cards[0]
	builder._on_year_pressed(target)
	var year_modal: YearEditModal = _top_modal() as YearEditModal
	check(year_modal != null, "clicking a year opens the correction")
	year_modal._on_submitted(1942)
	check(builder.draft.cards[0].year == 1942 and builder.draft.cards[0].year_fixed, "the corrected year lands in the deck")
	await get_tree().create_timer(0.6).timeout

	builder._request_close()
	check(OverlayManager.modal_stack.back() is ConfirmModal, "closing with unsaved changes asks first")
	(_top_modal() as ConfirmModal).cancel_btn.pressed.emit()
	await get_tree().create_timer(0.6).timeout
	check(is_instance_valid(builder) and builder.is_inside_tree(), "cancelling keeps the builder open")
	builder.draft.mark_saved()
	builder._remember_saved_metadata()
	builder._request_close()
	await get_tree().create_timer(0.6).timeout
	check(not is_instance_valid(builder) or not builder.is_inside_tree(), "a saved deck closes without asking")
