class_name ClassicGameMode
extends BaseGameMode

## Default "Musicster Classic" ruleset. The modes played on the same table (Sopravvivenza,
## Timeline Condivisa, Contro il Tempo, Scelta del Nemico, A Squadre, Hitster PRO and EXPERT)
## extend it and say how their match differs through `make_variant()`.

## The listening timer the rules modal offers (seconds): a 30 s preview loops, so 60 s by default.
const LISTENING_MIN_SECONDS: float = 15.0
const LISTENING_MAX_SECONDS: float = 180.0

func _init() -> void:
	reset_to_defaults()

## Resets rules to Classic defaults: the base rules (Hitster's token economy) plus Classic's own
## timers. A Classic-table mode calls this through `super` and then sets what it changes.
func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_CLASSIC")
	listening_timeout_seconds = 60.0
	vote_window_seconds = 10.0

## How a match of this mode differs from Classic, for `GameScene` (ClassicVariant).
func make_variant() -> ClassicVariant:
	return ClassicVariant.new()

## The listening timer is a room rule on every Classic-table mode; a subclass adds its own rows
## to these.
func rule_fields() -> Array:
	return [["turn", "listening_timeout_seconds", "RM_LISTENING_TIMER", int(LISTENING_MIN_SECONDS), int(LISTENING_MAX_SECONDS)]]

func from_dict(rules: Dictionary) -> void:
	super.from_dict(rules)
	listening_timeout_seconds = clampf(listening_timeout_seconds, LISTENING_MIN_SECONDS, LISTENING_MAX_SECONDS)
