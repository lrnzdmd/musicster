class_name CardFlightAnimator
extends Node

## Every flight of the stage card in the Classic screen (docs/REFACTOR_PLAN.md, Phase 6): onto
## a timeline slot, back to the stage after a recall, and back after a cancelled drag.
##
## A part of `GameScene`, not a reusable widget: it is handed the scene in `setup()` and reads
## the turn state from it. The scene owns WHEN a flight happens (turn flow, authority); this
## node owns HOW the card moves. The numbers are `JuiceProfile.flight`.

## The stage card (`GameScene.mystery_card`).
var card: CardUI
var scene: GameScene
## The flight in progress, if any.
var tween: Tween = null
## True from the first frame of a flight until its last: the stage card owns the card.
var is_flying: bool = false


func setup(p_scene: GameScene) -> void:
	scene = p_scene
	card = p_scene.mystery_card


## Stops the flight in progress without finishing it.
func kill() -> void:
	if tween and tween.is_valid():
		tween.kill()
	tween = null
	is_flying = false


## Where the stage card rests: the centre of MysteryCardSlot. Derived from the live
## layout rather than sampled once in _ready(), because a sampled coordinate races the
## deferred container sort and could capture a timeline slot as "home" on one peer.
func rest_pos() -> Vector2:
	var slot: Control = scene.mystery_card_slot
	if slot.size.x <= 0.0 or slot.size.y <= 0.0:
		return card.global_position
	return slot.global_position + (slot.size - card.size) * 0.5


## Takes the card out of its container's layout. The global position is captured and
## written straight back because `top_level` changes the space `position` is
## interpreted in, so toggling it naively makes the card jump.
func enter_top_level() -> void:
	if card.is_set_as_top_level():
		return
	var origin: Vector2 = card.global_position
	card.set_as_top_level(true)
	card.global_position = origin


## Hands the card back to its container in StageArea.
func exit_top_level() -> void:
	if not card.is_set_as_top_level():
		return
	card.set_as_top_level(false)
	card.position = Vector2.ZERO
	card.global_position = rest_pos()


## A cancelled drag: the card goes home, shaking first when it was dropped outside the table.
func cancel_return(with_shake: bool) -> void:
	kill()
	enter_top_level()
	is_flying = true
	var flight: FlightJuice = scene._flight()
	tween = create_tween()
	if with_shake:
		var cur: Vector2 = card.global_position
		for offset: float in flight.cancel_shake_offsets:
			tween.tween_property(card, "global_position:x", cur.x + offset, flight.cancel_shake_step)
	flight.cancel_return.tween_property(tween, card, ^"global_position", rest_pos())
	tween.parallel()
	flight.cancel_return_scale.tween_property(tween, card, ^"scale", Vector2.ONE)
	tween.parallel()
	flight.cancel_return_rotation.tween_property(tween, card, ^"rotation_degrees", 0.0)
	tween.tween_callback(func() -> void:
		tween = null
		is_flying = false
		exit_top_level()
		scene._sync_mystery_card_visibility()
		scene._refresh_displayed_timeline()
		scene.hud.update_reveal_affordances()
	)


## The card flies onto the slot it was placed on.
func fly_to_slot(slot_idx: int) -> void:
	var target_pos: Vector2 = scene.timeline_view.get_slot_global_position(slot_idx)
	if target_pos == Vector2.ZERO:
		return

	kill()

	var from_drag: bool = scene.stage_drag.was_placed_via_drag
	scene.stage_drag.was_placed_via_drag = false
	# A drop lands from close by, so it gets a short snap; a click flies the whole way.
	var flight: FlightJuice = scene._flight()
	var move_spec: TweenSpec = flight.place_from_drag if from_drag else flight.place
	var rotation_spec: TweenSpec = flight.place_from_drag_rotation if from_drag else flight.place_rotation

	# Escape the container for the duration of the flight. A Container re-owns
	# position/rotation/scale on every sort, and the sorts fire from unsynchronised UI
	# updates (the action bar toggling visibility, the opponent seats rebuilding), so
	# the flush landed on a different frame on each peer: the card ended up parked on
	# the timeline on one client and snapped back to the stage on another. Top-level,
	# the tween is the only writer of the transform, identically everywhere.
	enter_top_level()

	is_flying = true
	# The stage card owns the card for the whole flight, including the frame the
	# timeline placeholder appears, so the two never overlap.
	scene._sync_mystery_card_visibility()

	tween = create_tween()
	move_spec.tween_property(tween, card, ^"global_position", target_pos)
	tween.parallel()
	move_spec.tween_property(tween, card, ^"scale", Vector2.ONE)
	var placed_target: CardUI = scene.timeline_view.get_placed_card_node()
	if placed_target:
		placed_target.set_natural_rotation(scene.submitted_placement_rotation)
	var target_rot: float = scene.submitted_placement_rotation
	tween.parallel()
	rotation_spec.tween_property(tween, card, ^"rotation_degrees", target_rot)
	tween.tween_callback(func() -> void:
		SoundManager.play_card_place()
		tween = null
		is_flying = false
		var placed_node: CardUI = scene.timeline_view.get_placed_card_node()
		if placed_node:
			placed_node.modulate.a = 1.0
			placed_node.set_natural_rotation(scene.submitted_placement_rotation)
		# Landed: from here the timeline's card is the one the player sees.
		scene._sync_mystery_card_visibility()
		# The refresh during the flight left the timeline non-interactive; without this
		# the active player could not move the card to another slot.
		scene._refresh_displayed_timeline()
		scene.hud.update_reveal_affordances()
	)


## The card flies back from the timeline to the stage (a recall).
func fly_back() -> void:
	kill()

	enter_top_level()

	# Back on the stage the stage card owns the card again.
	scene.is_challenging_phase = false
	is_flying = true
	scene._sync_mystery_card_visibility()

	var flight: FlightJuice = scene._flight()
	tween = create_tween()
	flight.recall.tween_property(tween, card, ^"global_position", rest_pos())
	tween.parallel()
	flight.recall.tween_property(tween, card, ^"scale", Vector2.ONE)
	tween.parallel()
	flight.recall_rotation.tween_property(tween, card, ^"rotation_degrees", 0.0)
	tween.tween_callback(func() -> void:
		tween = null
		is_flying = false
		card.modulate = Color.WHITE
		# Back on the stage, so the container owns the resting layout again.
		exit_top_level()
		card.setup(null, false)
		card.flip_to_back()
		scene._sync_mystery_card_visibility()
		# Same as the landing: make the slots clickable again for the next placement.
		scene._refresh_displayed_timeline()
		scene.hud.update_reveal_affordances()
	)
