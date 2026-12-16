class_name IntroFlashGameMode
extends BaseGameMode

## *Intro Flash* (docs/GAME_DESIGN_PROPOSALS.md §1.2): a track plays once, straight through, for
## `track_seconds` (30 s). Anybody can book an answer at any moment; the track pauses while the
## booker types the title or the artist (fuzzy-matched) and goes on from the same spot. A right
## answer is worth 4 points in the first sixth of the track, then 3, 2, 1 (`TIER_SHARES`), by the
## second the answer was *booked*, not typed. A wrong answer locks the booker out of that track;
## in the first `PENALTY_TIERS` tiers it also costs `wrong_penalty` points, the buzzer rule that
## makes a booking mean "I know it" (GAME_AUDIT §3.9). Scores may go below zero, as in Musicabanda:
## a floor at 0 would make the first bookings of a match free.
## The match ends when someone reaches `timeline_length` points or after `tracks_per_match`.

## Where each point tier ends, as a share of the track, and what a right answer is worth in it.
const TIER_SHARES: Array[float] = [1.0 / 6.0, 1.0 / 3.0, 2.0 / 3.0, 1.0]
const TIER_POINTS: Array[int] = [4, 3, 2, 1]
## A wrong answer costs `wrong_penalty` only in the tiers before this one (the first two).
const PENALTY_TIERS: int = 2

@export var tracks_per_match: int = 10
## Seconds the track plays, booking pauses excluded.
@export var track_seconds: float = 30.0
## Seconds the booker has to type.
@export var answer_seconds: float = 10.0
## Points a wrong answer costs in the first tiers; 0 turns the penalty off.
@export var wrong_penalty: int = 1

func _init() -> void:
	reset_to_defaults()

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_INTRO_FLASH")
	min_players = 1
	starting_anchor_cards = 0
	starting_tokens = 0
	timeline_length = 12
	tracks_per_match = 10
	track_seconds = 30.0
	answer_seconds = 10.0
	wrong_penalty = 1
	verdict_cooldown_seconds = 4.0

func scene_path() -> String:
	return "res://scenes/app/IntroFlashScene.tscn"

## True when `text` names the track: its title or its artist.
func is_right(text: String, card: Card) -> bool:
	return FuzzyMatcher.is_match(text, card.title, fuzzy_tolerance) or FuzzyMatcher.is_match(text, card.artist, fuzzy_tolerance)

## The second of the track each point tier ends at.
func tier_ends() -> Array[float]:
	var ends: Array[float] = []
	for share: float in TIER_SHARES:
		ends.append(share * track_seconds)
	return ends

## The tier of a booking made `seconds` into the track (the last one from there on).
func tier_at(seconds: float) -> int:
	var ends: Array[float] = tier_ends()
	for tier: int in ends.size():
		if seconds <= ends[tier]:
			return tier
	return ends.size() - 1

## What a right answer booked `seconds` into the track is worth.
func points_at(seconds: float) -> int:
	return TIER_POINTS[tier_at(seconds)]

## Points a wrong answer booked `seconds` into the track costs.
func penalty_at(seconds: float) -> int:
	return wrong_penalty if tier_at(seconds) < PENALTY_TIERS else 0

## The chance that a bot knows the track and books at all, from how much it knows (0..1).
func bot_booking_chance(knowledge: float) -> float:
	return clampf(knowledge + 0.1, 0.0, 0.95)

## Seconds into the remaining `left` of the track that a bot books at: the more it knows, the sooner.
func bot_booking_delay(knowledge: float, left: float) -> float:
	return 0.3 + left * lerpf(0.9, 0.3, clampf(knowledge, 0.0, 1.0)) * randf_range(0.5, 1.0)

func uses_classic_rules() -> bool:
	return false

func target_rule() -> Array:
	return ["RM_POINTS_TO_WIN", "", 4, 40]

func shows_fuzzy_rule() -> bool:
	return true

func rule_fields() -> Array:
	return [
		["turn", "tracks_per_match", "RM_TRACKS", 3, 30],
		["turn", "track_seconds", "RM_TRACK_SECONDS", 15, 60],
		["turn", "answer_seconds", "RM_ANSWER_SECONDS", 5, 30],
		["points", "wrong_penalty", "RM_WRONG_PENALTY", 0, 5],
	]

func summary_text(rules: Dictionary) -> String:
	return tr("SP_RULES_SUMMARY_FLASH") % [int(rules.get("timeline_length", 0)), int(rules.get("tracks_per_match", 0))]

func podium_score_text(entry: Dictionary, target: int) -> String:
	return tr("GOP_SCORE_POINTS") % [str(entry.get("score", 0)), target]

func to_dict() -> Dictionary:
	var rules: Dictionary = super.to_dict()
	rules.merge({"tracks_per_match": tracks_per_match, "track_seconds": track_seconds, "answer_seconds": answer_seconds, "wrong_penalty": wrong_penalty})
	return rules

func from_dict(rules: Dictionary) -> void:
	super.from_dict(rules)
	timeline_length = clampi(timeline_length, 1, 100)
	starting_anchor_cards = 0
	tracks_per_match = clampi(int(rules.get("tracks_per_match", tracks_per_match)), 1, 50)
	track_seconds = clampf(float(rules.get("track_seconds", track_seconds)), 10.0, 120.0)
	answer_seconds = clampf(float(rules.get("answer_seconds", answer_seconds)), 3.0, 60.0)
	wrong_penalty = clampi(int(rules.get("wrong_penalty", wrong_penalty)), 0, 5)
	fuzzy_tolerance = clampf(fuzzy_tolerance, 0.5, 1.0)
