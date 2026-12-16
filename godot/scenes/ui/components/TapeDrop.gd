class_name TapeDrop
extends Node

## "Il tempo parte con la musica": the one instant a timed phase really starts, decided by the
## host and shared by every mode (docs/ARCHITECTURE.md §4 "Turn handoff").
##
## A mode loads its tape with `load_tape()` on every peer (in its client handler) instead of
## starting the cassette. The tape is then held: the cassette shows the full time and does not
## run, a new track downloads paused, and the mode's own clock stands still because its
## `_process` reads `consume(delta)`. The host drops the tape when both:
##   - the lead-in is over (reading time + count-in, `StingerJuice.lead_in_seconds`), or the
##     player whose turn it is clicked to start at once (`request_skip`);
##   - every connected player has the track loaded, or `audio_wait_max_seconds` went by.
## The drop reaches every peer by RPC: the cassette starts the clock and the music together.
##
## The rules never ask the UI: `TurnStinger` and `MatchClock` only listen to these signals.
## It is a child of the mode scene with the same name on every peer, like `PauseSync`.

## A tape was loaded and is held. `actor_peer` is the player the phase belongs to (-1 = all).
signal hold_started(kind: Kind, actor_peer: int)
## One beat of the count-in, on every peer's own clock (presentation only).
signal beat(index: int, count: int)
## The lead-in is over but a track is still loading somewhere.
signal waiting_for_tape
## The tape dropped: the clock and the music start now.
signal dropped

## What the tape starts, which sets the lead-in.
## NONE: no hold, the cassette starts at once. TRACK: a new track in the same phase, held only
## until it is loaded everywhere. PHASE: a new phase (bets open, guessing), short reading.
## TURN: a new turn, full reading and count-in.
enum Kind { NONE, TRACK, PHASE, TURN }

## A client that never hears the drop (a lost host, a bug) lets go on its own this long after
## the longest legal wait. Network safety, not feel.
const LOST_DROP_GRACE_SECONDS: float = 3.0

## The deck the tape goes into.
@export var cassette: CassettePlayer
## Freezes the lead-in while the match is paused.
@export var pause_sync: PauseSync
@export_group("Juice override (this node only)")
## Profile to read the lead-in from; empty = the project default.
@export var juice: JuiceProfile

var _holding: bool = false
var _kind: Kind = Kind.NONE
var _actor: int = -1
## Lead-in of the current hold, in seconds, and the time held so far (paused time excluded).
var _lead: float = 0.0
var _elapsed: float = 0.0
var _beats: int = 0
var _beats_fired: int = 0
var _waiting_sent: bool = false
## The hold armed the cassette: if something else stops or starts it, the hold is over.
var _uses_cassette: bool = false
## The process frame a mode already advanced the hold in, through `consume`.
var _ticked_frame: int = -1
## How this peer knows its track is loaded. A test swaps it to keep a player's track "loading".
var audio_ready_check: Callable = _local_ready

# Authority: the cue being held, who has its track, whether its player asked to start.
var _cue: int = 0
var _ready_peers: Dictionary[int, bool] = {}
var _skip: bool = false

# Client: the last cue the host announced, the last one dropped, the last one reported ready.
var _armed_cue: int = 0
var _dropped_cue: int = 0
var _ready_cue: int = 0
## The host's drop came before this peer loaded the tape (the phase RPC was late): the next
## tape starts at once instead of waiting for a drop that already happened.
var _unclaimed_drop: bool = false


func _fx() -> StingerJuice:
	return JuiceProfile.resolve(juice).stinger


func _authority() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()


func _local_peer() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1


## True while a tape is loaded and waiting for its drop: a mode's clock must not run.
func is_holding() -> bool:
	return _holding


## The part of `delta` the mode's clock may run: all of it with no tape held, 0 while held, and
## what is left of it after a drop that happens inside it. A mode feeds its clocks, bots and
## effect timers with it, every frame of a timed phase. It also advances the hold itself, so a
## caller that drives `_process` by hand (the tests) moves the lead-in along with its clock.
func consume(delta: float) -> float:
	if not _holding:
		return delta
	_ticked_frame = Engine.get_process_frames()
	return _advance(delta)


## Waits for the drop when a tape is held; returns at once otherwise (a bot's turn starts here).
func wait_for_drop() -> void:
	if _holding:
		await dropped


func kind() -> Kind:
	return _kind


func actor_peer() -> int:
	return _actor


## Seconds of the lead-in of the current hold.
func lead_seconds() -> float:
	return _lead


## Loads the cassette for a timed phase of `seconds` and holds it until the drop. Call it on
## every peer where the mode used to call `cassette.start_playback`. `actor_peer` is the player
## the phase belongs to (only that player may start it early); -1 = everybody acts.
func load_tape(seconds: float, url: String, tape_kind: Kind, actor_peer: int = -1) -> void:
	if tape_kind == Kind.NONE or (_unclaimed_drop and not _authority()):
		_unclaimed_drop = false
		if _holding:
			_release(false)
		if cassette != null:
			cassette.start_playback(seconds, url)
		return
	if cassette != null:
		cassette.arm_playback(seconds, url)
	_hold(tape_kind, actor_peer)
	_uses_cassette = cassette != null


## Holds a phase whose clock is not the cassette's (a choice with no track playing yet): same
## lead-in, same drop, nothing loaded. Call it on every peer.
func hold_clock(tape_kind: Kind, actor_peer: int = -1) -> void:
	if tape_kind == Kind.NONE:
		return
	_hold(tape_kind, actor_peer)


## The phase moved on before the drop (the player already answered): the hold ends here as if
## the tape had dropped, and a cassette paused meanwhile stays paused. Call it on every peer,
## from the handler of the host's decision.
func end_hold() -> void:
	if _holding:
		_release(true)


## True when the local player may start the held phase at once: it is their phase, or they are
## the only human at the table.
func can_skip_locally() -> bool:
	if not _holding:
		return false
	return _actor == _local_peer() or _human_count() <= 1


## Asks to start the held phase now; the tape still waits for the tracks to load.
func request_skip() -> void:
	if not can_skip_locally():
		return
	if _authority():
		_skip = true
	else:
		_server_skip.rpc_id(1, _armed_cue)


func _hold(tape_kind: Kind, actor_peer: int) -> void:
	var fx: StingerJuice = _fx()
	_holding = true
	_kind = tape_kind
	_actor = actor_peer
	_lead = fx.lead_in_seconds(tape_kind)
	_elapsed = 0.0
	_beats = fx.count_in_beats if _lead > 0.0 else 0
	_beats_fired = 0
	_waiting_sent = false
	_uses_cassette = false
	if _authority():
		_cue += 1
		_ready_peers.clear()
		_skip = false
		if multiplayer.has_multiplayer_peer():
			_client_arm.rpc(_cue)
	hold_started.emit(tape_kind, actor_peer)


## Every input of the player the phase belongs to counts as "I'm ready": a click, a key, a tap.
## The event is not consumed, so the same click still places a card.
func _input(event: InputEvent) -> void:
	if not _holding or not event.is_pressed() or event.is_echo():
		return
	var mouse: InputEventMouseButton = event as InputEventMouseButton
	var key: InputEventKey = event as InputEventKey
	if (mouse != null and mouse.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]) or event is InputEventScreenTouch or (key != null and key.keycode != KEY_ESCAPE):
		request_skip()


## A scene whose clock is the cassette (Classic) never calls `consume`: the hold runs here. A
## frame a mode already advanced through `consume` is not counted twice.
func _process(delta: float) -> void:
	if _holding and _ticked_frame != Engine.get_process_frames():
		_advance(delta)


## Moves the hold on by `delta`; returns the time left over after a drop inside it (0 if none).
func _advance(delta: float) -> float:
	if _uses_cassette and not cassette.is_armed():
		_release(false) # the phase ended (or started its tape) before the drop: nothing to hold
		return delta
	if _is_paused():
		return 0.0
	_elapsed += delta
	var fx: StingerJuice = _fx()
	var read: float = fx.read_seconds(_kind)
	while _beats_fired < _beats and _elapsed >= read + _beats_fired * fx.beat_seconds:
		beat.emit(_beats_fired, _beats)
		_beats_fired += 1
	if _authority():
		var ready: bool = _everyone_ready()
		var skipped: bool = _skip and _elapsed >= fx.skip_min_seconds
		if (_elapsed >= _lead or skipped) and (ready or _elapsed >= _lead + fx.audio_wait_max_seconds):
			_drop_everywhere()
			# The clock gets only the time after the gate that opened: the lead-in when every
			# track was in, else the end of the longest wait.
			var gate: float = _lead if ready else _lead + fx.audio_wait_max_seconds
			return clampf(_elapsed - gate, 0.0, delta)
	else:
		_report_ready()
		if _elapsed >= _lead + fx.audio_wait_max_seconds + LOST_DROP_GRACE_SECONDS:
			_release(true) # the host's drop never came
			return 0.0
	if not _waiting_sent and _elapsed >= _lead + fx.waiting_hint_delay:
		_waiting_sent = true
		waiting_for_tape.emit()
	return 0.0


func _is_paused() -> bool:
	return pause_sync != null and pause_sync.is_paused()


## The local track is loaded (or there is none to wait for).
func _local_ready() -> bool:
	return not AudioDirector.has_stream() or AudioDirector.is_stream_ready()


func _human_count() -> int:
	return multiplayer.get_peers().size() + 1 if multiplayer.has_multiplayer_peer() else 1


func _everyone_ready() -> bool:
	if not audio_ready_check.call():
		return false
	if not multiplayer.has_multiplayer_peer():
		return true
	for peer: int in multiplayer.get_peers():
		if not _ready_peers.has(peer):
			return false
	return true


func _report_ready() -> void:
	if _armed_cue <= _dropped_cue or _ready_cue == _armed_cue or not audio_ready_check.call():
		return
	_ready_cue = _armed_cue
	_server_tape_ready.rpc_id(1, _armed_cue)


func _drop_everywhere() -> void:
	if multiplayer.has_multiplayer_peer():
		_client_drop.rpc(_cue)
	_release(true)


## The hold ends. `play` starts the armed cassette; false when a new tape replaces it at once.
func _release(play: bool) -> void:
	_holding = false
	_dropped_cue = _armed_cue
	if play and _uses_cassette:
		cassette.drop_playback()
	_uses_cassette = false
	dropped.emit()


@rpc("authority", "reliable")
func _client_arm(cue: int) -> void:
	_armed_cue = maxi(_armed_cue, cue)
	_unclaimed_drop = false


@rpc("authority", "reliable")
func _client_drop(cue: int) -> void:
	if cue < _armed_cue:
		return # a stale drop: a newer tape is already announced
	_armed_cue = cue
	if _holding:
		_release(true)
	else:
		_dropped_cue = cue
		_unclaimed_drop = true


@rpc("any_peer", "reliable")
func _server_tape_ready(cue: int) -> void:
	if _authority() and cue == _cue:
		_ready_peers[multiplayer.get_remote_sender_id()] = true


@rpc("any_peer", "reliable")
func _server_skip(cue: int) -> void:
	if not _authority() or cue != _cue or not _holding:
		return
	if multiplayer.get_remote_sender_id() == _actor or _human_count() <= 1:
		_skip = true
