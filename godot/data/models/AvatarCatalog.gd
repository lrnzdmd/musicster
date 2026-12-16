@tool
class_name AvatarCatalog
extends Resource

## Every avatar of the game, as one resource an artist edits in the inspector
## (`data/avatars/catalog.tres`): add an `AvatarDef` entry to add a character. The **first** entry
## is the default, the avatar of a player who never chose one and of an id this build does not
## know (a character removed, or sent by a newer build). Which ones are free and which are earned
## is the progression's say (`ProgressionConfig.base_avatars`, `AvatarReward`).

## What a seat is showing about its player; each one picks a frame of the character.
enum Pose { IDLE, TURN, CHEER, WIN, SAD }

const DEFAULT_PATH: String = "res://data/avatars/catalog.tres"

@export var avatars: Array[AvatarDef] = []

@export_group("Poses")
## The frame of a player waiting for their turn.
@export_range(0, 7) var idle_frame: int = 0
## The frame of the player whose turn it is.
@export_range(0, 7) var turn_frame: int = 2
## The frame of a player who just did well (a bet placed, a good guess).
@export_range(0, 7) var cheer_frame: int = 1
## The frame of the winner.
@export_range(0, 7) var win_frame: int = 3
## The frame of a player who just lost something (a wrong card, a stolen one, last place). The
## sticker also slumps and darkens (`SeatJuice`, "Avatar sticker").
@export_range(0, 7) var sad_frame: int = 3

static var _default: AvatarCatalog = null


## The shipped catalog, loaded once. Works in the editor too (a seat's preview), where the `Avatars`
## autoload does not exist.
static func get_default() -> AvatarCatalog:
	if _default == null:
		_default = load(DEFAULT_PATH) as AvatarCatalog if ResourceLoader.exists(DEFAULT_PATH) else null
		if _default == null:
			_default = AvatarCatalog.new()
	return _default


## The avatar with `id`, or the default when there is none (null only for an empty catalog).
func avatar(id: StringName) -> AvatarDef:
	for entry: AvatarDef in avatars:
		if entry != null and entry.id == id:
			return entry
	return default_avatar()


func has(id: StringName) -> bool:
	for entry: AvatarDef in avatars:
		if entry != null and entry.id == id:
			return true
	return false


func default_avatar() -> AvatarDef:
	for entry: AvatarDef in avatars:
		if entry != null:
			return entry
	return null


## The frame index a pose shows.
func frame_of(pose: Pose) -> int:
	match pose:
		Pose.TURN:
			return turn_frame
		Pose.CHEER:
			return cheer_frame
		Pose.WIN:
			return win_frame
		Pose.SAD:
			return sad_frame
	return idle_frame
