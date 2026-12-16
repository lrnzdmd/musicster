extends Node

## Central manager for the on-disk "decks" folder (user data in a release, see `_initialize_paths`).
## Handles:
##   - decks/library.json   → master library of all known cards (user-built)
##   - decks/*.json         → individual playable decks (subsets of library)
##   - First-run bootstrap: creates folder + empty library.json
##
## RELEASE: No built-in decks. Users build their library via DeckBuilder
## (iTunes search, batch import, manual entry). Megamix decks in res://data/decks/
## are DEV-ONLY test fixtures, never shipped.

signal library_updated(total_count: int)
signal decks_manager_ready

const DEV_FIXTURE_LIBRARY: String = "res://data/decks/library.json"
const LIBRARY_FILE: String = "library.json"

# Computed once at startup
var _decks_root: String = ""
var _library_path: String = ""
var _is_initialized: bool = false

func _ready() -> void:
	_initialize_paths()
	_ensure_decks_folder()
	# _is_initialized set in _emit_ready via call_deferred

func _initialize_paths() -> void:
	# Release: decks/ in the user data folder (user://decks). Not next to the executable: on Steam
	# that is the install folder, which an uninstall deletes, and Steam Cloud syncs user data.
	# Editor: next to the project (godot/decks/, git-ignored), never next to the editor binary.
	if OS.has_feature("editor"):
		_decks_root = ProjectSettings.globalize_path("res://").path_join("decks")
	else:
		_decks_root = OS.get_user_data_dir().path_join("decks")
		var legacy: String = OS.get_executable_path().get_base_dir().path_join("decks")
		var moved: int = migrate_legacy_decks(legacy, _decks_root)
		if moved > 0:
			print("[DecksManager] Copied %d deck files from %s" % [moved, legacy])
	_library_path = _decks_root.path_join(LIBRARY_FILE)
	print("[DecksManager] Decks root: %s" % _decks_root)

## Builds up to 0.4 kept the decks next to the executable. On the first run with the new folder,
## their JSON files are copied over (`legacy` is left as it was, in case of a downgrade). Returns
## how many files were copied; nothing happens once `target` exists.
static func migrate_legacy_decks(legacy: String, target: String) -> int:
	if DirAccess.dir_exists_absolute(target) or not DirAccess.dir_exists_absolute(legacy):
		return 0
	if DirAccess.make_dir_recursive_absolute(target) != OK:
		return 0
	var copied: int = 0
	for file_name: String in DirAccess.get_files_at(legacy):
		if file_name.ends_with(".json") and DirAccess.copy_absolute(legacy.path_join(file_name), target.path_join(file_name)) == OK:
			copied += 1
	return copied

func _ensure_decks_folder() -> void:
	if not DirAccess.dir_exists_absolute(_decks_root):
		var err: Error = DirAccess.make_dir_recursive_absolute(_decks_root)
		if err != OK:
			push_error("[DecksManager] Failed to create decks folder at %s: %s" % [_decks_root, error_string(err)])
			return
		print("[DecksManager] Created decks folder at %s" % _decks_root)

	# Ensure library.json exists (empty on first run)
	if not FileAccess.file_exists(_library_path):
		if save_library([] as Array[Card]) == OK:
			print("[DecksManager] Created empty library.json at %s" % _library_path)

	# Create example deck on first run if no decks exist
	_create_example_deck_if_needed()

	# Emit ready signal after initialization
	call_deferred("_emit_ready")

func _create_example_deck_if_needed() -> void:
	if not _deck_files().is_empty():
		return  # User already has decks

	var example_deck: Deck = Deck.new()
	example_deck.name = tr("DM_EXAMPLE_DECK_NAME")
	example_deck.description = tr("DM_EXAMPLE_DECK_DESC") % Deck.MIN_PLAYABLE_CARDS
	var save_err: Error = save_deck(example_deck, new_deck_file_name(example_deck.name))
	if save_err == OK:
		print("[DecksManager] Created the example deck")
	else:
		push_warning("[DecksManager] Failed to create example deck: %s" % error_string(save_err))

## Public API

func get_decks_root() -> String:
	return _decks_root

func get_library_path() -> String:
	return _library_path

func is_ready() -> bool:
	return _is_initialized

## Library operations

func load_library() -> Array[Card]:
	return _read_library_file(_library_path)

## Reads a library JSON file (runtime or fixture) into cards: {"songs": [...]} or a legacy plain array.
func _read_library_file(path: String) -> Array[Card]:
	var cards: Array[Card] = []
	if not FileAccess.file_exists(path):
		return cards

	var json: JSON = JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		push_warning("[DecksManager] JSON parse error in library %s: %s" % [path, json.get_error_message()])
		return cards

	var raw_list: Variant = json.data.get("songs", []) if json.data is Dictionary else json.data
	if not raw_list is Array:
		return cards
	for item: Variant in raw_list:
		if item is Dictionary:
			var card: Card = Card.from_dict(item)
			if not card.artist.is_empty() and not card.title.is_empty():
				cards.append(card)
	return cards

## Writes the library, one entry per song (the first card of a song wins).
func save_library(cards: Array[Card]) -> Error:
	var seen: Dictionary = {}
	var songs: Array = []
	for card in cards:
		if card == null or card.artist.is_empty() or card.title.is_empty() or seen.has(card.song_key):
			continue
		seen[card.song_key] = true
		songs.append(card.to_dict())

	var file: FileAccess = FileAccess.open(_library_path, FileAccess.WRITE)
	if not file:
		var err: Error = FileAccess.get_open_error()
		push_error("[DecksManager] Failed to open library for writing: %s" % error_string(err))
		return err
	file.store_string(JSON.stringify({"version": 1, "total_count": songs.size(), "songs": songs}, "\t"))
	file.close()
	library_updated.emit(songs.size())
	return OK

## Deck operations

## The deck files of the decks folder (full paths, library excluded), sorted by file name.
func _deck_files() -> Array[String]:
	var files: Array[String] = []
	for file_name: String in DirAccess.get_files_at(_decks_root):
		if file_name.ends_with(".json") and file_name != LIBRARY_FILE:
			files.append(_decks_root.path_join(file_name))
	files.sort()
	return files

## Display title -> path for every deck. Titles are unique: a clash gets a numbered suffix.
## `parse` reads each deck's own name; without it the file name is the title (no JSON parsed,
## for a first paint).
func _deck_titles(parse: bool) -> Dictionary:
	var dict: Dictionary = {}
	for path: String in _deck_files():
		var title: String = path.get_file().get_basename().capitalize()
		if parse:
			var deck_name: String = Deck.load_json(path).name
			if not deck_name.is_empty():
				title = deck_name
		var unique: String = title
		var n: int = 2
		while dict.has(unique):
			unique = "%s (%d)" % [title, n]
			n += 1
		dict[unique] = path
	return dict

## Fast version: deck paths keyed by file-name title, WITHOUT parsing JSON.
func get_available_deck_paths_fast() -> Dictionary:
	return _deck_titles(false)

## Full version: deck paths keyed by each deck's own name.
func get_available_deck_paths() -> Dictionary:
	return _deck_titles(true)

func load_deck(file_path: String) -> Deck:
	return Deck.load_json(file_path)

## The file-name stem of a deck name: lowercase, anything but [a-z0-9_-] turned into "_".
static func deck_slug(deck_name: String) -> String:
	var reg: RegEx = RegEx.create_from_string("[^a-z0-9_-]")
	var slug: String = reg.sub(deck_name.to_lower().strip_edges(), "_", true)
	return slug if not slug.is_empty() else "mazzo_personalizzato"

## A file name in the decks folder for a NEW deck called deck_name that no existing deck uses
## ("rock.json", then "rock_2.json", ...): saving a new deck never overwrites another one.
func new_deck_file_name(deck_name: String) -> String:
	var slug: String = deck_slug(deck_name)
	var candidate: String = slug + ".json"
	var n: int = 2
	while FileAccess.file_exists(_decks_root.path_join(candidate)) or candidate == LIBRARY_FILE:
		candidate = "%s_%d.json" % [slug, n]
		n += 1
	return candidate

## Writes a deck. `file_name` is a name in the decks folder or an absolute path (an edited
## deck keeps its file); empty picks a free name from the deck's name.
func save_deck(deck: Deck, file_name: String = "") -> Error:
	if file_name.is_empty():
		file_name = new_deck_file_name(deck.name)
	elif not file_name.ends_with(".json"):
		file_name = file_name + ".json"

	var full_path: String = file_name if file_name.is_absolute_path() else _decks_root.path_join(file_name)
	var file: FileAccess = FileAccess.open(full_path, FileAccess.WRITE)
	if not file:
		var err: Error = FileAccess.get_open_error()
		push_error("Failed to open file for writing at %s: %s" % [full_path, error_string(err)])
		return err
	file.store_string(JSON.stringify(deck.to_dict(), "\t"))
	file.close()
	return OK

## Saves `deck` under a free file name and returns its full path ("" on failure).
func save_new_deck(deck: Deck) -> String:
	var file_name: String = new_deck_file_name(deck.name)
	if save_deck(deck, file_name) != OK:
		return ""
	Progression.emit(ProgressStats.DECKS_BUILT)
	return _decks_root.path_join(file_name)

## Copies a deck as a new one named "<name> (copia)"; returns the new path ("" on failure).
func duplicate_deck(file_path: String) -> String:
	var copy: Deck = load_deck(file_path)
	copy.name = tr("DM_COPY_NAME") % copy.name
	return save_new_deck(copy)

## Saves a deck shared as JSON text (the clipboard export of another player) as a new deck.
## Returns the new path, or "" when the text is not a deck with at least one song.
func import_deck_text(text: String) -> String:
	var deck: Deck = Deck.from_json_text(text.strip_edges(), tr("DM_IMPORTED_NAME"))
	if deck == null:
		return ""
	deck.cards.assign(deck.cards.filter(func(c: Card) -> bool: return not c.artist.is_empty() and not c.title.is_empty()))
	if deck.cards.is_empty():
		return ""
	if deck.name.strip_edges().is_empty():
		deck.name = tr("DM_IMPORTED_NAME")
	return save_new_deck(deck)

## Deletes a deck file. Only files of the decks folder (never the library) can be deleted.
func delete_deck(file_path: String) -> Error:
	var inside: bool = file_path.get_base_dir().simplify_path() == _decks_root.simplify_path()
	if not inside or file_path.get_file() == LIBRARY_FILE:
		return ERR_UNAUTHORIZED
	if not FileAccess.file_exists(file_path):
		return ERR_FILE_NOT_FOUND
	return DirAccess.remove_absolute(file_path)

## DEV-ONLY: merge the tracked fixture library (res://data/decks/library.json)
## into the runtime library. Adds only missing tracks: existing entries are kept
## as they are. Never runs in release builds (OS.has_feature("editor") only).
func dev_seed_from_fixture() -> int:
	var fixture: Array[Card] = _read_library_file(DEV_FIXTURE_LIBRARY)
	if fixture.is_empty():
		push_warning("[DecksManager] DEV: fixture library missing or empty: %s" % DEV_FIXTURE_LIBRARY)
		return 0

	var current: Array[Card] = load_library()
	var keys: Dictionary = {}
	for c in current:
		keys[c.song_key] = true

	var added: int = 0
	for c in fixture:
		if not keys.has(c.song_key):
			keys[c.song_key] = true
			current.append(c)
			added += 1

	if added > 0:
		save_library(current)
	print("[DecksManager] DEV: merged %d fixture tracks into the library" % added)
	return added

## Returns the (translated) error shown when a deck cannot start a match with
## player_count players, or "" when the deck is playable. A match needs
## Deck.CARDS_PER_PLAYER cards for every seat.
func get_match_error(deck_path: String, player_count: int) -> String:
	if deck_path.is_empty():
		return tr("DM_ERR_NO_DECK")
	if not FileAccess.file_exists(deck_path):
		return tr("DM_ERR_DECK_GONE")
	var deck: Deck = load_deck(deck_path)
	var seats: int = maxi(1, player_count)
	var needed: int = seats * Deck.CARDS_PER_PLAYER
	var have: int = deck.playable_count()
	if have >= needed:
		return ""
	var name_txt: String = deck.name if not deck.name.is_empty() else deck_path.get_file().get_basename()
	var players_txt: String = tr("DM_PLAYER_ONE") if seats == 1 else tr("DM_PLAYER_MANY")
	return tr("DM_ERR_TOO_SMALL") % [name_txt, have, seats, players_txt, needed, Deck.CARDS_PER_PLAYER, needed - have]

## Utility: list all deck files (for UI), each parsed once.
func list_deck_files() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var titles: Dictionary = get_available_deck_paths_fast()
	for title: String in titles:
		var path: String = titles[title]
		var deck: Deck = load_deck(path)
		result.append({
			"name": deck.name if not deck.name.is_empty() else title,
			"path": path,
			"card_count": deck.cards.size(),
			"is_under_construction": deck.is_under_construction(),
			"max_players": deck.get_max_players_supported()
		})
	return result

func _emit_ready() -> void:
	_is_initialized = true
	decks_manager_ready.emit()
