@tool
class_name CountDistinct
extends AchievementCondition

## How many members of a stat family are above zero: `matches_won` with the mode ids as `of` counts
## the modes won in ("win in every mode" is `value` = the number of modes).

@export var base: StringName = &""
@export var of: Array[StringName] = []
@export var value: int = 1


func stat_keys() -> Array[StringName]:
	var keys: Array[StringName] = []
	for suffix: StringName in of:
		keys.append(ProgressStats.family(base, suffix))
	return keys


func is_met(stats: ProgressSnapshot, _event: Dictionary) -> bool:
	return _count(stats) >= value


func progress(stats: ProgressSnapshot) -> Vector2i:
	return Vector2i(mini(_count(stats), value), value)


func _count(stats: ProgressSnapshot) -> int:
	var count: int = 0
	for key: StringName in stat_keys():
		if stats.value(key) > 0:
			count += 1
	return count
