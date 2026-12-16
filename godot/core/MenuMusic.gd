class_name MenuMusic
extends RefCounted

## One looping track of the menus on the Music bus (the lobby's, the waiting room's): its own
## player, its own fades, and a level that sits `offset_db` under the "lobby music" setting. The
## owner (`AudioDirector`) keeps one per kind of menu music, so the lobby fading out never stops
## the waiting room starting, and ducking for a preview treats them all alike.

const FADE_SECONDS: float = 1.0
const SILENT_DB: float = -80.0

var player: AudioStreamPlayer = null
## dB under the setting this track plays at (a track that is hotter than the others, or meant to sit
## further back, takes a negative offset).
var offset_db: float = 0.0
var _host: Node = null
var _tween: Tween = null


func _init(host: Node, player_name: String, p_offset_db: float = 0.0) -> void:
	_host = host
	offset_db = p_offset_db
	player = AudioStreamPlayer.new()
	player.name = player_name
	var music_bus: int = AudioServer.get_bus_index("Music")
	player.bus = AudioServer.get_bus_name(music_bus) if music_bus >= 0 else "Master"
	player.volume_db = SILENT_DB
	host.add_child(player)


## The stream this player loops (MP3 or OGG).
func set_stream(stream: AudioStream) -> void:
	if player == null:
		return
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	player.stream = stream


func has_stream() -> bool:
	return player != null and player.stream != null


func is_playing() -> bool:
	return player != null and player.playing


## The volume (dB) this track plays at for the "lobby music" `setting` (0..1).
func level_db(setting: float) -> float:
	if setting <= 0.001:
		return SILENT_DB
	return linear_to_db(clampf(setting, 0.0, 1.0)) + offset_db


## Fades the track in. Already playing: it only fades to the level, it does not restart.
func start(setting: float) -> void:
	if not has_stream():
		return
	var target: float = level_db(setting)
	if not player.playing:
		player.volume_db = SILENT_DB
		player.play()
	_fade_to(target)


## Fades the track out (or cuts it at once) and stops it.
func stop(fade_out: bool = true) -> void:
	if player == null or not player.playing:
		return
	_cancel()
	if not fade_out:
		player.volume_db = SILENT_DB
		player.stop()
		return
	_tween = _host.create_tween()
	_tween.tween_property(player, "volume_db", SILENT_DB, FADE_SECONDS)
	_tween.finished.connect(func() -> void:
		if player != null and player.playing:
			player.stop()
		_tween = null
	)


## Fades to silence while a preview plays.
func duck() -> void:
	if is_playing():
		_fade_to(SILENT_DB)


## Fades back to the level after a preview.
func restore(setting: float) -> void:
	if is_playing():
		_fade_to(level_db(setting))


## The setting changed while the track plays: the new level applies at once.
func apply_setting(setting: float) -> void:
	if is_playing():
		_cancel()
		player.volume_db = level_db(setting)


## Frees the player (the game is closing).
func free_player() -> void:
	_cancel()
	if player != null and player.is_inside_tree():
		player.free()
	player = null


func _fade_to(db: float) -> void:
	_cancel()
	_tween = _host.create_tween()
	_tween.tween_property(player, "volume_db", db, FADE_SECONDS)


func _cancel() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
