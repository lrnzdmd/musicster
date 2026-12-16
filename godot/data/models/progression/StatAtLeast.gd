@tool
class_name StatAtLeast
extends AchievementCondition

## A stat reaching a value, in one of its scopes: 25 rooms hosted (lifetime), a run of 10 right
## cards (streak), a best run ever (best).

@export var stat: StringName = &""
@export var scope: ProgressSnapshot.Scope = ProgressSnapshot.Scope.LIFETIME
@export var value: int = 1


func stat_keys() -> Array[StringName]:
	return [stat]


func is_met(stats: ProgressSnapshot, _event: Dictionary) -> bool:
	return _passes(stats.value(stat, scope))


func progress(stats: ProgressSnapshot) -> Vector2i:
	return Vector2i(mini(stats.value(stat, scope), value), value)


func _passes(current: int) -> bool:
	return current >= value
