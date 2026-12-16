extends Node

## Global Song Library Singleton for Musicster.
## Thin wrapper around DecksManager: the master library lives at decks/library.json
## (next to the executable). In dev, can be seeded from test megamix decks.
## Serves as the source repository from which custom decks are composed.

signal library_updated(total_count: int)

## Dictionary of unique song_key -> Card (cached in memory)
var songs: Dictionary = {}
var is_loaded: bool = false

func _ready() -> void:
	# Wait for DecksManager to be ready, then load
	if DecksManager.is_ready():
		load_library()
		_maybe_dev_seed()
	else:
		DecksManager.decks_manager_ready.connect(_on_decks_manager_ready)

func _on_decks_manager_ready() -> void:
	load_library()
	_maybe_dev_seed()

## Pre-computed indices for fast search (built once after load).
## _by_decade: decade_start_year -> Array[Card]
var _by_decade: Dictionary = {}
## _all_sorted: cached full library sorted by year then artist.
var _all_sorted: Array[Card] = []

## Rebuilds the search indices. Call after load_library() or bulk changes.
func _rebuild_indices() -> void:
	_by_decade.clear()
	_all_sorted.clear()
	for c in songs.values():
		if not (c is Card):
			continue
		_all_sorted.append(c)
		if not _by_decade.has(c.decade):
			_by_decade[c.decade] = []
		_by_decade[c.decade].append(c)
	# Sort each decade bin and the master list once.
	for d in _by_decade.keys():
		_by_decade[d].sort_custom(_by_year_then_artist)
	_all_sorted.sort_custom(_by_year_then_artist)

static func _by_year_then_artist(a: Card, b: Card) -> bool:
	if a.year != b.year:
		return a.year < b.year
	return a.artist.nocasecmp_to(b.artist) < 0

## Songs per decade (decade -> count), for the decade chips of the random-deck setup.
func decade_counts() -> Dictionary:
	var counts: Dictionary = {}
	for d in _by_decade.keys():
		counts[d] = (_by_decade[d] as Array).size()
	return counts

## The card the library keeps when `incoming` is the same song as `existing`: the fresher
## metadata (url, art), except that the player's own file beats an iTunes preview
## (`Card.outranks`), a hand-corrected year is never overwritten by any other year, a known genre
## or a fetched cover is not lost to a card without one, and a clip placed by hand survives a
## rescan of the file (which reads it as automatic).
static func _merge(existing: Card, incoming: Card) -> Card:
	if existing == null:
		return incoming
	var winner: Card = existing if existing.outranks(incoming) else incoming
	var other: Card = incoming if winner == existing else existing
	var merged: Card = winner
	if other.year_fixed and not winner.year_fixed:
		merged = merged.with_year(other.year)
	if merged.genre.is_empty() and not other.genre.is_empty():
		merged = merged.with_genre(other.genre)
	merged = CoverResolver.keep_cover(merged, other)
	if other.clip_start_ms >= 0 and merged.clip_start_ms < 0 and other.is_local() and merged.is_local():
		merged = merged.with_clip_start(other.clip_start_ms)
	return merged

## The player described a file (`Card.with_info`): `fresh` takes the place of `old`, whose title
## and artist may have changed (so its key), and the old entry leaves. Saves once.
func replace_card(old: Card, fresh: Card) -> void:
	var own: Card = songs.get(old.song_key) as Card
	if own != null and own.local_path == fresh.local_path:
		songs.erase(old.song_key)
	songs[fresh.song_key] = _merge(songs.get(fresh.song_key), fresh)
	save_library()
	_rebuild_indices()

## The songs the player described by hand, by file path: a rescan reads the old tags again, and
## `LocalMusicLibrary` gives those files back the player's title, artist and year.
func described_files() -> Dictionary:
	var by_path: Dictionary = {}
	for c: Card in songs.values():
		if c.is_local() and c.year_source == YearResolver.SOURCE_USER:
			by_path[c.local_path] = c
	return by_path

## Puts the clip start of each of `cards` (a local song of a saved deck) on the library's own
## card of that song, automatic (-1) included, which `_merge` would not let through. Saves once.
func set_clip_starts(cards: Array[Card]) -> void:
	var touched: bool = false
	for c in cards:
		var own: Card = songs.get(c.song_key) as Card
		if own != null and own.is_local() and own.clip_start_ms != c.clip_start_ms:
			songs[c.song_key] = own.with_clip_start(c.clip_start_ms)
			touched = true
	if touched:
		save_library()
		_rebuild_indices()

func _maybe_dev_seed() -> void:
	# DEV ONLY: in the editor, merge the tracked fixture library into the runtime
	# library (missing tracks only). In release the library starts empty.
	if OS.has_feature("editor"):
		DecksManager.dev_seed_from_fixture()
		load_library()

func load_library() -> void:
	songs.clear()
	var cards: Array[Card] = DecksManager.load_library()
	for card in cards:
		var key: String = Card.make_key(card.artist, card.title)
		songs[key] = card
	
	is_loaded = true
	_rebuild_indices()
	library_updated.emit(songs.size())

func save_library() -> Error:
	var cards: Array[Card] = []
	for c in songs.values():
		if c is Card:
			cards.append(c)
	return DecksManager.save_library(cards)

func add_card(card: Card, auto_save: bool = true) -> bool:
	if card == null or card.artist.is_empty() or card.title.is_empty():
		return false

	var key: String = card.song_key
	var is_new: bool = not songs.has(key)
	songs[key] = _merge(songs.get(key), card)

	if is_new and auto_save:
		save_library()
		_rebuild_indices()
	return is_new

func add_cards(cards_list: Array[Card]) -> int:
	var new_count: int = 0
	var touched: bool = false
	for c in cards_list:
		if c != null and not c.artist.is_empty() and not c.title.is_empty():
			if not songs.has(c.song_key):
				new_count += 1
			songs[c.song_key] = _merge(songs.get(c.song_key), c)
			touched = true

	if touched:
		save_library()
		_rebuild_indices()
	return new_count

## Takes a song out of the library (decks that hold it keep their own copy). Returns whether it was there.
func remove_card(card: Card) -> bool:
	if card == null or not songs.has(card.song_key):
		return false
	songs.erase(card.song_key)
	save_library()
	_rebuild_indices()
	return true

func get_all_cards() -> Array[Card]:
	# Return a copy of the pre-sorted master list.
	var copy: Array[Card] = []
	for c in _all_sorted:
		copy.append(c)
	return copy

## The library's songs matching `query` (artist, title, year or genre), within `decade_filter`
## (-1 = every decade) and `family_filter` (a `GenreCatalog` family; &"" = every genre).
func search_cards(query: String, decade_filter: int = -1, family_filter: StringName = &"") -> Array[Card]:
	var q_clean: String = query.to_lower().strip_edges()
	var result: Array[Card] = []

	# Start from the appropriate source: decade bin or full sorted list.
	var source: Array
	if decade_filter > 0:
		source = _by_decade.get(decade_filter, [])
	else:
		source = _all_sorted
	if family_filter != &"":
		source = source.filter(func(c: Variant) -> bool: return c is Card and GenreCatalog.has_family((c as Card).genre, family_filter))

	if q_clean.is_empty():
		# No query: return a typed copy of the pre-sorted source.
		var copy: Array[Card] = []
		for c in source:
			copy.append(c)
		return copy

	# Query present: filter the (usually much smaller) decade bin or full list.
	for c in source:
		if c is Card and c.search_text.contains(q_clean):
			result.append(c)

	return result

## Up to `target_count` songs spread evenly across the decades (round-robin), limited to
## `selected_decades` when given and skipping the song keys in `exclude` (the songs already in
## the deck when the selection is added rather than replacing it).
func get_random_balanced_selection(target_count: int, selected_decades: Array[int] = [], exclude: Dictionary = {}) -> Array[Card]:
	var all_cards: Array[Card] = []
	for c in get_all_cards():
		if not exclude.has(c.song_key) and (selected_decades.is_empty() or selected_decades.has(c.decade)):
			all_cards.append(c)
	if all_cards.is_empty() or target_count <= 0:
		return []

	# If target exceeds library, return shuffled library
	if target_count >= all_cards.size():
		var copy: Array[Card] = all_cards.duplicate()
		copy.shuffle()
		return copy

	# Group by decade
	var decade_bins: Dictionary = {}
	for c in all_cards:
		var d: int = c.decade
		if not decade_bins.has(d):
			decade_bins[d] = []
		decade_bins[d].append(c)

	# Shuffle each bin
	for d in decade_bins.keys():
		var bin: Array = decade_bins[d]
		bin.shuffle()

	var active_decades: Array = decade_bins.keys()
	active_decades.sort()

	# Round-robin pick across decades
	var chosen: Array[Card] = []
	var chosen_keys: Dictionary = {}
	var decade_idx: int = 0

	while chosen.size() < target_count:
		var progress: bool = false
		for i in range(active_decades.size()):
			var d = active_decades[(decade_idx + i) % active_decades.size()]
			var bin: Array = decade_bins[d]
			if not bin.is_empty():
				var picked: Card = bin.pop_back()
				var k: String = Card.make_key(picked.artist, picked.title)
				if not chosen_keys.has(k):
					chosen_keys[k] = true
					chosen.append(picked)
					progress = true
				if chosen.size() >= target_count:
					break
		decade_idx = (decade_idx + 1) % active_decades.size()
		if not progress:
			break # All bins exhausted

	return chosen

func get_total_count() -> int:
	return songs.size()

## Call after manually mutating `songs` (e.g. in tests) to rebuild search indices.
func refresh_indices() -> void:
	_rebuild_indices()
