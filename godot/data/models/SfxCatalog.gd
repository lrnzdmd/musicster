@tool
class_name SfxCatalog
extends Resource

## Every sound effect of the game, by name (`data/sfx/default.tres`). Open it in the Musicster
## Tuning dock ("Suoni") to change a volume, swap a file or switch an effect off.
##
## `SoundManager` loads it once; `find()` is how it looks an effect up.

const DEFAULT_PATH: String = "res://data/sfx/default.tres"

## One entry per effect; the entry's `id` is the name the code asks for.
@export var entries: Array[SfxEntry] = []

static var _default: SfxCatalog = null


## The project-wide catalog, loaded once. Empty if the file is missing.
static func get_default() -> SfxCatalog:
	if _default == null:
		if ResourceLoader.exists(DEFAULT_PATH):
			_default = load(DEFAULT_PATH) as SfxCatalog
		if _default == null:
			_default = SfxCatalog.new()
	return _default


## Plays `id` through the SoundManager autoload. For `@tool` scripts, which cannot name the
## autoload: it does nothing in the editor, and nothing when the autoload is not there.
static func play_in_game(id: StringName) -> void:
	if Engine.is_editor_hint():
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var sound: Node = tree.root.get_node_or_null(^"SoundManager") if tree != null else null
	if sound != null:
		sound.call(&"play", String(id))


## The entry named `id`, or null.
func find(id: StringName) -> SfxEntry:
	for entry: SfxEntry in entries:
		if entry != null and entry.id == id:
			return entry
	return null
