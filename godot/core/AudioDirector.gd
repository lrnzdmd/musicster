extends Node

## Central Audio Director for Musicster.
## The card preview (M4A/AAC) is streamed on every platform without touching the disk:
## the body is downloaded into RAM, decoded by the aac_audio GDExtension (the OS codec:
## AudioToolbox on macOS, Media Foundation on Windows) and played through an
## AudioStreamPlayer. Pause/resume use the player's own stream_paused flag.
##
## Every track is loaded into a small cache in RAM (`CACHE_LIMIT` tracks): a mode can `prefetch`
## the next track while the current one plays, and `play_stream_url` then switches to it at once.
## Each loaded track is measured once (`TrackLevel`): its loudness gain (applied while
## `normalize_volume` is on) and the silence before its first sound (`get_track_lead_in`).
##
## The menus' background music (the lobby's, the waiting room's) is one MenuMusic each: a separate
## looping player on the Music bus that fades in and out and ducks when a preview starts.

signal stream_started
signal stream_paused
signal stream_resumed
## The track asked for could not be loaded (download, decode or relay failed); it was stopped.
signal stream_failed(url: String)

const DOWNLOAD_TIMEOUT_SECONDS: float = 30.0
const DOWNLOAD_BODY_LIMIT_BYTES: int = 32 * 1024 * 1024
const DECODER_CLASS: String = "AacDecoder"
## Tracks kept in RAM: the one playing plus up to two fetched ahead. A decoded 30 s preview is
## about 5 MB of PCM.
const CACHE_LIMIT: int = 3
## The cache size in force: `CACHE_LIMIT`, or more while a mode holds a whole hand of tracks
## that the player jumps between (`reserve_cache`).
var _cache_size: int = CACHE_LIMIT

## One track in the cache: loading, or ready with its stream and its measures.
class LoadedTrack:
	extends RefCounted
	var url: String = ""
	var stream: AudioStream = null
	var gain_db: float = 0.0
	var lead_in: float = 0.0
	var http: HTTPRequest = null

	func is_ready() -> bool:
		return stream != null

## Track level relative to music_volume: 70% of music_volume,
## converted to dB with linear_to_db (0.0 = mute / -80 dB).
const TRACK_GAIN_RATIO: float = 0.7
const TRACK_GAIN_MIN: float = 0.0
const TRACK_GAIN_MAX: float = 1.0

## The tracks the waiting room can play (es://audio/waitingroom-<name>.mp3). The host picks one when it
## creates the room and the roster carries it to everybody (NetworkManager.room_waiting_track).
const WAITING_TRACKS: Array[StringName] = [&"electro", &"jazz"]
const WAITING_MUSIC_PATH: String = "res://audio/waitingroom-%s.mp3"
## The waiting room's music sits this far under the lobby's at the same setting: the room is where
## people talk, and its files are about 2 dB hotter than the lobby's, so this nets out around 6 dB.
const WAITING_MUSIC_OFFSET_DB: float = -8.0

enum StreamKind { NONE, GAME_MUSIC, PREVIEW }

## Volume properties (set by SettingsManager.apply_settings)
var sfx_volume: float = 1.0
var game_music_volume: float = 0.8:    # Volume brani in gioco (gameplay track previews)
	set(value):
		game_music_volume = value
		if _current_stream_kind == StreamKind.GAME_MUSIC:
			update_stream_volume()
var lobby_music_volume: float = 0.5   # Volume musica lobby
var preview_volume: float = 0.7:       # Volume previews (DeckBuilder, DeckView)
	set(value):
		preview_volume = value
		if _current_stream_kind == StreamKind.PREVIEW:
			update_stream_volume()

## Legacy property for backward compatibility
var music_volume: float = 0.8:
	set(value):
		game_music_volume = value
	get:
		return game_music_volume
## Loudness normalisation (the "Normalizza volume" setting): each track plays with the gain its
## measure found. Off, every track plays at its own level.
var normalize_volume: bool = true:
	set(value):
		normalize_volume = value
		update_stream_volume()
var is_paused: bool = false
var current_track_url: String = ""
var _current_stream_kind: StreamKind = StreamKind.NONE

var _player: AudioStreamPlayer
## url -> LoadedTrack, oldest first (a track used again moves to the end).
var _tracks: Dictionary = {}
## The track the current play request waits for or plays; null once stopped. A load that ends
## for any other track only fills the cache, so a late download never starts playing.
var _wanted: LoadedTrack = null
## [url, Callable] pairs waiting for the current track to be loaded (`notify_when_loaded`).
var _load_waiters: Array = []
var _decode_threads: Array[Thread] = []

## Menu background music (see MenuMusic).
var _lobby: MenuMusic
var _waiting: MenuMusic
## The waiting room track that is loaded or playing (&"" when none).
var _waiting_track: StringName = &""

func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.name = "TrackPlayer"
	add_child(_player)

	# Menu background music: silent until a screen asks for it.
	_lobby = MenuMusic.new(self, "LobbyMusicPlayer")
	_lobby.set_stream(load("res://audio/lobby-it.mp3") as AudioStream)
	if not _lobby.has_stream():
		push_warning("[AudioDirector] Lobby music 'res://audio/lobby-it.mp3' not found")
	_waiting = MenuMusic.new(self, "WaitingMusicPlayer", WAITING_MUSIC_OFFSET_DB)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		cleanup()

func cleanup() -> void:
	stop_stream()
	stop_lobby_music(false)
	stop_waiting_music(false)
	_reap_decode_threads(true)
	for track: LoadedTrack in _tracks.values():
		_forget(track)
	_load_waiters.clear()
	# Free players explicitly
	if _player != null and _player.is_inside_tree():
		_player.free()
		_player = null
	for music: MenuMusic in [_lobby, _waiting]:
		if music != null:
			music.free_player()

## True while a track is requested (downloading, decoding or playing) and not stopped.
func has_stream() -> bool:
	return not current_track_url.is_empty()

## True once the requested track is downloaded and decoded, even if it is paused: what
## `TapeDrop` waits for before it starts a phase's clock. False with no track at all.
func is_stream_ready() -> bool:
	return has_stream() and _player != null and _player.stream != null

## Scene-owned modes can route playback through a temporary processing bus.
func get_playback_bus() -> StringName:
	return _player.bus if _player != null else &"Master"

func set_playback_bus(bus_name: StringName) -> void:
	if _player != null:
		var idx: int = AudioServer.get_bus_index(bus_name)
		_player.bus = bus_name if idx >= 0 else &"Master"

func set_playback_rate(rate: float) -> void:
	if _player != null:
		_player.pitch_scale = clampf(rate, 0.5, 2.0)

## Seconds into the current track; 0 while it is still downloading or decoding.
func get_playback_position() -> float:
	if _player == null or _player.stream == null:
		return 0.0
	return _player.get_playback_position()

## Length of the current track in seconds; 0 while it is still loading.
func get_track_length() -> float:
	if _player == null or _player.stream == null:
		return 0.0
	return _player.stream.get_length()

## True once the current track is decoded and on the player (playing or paused).
func is_track_loaded() -> bool:
	return has_stream() and _player != null and _player.stream != null

## Seconds of silence before the first sound of the current track (`TrackLevel`); 0 while it
## is still loading.
func get_track_lead_in() -> float:
	return _wanted.lead_in if is_track_loaded() and _wanted != null else 0.0

## The loudness gain the current track plays with: its measure while `normalize_volume` is on,
## 0 dB otherwise or while it is still loading.
func get_track_gain_db() -> float:
	if not normalize_volume or not is_track_loaded() or _wanted == null:
		return 0.0
	return _wanted.gain_db

## Downloads (or relays) and decodes `url` into the cache without playing it, so a later
## `play_stream_url(url)` starts at once. Already cached or loading: nothing happens.
func prefetch(url: String) -> void:
	var clean_url: String = url.strip_edges()
	if not clean_url.is_empty():
		_ensure_track(clean_url)

## Prefetches the track a mode plays next, once the current one is loaded (so the two downloads
## never share the line), or at once when nothing is playing. A failed current track still lets
## the next one load.
func prefetch_next(next_url: String) -> void:
	if next_url.strip_edges().is_empty():
		return
	if not has_stream():
		prefetch(next_url)
		return
	notify_when_loaded(current_track_url, func(_ok: bool) -> void: prefetch(next_url))

## True when `url` is decoded and waiting in the cache.
func is_cached(url: String) -> bool:
	var track: LoadedTrack = _tracks.get(url.strip_edges()) as LoadedTrack
	return track != null and track.is_ready()

## Calls `done.call(true)` once the current track `url` is loaded, `done.call(false)` if it fails.
## Deferred at once when it is loaded already, or when `url` is empty (nothing to wait for). A
## different track played meanwhile forgets the request.
func notify_when_loaded(url: String, done: Callable) -> void:
	var clean_url: String = url.strip_edges()
	if clean_url.is_empty() or (clean_url == current_track_url and is_track_loaded()):
		done.call_deferred(true)
		return
	_load_waiters.append([clean_url, done])

func _notify_waiters(url: String, ok: bool) -> void:
	var waiting: Array = _load_waiters
	_load_waiters = []
	for entry: Array in waiting:
		if entry[0] == url:
			var done: Callable = entry[1]
			if done.is_valid():
				done.call(ok)
		else:
			_load_waiters.append(entry)

## Jumps the current track to `seconds` (clamped to the track). A paused track stays paused.
## Ignored while the track is still loading.
func seek(seconds: float) -> void:
	if _player == null or _player.stream == null:
		return
	var target: float = clampf(seconds, 0.0, maxf(get_track_length() - 0.05, 0.0))
	var was_paused: bool = _player.stream_paused
	if _player.playing:
		_player.seek(target)
	else:
		_player.play(target)
	_player.stream_paused = was_paused

## `start_paused`: the track loads (or attaches from the cache) paused at its start, for a mode
## that plays it later in fragments (Intro Flash); no audio frame leaks before `resume_stream`.
func play_stream_url(url: String, start_paused: bool = false) -> void:
	_play_stream_internal(url, game_music_volume, StreamKind.GAME_MUSIC, start_paused)

func play_preview_url(url: String) -> void:
	"""Play a preview URL (DeckBuilder, DeckView) using preview_volume."""
	_play_stream_internal(url, preview_volume, StreamKind.PREVIEW)

## Plays one of the player's own MP3s from the host's disk at preview volume (the deck builder).
## The file is read into RAM and played as an AudioStreamMP3; nothing is written. Host-side only:
## a match never hands a client a path (docs/LOCAL_MUSIC_PLAN.md, Phase 3).
## The file is not cached: the deck builder plays whatever is on disk now.
func play_preview_file(path: String) -> void:
	stop_stream()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		push_error("[AudioDirector] File audio non leggibile: %s" % path)
		return
	current_track_url = path
	_current_stream_kind = StreamKind.PREVIEW
	_current_stream_volume = preview_volume
	var track: LoadedTrack = LoadedTrack.new()
	track.url = path
	_wanted = track
	_load_mp3(track, bytes)

func play_stream_url_with_volume(url: String, volume: float) -> void:
	_play_stream_internal(url, volume, StreamKind.NONE)

## Plays `url` from the cache at once when it is there, or as soon as its load ends.
func _play_stream_internal(url: String, volume: float, kind: StreamKind, start_paused: bool = false) -> void:
	stop_stream()
	var clean_url: String = url.strip_edges()
	if clean_url.is_empty():
		return
	current_track_url = clean_url
	is_paused = start_paused
	_current_stream_kind = kind
	_current_stream_volume = volume
	# Waiters of another track will never hear back from it.
	var waiting: Array = _load_waiters
	_load_waiters = []
	for entry: Array in waiting:
		if entry[0] == clean_url:
			_load_waiters.append(entry)
	var track: LoadedTrack = _ensure_track(clean_url, true)
	if track == _wanted and track.is_ready():
		_attach(track)

var _current_stream_volume: float = 0.8

func pause_stream() -> void:
	if not has_stream() or is_paused:
		return
	is_paused = true
	if _player.stream != null:
		_player.stream_paused = true
	print("[AudioDirector] Streaming in pausa")
	stream_paused.emit()

func resume_stream() -> void:
	if not has_stream() or not is_paused:
		return
	is_paused = false
	if _player.stream != null:
		_player.stream_paused = false
	print("[AudioDirector] Streaming ripreso")
	stream_resumed.emit()

## Stops what plays. The cache keeps every track, and a load still running goes on into it.
func stop_stream() -> void:
	_wanted = null
	is_paused = false
	current_track_url = ""
	_current_stream_kind = StreamKind.NONE
	if _player != null:
		_player.stop()
		_player.stream = null

# ---- the cache: in-RAM download, relay and decode ------------------------------

## The cache entry of `url`, created (and its load started) when it is not there yet. `play`
## makes it the track asked for.
func _ensure_track(url: String, play: bool = false) -> LoadedTrack:
	var track: LoadedTrack = _tracks.get(url) as LoadedTrack
	if track != null:
		# Used again: it becomes the newest.
		_tracks.erase(url)
		_tracks[url] = track
		if play:
			_wanted = track
		return track
	track = LoadedTrack.new()
	track.url = url
	_tracks[url] = track
	if play:
		_wanted = track
	_evict()
	# Deferred, so a load never ends (a host relay answers at once) before the caller has asked
	# to be told (`notify_when_loaded`).
	_start_load.call_deferred(track)
	return track

func _start_load(track: LoadedTrack) -> void:
	if not _is_live(track):
		return
	if TrackRelay.is_relay_url(track.url):
		_fetch_relayed(track)
	else:
		_download(track)

## Keeps at least `count` tracks in the cache (Ordina la Mano: the whole hand, so listening to
## card 1 again after card 4 does not download it again while the clock runs). 0 goes back to
## `CACHE_LIMIT`; the extra tracks are dropped at the next load.
func reserve_cache(count: int) -> void:
	_cache_size = maxi(count, CACHE_LIMIT)

## Drops the oldest tracks past the cache size, never the one playing or asked for.
func _evict() -> void:
	for url: String in _tracks.keys():
		if _tracks.size() <= _cache_size:
			return
		var track: LoadedTrack = _tracks[url]
		if track != _wanted:
			_forget(track)

func _forget(track: LoadedTrack) -> void:
	if _tracks.get(track.url) == track:
		_tracks.erase(track.url)
	if track.http != null:
		track.http.cancel_request()
		track.http.queue_free()
		track.http = null

## True while `track` still matters: in the cache, or the one being played.
func _is_live(track: LoadedTrack) -> bool:
	return _tracks.get(track.url) == track or track == _wanted

func _download(track: LoadedTrack) -> void:
	track.http = HTTPRequest.new()
	track.http.timeout = DOWNLOAD_TIMEOUT_SECONDS
	track.http.body_size_limit = DOWNLOAD_BODY_LIMIT_BYTES
	add_child(track.http)
	track.http.request_completed.connect(_on_download_completed.bind(track))
	var err: Error = track.http.request(track.url)
	if err != OK:
		_load_failed.call_deferred(track, "Richiesta HTTP non avviata (errore %d)" % err)

## A player's own MP3 in a match: the host relays a tag-free clip over ENet (`TrackRelay`).
func _fetch_relayed(track: LoadedTrack) -> void:
	var bytes: PackedByteArray = await TrackRelay.fetch(track.url)
	if not _is_live(track):
		return
	if bytes.is_empty():
		_load_failed(track, "Brano dall'host non ricevuto")
		return
	_load_mp3(track, bytes)

## MP3 bytes already in RAM (a local preview, or a clip relayed by the match host), looping like a
## decoded preview. Godot decodes MP3 itself: no extension is needed.
func _load_mp3(track: LoadedTrack, bytes: PackedByteArray) -> void:
	var stream: AudioStreamMP3 = AudioStreamMP3.new()
	stream.data = bytes
	if stream.get_length() <= 0.0:
		_load_failed(track, "MP3 non valido")
		return
	stream.loop = true
	_start_job(_measure_job.bind(track, stream, AudioServer.get_mix_rate()))

func _on_download_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray, track: LoadedTrack) -> void:
	if track.http != null:
		track.http.queue_free()
		track.http = null
	if not _is_live(track):
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300 or body.is_empty():
		_load_failed(track, "Download fallito (risultato %d, HTTP %d)" % [result, response_code])
		return
	if not ClassDB.class_exists(DECODER_CLASS):
		# AacDecoder is looked up by name on purpose: a static reference would stop this script from parsing when the library is not built.
		_load_failed(track, "AacDecoder non disponibile: compila la GDExtension aac_audio (godot/src/aac_audio) per questa piattaforma.")
		return
	_start_job(_decode_job.bind(track, body, AudioServer.get_mix_rate()))

func _start_job(job: Callable) -> void:
	_reap_decode_threads(false)
	var thread: Thread = Thread.new()
	_decode_threads.append(thread)
	thread.start(job)

## Decode thread: AAC -> PCM -> a looping AudioStreamWAV, then its measure.
func _decode_job(track: LoadedTrack, body: PackedByteArray, mix_rate: float) -> void:
	var decoded: Dictionary = _run_decoder(body)
	if not bool(decoded.get("ok", false)):
		call_deferred("_load_failed", track, "Decodifica fallita: %s" % str(decoded.get("error", "unknown error")))
		return
	var stream: AudioStreamWAV = _build_stream(decoded)
	if stream == null:
		call_deferred("_load_failed", track, "Audio decodificato non valido")
		return
	_measure_job(track, stream, mix_rate)

## Decode thread: the loudness and the lead-in of a stream, measured once (`TrackLevel`).
func _measure_job(track: LoadedTrack, stream: AudioStream, mix_rate: float) -> void:
	call_deferred("_on_track_loaded", track, stream, TrackLevel.measure(stream, mix_rate))

func _run_decoder(body: PackedByteArray) -> Dictionary:
	var decoder: Object = ClassDB.instantiate(DECODER_CLASS)
	if decoder == null:
		return {"ok": false, "error": "AacDecoder could not be instantiated"}
	var decoded: Variant = decoder.call("decode_m4a", body)
	if not (decoder is RefCounted):
		decoder.free()
	if decoded is Dictionary:
		return decoded
	return {"ok": false, "error": "decode_m4a did not return a Dictionary"}

func _on_track_loaded(track: LoadedTrack, stream: AudioStream, level: Dictionary) -> void:
	_reap_decode_threads(false)
	if not _is_live(track):
		return
	track.stream = stream
	track.gain_db = float(level.get("gain_db", 0.0))
	track.lead_in = float(level.get("lead_in", 0.0))
	if track == _wanted and _player.stream == null:
		_attach(track)

## A track that did not load leaves the cache (a later request tries again). When it was the one
## asked for, the request stops and says so.
func _load_failed(track: LoadedTrack, message: String) -> void:
	_reap_decode_threads(false)
	if not _is_live(track):
		return
	push_error("[AudioDirector] %s: %s" % [message, track.url])
	_forget(track)
	if track == _wanted:
		var url: String = current_track_url
		stop_stream()
		_notify_waiters(url, false)
		stream_failed.emit(url)

## Puts a loaded track on the player, paused if the request was paused meanwhile.
func _attach(track: LoadedTrack) -> void:
	_player.stream = track.stream
	_player.volume_db = _current_stream_volume_db()
	_player.play()
	_player.stream_paused = is_paused
	print("[AudioDirector] Streaming avviato: ", current_track_url)
	stream_started.emit()
	_notify_waiters(current_track_url, true)

## The player's level: the volume setting of this kind of stream, plus the track's loudness gain.
func _current_stream_volume_db() -> float:
	var base_db: float = _base_volume_db()
	return base_db if base_db <= -80.0 else base_db + get_track_gain_db()

func _base_volume_db() -> float:
	if _current_stream_kind == StreamKind.GAME_MUSIC:
		return _track_volume_db()
	elif _current_stream_kind == StreamKind.PREVIEW:
		return _preview_volume_db()
	if _current_stream_volume <= 0.001:
		return -80.0
	var linear: float = clampf(_current_stream_volume * TRACK_GAIN_RATIO, TRACK_GAIN_MIN, TRACK_GAIN_MAX)
	return linear_to_db(linear)

func _build_stream(decoded: Dictionary) -> AudioStreamWAV:
	var pcm: PackedByteArray = decoded.get("pcm", PackedByteArray())
	var sample_rate: int = int(decoded.get("sample_rate", 0))
	var channels: int = int(decoded.get("channels", 0))
	@warning_ignore("integer_division")
	var frame_count: int = pcm.size() / (2 * channels) if channels > 0 else 0
	if sample_rate <= 0 or channels < 1 or channels > 2 or frame_count <= 0:
		push_error("[AudioDirector] Audio decodificato non valido: %d Hz, %d canali, %d byte" % [sample_rate, channels, pcm.size()])
		return null

	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = channels == 2
	stream.data = pcm
	# Loop the whole clip forever, as the former `loop-file=inf` did.
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frame_count
	return stream

func _track_volume_db() -> float:
	if game_music_volume <= 0.001:
		return -80.0
	var linear: float = clampf(game_music_volume * TRACK_GAIN_RATIO, TRACK_GAIN_MIN, TRACK_GAIN_MAX)
	return linear_to_db(linear)

## Updates the active stream player volume in real-time if currently playing.
func update_stream_volume() -> void:
	if _current_stream_kind == StreamKind.GAME_MUSIC:
		_current_stream_volume = game_music_volume
	elif _current_stream_kind == StreamKind.PREVIEW:
		_current_stream_volume = preview_volume
	if _player != null and (_player.playing or _player.stream != null):
		_player.volume_db = _current_stream_volume_db()

# ---- Menu background music ---------------------------------------------------------

## Starts the lobby background music with a fade-in from silence.
func start_lobby_music() -> void:
	if _lobby != null:
		_lobby.start(lobby_music_volume)

## Stops the lobby background music with a fade-out to silence.
func stop_lobby_music(fade_out: bool = true) -> void:
	if _lobby != null:
		_lobby.stop(fade_out)

## Starts the waiting room's music: `track` is one of `WAITING_TRACKS` (the room's, the same for every
## player). The same track already playing just fades to its level; an unknown track plays nothing.
func start_waiting_music(track: StringName) -> void:
	if _waiting == null or not WAITING_TRACKS.has(track):
		return
	if track != _waiting_track:
		var path: String = WAITING_MUSIC_PATH % track
		if not ResourceLoader.exists(path):
			push_warning("[AudioDirector] Waiting room music '%s' not found" % path)
			return
		_waiting.stop(false)
		_waiting.set_stream(load(path) as AudioStream)
		_waiting_track = track
	_waiting.start(lobby_music_volume)

func stop_waiting_music(fade_out: bool = true) -> void:
	if _waiting != null:
		_waiting.stop(fade_out)

## A random waiting room track, for the host that creates a room.
func pick_waiting_track() -> StringName:
	return WAITING_TRACKS.pick_random()

## Fades the menu music out of the way while a preview plays.
func duck_lobby_music() -> void:
	for music: MenuMusic in [_lobby, _waiting]:
		if music != null:
			music.duck()

## Brings the menu music back after a preview ends.
func restore_lobby_music() -> void:
	for music: MenuMusic in [_lobby, _waiting]:
		if music != null:
			music.restore(lobby_music_volume)

## The "lobby music" setting changed: the menu music that plays follows at once.
func _update_lobby_music_volume() -> void:
	for music: MenuMusic in [_lobby, _waiting]:
		if music != null:
			music.apply_setting(lobby_music_volume)
func _preview_volume_db() -> float:
	if preview_volume <= 0.001:
		return -80.0
	var linear: float = clampf(preview_volume * TRACK_GAIN_RATIO, TRACK_GAIN_MIN, TRACK_GAIN_MAX)
	return linear_to_db(linear)


## Joins finished decode threads (all of them when wait_all is true, e.g. on shutdown).
func _reap_decode_threads(wait_all: bool) -> void:
	for i in range(_decode_threads.size() - 1, -1, -1):
		var thread: Thread = _decode_threads[i]
		if wait_all or not thread.is_alive():
			thread.wait_to_finish()
			_decode_threads.remove_at(i)
