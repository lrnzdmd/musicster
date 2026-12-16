extends Node

## The MusicBrainz web service (docs/LOCAL_MUSIC_PLAN.md, Phase 2): finds the first-release year
## and the genre of a song for `YearResolver` and `GenreResolver`, which decide what the answers mean.
##
## MusicBrainz asks every client for an identifying User-Agent and at most one request per
## second (https://musicbrainz.org/doc/MusicBrainz_API/Rate_Limiting), and turns away a client
## that goes faster with a 503. Both rules are kept here for every caller (the year check of
## `LocalMusicLibrary` and the artist search of `WebArtistResolver`): requests reserve a slot one
## after the other, however many coroutines ask at once. Year, genre and cover answers are cached in
## user://musicbrainz_cache.json, so a folder scanned twice asks only once. The covers themselves come
## from the Cover Art Archive (`fetch_cover`), another host with no such limit.

const API_URL: String = "https://musicbrainz.org/ws/2"
const CONTACT: String = "https://github.com/lrnzdmd/musicster"
const REQUEST_INTERVAL_MSEC: int = 1100
## Requests MusicBrainz turned away (503) are sent again this many times, each after a longer wait.
const RETRIES: int = 3
const RETRY_BACKOFF_SECONDS: float = 2.0
## A search of 100 recordings is 200-800 KB of JSON: on a slow line it needs more than a few seconds.
const TIMEOUT_SECONDS: float = 20.0
## Recordings read per search: a hit has hundreds, and the original is rarely among the first.
const RECORDING_LIMIT: int = 100
const RELEASE_GROUP_LIMIT: int = 25
const CACHE_PATH: String = "user://musicbrainz_cache.json"
## A song MusicBrainz did not know is asked again after this long: the database grows.
const NOT_FOUND_TTL_SECONDS: int = 30 * 86400

## False: nothing is asked and nothing is cached; every lookup fails at once (the tests).
var enabled: bool = true

var _next_request_msec: int = 0
## {cache key: {"year", "confidence", "genre", "cover_group", "ts"}}; year 0 = MusicBrainz does not
## know the song. An entry written before covers were asked has no "cover_group".
var _cache: Dictionary = {}
var _cache_loaded: bool = false


func user_agent() -> String:
	return "Musicster/%s ( %s )" % [ProjectSettings.get_setting("application/config/version", "0"), CONTACT]


## Reserves the next request slot at `now_msec` and returns how many milliseconds to wait for it.
func reserve_slot(now_msec: int) -> int:
	var slot: int = maxi(now_msec, _next_request_msec)
	_next_request_msec = slot + REQUEST_INTERVAL_MSEC
	return slot - now_msec


## GET `<API_URL>/<path>` as parsed JSON, in turn with every other request and retried when
## MusicBrainz is busy. {} when it answers "not found" (404), null when it cannot be reached.
func get_json(path: String) -> Variant:
	if not enabled:
		return null
	var url: String = "%s/%s%sfmt=json" % [API_URL, path, "&" if path.contains("?") else "?"]
	var headers: PackedStringArray = PackedStringArray(["User-Agent: " + user_agent(), "Accept: application/json"])
	for attempt in RETRIES + 1:
		var wait_msec: int = reserve_slot(Time.get_ticks_msec())
		if wait_msec > 0:
			await get_tree().create_timer(wait_msec / 1000.0).timeout
		var http: HTTPRequest = HTTPRequest.new()
		http.timeout = TIMEOUT_SECONDS
		add_child(http)
		if http.request(url, headers) != OK:
			http.queue_free()
			return null
		var res: Array = await http.request_completed
		http.queue_free()
		var status: int = int(res[1])
		if int(res[0]) == HTTPRequest.RESULT_SUCCESS and status == 200:
			return JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
		if status == 404:
			return {}
		if status != 503 or attempt == RETRIES:
			return null
		await get_tree().create_timer(RETRY_BACKOFF_SECONDS * float(attempt + 1)).timeout
	return null


## The first-release year, the genre and the cover of a song: {"ok", "year", "confidence", "genre",
## "cover_group"}. "ok" false means MusicBrainz could not be reached (nothing is cached then); year 0
## means no confident match, an empty genre that nobody voted one, an empty cover_group no release
## group to show. The ISRC is the exact key when the tags have one; the recording and single searches
## cover the rest. The genre costs one more request, a lookup of the matched recording that also lists
## its artists' genres (`GenreResolver`) and its releases (`CoverResolver`). `want_cover` asks again a
## song cached before covers were asked (only a card with no cover needs one).
func find_year(artist: String, title: String, isrc: String, duration_ms: int, want_cover: bool = false) -> Dictionary:
	var cached: Dictionary = cached_year(artist, title, isrc, want_cover)
	if not cached.is_empty():
		return cached
	var unreachable: Dictionary = {"ok": false, "year": 0, "confidence": 0.0, "genre": "", "cover_group": ""}
	if not enabled:
		return unreachable
	var answers: Array[Dictionary] = []
	if not isrc.is_empty():
		var by_isrc: Variant = await get_json("isrc/%s?inc=artist-credits" % isrc.uri_encode())
		if by_isrc == null:
			return unreachable
		answers.append(YearResolver.from_recordings(by_isrc, artist, title, duration_ms, true))
	var phrase: String = "recording:%s AND artist:%s" % [lucene_phrase(YearResolver.search_title(title)), lucene_phrase(YearResolver.search_artist(artist))]
	if answers.is_empty() or answers[0].is_empty():
		var recordings: Variant = await get_json("recording?query=%s&limit=%d" % [phrase.uri_encode(), RECORDING_LIMIT])
		if recordings == null:
			return unreachable
		answers.append(YearResolver.from_recordings(recordings, artist, title, duration_ms, false))
	var groups_query: String = "releasegroup:%s AND artist:%s" % [lucene_phrase(YearResolver.search_title(title)), lucene_phrase(YearResolver.search_artist(artist))]
	var groups: Variant = await get_json("release-group?query=%s&limit=%d" % [groups_query.uri_encode(), RELEASE_GROUP_LIMIT])
	if groups == null:
		return unreachable
	answers.append(YearResolver.from_release_groups(groups, artist, title))
	var genre: String = ""
	var cover_group: String = ""
	var recording: String = GenreResolver.recording_of(answers)
	if not recording.is_empty():
		var lookup: Variant = await get_json("recording/%s?inc=genres+artist-credits+releases+release-groups" % recording.uri_encode())
		if lookup == null:
			return unreachable
		genre = GenreResolver.from_recording(lookup)
		cover_group = CoverResolver.group_of_recording(lookup)
	if cover_group.is_empty():
		cover_group = CoverResolver.group_of_answers(answers)
	var found: Dictionary = YearResolver.earliest(answers)
	_remember(cache_key(artist, title, isrc), found, genre, cover_group)
	return {"ok": true, "year": int(found.get("year", 0)), "confidence": float(found.get("confidence", 0.0)), "genre": genre, "cover_group": cover_group}


## The front cover of a MusicBrainz release group from the Cover Art Archive (its redirects to the
## Internet Archive are followed), as image bytes; empty when it has none (404) or cannot be reached.
func fetch_cover(group_id: String) -> PackedByteArray:
	if not enabled or group_id.is_empty():
		return PackedByteArray()
	var http: HTTPRequest = HTTPRequest.new()
	http.timeout = TIMEOUT_SECONDS
	add_child(http)
	if http.request(CoverResolver.cover_url(group_id), PackedStringArray(["User-Agent: " + user_agent()])) != OK:
		http.queue_free()
		return PackedByteArray()
	var res: Array = await http.request_completed
	http.queue_free()
	if int(res[0]) != HTTPRequest.RESULT_SUCCESS or int(res[1]) != 200:
		return PackedByteArray()
	return res[3]


## The cached answer of `find_year` for a song, or {} when it was never asked (or a "not found"
## has expired, or the song was found before genres were asked). Synchronous: the scan applies
## known years and genres before the cards are listed. With `want_cover`, an entry that was cached
## before covers were asked counts as never asked.
func cached_year(artist: String, title: String, isrc: String, want_cover: bool = false) -> Dictionary:
	if not enabled:
		return {}
	_load_cache()
	var entry: Variant = _cache.get(cache_key(artist, title, isrc))
	if not entry is Dictionary:
		return {}
	var year: int = int(entry.get("year", 0))
	if year <= 0 and int(Time.get_unix_time_from_system()) - int(entry.get("ts", 0)) >= NOT_FOUND_TTL_SECONDS:
		return {}
	if year > 0 and not entry.has("genre"):
		return {}
	if year > 0 and want_cover and not entry.has("cover_group"):
		return {}
	return {"ok": true, "year": year, "confidence": float(entry.get("confidence", 0.0)), "genre": str(entry.get("genre", "")),
		"cover_group": str(entry.get("cover_group", ""))}


## The ISRC when there is one (it names the recording), the song key otherwise.
static func cache_key(artist: String, title: String, isrc: String) -> String:
	return "isrc:" + isrc.to_upper() if not isrc.is_empty() else Card.make_key(artist, title)


## A quoted Lucene phrase: inside quotes only the quote and the backslash need escaping.
static func lucene_phrase(text: String) -> String:
	return "\"%s\"" % text.replace("\\", "\\\\").replace("\"", "\\\"")


func _remember(key: String, found: Dictionary, genre: String, cover_group: String) -> void:
	_load_cache()
	_cache[key] = {
		"year": int(found.get("year", 0)),
		"confidence": float(found.get("confidence", 0.0)),
		"genre": genre,
		"cover_group": cover_group,
		"ts": int(Time.get_unix_time_from_system()),
	}
	var file: FileAccess = FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(_cache))


func _load_cache() -> void:
	if _cache_loaded:
		return
	_cache_loaded = true
	if not FileAccess.file_exists(CACHE_PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(CACHE_PATH))
	if data is Dictionary:
		_cache = data
