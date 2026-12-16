extends Node

## The cover of a local file that has none (2026-10-18): the release group `CoverResolver` picks
## from a MusicBrainz recording lookup (the original album, not the single or a best-of), the group
## a release-group search dates the song with, the Cover Art Archive address, the precedence of a
## cover the card already has, the `cover_group` entry of `MusicBrainzClient`'s cache, and the
## merges that must not drop a fetched cover.
##
## No network: the lookup is a real answer (CC0 data) saved in tests/fixtures/musicbrainz/, trimmed
## to the fields the resolver reads. The client is switched off, and the cache test swaps the
## in-memory cache only, so nothing reads or writes the developer's user://musicbrainz_cache.json
## or the art cache.
##
## Run: godot --headless --path godot res://tests/test_cover_resolver.tscn

const FIXTURES: String = "res://tests/fixtures/musicbrainz/"
const OPERA_GROUP: String = "6b47c9a0-b9e1-3df9-a5e8-50a6ce0dbdbd"
const GREATEST_HITS_GROUP: String = "69ce61c8-127f-3809-95d8-62fdf3ae1347"
const LOCAL_COVER: String = "localart://0123456789abcdef0123456789abcdef"

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	MusicBrainzClient.enabled = false
	_test_group_of_recording()
	_test_ranking()
	_test_group_of_answers()
	_test_apply()
	_test_keep_cover()
	_test_cache()
	await _test_disabled_client()
	print("COVER RESOLVER TEST RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _fixture(file_name: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(FIXTURES + file_name))


func _release(group_id: String, primary: String, secondary: Array, date: String, status: String = "Official") -> Dictionary:
	return {"status": status, "release-group": {"id": group_id, "primary-type": primary, "secondary-types": secondary, "first-release-date": date}}


func _local(art_url: String) -> Card:
	var c: Card = Card.new()
	c.source = Card.SOURCE_LOCAL
	c.local_path = "C:/m/br.mp3"
	c.artist = "Queen"
	c.title = "Bohemian Rhapsody"
	c.year = 1975
	c.art_url = art_url
	return c


func _test_group_of_recording() -> void:
	print("\n[GROUP] the release group of a recording lookup")
	var lookup: Variant = _fixture("recording_lookup_releases_bohemian_rhapsody.json")
	check(lookup is Dictionary and (lookup.get("releases") as Array).size() == 25, "the saved lookup loads with its releases")
	check(CoverResolver.group_of_recording(lookup) == OPERA_GROUP, "a hit shows its original album, not the single or Greatest Hits")
	check(CoverResolver.group_of_recording({}) == "" and CoverResolver.group_of_recording(null) == "", "no releases, no group")


func _test_ranking() -> void:
	print("\n[GROUP] what wins")
	var single_first: Dictionary = {"releases": [_release("single", "Single", [], "1975"), _release("album", "Album", [], "1975-11-21")]}
	check(CoverResolver.group_of_recording(single_first) == "album", "an album beats an earlier single")
	var best_of: Dictionary = {"releases": [_release("hits", "Album", ["Compilation"], "1981"), _release("single", "Single", [], "1978")]}
	check(CoverResolver.group_of_recording(best_of) == "single", "a compilation is never picked while something else is there")
	var only_best_of: Dictionary = {"releases": [_release(GREATEST_HITS_GROUP, "Album", ["Compilation"], "1981")]}
	check(CoverResolver.group_of_recording(only_best_of) == GREATEST_HITS_GROUP, "a compilation alone is still a cover")
	var bootleg: Dictionary = {"releases": [_release("bootleg", "Album", [], "1974", "Bootleg"), _release("album", "Album", [], "1975")]}
	check(CoverResolver.group_of_recording(bootleg) == "album", "an official release beats a bootleg")
	var albums: Dictionary = {"releases": [_release("later", "Album", [], "1990"), _release("earlier", "Album", [], "1975")]}
	check(CoverResolver.group_of_recording(albums) == "earlier", "between two albums, the earlier one")
	check(CoverResolver.cover_url(OPERA_GROUP) == "https://coverartarchive.org/release-group/%s/front-250" % OPERA_GROUP, "the Cover Art Archive address, 250 px")


func _test_group_of_answers() -> void:
	print("\n[GROUP] the group a release-group search dated the song with")
	var single: Dictionary = YearResolver.from_release_groups(_fixture("release_group_search_bohemian_rhapsody.json"), "Queen", "Bohemian Rhapsody")
	check(int(single.get("year", 0)) == 1975 and not str(single.get("group", "")).is_empty(), "the dated single carries its group id")
	check(CoverResolver.group_of_answers([{}, {"year": 1975, "confidence": 1.0}, single] as Array[Dictionary]) == str(single.group), "the first answer with a group is used")
	check(CoverResolver.group_of_answers([] as Array[Dictionary]) == "", "no answers, no group")


func _test_apply() -> void:
	print("\n[GROUP] a cover the card has wins")
	var bare: Card = _local("")
	var covered: Card = CoverResolver.apply(bare, LOCAL_COVER)
	check(covered != null and covered.art_url == LOCAL_COVER and bare.art_url.is_empty(), "a card without a cover gets a copy with the fetched one")
	check(CoverResolver.apply(_local("localart://embedded"), LOCAL_COVER) == null, "the cover embedded in the file is kept")
	check(CoverResolver.apply(bare, "") == null, "nothing fetched, nothing changes")


func _test_keep_cover() -> void:
	print("\n[GROUP] merges keep a fetched cover")
	var rescanned: Card = _local("")
	check(CoverResolver.keep_cover(rescanned, _local(LOCAL_COVER)).art_url == LOCAL_COVER, "a rescanned file without a cover keeps the fetched one")
	check(CoverResolver.keep_cover(rescanned, _local("https://is1-ssl.mzstatic.com/x/100x100bb.jpg")).art_url.is_empty(), "an iTunes art url is not carried onto a local card")
	check(CoverResolver.keep_cover(_local("localart://own"), _local(LOCAL_COVER)).art_url == "localart://own", "a card with a cover keeps its own")
	check(SongLibrary._merge(_local(LOCAL_COVER), _local("")).art_url == LOCAL_COVER, "the library merge keeps the fetched cover")
	var draft: DeckDraft = DeckDraft.new()
	draft.reset([_local(LOCAL_COVER)] as Array[Card])
	check(draft.refresh_cards([_local("")] as Array[Card]) == 1 and draft.cards[0].art_url == LOCAL_COVER, "a deck refresh keeps the fetched cover")


func _test_cache() -> void:
	print("\n[GROUP] cache")
	var saved: Dictionary = MusicBrainzClient._cache
	var saved_loaded: bool = MusicBrainzClient._cache_loaded
	MusicBrainzClient._cache_loaded = true
	MusicBrainzClient.enabled = true
	var key: String = MusicBrainzClient.cache_key("Queen", "Bohemian Rhapsody", "")
	var now: int = int(Time.get_unix_time_from_system())
	MusicBrainzClient._cache = {key: {"year": 1975, "confidence": 1.0, "genre": "rock", "ts": now}}
	check(int(MusicBrainzClient.cached_year("Queen", "Bohemian Rhapsody", "").get("year", 0)) == 1975, "an entry from before covers still answers the year and the genre")
	check(MusicBrainzClient.cached_year("Queen", "Bohemian Rhapsody", "", true).is_empty(), "a card without a cover asks that song again")
	MusicBrainzClient._cache[key]["cover_group"] = OPERA_GROUP
	check(str(MusicBrainzClient.cached_year("Queen", "Bohemian Rhapsody", "", true).get("cover_group", "")) == OPERA_GROUP, "a cached answer has the cover group")
	MusicBrainzClient._cache[key]["cover_group"] = ""
	check(not MusicBrainzClient.cached_year("Queen", "Bohemian Rhapsody", "", true).is_empty(), "a song asked with no group to show is not asked again")
	MusicBrainzClient.enabled = false
	MusicBrainzClient._cache = saved
	MusicBrainzClient._cache_loaded = saved_loaded


func _test_disabled_client() -> void:
	print("\n[GROUP] switched-off client")
	check((await MusicBrainzClient.fetch_cover(OPERA_GROUP)).is_empty(), "no download when the client is off")
	check((await LocalMusicLibrary.with_fetched_cover(_local(""), OPERA_GROUP)) == null, "no cover, no new card")
	check((await LocalMusicLibrary.with_fetched_cover(_local(""), "")) == null, "no group, nothing is asked")
	var found: Dictionary = await MusicBrainzClient.find_year("Queen", "Bohemian Rhapsody", "", 355000, true)
	check(not bool(found.ok) and str(found.get("cover_group", "x")).is_empty(), "a failed lookup has no cover group")
