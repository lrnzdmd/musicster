extends Node

## Central Game Settings Manager with persistent JSON serialization.
## Controls Master volume, Game Music volume, Lobby Music volume, Preview volume, SFX volume, Fullscreen, and Display resolution.

const SETTINGS_FILE_PATH: String = "user://settings.json"

## User argument (`-- --isolated-settings`) that starts this run on the declared defaults
## and never writes them back, so a test cannot read or overwrite the developer's
## `settings.json`. `tests/run_all.gd` passes it to every suite.
const ISOLATED_ARG: String = "--isolated-settings"

## Script variables that are not settings, skipped by `reset_to_defaults()`.
const NON_SETTINGS: Array[StringName] = [&"music_volume", &"persistence_enabled"]

## The game's languages: locale code, the name the picker shows (always in that language, so it
## reads the same whatever the UI language is), and the iTunes store front its searches use.
## Italian is the fallback (`project.godot`); a new language needs a row here and a translation column.
const LANGUAGES: Array[Array] = [
	["it", "Italiano", "IT"],
	["en", "English", "US"],
	["es", "Español", "ES"],
	["de", "Deutsch", "DE"],
	["fr", "Français", "FR"],
	["pt", "Português", "BR"],
	["ru", "Русский", "RU"],
	["zh", "简体中文", "CN"],
	["ja", "日本語", "JP"],
	["ko", "한국어", "KR"],
	["tr", "Türkçe", "TR"],
]

## False while isolated: `save_settings()` writes nothing.
var persistence_enabled: bool = true

var master_volume: float = 1.0 # 0.0 to 1.0
var game_music_volume: float = 0.8    # Volume brani in gioco (gameplay track previews)
var lobby_music_volume: float = 0.5   # Volume musica lobby
var preview_volume: float = 0.7       # Volume previews (DeckBuilder, DeckView)
var sfx_volume: float = 0.8
## Loudness normalisation of the tracks ("Normalizza volume", AudioDirector.normalize_volume).
var normalize_volume: bool = true
var fullscreen: bool = false
var window_resolution: Vector2i = Vector2i(1920, 1080)
var language: String = "it"
var theme_name: String = ThemeManager.DEFAULT_THEME
## The look of this player's cards (`CardSkins`); empty or unknown is the catalogue's default.
var card_skin: String = ""
## This player's avatar (`Avatars`); empty or unknown is the catalogue's default.
var avatar: String = ""
var crt_enabled: bool = true
var player_name: String = "Dr. GanjaWeed"
var drag_drop_enabled: bool = true
## *Contro il Tempo*: the best score per deck (deck path -> right placements).
var time_attack_records: Dictionary = {}
## "Mostra i tutorial": off, no tutorial opens by itself (`Tutorials`).
var tutorials_enabled: bool = true
## The tutorial ids the player closed with "Non mostrare più" (`Tutorials.dismiss`).
var tutorials_dismissed: Array[String] = []

## Legacy property for backward compatibility with old settings files
var music_volume: float = 0.8:
	set(value):
		game_music_volume = value
	get:
		return game_music_volume

func _ready() -> void:
	if OS.get_cmdline_user_args().has(ISOLATED_ARG):
		persistence_enabled = false
	else:
		load_settings()
	apply_settings()

## Restores every setting to the default declared above, without touching the file.
## A test launched on its own (without `ISOLATED_ARG`) calls this after setting
## `persistence_enabled = false`, so it never depends on what a developer saved.
## Reading the defaults from a fresh instance keeps them declared in one place only.
func reset_to_defaults() -> void:
	var defaults: Object = (get_script() as GDScript).new()
	for prop: Dictionary in get_script().get_script_property_list():
		var prop_name: StringName = prop["name"]
		if (int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0 or NON_SETTINGS.has(prop_name):
			continue
		set(prop_name, defaults.get(prop_name))
	defaults.free()

func load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_FILE_PATH):
		return

	var file: FileAccess = FileAccess.open(SETTINGS_FILE_PATH, FileAccess.READ)
	if not file:
		return

	var json_text: String = file.get_as_text()
	file.close()

	var json: JSON = JSON.new()
	if json.parse(json_text) == OK and json.data is Dictionary:
		var d: Dictionary = json.data
		master_volume = float(d.get("master_volume", 1.0))
		# Migrate old music_volume to game_music_volume if present
		if d.has("music_volume") and not d.has("game_music_volume"):
			game_music_volume = float(d.get("music_volume", 0.8))
		else:
			game_music_volume = float(d.get("game_music_volume", 0.8))
		lobby_music_volume = float(d.get("lobby_music_volume", 0.5))
		preview_volume = float(d.get("preview_volume", 0.7))
		sfx_volume = float(d.get("sfx_volume", 0.8))
		normalize_volume = bool(d.get("normalize_volume", true))
		fullscreen = bool(d.get("fullscreen", false))
		language = str(d.get("language", "it"))
		theme_name = str(d.get("theme_name", ThemeManager.DEFAULT_THEME))
		# Archived themes (classic, neo, retro, neo-cool) fall back to the default.
		if not ThemeManager.THEMES.has(theme_name):
			theme_name = ThemeManager.DEFAULT_THEME
		card_skin = str(d.get("card_skin", ""))
		avatar = str(d.get("avatar", ""))
		crt_enabled = bool(d.get("crt_enabled", true))
		player_name = str(d.get("player_name", "Dr. GanjaWeed"))
		drag_drop_enabled = bool(d.get("drag_drop_enabled", true))
		var records: Variant = d.get("time_attack_records", {})
		time_attack_records = records if records is Dictionary else {}
		tutorials_enabled = bool(d.get("tutorials_enabled", true))
		tutorials_dismissed.clear()
		var dismissed: Variant = d.get("tutorials_dismissed", [])
		if dismissed is Array:
			for id: Variant in dismissed:
				tutorials_dismissed.append(str(id))
		if NetworkManager:
			NetworkManager.local_player_name = player_name
		if d.has("res_w") and d.has("res_h"):
			window_resolution = Vector2i(int(d["res_w"]), int(d["res_h"]))

func save_settings() -> void:
	if not persistence_enabled:
		return
	var file: FileAccess = FileAccess.open(SETTINGS_FILE_PATH, FileAccess.WRITE)
	if not file:
		return

	var d: Dictionary = {
		"master_volume": master_volume,
		"game_music_volume": game_music_volume,
		"lobby_music_volume": lobby_music_volume,
		"preview_volume": preview_volume,
		"sfx_volume": sfx_volume,
		"normalize_volume": normalize_volume,
		"fullscreen": fullscreen,
		"language": language,
		"theme_name": theme_name,
		"card_skin": card_skin,
		"avatar": avatar,
		"crt_enabled": crt_enabled,
		"player_name": player_name,
		"drag_drop_enabled": drag_drop_enabled,
		"time_attack_records": time_attack_records,
		"tutorials_enabled": tutorials_enabled,
		"tutorials_dismissed": tutorials_dismissed,
		"res_w": window_resolution.x,
		"res_h": window_resolution.y
	}
	file.store_string(JSON.stringify(d, "\t"))
	file.close()

## *Contro il Tempo*: the best score kept for `deck_path` (0 when there is none).
func time_attack_record(deck_path: String) -> int:
	return int(time_attack_records.get(deck_path, 0))

## Keeps `score` when it beats the record of `deck_path`. Returns true for a new record.
func submit_time_attack_score(deck_path: String, score: int) -> bool:
	if score <= time_attack_record(deck_path):
		return false
	time_attack_records[deck_path] = score
	save_settings()
	return true

## Puts every setting into effect: audio, display, theme, card skin, language. A screen that
## changes one kind of setting (a volume slider) calls only the matching `apply_*` below, because
## this one also touches the window and the theme.
func apply_settings() -> void:
	apply_audio()
	apply_display()
	apply_theme()
	apply_card_skin()
	apply_avatar()
	apply_language()


## Volumes: the master bus, the music and effect levels, and a running stream/lobby track follow
## at once.
func apply_audio() -> void:
	if master_volume <= 0.001:
		AudioServer.set_bus_volume_db(0, -80.0)
		AudioServer.set_bus_mute(0, true)
	else:
		AudioServer.set_bus_mute(0, false)
		AudioServer.set_bus_volume_db(0, linear_to_db(master_volume))
	AudioDirector.music_volume = game_music_volume
	AudioDirector.lobby_music_volume = lobby_music_volume
	AudioDirector.preview_volume = preview_volume
	AudioDirector.sfx_volume = sfx_volume
	AudioDirector.normalize_volume = normalize_volume
	# Apply volume changes in real-time
	AudioDirector._update_lobby_music_volume()
	AudioDirector.update_stream_volume()


## Window mode and size.
func apply_display() -> void:
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(window_resolution)


## The theme; `ThemeManager` ignores a theme that is already installed.
func apply_theme() -> void:
	if ThemeManager:
		ThemeManager.set_theme_by_name(theme_name)


## The card skin; the cards that wear the local skin repaint only when it changes, at once, and in
## a room the others' screens follow (`CardSkins.set_local` shares it through the roster).
func apply_card_skin() -> void:
	if CardSkins:
		CardSkins.set_local(StringName(card_skin))


## The avatar; in a room the others' seats follow (`Avatars.set_local` shares it through the roster).
func apply_avatar() -> void:
	if Avatars:
		Avatars.set_local(StringName(avatar))


## The locale of the running game (also saves, through `set_language`).
func apply_language() -> void:
	if language != TranslationServer.get_locale():
		set_language(language)

func set_language(lang: String) -> void:
	language = lang
	TranslationServer.set_locale(lang)
	save_settings()


## iTunes store front for the current game language.
func country_code() -> String:
	return _language_to_country(language)


func _language_to_country(lang: String) -> String:
	for entry: Array in LANGUAGES:
		if entry[0] == lang:
			return entry[2]
	return "US"
