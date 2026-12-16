@tool
class_name RecentSongsPanel
extends PanelContainer

## "ULTIMI BRANI": the last songs revealed in this match, newest on top, each with who got it. It
## fills an empty side of the table and teaches the songs while the match goes on.
##
## It reads the scene's `MatchRecap` (its `recorded` signal), so it only ever shows what this peer
## has already seen revealed: nothing travels for it and nothing is ahead of the reveal. Each song
## is a `RecapRow`, the row the podium's "Brani della partita" uses, so the two read alike. It
## decides nothing. The look is the theme's (`RecentSongs`, `RecentSongsCaption`), the pop-in is
## `JuiceProfile.recent_songs`.
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview). Preview rows are built at
## runtime like the game's, so they are never saved into the scene.

@export_group("Rows")
## How many songs the list keeps; when a new one arrives the oldest leaves.
@export_range(1, 8) var max_rows: int = 4

@export_group("Juice override (this node only)")
## Local juice for this panel only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Brings the list to life in the editor so its rows can be tuned without a match. The game never
## sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_title: String = "Blue Monday"
@export var preview_artist: String = "New Order"
@export_range(1950, 2030) var preview_year: int = 1983
@export var preview_outcome: String = "Dr. GanjaWeed"
@export var preview_got_it: bool = true
@export_tool_button("Add song", "Add") var _preview_add_button: Callable = _preview_add
@export_tool_button("Clear", "Clear") var _preview_clear_button: Callable = _preview_clear

@onready var _rows: VBoxContainer = %Rows
@onready var _empty: Label = %Empty

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.sync(preview_enabled)
	if not Engine.is_editor_hint():
		# The scene's MatchRecap may enter the tree after this panel.
		_connect_recap.call_deferred()


func _connect_recap() -> void:
	var recap: MatchRecap = MatchRecap.find(get_tree()) if is_inside_tree() else null
	if recap == null:
		return
	if not recap.recorded.is_connected(add_song):
		recap.recorded.connect(add_song)
	if not recap.emptied.is_connected(clear):
		recap.emptied.connect(clear)


## Puts `card` on top of the list with who got it (`outcome`, already translated; `got_it`:
## somebody did). The oldest song past `max_rows` leaves.
func add_song(card: Card, outcome: String, got_it: bool) -> void:
	if card == null or not is_node_ready():
		return
	var row: RecapRow = RecapRow.create()
	row.setup(card, outcome, got_it)
	_rows.add_child(row)
	_rows.move_child(row, 0)
	while _rows.get_child_count() > max_rows:
		var oldest: Node = _rows.get_child(_rows.get_child_count() - 1)
		_rows.remove_child(oldest)
		oldest.queue_free()
	_refresh_empty()
	if not is_inside_tree():
		return
	row.resized.connect(func() -> void: row.pivot_offset = row.size * 0.5)
	var fx: RecentSongsJuice = _fx()
	Juice.pop(row, fx.row_pop)
	Juice.flash(row, fx.row_flash)


## Empties the list (a rematch).
func clear() -> void:
	if not is_node_ready():
		return
	for row: Node in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	_refresh_empty()


## How many songs are listed.
func get_song_count() -> int:
	return _rows.get_child_count() if is_node_ready() else 0


func _refresh_empty() -> void:
	_empty.visible = _rows.get_child_count() == 0


func _fx() -> RecentSongsJuice:
	return JuiceProfile.resolve(juice).recent_songs


# --- Editor preview ---

## The list has no resting state to show: songs come and go through the tool buttons.
func _preview_values() -> Array:
	return []


func _apply_preview() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh_empty()


func _preview_add() -> void:
	if not _preview.allows_action():
		return
	var card: Card = Card.new()
	card.title = preview_title
	card.artist = preview_artist
	card.year = preview_year
	add_song(card, preview_outcome, preview_got_it)


## `clear()` removes every row, so it only runs on a previewing panel, never on an inert one.
func _preview_clear() -> void:
	if _preview.allows_action():
		clear()
