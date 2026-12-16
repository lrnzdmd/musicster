class_name SharedTimelineVariant
extends ClassicVariant

## *Timeline Condivisa* on the Classic table. Every player's entry in `peer_timelines` points at
## the same array, so the rest of the table (placement checks, the board view, the end at
## `timeline_length`) works unchanged; only scoring and betting differ.

## peer -> points. Sent to every peer in `state()`.
var points: Dictionary = {}


## The owner of the shared board: the lowest peer id, the same on every peer.
func _owner(ids: Array) -> int:
	return ids.min()


func anchor_boards(boards: Dictionary) -> Dictionary:
	points.clear()
	var owner: int = _owner(boards.keys())
	for pid: int in boards:
		points[pid] = 0
		if pid != owner:
			boards[pid] = []
	broadcast_state()
	return boards


func boards_synced() -> void:
	var shared: Array = scene.peer_timelines[_owner(scene.peer_timelines.keys())]
	for pid: int in scene.peer_timelines.keys():
		scene.peer_timelines[pid] = shared


func betting_enabled() -> bool:
	return true


func bets_steal() -> bool:
	return false


func can_bet(pid: int) -> bool:
	return pid != scene.active_peer_id


## A bought card would be a bought point, and would end the shared board sooner.
func allows_trade() -> bool:
	return false


## Right: a point to the player. Wrong: a point to everybody else.
## A winning challenge bet on a wrong placement awards 1 point to the challenger.
func on_verdict(is_valid: bool, winner_peer: int) -> void:
	var active: int = scene.active_peer_id
	if is_valid and winner_peer == active:
		points[active] = int(points.get(active, 0)) + 1
	else:
		for pid: int in scene.peer_order:
			if pid != active:
				points[pid] = int(points.get(pid, 0)) + 1
		if not is_valid and not scene.current_bets.is_empty() and scene.server_live_card != null:
			var winning_bet: Dictionary = GameRules.resolve_theft(scene.peer_timelines[active], scene.server_live_card.year, scene.current_bets)
			if not winning_bet.is_empty():
				var win_pid: int = winning_bet["peer_id"]
				points[win_pid] = int(points.get(win_pid, 0)) + 1
	broadcast_state()


func decorate_seat(model: SeatModel) -> void:
	model.cards = -1
	model.points = int(points.get(model.peer, 0))


func state() -> Dictionary:
	return {"points": points}


func apply_state(new_state: Dictionary) -> void:
	points = (new_state.get("points", {}) as Dictionary).duplicate()


func summary() -> Array:
	var entries: Array = []
	for pid: int in scene.peer_order:
		entries.append({"id": pid, "name": scene._name_of(pid), "score": int(points.get(pid, 0))})
	return ranked(entries)
