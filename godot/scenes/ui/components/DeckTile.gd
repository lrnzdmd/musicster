@tool
class_name DeckTile
extends PanelContainer

## One deck of the collection list: a cover mosaic, the deck's name with the ATTIVO badge, a
## line about its size and its decade histogram. The node tree lives in `DeckTile.tscn`; the
## collection fills it (the covers arrive asynchronously) and reacts to `pressed`.
## Inert in the editor.

## The tile was clicked with the left mouse button.
signal pressed(path: String)

## The deck file this tile shows.
var path: String = ""

@onready var _mosaic: GridContainer = %Mosaic
@onready var _name_label: Label = %NameLabel
@onready var _badge: PanelContainer = %ActiveBadge
@onready var _sub_label: Label = %SubLabel
@onready var _decades: DecadeBar = %Decades


## Shows a deck by name while its details load.
func setup(deck_path: String, title: String) -> void:
	path = deck_path
	_name_label.text = title
	_sub_label.text = tr("COL_TILE_LOADING")


## The size line and the songs per decade, once the deck is read.
func set_info(sub_text: String, decades: Dictionary) -> void:
	_sub_label.text = sub_text
	_decades.set_data(decades)


## The tile being inspected is drawn yellow.
func set_selected(is_selected: bool) -> void:
	theme_type_variation = &"DeckTileSelected" if is_selected else &"DeckTile"


## The deck the next match uses wears the ATTIVO badge.
func set_active(is_active: bool) -> void:
	_badge.visible = is_active


## The cover grid, for the collection to fill with album art.
func get_mosaic() -> GridContainer:
	return _mosaic


func _gui_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if mouse_event != null and mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(path)
