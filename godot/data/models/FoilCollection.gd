class_name FoilCollection
extends RefCounted

## The player's foil cards: for each deck, the songs they made foil and the pattern each wears.
## Chosen in the deck view (`DeckViewModal`), worn wherever the deck is shown or played: the host
## applies it to the match deck (`GameSession.load_match_deck`), and a revealed card carries its
## `foil_pattern` to every peer, so the whole table sees the host's foils. Nothing shows before the
## reveal: a client never has the live card's data until then.
##
## The player's own, not the deck's: a shipped deck is read-only in an export and a rebuilt deck
## would lose them. Keyed by the deck file's name (stable when the decks move to `user://decks`)
## and by `Card.song_key`. How many and which patterns are allowed is `FoilUnlocks`; a pattern that
## is no longer unlocked is not worn (the choice is kept).
##
## Persisted in `user://foil_collection.json`; `shared()` neither reads nor writes the file while
## `SettingsManager.persistence_enabled` is off (`--isolated-settings`, every test), like `CardStats`.

const FILE_PATH: String = "user://foil_collection.json"
const VERSION: int = 1

static var _shared: FoilCollection = null

## deck key -> {song_key -> pattern}
var decks: Dictionary = {}
var path: String = FILE_PATH
var persistent: bool = true


## The store the game uses, read from disk the first time.
static func shared() -> FoilCollection:
	if _shared == null:
		_shared = FoilCollection.open(FILE_PATH, SettingsManager.persistence_enabled)
	return _shared


## A store on `file_path`; `persist` false keeps it in memory only (tests).
static func open(file_path: String, persist: bool = true) -> FoilCollection:
	var store := FoilCollection.new()
	store.path = file_path
	store.persistent = persist
	if persist:
		store.load_file()
	return store


## The key of a deck: its file name without the extension ("megamix-1").
static func deck_key(deck_path: String) -> String:
	return deck_path.get_file().get_basename()


func load_file() -> void:
	decks.clear()
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return
	var stored: Variant = (parsed as Dictionary).get("decks", {})
	if not stored is Dictionary:
		return
	for key: Variant in stored:
		var songs: Variant = stored[key]
		if not songs is Dictionary:
			continue
		var clean: Dictionary = {}
		for song: Variant in songs:
			var pattern: int = int(songs[song])
			if pattern >= 0 and pattern < CardFoilProfile.Pattern.size():
				clean[str(song)] = pattern
		if not clean.is_empty():
			decks[str(key)] = clean


func save() -> void:
	if not persistent:
		return
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({"version": VERSION, "decks": decks}, "\t"))
	file.close()


## The pattern `song` wears in `deck`, -1 when it is not foil.
func pattern_of(deck: String, song: String) -> int:
	return int((decks.get(deck, {}) as Dictionary).get(song, -1))


## How many cards of `deck` are foil.
func count(deck: String) -> int:
	return (decks.get(deck, {}) as Dictionary).size()


## True when `song` may get (or change) a foil in `deck`: already foil, or under the limit.
func can_foil(deck: String, song: String, rules: FoilUnlocks) -> bool:
	return pattern_of(deck, song) >= 0 or count(deck) < rules.max_foils_per_deck


## Makes `song` foil with `pattern`, or plain with -1. Refused (false) for a locked pattern or a
## new foil past the limit. Saved at once.
func set_pattern(deck: String, song: String, pattern: int, rules: FoilUnlocks) -> bool:
	if deck.is_empty() or song.is_empty():
		return false
	var songs: Dictionary = decks.get(deck, {})
	if pattern < 0:
		if not songs.has(song):
			return true
		songs.erase(song)
		if songs.is_empty():
			decks.erase(deck)
		save()
		return true
	if not rules.is_unlocked(pattern) or not can_foil(deck, song, rules):
		return false
	songs[song] = pattern
	decks[deck] = songs
	save()
	return true


## Dresses `cards` (of `deck`) in the player's foils: each card wears its chosen pattern if it is
## still unlocked, every other card is plain.
func apply(deck: String, cards: Array[Card], rules: FoilUnlocks) -> void:
	for card: Card in cards:
		var pattern: int = pattern_of(deck, card.song_key)
		card.foil_pattern = pattern if pattern >= 0 and rules.is_unlocked(pattern) else -1
