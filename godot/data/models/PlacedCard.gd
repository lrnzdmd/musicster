class_name PlacedCard
extends Resource

## A card placed on a player's timeline.

@export var card: Card = null
@export var placed_by: int = 0
@export var starting: bool = false # True if this was the anchor starting card
@export var rotation_deg: float = 0.0
@export var year: int = 0:
	get:
		return card.year if card else 0

## The tilt limit for `max_var`: the value itself when given (0 = no tilt), otherwise the
## project table feel (`JuiceProfile.table`). Callers that own a per-view setting
## (TimelineView) always pass it, so no scene writes global state into this model.
static func resolve_max_variation(max_var: float) -> float:
	return max_var if max_var >= 0.0 else JuiceProfile.get_default().table.max_variation()

static func calc_deterministic_rotation(p_card: Card, max_var: float = -1.0) -> float:
	var max_v: float = resolve_max_variation(max_var)
	if max_v <= 0.0:
		return 0.0
	var min_v: float = max_v * 0.5
	var seed_val: int = 0
	if p_card != null:
		seed_val = (p_card.year * 31) ^ p_card.title.hash() ^ p_card.artist.hash()
	else:
		seed_val = 1337
	var pseudo: float = sin(float(seed_val) * 12.9898)
	var sign_val: float = 1.0 if pseudo >= 0.0 else -1.0
	return sign_val * (min_v + absf(pseudo) * (max_v - min_v))

static func calc_slot_rotation(slot_idx: int, p_card: Card = null, max_var: float = -1.0) -> float:
	var max_v: float = resolve_max_variation(max_var)
	if max_v <= 0.0:
		return 0.0
	var min_v: float = max_v * 0.5
	var mag: float = 0.0
	if p_card != null:
		var seed_val: int = (p_card.year * 31) ^ p_card.title.hash() ^ p_card.artist.hash()
		mag = min_v + absf(sin(float(seed_val) * 12.9898)) * (max_v - min_v)
	else:
		mag = min_v + randf() * (max_v - min_v)
	var sign_val: float = 1.0 if (slot_idx % 2 == 0) else -1.0
	return sign_val * clampf(mag, min_v, max_v)

static func create(p_card: Card, p_player: int, is_starting: bool = false, p_rotation: float = 0.0, max_var: float = -1.0) -> PlacedCard:
	var pc: PlacedCard = PlacedCard.new()
	pc.card = p_card
	pc.placed_by = p_player
	pc.starting = is_starting
	var max_v: float = resolve_max_variation(max_var)
	if max_v <= 0.0:
		pc.rotation_deg = 0.0
	elif p_rotation != 0.0:
		pc.rotation_deg = p_rotation
	else:
		pc.rotation_deg = calc_deterministic_rotation(p_card, max_v)
	return pc
