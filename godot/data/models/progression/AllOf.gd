@tool
class_name AllOf
extends AchievementCondition

## Every inner condition holds on the same event.

@export var conditions: Array[AchievementCondition] = []


func stat_keys() -> Array[StringName]:
	return _union(conditions)


func is_met(stats: ProgressSnapshot, event: Dictionary) -> bool:
	if conditions.is_empty():
		return false
	for condition: AchievementCondition in conditions:
		if not condition.is_met(stats, event):
			return false
	return true


static func _union(list: Array[AchievementCondition]) -> Array[StringName]:
	var keys: Array[StringName] = []
	for condition: AchievementCondition in list:
		for key: StringName in condition.stat_keys():
			if not keys.has(key):
				keys.append(key)
	return keys
