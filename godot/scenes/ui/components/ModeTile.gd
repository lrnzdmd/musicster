@tool
class_name ModeTile
extends Button

## A selectable tile describing one game mode.
##
## The mode's name on the left, how many players it takes on the right, then what it is. The
## tile is a toggle: give every tile of a menu the same `button_group` (before adding them) and
## exactly one stays pressed. `setup()` fills the texts; the look is the `ModeTile` theme role.
##
## Inert in the editor: it shows its placeholder texts and touches no autoload.

## Emitted when the player clicks the tile, with the key it was set up with.
signal chosen(mode_key: int)

## The key of the mode this tile stands for (the `GameRules.GameModeType` value).
var mode_key: int = -1

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	pressed.connect(func() -> void: chosen.emit(mode_key))

## Fills the tile from `mode` (its name and minimum players). `description` is the translated
## blurb; `max_players` the most the menu can seat. The key is kept in `mode_key` and in the
## "mode_key" meta.
func setup(mode: BaseGameMode, key: int, description: String, max_players: int) -> void:
	mode_key = key
	set_meta(&"mode_key", key)
	# Resolved by unique name here, so setup() also works before the tile enters the tree.
	(get_node(^"%NameLabel") as Label).text = mode.mode_name
	(get_node(^"%PlayersLabel") as Label).text = tr("SP_MODE_PLAYERS") % [mode.min_players, max_players]
	(get_node(^"%DescriptionLabel") as Label).text = description
