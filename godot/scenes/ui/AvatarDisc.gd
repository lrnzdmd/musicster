class_name AvatarDisc
extends PanelContainer

## A player's avatar: an ink-ringed disc with the first letter of the name, the way the seats
## draw it. The player's colour is data, not design, so it tints a white theme disc with
## self_modulate (like the bet token's colour); the look itself lives in the SeatAvatar roles.
##
## With a character (`make_face`), the disc shows that character's face instead of the letter:
## the `AvatarDef.face_region` of its first frame, clipped to the disc (the roster rows of the
## waiting room and the bot rows, where a whole sticker would not fit).
##
## Up to 32 px the small role is used, above it the seat-sized one.

const SMALL_LIMIT: float = 32.0

var _initial: Label = Label.new()
var _face: TextureRect = TextureRect.new()

## Builds a disc of the given diameter for `player_name`, tinted with `colour`.
static func make(player_name: String, colour: Color, diameter: float = 32.0) -> AvatarDisc:
	var disc: AvatarDisc = AvatarDisc.new()
	disc.custom_minimum_size = Vector2(diameter, diameter)
	disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.apply(player_name, colour, diameter)
	return disc

## Builds a disc that shows `def`'s face; a null `def` gives the letter disc of `player_name`.
static func make_face(def: AvatarDef, player_name: String, colour: Color, diameter: float = 32.0) -> AvatarDisc:
	var disc: AvatarDisc = make(player_name, colour, diameter)
	disc.apply_face(def)
	return disc

func _init() -> void:
	_initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_initial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_initial)
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.visible = false
	add_child(_face)

func apply(player_name: String, colour: Color, diameter: float) -> void:
	var small: bool = diameter <= SMALL_LIMIT
	theme_type_variation = &"SeatAvatar" if small else &"PlayerSeatAvatar"
	_initial.theme_type_variation = &"SeatAvatarInitial" if small else &"PlayerSeatInitial"
	_initial.text = player_name.substr(0, 1).to_upper() if not player_name.is_empty() else "?"
	self_modulate = colour

## Shows `def`'s face clipped to the disc, or the letter again when `def` is null. The disc's own
## stylebox is the mask, so the face never spills past the ring.
func apply_face(def: AvatarDef) -> void:
	var face: Texture2D = def.face_texture() if def != null else null
	_face.texture = face
	_face.visible = face != null
	_initial.visible = face == null
	clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW if face != null else CanvasItem.CLIP_CHILDREN_DISABLED
