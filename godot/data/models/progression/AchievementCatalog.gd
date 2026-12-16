@tool
class_name AchievementCatalog
extends Resource

## Every achievement, edited in the inspector like `CardSkinCatalog` (docs/ACHIEVEMENTS_PLAN.md
## §3.3). Shipped as `data/progression/achievements.tres`. `index()` maps a stat key to the
## achievements that read it, so an event only evaluates the few that can change.

const DEFAULT_PATH: String = "res://data/progression/achievements.tres"

@export var achievements: Array[AchievementDef] = []

static var _default: AchievementCatalog = null
var _index: Dictionary = {}


static func get_default() -> AchievementCatalog:
	if _default == null:
		_default = load(DEFAULT_PATH) as AchievementCatalog if ResourceLoader.exists(DEFAULT_PATH) else null
		if _default == null:
			_default = AchievementCatalog.new()
	return _default


func find(id: StringName) -> AchievementDef:
	for def: AchievementDef in achievements:
		if def.id == id:
			return def
	return null


## The enabled achievements of one category, in `order`.
func in_category(category: AchievementDef.Category) -> Array[AchievementDef]:
	var found: Array[AchievementDef] = []
	for def: AchievementDef in achievements:
		if def.enabled and def.category == category:
			found.append(def)
	found.sort_custom(func(a: AchievementDef, b: AchievementDef) -> bool: return a.order < b.order)
	return found


## stat key -> the enabled achievements that read it.
func index() -> Dictionary:
	if _index.is_empty():
		for def: AchievementDef in achievements:
			if not def.enabled or def.condition == null:
				continue
			for key: StringName in def.condition.stat_keys():
				if not _index.has(key):
					_index[key] = []
				(_index[key] as Array).append(def)
	return _index


func enabled_defs() -> Array[AchievementDef]:
	var found: Array[AchievementDef] = []
	for def: AchievementDef in achievements:
		if def.enabled and def.condition != null:
			found.append(def)
	return found
