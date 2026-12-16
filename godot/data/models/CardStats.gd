class_name CardStats
extends RefCounted

## How each song went in the matches played on this machine (docs/GAME_AUDIT.md §4.3): how many
## times it was revealed, how many answers it got and how many of them were right. It feeds the
## deck builder's difficulty pips and its "too hard" advice.
##
## Keyed by `Card.song_key` (artist + title), which a client knows once the card is revealed and
## which is the same for the player's own file and for its relayed `public_copy`: no relay token,
## file name or path is ever looked up or stored. Only `MatchRecap` records, and only cards that
## were revealed. Bots' answers are not counted (their accuracy is a dice roll, not the song).
##
## Persisted in `user://card_stats.json` like the other small stores (settings.json,
## musicbrainz_cache.json). `shared()` is the instance the game uses; it neither reads nor writes
## the file while `SettingsManager.persistence_enabled` is off (`--isolated-settings`, every test).

const FILE_PATH: String = "user://card_stats.json"
const VERSION: int = 1

## Below this many answers a card has no difficulty yet: one unlucky round says nothing.
const MIN_TRIES_RATED: int = 3
## Right rate at or above which a card is easy (1 pip), and below which it is hard (3 pips).
const EASY_RATE: float = 0.6
const HARD_RATE: float = 0.3

static var _shared: CardStats = null

## song_key -> {"plays": int, "tries": int, "right": int}
var cards: Dictionary = {}
var path: String = FILE_PATH
var persistent: bool = true
var _dirty: bool = false


## The store the game uses, read from disk the first time.
static func shared() -> CardStats:
	if _shared == null:
		_shared = CardStats.open(FILE_PATH, SettingsManager.persistence_enabled)
	return _shared


## A store on `file_path`; `persist` false keeps it in memory only (tests).
static func open(file_path: String, persist: bool = true) -> CardStats:
	var stats := CardStats.new()
	stats.path = file_path
	stats.persistent = persist
	if persist:
		stats.load_file()
	return stats


func load_file() -> void:
	cards.clear()
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return
	var stored: Variant = (parsed as Dictionary).get("cards", {})
	if not stored is Dictionary:
		return
	for key: Variant in stored:
		var entry: Variant = stored[key]
		if entry is Dictionary:
			cards[str(key)] = {
				"plays": maxi(int(entry.get("plays", 0)), 0),
				"tries": maxi(int(entry.get("tries", 0)), 0),
				"right": maxi(int(entry.get("right", 0)), 0),
			}


## Writes the file if something changed since the last save.
func flush() -> void:
	if not _dirty or not persistent:
		_dirty = false
		return
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({"version": VERSION, "cards": cards}, "\t"))
	file.close()
	_dirty = false


## One reveal of the song `key`: `tries` answers about it, `right` of them right.
func record(key: String, tries: int, right: int) -> void:
	if key.is_empty():
		return
	var entry: Dictionary = cards.get(key, {"plays": 0, "tries": 0, "right": 0})
	entry["plays"] = int(entry["plays"]) + 1
	entry["tries"] = int(entry["tries"]) + maxi(tries, 0)
	entry["right"] = int(entry["right"]) + clampi(right, 0, maxi(tries, 0))
	cards[key] = entry
	_dirty = true


func plays_of(key: String) -> int:
	return int((cards.get(key, {}) as Dictionary).get("plays", 0))


func tries_of(key: String) -> int:
	return int((cards.get(key, {}) as Dictionary).get("tries", 0))


func right_of(key: String) -> int:
	return int((cards.get(key, {}) as Dictionary).get("right", 0))


## Share of right answers, or -1 without any answer.
func right_rate(key: String) -> float:
	var tries: int = tries_of(key)
	return float(right_of(key)) / float(tries) if tries > 0 else -1.0


## 0 = not rated yet, 1 = easy, 2 = medium, 3 = hard.
func difficulty(key: String) -> int:
	if tries_of(key) < MIN_TRIES_RATED:
		return 0
	var rate: float = right_rate(key)
	if rate >= EASY_RATE:
		return 1
	return 3 if rate < HARD_RATE else 2


## True when the song was played at least `min_plays` times and got less than `max_rate` right.
func is_too_hard(key: String, min_plays: int, max_rate: float) -> bool:
	return plays_of(key) >= min_plays and tries_of(key) > 0 and right_rate(key) < max_rate
