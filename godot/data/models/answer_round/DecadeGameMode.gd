class_name DecadeGameMode
extends AnswerRoundGameMode

## *Re della Decade* (docs/GAME_DESIGN_PROPOSALS.md §1.9): only the decade, in quick rounds.
## One point per right decade, doubled from the third right answer in a row.
##
## A year close to a decade change is a coin flip, and reissue years make it worse
## (docs/GAME_AUDIT.md §3.5): the last `boundary_years` years of a decade also count for the
## next one, and its first `boundary_years` for the previous one. With 2, 1978-1979 are right as
## the '70s or the '80s, and so are 1980-1981. 0 turns it off.

## Right answers in a row that start the double points.
const STREAK_FOR_DOUBLE: int = 3

## Years on each side of a decade change that count for both decades (0 = off).
@export var boundary_years: int = 2

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_RE_DELLA_DECADE")
	timeline_length = 15
	answer_seconds = 8.0
	boundary_years = 2

func answer_kind() -> Answer:
	return Answer.DECADE

func is_valid_answer(answer: int) -> bool:
	return answer >= 1000 and answer <= 2990 and answer % 10 == 0

## Every decade that counts as right for `year`: its own, plus the neighbour it is within
## `boundary_years` of. 1979 -> [1970, 1980]; 1985 -> [1980].
func accepted_decades(year: int) -> Array[int]:
	var decade: int = PowerState.decade_of(year)
	var accepted: Array[int] = [decade]
	if year - decade < boundary_years:
		accepted.append(decade - 10)
	if decade + 10 - year <= boundary_years:
		accepted.append(decade + 10)
	accepted.sort()
	return accepted

func is_right(answer: int, cards: Array[Card]) -> bool:
	return accepted_decades(cards[0].year).has(answer)

## `streak` counts the right answers before this one: the third in a row is worth double.
func points_for(answer: int, cards: Array[Card], streak: int) -> int:
	if not is_right(answer, cards):
		return 0
	return 2 if streak + 1 >= STREAK_FOR_DOUBLE else 1

## A bot knows the decade with a chance that grows with its skill; otherwise it says a
## neighbouring decade that is really wrong (one the boundary rule does not accept).
func bot_answer(cards: Array[Card], skill: float) -> int:
	var decade: int = PowerState.decade_of(cards[0].year)
	if randf() < lerpf(0.3, 0.9, clampf(skill, 0.0, 1.0)):
		return decade
	var accepted: Array[int] = accepted_decades(cards[0].year)
	var wrong: Array[int] = []
	for candidate: int in [decade - 10, decade + 10, decade - 20, decade + 20]:
		if not accepted.has(candidate):
			wrong.append(candidate)
	return wrong[randi() % mini(wrong.size(), 2)] if wrong.size() > 0 else decade + 20

func rule_fields() -> Array:
	var fields: Array = super.rule_fields()
	fields.append(["points", "boundary_years", "RM_DECADE_BOUNDARY", 0, 4])
	return fields

func to_dict() -> Dictionary:
	var rules: Dictionary = super.to_dict()
	rules["boundary_years"] = boundary_years
	return rules

func from_dict(rules: Dictionary) -> void:
	super.from_dict(rules)
	boundary_years = clampi(int(rules.get("boundary_years", boundary_years)), 0, 4)
