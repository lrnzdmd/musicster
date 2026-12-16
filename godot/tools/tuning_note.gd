@tool
class_name TuningNote
extends PanelContainer

## A signpost of the Tuning Lab: says, on the canvas, what a section edits and whether an edit
## there is global or for one node only, and opens that file with one click in the Inspector.
##
## Select the note, then press "Open in the editor" in the Inspector: a `.tres` opens in the
## Inspector, a `.tscn` opens as a scene. The Inspector's back arrow returns to the note.
## Editor only: in a run of the lab the button does nothing.

enum Scope {
	## An edit changes the whole game (a shared file).
	GLOBAL,
	## An edit changes only the selected node of this scene: a tryout, never shipped.
	THIS_NODE,
	## A tip about the lab itself: no badge.
	INFO,
}

## Short heading of the note.
@export var title: String = "":
	set(value):
		title = value
		_refresh()
## What to tune here and how, in a sentence or two.
@export_multiline var body: String = "":
	set(value):
		body = value
		_refresh()
## Whether an edit is global or for one node only; it picks the badge.
@export var scope: Scope = Scope.GLOBAL:
	set(value):
		scope = value
		_refresh()
## The file the note is about: a `.tres` opens in the Inspector, a `.tscn` opens as a scene.
@export_file("*.tres", "*.tscn") var file_path: String = "":
	set(value):
		file_path = value
		_refresh()
## Opens `file_path` in the editor.
@export_tool_button("Open in the editor", "Edit") var _open_button: Callable = open_file

@onready var _badge: Label = %Badge
@onready var _title: Label = %Title
@onready var _body: Label = %Body
@onready var _file: Label = %File


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	if not is_node_ready():
		return
	_badge.text = "GLOBALE: vale per tutto il gioco" if scope == Scope.GLOBAL else "SOLO QUESTO NODO: una prova, non arriva in partita"
	_badge.theme_type_variation = &"FieldLabel" if scope == Scope.GLOBAL else &"LabelMuted"
	_badge.visible = scope != Scope.INFO
	_title.text = title
	_body.text = body
	_body.visible = not body.is_empty()
	_file.text = "File: %s   (seleziona questa nota → Inspector → Open in the editor)" % file_path if not file_path.is_empty() else ""
	_file.visible = not file_path.is_empty()


## Opens the file in the editor: a scene in its tab, anything else in the Inspector.
func open_file() -> void:
	if not Engine.is_editor_hint() or file_path.is_empty() or not Engine.has_singleton(&"EditorInterface"):
		return
	var editor: Object = Engine.get_singleton(&"EditorInterface")
	if file_path.ends_with(".tscn"):
		editor.call(&"open_scene_from_path", file_path)
	elif ResourceLoader.exists(file_path):
		editor.call(&"edit_resource", load(file_path))
