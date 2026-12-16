@tool
class_name GenrePicker
extends OptionButton

## A genre filter: "every genre" plus one entry per `GenreCatalog` family that has songs, each
## with its icon and how many songs it holds ("Rock · 45"), in the catalogue's family order.
## A song counts for each family of its genre, so "jazz rap" is found under hip hop and jazz.
##
## The look is the `GenrePicker` theme type (an `OptionDense`): its icon colours tint the picked
## family's icon like the text, its `icon_max_width` sizes every icon, and `item_icon` tints the
## icons of the open list. All declared in both shipped themes. Inert in the editor.

## The picked family, &"" for every genre.
signal family_selected(family: StringName)

const THEME_TYPE: StringName = &"GenrePicker"

var _counts: Dictionary = {}
## Item index -> family (&"" for "every genre").
var _families: Array[StringName] = []


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	item_selected.connect(func(index: int) -> void: family_selected.emit(_families[index]))
	_build()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready() and not Engine.is_editor_hint():
		_apply_item_icons()


## Songs per family (from `GenreCatalog.family_counts`). Keeps the picked family while it still
## has songs, otherwise goes back to every genre; it emits nothing (the caller reads
## `selected_family()` right after, as the deck builder's library refresh does).
func set_counts(counts: Dictionary) -> void:
	if counts == _counts:
		return
	_counts = counts.duplicate()
	var picked: StringName = selected_family()
	_build()
	select(maxi(_families.find(picked), 0))


## The picked family, &"" for every genre.
func selected_family() -> StringName:
	return _families[selected] if selected >= 0 and selected < _families.size() else &""


func _build() -> void:
	clear()
	_families.clear()
	add_item(tr("GENRE_ALL"))
	_families.append(&"")
	for family: StringName in GenreCatalog.FAMILIES:
		var count: int = int(_counts.get(family, 0))
		if count == 0:
			continue
		add_icon_item(GenreCatalog.icon(family), "%s · %d" % [tr(GenreCatalog.name_key(family)), count])
		_families.append(family)
	disabled = _families.size() == 1
	_apply_item_icons()


func _apply_item_icons() -> void:
	var popup: PopupMenu = get_popup()
	var tint: Color = get_theme_color(&"item_icon", THEME_TYPE)
	var width: int = get_theme_constant(&"icon_max_width", THEME_TYPE)
	for i: int in item_count:
		popup.set_item_icon_modulate(i, tint)
		popup.set_item_icon_max_width(i, width)
