@tool
class_name AchievementCondition
extends Resource

## What an achievement asks for (docs/ACHIEVEMENTS_PLAN.md §3.4). A condition reads the stats,
## never the game: `Progression` hands it the snapshot and the event that just happened (the
## event's payload plus `stat` and `amount`). A new kind of idea is a new subclass, one script and
## one test; the evaluator and the screens do not change.

## The stats whose events can change the answer: `Progression` only evaluates an achievement when
## one of them moves.
func stat_keys() -> Array[StringName]:
	return []


func is_met(_stats: ProgressSnapshot, _event: Dictionary) -> bool:
	return false


## (current, target) for a progress bar; (0, 0) means the achievement has no bar.
func progress(_stats: ProgressSnapshot) -> Vector2i:
	return Vector2i.ZERO
