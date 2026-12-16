class_name SeatsRowView
extends HBoxContainer

## The row of player badges at the top of the table (docs/REFACTOR_PLAN.md, Phase 5).
##
## A mode calls `apply()` with one `SeatModel` per player, as often as it likes: seats are
## created for new players, removed for players who left, and every value is handed to
## `PlayerSeat`, which ignores what it already shows, so repeated calls never replay a pop.
## The compact layout (from `compact_from` players on) and the spacing live here instead of
## being copied into every scene.

## A seat was built for a new player: the mode can tune it (connect signals, change cursor).
signal seat_created(seat: PlayerSeat, model: SeatModel)
## A seat was clicked (forwarded from `PlayerSeat`).
signal seat_pressed(peer_id: int)

## The badge to instance.
@export var seat_scene: PackedScene = preload("res://scenes/ui/PlayerSeat.tscn")
## From this many players on, full-size seats no longer fit in 1920 px: they go compact.
@export_range(2, 16) var compact_from: int = 6
## Space between seats.
@export var separation_normal: int = 26
## Space between seats in the compact layout.
@export var separation_compact: int = 12

## Seats by peer id.
var seats: Dictionary = {}
## Whether the last `apply()` used the compact layout.
var compact: bool = false


## True when `count` players are shown in the compact layout. A mode asks before building
## its models, because the status texts can depend on it.
func is_compact_for(count: int) -> bool:
	return count >= compact_from


func seat_for(peer: int) -> PlayerSeat:
	return seats.get(peer) as PlayerSeat


## `peer`'s character reacts for a moment (`PlayerSeat.react`); a peer without a seat is ignored.
func react(peer: int, pose: AvatarCatalog.Pose) -> void:
	var seat: PlayerSeat = seat_for(peer)
	if seat != null:
		seat.react(pose)


func apply(models: Array[SeatModel]) -> void:
	compact = is_compact_for(models.size())
	add_theme_constant_override("separation", separation_compact if compact else separation_normal)
	var present: Dictionary = {}
	for model: SeatModel in models:
		present[model.peer] = true
	for peer: int in seats.keys():
		if not present.has(peer):
			(seats[peer] as PlayerSeat).queue_free()
			seats.erase(peer)
	for model: SeatModel in models:
		var seat: PlayerSeat = seats.get(model.peer) as PlayerSeat
		if seat == null:
			seat = seat_scene.instantiate() as PlayerSeat
			seat.size_flags_vertical = Control.SIZE_SHRINK_END
			add_child(seat)
			seat.setup(model.peer, model.display_name, model.is_me)
			seat.seat_pressed.connect(seat_pressed.emit)
			seats[model.peer] = seat
			seat_created.emit(seat, model)
		seat.set_compact(compact)
		if model.cards >= 0:
			seat.set_cards(model.cards, model.cards_target)
		if model.points >= 0:
			seat.set_points(model.points, model.points_key)
		seat.set_tokens_visible(model.tokens >= 0)
		if model.tokens >= 0:
			seat.set_tokens(model.tokens)
		seat.set_active(model.active)
		seat.set_tag(model.tag)
		seat.set_status(model.status, model.status_text)
