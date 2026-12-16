extends Node

## The genre of a song (2026-10-18): the `Card.genre` field and its JSON key, iTunes'
## `primaryGenreName`, the most voted MusicBrainz genre of a local file (`GenreResolver`), the
## cache of `MusicBrainzClient`, and the swaps that must not lose a known genre.
##
## No network: the MusicBrainz answer is a real recording lookup (CC0 data) saved in
## tests/fixtures/musicbrainz/, trimmed to the fields the resolver reads. The client is switched
## off, and the cache test swaps the in-memory cache only, so nothing reads or writes the
## developer's user://musicbrainz_cache.json.
##
## Run: godot --headless --path godot res://tests/test_song_genre.tscn

const FIXTURES: String = "res://tests/fixtures/musicbrainz/"
const BOHEMIAN_MS: int = 355000
const BOHEMIAN_RECORDING: String = "b1a9c0e9-d987-4042-ae91-78d6a3267d69"

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	MusicBrainzClient.enabled = false
	_test_card_field()
	_test_itunes()
	_test_most_voted()
	_test_recording_of()
	_test_apply()
	_test_cache()
	_test_swaps()
	await _test_disabled_client()
	print("SONG GENRE TEST RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _fixture(file_name: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(FIXTURES + file_name))


func _itunes(genre: String) -> Card:
	return Card.from_dict({"artist": "Queen", "title": "Bohemian Rhapsody", "year": 1975, "url": "http://x/br.m4a", "genre": genre})


func _local(genre: String) -> Card:
	var c: Card = Card.new()
	c.source = Card.SOURCE_LOCAL
	c.local_path = "C:/m/br.mp3"
	c.artist = "Queen"
	c.title = "Bohemian Rhapsody"
	c.year = 1992
	c.year_source = YearResolver.SOURCE_TAG
	c.tag_year = 1992
	c.genre = genre
	return c


func _test_card_field() -> void:
	print("\n[GROUP] card field")
	var rock: Card = _itunes("Rock")
	check(rock.genre == "Rock" and Card.from_dict(rock.to_dict()).genre == "Rock", "the genre is read and saved")
	check(rock.to_dict().keys() == ["year", "artist", "title", "url", "artUrl", "genre"], "an iTunes card with a genre adds one key")
	check(_itunes("").to_dict().keys() == ["year", "artist", "title", "url", "artUrl"], "a card without a genre writes the same keys as before")
	check(Card.from_dict({"artist": "A", "title": "T", "year": 1990}).genre.is_empty(), "a deck written before genres reads as unknown")
	var local: Card = _local("progressive rock")
	check(local.duplicate_full().genre == "progressive rock" and local.with_year(1975).genre == "progressive rock"
		and local.with_clip_start(1000).genre == "progressive rock" and local.with_info("Q", "B", 1975).genre == "progressive rock",
		"every copy keeps it")
	var public: Card = local.public_copy("relay://abc", "")
	check(public.genre == "progressive rock" and public.local_path.is_empty() and not public.to_dict().has("localPath"), "the match card carries the genre, not the file")
	var renamed: Card = local.with_genre("  rock ")
	check(renamed.genre == "rock" and local.genre == "progressive rock", "with_genre is a trimmed copy")


func _test_itunes() -> void:
	print("\n[GROUP] iTunes")
	var raw: Array = [{"artistName": "Queen", "trackName": "Bohemian Rhapsody", "releaseDate": "1975-10-31T07:00:00Z",
		"previewUrl": "http://x/br.m4a", "artworkUrl100": "", "primaryGenreName": "Rock", "artistId": 3296287}]
	var mapped: Array[Dictionary] = ItunesClient.map_results(raw)
	check(mapped.size() == 1 and mapped[0].get("genre") == "Rock", "a search result carries primaryGenreName")
	check(Card.from_dict(mapped[0]).genre == "Rock", "and the card made from it")
	raw[0].erase("primaryGenreName")
	check(str(ItunesClient.map_results(raw)[0].get("genre")).is_empty(), "a result without one has no genre")


func _test_most_voted() -> void:
	print("\n[GROUP] the most voted MusicBrainz genre")
	var lookup: Variant = _fixture("recording_lookup_bohemian_rhapsody.json")
	check(lookup is Dictionary and str(lookup.get("id")) == BOHEMIAN_RECORDING, "the saved lookup loads")
	# rock 13, hard rock 9, progressive rock 8...
	check(GenreResolver.from_recording(lookup) == "rock", "the recording's most voted genre (got %s)" % GenreResolver.from_recording(lookup))
	var unvoted: Dictionary = {"genres": [], "artist-credit": [
		{"name": "Queen", "artist": {"genres": [{"name": "rock", "count": 5}, {"name": "glam rock", "count": 4}]}},
		{"name": "David Bowie", "artist": {"genres": [{"name": "glam rock", "count": 3}, {"name": "art pop", "count": 9}]}},
	]}
	check(GenreResolver.from_recording(unvoted) == "art pop", "without votes on the recording, the artists' (got %s)" % GenreResolver.from_recording(unvoted))
	unvoted["artist-credit"][1]["artist"]["genres"][1]["count"] = 6
	check(GenreResolver.from_recording(unvoted) == "glam rock", "the votes of a joint credit add up (4 + 3 beat 6 and 5)")
	check(GenreResolver.most_voted([{"name": "pop", "count": 2}, {"name": "rock", "count": 2}]) == "pop", "on a tie, the first listed")
	check(GenreResolver.from_recording({"genres": [], "artist-credit": [{"name": "X", "artist": {"genres": []}}]}).is_empty(), "nobody voted, no genre")
	check(GenreResolver.from_recording(null).is_empty() and GenreResolver.from_recording({}).is_empty(), "no answer, no genre")
	check(GenreResolver.most_voted([{"name": "rock", "count": null}, {"name": null}, "x"]) == "rock", "null fields are read as absent")


func _test_recording_of() -> void:
	print("\n[GROUP] the recording whose genres are read")
	var by_isrc: Dictionary = YearResolver.from_recordings(_fixture("isrc_GBUM71029604.json"), "Queen", "Bohemian Rhapsody", BOHEMIAN_MS, true)
	check(str(by_isrc.get("recording")) == BOHEMIAN_RECORDING, "the ISRC answer names its recording")
	var searched: Dictionary = YearResolver.from_recordings(_fixture("recording_search_bohemian_rhapsody.json"), "Queen", "Bohemian Rhapsody", BOHEMIAN_MS, false)
	check(not str(searched.get("recording", "")).is_empty(), "so does a search answer")
	var single: Dictionary = YearResolver.from_release_groups(_fixture("release_group_search_bohemian_rhapsody.json"), "Queen", "Bohemian Rhapsody")
	check(not single.has("recording"), "a release group is not a recording")
	check(GenreResolver.recording_of([by_isrc, searched, single] as Array[Dictionary]) == BOHEMIAN_RECORDING, "the ISRC recording first")
	check(GenreResolver.recording_of([{}, searched, single] as Array[Dictionary]) == str(searched.recording), "then the searched one")
	check(GenreResolver.recording_of([{}, single] as Array[Dictionary]).is_empty(), "none when only a single matched")


func _test_apply() -> void:
	print("\n[GROUP] a MusicBrainz answer on a local card")
	var tagged: Card = _local("")
	var both: Card = LocalMusicLibrary.with_musicbrainz(tagged, {"ok": true, "year": 1975, "confidence": 1.0, "genre": "rock"})
	check(both != null and both.year == 1975 and both.genre == "rock" and both.year_source == YearResolver.SOURCE_MUSICBRAINZ, "the year and the genre together")
	check(tagged.genre.is_empty() and tagged.year == 1992, "the card itself is not changed (undo keeps it)")
	check(LocalMusicLibrary.with_musicbrainz(both, {"ok": true, "year": 1975, "confidence": 1.0, "genre": "rock"}) == null, "the same answer twice changes nothing")
	var genre_only: Card = LocalMusicLibrary.with_musicbrainz(tagged.with_year(1980), {"ok": true, "year": 1975, "confidence": 1.0, "genre": "rock"})
	check(genre_only != null and genre_only.year == 1980 and genre_only.genre == "rock", "a hand-corrected year stays, the genre still comes")
	var year_only: Card = LocalMusicLibrary.with_musicbrainz(tagged, {"ok": true, "year": 1975, "confidence": 1.0, "genre": ""})
	check(year_only != null and year_only.year == 1975 and year_only.genre.is_empty(), "no votes: the year alone")
	var revoted: Card = LocalMusicLibrary.with_musicbrainz(both, {"ok": true, "year": 1975, "confidence": 1.0, "genre": "hard rock"})
	check(revoted != null and revoted.genre == "hard rock", "a newer most voted genre replaces the old one")
	check(LocalMusicLibrary.with_musicbrainz(both, {"ok": true, "year": 0, "confidence": 0.0, "genre": ""}) == null, "an empty answer keeps what the card has")
	check(GenreResolver.apply(tagged, "  ") == null, "a blank genre is not a genre")


func _test_cache() -> void:
	print("\n[GROUP] cache")
	var saved: Dictionary = MusicBrainzClient._cache
	var saved_loaded: bool = MusicBrainzClient._cache_loaded
	MusicBrainzClient._cache_loaded = true
	MusicBrainzClient.enabled = true
	var key: String = MusicBrainzClient.cache_key("Queen", "Bohemian Rhapsody", "")
	var now: int = int(Time.get_unix_time_from_system())
	MusicBrainzClient._cache = {key: {"year": 1975, "confidence": 1.0, "ts": now}}
	check(MusicBrainzClient.cached_year("Queen", "Bohemian Rhapsody", "").is_empty(), "a song found before genres were asked is asked again")
	MusicBrainzClient._cache[key]["genre"] = "rock"
	var known: Dictionary = MusicBrainzClient.cached_year("Queen", "Bohemian Rhapsody", "")
	check(int(known.get("year", 0)) == 1975 and known.get("genre") == "rock", "a cached answer has the genre")
	MusicBrainzClient._cache[key] = {"year": 0, "confidence": 0.0, "ts": now}
	check(int(MusicBrainzClient.cached_year("Queen", "Bohemian Rhapsody", "").get("year", -1)) == 0, "a fresh \"not found\" from before genres still holds")
	MusicBrainzClient.enabled = false
	MusicBrainzClient._cache = saved
	MusicBrainzClient._cache_loaded = saved_loaded


func _test_swaps() -> void:
	print("\n[GROUP] swaps keep a known genre")
	var preview: Card = _itunes("Rock")
	var file: Card = _local("")
	var merged: Card = SongLibrary._merge(preview, file)
	check(merged.is_local() and merged.genre == "Rock", "the player's file wins the library merge and keeps the preview's genre")
	check(SongLibrary._merge(_local("rock"), _itunes("Pop")).genre == "rock", "a card's own genre is not replaced by the other's")
	var draft: DeckDraft = DeckDraft.new()
	draft.reset([_itunes("Rock")] as Array[Card])
	var relinked: Card = _itunes("")
	relinked.url = "http://x/new.m4a"
	check(draft.refresh_cards([relinked] as Array[Card]) == 1 and draft.cards[0].url.ends_with("new.m4a") and draft.cards[0].genre == "Rock", "a refreshed card without a genre keeps the old one")
	var regenred: Card = _itunes("Pop")
	check(draft.refresh_cards([regenred] as Array[Card]) == 1 and draft.cards[0].genre == "Pop", "one with a genre brings its own")


func _test_disabled_client() -> void:
	print("\n[GROUP] switched-off client")
	var found: Dictionary = await MusicBrainzClient.find_year("Queen", "Bohemian Rhapsody", "", BOHEMIAN_MS)
	check(not bool(found.ok) and str(found.get("genre", "x")).is_empty(), "a lookup fails at once, with no genre")
