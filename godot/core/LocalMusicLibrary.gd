extends Node

## The players' own MP3s (docs/LOCAL_MUSIC_PLAN.md, Phase 1): scans a folder on a thread and
## turns every file into a local `Card`. The signals follow `ItunesClient.batch_*`, so the deck
## builder drives both imports the same way.
##
## Only the head and the tail of each file are read (tags, first frames, trailer); the whole
## file is read only when a clip is cut. Nothing here writes the song library: the caller adds
## the cards (`SongLibrary.add_cards`), so a test can scan without touching `decks/library.json`.

signal scan_progress(current: int, total: int, file_name: String)
signal scan_completed(cards: Array[Card], failed: Array[String])
signal scan_cancelled
signal year_progress(current: int, total: int, song: String)
signal years_checked(updated: Array[Card], unreachable: bool, cancelled: bool)

const EXTENSIONS: PackedStringArray = ["mp3"]
## Bytes read after the ID3v2 tag: enough for the first frames and a Xing/VBRI header.
const HEAD_AUDIO_BYTES: int = 64 * 1024
## An ID3v2 tag larger than this (a huge embedded cover) is read only up to here.
const MAX_HEAD_BYTES: int = 16 * 1024 * 1024
## Bytes read at the end of the file: ID3v1 and an APEv2 footer.
const TAIL_BYTES: int = 4096

var is_scanning: bool = false
var is_checking_years: bool = false

var _thread: Thread = null
## Set from the main thread, read by the scan thread between two files.
var _cancel_requested: bool = false
var _cancel_years: bool = false


## Starts scanning `folder` and its subfolders. Returns false when a scan is already running or
## the folder does not exist.
func scan_folder(folder: String) -> bool:
	if is_scanning or not DirAccess.dir_exists_absolute(folder):
		return false
	is_scanning = true
	_cancel_requested = false
	_thread = Thread.new()
	_thread.start(_scan_job.bind(folder))
	return true


func cancel_scan() -> void:
	if is_scanning:
		_cancel_requested = true


## Every MP3 under `folder`, sorted by path. Hidden folders are skipped.
static func list_audio_files(folder: String) -> Array[String]:
	var found: Array[String] = []
	var pending: Array[String] = [folder]
	while not pending.is_empty():
		var dir: String = pending.pop_back()
		for sub: String in DirAccess.get_directories_at(dir):
			if not sub.begins_with("."):
				pending.append(dir.path_join(sub))
		for file_name: String in DirAccess.get_files_at(dir):
			if EXTENSIONS.has(file_name.get_extension().to_lower()):
				found.append(dir.path_join(file_name))
	found.sort()
	return found


## Reads what the import needs from one file: {"ok", "error"} plus, when ok, the tags of
## `AudioTagReader.read` merged with the file-name fallback and "duration_ms". Safe on a thread.
static func read_track(path: String) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": error_string(FileAccess.get_open_error())}
	var size: int = file.get_length()
	var head: PackedByteArray = file.get_buffer(mini(size, AudioTagReader.ID3V2_HEADER_SIZE))
	var head_len: int = mini(size, mini(MAX_HEAD_BYTES, AudioTagReader.id3v2_size(head) + HEAD_AUDIO_BYTES))
	file.seek(0)
	head = file.get_buffer(head_len)
	var tail_start: int = maxi(head_len, size - TAIL_BYTES)
	file.seek(tail_start)
	var tail: PackedByteArray = file.get_buffer(size - tail_start)
	file.close()

	var mp3: Mp3File = Mp3File.probe(head, size, tail)
	if not mp3.valid:
		return {"ok": false, "error": "not an MP3"}
	var track: Dictionary = AudioTagReader.read(head, tail)
	var guess: Dictionary = TrackLineParser.from_file_name(path)
	if str(track.artist).is_empty():
		track.artist = guess.artist
	if str(track.title).is_empty():
		track.title = guess.title
	if int(track.year) == 0 and int(guess.year) > 0:
		track.year = guess.year
	if str(track.artist).is_empty() or str(track.title).is_empty():
		return {"ok": false, "error": "no artist or title"}
	track.duration_ms = mp3.duration_ms
	track.ok = true
	return track


## The card of a track read by `read_track`, with the year its tags give (`YearResolver.from_tags`:
## the original release year tag wins over the recording/reissue one). `check_years` asks
## MusicBrainz afterwards.
static func card_from_track(track: Dictionary, path: String) -> Card:
	var c: Card = Card.new()
	c.source = Card.SOURCE_LOCAL
	c.local_path = path
	c.artist = str(track.artist)
	c.title = str(track.title)
	c.duration_ms = int(track.get("duration_ms", 0))
	c.isrc = str(track.get("isrc", ""))
	var tags: Dictionary = YearResolver.from_tags(int(track.get("original_year", 0)), int(track.get("year", 0)))
	c.year = int(tags.year)
	c.tag_year = int(tags.year)
	c.year_source = str(tags.source)
	c.year_confidence = float(tags.confidence)
	return c


## Asks MusicBrainz the year and the genre of each local card, one request a second (its rate
## limit), and a cover for the cards whose file has none (`with_fetched_cover`); emits
## `years_checked` with the cards whose year, genre or cover changed (`with_musicbrainz`), also when
## cancelled (with those done so far)
## or when MusicBrainz cannot be reached (it stops at the first failure). A hand-corrected year is
## not asked. Nothing is written here: the caller puts the cards in the library and the deck.
func check_years(cards: Array[Card]) -> void:
	if is_checking_years:
		return
	is_checking_years = true
	_cancel_years = false
	var updated: Array[Card] = []
	var unreachable: bool = false
	for i in cards.size():
		if _cancel_years:
			break
		var c: Card = cards[i]
		if c.year_fixed or not c.is_local():
			continue
		year_progress.emit(i + 1, cards.size(), "%s - %s" % [c.artist, c.title])
		var want_cover: bool = c.art_url.is_empty()
		var found: Dictionary = await MusicBrainzClient.find_year(c.artist, c.title, c.isrc, c.duration_ms, want_cover)
		if not bool(found.ok):
			unreachable = true
			break
		var fresh: Card = with_musicbrainz(c, found)
		if want_cover:
			var covered: Card = await with_fetched_cover(fresh if fresh != null else c, str(found.get("cover_group", "")))
			fresh = covered if covered != null else fresh
		if fresh != null:
			updated.append(fresh)
	var cancelled: bool = _cancel_years
	is_checking_years = false
	_cancel_years = false
	years_checked.emit(updated, unreachable, cancelled)


## A copy of `card` with what MusicBrainz `found` (`MusicBrainzClient.find_year`): its year, under
## `YearResolver.apply`'s precedence, and its genre (`GenreResolver.apply`). Null when neither
## changes the card.
static func with_musicbrainz(card: Card, found: Dictionary) -> Card:
	var dated: Card = YearResolver.apply(card, found)
	var genred: Card = GenreResolver.apply(dated if dated != null else card, str(found.get("genre", "")))
	return genred if genred != null else dated


## A copy of `card` with the front of MusicBrainz release group `group_id` from the Cover Art
## Archive, kept like a cover read from the tags (`ArtCache.store_local_art`, "localart://"), so the
## match relays it at the verdict as it does any local cover. Null when the card has a cover, the
## group is unknown, the archive has no front for it or cannot be reached.
func with_fetched_cover(card: Card, group_id: String) -> Card:
	if group_id.is_empty() or not card.art_url.is_empty():
		return null
	var bytes: PackedByteArray = await MusicBrainzClient.fetch_cover(group_id)
	return CoverResolver.apply(card, ArtCache.store_local_art(bytes) if not bytes.is_empty() else "")


func cancel_year_check() -> void:
	if is_checking_years:
		_cancel_years = true


func _scan_job(folder: String) -> void:
	var files: Array[String] = list_audio_files(folder)
	var tracks: Array[Dictionary] = []
	var failed: Array[String] = []
	for i in files.size():
		if _cancel_requested:
			break
		var path: String = files[i]
		call_deferred("_on_progress", i + 1, files.size(), path.get_file())
		var track: Dictionary = read_track(path)
		if bool(track.ok):
			track.path = path
			tracks.append(track)
		else:
			failed.append(path)
	call_deferred("_on_scan_finished", tracks, failed)


func _on_progress(current: int, total: int, file_name: String) -> void:
	if is_scanning:
		scan_progress.emit(current, total, file_name)


## Back on the main thread: the cards (and their covers, which need the ArtCache node) are built
## here. A year and a genre MusicBrainz already gave for a song are applied now, without the
## network, so a rescan does not put the tag years back while `check_years` runs.
func _on_scan_finished(tracks: Array[Dictionary], failed: Array[String]) -> void:
	_thread.wait_to_finish()
	_thread = null
	is_scanning = false
	if _cancel_requested:
		_cancel_requested = false
		scan_cancelled.emit()
		return
	var cards: Array[Card] = []
	var described: Dictionary = SongLibrary.described_files()
	for track: Dictionary in tracks:
		var c: Card = card_from_track(track, str(track.path))
		# A file the player described keeps their title, artist and year, whatever its tags say.
		var own: Card = described.get(c.local_path) as Card
		if own != null:
			c = c.with_info(own.artist, own.title, own.year)
		var cover: PackedByteArray = track.get("cover", PackedByteArray())
		if not cover.is_empty():
			c.art_url = ArtCache.store_local_art(cover)
		var known: Card = with_musicbrainz(c, MusicBrainzClient.cached_year(c.artist, c.title, c.isrc))
		cards.append(known if known != null else c)
	scan_completed.emit(cards, failed)


func _exit_tree() -> void:
	if _thread != null:
		_cancel_requested = true
		_thread.wait_to_finish()
		_thread = null
