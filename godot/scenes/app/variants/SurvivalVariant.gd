class_name SurvivalVariant
extends ClassicVariant

## *Sopravvivenza* on the Classic table: lives, elimination, last one standing.

## peer -> lives left. Sent to every peer in `state()`.
var lives: Dictionary = {}


func _survival() -> SurvivalGameMode:
	return GameRules.active_mode as SurvivalGameMode


func anchor_boards(boards: Dictionary) -> Dictionary:
	lives.clear()
	for pid: int in scene.peer_order:
		lives[pid] = _survival().lives
	broadcast_state()
	return boards


func alive(pid: int) -> bool:
	return int(lives.get(pid, 1)) > 0


## The placement is the active player's: wrong (or timed out) costs a life even if stolen. The
## thief of a stolen card wins `steal_lives` back, which can bring an eliminated player back in.
func on_verdict(is_valid: bool, winner_peer: int) -> void:
	var active: int = scene.active_peer_id
	if not is_valid or winner_peer != active:
		lives[active] = maxi(int(lives.get(active, 0)) - 1, 0)
		if is_valid and lives.has(winner_peer):
			lives[winner_peer] = mini(int(lives[winner_peer]) + _survival().steal_lives, _survival().lives)
		broadcast_state()


func is_over() -> bool:
	var standing: int = 0
	for pid: int in scene.peer_order:
		if alive(pid):
			standing += 1
	# Alone, play until the lives run out; with others, until one is left.
	return standing == 0 if scene.peer_order.size() <= 1 else standing <= 1


## The next seat that still has lives (also after a leaver voided a turn).
func advance_seat() -> void:
	for step: int in scene.peer_order.size():
		scene.current_turn_seat = (scene.current_turn_seat + 1) % scene.peer_order.size()
		if alive(scene.peer_order[scene.current_turn_seat]):
			return


## Cards do not score here, so buying one only costs more than SALTA for the same effect.
func allows_trade() -> bool:
	return false


## (A player out of lives can still bet, as in Classic: nobody just watches the rest of the
## match. `can_bet` is left to the base.)
func decorate_seat(model: SeatModel) -> void:
	if lives.is_empty():
		return
	# No card target here (the match runs to the last one standing): the seat counts lives.
	model.cards = -1
	model.points = int(lives.get(model.peer, 0))
	model.points_key = &"SV_SEAT_LIVES"
	if not alive(model.peer):
		model.set_status_pair([PlayerSeat.Status.LOST, scene.tr("SV_SEAT_OUT")])


func state() -> Dictionary:
	return {"lives": lives}


func apply_state(new_state: Dictionary) -> void:
	lives = (new_state.get("lives", {}) as Dictionary).duplicate()


## Most lives first, then the longest timeline.
func summary() -> Array:
	var entries: Array = []
	for pid: int in scene.peer_order:
		var cards: int = (scene.peer_timelines.get(pid, []) as Array).size()
		# The podium sorts by score: lives weigh more than any timeline can.
		entries.append({"id": pid, "name": scene._name_of(pid), "lives": int(lives.get(pid, 0)), "cards": cards, "score": int(lives.get(pid, 0)) * 100 + cards})
	return ranked(entries)
