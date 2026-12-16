class_name AnswerRoundGameMode
extends BaseGameMode

## The modes where everybody answers the same track at the same time, answers stay hidden
## until the reveal, and the reveal shows them all (docs/GAME_DESIGN_PROPOSALS.md §1.1, §1.3,
## §1.9). One scene plays them all (`AnswerRoundScene`); a mode only says what a round deals,
## what an answer looks like and what it is worth.
##
## `timeline_length` is the number of rounds of a match.

enum Answer {
	## A year on a slider (*Bersaglio*).
	YEAR,
	## A decade button (*Re della Decade*).
	DECADE,
	## Which of two tracks came out first: 0 = A, 1 = B (*Prima o Dopo*).
	ORDER,
}

## Seconds to listen and answer.
@export var answer_seconds: float = 20.0

func _init() -> void:
	reset_to_defaults()

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	min_players = 1
	starting_anchor_cards = 0
	starting_tokens = 0
	timeline_length = 10
	answer_seconds = 20.0
	verdict_cooldown_seconds = 4.0

func scene_path() -> String:
	return "res://scenes/app/AnswerRoundScene.tscn"

## What the answer widget of this mode is.
func answer_kind() -> Answer:
	return Answer.YEAR

## Tracks dealt per round.
func cards_per_round() -> int:
	return 1

## True when `card` may be dealt at all in this mode (Bersaglio leaves out the doubtful years).
func accepts_card(_card: Card) -> bool:
	return true

## The cards of `cards` this mode may deal, or all of them when fewer than `min_count` are
## left: a deck made only of reissues still plays rather than refusing to start.
func playable_cards(cards: Array[Card], min_count: int) -> Array[Card]:
	var kept: Array[Card] = []
	for card: Card in cards:
		if accepts_card(card):
			kept.append(card)
	return kept if kept.size() >= min_count else cards

## Reorders `cards` from `start` on so the next `cards_per_round()` cards are the best deal for
## round `round_number` (1-based); the default deals them as shuffled. Prima o Dopo moves in
## the partner whose gap fits the round's band.
func arrange_deal(_cards: Array[Card], _start: int, _round_number: int) -> void:
	pass

## True when `cards` can be dealt together (Prima o Dopo refuses two of the same year).
func accepts_deal(_cards: Array[Card]) -> bool:
	return true

## True when `answer` is a well-formed answer of this mode (the host checks every RPC).
func is_valid_answer(answer: int) -> bool:
	return answer >= 0

## True when `answer` is right for `cards` (it drives the streaks).
func is_right(_answer: int, _cards: Array[Card]) -> bool:
	return false

## Points for `answer`, given the player's streak of right answers before this one.
func points_for(_answer: int, _cards: Array[Card], _streak: int) -> int:
	return 0

## How far `answer` was, for the tie-break (0 = no tie-break in this mode).
func distance_for(_answer: int, _cards: Array[Card]) -> int:
	return 0

## What a bot answers, from the truth and how good it is (`skill` 0..1).
func bot_answer(_cards: Array[Card], _skill: float) -> int:
	return 0

func uses_classic_rules() -> bool:
	return false

func target_rule() -> Array:
	return ["RM_ROUNDS", "", 3, 30]

func shows_fuzzy_rule() -> bool:
	return false

func rule_fields() -> Array:
	return [
		["turn", "answer_seconds", "RM_ANSWER_SECONDS", 5, 60],
		["turn", "verdict_cooldown_seconds", "RM_VERDICT_COOLDOWN", 0, 10],
	]

func summary_text(rules: Dictionary) -> String:
	return tr("SP_RULES_SUMMARY_ROUNDS") % [int(rules.get("timeline_length", 0)), int(rules.get("answer_seconds", 0))]

func podium_score_text(entry: Dictionary, _target: int) -> String:
	return tr("GOP_POINTS") % str(entry.get("score", 0))

func to_dict() -> Dictionary:
	var rules: Dictionary = super.to_dict()
	rules["answer_seconds"] = answer_seconds
	return rules

func from_dict(rules: Dictionary) -> void:
	super.from_dict(rules)
	timeline_length = clampi(timeline_length, 1, 50)
	starting_anchor_cards = 0
	answer_seconds = clampf(float(rules.get("answer_seconds", answer_seconds)), 3.0, 120.0)
