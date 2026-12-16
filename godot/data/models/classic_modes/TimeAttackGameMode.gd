class_name TimeAttackGameMode
extends ClassicGameMode

## *Contro il Tempo* (docs/GAME_DESIGN_PROPOSALS.md §1.10): single player, as many right
## placements as possible in `session_seconds`; a mistake costs `mistake_penalty_seconds`. The
## next card comes as soon as the verdict has played. The best score of each deck is kept
## (`SettingsManager.time_attack_records`) and shown on the podium.

@export var session_seconds: float = 180.0
@export var mistake_penalty_seconds: float = 10.0

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_CONTRO_IL_TEMPO")
	min_players = 1
	max_players = 1
	session_seconds = 180.0
	mistake_penalty_seconds = 10.0
	# No card target: the clock ends the match.
	timeline_length = 999

func make_variant() -> ClassicVariant:
	return TimeAttackVariant.new()

func target_rule() -> Array:
	return []

func rule_fields() -> Array:
	return super.rule_fields() + [
		["turn", "session_seconds", "RM_SESSION_SECONDS", 60, 600],
		["turn", "mistake_penalty_seconds", "RM_MISTAKE_PENALTY", 0, 30],
	]

func summary_text(rules: Dictionary) -> String:
	return tr("SP_RULES_SUMMARY_TIME") % [int(rules.get("session_seconds", 0)), int(rules.get("mistake_penalty_seconds", 0))]

func podium_score_text(entry: Dictionary, _target: int) -> String:
	return tr("GOP_TIME_ATTACK") % [int(entry.get("score", 0)), int(entry.get("record", 0))]

func to_dict() -> Dictionary:
	var rules: Dictionary = super.to_dict()
	rules.merge({"session_seconds": session_seconds, "mistake_penalty_seconds": mistake_penalty_seconds})
	return rules

func from_dict(rules: Dictionary) -> void:
	super.from_dict(rules)
	session_seconds = clampf(float(rules.get("session_seconds", session_seconds)), 30.0, 1800.0)
	mistake_penalty_seconds = clampf(float(rules.get("mistake_penalty_seconds", mistake_penalty_seconds)), 0.0, 120.0)
	timeline_length = 999
