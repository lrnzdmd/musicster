extends Node

## Central Game Mode & Rules Registry Autoload.
## Manages active ruleset and game mode selection.

## Keys travel over the network and in saved rooms: new modes are only ever appended.
enum GameModeType {
	CLASSIC,
	MUSICQUIZ,
	MUSICABANDA,
	MUSICABANDA_HARDCORE,
	BERSAGLIO,
	RE_DELLA_DECADE,
	PRIMA_O_DOPO,
	SOPRAVVIVENZA,
	TIMELINE_CONDIVISA,
	CONTRO_IL_TEMPO,
	SCELTA_DEL_NEMICO,
	A_SQUADRE,
	ORDINA_LA_MANO,
	INTRO_FLASH,
	CLASSIC_PRO,
	CLASSIC_EXPERT,
}

var modes: Dictionary = {}
var active_mode: BaseGameMode = null

func _ready() -> void:
	# Register available game modes
	modes[GameModeType.CLASSIC] = ClassicGameMode.new()
	# Registered next to Classic so their tiles sit beside it; their keys are still appended.
	modes[GameModeType.CLASSIC_PRO] = ProGameMode.new()
	modes[GameModeType.CLASSIC_EXPERT] = ExpertGameMode.new()
	modes[GameModeType.MUSICQUIZ] = MusicQuizGameMode.new()
	modes[GameModeType.MUSICABANDA] = MusicabandaGameMode.new()
	modes[GameModeType.MUSICABANDA_HARDCORE] = MusicabandaHardcoreGameMode.new()
	modes[GameModeType.BERSAGLIO] = BersaglioGameMode.new()
	modes[GameModeType.RE_DELLA_DECADE] = DecadeGameMode.new()
	modes[GameModeType.PRIMA_O_DOPO] = PrimaODopoGameMode.new()
	modes[GameModeType.SOPRAVVIVENZA] = SurvivalGameMode.new()
	modes[GameModeType.TIMELINE_CONDIVISA] = SharedTimelineGameMode.new()
	modes[GameModeType.CONTRO_IL_TEMPO] = TimeAttackGameMode.new()
	modes[GameModeType.SCELTA_DEL_NEMICO] = EnemyChoiceGameMode.new()
	modes[GameModeType.A_SQUADRE] = TeamsGameMode.new()
	modes[GameModeType.ORDINA_LA_MANO] = HandSortGameMode.new()
	modes[GameModeType.INTRO_FLASH] = IntroFlashGameMode.new()
	active_mode = modes[GameModeType.CLASSIC]

func set_mode(mode_type: GameModeType) -> void:
	if modes.has(mode_type):
		active_mode = modes[mode_type]

func get_mode_name(mode_type: GameModeType) -> String:
	if modes.has(mode_type):
		return modes[mode_type].mode_name
	return "Sconosciuto"

## The key the active mode is registered under. Modes are singletons in `modes`, so the lookup
## is by identity: no screen has to know which class stands for which key.
func get_active_mode_type() -> GameModeType:
	for key: int in modes:
		if modes[key] == active_mode:
			return key as GameModeType
	return GameModeType.CLASSIC

## Returns dictionary representation of current active mode rules.
func get_active_mode_dict() -> Dictionary:
	if active_mode != null:
		return active_mode.to_dict()
	return {}

## Applies custom rules configuration to the active mode.
func apply_custom_rules(d: Dictionary) -> void:
	if active_mode != null:
		active_mode.from_dict(d)

## Resets the active mode rules to their default values.
func reset_active_mode_defaults() -> void:
	if active_mode != null:
		active_mode.reset_to_defaults()


# Proxies to active_mode for quick access
func is_placement_valid(timeline: Array, new_card_year: int, insert_index: int) -> bool:
	return active_mode.is_placement_valid(timeline, new_card_year, insert_index)

func find_correct_index(timeline: Array, new_card_year: int) -> int:
	return active_mode.find_correct_index(timeline, new_card_year)

func resolve_theft(arg1: Array, arg2: int, arg3: Array = []) -> Dictionary:
	return active_mode.resolve_theft(arg1, arg2, arg3)
