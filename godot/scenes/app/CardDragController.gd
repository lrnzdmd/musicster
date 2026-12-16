class_name CardDragController
extends Node

## Picking the stage card up with the mouse in the Classic screen (docs/REFACTOR_PLAN.md,
## Phase 6): the grab, the follow, the magnetism towards the hovered slot, the drop and the
## cancel. A part of `GameScene`, handed the scene in `setup()`.
##
## It never decides a rule: a drop calls `GameScene._on_slot_chosen`, which asks the server;
## a drag up from a placed card asks for an unplace. The feel is `JuiceProfile.flight`.

var scene: GameScene
var card: CardUI
## The card follows the mouse.
var dragging: bool = false
## Where on the card the mouse took hold of it (the card centre).
var grab_offset: Vector2 = Vector2.ZERO
var last_mouse_pos: Vector2 = Vector2.ZERO
## The slot under the card while dragging, or -1.
var hovered_slot: int = -1
## The placement being made comes from a drop, so the flight to the slot is a short snap.
var was_placed_via_drag: bool = false
## The slot a placed card was picked up from, or -1.
var relocating_from_slot: int = -1


func setup(p_scene: GameScene) -> void:
	scene = p_scene
	card = p_scene.mystery_card
	card.gui_input.connect(_on_card_gui_input)
	p_scene.timeline_view.placed_card_drag_started.connect(on_placed_card_drag_started)


func _process(delta: float) -> void:
	if not dragging or scene == null:
		return
	var flight: FlightJuice = scene._flight()
	var mouse_pos: Vector2 = card.get_global_mouse_position()
	var target_pos: Vector2 = mouse_pos - grab_offset
	hovered_slot = scene.timeline_view.update_drag_hover(mouse_pos)
	if hovered_slot >= 0:
		var slot_pos: Vector2 = scene.timeline_view.get_slot_global_position(hovered_slot)
		if slot_pos != Vector2.ZERO:
			target_pos = target_pos.lerp(slot_pos, flight.drag_slot_pull)
	card.global_position = flight.drag_follow.step_v2(card.global_position, target_pos, delta)
	var vel_x: float = (mouse_pos.x - last_mouse_pos.x) / maxf(delta, 0.001)
	last_mouse_pos = mouse_pos
	var target_rot: float = clampf(vel_x * flight.drag_tilt_per_speed, -flight.drag_tilt_max, flight.drag_tilt_max)
	if hovered_slot >= 0:
		target_rot *= flight.drag_tilt_over_slot
	card.rotation_degrees = flight.drag_tilt.step_f(card.rotation_degrees, target_rot, delta)


func _input(event: InputEvent) -> void:
	if dragging and event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			finish()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			cancel(false)
			get_viewport().set_input_as_handled()


## The turn state every drag needs: it is the local player's turn, they are looking at their
## own table, and nothing is in flight or being revealed.
func _my_turn_and_free() -> bool:
	if not SettingsManager.drag_drop_enabled:
		return false
	var my_id: int = scene._local_peer_id()
	return my_id == scene.active_peer_id and scene.viewing_peer_id == my_id \
		and not scene.is_challenging_phase and not scene.is_turn_transitioning \
		and not scene.is_verdict_revealing and not scene.is_awaiting_continue \
		and not scene.stage_flight.is_flying


## The face-down card on the stage can be picked up: no placement yet.
func can_drag_stage() -> bool:
	return _my_turn_and_free() and scene.submitted_placement_slot < 0 and relocating_from_slot < 0


## The card already placed on the timeline can be picked up to move it.
func can_drag_placed() -> bool:
	return _my_turn_and_free() and (scene.submitted_placement_slot >= 0 or relocating_from_slot >= 0)


## The timeline asked to lift the placed card (the player pressed on it).
func on_placed_card_drag_started(start_global_pos: Vector2, from_slot: int) -> void:
	if not can_drag_placed():
		return
	scene.stage_flight.kill()

	relocating_from_slot = from_slot
	scene.submitted_placement_slot = -1

	scene.stage_flight.enter_top_level()
	card.visible = true
	card.z_index = 40
	card.pivot_offset = card.size * 0.5
	card.global_position = start_global_pos - card.size * 0.5
	card.scale = Vector2(1.06, 1.06)
	card.rotation_degrees = 0.0
	card.set_drag_lift(true)

	dragging = true
	_hold_grabbing(true)
	hovered_slot = -1
	grab_offset = card.size * 0.5
	last_mouse_pos = start_global_pos
	was_placed_via_drag = true

	# Show all slots as drop targets
	scene.timeline_view.placed_slot = -1
	scene.timeline_view.active_slots = true
	scene.timeline_view.rebuild_view()

	SoundManager.play_chip_clack()


func _on_card_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and can_drag_stage():
				start()
				card.accept_event()
			elif not mb.pressed and dragging:
				finish()
				card.accept_event()


## The player pressed on the face-down stage card.
func start() -> void:
	scene.stage_flight.kill()
	dragging = true
	_hold_grabbing(true)
	hovered_slot = -1
	scene.stage_flight.enter_top_level()
	card.z_index = 40
	card.pivot_offset = card.size * 0.5
	grab_offset = card.size * 0.5
	last_mouse_pos = card.get_global_mouse_position()
	card.set_drag_lift(true)
	var flight: FlightJuice = scene._flight()
	var lift_tween: Tween = create_tween()
	flight.drag_lift_squash_tween.tween_property(lift_tween, card, ^"scale", flight.drag_lift_squash)
	flight.drag_lift_scale_tween.tween_property(lift_tween, card, ^"scale", flight.drag_lift_scale)
	SoundManager.play_chip_clack()


## The mouse button was released: place the card on the hovered slot, or send it home.
func finish() -> void:
	if not dragging:
		return
	dragging = false
	_hold_grabbing(false)
	var chosen_slot: int = hovered_slot
	if chosen_slot < 0:
		chosen_slot = scene.timeline_view.get_slot_index_at_point(card.get_global_mouse_position(), 40.0)
	hovered_slot = -1
	scene.timeline_view.clear_drag_hover()
	card.set_drag_lift(false)
	card.z_index = 0
	var can_place: bool = can_drag_stage() or can_drag_placed()
	if chosen_slot >= 0 and can_place:
		var target_card: Card = scene.server_live_card if scene.server_live_card else card.card_data
		var timeline: TimelineView = scene.timeline_view
		var release_rot: float = timeline.calc_placement_rotation(chosen_slot, target_card) if timeline else PlacedCard.calc_slot_rotation(chosen_slot, target_card)
		scene.submitted_placement_rotation = release_rot
		was_placed_via_drag = true
		if relocating_from_slot >= 0:
			scene.submitted_placement_slot = relocating_from_slot
		relocating_from_slot = -1
		scene._on_slot_chosen(chosen_slot)
	else:
		var release_y: float = card.get_global_mouse_position().y
		var tried_drop: bool = release_y > stage_area_bottom()
		cancel(tried_drop)


## Bottom edge of the stage: dropping lower than this is "outside the table".
func stage_area_bottom() -> float:
	return scene.mystery_card_slot.get_global_rect().end.y


## Gives up the drag. A placed card dragged back up to the stage is recalled, one dropped
## elsewhere returns to its slot; a stage card flies home, shaking if it was dropped outside.
func cancel(with_shake: bool) -> void:
	dragging = false
	_hold_grabbing(false)
	hovered_slot = -1
	scene.timeline_view.clear_drag_hover()
	card.set_drag_lift(false)
	card.z_index = 0
	scene.stage_flight.kill()

	if relocating_from_slot >= 0:
		var release_y: float = card.get_global_mouse_position().y
		if release_y <= stage_area_bottom():
			# Dragged up towards stage -> recall/unplace
			scene.submitted_placement_slot = relocating_from_slot
			relocating_from_slot = -1
			scene._request_unplace()
			return
		else:
			# Restore to previous slot
			var restore_slot: int = relocating_from_slot
			scene.submitted_placement_slot = restore_slot
			relocating_from_slot = -1
			was_placed_via_drag = true
			scene._on_slot_chosen(restore_slot)
			return

	scene.stage_flight.cancel_return(with_shake)


## Full visual reset of the stage card. Every transform the card owns is restored and
## the card is handed back to the container, which then owns the resting layout again.
## Previously rotation and scale leaked between turns, and the card kept the previous
## turn's card_data and is_revealed through the whole next listening phase.
func reset_stage_card() -> void:
	dragging = false
	_hold_grabbing(false)
	hovered_slot = -1
	was_placed_via_drag = false
	if scene.timeline_view:
		scene.timeline_view.clear_drag_hover()
	card.set_drag_lift(false)
	card.z_index = 0
	scene.stage_flight.exit_top_level()
	card.modulate = Color.WHITE
	card.scale = Vector2.ONE
	card.rotation_degrees = 0.0
	card.setup(null, false)
	card.flip_to_back()
	card.position = Vector2.ZERO
	card.global_position = scene.stage_flight.rest_pos()


## The closed hand while a card is held. Set on the card (it sits under the mouse) and as the
## viewport default, so it stays on where the card lags a few pixels behind a fast mouse. On
## release the card goes back to the arrow; the stage refresh at the end of the flight puts the
## open hand back if the card can be picked up again.
func _hold_grabbing(on: bool) -> void:
	Input.set_default_cursor_shape(Input.CURSOR_DRAG if on else Input.CURSOR_ARROW)
	if card:
		card.mouse_default_cursor_shape = Control.CURSOR_DRAG if on else Control.CURSOR_ARROW


## The pointer over the card waiting on the timeline. A card that is both clickable (to
## reveal) and draggable shows the index finger: clicking wins. Only draggable: the open hand.
func sync_placed_card_cursor() -> void:
	if scene == null or scene.timeline_view == null:
		return
	var placed: CardUI = scene.timeline_view.get_placed_card_node()
	if placed == null:
		return
	var can_click: bool = scene._can_reveal() and scene.viewing_peer_id == scene._local_peer_id()
	var can_drag: bool = can_drag_placed()
	if can_click:
		placed.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	elif can_drag:
		placed.mouse_default_cursor_shape = CursorManager.GRAB
	else:
		placed.mouse_default_cursor_shape = Control.CURSOR_ARROW
