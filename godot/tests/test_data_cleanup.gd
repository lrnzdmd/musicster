extends Node

## The non-visual clean-up of the refactor (docs/REFACTOR_PLAN.md, Phase 9).
##
## 1. `Deck.load_json` reads the three deck formats and never returns null (it replaced the
##    `DeckManager` class, one letter away from the `DecksManager` autoload).
## 2. A song has ONE key function, `Card.make_key`; the library and the manager no longer carry a copy.
## 3. `SettingsManager.apply_settings()` is audio + display + theme + language, and a volume slider
##    only re-applies the audio.
## 4. A release's decks moved from next to the exe to user data: the old folder is copied once.
##
## Run: godot --headless --path godot res://tests/test_data_cleanup.tscn

const DecksManagerScript: Script = preload("res://core/DecksManager.gd")

var failures: int = 0
## Files this test wrote to user://, removed at the end.
var _written: Array[String] = []


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	_check_deck_json()
	_check_song_key()
	_check_settings_split()
	_check_no_leftovers()
	_check_legacy_decks()
	for path: String in _written:
		DirAccess.remove_absolute(path)
	print("DATA CLEANUP RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_legacy_decks() -> void:
	print("\n[GROUP] decks next to the exe move to user data once")
	var base: String = OS.get_user_data_dir().path_join("legacy_decks_%d" % OS.get_process_id())
	var legacy: String = base.path_join("old")
	var target: String = base.path_join("new")
	DirAccess.make_dir_recursive_absolute(legacy)
	for file_name: String in ["library.json", "rock.json", "notes.txt"]:
		var file: FileAccess = FileAccess.open(legacy.path_join(file_name), FileAccess.WRITE)
		file.store_string("{}")
		file.close()
	check(DecksManagerScript.migrate_legacy_decks(legacy, target) == 2, "the JSON files are copied, nothing else")
	check(FileAccess.file_exists(target.path_join("rock.json")) and not FileAccess.file_exists(target.path_join("notes.txt")), "the decks are in the new folder")
	check(FileAccess.file_exists(legacy.path_join("rock.json")), "the old folder is left as it was")
	DirAccess.remove_absolute(target.path_join("rock.json"))
	check(DecksManagerScript.migrate_legacy_decks(legacy, target) == 0, "once the new folder exists nothing is copied again")
	check(DecksManagerScript.migrate_legacy_decks(base.path_join("missing"), base.path_join("other")) == 0, "no old folder, no copy")
	for dir: String in [legacy, target]:
		for file_name: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file_name))
		DirAccess.remove_absolute(dir)
	DirAccess.remove_absolute(base)


func _write(name: String, text: String) -> String:
	var path: String = "user://cleanup_%d_%s" % [OS.get_process_id(), name]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	_written.append(path)
	return path


func _check_deck_json() -> void:
	print("\n[GROUP] Deck.load_json")
	var structured: Deck = Deck.load_json(_write("a.json", '{"name": "Anni 80", "description": "d", "cards": [{"artist": "A", "title": "T", "year": 1984, "url": "u"}]}'))
	check(structured.name == "Anni 80" and structured.description == "d" and structured.cards.size() == 1, "the structured format loads name, description and cards")
	check(structured.cards[0].year == 1984 and structured.cards[0].url == "u", "a card keeps its fields")
	var italian: Deck = Deck.load_json(_write("b.json", '{"nomemazzo": "Mix", "descmazzo": "desc", "mazzo": [{"artist": "A", "title": "T", "year": 1}, {"artist": "B", "title": "U", "year": 2}]}'))
	check(italian.name == "Mix" and italian.description == "desc" and italian.cards.size() == 2, "the Italian keys load too")
	var plain: Deck = Deck.load_json(_write("c.json", '[{"artist": "A", "title": "T", "year": 1}]'))
	check(plain.cards.size() == 1 and plain.name.begins_with("cleanup_"), "a plain array of cards loads, named after its file")
	var missing: Deck = Deck.load_json("user://does_not_exist.json")
	check(missing != null and missing.cards.is_empty(), "a missing file gives an empty deck, not null")
	var broken: Deck = Deck.load_json(_write("d.json", "{not json"))
	check(broken != null and broken.cards.is_empty(), "a broken file gives an empty deck, not null")
	var shipped: Deck = Deck.load_json("res://data/decks/megamix-1.json")
	check(shipped.cards.size() > 25, "a shipped deck loads (%d cards)" % shipped.cards.size())


func _check_song_key() -> void:
	print("\n[GROUP] one song key")
	check(Card.make_key("  Queen ", "BOHEMIAN Rhapsody") == "queen___bohemian rhapsody", "the key is artist___title, lowercased and trimmed")
	var card: Card = Card.from_dict({"artist": "Queen", "title": "Bohemian Rhapsody", "year": 1975})
	check(card.song_key == Card.make_key("Queen", "Bohemian Rhapsody"), "a card's cached key is the same function")
	check(not SongLibrary.has_method("make_song_key") and not DecksManager.has_method("_make_card_key"), "the library and the manager carry no copy of it")


func _check_settings_split() -> void:
	print("\n[GROUP] SettingsManager.apply_*")
	for method: String in ["apply_audio", "apply_display", "apply_theme", "apply_language", "apply_settings"]:
		check(SettingsManager.has_method(method), "SettingsManager.%s exists" % method)
	var before: float = AudioServer.get_bus_volume_db(0)
	var saved: float = SettingsManager.master_volume
	SettingsManager.master_volume = 0.5
	SettingsManager.apply_audio()
	check(is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(0.5)), "apply_audio sets the master bus")
	SettingsManager.master_volume = saved
	SettingsManager.apply_audio()
	check(is_equal_approx(AudioServer.get_bus_volume_db(0), linear_to_db(saved)) or before == AudioServer.get_bus_volume_db(0), "and puts it back")
	var modal: String = FileAccess.get_file_as_string("res://scenes/overlays/SettingsModal.gd")
	var full: int = modal.count("SettingsManager.apply_settings()")
	check(full == 1, "the settings modal re-applies everything only when it reverts (found %d)" % full)


func _check_no_leftovers() -> void:
	print("\n[GROUP] no leftovers")
	check(not ResourceLoader.exists("res://data/models/DeckManager.gd"), "data/models/DeckManager.gd is gone")
	var offenders: Array[String] = []
	_scan("res://", offenders)
	check(offenders.is_empty(), "no script mentions the removed DeckManager or make_song_key %s" % [offenders])


func _scan(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		if sub.begins_with(".") or sub == "_archive":
			continue
		_scan(dir_path.path_join(sub), out)
	var self_file: String = "test_data_cleanup.gd"
	for file: String in dir.get_files():
		if file.ends_with(".gd") and file != self_file:
			var source: String = FileAccess.get_file_as_string(dir_path.path_join(file))
			if source.contains("DeckManager.") or source.contains("make_song_key"):
				out.append(file)
