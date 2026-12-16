extends Node

## Unit tests verifying SongLibrary, DecksManager custom decks, and balanced generation.

func _ready() -> void:
	_run_tests()

func _run_tests() -> void:
	var failures: int = 0
	print("[TEST] Starting SongLibrary and DecksManager tests...")

	# In headless/CI, the library starts empty (megamix seeding only runs in editor).
	# For tests, manually seed a small test library.
	_seed_test_library()
	
	# 1. Test SongLibrary count (now expects test data)
	var total: int = SongLibrary.get_total_count()
	print("[INFO] Total songs in SongLibrary: ", total)
	if total < 10:
		print("[FAIL] SongLibrary should have test songs seeded, got: ", total)
		failures += 1
	else:
		print("[OK] SongLibrary seeded successfully with %d test tracks" % total)

	# 2. Test SongLibrary search
	var queen_tracks: Array[Card] = SongLibrary.search_cards("Queen")
	print("[INFO] Found %d tracks for 'Queen'" % queen_tracks.size())
	if queen_tracks.is_empty():
		print("[FAIL] Expected to find Queen tracks in library")
		failures += 1
	else:
		print("[OK] Search found Queen tracks successfully")

	# 3. Test Decade filtering (1980s)
	var eighties_tracks: Array[Card] = SongLibrary.search_cards("", 1980)
	print("[INFO] Found %d tracks in 1980s decade" % eighties_tracks.size())
	if eighties_tracks.is_empty():
		print("[FAIL] Expected to find 1980s tracks")
		failures += 1
	else:
		var all_eighties: bool = true
		for c in eighties_tracks:
			if c.year < 1980 or c.year > 1989:
				all_eighties = false
				break
		if not all_eighties:
			print("[FAIL] Decade filter returned card outside 1980-1989")
			failures += 1
		else:
			print("[OK] Decade filter (1980s) verified successfully")

	# 4. Test Balanced Random Selection
	var balanced_selection: Array[Card] = SongLibrary.get_random_balanced_selection(30)
	if balanced_selection.size() < 10:  # At least some cards from test library
		print("[FAIL] Balanced selection count too low, got: ", balanced_selection.size())
		failures += 1
	else:
		print("[OK] Balanced random selection returned %d cards" % balanced_selection.size())

	# 5. Test DecksManager Custom Deck Saving
	var test_deck: Deck = Deck.new()
	test_deck.name = "Mazzo Collaudo"
	test_deck.description = "Mazzo di test automatico"
	for i in range(min(5, balanced_selection.size())):
		test_deck.cards.append(balanced_selection[i])

	var save_err: Error = DecksManager.save_deck(test_deck, "collaudo_deck.json")
	if save_err != OK:
		print("[FAIL] Failed to save custom deck to decks/ folder: ", save_err)
		failures += 1
	else:
		print("[OK] Custom deck saved successfully")

	# 6. Test Discovery of Custom Deck
	var paths: Dictionary = DecksManager.get_available_deck_paths()
	var found_custom: bool = false
	var custom_path: String = ""
	for title in paths.keys():
		var p: String = paths[title]
		if p.ends_with("collaudo_deck.json"):
			found_custom = true
			custom_path = p
			break

	if not found_custom:
		print("[FAIL] DecksManager did not discover custom deck in decks/ folder")
		failures += 1
	else:
		print("[OK] DecksManager discovered custom deck at: ", custom_path)

	# 7. Test Loading Custom Deck
	var loaded_deck: Deck = DecksManager.load_deck(custom_path)
	if loaded_deck.name != "Mazzo Collaudo" or loaded_deck.cards.size() != 5:
		print("[FAIL] Loaded custom deck mismatch: name=%s, cards=%d" % [loaded_deck.name, loaded_deck.cards.size()])
		failures += 1
	else:
		print("[OK] Loaded custom deck successfully: %s (%d cards)" % [loaded_deck.name, loaded_deck.cards.size()])

	# 8. Test Deleting Custom Deck
	var del_err: Error = DecksManager.delete_deck(custom_path)
	if del_err != OK:
		print("[FAIL] Failed to delete custom deck: ", del_err)
		failures += 1
	else:
		print("[OK] Deleted custom deck successfully, cleanup verified")

	# 9. Test ItunesClient String Cleaning & Year Parsing
	var cleaned: String = ItunesClient.clean_string("Radio Ga Ga (Remastered 2011) [Live] feat. Someone")
	if "Remastered" in cleaned or "Live" in cleaned or "feat" in cleaned:
		print("[FAIL] clean_string did not remove unwanted tags, got: ", cleaned)
		failures += 1
	else:
		print("[OK] ItunesClient.clean_string verified: ", cleaned)

	var parsed_year: int = ItunesClient.parse_release_year("1975-10-31T08:00:00Z")
	if parsed_year != 1975:
		print("[FAIL] parse_release_year failed, expected 1975, got: ", parsed_year)
		failures += 1
	else:
		print("[OK] ItunesClient.parse_release_year verified: 1975")

	# 10. Test ItunesClient Online Search (graceful if offline/headless)
	var search_results: Array[Dictionary] = await ItunesClient.search_tracks("Bohemian Rhapsody Queen", 2)
	if search_results.is_empty():
		print("[WARN] Online iTunes search returned 0 items (offline or test environment)")
	else:
		print("[OK] ItunesClient online search found %d tracks (First: %s - %s)" % [
			search_results.size(),
			search_results[0].get("artist", ""),
			search_results[0].get("title", "")
		])

	# 11. Test DeckBuilderModal instantiation & UI bindings
	var modal_scene: PackedScene = load("res://scenes/overlays/DeckBuilderModal.tscn")
	if not modal_scene:
		print("[FAIL] Could not load DeckBuilderModal.tscn")
		failures += 1
	else:
		var modal = modal_scene.instantiate()
		add_child(modal)
		if not modal.deck_name_edit or not modal.save_deck_btn or not modal.random_btn:
			print("[FAIL] DeckBuilderModal controls not initialized properly")
			failures += 1
		else:
			print("[OK] DeckBuilderModal instantiated and initialized controls successfully")
		modal.queue_free()

		# 12. Test setup_edit_deck called BEFORE entering scene tree
		var modal2 = modal_scene.instantiate()
		modal2.setup_edit_deck("res://data/decks/megamix-1.json")
		add_child(modal2)
		# The modal now defers the heavy loading to the next frame so it appears instantly.
		# Wait one frame for the deferred _apply_edit_deck_deferred to run.
		await get_tree().process_frame
		if modal2.draft.is_empty() or modal2.deck_name_edit.text != "MEGAMIX1":
			print("[FAIL] setup_edit_deck before entering tree did not populate cards or name, name=%s, cards=%d" % [
				modal2.deck_name_edit.text,
				modal2.draft.size()
			])
			failures += 1
		else:
			print("[OK] setup_edit_deck before entering tree verified: %s (%d cards)" % [
				modal2.deck_name_edit.text,
				modal2.draft.size()
			])
		failures += _check(not modal2._has_unsaved_changes(), "a freshly loaded deck has no unsaved changes")

		# 13. Test Deck Playability Thresholds
		var small_deck: Deck = Deck.new()
		small_deck.cards = []
		for k in range(24):
			small_deck.cards.append(Card.new())
		if not small_deck.is_under_construction() or small_deck.get_max_players_supported() != 0:
			print("[FAIL] 24-card deck should be under construction, got: is_under_construction=", small_deck.is_under_construction(), " max_p=", small_deck.get_max_players_supported())
			failures += 1
		else:
			print("[OK] Deck playability threshold: 24 cards is under construction (0 players)")

		var playable_deck: Deck = Deck.new()
		playable_deck.cards = []
		for k in range(50):
			# A card needs a year to be playable (Deck.is_playable_card).
			playable_deck.cards.append(Card.from_dict({"title": "Song %d" % k, "artist": "A", "year": 1980}))
		if playable_deck.is_under_construction() or playable_deck.get_max_players_supported() != 2 or not playable_deck.is_playable_for_players(2) or playable_deck.is_playable_for_players(3):
			print("[FAIL] 50-card deck playability incorrect: max_p=", playable_deck.get_max_players_supported())
			failures += 1
		else:
			print("[OK] Deck playability threshold: 50 cards supports up to 2 players correctly")

		# 14. Test _is_card_in_deck empty ID bug fix
		var card_a: Card = Card.new()
		card_a.artist = "Artist A"
		card_a.title = "Song A"

		var card_b: Card = Card.new()
		card_b.artist = "Artist B"
		card_b.title = "Song B"

		modal2.draft.reset([card_a] as Array[Card])

		if modal2.draft.has(card_b):
			print("[FAIL] _is_card_in_deck returned TRUE for two different songs!")
			failures += 1
		else:
			print("[OK] _is_card_in_deck does not confuse two different songs")

		# 15. Test virtualized library list
		modal2._refresh_library_list()
		var total_lib: int = SongLibrary.get_total_count()
		if modal2.lib_list._count != total_lib:
			print("[FAIL] VirtualList count should match total library (%d), got: %d" % [total_lib, modal2.lib_list._count])
			failures += 1
		else:
			print("[OK] VirtualList library count verified: %d items (virtualized pool: %d rows)" % [modal2.lib_list._count, modal2.lib_list.get_pool().size()])

		modal2.queue_free()

		# 16. Test advisory balance warnings (never block adds)
		var warn_modal = modal_scene.instantiate()
		add_child(warn_modal)
		var sample: Card = Card.new()
		sample.year = 1985
		sample.artist = "Test Artist"
		sample.title = "Test Song"

		if not warn_modal._get_track_warning_text(sample).is_empty() or not warn_modal._get_deck_warning_text().is_empty():
			print("[FAIL] Empty deck should produce no warnings")
			failures += 1
		else:
			print("[OK] No warnings on empty deck")

		# Below the same-year threshold (2 cards): silent
		var same_year: Array[Card] = []
		for k in range(2):
			var cc: Card = Card.new()
			cc.year = 1985
			cc.artist = "Artist %d" % k
			cc.title = "Song %d" % k
			same_year.append(cc)
		warn_modal.draft.reset(same_year)
		if not warn_modal._get_track_warning_text(sample).is_empty():
			print("[FAIL] 2 same-year cards should not warn (threshold is 3)")
			failures += 1
		else:
			print("[OK] Year warning correctly silent below threshold (2 < 3)")

		# At the same-year threshold (3 cards): warning names the year
		var third: Card = Card.new()
		third.year = 1985
		third.artist = "Artist Third"
		third.title = "Song Third"
		warn_modal.draft.add(third)
		var year_reason: String = warn_modal._get_track_warning_text(sample)
		if year_reason.is_empty() or "1985" not in year_reason:
			print("[FAIL] 3 same-year cards should warn mentioning the year, got: ", year_reason)
			failures += 1
		else:
			print("[OK] Year warning fires at threshold and names the year")

		# Warnings are advisory: adding anyway still works
		warn_modal._on_row_add_pressed(sample, false)
		if warn_modal.draft.size() != 4:
			print("[FAIL] Active warning should not block adding a same-year card")
			failures += 1
		else:
			print("[OK] Track with active warning can still be added (advisory only)")

		# Decade-share warning: 5 of 11 cards in the '80s (~45%)
		var share: Array[Card] = []
		for k in range(5):
			var d80: Card = Card.new()
			d80.year = 1980 + k
			d80.artist = "Eighties %d" % k
			d80.title = "Hit %d" % k
			share.append(d80)
		for k in range(6):
			var other: Card = Card.new()
			other.year = [1960, 1965, 1971, 1999, 2005, 2012][k]
			other.artist = "Other %d" % k
			other.title = "Tune %d" % k
			share.append(other)
		warn_modal.draft.reset(share)
		var deck_warning: String = warn_modal._get_deck_warning_text()
		if "'80" not in deck_warning:
			print("[FAIL] 5/11 cards in the '80s should trigger the deck warning, got: ", deck_warning)
			failures += 1
		else:
			print("[OK] Deck warning lists the over-represented decade")

		# Small decks skip the decade-share warning
		var small: Array[Card] = []
		for k in range(3):
			var tiny: Card = Card.new()
			tiny.year = 1980 + k
			tiny.artist = "Tiny %d" % k
			tiny.title = "Small %d" % k
			small.append(tiny)
		warn_modal.draft.reset(small)
		if not warn_modal._get_deck_warning_text().is_empty():
			print("[FAIL] Decks under %d cards should skip decade-share warnings" % DeckBuilderModal.WARN_MIN_DECK_CARDS)
			failures += 1
		else:
			print("[OK] Small decks skip decade-share warnings")

		warn_modal.queue_free()

		# 17. Two different songs (other artist, title and url) are never duplicates
		var song_host: Card = Card.new()
		song_host.artist = "Nat King Cole"
		song_host.title = "Unforgettable"
		song_host.url = "https://example.com/unforgettable.m4a"

		var song_other: Card = Card.new()
		song_other.artist = "Dean Martin"
		song_other.title = "That's Amore"
		song_other.url = "https://example.com/thats-amore.m4a"

		warn_modal.draft.reset([song_host] as Array[Card])

		if warn_modal.draft.has(song_other):
			print("[FAIL] draft.has returned TRUE for two different songs!")
			failures += 1
		else:
			print("[OK] draft.has does not confuse songs with different urls and artists")

		warn_modal.queue_free()

		# 18. Warning badge reveals itself on rows built before the deck filled up
		var badge_modal = modal_scene.instantiate()
		add_child(badge_modal)
		await get_tree().process_frame
		badge_modal._refresh_library_list()

		# Find a year with at least 4 songs inside the first displayed songs. The seed is planted
		# again: the library may have been reloaded from disk since the start, and the developer's
		# own imports (songs without a year sort first) must not decide this check.
		_seed_test_library()
		badge_modal._refresh_library_list()
		var displayed: Array[Card] = []
		displayed.assign(SongLibrary.search_cards("").slice(0, 15))
		var by_year: Dictionary = {}
		for card in displayed:
			if card.year > 0:
				if not by_year.has(card.year):
					by_year[card.year] = []
				by_year[card.year].append(card)
		var target_year: int = 0
		for y in by_year.keys():
			if int(by_year[y].size()) >= 4:
				target_year = int(y)
				break
		if target_year == 0:
			print("[FAIL] No year with 4+ songs in the first displayed chunk")
			failures += 1
		else:
			var quartet: Array[Card] = []
			quartet.assign(by_year[target_year])
			badge_modal.draft.reset(quartet.slice(0, 3))
			badge_modal._rebind_all()

			var fourth: Card = quartet[3]
			var badge_ok: bool = false
			for row in badge_modal.lib_list.get_pool():
				if row.visible and row.has_meta("card"):
					var c: Card = row.get_meta("card") as Card
					if c == fourth:
						var badge: Label = (row.get_node_or_null("WarnBadge") if row.has_node("WarnBadge") else row.get_node_or_null("HBox/WarnBadge")) as Label
						# The year lives in the badge tooltip, which the global switch
						# empties while tooltips are off; visibility is always asserted.
						var tip_ok: bool = str(target_year) in badge.tooltip_text if ThemeManager.TOOLTIPS_ENABLED else true
						badge_ok = badge != null and badge.visible and tip_ok
						break
			if not badge_ok:
				print("[FAIL] 4th song of %d must show a visible warning badge after 3 same-year cards" % target_year)
				failures += 1
			else:
				print("[OK] Warning badge appears on already-displayed rows once the year threshold is reached")

		badge_modal.queue_free()

	# 19. Apple Music link parsing (pure, no network)
	var artist_link: Dictionary = ItunesClient.parse_apple_music_link("https://music.apple.com/us/artist/prophilax/1354580618")
	if artist_link.get("kind") != "artist" or artist_link.get("id") != 1354580618:
		print("[FAIL] artist link not parsed, got: ", artist_link)
		failures += 1
	else:
		print("[OK] Apple Music artist link parsed: Prophilax (1354580618)")

	var album_link: Dictionary = ItunesClient.parse_apple_music_link("https://music.apple.com/it/album/xyz/999888?i=777666")
	if album_link.get("kind") != "song" or album_link.get("id") != 777666:
		print("[FAIL] album link with ?i= should resolve to the song id, got: ", album_link)
		failures += 1
	else:
		print("[OK] Album link ?i= resolves to the track id")

	var song_link: Dictionary = ItunesClient.parse_apple_music_link("https://music.apple.com/it/song/foo/123456")
	if song_link.get("kind") != "song" or song_link.get("id") != 123456:
		print("[FAIL] song link not parsed, got: ", song_link)
		failures += 1
	else:
		print("[OK] Apple Music song link parsed")

	var plain: Dictionary = ItunesClient.parse_apple_music_link("Battisti - Emozioni - 1970")
	if not plain.is_empty():
		print("[FAIL] plain query must not parse as a link, got: ", plain)
		failures += 1
	else:
		print("[OK] Plain query is not mistaken for a link")

	var year_query: Dictionary = ItunesClient.parse_apple_music_link("1956")
	if not year_query.is_empty():
		print("[FAIL] a 4-digit number (year) must not parse as an artist id, got: ", year_query)
		failures += 1
	else:
		print("[OK] Short numbers (years) are not treated as artist ids")

	# 20. Artist-id cache: a resolved artist name becomes a searchable query
	ItunesClient._remember_artist_id("Cache Test Band", 424242)
	if ItunesClient.cached_artist_id("cache test band") != 424242:
		print("[FAIL] artist-id cache did not remember the id (case-insensitive)")
		failures += 1
	else:
		print("[OK] Artist-id cache remembers name -> id (case-insensitive)")
	ItunesClient._artist_id_cache.erase("cache test band")
	ItunesClient._save_artist_id_cache()

	# 21. Text search merges the cached artist's Lookup catalog (graceful if offline)
	ItunesClient._remember_artist_id("Cache Probe Band", 1354580618)
	var merged: Array[Dictionary] = await ItunesClient.search_tracks("Cache Probe Band", 5)
	ItunesClient._artist_id_cache.erase("cache probe band")
	ItunesClient._save_artist_id_cache()
	if merged.is_empty():
		print("[WARN] Online merged search returned 0 items (offline or test environment)")
	else:
		var has_prophilax: bool = false
		for card in merged:
			if "Prophilax" in card.get("artist", ""):
				has_prophilax = true
				break
		if has_prophilax:
			print("[OK] Text search merges the cached artist's Lookup catalog (Prophilax via id)")
		else:
			print("[FAIL] Merged search did not include the cached artist's tracks")
			failures += 1

	# 22. Lookup API resolves artists the Search API misses (graceful if offline)
	var lookup_results: Array[Dictionary] = await ItunesClient.lookup_artist_songs(1354580618, 10)
	if lookup_results.is_empty():
		print("[WARN] iTunes lookup returned 0 items (offline or test environment)")
	else:
		if "Prophilax" in lookup_results[0].get("artist", ""):
			print("[OK] Lookup API found %d Prophilax tracks the Search API misses (First: %s)" % [
				lookup_results.size(), lookup_results[0].get("title", "")
			])
		else:
			print("[FAIL] Lookup for Prophilax returned a different artist: ", lookup_results[0].get("artist", ""))
			failures += 1

	# 23. Artist catalog tab flow: song results resolve the
	# name to an artistId (the Search API has no
	# entity=artist), then the Lookup API lists the
	# catalog (graceful when offline).
	var artist_matches: Array[Dictionary] = await ItunesClient.search_artists("queen", 5)
	if artist_matches.is_empty():
		print("[WARN] iTunes artist search returned 0 items (offline or test environment)")
	else:
		var first_name: String = str(artist_matches[0].get("artistName", ""))
		var first_id: int = int(artist_matches[0].get("artistId", 0))
		if not "Queen" in first_name or first_id <= 0:
			print("[FAIL] artist search top match is not Queen, got: ", artist_matches[0])
			failures += 1
		else:
			print("[OK] Artist search resolves '%s' -> id %d" % [first_name, first_id])
			var catalog: Array[Dictionary] = await ItunesClient.lookup_artist_songs(first_id, 5)
			if catalog.is_empty():
				print("[WARN] Artist catalog lookup returned 0 items (offline or test environment)")
			else:
				var all_queen: bool = true
				for card in catalog:
					if not "Queen" in card.get("artist", ""):
						all_queen = false
						break
				if all_queen:
					print("[OK] Artist catalog via Lookup: %d Queen tracks (First: %s)" % [
						catalog.size(), catalog[0].get("title", "")
					])
				else:
					print("[FAIL] Artist catalog contains non-Queen tracks")
					failures += 1

	# 24. Song results carry the artistId: the artist tab
	# resolves pasted song/album links through it.
	var song_results: Array[Dictionary] = await ItunesClient.search_tracks("queen bohemian rhapsody", 3)
	if song_results.is_empty():
		print("[WARN] Online search returned 0 items (offline or test environment)")
	else:
		var found_artist_id: int = int(song_results[0].get("artistId", 0))
		if found_artist_id == 3296287:
			print("[OK] Song results carry the artistId (Queen -> 3296287)")
		else:
			print("[FAIL] artistId missing or wrong in song results, got: ", found_artist_id)
			failures += 1

	failures += await _test_report_bugs()

	# Regression: list_deck_files() returned the node's own name ("DecksManager") for every
	# deck after a loop variable was renamed from `name` to `deck_name`.
	var listed: Array[Dictionary] = DecksManager.list_deck_files()
	var names_ok: bool = not listed.is_empty()
	for entry: Dictionary in listed:
		if str(entry.get("name", "")) == str(DecksManager.name):
			names_ok = false
	if names_ok:
		print("[OK] list_deck_files() reports each deck's own name")
	else:
		print("[FAIL] list_deck_files() names are wrong or empty: ", listed)
		failures += 1

	print("DECK BUILDER TEST RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)

func _check(ok: bool, label: String) -> int:
	print(("[OK] " if ok else "[FAIL] ") + label)
	return 0 if ok else 1

## Regressions of the deck builder review (2026-10-18).
func _test_report_bugs() -> int:
	var failures: int = 0

	# Batch lines split on a spaced dash: hyphenated names stay whole, the year is optional.
	var jay: Dictionary = TrackLineParser.parse("Jay-Z - Empire State Of Mind - 2009")
	failures += _check(jay.get("artist") == "Jay-Z" and jay.get("title") == "Empire State Of Mind" and jay.get("year") == 2009,
		"batch line keeps a hyphenated artist and reads the year: %s" % jay)
	var aha: Dictionary = TrackLineParser.parse("a-ha – Take On Me")
	failures += _check(aha.get("artist") == "a-ha" and aha.get("title") == "Take On Me" and aha.get("year") == -1,
		"batch line accepts an en dash and no year: %s" % aha)
	var live: Dictionary = TrackLineParser.parse("Queen - Love of My Life - Live")
	failures += _check(live.get("title") == "Love of My Life - Live" and live.get("year") == -1,
		"a dashed title suffix stays in the title: %s" % live)
	var bare: Dictionary = TrackLineParser.parse("Battisti-Emozioni-1970")
	failures += _check(bare.get("artist") == "Battisti" and bare.get("year") == 1970, "bare dashes are the fallback: %s" % bare)
	failures += _check(TrackLineParser.parse("just a title").is_empty(), "a line without a dash is rejected")

	# The batch signal carries (track, current, total): the builder must take all three.
	var modal: DeckBuilderModal = load("res://scenes/overlays/DeckBuilderModal.tscn").instantiate()
	add_child(modal)
	await get_tree().process_frame
	modal.draft.reset([] as Array[Card])
	var track: Dictionary = {"artist": "Batch Probe", "title": "Signal Song", "year": 1990, "url": "http://example.com/probe.m4a"}
	ItunesClient.track_resolved.emit(track, 1, 1)
	failures += _check(modal.draft.size() == 1 and modal.draft.cards[0].title == "Signal Song",
		"a batch-resolved track lands in the deck (got %d cards)" % modal.draft.size())
	SongLibrary.songs.erase(Card.make_key("Batch Probe", "Signal Song"))
	SongLibrary.refresh_indices()

	# An empty (early-return) search result must render, not abort on a typed-array assignment.
	modal._show_search_results({"tracks": [], "artist_names": []}, "zzqq")
	failures += _check("zzqq" in modal.search_status_label.text, "an untyped empty search result still updates the status")
	var empty_search: Dictionary = await ItunesClient.smart_search("", 5)
	failures += _check((empty_search.tracks as Array).is_typed(), "smart_search returns typed arrays on an early return")
	modal.queue_free()

	# A new deck never takes the file of an existing one.
	var probe: Deck = Deck.new()
	probe.name = "Collaudo Doppio"
	var first_name: String = DecksManager.new_deck_file_name(probe.name)
	DecksManager.save_deck(probe, first_name)
	var second_name: String = DecksManager.new_deck_file_name(probe.name)
	failures += _check(first_name == "collaudo_doppio.json" and second_name == "collaudo_doppio_2.json",
		"a second deck with the same name gets its own file (%s, %s)" % [first_name, second_name])
	DecksManager.delete_deck(DecksManager.get_decks_root().path_join(first_name))
	return failures

# Helper: seed the library with test data for headless/CI runs
# (In editor/dev, SongLibrary auto-seeds from megamix decks)
func _seed_test_library() -> void:
	var test_cards: Array[Card] = []
	
	# Add cards across multiple decades for balanced selection test
	var test_data: Array[Dictionary] = [
		{"artist": "Queen", "title": "Bohemian Rhapsody", "year": 1975, "url": "http://example.com/1.m4a", "artUrl": ""},
		{"artist": "Queen", "title": "We Will Rock You", "year": 1977, "url": "http://example.com/2.m4a", "artUrl": ""},
		{"artist": "Michael Jackson", "title": "Billie Jean", "year": 1982, "url": "http://example.com/3.m4a", "artUrl": ""},
		{"artist": "Michael Jackson", "title": "Beat It", "year": 1983, "url": "http://example.com/4.m4a", "artUrl": ""},
		{"artist": "Madonna", "title": "Like a Virgin", "year": 1984, "url": "http://example.com/5.m4a", "artUrl": ""},
		{"artist": "Madonna", "title": "Material Girl", "year": 1985, "url": "http://example.com/6.m4a", "artUrl": ""},
		{"artist": "Nirvana", "title": "Smells Like Teen Spirit", "year": 1991, "url": "http://example.com/7.m4a", "artUrl": ""},
		{"artist": "Nirvana", "title": "Come As You Are", "year": 1992, "url": "http://example.com/8.m4a", "artUrl": ""},
		{"artist": "Britney Spears", "title": "...Baby One More Time", "year": 1998, "url": "http://example.com/9.m4a", "artUrl": ""},
		{"artist": "Britney Spears", "title": "Oops!... I Did It Again", "year": 2000, "url": "http://example.com/10.m4a", "artUrl": ""},
		{"artist": "Adele", "title": "Rolling in the Deep", "year": 2010, "url": "http://example.com/11.m4a", "artUrl": ""},
		{"artist": "Adele", "title": "Someone Like You", "year": 2011, "url": "http://example.com/12.m4a", "artUrl": ""},
		{"artist": "The Beatles", "title": "Hey Jude", "year": 1968, "url": "http://example.com/13.m4a", "artUrl": ""},
		{"artist": "The Beatles", "title": "Let It Be", "year": 1970, "url": "http://example.com/14.m4a", "artUrl": ""},
		{"artist": "Elvis Presley", "title": "Jailhouse Rock", "year": 1957, "url": "http://example.com/15.m4a", "artUrl": ""},
		{"artist": "Elvis Presley", "title": "Hound Dog", "year": 1956, "url": "http://example.com/16.m4a", "artUrl": ""},
		{"artist": "ABBA", "title": "Dancing Queen", "year": 1976, "url": "http://example.com/17.m4a", "artUrl": ""},
		{"artist": "ABBA", "title": "Mamma Mia", "year": 1975, "url": "http://example.com/18.m4a", "artUrl": ""},
		{"artist": "Bee Gees", "title": "Stayin' Alive", "year": 1977, "url": "http://example.com/19.m4a", "artUrl": ""},
		{"artist": "Bee Gees", "title": "Night Fever", "year": 1978, "url": "http://example.com/20.m4a", "artUrl": ""},
	]
	
	for data in test_data:
		var card: Card = Card.new()
		card.artist = data.artist
		card.title = data.title
		card.year = data.year
		card.url = data.url
		card.art_url = data.artUrl
		test_cards.append(card)
	
	# Add extra 1950 songs for the badge test (need 4+ songs of same year in the first chunk; the
	# list is sorted by year, so the oldest year of the seed is always at the top)
	for i in range(4):
		var card: Card = Card.new()
		card.artist = "Test Artist 1950 %d" % i
		card.title = "Test Song 1950 %d" % i
		card.year = 1950
		card.url = "http://example.com/1950_%d.m4a" % i
		card.art_url = ""
		test_cards.append(card)
	
	# In-memory only: never persist fake test tracks to the user's decks/library.json. The real
	# library is set aside first, so what the developer imported cannot change the checks.
	SongLibrary.songs.clear()
	for card in test_cards:
		SongLibrary.songs[Card.make_key(card.artist, card.title)] = card

	# Rebuild search indices so search_cards works with the seeded data.
	SongLibrary.refresh_indices()


