@tool
class_name BetToken
extends Control

## The marker of a bet on a timeline slot: a square panel that a shader (`bet_token.gdshader`) draws
## as one of six music objects in the bettor's colour (vinyl, guitar pick, CD, speaker cone, snare
## drum, tambourine). The plate in the middle shows the bettor's avatar face (`AvatarDisc`), or the order of
## the bet when there is no avatar; the name and the order (the first to bet is the first to steal)
## are on a readable tag just under the token (roles `BetTokenTag` / `BetTokenTagText`). It replaced
## the wide "SFIDA: name #n" badge.
##
## `TimelineSlot` owns one and calls `show_bet()` / `hide_bet()`. Which object it is, the outline,
## the sheen and the plate are `BetTokenLook` (`data/look/bet_token.tres`, the Musicster Tuning
## dock, or this node's own "Look override"); the size is `LayoutProfile.bet_token_size`, the
## pop-in `SlotJuice.bet_token_pop`; the plate and the lines are the theme's (type `BetToken`:
## `accent`, `ink`, `neutral`, in both themes) and the text roles `BetTokenName` / `BetTokenSeq`.
## Only the colour of the player is data.
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview).

const THEME_TYPE: StringName = &"BetToken"
const CHANNEL_POP: StringName = &"bet_token_pop"
## How each object shows around the plate: its share of `plate_radius` (smaller where the object
## needs room to be recognised: the record's grooves, the disc, the cone) and its offset from the
## centre, in half-sides (y down). A shape that is not listed takes the plate as it is.
const PLATE_FIT: Dictionary = {
	BetTokenLook.Shape.VINYL: [0.82, Vector2.ZERO],
	BetTokenLook.Shape.PICK: [0.8, Vector2(0.0, -0.04)],
	BetTokenLook.Shape.CD: [0.8, Vector2.ZERO],
	BetTokenLook.Shape.SPEAKER: [0.8, Vector2.ZERO],
}

## The small token of a bets-list row (`BetLedgerRow`): `LayoutProfile.bet_ledger_token_size`, only
## the order number on the plate (role `BetTokenSeqCompact`), no face and no tag: the name is the row's.
@export var compact: bool = false

@export_group("Look override (this node only)")
## Overrides the project bet token look for this token; empty uses `data/look/bet_token.tres`.
@export var look: BetTokenLook:
	set(value):
		look = value
		_push_look()

@export_group("Juice override (this node only)")
## Overrides the project juice profile for this token; empty uses `data/juice/default.tres`.
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Shows a bet in the editor so the token can be tuned. The game never sets a value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_name: String = "Dr. GanjaWeed"
@export var preview_color: Color = Color(1.0, 0.165, 0.427)
## Stands in for the bettor's avatar (`Avatars`), which does not exist in the editor.
@export var preview_avatar: AvatarDef = null
@export_range(0, 9) var preview_seq: int = 2
## Shows this object instead of the look's (-1 = the look's own), so a showcase can line them up.
@export_range(-1, 5) var preview_shape: int = -1
@export_tool_button("Next shape", "Reload") var _preview_next_button: Callable = _preview_next_shape

var player_name: String = ""
var seq: int = 0
## The colour the token wears (the bettor's, or the theme's neutral one when the bet has none).
var color: Color = Color.WHITE

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)

@onready var _art: ColorRect = %Art
@onready var _plate: Control = %Plate
@onready var _face: AvatarDisc = %Face
@onready var _plate_seq: Label = %PlateSeq
@onready var _tag: PanelContainer = %Tag
@onready var _name_label: Label = %NameLabel
@onready var _seq_label: Label = %SeqLabel


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	resized.connect(_layout_plate)
	_apply_size()
	_push_look()
	_preview.sync(preview_enabled)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready():
		_push_look()


## The look this token wears: its own override, else the project's.
func resolved_look() -> BetTokenLook:
	return look if look != null else BetTokenLook.get_default()


## The object this token draws (the preview may show another one).
func current_shape() -> BetTokenLook.Shape:
	if preview_enabled and preview_shape >= 0:
		return preview_shape as BetTokenLook.Shape
	return resolved_look().shape


## Puts a bet on the token: `bet_color` with no alpha (0) means the bet has no colour of its own and
## the theme's neutral one is worn. `bet_seq` is the order of the bet (0 = not numbered). `face` is
## the bettor's avatar, shown on the plate; without one the plate shows the order instead.
func show_bet(bet_name: String, bet_color: Color, bet_seq: int, face: AvatarDef = null) -> void:
	player_name = bet_name
	seq = bet_seq
	color = bet_color if bet_color.a > 0.0 else get_theme_color(&"neutral", THEME_TYPE)
	var shows_face: bool = face != null and not compact
	_face.visible = shows_face
	if shows_face:
		# The plate may not be laid out yet: the disc role only needs to know it is the large one.
		_face.apply(bet_name, color, maxf(_plate.size.x, AvatarDisc.SMALL_LIMIT + 1.0))
		_face.apply_face(face)
	var seq_text: String = str(bet_seq) if bet_seq > 0 else ""
	var seq_role: StringName = &"BetTokenSeqCompact" if compact else &"BetTokenSeq"
	if _plate_seq.theme_type_variation != seq_role:
		_plate_seq.theme_type_variation = seq_role
	_plate_seq.text = seq_text
	_plate_seq.visible = not shows_face and bet_seq > 0
	_tag.visible = not compact and not bet_name.is_empty()
	_name_label.text = bet_name
	_seq_label.text = "#" + seq_text if bet_seq > 0 else ""
	_seq_label.visible = bet_seq > 0
	var was_shown: bool = visible
	visible = true
	_push_look()
	if not was_shown and not Engine.is_editor_hint():
		Juice.pop(self, _fx().bet_token_pop, Vector2.ONE, CHANNEL_POP)

func hide_bet() -> void:
	visible = false
	if is_node_ready():
		Juice.stop(self, CHANNEL_POP)
	scale = Vector2.ONE
	player_name = ""
	seq = 0


## The token is a square of `LayoutProfile.bet_token_size` (`bet_ledger_token_size` when compact),
## centred on its parent (or laid out by it, in a container such as the showcase row).
func _apply_size() -> void:
	var layout: LayoutProfile = LayoutProfile.get_default()
	var half: float = (layout.bet_ledger_token_size if compact else layout.bet_token_size) * 0.5
	custom_minimum_size = Vector2(half, half) * 2.0
	offset_left = -half
	offset_right = half
	offset_top = -half
	offset_bottom = half


func _plate_fit() -> Array:
	return PLATE_FIT.get(current_shape(), [1.0, Vector2.ZERO])


## Hands the look to the shader and the plate: the object and the finish from the look, the lines
## and the plate from the theme, the colour from the bet.
func _push_look() -> void:
	if not is_node_ready() or _art == null:
		return
	var material: ShaderMaterial = _art.material as ShaderMaterial
	if material == null:
		return
	var current: BetTokenLook = resolved_look()
	var fit: Array = _plate_fit()
	material.set_shader_parameter(&"token_type", int(current_shape()))
	material.set_shader_parameter(&"primary_color", color)
	material.set_shader_parameter(&"accent_color", get_theme_color(&"accent", THEME_TYPE))
	material.set_shader_parameter(&"ink_color", get_theme_color(&"ink", THEME_TYPE))
	material.set_shader_parameter(&"border_width", current.border_width)
	material.set_shader_parameter(&"shine_intensity", current.shine_intensity)
	material.set_shader_parameter(&"plate_radius", current.plate_radius * float(fit[0]))
	material.set_shader_parameter(&"plate_center", fit[1])
	_layout_plate()


## The text sits on the plate the shader draws: same centre, same radius.
func _layout_plate() -> void:
	if _plate == null:
		return
	var fit: Array = _plate_fit()
	var half: Vector2 = size * 0.5
	var radius: float = resolved_look().plate_radius * float(fit[0]) * half.x
	_plate.size = Vector2(radius, radius) * 2.0
	_plate.position = half + (fit[1] as Vector2) * half - Vector2(radius, radius)
	pivot_offset = half


func _fx() -> SlotJuice:
	return JuiceProfile.resolve(juice).slot


# --- Editor preview ---------------------------------------------------------------------------

## The look's numbers are in here too, so editing `bet_token.tres` in the inspector redraws at once.
func _preview_values() -> Array:
	var current: BetTokenLook = resolved_look()
	return [preview_name, preview_color, preview_seq, preview_avatar, preview_shape, current.shape, current.border_width,
		current.shine_intensity, current.plate_radius]


func _apply_preview() -> void:
	_apply_size()
	show_bet(preview_name, preview_color, preview_seq, preview_avatar)


func _preview_next_shape() -> void:
	if not _preview.allows_action():
		return
	preview_shape = (maxi(int(current_shape()), 0) + 1) % BetTokenLook.Shape.size()
	_preview.refresh()
