extends Node

## Central Sound Effects (SFX) Manager for Musicster.
## Preloads and plays UI feedback sounds with polyphony limits, cooldowns,
## voice stealing, and stop/fade-out support.

const POOL_SIZE: int = 12
const SILENT_DB: float = -80.0

## The effects are `data/sfx/default.tres` (`SfxCatalog`): file, gain, polyphony, cooldown, pitch
## variation and an on/off switch per effect, all editable in the Musicster Tuning dock.

var sfx_players: Array[AudioStreamPlayer] = []
var entries: Dictionary = {}       # String (sfx name) -> SfxEntry

# Tracking state
var _player_sfx: Dictionary = {}    # AudioStreamPlayer -> String (sfx name)
var _player_start: Dictionary = {}  # AudioStreamPlayer -> int (msec when started)
var _fade_tweens: Dictionary = {}   # AudioStreamPlayer -> Tween
var _last_played: Dictionary = {}   # String -> int (msec)

func _ready() -> void:
	_init_player_pool()
	_load_sfx_samples()

func _init_player_pool() -> void:
	var sfx_bus_idx: int = AudioServer.get_bus_index("SFX")
	var bus_name: String = AudioServer.get_bus_name(sfx_bus_idx) if sfx_bus_idx >= 0 else "Master"
	for i in range(POOL_SIZE):
		var asp: AudioStreamPlayer = AudioStreamPlayer.new()
		asp.bus = bus_name
		asp.finished.connect(_on_player_finished.bind(asp))
		add_child(asp)
		sfx_players.append(asp)

func cleanup() -> void:
	# Stop all playing sounds and free pool players
	for p in sfx_players:
		if p.playing:
			p.stop()
		_kill_fade(p)
		if p.is_inside_tree():
			p.free()
	sfx_players.clear()
	entries.clear()
	_player_sfx.clear()
	_player_start.clear()
	_fade_tweens.clear()
	_last_played.clear()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE or what == NOTIFICATION_WM_CLOSE_REQUEST:
		cleanup()

func _load_sfx_samples() -> void:
	for entry: SfxEntry in SfxCatalog.get_default().entries:
		if entry == null or entry.id.is_empty():
			continue
		if entry.stream == null:
			push_warning("SfxManager: nessun file per '%s'" % entry.id)
			continue
		entries[String(entry.id)] = entry

# ---------------------------------------------------------------- PLAY

## Plays a sound and returns the player (null if skipped).
## Keep the returned player if you want to stop it later.
func play(sfx_name: String, pitch_scale: float = 1.0, volume_offset_db: float = 0.0) -> AudioStreamPlayer:
	var entry: SfxEntry = entries.get(sfx_name) as SfxEntry
	if entry == null or not entry.enabled:
		return null
	var now: int = Time.get_ticks_msec()

	# Anti-spam cooldown
	if now - int(_last_played.get(sfx_name, -100000)) < int(entry.cooldown * 1000.0):
		return null

	# Polyphony limit per sound: steal the oldest instance of the same sound
	var same: Array[AudioStreamPlayer] = _players_for(sfx_name)
	if same.size() >= entry.max_voices:
		_stop_player(_oldest(same))

	var player: AudioStreamPlayer = _get_available_player()
	_kill_fade(player)

	var rand: float = entry.pitch_rand
	var final_pitch: float = pitch_scale
	if rand > 0.0:
		final_pitch *= randf_range(1.0 - rand, 1.0 + rand)

	player.stream = entry.stream
	player.pitch_scale = final_pitch
	player.volume_db = _base_volume_db() + entry.volume_db + volume_offset_db
	player.play()

	_player_sfx[player] = sfx_name
	_player_start[player] = now
	_last_played[sfx_name] = now
	return player

# ---------------------------------------------------------------- STOP

## Stops every instance of a sound. fade_time > 0 gives a fade-out.
func stop(sfx_name: String, fade_time: float = 0.0) -> void:
	for p in _players_for(sfx_name):
		_stop_player(p, fade_time)

## Stops a specific player (the one returned by play()).
func stop_player(player: AudioStreamPlayer, fade_time: float = 0.0) -> void:
	if player and player in sfx_players:
		_stop_player(player, fade_time)

## Stops everything.
func stop_all(fade_time: float = 0.0) -> void:
	for p in sfx_players:
		if p.playing:
			_stop_player(p, fade_time)

func is_playing(sfx_name: String) -> bool:
	return not _players_for(sfx_name).is_empty()

# ---------------------------------------------------------------- INTERNALS

func _base_volume_db() -> float:
	if AudioDirector.sfx_volume <= 0.001:
		return SILENT_DB
	return linear_to_db(clampf(AudioDirector.sfx_volume * 1.5, 0.001, 2.0)) + 6.0

func _players_for(sfx_name: String) -> Array[AudioStreamPlayer]:
	var result: Array[AudioStreamPlayer] = []
	for p in sfx_players:
		if p.playing and _player_sfx.get(p, "") == sfx_name:
			result.append(p)
	return result

func _oldest(players: Array[AudioStreamPlayer]) -> AudioStreamPlayer:
	var oldest: AudioStreamPlayer = players[0]
	for p in players:
		if int(_player_start.get(p, 0)) < int(_player_start.get(oldest, 0)):
			oldest = p
	return oldest

func _get_available_player() -> AudioStreamPlayer:
	for asp in sfx_players:
		if not asp.playing:
			return asp
	# All busy: steal the oldest voice
	return _oldest(sfx_players)

func _stop_player(player: AudioStreamPlayer, fade_time: float = 0.0) -> void:
	if not player.playing:
		return
	_kill_fade(player)
	if fade_time <= 0.0:
		player.stop()
		_clear_tracking(player)
		return
	var tw: Tween = create_tween()
	_fade_tweens[player] = tw
	tw.tween_property(player, "volume_db", SILENT_DB, fade_time)
	tw.finished.connect(func() -> void:
		player.stop()
		_clear_tracking(player)
		_fade_tweens.erase(player))

func _kill_fade(player: AudioStreamPlayer) -> void:
	if _fade_tweens.has(player):
		var tw: Tween = _fade_tweens[player]
		if tw and tw.is_valid():
			tw.kill()
		_fade_tweens.erase(player)

func _clear_tracking(player: AudioStreamPlayer) -> void:
	_player_sfx.erase(player)
	_player_start.erase(player)

func _on_player_finished(player: AudioStreamPlayer) -> void:
	_clear_tracking(player)

# ---------------------------------------------------------------- SHORTCUTS

func play_chip_clack() -> void:
	play("chip_clack")

func play_card_place() -> void:
	play("card_place")

func play_token_bling() -> void:
	play("token_bling")

func play_success() -> void:
	play("star_sparkle")

func play_failure() -> void:
	play("womp_womp")
