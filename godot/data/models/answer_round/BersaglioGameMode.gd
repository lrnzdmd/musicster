class_name BersaglioGameMode
extends AnswerRoundGameMode

## *Bersaglio* (docs/GAME_DESIGN_PROPOSALS.md §1.1): everybody guesses the exact year of the
## track on a slider. The closer, the more points, on a continuous scale
## (docs/GAME_AUDIT.md §3.4): `max(0, 5 - ceil(distance / band_scale))`, so at the default
## scale exact is 5, one year off 4, two 3, three 2, four 1. `band_scale` stretches every step
## for decks crowded in one decade (2 = a point less every two years).
## Ties are broken by the total distance of all guesses (lower wins).
## Cards whose year is probably a reissue's (the deck builder's "!", `Card.has_doubtful_year`)
## are left out of the deal: the exact year is what this mode scores.

## Points of an exact year; every `band_scale` years of distance cost one.
const EXACT_POINTS: int = 5

## Years of distance per point lost: 2 = twice as generous, 0.5 = twice as strict.
@export var band_scale: float = 1.0

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_BERSAGLIO")
	timeline_length = 10
	answer_seconds = 20.0
	band_scale = 1.0

func answer_kind() -> Answer:
	return Answer.YEAR

func accepts_card(card: Card) -> bool:
	return not card.has_doubtful_year()

func is_valid_answer(answer: int) -> bool:
	return answer >= 1000 and answer <= 2999

func is_right(answer: int, cards: Array[Card]) -> bool:
	return answer == cards[0].year

func points_for(answer: int, cards: Array[Card], _streak: int) -> int:
	var distance: int = absi(answer - cards[0].year)
	return maxi(0, EXACT_POINTS - ceili(float(distance) / band_scale))

func distance_for(answer: int, cards: Array[Card]) -> int:
	return absi(answer - cards[0].year)

## A bot misses by a random amount that shrinks with its skill.
func bot_answer(cards: Array[Card], skill: float) -> int:
	var spread: int = roundi(lerpf(12.0, 1.0, clampf(skill, 0.0, 1.0)))
	return cards[0].year + randi_range(-spread, spread)

func rule_fields() -> Array:
	var fields: Array = super.rule_fields()
	fields.append(["points", "band_scale", "RM_BAND_SCALE", 50, 200])
	return fields

func to_dict() -> Dictionary:
	var rules: Dictionary = super.to_dict()
	rules["band_scale"] = band_scale
	return rules

func from_dict(rules: Dictionary) -> void:
	super.from_dict(rules)
	band_scale = clampf(float(rules.get("band_scale", band_scale)), 0.5, 2.0)
