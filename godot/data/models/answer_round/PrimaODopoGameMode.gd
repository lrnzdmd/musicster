class_name PrimaODopoGameMode
extends AnswerRoundGameMode

## *Prima o Dopo* (docs/GAME_DESIGN_PROPOSALS.md §1.3): two tracks play one after the other;
## everybody says which came out first. Two tracks of the same year are never dealt.
##
## Balance (docs/GAME_AUDIT.md §3.7): a pair 1 year apart was a coin flip and one 30 years
## apart was free, so pairs are dealt inside a band of years apart that narrows over the match,
## from `gap_first_min`-`gap_first_max` in the first round to `gap_last_min`-`gap_last_max` in
## the last (3-15 down to 1-5): difficulty ramps up instead of jumping around. When the deck has
## no partner inside the band, the pair closest to it is dealt. A right answer is worth 2, 3 from
## three in a row and 4 from six (x1.5 / x2), so a lucky streak no longer outweighs knowledge.

## [right answers in a row, points], highest first; a right answer below them is worth
## `RIGHT_POINTS`.
const STREAK_STEPS: Array[Vector2i] = [Vector2i(6, 4), Vector2i(3, 3)]
const RIGHT_POINTS: int = 2

## Seconds each track plays before the next one starts.
@export var track_seconds: float = 10.0
## Years apart of the first round's pair: at least / at most.
@export var gap_first_min: int = 3
@export var gap_first_max: int = 15
## Years apart of the last round's pair; the rounds in between move in a straight line.
@export var gap_last_min: int = 1
@export var gap_last_max: int = 5

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_PRIMA_O_DOPO")
	timeline_length = 10
	track_seconds = 10.0
	# The answer window opens with the second track and stays open this long after it.
	answer_seconds = 5.0
	gap_first_min = 3
	gap_first_max = 15
	gap_last_min = 1
	gap_last_max = 5

func answer_kind() -> Answer:
	return Answer.ORDER

func cards_per_round() -> int:
	return 2

func accepts_deal(cards: Array[Card]) -> bool:
	return cards.size() == 2 and cards[0].year != cards[1].year

## The years apart (x = least, y = most) a pair of round `round_number` (1-based) should be.
func gap_band(round_number: int) -> Vector2i:
	var t: float = clampf(float(round_number - 1) / float(maxi(timeline_length - 1, 1)), 0.0, 1.0)
	var low: int = maxi(1, roundi(lerpf(float(gap_first_min), float(gap_last_min), t)))
	var high: int = maxi(low, roundi(lerpf(float(gap_first_max), float(gap_last_max), t)))
	return Vector2i(low, high)

## How far a gap of `gap` years is from `band` (0 inside it).
static func gap_miss(gap: int, band: Vector2i) -> int:
	if gap < band.x:
		return band.x - gap
	return maxi(gap - band.y, 0)

## Puts at `start + 1` the partner of the card at `start` for round `round_number`: the first
## card after it whose gap is inside the band (the deck is shuffled, so that is a random one),
## else the one whose gap misses the band the least. Never a card of the same year.
func arrange_deal(cards: Array[Card], start: int, round_number: int) -> void:
	if start + 1 >= cards.size():
		return
	var band: Vector2i = gap_band(round_number)
	var year: int = cards[start].year
	var best: int = -1
	var best_miss: int = 1 << 30
	for at: int in range(start + 1, cards.size()):
		var gap: int = absi(cards[at].year - year)
		if gap == 0:
			continue
		var miss: int = PrimaODopoGameMode.gap_miss(gap, band)
		if miss < best_miss:
			best = at
			best_miss = miss
			if miss == 0:
				break
	if best > start + 1:
		var held: Card = cards[start + 1]
		cards[start + 1] = cards[best]
		cards[best] = held

func is_valid_answer(answer: int) -> bool:
	return answer == 0 or answer == 1

## The older of the two: 0 when A came out first.
func older_index(cards: Array[Card]) -> int:
	return 0 if cards[0].year < cards[1].year else 1

func is_right(answer: int, cards: Array[Card]) -> bool:
	return answer == older_index(cards)

func points_for(answer: int, cards: Array[Card], streak: int) -> int:
	if not is_right(answer, cards):
		return 0
	for step: Vector2i in STREAK_STEPS:
		if streak + 1 >= step.x:
			return step.y
	return RIGHT_POINTS

## A bot is right more often the further apart the years and the better it is.
func bot_answer(cards: Array[Card], skill: float) -> int:
	var gap: float = absf(float(cards[0].year - cards[1].year))
	var chance: float = clampf(lerpf(0.5, 0.95, clampf(skill, 0.0, 1.0)) + gap / 100.0, 0.0, 0.98)
	return older_index(cards) if randf() < chance else 1 - older_index(cards)

func rule_fields() -> Array:
	return [
		["turn", "track_seconds", "RM_TRACK_SECONDS", 5, 30],
		["turn", "answer_seconds", "RM_CHOOSE_SECONDS", 3, 30],
		["turn", "verdict_cooldown_seconds", "RM_VERDICT_COOLDOWN", 0, 10],
		["points", "gap_first_min", "RM_GAP_FIRST_MIN", 1, 20],
		["points", "gap_first_max", "RM_GAP_FIRST_MAX", 1, 40],
		["points", "gap_last_min", "RM_GAP_LAST_MIN", 1, 20],
		["points", "gap_last_max", "RM_GAP_LAST_MAX", 1, 40],
	]

func summary_text(rules: Dictionary) -> String:
	return tr("SP_RULES_SUMMARY_PAIRS") % [int(rules.get("timeline_length", 0)), int(rules.get("track_seconds", 0))]

func to_dict() -> Dictionary:
	var rules: Dictionary = super.to_dict()
	rules.merge({
		"track_seconds": track_seconds,
		"gap_first_min": gap_first_min,
		"gap_first_max": gap_first_max,
		"gap_last_min": gap_last_min,
		"gap_last_max": gap_last_max,
	})
	return rules

## A band's most is never below its least.
func from_dict(rules: Dictionary) -> void:
	super.from_dict(rules)
	track_seconds = clampf(float(rules.get("track_seconds", track_seconds)), 3.0, 60.0)
	gap_first_min = clampi(int(rules.get("gap_first_min", gap_first_min)), 1, 20)
	gap_first_max = clampi(int(rules.get("gap_first_max", gap_first_max)), gap_first_min, 40)
	gap_last_min = clampi(int(rules.get("gap_last_min", gap_last_min)), 1, 20)
	gap_last_max = clampi(int(rules.get("gap_last_max", gap_last_max)), gap_last_min, 40)
