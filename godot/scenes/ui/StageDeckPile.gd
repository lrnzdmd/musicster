@tool
class_name StageDeckPile
extends Control

## The messy face-down deck under `MysteryCard` in Classic (`GameScene`): a few `CardUI` backs,
## each shifted and tilted a little, so the stage looks like a real deck on the table. It stays
## when the top card is dragged or placed, and thins out when fewer cards are left in the deck.
##
## Where each card lies, how much it tilts, the per-turn nudge and the shading are
## `JuiceProfile.table` ("Deck pile", `data/juice/default.tres`).
##
## In a match it follows the scene on its own (it walks up to the `GameScene`); anything else
## drives it with `show_pile()`. Previewable in the editor ("Editor Preview" group, see
## EditorPreview): select the `DeckPile` node in `GameScene.tscn` and turn the preview on.

const CARD_SCENE: PackedScene = preload("res://scenes/ui/Card.tscn")
## Size used before the containers have laid the pile out.
const FALLBACK_AREA: Vector2 = Vector2(224.0, 228.0)

@export_group("Juice override (this node only)")
## Local juice for this pile only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Shows the pile in the editor so its look can be tuned without a match.
## The game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		if not value and Engine.is_editor_hint():
			_clear_cards()
		_preview.sync(value)
## Cards still in the deck: below the pile size the pile thins out.
@export_range(0, 40) var preview_remaining: int = 40
## The turn number: changes the mirror and the per-turn nudge.
@export_range(0, 100) var preview_turn: int = 1
## On = the top card is away (dragged or on the timeline): the card under it is lit.
@export var preview_top_away: bool = false
@export_tool_button("Next turn", "Play") var _preview_turn_button: Callable = _preview_next_turn
@export_tool_button("Take the top card", "Remove") var _preview_take_button: Callable = _preview_take_top

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)

var _cards: Array[CardUI] = []
var _scene: GameScene = null
var _remaining: int = -1
var _turn_seed: int = -1
var _top_away: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if EditorPreview.is_inert(preview_enabled):
		return
	if not Engine.is_editor_hint():
		var node: Node = get_parent()
		while node != null and not (node is GameScene):
			node = node.get_parent()
		_scene = node as GameScene
	set_process(_scene != null)
	_build()
	resized.connect(_layout_cards)
	_preview.sync(preview_enabled)


func _build() -> void:
	if not _cards.is_empty():
		return
	for i: int in _fx().deck_layers():
		var card: CardUI = CARD_SCENE.instantiate() as CardUI
		card.preview_front = false
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.hover_scale_enabled = false
		add_child(card)
		var card_size: Vector2 = LayoutProfile.get_default().table_card_size()
		card.custom_minimum_size = card_size
		card.size = card_size
		card.pivot_offset = card_size * 0.5
		card.set_flip_hint_visible(false)
		_cards.append(card)
	_layout_cards()
	_layout_cards.call_deferred()


func _clear_cards() -> void:
	for card: CardUI in _cards:
		card.queue_free()
	_cards.clear()


func _process(_delta: float) -> void:
	var layers: int = _fx().deck_layers()
	var remaining: int = _scene.deck_remaining if _scene.has_turn_started else layers
	var top_away: bool = (
		not _scene.mystery_card.visible
		or _scene.stage_drag.dragging
		or _scene.stage_flight.is_flying
	)
	show_pile(remaining, _scene.turn_number, top_away)


## Lays the pile out for `remaining` cards left in the deck, turn `turn_seed`, and the top card
## away or not. Repeated values do nothing, so it can be called every frame.
func show_pile(remaining: int, turn_seed: int, top_away: bool) -> void:
	if remaining == _remaining and turn_seed == _turn_seed and top_away == _top_away:
		return
	_remaining = remaining
	_turn_seed = turn_seed
	_top_away = top_away
	_layout_cards()


func _fx() -> TableJuice:
	return JuiceProfile.resolve(juice).table


func _layout_cards() -> void:
	if _cards.is_empty():
		return
	var fx: TableJuice = _fx()
	var layers: int = mini(_cards.size(), fx.deck_layers())
	var area_size: Vector2 = size if size.x > 0.0 and size.y > 0.0 else FALLBACK_AREA
	var card_size: Vector2 = LayoutProfile.get_default().table_card_size()
	var center_pos: Vector2 = (area_size - card_size) * 0.5
	var visible_count: int = clampi(_remaining if _remaining >= 0 else layers, 0, layers)
	var first_visible_idx: int = layers - visible_count
	var mirrored: bool = fx.deck_mirror_each_turn and _turn_seed > 0 and _turn_seed % 2 == 1
	var sign_flip: float = -1.0 if mirrored else 1.0
	var mess: float = fx.deck_messiness

	for i: int in _cards.size():
		var card: CardUI = _cards[i]
		var is_shown: bool = i >= first_visible_idx and i < layers
		card.visible = is_shown
		if not is_shown:
			continue

		# Deterministic per turn and per card: the same turn always deals the same pile.
		var seed_phase: float = float((_turn_seed + 1) * (i + 3)) * 1.37
		var jitter: Vector2 = Vector2(sin(seed_phase), cos(seed_phase * 0.9)) * fx.deck_jitter * mess
		var jitter_rot: float = sin(seed_phase * 1.7) * fx.deck_jitter_rotation * mess

		var base_off: Vector2 = fx.deck_offsets[i] * mess
		var angle: float = fx.deck_angles[i] * mess * sign_flip + jitter_rot
		card.size = card_size
		card.pivot_offset = card_size * 0.5
		card.position = center_pos + Vector2(base_off.x * sign_flip, base_off.y) + jitter
		card.natural_rotation = angle
		card.rotation_degrees = angle

		var is_exposed_top: bool = _top_away and i == layers - 1
		var shade: float = 1.0 if is_exposed_top else minf(fx.deck_shade_bottom + fx.deck_shade_step * float(i), 1.0)
		card.modulate = Color(shade, shade, shade, 1.0)


# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_remaining, preview_turn, preview_top_away]


func _apply_preview() -> void:
	# A juice edit can change how many cards make the pile.
	if _cards.size() != _fx().deck_layers():
		_clear_cards()
	_build()
	# Forget the last state so a juice edit in the inspector shows on the next refresh.
	_remaining = -1
	show_pile(preview_remaining, preview_turn, preview_top_away)


func _preview_next_turn() -> void:
	if not _preview.allows_action():
		return
	preview_turn += 1
	_preview.refresh()


func _preview_take_top() -> void:
	if not _preview.allows_action():
		return
	preview_top_away = not preview_top_away
	_preview.refresh()
