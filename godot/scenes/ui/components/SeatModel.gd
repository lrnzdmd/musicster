class_name SeatModel
extends RefCounted

## What one player's seat should show, as plain data (docs/REFACTOR_PLAN.md, Phase 5).
##
## A mode builds one per player from its own state and hands the array to a `SeatsRowView`;
## the view knows how to draw it. Fields a mode does not use keep their "not shown" default.

var peer: int = 0
var display_name: String = ""
## True for the local player.
var is_me: bool = false
## Cards on the timeline out of `cards_target` (pips). -1 = this mode does not count cards.
var cards: int = -1
var cards_target: int = 0
## Open-ended score ("N PUNTI"), for modes without a card target. -1 = not used.
var points: int = -1
## The translation key ("%d …") that names what `points` counts; empty = "N PUNTI".
## *Sopravvivenza* counts lives with it.
var points_key: StringName = &""
## Tokens in the wallet. -1 = this mode has no tokens, the counter is hidden.
var tokens: int = -1
## It is this player's turn.
var active: bool = false
## A short tag next to the name (the team letter of *A Squadre*). Empty = no tag.
var tag: String = ""
var status: PlayerSeat.Status = PlayerSeat.Status.IDLE
## Status text, already translated.
var status_text: String = ""


static func make(p_peer: int, p_name: String, p_is_me: bool) -> SeatModel:
	var model := SeatModel.new()
	model.peer = p_peer
	model.display_name = p_name
	model.is_me = p_is_me
	return model


## Sets the status from a `[PlayerSeat.Status, text]` pair, which is what the modes' status
## functions return.
func set_status_pair(pair: Array) -> SeatModel:
	status = pair[0]
	status_text = pair[1]
	return self
