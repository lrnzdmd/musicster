class_name TeamsVariant
extends ClassicVariant

## *A Squadre* on the Classic table. Seats alternate between the teams (seat 0 team A, seat 1
## team B, ...), so the Classic turn order already alternates them. The members of a team point
## at one timeline in `peer_timelines`, like Timeline Condivisa does for the whole table; the
## other team bets; the chat stays inside each team.

## peer -> team (0 = A, 1 = B). Sent to every peer in `state()`.
var teams: Dictionary = {}
## Server: team -> turns it has played. Each team's members take its turns in seat order, so
## the teams keep alternating even when a leaver makes them uneven (A1 A2 B2 must not give A
## two turns in a row).
var _turns_of: Dictionary = {}


func team_of(pid: int) -> int:
	return int(teams.get(pid, -1))


func team_letter(team: int) -> String:
	return "AB"[team] if team >= 0 and team < TeamsGameMode.TEAMS else "?"


## The member whose board the team shares: the first seat of the team.
func _leader(team: int, ids: Array) -> int:
	var members: Array = []
	for pid: int in ids:
		if team_of(pid) == team:
			members.append(pid)
	members.sort()
	return members[0] if not members.is_empty() else -1


func anchor_boards(boards: Dictionary) -> Dictionary:
	teams.clear()
	for seat: int in scene.peer_order.size():
		teams[scene.peer_order[seat]] = seat % TeamsGameMode.TEAMS
	# Seat 0 (team A) plays the first turn.
	_turns_of = {0: 1, 1: 0}
	broadcast_state()
	for pid: int in boards:
		if pid != _leader(team_of(pid), boards.keys()):
			boards[pid] = []
	return boards


func boards_synced() -> void:
	var ids: Array = scene.peer_timelines.keys()
	for pid: int in ids:
		var leader: int = _leader(team_of(pid), ids)
		if leader >= 0 and leader != pid:
			scene.peer_timelines[pid] = scene.peer_timelines[leader]
	var chat: ChatBox = scene.get_node_or_null("%ChatBox") as ChatBox
	if chat != null:
		chat.team_of = team_of


## The members of `team` still at the table, in seat order.
func _members(team: int) -> Array:
	var members: Array = []
	for pid: int in scene.peer_order:
		if team_of(pid) == team:
			members.append(pid)
	return members


## The other team plays next, its members in turn. With a full table this is the plain seat
## order (A1 B1 A2 B2); after a leaver it still alternates the teams.
func advance_seat() -> void:
	var team: int = 1 - team_of(scene.active_peer_id) if team_of(scene.active_peer_id) >= 0 else 0
	var members: Array = _members(team)
	if members.is_empty():
		super.advance_seat()
		return
	var played: int = int(_turns_of.get(team, 0))
	_turns_of[team] = played + 1
	scene.current_turn_seat = scene.peer_order.find(members[played % members.size()])


## A team with nobody left has lost its players, not the match: it ends, scored as it stands.
func player_left(_peer: int, _seat: int) -> bool:
	for team: int in TeamsGameMode.TEAMS:
		if _members(team).is_empty():
			scene._server_end_game()
			return true
	return false


## Only the other team bets on a placement.
func can_bet(pid: int) -> bool:
	return team_of(pid) != team_of(scene.active_peer_id)


func decorate_seat(model: SeatModel) -> void:
	var team: int = team_of(model.peer)
	if team >= 0:
		model.tag = scene.tr("TM_SEAT_TAG") % team_letter(team)
	# A teammate of the active player watches: they do not bet.
	if scene.is_challenging_phase and model.peer != scene.active_peer_id and not can_bet(model.peer):
		model.set_status_pair([PlayerSeat.Status.IDLE, scene.tr("TM_SEAT_TEAMMATE")])


func state() -> Dictionary:
	return {"teams": teams}


func apply_state(new_state: Dictionary) -> void:
	teams = (new_state.get("teams", {}) as Dictionary).duplicate()


## Every member scores their team's timeline; the podium names the winning team.
func summary() -> Array:
	var entries: Array = []
	for pid: int in scene.peer_order:
		var cards: int = (scene.peer_timelines.get(pid, []) as Array).size()
		entries.append({"id": pid, "name": scene.tr("TM_SEAT_NAME") % [team_letter(team_of(pid)), scene._name_of(pid)], "score": cards, "tokens": scene.peer_tokens.get(pid, 0)})
	var best: int = -1
	var winning_team: int = -1
	for team: int in TeamsGameMode.TEAMS:
		var leader: int = _leader(team, scene.peer_order)
		var cards: int = (scene.peer_timelines.get(leader, []) as Array).size() if leader >= 0 else 0
		if cards > best:
			best = cards
			winning_team = team
		elif cards == best:
			winning_team = -1
	if winning_team < 0:
		return [entries, scene.tr("TM_DRAW")]
	return [entries, scene.tr("TM_TEAM_WINS") % team_letter(winning_team)]
