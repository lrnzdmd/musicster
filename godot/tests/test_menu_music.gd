extends Node

## The menus' background music: the waiting room plays the track the host drew, the same for every
## player, under the lobby music; the lobby's own behaviour is unchanged.
##
## Run: godot --headless --path godot res://tests/test_menu_music.tscn

var failures: int = 0

func check(value: bool, label: String) -> void:
	print("[ok] " if value else "[FAIL] ", label)
	if not value:
		failures += 1

func _ready() -> void:
	_check_levels()
	await _check_room()
	print("MENU MUSIC RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)

func _check_levels() -> void:
	print("\n[GROUP] levels")
	var lobby: MenuMusic = MenuMusic.new(self, "TestLobby")
	var waiting: MenuMusic = MenuMusic.new(self, "TestWaiting", AudioDirector.WAITING_MUSIC_OFFSET_DB)
	check(is_equal_approx(lobby.level_db(0.5), linear_to_db(0.5)), "the lobby plays at the setting")
	check(waiting.level_db(0.5) < lobby.level_db(0.5) - 5.0, "the waiting room plays well under the lobby at the same setting")
	check(lobby.level_db(0.0) == MenuMusic.SILENT_DB and waiting.level_db(0.0) == MenuMusic.SILENT_DB, "a setting of zero mutes both")
	lobby.free_player()
	waiting.free_player()

func _check_room() -> void:
	print("\n[GROUP] the room's track")
	check(AudioDirector.WAITING_TRACKS.has(AudioDirector.pick_waiting_track()), "the host draws one of the known tracks")
	for track: StringName in AudioDirector.WAITING_TRACKS:
		check(ResourceLoader.exists(AudioDirector.WAITING_MUSIC_PATH % track), "the file of '%s' exists" % track)
	check(NetworkManager.host_room(17877) == OK, "a room opens")
	check(AudioDirector.WAITING_TRACKS.has(NetworkManager.room_waiting_track()), "the host drew the track of its room when it created it")
	var drawn: StringName = NetworkManager.room_waiting_track()
	NetworkManager.players[2] = {"name": "Guest"}
	check(NetworkManager.room_waiting_track() == drawn, "the pick stays while the room's roster changes")
	NetworkManager.disconnect_session()
	NetworkManager.players = {1: {"name": "Host", "is_host": true, "waiting_track": "jazz"}, 2: {"name": "Guest"}}
	check(NetworkManager.room_waiting_track() == &"jazz", "a guest reads the host's pick from the roster")
	NetworkManager.players = {2: {"name": "Guest"}}
	check(NetworkManager.room_waiting_track() == &"", "before the roster arrives there is no track")
	AudioDirector.start_waiting_music(&"")
	AudioDirector.start_waiting_music(&"polka")
	check(not AudioDirector._waiting.is_playing(), "no track, or an unknown one, plays nothing")
	AudioDirector.start_waiting_music(&"electro")
	await get_tree().process_frame
	check(AudioDirector._waiting.is_playing() and AudioDirector._waiting_track == &"electro", "the room's track plays")
	AudioDirector.start_waiting_music(&"electro")
	check(AudioDirector._waiting.is_playing(), "asking again for the same track keeps it playing")
	AudioDirector.start_lobby_music()
	check(AudioDirector._lobby.is_playing() and AudioDirector._waiting.is_playing(), "the lobby's fade-out and the waiting room's fade-in can overlap")
	AudioDirector.stop_lobby_music(false)
	check(not AudioDirector._lobby.is_playing() and AudioDirector._waiting.is_playing(), "stopping the lobby music leaves the waiting room's alone")
	AudioDirector.stop_waiting_music(false)
	check(not AudioDirector._waiting.is_playing(), "leaving the room stops its music")
	NetworkManager.players = {}
