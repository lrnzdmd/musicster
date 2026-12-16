class_name HandSortGameMode
extends BaseGameMode

## *Ordina la Mano* (docs/GAME_DESIGN_PROPOSALS.md §1.6): everybody plays at once. Each player
## is dealt the same hand of `hand_size` face-down cards, can listen to each of them, and has
## `sort_seconds` to put them in chronological order. The host reveals all hands together, with
## how every player ordered them: one point per card of the longest run already in order,
## `perfect_bonus` more for a perfect hand. `timeline_length` is the number of hands of a match.

@export var hand_size: int = 5
@export var sort_seconds: float = 90.0
@export var perfect_bonus: int = 2

func _init() -> void:
	reset_to_defaults()

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_ORDINA_LA_MANO")
	min_players = 1
	starting_anchor_cards = 0
	starting_tokens = 0
	timeline_length = 3
	hand_size = 5
	sort_seconds = 90.0
	perfect_bonus = 2
	# Long enough to read how everybody else ordered the hand.
	verdict_cooldown_seconds = 15.0

func scene_path() -> String:
	return "res://scenes/app/HandSortScene.tscn"

## Points for `order` (hand indices, oldest first as the player put them) of `hand`: the length
## of the longest run of cards already in chronological order, gaps allowed (the longest
## non-decreasing subsequence of the years; equal years count as in order). Scoring absolute
## places made one card out of place cost the whole hand (docs/GAME_AUDIT.md §3.8): `B C D E A`
## scores 4, not 0. `right` marks, place by place, the cards of that run (one of them when
## several runs are as long).
func points_for(order: Array, hand: Array[Card]) -> Dictionary:
	var years: Array[int] = []
	for place: int in order.size():
		years.append(hand[int(order[place])].year)
	var in_run: Array[bool] = HandSortGameMode.longest_ordered_run(years)
	var count: int = in_run.count(true)
	var perfect: bool = count == hand.size() and order.size() == hand.size()
	return {"points": count + (perfect_bonus if perfect else 0), "right": in_run, "perfect": perfect}

## For each place of `years`, whether it belongs to one longest non-decreasing subsequence:
## the earliest such run, so the reveal marks the same cards every time.
static func longest_ordered_run(years: Array[int]) -> Array[bool]:
	var size: int = years.size()
	var length: Array[int] = []
	var previous: Array[int] = []
	for at: int in size:
		length.append(1)
		previous.append(-1)
		for before: int in at:
			if years[before] <= years[at] and length[before] + 1 > length[at]:
				length[at] = length[before] + 1
				previous[at] = before
	var in_run: Array[bool] = []
	in_run.resize(size)
	in_run.fill(false)
	if size == 0:
		return in_run
	var tail: int = 0
	for at: int in size:
		if length[at] > length[tail]:
			tail = at
	while tail >= 0:
		in_run[tail] = true
		tail = previous[tail]
	return in_run

## True when `order` is a full permutation of the hand.
func is_valid_order(order: Array) -> bool:
	if order.size() != hand_size:
		return false
	var seen: Dictionary = {}
	for index: Variant in order:
		var at: int = int(index)
		if at < 0 or at >= hand_size or seen.has(at):
			return false
		seen[at] = true
	return true

## A bot sorts the hand, then swaps a few neighbours: the less skilled, the more swaps.
func bot_order(hand: Array[Card], skill: float) -> Array:
	var order: Array = range(hand.size())
	order.sort_custom(func(a: int, b: int) -> bool: return hand[a].year < hand[b].year)
	var swaps: int = roundi(lerpf(3.0, 0.0, clampf(skill, 0.0, 1.0)))
	for swap: int in swaps:
		var at: int = randi_range(0, order.size() - 2)
		var held: int = order[at]
		order[at] = order[at + 1]
		order[at + 1] = held
	return order

func uses_classic_rules() -> bool:
	return false

func target_rule() -> Array:
	return ["RM_HANDS", "", 1, 10]

func shows_fuzzy_rule() -> bool:
	return false

func rule_fields() -> Array:
	return [
		["turn", "hand_size", "RM_HAND_SIZE", 3, 7],
		["turn", "sort_seconds", "RM_SORT_SECONDS", 30, 180],
		["points", "perfect_bonus", "RM_PERFECT_BONUS", 0, 5],
	]

func summary_text(rules: Dictionary) -> String:
	return tr("SP_RULES_SUMMARY_HANDS") % [int(rules.get("timeline_length", 0)), int(rules.get("hand_size", 0)), int(rules.get("sort_seconds", 0))]

func podium_score_text(entry: Dictionary, _target: int) -> String:
	return tr("GOP_POINTS") % str(entry.get("score", 0))

func to_dict() -> Dictionary:
	var rules: Dictionary = super.to_dict()
	rules.merge({"hand_size": hand_size, "sort_seconds": sort_seconds, "perfect_bonus": perfect_bonus})
	return rules

func from_dict(rules: Dictionary) -> void:
	super.from_dict(rules)
	timeline_length = clampi(timeline_length, 1, 10)
	starting_anchor_cards = 0
	hand_size = clampi(int(rules.get("hand_size", hand_size)), 3, 7)
	sort_seconds = clampf(float(rules.get("sort_seconds", sort_seconds)), 15.0, 300.0)
	perfect_bonus = clampi(int(rules.get("perfect_bonus", perfect_bonus)), 0, 10)
