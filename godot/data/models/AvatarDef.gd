@tool
class_name AvatarDef
extends Resource

## One character a player can wear as their avatar: an id, its name in the UI and its sprite
## frames, the same character in a few poses. Listed in `AvatarCatalog` (`data/avatars/catalog.tres`);
## which frame shows when is the catalog's choice (`AvatarCatalog.Pose`), so every character
## follows the same rules.

## Stable id, saved in settings.json, sent to the other players and named by `AvatarReward`:
## never rename a shipped one.
@export var id: StringName = &""
## Translation key of the name shown in the picker (`AVATAR_ELVIS_PRESLEY`).
@export var name_key: String = ""
## The poses, in the order the catalog's pose indices refer to: standing, jumping, pointing,
## kneeling for the shipped sprites. Each one is a sticker: a transparent PNG with its own outline.
@export var frames: Array[Texture2D] = []
## The face, in pixels of the first frame: what a round disc shows when a whole sticker does not
## fit (the roster and bot rows). Empty = the top middle of the frame.
@export var face_region: Rect2 = Rect2()

var _face: AtlasTexture = null


## The frame at `index`, the first one when the character has fewer, null when it has none.
func frame(index: int) -> Texture2D:
	if frames.is_empty():
		return null
	return frames[index] if index >= 0 and index < frames.size() else frames[0]


## The face of the first frame (`face_region`) as its own texture, built once; null without frames.
func face_texture() -> Texture2D:
	var source: Texture2D = frame(0)
	if source == null:
		return null
	if _face == null or _face.atlas != source:
		var region: Rect2 = face_region
		if not region.has_area():
			var side: float = source.get_width() * 0.45
			region = Rect2((source.get_width() - side) * 0.5, source.get_height() * 0.1, side, side)
		_face = AtlasTexture.new()
		_face.atlas = source
		_face.region = region
	return _face
