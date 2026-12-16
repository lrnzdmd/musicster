@tool
class_name CardSkinCatalog
extends Resource

## Every card skin of the game, as one resource an artist edits in the inspector
## (`data/card_skins/catalog.tres`): add a `CardSkin` entry to add a look. The **first** entry is
## the default, the look of a player who never chose one and of an id this build does not know (a
## skin removed, or sent by a newer build).

@export var skins: Array[CardSkin] = []


## The skin with `id`, or the default when there is none (null only for an empty catalog).
func skin(id: StringName) -> CardSkin:
	for entry: CardSkin in skins:
		if entry != null and entry.id == id:
			return entry
	return default_skin()


func has(id: StringName) -> bool:
	for entry: CardSkin in skins:
		if entry != null and entry.id == id:
			return true
	return false


func default_skin() -> CardSkin:
	for entry: CardSkin in skins:
		if entry != null:
			return entry
	return null
