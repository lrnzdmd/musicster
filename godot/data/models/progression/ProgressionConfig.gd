@tool
class_name ProgressionConfig
extends Resource

## The switches of the progression (docs/ACHIEVEMENTS_PLAN.md §3.5), shipped as
## `data/progression/config.tres`.

const DEFAULT_PATH: String = "res://data/progression/config.tres"

## Off: every gate answers "unlocked", exactly the game before the achievements. On: the base below
## plus the rewards of the unlocked achievements. The owner flips it (plan Phase 5).
@export var enforce_unlocks: bool = false
## What is free at first launch once the unlocks are enforced.
@export_range(0, 50) var base_foil_slots: int = 0
@export var base_patterns: Array[int] = []
@export var base_skins: Array[StringName] = [&"neo"]
@export var base_themes: Array[String] = ["neo-dark"]
## The avatars (`AvatarDef.id` in `data/avatars/catalog.tres`) free from the start; the others are
## `AvatarReward`s.
@export var base_avatars: Array[StringName] = [&"hippie_singer", &"elvis_presley", &"freddie_mercury",
	&"david_bowie", &"michael_jackson", &"john_lennon", &"angus_young", &"gabibbo", &"acoustic_rocker_cap",
	&"bearded_bassist", &"reggae_guitarist", &"maracas_performer", &"banjo_dog", &"saxophone_dog"]

static var _default: ProgressionConfig = null


static func get_default() -> ProgressionConfig:
	if _default == null:
		_default = load(DEFAULT_PATH) as ProgressionConfig if ResourceLoader.exists(DEFAULT_PATH) else null
		if _default == null:
			_default = ProgressionConfig.new()
	return _default
