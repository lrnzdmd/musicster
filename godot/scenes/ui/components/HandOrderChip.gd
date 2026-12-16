@tool
class_name HandOrderChip
extends PanelContainer

## One card of a hand in the *Ordina la Mano* reveal table (`HandOrderRow`): its letter (the place
## it had in the dealt hand, the same for every player), its year and, when someone ordered it, the
## `VerdictMark` tick or cross. The node tree lives in `HandOrderChip.tscn`; this script only fills
## it. It decides nothing. Inert in the editor.

@onready var _text: Label = %Text
@onready var _mark: VerdictMark = %Mark

var _hand_index: int = 0
var _card: Card = null
var _kind: VerdictMark.Kind = VerdictMark.Kind.NONE


## `hand_index` is the card's place in the dealt hand, `card` the revealed card and `kind` whether
## it sat in the player's right run (`VerdictMark.Kind.NONE` for the solution row).
func setup(hand_index: int, card: Card, kind: VerdictMark.Kind) -> void:
	_hand_index = hand_index
	_card = card
	_kind = kind
	if is_node_ready():
		_refresh()


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_refresh()


func _refresh() -> void:
	if Engine.is_editor_hint() or _card == null:
		return
	_text.text = "%s %s" % [char(65 + _hand_index), str(_card.year) if _card.year > 0 else "?"]
	tooltip_text = ThemeManager.tip(["%s — %s (%d)" % [_card.artist, _card.title, _card.year]])
	_mark.visible = _kind != VerdictMark.Kind.NONE
	if _kind == VerdictMark.Kind.NONE:
		_mark.clear()
	else:
		_mark.show_mark(_kind == VerdictMark.Kind.RIGHT)
