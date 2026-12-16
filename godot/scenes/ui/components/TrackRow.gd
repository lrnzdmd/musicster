@tool
class_name TrackRow
extends PanelContainer

## One song row of the deck builder, collection and deck view. The node tree lives in
## `TrackRow.tscn`; this script shows the right children for its `mode`, renders a card into
## them and reports what the player pressed. It decides nothing: the owner (a modal) reacts to
## the signals.
##
##  - LIBRARY: play button, year, title, artist, advisory warning badge, add button; with
##             `removable` also a remove button (taking the song out of the library).
##  - DECK:    play button, year (clickable: `year_pressed`, to correct it), for the player's own
##             files the clip chip (clickable: `clip_pressed`, to choose the moment a match plays),
##             title, artist, warning badge, remove button.
##  - VIEW:    year, title, artist; optionally clickable (`selectable`) with a selected look,
##             and a play button with `playable`; a gold "FOIL" chip on a foil card.
##
## Every mode shows the icons of the song's genre families (`GenreIcons`) before the title, with
## the genre as the store or MusicBrainz names it as tooltip; the slot stays when it is unknown.
## Every mode also shows how hard the song proved in the matches played here (`CardStats`): one to
## three note pips, with the right answers out of the tries as tooltip.
## A card whose year was corrected by hand wears the `YearChipFixed` chip; so does the clip chip of
## a clip placed by hand (two meanings, one look: "set by the player").
## Rows are recycled by `VirtualList`, so `setup()` resets every piece of state the row shows.
## Inert in the editor: the scene is authored in its LIBRARY state and nothing here touches it.

## The play/stop button was pressed.
signal play_pressed(card: Card)
## The add button was pressed (LIBRARY mode).
signal add_pressed(card: Card)
## The remove button was pressed (DECK mode, or LIBRARY with `removable`).
signal remove_pressed(card: Card, index: int)
## The year chip was clicked: the owner offers to correct the year (DECK mode) or, for a file
## MusicBrainz did not recognise, to write its title, artist and year (DECK and LIBRARY modes).
signal year_pressed(card: Card)
## The clip chip of a local card was clicked (DECK mode): the owner offers to move the clip.
signal clip_pressed(card: Card)
## A selectable row was clicked with the left mouse button (VIEW mode).
signal selected(card: Card, index: int)

enum Mode { LIBRARY, DECK, VIEW }

const SCENE_PATH: String = "res://scenes/ui/components/TrackRow.tscn"
## Gap between the children of a builder row and of a view row.
const SEPARATION_COMPACT: int = 6
const SEPARATION_VIEW: int = 12
## Width of the year chip in a builder row and in a view row.
const YEAR_CHIP_WIDTH_COMPACT: float = 64.0
const YEAR_CHIP_WIDTH_VIEW: float = 66.0
## One musical-note pip per step of difficulty (`CardStats.difficulty`, 1-3): easy ♪, hard ♪♪♪.
const GLYPH_DIFFICULTY_PIP: String = "♪"

@export var mode: Mode = Mode.LIBRARY:
	set(value):
		mode = value
		if is_node_ready():
			_apply_mode()
			_refresh()
## A selectable row shows a hand cursor and emits `selected` on a left click.
@export var selectable: bool = false:
	set(value):
		selectable = value
		if is_node_ready():
			_apply_mode()
## A LIBRARY row also offers to remove its song (from the library).
@export var removable: bool = false:
	set(value):
		removable = value
		if is_node_ready():
			_apply_mode()
## A VIEW row also has a play button.
@export var playable: bool = false:
	set(value):
		playable = value
		if is_node_ready():
			_apply_mode()

## The card shown, and the position it has in its list.
var card: Card = null
var index: int = 0

var _playing: bool = false
var _in_deck: bool = false
var _warning: String = ""
var _is_selected: bool = false
## The mouse is over the row: a removable LIBRARY row shows its remove button only then, so a
## long library list is not a column of crosses.
var _hovered: bool = false

@onready var _hbox: HBoxContainer = %HBox
@onready var _play_btn: Button = %PlayBtn
@onready var _year_chip: PanelContainer = %YearChip
@onready var _year_text: Label = %YearText
@onready var _clip_chip: PanelContainer = %ClipChip
@onready var _clip_text: Label = %ClipText
@onready var _genre_icons: GenreIcons = %GenreIcons
@onready var _title_label: Label = %TitleLabel
@onready var _artist_label: Label = %ArtistLabel
@onready var _difficulty_label: Label = %DifficultyLabel
@onready var _foil_chip: PanelContainer = %FoilChip
@onready var _warn_badge: Label = %WarnBadge
@onready var _add_btn: Button = %AddBtn
@onready var _remove_btn: Button = %RemoveBtn


## Instances a row of the given mode. The scene is loaded by path because the scene
## references this script: a `preload` here would be a cycle.
static func create(row_mode: Mode, row_selectable: bool = false) -> TrackRow:
	var row: TrackRow = (load(SCENE_PATH) as PackedScene).instantiate() as TrackRow
	row.mode = row_mode
	row.selectable = row_selectable
	return row


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_year_chip.gui_input.connect(_on_year_chip_gui_input)
	_clip_chip.gui_input.connect(_on_clip_chip_gui_input)
	_clip_chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_set_hovered.bind(true))
	mouse_exited.connect(_set_hovered.bind(false))
	_apply_mode()
	_refresh()


## Shows `new_card` and resets everything the row displays: a recycled row never keeps the
## play, "already in the deck", warning or selected state of the card it showed before.
func setup(new_card: Card, new_index: int = 0, playing: bool = false, in_deck: bool = false, warning: String = "", is_selected: bool = false) -> void:
	card = new_card
	index = new_index
	_playing = playing
	_in_deck = in_deck
	_warning = warning
	_is_selected = is_selected
	# Kept for callers that look a pooled row's card up by meta (VirtualList consumers, tests).
	set_meta("card", new_card)
	set_meta("index", new_index)
	if is_node_ready():
		_refresh()


## Flips the play button between play and stop.
func set_playing(playing: bool) -> void:
	_playing = playing
	if is_node_ready():
		_refresh()


## Marks a VIEW row as the selected one (the yellow row).
func set_selected(is_selected: bool) -> void:
	_is_selected = is_selected
	if is_node_ready():
		_refresh()


func _apply_mode() -> void:
	if Engine.is_editor_hint():
		return
	var is_view: bool = mode == Mode.VIEW
	_hbox.add_theme_constant_override("separation", SEPARATION_VIEW if is_view else SEPARATION_COMPACT)
	_year_chip.custom_minimum_size.x = YEAR_CHIP_WIDTH_VIEW if is_view else YEAR_CHIP_WIDTH_COMPACT
	_title_label.theme_type_variation = &"LabelBodyLarge" if is_view else &"LabelBody"
	_play_btn.visible = playable or not is_view
	# The badge shows itself only when a warning is set (see _refresh).
	_add_btn.visible = mode == Mode.LIBRARY
	_remove_btn.visible = mode == Mode.DECK or (mode == Mode.LIBRARY and removable)
	_remove_btn.tooltip_text = tr("DB_ROW_REMOVE_TIP" if mode == Mode.DECK else "DB_ROW_FORGET_TIP") if ThemeManager.TOOLTIPS_ENABLED else ""
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if selectable else Control.CURSOR_ARROW
	_apply_hover()


## Moving from the row onto one of its buttons reports an exit: that is still "over the row".
func _set_hovered(hovered: bool) -> void:
	if not hovered and Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position()):
		return
	_hovered = hovered
	_apply_hover()


func _apply_hover() -> void:
	var reveal_only: bool = mode == Mode.LIBRARY and removable
	var shown: bool = not reveal_only or _hovered
	_remove_btn.modulate.a = 1.0 if shown else 0.0
	_remove_btn.mouse_filter = Control.MOUSE_FILTER_STOP if shown else Control.MOUSE_FILTER_IGNORE


func _refresh() -> void:
	if Engine.is_editor_hint() or card == null:
		return
	_year_text.text = str(card.year) if (mode == Mode.VIEW or card.year > 0) else "?"
	var chip_look: StringName = &"YearChipFixed" if card.year_fixed else &"YearChip"
	if _year_chip.theme_type_variation != chip_look:
		_year_chip.theme_type_variation = chip_look
	var year_clickable: bool = _year_clickable()
	_year_chip.mouse_filter = Control.MOUSE_FILTER_STOP if year_clickable else Control.MOUSE_FILTER_IGNORE
	_year_chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if year_clickable else Control.CURSOR_ARROW
	var year_tip: String = "DB_ROW_INFO_TIP" if card.info_editable() else "DB_ROW_YEAR_TIP"
	_year_chip.tooltip_text = tr(year_tip) if year_clickable and ThemeManager.TOOLTIPS_ENABLED else ""
	var look: StringName = &"TrackRowSelected" if _is_selected else &"TrackRow"
	if theme_type_variation != look:
		theme_type_variation = look
	# A deck row always keeps the chip's slot, so titles line up whether or not the song is a file.
	_clip_chip.visible = mode == Mode.DECK
	var has_clip: bool = mode == Mode.DECK and card.is_local()
	_clip_chip.modulate.a = 1.0 if has_clip else 0.0
	_clip_chip.mouse_filter = Control.MOUSE_FILTER_STOP if has_clip else Control.MOUSE_FILTER_IGNORE
	if has_clip:
		_clip_text.text = tr("DB_CLIP_AUTO_SHORT") if card.clip_start_ms < 0 else format_time(card.clip_start_ms)
		var clip_look: StringName = &"YearChip" if card.clip_start_ms < 0 else &"YearChipFixed"
		if _clip_chip.theme_type_variation != clip_look:
			_clip_chip.theme_type_variation = clip_look
	_clip_chip.tooltip_text = tr("DB_ROW_CLIP_TIP") if has_clip and ThemeManager.TOOLTIPS_ENABLED else ""
	var families: Array[StringName] = _genre_icons.show_genre(card.genre)
	_genre_icons.tooltip_text = card.genre if not families.is_empty() and ThemeManager.TOOLTIPS_ENABLED else ""
	_title_label.text = card.title
	_artist_label.text = card.artist
	# The deck view marks the player's foil cards (`FoilCollection`).
	_foil_chip.visible = mode == Mode.VIEW and card.is_foil()
	_refresh_difficulty()
	_play_btn.icon = UiIcons.STOP if _playing else UiIcons.PLAY
	_warn_badge.visible = mode != Mode.VIEW and not _warning.is_empty()
	# The warning is already newline-joined, so it is guarded rather than rebuilt.
	_warn_badge.tooltip_text = _warning if ThemeManager.TOOLTIPS_ENABLED else ""
	if mode != Mode.LIBRARY:
		return
	_add_btn.text = tr("DB_ROW_INCLUDED") if _in_deck else tr("DB_ROW_ADD")
	_add_btn.icon = UiIcons.CHECK if _in_deck else null
	var add_look: StringName = &"TrackAddedButton" if _in_deck else &"TrackAddButton"
	if _add_btn.theme_type_variation != add_look:
		_add_btn.theme_type_variation = add_look


## How hard the song proved in the matches played on this machine: 1 to 3 note pips, nothing
## until it has been answered often enough (`CardStats.MIN_TRIES_RATED`). The slot keeps its width,
## so the warning badges line up.
func _refresh_difficulty() -> void:
	var stats: CardStats = CardStats.shared()
	var key: String = card.song_key
	var level: int = stats.difficulty(key)
	_difficulty_label.text = GLYPH_DIFFICULTY_PIP.repeat(level)
	var tip: String = ""
	if level > 0 and ThemeManager.TOOLTIPS_ENABLED:
		tip = tr("DB_ROW_DIFFICULTY_TIP") % [stats.right_of(key), stats.tries_of(key), roundi(100.0 * stats.right_rate(key))]
	_difficulty_label.tooltip_text = tip


func _gui_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or not selectable:
		return
	if _is_left_click(event):
		selected.emit(card, index)


## The year chip answers a click: in a deck row when the year may be corrected, in a library row
## when the song is a file the player may describe (MusicBrainz did not recognise it).
func _year_clickable() -> bool:
	if card == null:
		return false
	return (mode == Mode.DECK and card.year_editable()) or (mode == Mode.LIBRARY and card.info_editable())


func _on_year_chip_gui_input(event: InputEvent) -> void:
	if _year_clickable() and _is_left_click(event):
		year_pressed.emit(card)
		_year_chip.accept_event()


func _on_clip_chip_gui_input(event: InputEvent) -> void:
	if mode == Mode.DECK and card != null and card.is_local() and _is_left_click(event):
		clip_pressed.emit(card)
		_clip_chip.accept_event()


## A song time as minutes:seconds ("1:45"), for the clip chip and the clip modal.
static func format_time(time_ms: int) -> String:
	@warning_ignore("integer_division")
	var seconds: int = maxi(time_ms, 0) / 1000
	return "%d:%02d" % [seconds / 60, seconds % 60]


static func _is_left_click(event: InputEvent) -> bool:
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	return mouse_event != null and mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_LEFT


func _on_play_btn_pressed() -> void:
	if card != null:
		play_pressed.emit(card)


func _on_add_btn_pressed() -> void:
	if card != null:
		add_pressed.emit(card)


func _on_remove_btn_pressed() -> void:
	if card != null:
		remove_pressed.emit(card, index)
