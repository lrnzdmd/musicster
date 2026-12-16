@tool
class_name CardSkin
extends Resource

## One look a player can choose for their cards (a "skin"): an id, its name in the UI and the
## `CardLook` that paints it. Listed in `CardSkinCatalog` (`data/card_skins/catalog.tres`); the UI
## theme has no say in it, so any skin works with any theme.

## Stable id, saved in settings.json and sent to the other players: never rename a shipped one.
@export var id: StringName = &""
## Translation key of the name shown in Settings (`SKIN_NEO`).
@export var name_key: String = ""
@export var look: CardLook = null
