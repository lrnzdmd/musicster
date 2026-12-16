@tool
class_name TutorialCatalog
extends Resource

## Every tutorial of the game, as one resource edited in the inspector
## (`data/tutorials/catalog.tres`): add a `TutorialDef` entry to add one.

const DEFAULT_PATH: String = "res://data/tutorials/catalog.tres"

@export var tutorials: Array[TutorialDef] = []

static var _default: TutorialCatalog = null


## The shipped catalog, loaded once. Works in the editor too, where the `Tutorials` autoload does
## not exist.
static func get_default() -> TutorialCatalog:
	if _default == null:
		_default = load(DEFAULT_PATH) as TutorialCatalog if ResourceLoader.exists(DEFAULT_PATH) else null
		if _default == null:
			_default = TutorialCatalog.new()
	return _default


## The tutorial with `id`, or null when there is none.
func tutorial(id: StringName) -> TutorialDef:
	for entry: TutorialDef in tutorials:
		if entry != null and entry.id == id:
			return entry
	return null


func has(id: StringName) -> bool:
	return tutorial(id) != null
