@tool
class_name PowerBar
extends VBoxContainer

## The row/rack of power cards of a mode with powers (Musicabanda, MusicQuiz): a caption and
## `PowerCard` items. When more than 6 powers are present (e.g. 11 disturbances in Musicabanda),
## it automatically arranges them in a sleek 2-row rack with zero pagination arrows so every
## single power is instantly accessible in real-time.
##
## The screen gives it the powers with `show_powers()` (it rebuilds only when the list
## changes) and refreshes their state with `refresh()`; a click, a hover and a hover end come
## back as signals with the power id.
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview).

signal activated(power_id: String)
signal hovered(power_id: String, cost: int)
signal unhovered(power_id: String)

const POWER_CARD_SCENE: PackedScene = preload("res://scenes/ui/PowerCard.tscn")

## Width the cards share, page arrows included.
@export var row_width: float = 1240.0
## Most cards on screen at once; more powers than this get page arrows or a 2-row rack.
@export_range(1, 16) var page_size: int = 6
@export var card_min_width: float = 150.0
@export var card_max_width: float = 210.0

@export_group("Editor Preview")
## Fills the bar with sample powers so its layout can be checked without a match.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export_range(1, 16) var preview_count: int = 6
@export_range(0, 20) var preview_tokens: int = 4
@export_tool_button("Next page", "Play") var _preview_page_button: Callable = _preview_next_page

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)

## power id -> PowerCard, every power of the bar.
var cards: Dictionary = {}
var _ids: Array[String] = []
var _page: int = 0

@onready var caption: Label = %Caption
@onready var _cards_box: HBoxContainer = %Cards
@onready var _cards_bottom: HBoxContainer = %CardsBottom
@onready var _cards_rack: VBoxContainer = %CardsRack
@onready var _prev_button: Button = %PrevButton
@onready var _next_button: Button = %NextButton


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	_prev_button.pressed.connect(func() -> void: _turn_page(-1))
	_next_button.pressed.connect(func() -> void: _turn_page(1))
	_show_page()
	_preview.sync(preview_enabled)


## Builds one card per entry — {"id", "title", "description", "cost", "cooldown"} — unless the
## bar already shows exactly these powers; then it only updates the prices.
func show_powers(entries: Array[Dictionary]) -> void:
	var ids: Array[String] = []
	for entry: Dictionary in entries:
		ids.append(str(entry["id"]))
	if ids == _ids:
		for entry: Dictionary in entries:
			var shown: PowerCard = cards.get(str(entry["id"])) as PowerCard
			if shown != null:
				shown.set_cost(int(entry["cost"]))
		return
	_ids = ids
	for card: PowerCard in cards.values():
		card.queue_free()
	cards.clear()
	_page = 0

	var total: int = entries.size()
	var two_rows: bool = total > 6
	if _cards_bottom != null:
		_cards_bottom.visible = two_rows
	_prev_button.visible = false
	_next_button.visible = false

	if two_rows:
		var half: int = ceili(total / 2.0)
		var gaps_top: float = float(_cards_box.get_theme_constant(&"separation")) * maxi(half - 1, 0)
		var width_top: float = clampf((row_width - gaps_top) / half, 170.0, 205.0)

		for index: int in total:
			var entry: Dictionary = entries[index]
			var card: PowerCard = POWER_CARD_SCENE.instantiate() as PowerCard
			card.custom_minimum_size.x = floorf(width_top)
			card.custom_minimum_size.y = 74.0
			if index < half:
				_cards_box.add_child(card)
			else:
				_cards_bottom.add_child(card)
			card.set_compact(true)
			card.setup(str(entry["id"]), str(entry["title"]), str(entry["description"]), int(entry["cost"]))
			card.set_meta(&"cooldown", float(entry.get("cooldown", 0.0)))
			card.activated.connect(func(id: String) -> void: activated.emit(id))
			card.hovered.connect(func(id: String, cost: int) -> void: hovered.emit(id, cost))
			card.unhovered.connect(func(id: String) -> void: unhovered.emit(id))
			cards[card.effect_name] = card
	else:
		var gaps: float = float(_cards_box.get_theme_constant(&"separation")) * maxi(total - 1, 0)
		var width: float = clampf((row_width - gaps) / maxi(total, 1), card_min_width, card_max_width)
		for entry: Dictionary in entries:
			var card: PowerCard = POWER_CARD_SCENE.instantiate() as PowerCard
			card.custom_minimum_size.x = floorf(width)
			card.custom_minimum_size.y = 150.0
			_cards_box.add_child(card)
			card.set_compact(false)
			card.setup(str(entry["id"]), str(entry["title"]), str(entry["description"]), int(entry["cost"]))
			card.set_meta(&"cooldown", float(entry.get("cooldown", 0.0)))
			card.activated.connect(func(id: String) -> void: activated.emit(id))
			card.hovered.connect(func(id: String, cost: int) -> void: hovered.emit(id, cost))
			card.unhovered.connect(func(id: String) -> void: unhovered.emit(id))
			cards[card.effect_name] = card
	_show_page()


func set_caption(text: String) -> void:
	caption.text = text
	caption.visible = not text.is_empty()


## The state of every card: `tokens` the local player owns, `cooldown_left` power id ->
## seconds still recharging, `can_use` false while the phase forbids powers, `locked` the
## powers already used up (once per turn or per match).
func refresh(tokens: int, cooldown_left: Dictionary, can_use: bool, locked: Array[String] = []) -> void:
	for id: String in cards:
		var card: PowerCard = cards[id]
		var usable: bool = can_use and not locked.has(id)
		card.set_state(tokens, float(cooldown_left.get(id, 0.0)), float(card.get_meta(&"cooldown", 0.0)), usable)
		if usable and not Engine.is_editor_hint():
			var cost: int = int(card.get_meta(&"cost", 0))
			if tokens >= cost and cost > 0:
				Tutorials.show_tip(&"tip_powers", "TUTORIAL_TIP_POWERS_TITLE", "TUTORIAL_TIP_POWERS_BODY", &"david_bowie", AvatarCatalog.Pose.TURN)


func punch(id: String) -> void:
	var card: PowerCard = cards.get(id) as PowerCard
	if card != null:
		card.punch()


func _turn_page(step: int) -> void:
	var pages: int = _page_count()
	_page = posmod(_page + step, pages)
	if not Engine.is_editor_hint():
		SoundManager.play_chip_clack()
	_show_page()


func _page_count() -> int:
	return 1 if _ids.size() <= 12 else maxi(1, ceili(float(_ids.size()) / float(page_size)))


func _show_page() -> void:
	var total: int = _ids.size()
	if total <= 12:
		_prev_button.visible = false
		_next_button.visible = false
		for id: String in _ids:
			var card: PowerCard = cards.get(id) as PowerCard
			if card != null:
				card.visible = true
		return
	var paged: bool = total > page_size
	_prev_button.visible = paged
	_next_button.visible = paged
	for index: int in total:
		(cards[_ids[index]] as PowerCard).visible = index / page_size == _page


func _arrow_width() -> float:
	var separation: float = float((_cards_box.get_parent() as Control).get_theme_constant(&"separation"))
	return (_prev_button.custom_minimum_size.x + separation) * 2.0


# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_count, preview_tokens, page_size, row_width]


func _apply_preview() -> void:
	var entries: Array[Dictionary] = []
	var ids: Array[String] = PowerCatalog.all_ids()
	for index: int in mini(preview_count, ids.size()):
		var spec: PowerSpec = PowerCatalog.get_spec(ids[index])
		entries.append({"id": spec.id, "title": spec.id.capitalize(), "description": "", "cost": spec.cost, "cooldown": spec.cooldown})
	_ids.clear()
	show_powers(entries)
	set_caption("PREVIEW")
	refresh(preview_tokens, {}, true)


func _preview_next_page() -> void:
	if not _preview.allows_action():
		return
	_turn_page(1)
