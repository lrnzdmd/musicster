extends Node

## The right year of a local card (docs/LOCAL_MUSIC_PLAN.md, Phase 2): the precedence of
## `YearResolver` (hand-corrected -> MusicBrainz -> original-release tag -> year tag), the
## conflict badge threshold, the reading of saved MusicBrainz answers and the request spacing of
## `MusicBrainzClient`.
##
## No network: the answers are real MusicBrainz responses (CC0 data) saved in
## tests/fixtures/musicbrainz/, trimmed to the fields the resolver reads. The client is switched
## off, so nothing reads or writes the developer's user://musicbrainz_cache.json.
##
## Run: godot --headless --path godot res://tests/test_year_resolver.tscn

const FIXTURES: String = "res://tests/fixtures/musicbrainz/"
## The length of the album version of Bohemian Rhapsody, as a file of it would report.
const BOHEMIAN_MS: int = 355000

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	MusicBrainzClient.enabled = false
	_test_tags()
	_test_recordings()
	_test_release_groups()
	_test_isrc_and_earliest()
	_test_apply()
	_test_who_may_edit()
	_test_search_text()
	_test_card_fields()
	_test_rate_limit()
	await _test_disabled_client()
	print("YEAR RESOLVER TEST RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _fixture(file_name: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(FIXTURES + file_name))


func _local_card(year: int, source: String, tag_year: int) -> Card:
	var c: Card = Card.new()
	c.source = Card.SOURCE_LOCAL
	c.local_path = "C:/m/br.mp3"
	c.artist = "Queen"
	c.title = "Bohemian Rhapsody"
	c.year = year
	c.year_source = source
	c.tag_year = tag_year
	return c


## A one-entity answer: a recording (or a release group with `primary`) of `artist` and `title`.
func _entity(artist: String, title: String, date: String, extra: Dictionary = {}) -> Dictionary:
	var entity: Dictionary = {"score": 100, "title": title, "first-release-date": date,
		"artist-credit": [{"name": artist, "artist": {"name": artist}}]}
	entity.merge(extra, true)
	return entity


func _test_tags() -> void:
	print("\n[GROUP] tags")
	var both: Dictionary = YearResolver.from_tags(1975, 2011)
	check(int(both.year) == 1975 and both.source == YearResolver.SOURCE_TAG_ORIGINAL, "the original-release tag wins over the year tag")
	var plain: Dictionary = YearResolver.from_tags(0, 2011)
	check(int(plain.year) == 2011 and plain.source == YearResolver.SOURCE_TAG, "without it, the year tag")
	check(float(both.confidence) > float(plain.confidence), "the original-release tag is surer")
	var none: Dictionary = YearResolver.from_tags(0, 0)
	check(int(none.year) == 0 and str(none.source).is_empty(), "no tag, no year")
	check(float(plain.confidence) < YearResolver.CONFIDENT and float(both.confidence) < YearResolver.CONFIDENT, "a tag is never as sure as a confident MusicBrainz match")


func _test_recordings() -> void:
	print("\n[GROUP] recording search")
	var answer: Variant = _fixture("recording_search_bohemian_rhapsody.json")
	check(answer is Dictionary and _array(answer, "recordings").size() == 7, "the saved answer loads")
	var found: Dictionary = YearResolver.from_recordings(answer, "Queen", "Bohemian Rhapsody", BOHEMIAN_MS, false)
	# The live takes (1979, 1986) are dropped by their disambiguation; the earliest studio one is 1976.
	check(int(found.get("year", 0)) == 1976, "the earliest studio recording, live takes skipped (got %s)" % found)
	check(float(found.get("confidence", 0.0)) >= YearResolver.CONFIDENT, "an exact title and artist are confident")
	check(YearResolver.from_recordings(answer, "Panic! at the Disco", "Bohemian Rhapsody", BOHEMIAN_MS, false).is_empty(), "another artist's song is not this one")
	check(YearResolver.from_recordings(answer, "Queen", "Killer Queen", BOHEMIAN_MS, false).is_empty(), "another title is not this one")
	var edits: Dictionary = {"recordings": [
		_entity("Queen", "Bohemian Rhapsody", "1970", {"length": 120000}),
		_entity("Queen", "Bohemian Rhapsody", "1990", {"length": 350000}),
	]}
	check(int(YearResolver.from_recordings(edits, "Queen", "Bohemian Rhapsody", BOHEMIAN_MS, false).get("year", 0)) == 1990, "a recording of another length (an edit) is skipped")
	check(int(YearResolver.from_recordings(edits, "Queen", "Bohemian Rhapsody", 0, false).get("year", 0)) == 1970, "without the file's length, every length counts")
	var unsure: Dictionary = {"recordings": [_entity("Queen", "Bohemian Rhapsody", "1975", {"score": 60})]}
	check(YearResolver.from_recordings(unsure, "Queen", "Bohemian Rhapsody", 0, false).is_empty(), "a low search score is not confident")
	check(YearResolver.from_recordings(null, "Queen", "Bohemian Rhapsody", 0, false).is_empty() and YearResolver.from_recordings({}, "Queen", "Bohemian Rhapsody", 0, false).is_empty(), "no answer, no year")
	var nulls: Dictionary = {"recordings": [{"title": "Bohemian Rhapsody", "length": null, "score": null, "first-release-date": null, "artist-credit": null}]}
	check(YearResolver.from_recordings(nulls, "Queen", "Bohemian Rhapsody", 0, true).is_empty(), "null fields are read as absent")


func _test_release_groups() -> void:
	print("\n[GROUP] release-group search")
	var answer: Variant = _fixture("release_group_search_bohemian_rhapsody.json")
	var found: Dictionary = YearResolver.from_release_groups(answer, "Queen", "Bohemian Rhapsody")
	check(int(found.get("year", 0)) == 1975, "the 1975 single (got %s)" % found)
	var later: Dictionary = {"release-groups": [
		_entity("Queen", "Bohemian Rhapsody", "1970", {"primary-type": "Single", "secondary-types": ["Compilation"]}),
		_entity("Queen", "Bohemian Rhapsody", "1971", {"primary-type": "Album"}),
		_entity("Queen", "Bohemian Rhapsody", "1992", {"primary-type": "Single"}),
	]}
	check(int(YearResolver.from_release_groups(later, "Queen", "Bohemian Rhapsody").get("year", 0)) == 1992, "a compilation single and an album named after the song are skipped")
	check(YearResolver.from_release_groups(answer, "Queen", "These Are the Days of Our Lives").is_empty(), "a double A-side title is not the song")


func _test_isrc_and_earliest() -> void:
	print("\n[GROUP] ISRC and the earliest answer")
	var by_isrc: Dictionary = YearResolver.from_recordings(_fixture("isrc_GBUM71029604.json"), "Queen", "Bohemian Rhapsody", BOHEMIAN_MS, true)
	check(int(by_isrc.get("year", 0)) == 1975 and is_equal_approx(float(by_isrc.confidence), 1.0), "the ISRC names the 1975 recording")
	var recordings: Dictionary = {"year": 1976, "confidence": 1.0}
	var single: Dictionary = {"year": 1975, "confidence": 0.9}
	check(int(YearResolver.earliest([recordings, {}, single] as Array[Dictionary]).year) == 1975, "the earliest answer wins")
	check(is_equal_approx(float(YearResolver.earliest([{"year": 1975, "confidence": 0.9}, {"year": 1975, "confidence": 1.0}] as Array[Dictionary]).confidence), 1.0), "on the same year, the surer answer")
	check(YearResolver.earliest([] as Array[Dictionary]).is_empty(), "no answers, no year")


func _test_apply() -> void:
	print("\n[GROUP] precedence on a card")
	var tagged: Card = _local_card(1992, YearResolver.SOURCE_TAG, 1992)
	var found: Dictionary = {"ok": true, "year": 1975, "confidence": 0.95}
	var fresh: Card = YearResolver.apply(tagged, found)
	check(fresh != null and fresh != tagged and fresh.year == 1975 and fresh.year_source == YearResolver.SOURCE_MUSICBRAINZ, "a confident MusicBrainz year replaces the tag year")
	check(fresh != null and fresh.tag_year == 1992 and is_equal_approx(fresh.year_confidence, 0.95) and fresh.is_local(), "the tag year and the local fields are kept")
	check(tagged.year == 1992, "the card itself is not changed (undo keeps it)")
	check(YearResolver.apply(fresh, found) == null, "the same answer twice changes nothing")
	check(YearResolver.apply(tagged.with_year(1980), found) == null, "a hand-corrected year wins over MusicBrainz")
	check(YearResolver.apply(tagged, {"ok": true, "year": 1975, "confidence": 0.5}) == null, "an unsure match keeps the tags")
	check(YearResolver.apply(tagged, {"ok": true, "year": 0, "confidence": 0.0}) == null and YearResolver.apply(tagged, {}) == null, "no match keeps the tags")
	var confirmed: Card = YearResolver.apply(_local_card(1975, YearResolver.SOURCE_TAG_ORIGINAL, 1975), found)
	check(confirmed != null and confirmed.year == 1975 and confirmed.year_source == YearResolver.SOURCE_MUSICBRAINZ, "a tag year MusicBrainz confirms is marked as confirmed")


func _test_who_may_edit() -> void:
	print("\n[GROUP] who may describe a song")
	var found: Card = _local_card(1975, YearResolver.SOURCE_MUSICBRAINZ, 1992)
	check(not found.info_editable() and not found.year_editable(), "a file MusicBrainz recognised is locked")
	var tagged: Card = _local_card(1992, YearResolver.SOURCE_TAG, 1992)
	check(tagged.info_editable() and tagged.year_editable(), "a file MusicBrainz did not recognise can be described")
	var bare: Card = _local_card(0, "", 0)
	check(bare.info_editable(), "so can a file with no information at all")
	var itunes: Card = Card.from_dict({"artist": "A", "title": "T", "year": 1990, "url": "http://x/t.m4a"})
	check(not itunes.info_editable() and itunes.year_editable(), "an iTunes card keeps only the year correction")
	var described: Card = bare.with_info("  Curtis Schiumetta ", "Glorius ", 2019)
	check(described.artist == "Curtis Schiumetta" and described.title == "Glorius" and described.year == 2019, "the player's title, artist and year, trimmed")
	check(described.song_key == Card.make_key("Curtis Schiumetta", "Glorius") and described.song_key != bare.song_key, "a described song is a new song for the library and the deck")
	check(described.year_fixed and described.year_source == YearResolver.SOURCE_USER and described.is_local() and described.local_path == bare.local_path, "it keeps its file and is marked as the player's")
	check(YearResolver.apply(described, {"ok": true, "year": 1975, "confidence": 1.0}) == null, "MusicBrainz never overwrites what the player wrote")
	check(described.info_editable(), "and the player can change it again")
	check(bare.artist == "Queen" and bare.year == 0 and not bare.year_fixed, "the card itself is not changed")


func _test_search_text() -> void:
	print("\n[GROUP] search text")
	check(YearResolver.search_title("Bohemian Rhapsody (Remastered 2011)") == "Bohemian Rhapsody", "bracketed notes leave the search title")
	check(YearResolver.search_title("Bohemian Rhapsody - 2011 Remaster") == "Bohemian Rhapsody", "a remaster suffix leaves it")
	check(YearResolver.search_title("Ob-La-Di, Ob-La-Da") == "Ob-La-Di, Ob-La-Da", "a dash inside a title stays")
	check(YearResolver.search_title("(Untitled)") == "(Untitled)", "a title that is only a note is kept whole")
	check(YearResolver.search_artist("Mark Ronson feat. Bruno Mars") == "Mark Ronson", "a featured artist leaves the search artist")
	var single: Dictionary = YearResolver.from_release_groups(_fixture("release_group_search_bohemian_rhapsody.json"), "Queen", "Bohemian Rhapsody (Remastered 2011)")
	check(int(single.get("year", 0)) == 1975, "a remastered file title still matches the original")
	check(MusicBrainzClient.lucene_phrase("Say \"Hi\" \\o/") == "\"Say \\\"Hi\\\" \\\\o/\"", "a phrase escapes quotes and backslashes")
	check(MusicBrainzClient.cache_key("Queen", "Bohemian Rhapsody", "gbum71029604") == "isrc:GBUM71029604", "an ISRC is the cache key")
	check(MusicBrainzClient.cache_key("Queen", "Bohemian Rhapsody", "") == Card.make_key("Queen", "Bohemian Rhapsody"), "otherwise the song key")
	check(MusicBrainzClient.user_agent().begins_with("Musicster/") and MusicBrainzClient.user_agent().contains(MusicBrainzClient.CONTACT), "the User-Agent names the game and a contact")


func _test_card_fields() -> void:
	print("\n[GROUP] card fields")
	var c: Card = _local_card(1975, YearResolver.SOURCE_MUSICBRAINZ, 1992)
	c.isrc = "GBUM71029604"
	var back: Card = Card.from_dict(c.to_dict())
	check(back.tag_year == 1992 and back.isrc == "GBUM71029604" and back.year_source == YearResolver.SOURCE_MUSICBRAINZ, "the tag year and the ISRC are saved")
	check(c.duplicate_full().tag_year == 1992 and c.with_year(1975).isrc == "GBUM71029604", "copies keep them")
	var itunes: Card = Card.from_dict({"artist": "A", "title": "T", "year": 1990, "url": "http://x/t.m4a"})
	check(itunes.to_dict().keys() == ["year", "artist", "title", "url", "artUrl"], "an iTunes card still writes the same keys as before")


func _test_rate_limit() -> void:
	print("\n[GROUP] one request a second")
	var saved: int = MusicBrainzClient._next_request_msec
	MusicBrainzClient._next_request_msec = 0
	var step: int = MusicBrainzClient.REQUEST_INTERVAL_MSEC
	check(step >= 1000, "requests are at least a second apart")
	check(MusicBrainzClient.reserve_slot(5000) == 0, "the first request goes at once")
	check(MusicBrainzClient.reserve_slot(5000) == step, "a second one asked at the same moment waits one interval")
	check(MusicBrainzClient.reserve_slot(5000) == 2 * step, "a third one waits two: callers queue up")
	check(MusicBrainzClient.reserve_slot(5000 + 3 * step + 1) == 0, "after a pause, no wait")
	MusicBrainzClient._next_request_msec = saved


func _test_disabled_client() -> void:
	print("\n[GROUP] switched-off client")
	check(await MusicBrainzClient.get_json("recording?query=x") == null, "no request is sent")
	var found: Dictionary = await MusicBrainzClient.find_year("Queen", "Bohemian Rhapsody", "", BOHEMIAN_MS)
	check(not bool(found.ok), "a lookup fails at once")
	check(MusicBrainzClient.cached_year("Queen", "Bohemian Rhapsody", "").is_empty(), "the cache is not read")
	var results: Array = []
	var on_checked: Callable = func(updated: Array[Card], unreachable: bool, cancelled: bool) -> void:
		results.append([updated.size(), unreachable, cancelled])
	LocalMusicLibrary.years_checked.connect(on_checked)
	LocalMusicLibrary.check_years([_local_card(1992, YearResolver.SOURCE_TAG, 1992)] as Array[Card])
	LocalMusicLibrary.years_checked.disconnect(on_checked)
	check(results.size() == 1 and results[0] == [0, true, false], "the year check stops at once and says MusicBrainz is unreachable")
	check(not LocalMusicLibrary.is_checking_years, "and is ready for the next one")


func _array(dict: Variant, key: String) -> Array:
	return dict.get(key, []) if dict is Dictionary else []
