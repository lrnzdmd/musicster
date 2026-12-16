@tool
class_name BetLedgerRow
extends PanelContainer

## One bet in the bets list beside the Classic table (`BetLedgerPanel`): the bettor's small
## `BetToken` (their colour and the order of the bet, as on the slot: the first to bet is the first
## to steal), their name, where they bet ("tra il 1972 e il 1983") and how the bet stands.
## The node tree lives in `BetLedgerRow.tscn`; this script only fills it and decides nothing.
## Inert in the editor: the scene is authored empty, and only a row a preview fills shows anything.

## How the bet stands. The look of each is a theme role (`STATUS_ROLES`), the winner's row is
## `TrackRowSelected`.
enum State { DECIDING, CONFIRMED, WON, RIGHT_LATE, MISSED }

const SCENE_PATH: String = "res://scenes/ui/components/BetLedgerRow.tscn"
const STATUS_ROLES: Dictionary = {
	State.DECIDING: &"LabelMutedCaption",
	State.CONFIRMED: &"LabelWarning",
	State.WON: &"LabelSuccess",
	State.RIGHT_LATE: &"LabelMutedCaption",
	State.MISSED: &"LabelMutedCaption",
}

## The bettor this row is about.
var peer: int = 0
var state: State = State.DECIDING

@onready var _token: BetToken = %Token
@onready var _face: AvatarDisc = %Face
@onready var _name_label: Label = %NameLabel
@onready var _where_label: Label = %WhereLabel
@onready var _status_label: Label = %StatusLabel


## Instances a row. Loaded by path: a `preload` of the scene that references this script is a cycle.
static func create() -> BetLedgerRow:
	return (load(SCENE_PATH) as PackedScene).instantiate() as BetLedgerRow


## Shows one bet: {"peer", "name", "color", "seq", "where", "status", "state", "avatar"} (texts
## translated; "avatar" is the bettor's `AvatarDef`, absent = the initial).
## An empty "where" keeps the one shown: at the verdict the board has already moved on.
func setup(entry: Dictionary) -> void:
	peer = int(entry.get("peer", 0))
	state = int(entry.get("state", State.DECIDING)) as State
	_token.show_bet("", entry.get("color", Color(0, 0, 0, 0)), int(entry.get("seq", 0)))
	_name_label.text = str(entry.get("name", ""))
	_face.apply(_name_label.text, entry.get("color", Color.WHITE), _face.custom_minimum_size.x)
	_face.apply_face(entry.get("avatar") as AvatarDef)
	var where: String = str(entry.get("where", ""))
	if not where.is_empty():
		_where_label.text = where
	_status_label.text = str(entry.get("status", ""))
	var role: StringName = STATUS_ROLES.get(state, &"LabelMutedCaption")
	if _status_label.theme_type_variation != role:
		_status_label.theme_type_variation = role
	var row_role: StringName = &"TrackRowSelected" if state == State.WON else &"TrackRow"
	if theme_type_variation != row_role:
		theme_type_variation = row_role
