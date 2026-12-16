class_name BotDifficultyProfile
extends Resource

## Configuration and tuning parameters for bot AI difficulty tiers.

enum DifficultyLevel {
	FACILE,
	MEDIO,
	DIFFICILE,
	ESPERTO
}

@export var level: DifficultyLevel = DifficultyLevel.MEDIO
@export var display_name: String = tr("DIFF_MEDIUM")
@export_range(0.2, 1.0, 0.05) var placement_accuracy: float = 0.60
@export_range(3, 10) var decision_bag_size: int = 5
@export_range(1, 4) var max_slot_error: int = 2
@export_range(0.0, 1.0, 0.05) var challenge_aggressiveness: float = 0.50
@export_range(0, 4) var token_safety_reserve: int = 1
@export_range(0.0, 1.0, 0.05) var naming_knowledge: float = 0.35
@export var think_time_min: float = 7.0
@export var think_time_max: float = 11.0

## Returns the localized Italian display name for a difficulty tier.
static func get_difficulty_name(lvl: DifficultyLevel) -> String:
	match lvl:
		DifficultyLevel.FACILE:
			return TranslationServer.translate("DIFF_EASY")
		DifficultyLevel.MEDIO:
			return TranslationServer.translate("DIFF_MEDIUM")
		DifficultyLevel.DIFFICILE:
			return TranslationServer.translate("DIFF_HARD")
		DifficultyLevel.ESPERTO:
			return TranslationServer.translate("DIFF_EXPERT")
		_:
			return TranslationServer.translate("DIFF_MEDIUM")

## Factory method returning a pre-configured profile resource for the given difficulty tier.
static func create_profile(p_level: DifficultyLevel) -> BotDifficultyProfile:
	var prof: BotDifficultyProfile = BotDifficultyProfile.new()
	prof.level = p_level
	prof.display_name = get_difficulty_name(p_level)
	match p_level:
		DifficultyLevel.FACILE:
			prof.placement_accuracy = 0.40
			prof.decision_bag_size = 5
			prof.max_slot_error = 3
			prof.challenge_aggressiveness = 0.20
			prof.token_safety_reserve = 2
			prof.naming_knowledge = 0.15
			prof.think_time_min = 8.0
			prof.think_time_max = 12.0
		DifficultyLevel.MEDIO:
			prof.placement_accuracy = 0.60
			prof.decision_bag_size = 5
			prof.max_slot_error = 2
			prof.challenge_aggressiveness = 0.45
			prof.token_safety_reserve = 1
			prof.naming_knowledge = 0.35
			prof.think_time_min = 7.0
			prof.think_time_max = 11.0
		DifficultyLevel.DIFFICILE:
			prof.placement_accuracy = 0.75
			prof.decision_bag_size = 4
			prof.max_slot_error = 1
			prof.challenge_aggressiveness = 0.70
			prof.token_safety_reserve = 1
			prof.naming_knowledge = 0.65
			prof.think_time_min = 6.0
			prof.think_time_max = 10.0
		DifficultyLevel.ESPERTO:
			prof.placement_accuracy = 0.90
			prof.decision_bag_size = 10
			prof.max_slot_error = 1
			prof.challenge_aggressiveness = 0.85
			prof.token_safety_reserve = 0
			prof.naming_knowledge = 0.85
			prof.think_time_min = 5.0
			prof.think_time_max = 9.0
		_:
			prof.placement_accuracy = 0.60
			prof.decision_bag_size = 5
			prof.max_slot_error = 2
			prof.challenge_aggressiveness = 0.45
			prof.token_safety_reserve = 1
			prof.naming_knowledge = 0.35
			prof.think_time_min = 7.0
			prof.think_time_max = 11.0
	return prof

## Serializes the difficulty profile into a Dictionary.
func to_dict() -> Dictionary:
	return {
		"level": int(level),
		"display_name": display_name,
		"placement_accuracy": placement_accuracy,
		"decision_bag_size": decision_bag_size,
		"max_slot_error": max_slot_error,
		"challenge_aggressiveness": challenge_aggressiveness,
		"token_safety_reserve": token_safety_reserve,
		"naming_knowledge": naming_knowledge,
		"think_time_min": think_time_min,
		"think_time_max": think_time_max,
	}

## Deserializes properties from a Dictionary into this profile instance.
func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	level = d.get("level", level) as DifficultyLevel
	display_name = str(d.get("display_name", display_name))
	placement_accuracy = float(d.get("placement_accuracy", placement_accuracy))
	decision_bag_size = int(d.get("decision_bag_size", decision_bag_size))
	max_slot_error = int(d.get("max_slot_error", max_slot_error))
	challenge_aggressiveness = float(d.get("challenge_aggressiveness", challenge_aggressiveness))
	token_safety_reserve = int(d.get("token_safety_reserve", token_safety_reserve))
	naming_knowledge = float(d.get("naming_knowledge", naming_knowledge))
	think_time_min = float(d.get("think_time_min", think_time_min))
	think_time_max = float(d.get("think_time_max", think_time_max))
