class_name TimelineView
extends Control

## Scrollable horizontal row representing a player's chronological timeline.
## Features:
## - Alternates cards with interactive Balatro-style [+] TimelineSlots: small pulsing squares
##   that open to card size under the mouse (only the nearest one at a time)
## - Bet token indicators displaying player badge and sequence number
## - Smooth horizontal mouse-wheel and mouse drag scrolling with bounce clamping

signal slot_chosen(index: int)
signal recall_requested
signal reveal_requested
signal card_clicked(card_ui: CardUI)
signal placed_card_drag_started(start_global_pos: Vector2, from_slot: int)

@export var is_interactive: bool = true:
	set(value):
		if is_interactive == value:
			return
		is_interactive = value
		_refresh_slot_activity()

## Size of every card on the row (timeline cards, the pending card) and of an open slot.
## (0, 0) = the table card of `data/look/layout.tres`; set it only to give this row its own size.
@export var card_size: Vector2 = Vector2.ZERO:
	get:
		return card_size if card_size != Vector2.ZERO else LayoutProfile.get_default().table_card_size()
	set(value):
		card_size = value
		if is_node_ready():
			_update_min_height()
			rebuild_view()

@export_group("Juice override (this node only)")
## Local juice override for this row and its cards; empty = the project default. The card tilt
## is its "Table feel" group.
@export var juice: JuiceProfile
@export_group("")

## Card tilt of this row. Starts from the profile's table feel; a scene or test may change it
## for this row only (nothing global is written).
var card_rotation_enabled: bool = true:
	set(value):
		card_rotation_enabled = value
		if is_node_ready():
			_update_cards_rotation()

## Largest tilt of a card of this row, in degrees.
var card_rotation_variation: float = 1.6:
	set(value):
		card_rotation_variation = maxf(value, 0.0)
		if is_node_ready():
			_update_cards_rotation()

var cards: Array[PlacedCard] = []
## Whose timeline the row shows (a peer id; -1 = nobody in particular). Its cards wear that
## player's card skin (`CardSkins.look_for_peer`) and follow it live: a skin chosen mid-match, by
## them or by this player, repaints the cards already on the row.
var owner_peer: int = -1:
	set(value):
		owner_peer = value
		_apply_owner_look()
## The look stamped on this row's cards (from `owner_peer`); null wears the viewer's own skin.
var card_look: CardLook = null
var active_slots: bool = false
var bets: Dictionary = {} # slot_index -> bet text "name#seq" or Dictionary {name, seq, color}
var disabled_slots: Array = [] # slots that cannot be clicked
var placed_card_rotation: float = 0.0
var _placed_press_pos: Vector2 = Vector2.ZERO
var _is_pressing_placed: bool = false
var _is_placed_drag_active: bool = false
const PLACED_DRAG_THRESHOLD: float = 7.0

## Name of the face-down node that stands in for the pending placement. Kept in one
## place because both the lookup and the authoring below must agree, and a mismatch
## silently sends get_slot_global_position() back to Vector2.ZERO.
const PLACED_CARD_NAME: StringName = &"PlacedMysteryCard"

@onready var scroll_container: ScrollContainer = $ScrollContainer
@onready var center_padding: MarginContainer = $ScrollContainer/CenterPadding
@onready var card_row: HBoxContainer = $ScrollContainer/CenterPadding/CardRow

var card_scene: PackedScene = preload("res://scenes/ui/Card.tscn")
var slot_scene: PackedScene = preload("res://scenes/ui/TimelineSlot.tscn")

# Smooth scrolling & drag physics state
var target_scroll_h: float = 0.0
var _current_scroll_float: float = 0.0
var _is_updating_scroll_internally: bool = false
var is_dragging: bool = false
var drag_start_mouse_x: float = 0.0
var drag_start_scroll: float = 0.0
var drag_velocity: float = 0.0
var last_drag_pos_x: float = 0.0

const SCROLL_LERP_SPEED: float = 14.0
const DRAG_FRICTION: float = 0.90
const BOUNCE_OVERSCROLL_LIMIT: float = 80.0
const WHEEL_STEP: float = 120.0

## A slot opens when the mouse is this close to its centre (horizontally) and folds again
## beyond the larger distance. The gap is hysteresis: without it a mouse resting on the
## border would make the slot open and close every frame.
const SLOT_OPEN_DISTANCE: float = 110.0
const SLOT_CLOSE_DISTANCE: float = 150.0
## Room above and below the cards for the open-slot overshoot and the card hover scale.
const VERTICAL_SLACK: float = 28.0

## Every slot of the current row, in order. Freed nodes are dropped on rebuild.
var _slots: Array[TimelineSlot] = []
## The slot that is open because of the mouse (bet slots are open on their own).
var _expanded_slot: TimelineSlot = null
var _pointer_in_window: bool = true
var is_external_drag: bool = false
## Frame of the last rebuild: the new row has not been laid out until the frame after.
var _rebuild_frame: int = -1

func _ready() -> void:
	var table: TableJuice = JuiceProfile.resolve(juice).table
	card_rotation_enabled = table.rotation_enabled
	card_rotation_variation = table.max_rotation_variation
	_update_min_height()
	if scroll_container:
		scroll_container.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		_current_scroll_float = float(scroll_container.scroll_horizontal)
		target_scroll_h = _current_scroll_float
		scroll_container.gui_input.connect(_handle_scroll_input)
		var hbar: HScrollBar = scroll_container.get_h_scroll_bar()
		if hbar:
			hbar.visible = false
			hbar.value_changed.connect(_on_h_scroll_bar_changed)
	var skins: Node = get_node_or_null("/root/CardSkins")
	if skins != null:
		skins.skin_changed.connect(_apply_owner_look)
	var network: Node = get_node_or_null("/root/NetworkManager")
	if network != null:
		network.roster_updated.connect(_apply_owner_look)

## Restamps the owner's skin on the cards already on the row (a rebuild stamps new ones itself).
func _apply_owner_look(_changed: Variant = null) -> void:
	var look: CardLook = CardSkins.look_for_peer(owner_peer) if owner_peer >= 0 else null
	if look == card_look:
		return
	card_look = look
	if card_row != null:
		for node: Node in card_row.find_children("*", "CardUI", true, false):
			(node as CardUI).card_look = look

func calc_placement_rotation(slot_idx: int, p_card: Card = null) -> float:
	return PlacedCard.calc_slot_rotation(slot_idx, p_card, _max_tilt())

## Whether cards of this row tilt at all.
func _tilts() -> bool:
	return card_rotation_enabled and card_rotation_variation > 0.0

## The tilt limit this row passes to `PlacedCard`: 0 when tilting is off.
func _max_tilt() -> float:
	return card_rotation_variation if _tilts() else 0.0

func _update_cards_rotation() -> void:
	if not is_inside_tree() or not is_node_ready() or card_row == null:
		return

	var base_sign: float = 1.0
	var visual_idx: int = 0

	for child: Node in card_row.get_children():
		if child is TimelineSlot:
			continue

		var c_node: CardUI = null
		if child is CardUI:
			c_node = child
		elif child.has_node(NodePath(PLACED_CARD_NAME)):
			c_node = child.get_node(NodePath(PLACED_CARD_NAME)) as CardUI
		else:
			for gc in child.get_children():
				if gc is CardUI:
					c_node = gc
					break

		if c_node == null:
			continue

		var final_rot: float = 0.0
		c_node.micro_rotation_enabled = _tilts()
		if _tilts():
			var sign_val: float = base_sign if (visual_idx % 2 == 0) else -base_sign
			if c_node.card_data != null:
				final_rot = sign_val * absf(PlacedCard.calc_deterministic_rotation(c_node.card_data, card_rotation_variation))
			else:
				var min_v: float = card_rotation_variation * 0.5
				final_rot = sign_val * (min_v + (card_rotation_variation - min_v) * 0.7)
		c_node.set_natural_rotation(final_rot)
		if child.name == PLACED_CARD_NAME or c_node.name == PLACED_CARD_NAME:
			placed_card_rotation = final_rot
		visual_idx += 1

	if not cards.is_empty():
		for p_card: PlacedCard in cards:
			if not card_rotation_enabled or card_rotation_variation <= 0.0:
				p_card.rotation_deg = 0.0
			elif p_card.card != null:
				p_card.rotation_deg = PlacedCard.calc_deterministic_rotation(p_card.card, card_rotation_variation)

func _on_h_scroll_bar_changed(val: float) -> void:
	if _is_updating_scroll_internally:
		return
	_current_scroll_float = val
	target_scroll_h = val
	drag_velocity = 0.0

func _process(delta: float) -> void:
	if not scroll_container:
		return

	var max_scroll: float = _get_max_scroll()

	if is_dragging:
		# Clamped with elastic resistance when overscrolled
		var clamped_target: float = _clamp_with_elastic(target_scroll_h, 0.0, max_scroll)
		_current_scroll_float = lerp(_current_scroll_float, clamped_target, 0.35)
	else:
		# Apply inertial momentum if any
		if abs(drag_velocity) > 0.5:
			target_scroll_h += drag_velocity * delta
			drag_velocity *= pow(DRAG_FRICTION, delta * 60.0)
		else:
			drag_velocity = 0.0

		# Bounce clamp back to valid boundaries [0, max_scroll]
		if target_scroll_h < 0.0:
			target_scroll_h = lerp(target_scroll_h, 0.0, delta * 12.0)
		elif target_scroll_h > max_scroll:
			target_scroll_h = lerp(target_scroll_h, max_scroll, delta * 12.0)

		_current_scroll_float = lerp(_current_scroll_float, target_scroll_h, delta * SCROLL_LERP_SPEED)

	_is_updating_scroll_internally = true
	scroll_container.scroll_horizontal = int(round(_current_scroll_float))
	_is_updating_scroll_internally = false

	_update_slot_proximity()

func _notification(what: int) -> void:
	# The last known mouse position stays valid after the pointer leaves the window, so
	# without this a slot would stay open under a mouse that is somewhere else entirely.
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_pointer_in_window = false
	elif what == NOTIFICATION_WM_MOUSE_ENTER:
		_pointer_in_window = true

## The row must fit the cards plus room for the overshoot of an opening slot.
func _update_min_height() -> void:
	custom_minimum_size.y = maxf(custom_minimum_size.y, card_size.y + VERTICAL_SLACK)

# --- Slot proximity ---

## Opens the slot nearest to the mouse and folds the previous one. The decision is made
## here, not in the slots, so two neighbours can never both be open and the work is one
## pass over the row per frame.
func _update_slot_proximity() -> void:
	if _slots.is_empty() or is_external_drag:
		return
	# Opening or closing a slot changes the width of the content under a scrolling row;
	# let the scroll settle first so the two never fight.
	if _is_scrolling():
		return
	var nearest: TimelineSlot = _find_slot_near_pointer()
	if nearest == _expanded_slot:
		return
	if is_instance_valid(_expanded_slot):
		_expanded_slot.set_expanded(false)
	_expanded_slot = nearest
	if _expanded_slot:
		_expanded_slot.set_expanded(true)

func _is_scrolling() -> bool:
	return is_dragging or absf(drag_velocity) > 0.5 or absf(target_scroll_h - _current_scroll_float) > 1.0

## The interactive slot closest to the mouse, or null when the mouse is outside the
## timeline's band or no slot is near enough.
##
## Distances use the SETTLED layout (every slot at its resting width), never the live node
## positions. Opening a slot widens the row, which moves that slot's own centre; measured
## against live positions the slot would move out of range as it opens, close, move back
## and flicker. The settled layout does not depend on any running animation.
func _find_slot_near_pointer() -> TimelineSlot:
	if not is_interactive or not _pointer_in_window:
		return null
	return get_slot_at_point(get_global_mouse_position())

func get_slot_at_point(global_pos: Vector2, expand_vertical_band: float = 0.0) -> TimelineSlot:
	if not is_interactive or _slots.is_empty():
		return null
	var band_rect: Rect2 = get_global_rect().grow_individual(0.0, expand_vertical_band, 0.0, expand_vertical_band)
	if not band_rect.has_point(global_pos):
		return null
	var lefts: Dictionary = _settled_lefts(-1)
	var nearest: TimelineSlot = null
	var nearest_distance: float = INF
	for slot: TimelineSlot in _slots:
		if not is_instance_valid(slot) or not slot.is_active or slot.has_bet:
			continue
		if not lefts.has(slot):
			continue
		var center_x: float = float(lefts[slot]) + slot.get_rest_width() * 0.5
		var distance: float = absf(global_pos.x - center_x)
		var limit: float = (SLOT_CLOSE_DISTANCE if slot == _expanded_slot else SLOT_OPEN_DISTANCE) + expand_vertical_band * 0.5
		if distance > limit or distance >= nearest_distance:
			continue
		nearest = slot
		nearest_distance = distance
	return nearest

func get_slot_index_at_point(global_pos: Vector2, expand_vertical_band: float = 40.0) -> int:
	var slot: TimelineSlot = get_slot_at_point(global_pos, expand_vertical_band)
	return slot.slot_index if slot != null else -1

func update_drag_hover(global_pos: Vector2) -> int:
	is_external_drag = true
	var nearest: TimelineSlot = get_slot_at_point(global_pos, 40.0)
	if nearest != _expanded_slot:
		if is_instance_valid(_expanded_slot):
			_expanded_slot.set_expanded(false)
		_expanded_slot = nearest
		if _expanded_slot:
			_expanded_slot.set_expanded(true)
			SoundManager.play_chip_clack()
	return _expanded_slot.slot_index if _expanded_slot != null else -1

func clear_drag_hover() -> void:
	is_external_drag = false
	if is_instance_valid(_expanded_slot):
		_expanded_slot.set_expanded(false)
	_expanded_slot = null

## Re-applies the interactive flag to the slots already on the row.
func _refresh_slot_activity() -> void:
	for slot: TimelineSlot in _slots:
		if is_instance_valid(slot):
			slot.set_active(is_interactive and slot.slot_index not in disabled_slots)

# --- Settled layout ---

## Global x of the left edge of every row child once all animations have finished and no
## slot is open because of the mouse. `card_slot` is the index of the slot a card is about
## to replace (counted at card width), or -1.
func _settled_lefts(card_slot: int) -> Dictionary:
	var children: Array[Node] = card_row.get_children()
	var separation: float = float(card_row.get_theme_constant("separation"))
	var widths: Array[float] = []
	var total_width: float = separation * maxf(float(children.size() - 1), 0.0)
	for child in children:
		var width: float = card_size.x
		if child is TimelineSlot and (child as TimelineSlot).slot_index != card_slot:
			width = (child as TimelineSlot).get_rest_width()
		widths.append(width)
		total_width += width

	# CardRow is centred in the padding while it is narrower than the view; wider than the
	# view it starts at the padding edge and the scroll offset is already in its position.
	var margin_left: float = float(center_padding.get_theme_constant("margin_left"))
	var margin_right: float = float(center_padding.get_theme_constant("margin_right"))
	var inner_width: float = scroll_container.size.x - margin_left - margin_right
	var left: float = center_padding.global_position.x + margin_left + maxf(0.0, (inner_width - total_width) * 0.5)

	var lefts: Dictionary = {}
	for i in range(children.size()):
		lefts[children[i]] = left
		left += widths[i] + separation
	return lefts

func _clamp_with_elastic(val: float, min_val: float, max_val: float) -> float:
	if val < min_val:
		var diff: float = min_val - val
		return min_val - (diff * BOUNCE_OVERSCROLL_LIMIT) / (diff + BOUNCE_OVERSCROLL_LIMIT)
	elif val > max_val:
		var diff: float = val - max_val
		return max_val + (diff * BOUNCE_OVERSCROLL_LIMIT) / (diff + BOUNCE_OVERSCROLL_LIMIT)
	return val

func _get_max_scroll() -> float:
	if not scroll_container:
		return 0.0
	var hbar: HScrollBar = scroll_container.get_h_scroll_bar()
	if hbar and hbar.max_value > 0.0 and hbar.page > 0.0:
		return max(0.0, hbar.max_value - hbar.page)
	if card_row:
		var content_width: float = card_row.get_combined_minimum_size().x + 64.0
		var view_width: float = scroll_container.size.x
		return max(0.0, content_width - view_width)
	return 0.0

func _gui_input(event: InputEvent) -> void:
	_handle_scroll_input(event)

func _unhandled_input(event: InputEvent) -> void:
	if is_dragging:
		_handle_scroll_input(event)
		return

	var event_global_pos: Vector2 = get_global_mouse_position()
	if event is InputEventMouse:
		event_global_pos = (event as InputEventMouse).global_position
	elif event is InputEventPanGesture:
		event_global_pos = (event as InputEventPanGesture).position

	if get_global_rect().has_point(event_global_pos):
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
				_handle_scroll_input(event)
		elif event is InputEventPanGesture:
			_handle_scroll_input(event)

func _handle_scroll_input(event: InputEvent) -> void:
	if not scroll_container:
		return

	var max_scroll: float = _get_max_scroll()

	# Mouse wheel horizontal / vertical scroll
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.is_pressed():
			if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN or mb.button_index == MOUSE_BUTTON_WHEEL_RIGHT:
				if max_scroll > 0.0:
					target_scroll_h = clamp(target_scroll_h + WHEEL_STEP, 0.0, max_scroll)
					drag_velocity = 0.0
					accept_event()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_LEFT:
				if max_scroll > 0.0:
					target_scroll_h = clamp(target_scroll_h - WHEEL_STEP, 0.0, max_scroll)
					drag_velocity = 0.0
					accept_event()
			elif mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_LEFT:
				# Initiate click-drag panning on empty area
				if not is_dragging:
					is_dragging = true
					drag_start_mouse_x = mb.global_position.x
					last_drag_pos_x = mb.global_position.x
					drag_start_scroll = target_scroll_h
					drag_velocity = 0.0
					accept_event()
		else:
			if is_dragging and (mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_LEFT):
				is_dragging = false
				accept_event()

	elif event is InputEventMouseMotion and is_dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var delta_x: float = mm.global_position.x - last_drag_pos_x
		last_drag_pos_x = mm.global_position.x
		target_scroll_h -= delta_x
		drag_velocity = -mm.velocity.x
		accept_event()

	elif event is InputEventPanGesture:
		var pan: InputEventPanGesture = event as InputEventPanGesture
		if max_scroll > 0.0:
			var delta_pan: float = pan.delta.x + pan.delta.y
			target_scroll_h = clamp(target_scroll_h + delta_pan * WHEEL_STEP, 0.0, max_scroll)
			drag_velocity = 0.0
			accept_event()

## Centers or ensures the given slot or placed card is visible in the viewport.
func scroll_to_slot(index: int) -> void:
	var target_node: Control = _find_slot_node(index)
	if target_node == null or not scroll_container:
		return

	var max_scroll: float = _get_max_scroll()
	if max_scroll <= 0.0:
		return

	var row_node: Control = target_node if target_node.get_parent() == card_row else target_node.get_parent() as Control
	var node_x: float = row_node.position.x
	var node_w: float = row_node.size.x if row_node.size.x > 0.0 else row_node.custom_minimum_size.x
	var view_w: float = scroll_container.size.x

	var desired_scroll: float = node_x + (node_w * 0.5) - (view_w * 0.5)
	target_scroll_h = clamp(desired_scroll, 0.0, max_scroll)

var placed_slot: int = -1

func set_timeline(p_cards: Array[PlacedCard], show_slots: bool = false, p_bets: Dictionary = {}, p_disabled_slots: Array = [], p_placed_slot: int = -1) -> void:
	cards = p_cards
	active_slots = show_slots
	bets = p_bets
	disabled_slots = p_disabled_slots
	placed_slot = p_placed_slot
	rebuild_view()

func rebuild_view() -> void:
	if not is_inside_tree():
		return

	_slots.clear()
	_expanded_slot = null
	_rebuild_frame = Engine.get_process_frames()

	for child in card_row.get_children():
		# Detach immediately, free later: a queued node still occupies its name, so
		# building a fresh row in the same frame would make Godot auto-rename the new
		# PlacedMysteryCard (breaking name lookups like get_slot_global_position).
		card_row.remove_child(child)
		child.queue_free()

	# If timeline is empty, provide initial slot 0 (or placed card)
	if cards.is_empty():
		if placed_slot == 0:
			_add_placed_card_node(0, 1.0)
		elif active_slots:
			_add_slot(0)
		return

	var base_sign: float = 1.0
	if not cards.is_empty() and cards[0].rotation_deg != 0.0:
		base_sign = 1.0 if cards[0].rotation_deg > 0.0 else -1.0

	var visual_idx: int = 0

	# Slot or placed card before first card (index 0)
	if placed_slot == 0:
		_add_placed_card_node(visual_idx, base_sign)
		visual_idx += 1
	elif active_slots:
		_add_slot(0)

	for i in range(cards.size()):
		var p_card: PlacedCard = cards[i]
		var c_node: CardUI = _make_card_node()
		c_node.setup(p_card.card, true)

		var final_rot: float = 0.0
		if card_rotation_enabled and card_rotation_variation > 0.0:
			var mag: float = absf(p_card.rotation_deg)
			if mag == 0.0:
				mag = absf(PlacedCard.calc_deterministic_rotation(p_card.card, card_rotation_variation))
			var sign_val: float = base_sign if (visual_idx % 2 == 0) else -base_sign
			final_rot = sign_val * mag
		p_card.rotation_deg = final_rot
		c_node.set_natural_rotation(final_rot)
		c_node.clicked.connect(func(ui: CardUI): card_clicked.emit(ui))
		visual_idx += 1

		# After each card i (slot i + 1)
		var next_slot_idx: int = i + 1
		if placed_slot == next_slot_idx:
			_add_placed_card_node(visual_idx, base_sign)
			visual_idx += 1
		elif active_slots:
			_add_slot(next_slot_idx)

## One place decides how big a card on the row is. It is centred vertically instead of
## filling the row, because the row grows taller for a moment while a slot opens and the
func _draw_dashed_slot_outline(canvas: Control, size: Vector2) -> void:
	var w: float = size.x
	var h: float = size.y
	var radius: float = clampf(w * (38.0 / 500.0), 5.0, minf(w, h) * 0.5)
	# Theme type `DashedUnderlay`: yellow on Neo Dark, royal purple on Neo Light.
	var c: Color = canvas.get_theme_color(&"outline", &"DashedUnderlay")
	var stroke: float = 3.0
	var dash: float = 8.0
	canvas.draw_dashed_line(Vector2(radius, 0), Vector2(w - radius, 0), c, stroke, dash, true)
	canvas.draw_dashed_line(Vector2(w, radius), Vector2(w, h - radius), c, stroke, dash, true)
	canvas.draw_dashed_line(Vector2(w - radius, h), Vector2(radius, h), c, stroke, dash, true)
	canvas.draw_dashed_line(Vector2(0, h - radius), Vector2(0, radius), c, stroke, dash, true)
	canvas.draw_arc(Vector2(radius, radius), radius, PI, PI * 1.5, 8, c, stroke, true)
	canvas.draw_arc(Vector2(w - radius, radius), radius, PI * 1.5, TAU, 8, c, stroke, true)
	canvas.draw_arc(Vector2(w - radius, h - radius), radius, 0.0, PI * 0.5, 8, c, stroke, true)
	canvas.draw_arc(Vector2(radius, h - radius), radius, PI * 0.5, PI, 8, c, stroke, true)

## One place decides how big a card on the row is. It is centred vertically instead of
## filling the row, because the row grows taller for a moment while a slot opens and the
## cards must not stretch with it.
## A plain Control wrapper insulates CardUI from HBoxContainer's fit_child_in_rect,
## which would otherwise forcefully reset rotation_degrees to 0.0 and scale to 1.0 on every sort.
func _make_card_node(with_underlay: bool = false, is_placed: bool = false) -> CardUI:
	var wrapper: Control = Control.new()
	wrapper.name = PLACED_CARD_NAME if is_placed else &"CardWrapper"
	wrapper.custom_minimum_size = card_size
	wrapper.size = card_size
	wrapper.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wrapper.mouse_filter = Control.MOUSE_FILTER_PASS
	if is_placed:
		wrapper.gui_input.connect(_on_placed_mystery_gui_input)
	card_row.add_child(wrapper)

	if with_underlay:
		var underlay: Control = Control.new()
		underlay.name = &"DashedSlotUnderlay"
		underlay.custom_minimum_size = card_size
		underlay.size = card_size
		underlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		underlay.draw.connect(func() -> void:
			_draw_dashed_slot_outline(underlay, card_size)
		)
		wrapper.add_child(underlay)

	var c_node: CardUI = card_scene.instantiate() as CardUI
	c_node.custom_minimum_size = card_size
	c_node.size = card_size
	c_node.pivot_offset = card_size * 0.5
	c_node.juice = juice
	c_node.card_look = card_look
	c_node.micro_rotation_enabled = _tilts()
	wrapper.add_child(c_node)
	return c_node

func _add_placed_card_node(v_idx: int = 0, base_sign: float = 1.0) -> CardUI:
	var c_node: CardUI = _make_card_node(true, true)
	# Mystery face-down card awaiting verdict
	c_node.setup(null, false)
	c_node.name = PLACED_CARD_NAME
	if not card_rotation_enabled or card_rotation_variation <= 0.0:
		placed_card_rotation = 0.0
	else:
		var mag: float = absf(placed_card_rotation)
		if mag == 0.0:
			var min_v: float = card_rotation_variation * 0.5
			mag = min_v + randf() * (card_rotation_variation - min_v)
		var sign_val: float = base_sign if (v_idx % 2 == 0) else -base_sign
		placed_card_rotation = sign_val * mag
	c_node.set_natural_rotation(placed_card_rotation)
	# Left-click click/drag, Right-click recalls
	c_node.gui_input.connect(_on_placed_mystery_gui_input)
	return c_node

## The face-down node standing in for the pending placement, or null when the row has
## none. GameScene uses it to hand the card over from the stage and to reveal the
## verdict on the node the player actually clicked.
func get_placed_card_node() -> CardUI:
	for child in card_row.get_children():
		if child is CardUI and child.name == PLACED_CARD_NAME:
			return child as CardUI
		elif child.has_node(NodePath(PLACED_CARD_NAME)):
			return child.get_node(NodePath(PLACED_CARD_NAME)) as CardUI
		elif child.name == PLACED_CARD_NAME:
			for gc in child.get_children():
				if gc is CardUI:
					return gc as CardUI
	return null

## Returns all placed revealed card UI nodes currently on the row.
func get_card_nodes() -> Array[CardUI]:
	var result: Array[CardUI] = []
	for child in card_row.get_children():
		if child.has_node("Card"):
			var c: CardUI = child.get_node("Card") as CardUI
			if c:
				result.append(c)
	return result

## Reveals the pending placement in place. Must be called on the card the player sees,
## not on the stage card it flew from: revealing the stage card left a face-down
## placeholder on top of it for the whole reveal beat.
func reveal_placed_card(revealed: Card, is_correct: bool) -> CardUI:
	var node: CardUI = get_placed_card_node()
	if node == null:
		return null
	# setup() sets is_revealed directly, and reveal() early-returns once it is set, so
	# pass false here and let reveal() drive the flip. Same order GameScene uses for
	# the stage card.
	node.setup(revealed, false)
	node.reveal(true)
	node.show_verdict(is_correct)
	return node

func _on_placed_mystery_gui_input(event: InputEvent) -> void:
	if placed_slot < 0:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_placed_press_pos = mb.global_position
				_is_pressing_placed = true
				_is_placed_drag_active = false
			else:
				if _is_placed_drag_active:
					_is_placed_drag_active = false
					_is_pressing_placed = false
				elif _is_pressing_placed:
					_is_pressing_placed = false
					# Click secco senza drag -> reveal!
					reveal_requested.emit()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_is_pressing_placed = false
			_is_placed_drag_active = false
			recall_requested.emit()
	elif event is InputEventMouseMotion and _is_pressing_placed and not _is_placed_drag_active:
		if not SettingsManager.drag_drop_enabled:
			return
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if mm.global_position.distance_to(_placed_press_pos) >= PLACED_DRAG_THRESHOLD:
			_is_placed_drag_active = true
			_is_pressing_placed = false
			var from_idx: int = placed_slot
			placed_card_drag_started.emit(mm.global_position, from_idx)

func _add_slot(index: int) -> void:
	var slot: TimelineSlot = slot_scene.instantiate() as TimelineSlot
	slot.full_size = card_size
	card_row.add_child(slot)
	_slots.append(slot)
	var bet_info: Variant = bets.get(index, null)
	var is_slot_allowed: bool = is_interactive and (index not in disabled_slots)
	slot.setup(index, is_slot_allowed, bet_info)
	slot.slot_clicked.connect(func(chosen_idx: int):
		slot_chosen.emit(chosen_idx)
	)

## The slot or pending card standing at `index`, or null.
func _find_slot_node(index: int) -> Control:
	for child in card_row.get_children():
		if child is TimelineSlot and child.slot_index == index:
			return child
		elif child is CardUI and child.name == PLACED_CARD_NAME and placed_slot == index:
			return child
		elif child.has_node(NodePath(PLACED_CARD_NAME)) and placed_slot == index:
			return child.get_node(NodePath(PLACED_CARD_NAME)) as Control
	return null

## Top-left corner (global) of the full-size card that stands at `index` once the row is
## rebuilt with the placed card: the spot GameScene flies the card to.
##
## For a slot this is computed from the settled layout, not read from the slot: a slot
## is usually a small square, and replacing it with a card widens the row (which also
## recentres it while it is narrower than the view). Reading the slot's position would
## land the card tens of pixels off and snap it at the end of the flight.
func get_slot_global_position(index: int) -> Vector2:
	var target_node: Control = _find_slot_node(index)
	if target_node == null:
		return Vector2.ZERO

	# A pending card that has been laid out is the truth, including any neighbour that is
	# currently open. In the frame of a rebuild nothing is laid out yet.
	if target_node is CardUI and Engine.get_process_frames() > _rebuild_frame:
		return target_node.global_position

	var settled_node: Control = target_node if target_node.get_parent() == card_row else target_node.get_parent() as Control
	var lefts: Dictionary = _settled_lefts(index)
	if not lefts.has(settled_node):
		return target_node.global_position
	var left: float = float(lefts[settled_node])
	var margin_top: float = float(center_padding.get_theme_constant("margin_top"))
	var margin_bottom: float = float(center_padding.get_theme_constant("margin_bottom"))
	var free_height: float = center_padding.size.y - margin_top - margin_bottom - card_size.y
	var top: float = center_padding.global_position.y + margin_top + maxf(0.0, free_height) * 0.5
	return Vector2(left, top)
