extends SceneTree

## DEV TOOL — fills in the genre of the cards of an existing decks folder, from iTunes.
##
## Decks made before `Card.genre` existed have no genre, so their cards show no genre icon. This
## asks the iTunes Search API once per artist (up to 200 of their songs) and settles each card by
## its preview URL, then by its title, and only then with a search for that one song; a card still
## unmatched takes the artist's most frequent genre. A card that already has a genre is left alone,
## so the tool can be run again after an interruption.
##
##   godot --headless --path godot --script res://tools/dev/genre_backfill.gd
##       every deck of godot/decks/ (the editor's decks folder) and its library.json
##   ... -- --dir=<path>               another decks folder (an export's decks/ next to the .exe)
##   ... -- --only=mio.json,altro.json only these files of the folder
##   ... -- --country=IT               iTunes storefront (the game's: IT, US or ES)
##   ... -- --dry-run                  asks and reports, writes nothing
##   ... -- --verbose                  one line per card
##
## Every file it changes is first copied to <dir>/_genre_backup/ (once: a rerun keeps the oldest
## copy). A file is written the way the game writes it (`Deck.to_dict`, the library's `songs`).

## ItunesClient's values: that autoload cannot be preloaded here, it needs SettingsManager at compile time.
const SEARCH_URL: String = "https://itunes.apple.com/search"
const USER_AGENT: String = "iTunes/12.11.3"
const LIBRARY_FILE: String = "library.json"
const BACKUP_DIR: String = "_genre_backup"
## Seconds between requests; doubled (up to MAX_PAUSE) each time Apple throttles.
const MAX_PAUSE: float = 4.0
const RETRIES: int = 5

var _country: String = "IT"
var _dry_run: bool = false
var _verbose: bool = false
var _pause: float = 0.35
var _requests: int = 0
## Preview URL -> genre of every song any search returned, shared across files.
var _genre_by_url: Dictionary = {}


func _initialize() -> void:
	var dir: String = ProjectSettings.globalize_path("res://").path_join("decks")
	var only: PackedStringArray = []
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--dir="):
			dir = arg.trim_prefix("--dir=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",", false)
		elif arg.begins_with("--country="):
			_country = arg.trim_prefix("--country=").to_upper()
		elif arg == "--dry-run":
			_dry_run = true
		elif arg == "--verbose":
			_verbose = true
	_run(dir, only)


func _run(dir: String, only: PackedStringArray) -> void:
	await process_frame # the root joins the tree only once the loop runs; HTTPRequest needs it
	var files: Array[String] = _files(dir, only)
	if files.is_empty():
		printerr("[genre_backfill] no deck files in ", dir)
		quit(1)
		return
	print("[genre_backfill] %s, storefront %s%s" % [dir, _country, " (dry run)" if _dry_run else ""])
	var filled: int = 0
	for path: String in files:
		filled += await _backfill_file(path, dir)
	print("[genre_backfill] done: %d cards filled, %d requests" % [filled, _requests])
	quit(0)


## The deck files of `dir` (library last, so it reuses what the decks already found).
func _files(dir: String, only: PackedStringArray) -> Array[String]:
	var files: Array[String] = []
	var has_library: bool = false
	for file_name: String in DirAccess.get_files_at(dir):
		if not file_name.ends_with(".json") or (not only.is_empty() and not only.has(file_name)):
			continue
		if file_name == LIBRARY_FILE:
			has_library = true
		else:
			files.append(dir.path_join(file_name))
	files.sort()
	if has_library:
		files.append(dir.path_join(LIBRARY_FILE))
	return files


## Fills one file; returns how many of its cards got a genre.
func _backfill_file(path: String, dir: String) -> int:
	var is_library: bool = path.get_file() == LIBRARY_FILE
	var deck: Deck = null
	var cards: Array[Card] = []
	if is_library:
		cards = _read_library(path)
	else:
		deck = Deck.load_json(path)
		cards = deck.cards
	var by_artist: Dictionary = {}
	for card: Card in cards:
		# A local MP3 takes its genre from MusicBrainz when it is imported, never from iTunes.
		if card != null and card.genre.is_empty() and not card.artist.is_empty() and not card.is_local():
			var key: String = FuzzyMatcher.clean_string(card.artist)
			if not by_artist.has(key):
				by_artist[key] = [] as Array[Card]
			by_artist[key].append(card)
	var missing: int = 0
	for group: Array[Card] in by_artist.values():
		missing += group.size()
	print("[genre_backfill] %s: %d cards, %d without a genre, %d artists" % [path.get_file(), cards.size(), missing, by_artist.size()])
	var filled: int = 0
	for key: String in by_artist:
		filled += await _resolve_artist(key, by_artist[key])
	print("[genre_backfill] %s: %d filled, %d left without" % [path.get_file(), filled, missing - filled])
	if filled > 0 and not _dry_run:
		_backup(path, dir)
		var data: Dictionary = _library_dict(cards) if is_library else deck.to_dict()
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			printerr("[genre_backfill] cannot write ", path, ": ", error_string(FileAccess.get_open_error()))
			return 0
		file.store_string(JSON.stringify(data, "\t"))
		file.close()
	return filled


## Gives a genre to the cards of one artist; returns how many got one.
func _resolve_artist(artist_key: String, group: Array[Card]) -> int:
	var by_title: Dictionary = {}
	var tally: Dictionary = {}
	var searched: bool = false
	var filled: int = 0
	for card: Card in group:
		var genre: String = str(_genre_by_url.get(card.url, ""))
		var how: String = "url"
		if genre.is_empty() and not searched:
			searched = true
			for song: Dictionary in await _search(card.artist, true):
				if not _same_artist(artist_key, str(song.get("artistName", ""))):
					continue
				var song_genre: String = _remember(song)
				if song_genre.is_empty():
					continue
				var title_key: String = FuzzyMatcher.clean_string(str(song.get("trackName", "")))
				if not title_key.is_empty() and not by_title.has(title_key):
					by_title[title_key] = song_genre
				tally[song_genre] = int(tally.get(song_genre, 0)) + 1
			genre = str(_genre_by_url.get(card.url, ""))
		if genre.is_empty():
			how = "title"
			genre = str(by_title.get(FuzzyMatcher.clean_string(card.title), ""))
		if genre.is_empty():
			how = "search"
			for song: Dictionary in await _search("%s %s" % [card.artist, card.title], false):
				if _same_artist(artist_key, str(song.get("artistName", ""))):
					genre = _remember(song)
					if not genre.is_empty():
						break
		if genre.is_empty() and not tally.is_empty():
			how = "artist"
			genre = _most_frequent(tally)
		if genre.is_empty():
			if _verbose:
				print("    %s - %s: not found" % [card.artist, card.title])
			continue
		card.genre = genre
		filled += 1
		if _verbose:
			print("    %s - %s: %s (%s)" % [card.artist, card.title, genre, how])
	return filled


## Records a search result's genre under its preview URL and returns it.
func _remember(song: Dictionary) -> String:
	var genre: String = str(song.get("primaryGenreName", "")).strip_edges()
	var preview: String = str(song.get("previewUrl", ""))
	if not genre.is_empty() and not preview.is_empty():
		_genre_by_url[preview] = genre
	return genre


## The same artist under another credit: equal names, or two names of two or more words that share
## their first two ("buddy holly crickets" / "buddy holly"; a one-word name must match exactly).
func _same_artist(artist_key: String, name: String) -> bool:
	var other: String = FuzzyMatcher.clean_string(name)
	if other.is_empty() or artist_key.is_empty():
		return false
	if other == artist_key:
		return true
	var a: PackedStringArray = artist_key.split(" ", false)
	var b: PackedStringArray = other.split(" ", false)
	return a.size() >= 2 and b.size() >= 2 and a[0] == b[0] and a[1] == b[1]


func _most_frequent(tally: Dictionary) -> String:
	var best: String = ""
	for genre: String in tally:
		if best.is_empty() or int(tally[genre]) > int(tally[best]):
			best = genre
	return best


## iTunes Search for songs: the artist's catalogue (`by_artist`) or one free-text query.
func _search(term: String, by_artist: bool) -> Array:
	var url: String = "%s?term=%s&entity=song&limit=%d&country=%s%s" % [
		SEARCH_URL, term.uri_encode(), 200 if by_artist else 10, _country,
		"&attribute=artistTerm" if by_artist else ""
	]
	for attempt: int in range(RETRIES):
		var res: Dictionary = await _http_get(url)
		await create_timer(_pause).timeout
		if res.status == 403 or res.status == 429:
			_pause = minf(_pause * 2.0, MAX_PAUSE)
			var wait: float = 5.0 * float(attempt + 1)
			print("[genre_backfill] throttled by iTunes, waiting %.0fs (pause now %.2fs)" % [wait, _pause])
			await create_timer(wait).timeout
			continue
		if res.json is Dictionary and res.json.get("results") is Array:
			return res.json["results"]
		return []
	return []


func _http_get(url: String) -> Dictionary:
	_requests += 1
	var http: HTTPRequest = HTTPRequest.new()
	http.timeout = 10.0
	root.add_child(http)
	if http.request(url, PackedStringArray(["User-Agent: " + USER_AGENT])) != OK:
		http.queue_free()
		return {"status": 0, "json": null}
	var res: Array = await http.request_completed
	http.queue_free()
	var status: int = int(res[1]) if int(res[0]) == HTTPRequest.RESULT_SUCCESS else 0
	var json: Variant = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8()) if status == 200 else null
	return {"status": status, "json": json}


## The library's cards, read as `DecksManager` reads them.
func _read_library(path: String) -> Array[Card]:
	var cards: Array[Card] = []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var raw_list: Variant = data.get("songs", []) if data is Dictionary else data
	if raw_list is Array:
		for item: Variant in raw_list:
			if item is Dictionary:
				var card: Card = Card.from_dict(item)
				if not card.artist.is_empty() and not card.title.is_empty():
					cards.append(card)
	return cards


## The library as `DecksManager.save_library` writes it (one entry per song).
func _library_dict(cards: Array[Card]) -> Dictionary:
	var seen: Dictionary = {}
	var songs: Array = []
	for card: Card in cards:
		if not seen.has(card.song_key):
			seen[card.song_key] = true
			songs.append(card.to_dict())
	return {"version": 1, "total_count": songs.size(), "songs": songs}


func _backup(path: String, dir: String) -> void:
	var backup_dir: String = dir.path_join(BACKUP_DIR)
	DirAccess.make_dir_recursive_absolute(backup_dir)
	var target: String = backup_dir.path_join(path.get_file())
	if not FileAccess.file_exists(target):
		DirAccess.copy_absolute(path, target)
