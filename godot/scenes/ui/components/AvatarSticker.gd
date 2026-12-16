@tool
class_name AvatarSticker
extends Control

## A player's avatar stuck on like a sticker: the character's sprite, larger than the node's own
## box so it pokes out over whatever it sits on (a seat plate, the lobby cassette), tilted a
## little. A locked character shows as a dark silhouette with a "?" over it.
##
## The size of the box is the node's layout; `overflow` says how much bigger the sprite is drawn.
## The tilt and the pop on a pose change are juice (`SeatJuice`, "Avatar sticker"); the
## silhouette colour is the `AvatarSticker` theme item `silhouette`.
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview).

const SCENE_PATH: String = "res://scenes/ui/components/AvatarSticker.tscn"
const THEME_TYPE: StringName = &"AvatarSticker"
## Juice channel of the pose pop.
const CH_POSE: StringName = &"avatar_pose"

## How many times the node's box the sprite is drawn. The shipped sprites have a wide transparent
## margin, so 1.0 leaves the character smaller than the box.
@export_range(0.5, 4.0, 0.05) var overflow: float = 1.6:
	set(value):
		overflow = value
		_layout_sprite()

## Position offset of the drawn sprite relative to the box center.
@export var sprite_offset: Vector2 = Vector2.ZERO:
	set(value):
		sprite_offset = value
		_layout_sprite()

@export_group("Juice override (this node only)")
## Local juice for this sticker only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Shows a character in the editor. The game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_avatar: AvatarDef = null
@export_range(0, 7) var preview_frame: int = 0
@export var preview_locked: bool = false
@export_tool_button("Next pose", "Play") var _preview_pose_button: Callable = _preview_next_pose

var _def: AvatarDef = null
var _frame: int = -1
var _locked: bool = false
## Slumped and darkened (`set_sad`): a wrong card, a theft suffered, last place.
var _sad: bool = false
var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)

@onready var _sprite: TextureRect = %Sprite
@onready var _mystery: Label = %Mystery


## Builds a sticker of `def` in a `box` x `box` slot, drawn `p_overflow` times that size, for a
## screen that lays out its rows in code (the podium). Loaded by path, like `AvatarTile`.
static func make(def: AvatarDef, frame: int, box: float, p_overflow: float) -> AvatarSticker:
	var sticker: AvatarSticker = (load(SCENE_PATH) as PackedScene).instantiate() as AvatarSticker
	sticker.custom_minimum_size = Vector2(box, box)
	sticker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sticker.overflow = p_overflow
	sticker.show_avatar(def, frame)
	return sticker


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	resized.connect(_layout_sprite)
	_layout_sprite()
	_refresh()
	_preview.sync(preview_enabled)


## Shows `def` in its `frame`, or its silhouette when `locked`. Repeating the same values does
## nothing; a new frame of the same character pops.
func show_avatar(def: AvatarDef, frame: int = 0, locked: bool = false) -> void:
	if def == _def and frame == _frame and locked == _locked:
		return
	var pose_only: bool = def == _def and locked == _locked and _frame >= 0
	_def = def
	_frame = frame
	_locked = locked
	if not is_node_ready():
		return
	_refresh()
	if pose_only:
		_pop()


## Another pose of the character already shown.
func set_frame(frame: int) -> void:
	show_avatar(_def, frame, _locked)


## Slumps the sticker (a further lean and a darker tint, `SeatJuice`) or straightens it.
func set_sad(sad: bool) -> void:
	if sad == _sad:
		return
	_sad = sad
	if is_node_ready():
		_refresh()


func is_sad() -> bool:
	return _sad


func avatar() -> AvatarDef:
	return _def


func _fx() -> SeatJuice:
	return JuiceProfile.resolve(juice).seat


func _refresh() -> void:
	_sprite.texture = _def.frame(_frame) if _def != null else null
	_sprite.visible = _sprite.texture != null
	var fx: SeatJuice = _fx()
	if _locked:
		_sprite.self_modulate = get_theme_color(&"silhouette", THEME_TYPE)
	else:
		_sprite.self_modulate = fx.sticker_sad_tint if _sad else Color.WHITE
	_mystery.visible = _locked
	_sprite.rotation = fx.sticker_tilt + (fx.sticker_sad_tilt if _sad else 0.0)


## The sprite is centred on the box (plus any sprite_offset) and `overflow` times its size;
## it turns about its centre.
func _layout_sprite() -> void:
	if _sprite == null:
		return
	var drawn: Vector2 = size * overflow
	_sprite.position = (size - drawn) * 0.5 + sprite_offset
	_sprite.size = drawn
	_sprite.pivot_offset = drawn * 0.5


func _pop() -> void:
	_sprite.pivot_offset = _sprite.size * 0.5
	Juice.pop(_sprite, _fx().sticker_pose_pop)


# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_avatar, preview_frame, preview_locked, overflow, sprite_offset]


func _apply_preview() -> void:
	_layout_sprite()
	show_avatar(preview_avatar, preview_frame, preview_locked)


func _preview_next_pose() -> void:
	if not _preview.allows_action():
		return
	var count: int = preview_avatar.frames.size() if preview_avatar != null else 1
	preview_frame = (preview_frame + 1) % maxi(count, 1)
	_preview.refresh()
