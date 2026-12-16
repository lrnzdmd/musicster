@tool
class_name GenreIconSet
extends Resource

## The icon of each genre family (`GenreCatalog.FAMILIES`), as one resource an artist can open
## in the inspector to swap an icon (`data/genres/default.tres`). The icons are white
## Lucide outlines: every screen tints them with its own theme colour, so one set serves both
## themes and the card badge. Sources and licences: `assets/icons/genres/LICENSES.md`.

@export var icons: Dictionary[StringName, Texture2D] = {}


## The icon of `family`, or null when the set has none (the screen then shows nothing).
func icon(family: StringName) -> Texture2D:
	return icons.get(family, null)
