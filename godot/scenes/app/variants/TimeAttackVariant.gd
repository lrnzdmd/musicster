class_name TimeAttackVariant
extends ClassicVariant

## *Contro il Tempo* on the Classic table: a session clock instead of a card target, a time
## penalty for a mistake, no CONTINUA between cards, and a per-deck record.

var session_left: float = 0.0
## Right placements this session.
var right: int = 0
## The deck's best score before this session.
var record: int = 0
var _running: bool = false


func _rules() -> TimeAttackGameMode:
	return GameRules.active_mode as TimeAttackGameMode


func anchor_boards(boards: Dictionary) -> Dictionary:
	session_left = _rules().session_seconds
	right = 0
	record = SettingsManager.time_attack_record(GameSession.selected_deck_path)
	_running = true
	broadcast_state()
	return boards


## The session runs while a card is in play and its track plays: the tape's lead-in and the wait
## for the audio hold it, like they hold every other clock, and so does a game pause. Typing a
## name does not: in a race against the clock the naming field is not a free moment to think.
func process(delta: float) -> void:
	if not _running or not scene.has_turn_started or scene.match_over:
		return
	if scene.pause_sync.is_paused() or (scene.get_node("%TapeDrop") as TapeDrop).is_holding():
		return
	session_left = maxf(session_left - delta, 0.0)
	if session_left <= 0.0 and scene._is_server_authority():
		_running = false
		scene._server_end_game()


func on_verdict(is_valid: bool, winner_peer: int) -> void:
	if is_valid and winner_peer == scene.active_peer_id:
		right += 1
	else:
		session_left = maxf(session_left - _rules().mistake_penalty_seconds, 0.0)
	broadcast_state()


func awaits_continue() -> bool:
	return false


## The score is right placements, not cards: a bought card would be a bought point.
func allows_trade() -> bool:
	return false


func is_over() -> bool:
	return session_left <= 0.0


func clock_state() -> Array:
	if not _running:
		return []
	return [TurnClock.Mode.LISTENING, scene.tr("TA_CLOCK"), session_left, _rules().session_seconds]


func decorate_seat(model: SeatModel) -> void:
	model.cards = -1
	model.points = right


func state() -> Dictionary:
	return {"session_left": session_left, "right": right, "record": record}


func apply_state(new_state: Dictionary) -> void:
	session_left = float(new_state.get("session_left", session_left))
	right = int(new_state.get("right", right))
	record = int(new_state.get("record", record))
	_running = session_left > 0.0


## The score, and the deck's record (a new one is saved).
func summary() -> Array:
	_running = false
	if SettingsManager.submit_time_attack_score(GameSession.selected_deck_path, right):
		record = right
	var pid: int = scene.peer_order[0]
	return ranked([{"id": pid, "name": scene._name_of(pid), "score": right, "record": record}])
