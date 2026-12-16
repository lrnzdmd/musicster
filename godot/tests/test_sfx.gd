extends Node

## Contract of the sound effects (`data/sfx/default.tres`, `SfxCatalog`).
##
## 1. Every entry has a unique id and a sound file, and a name the code asks for is never missing:
##    every `SoundManager.play("...")` literal in the game's scripts is an entry of the catalog.
## 2. An entry switched off is silent; switched on again it plays.
## 3. `enabled`, volume and file are fields of the entry: `SoundManager` reads nothing else.
##
## Run: godot --headless --path godot res://tests/test_sfx.tscn

const SCRIPT_DIRS: Array[String] = ["res://core", "res://scenes", "res://data"]
const PLAY_LITERAL: String = "SoundManager\\.play\\(\"(\\w+)\""

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	var catalog: SfxCatalog = load(SfxCatalog.DEFAULT_PATH) as SfxCatalog
	check(catalog != null and not catalog.entries.is_empty(), "data/sfx/default.tres loads as a SfxCatalog with entries")
	if catalog != null:
		_check_entries(catalog)
		_check_literals(catalog)
		await _check_switch(catalog)
		await _check_roster_sounds()
	print("SFX RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_entries(catalog: SfxCatalog) -> void:
	print("\n[GROUP] every entry is complete")
	var seen: Dictionary = {}
	for entry: SfxEntry in catalog.entries:
		check(entry != null and not entry.id.is_empty(), "an entry has an id")
		if entry == null:
			continue
		check(not seen.has(entry.id), "%s is listed once" % entry.id)
		seen[entry.id] = true
		check(entry.stream != null, "%s has a sound file" % entry.id)
		check(entry.max_voices >= 1, "%s allows at least one voice" % entry.id)


## A typo in a name would be a silent effect: `play()` returns null for an unknown name.
func _check_literals(catalog: SfxCatalog) -> void:
	print("\n[GROUP] every effect the code asks for exists")
	var regex := RegEx.create_from_string(PLAY_LITERAL)
	var asked: Dictionary = {}
	for dir: String in SCRIPT_DIRS:
		_collect_literals(dir, regex, asked)
	check(asked.size() > 5, "found the effects the scripts ask for (%d)" % asked.size())
	for id: String in asked:
		check(catalog.find(StringName(id)) != null, "%s is an entry of the catalog (asked by %s)" % [id, asked[id]])


func _collect_literals(dir_path: String, regex: RegEx, asked: Dictionary) -> void:
	for sub: String in DirAccess.get_directories_at(dir_path):
		_collect_literals(dir_path.path_join(sub), regex, asked)
	for file: String in DirAccess.get_files_at(dir_path):
		if not file.ends_with(".gd"):
			continue
		var text: String = FileAccess.get_file_as_string(dir_path.path_join(file))
		for m: RegExMatch in regex.search_all(text):
			asked[m.get_string(1)] = file


func _check_switch(catalog: SfxCatalog) -> void:
	print("\n[GROUP] an entry can be switched off")
	var entry: SfxEntry = catalog.find(&"chat_message")
	check(entry != null, "chat_message exists")
	if entry == null:
		return
	# The same resource the manager holds: flipping the switch is what the inspector does.
	entry.enabled = false
	check(SoundManager.play("chat_message") == null, "a disabled effect does not play")
	await get_tree().create_timer(0.3).timeout
	entry.enabled = true
	check(SoundManager.play("chat_message") != null, "the same effect plays once enabled")
	SoundManager.stop_all()
	entry.enabled = true


## `player_joined` only fires for the local peer: the waiting room must hear a join or a leave
## (a guest, a bot, a kick) from the roster itself.
func _check_roster_sounds() -> void:
	print("\n[GROUP] the waiting room hears who joins and leaves")
	var room: Node = (load("res://scenes/app/WaitingRoomScene.tscn") as PackedScene).instantiate()
	add_child(room)
	await get_tree().process_frame
	var me: int = multiplayer.get_unique_id()
	room.set("_known_peers", [me])
	SoundManager.stop_all()
	room.call("_play_roster_change_sounds", {me: {}, 100: {}})
	check(SoundManager.is_playing("player_join"), "a new peer in the roster plays player_join")
	SoundManager.stop_all()
	await get_tree().create_timer(0.35).timeout
	room.call("_play_roster_change_sounds", {me: {}})
	check(SoundManager.is_playing("player_leave"), "a peer gone from the roster plays player_leave")
	SoundManager.stop_all()
	await get_tree().create_timer(0.35).timeout
	room.call("_play_roster_change_sounds", {})
	check(not SoundManager.is_playing("player_leave") and not SoundManager.is_playing("player_join"), "a roster without the local peer (room torn down) is silent")
	room.queue_free()
