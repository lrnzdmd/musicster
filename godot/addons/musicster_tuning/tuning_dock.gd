@tool
class_name TuningDock
extends ScrollContainer

## The "Musicster Tuning" dock (docs/LOOK_TUNING_PLAN.md, Phase 4): every look and feel file of
## the game, one click away, in the editor's side panel.
##
## The list is built from `LookProfile` (`data/look/default.tres`): one heading per group, one
## button per field, so a file that joins the LookProfile joins the dock with no change here.
## Under them come the files an artist opens most: each juice domain, each foil pattern, each
## card look. A button opens its file in the Inspector; "Apri il Tuning Lab" opens the lab;
## "Applica le palette" runs `tools/theme_build.gd -- --apply` so a palette edit reaches the
## themes without a terminal.
##
## Editor only: outside the editor the buttons do nothing.

const LAB_PATH: String = "res://tools/tuning_lab.tscn"
const THEME_BUILD_PATH: String = "res://tools/theme_build.gd"
const FOIL_DIR: String = "res://data/card_foil"
const LOOKS_DIR: String = "res://data/card_looks"

var _rows: VBoxContainer
var _palette_result: Label
## Says which file the last button opened, and where to look for it.
var _status: Label


func _ready() -> void:
	build()


## (Re)builds the list. Every button carries its file path in `tooltip_text`.
func build() -> void:
	if _rows != null:
		_rows.queue_free()
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_rows)
	var how := Label.new()
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.text = "Un pulsante apre il suo file nell'Inspector, qui sopra. Poi cambi un numero nell'Inspector: il Tuning Lab (aperto nell'editor) si aggiorna subito. Il pulsante da solo non cambia niente a schermo."
	_rows.add_child(how)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(_status)
	_add_button("Apri il Tuning Lab", LAB_PATH)
	_add_button("Tutto il look (LookProfile)", LookProfile.DEFAULT_PATH)
	var look: LookProfile = load(LookProfile.DEFAULT_PATH) as LookProfile
	if look != null:
		_add_look_groups(look)
	_add_heading("Juice, un file per dominio")
	var juice: JuiceProfile = JuiceProfile.get_default()
	for field: String in _resource_fields(juice):
		_add_resource_button("%s" % field.capitalize(), juice.get(field) as Resource)
	_add_heading("Pattern foil (tutte le carte)")
	for path: String in _tres_in(FOIL_DIR):
		_add_button(path.get_file().get_basename().capitalize(), path)
	_add_heading("Look delle carte")
	for path: String in _tres_in(LOOKS_DIR):
		_add_button(path.get_file().get_basename().capitalize(), path)
	_add_heading("Palette")
	var apply := Button.new()
	apply.text = "Applica le palette ai temi"
	apply.tooltip_text = "Esegue tools/theme_build.gd -- --apply: i colori di data/palettes/ entrano nei temi."
	apply.pressed.connect(apply_palettes)
	_rows.add_child(apply)
	_palette_result = Label.new()
	_palette_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(_palette_result)


## Every button of the dock that opens a file, as {label: path}; the test reads it.
func file_buttons() -> Dictionary:
	var found: Dictionary = {}
	for node: Node in _rows.get_children():
		if node is Button and not (node as Button).tooltip_text.is_empty() and (node as Button).tooltip_text.begins_with("res://"):
			found[(node as Button).text] = (node as Button).tooltip_text
	return found


## One heading per LookProfile group, shown only once a button follows it (Godot's own
## "Resource" group of every resource has none).
func _add_look_groups(look: LookProfile) -> void:
	var pending: String = ""
	for prop: Dictionary in look.get_property_list():
		var usage: int = int(prop["usage"])
		if usage & PROPERTY_USAGE_GROUP:
			pending = String(prop["name"])
		elif usage & PROPERTY_USAGE_EDITOR and int(prop["type"]) == TYPE_OBJECT and prop["name"] != "script":
			if not pending.is_empty():
				_add_heading(pending)
				pending = ""
			_add_resource_button(String(prop["name"]).capitalize(), look.get(prop["name"]) as Resource)


func _add_heading(text: String) -> void:
	var label := Label.new()
	label.text = text
	_rows.add_child(HSeparator.new())
	_rows.add_child(label)


func _add_resource_button(text: String, res: Resource) -> void:
	if res != null and not res.resource_path.is_empty() and not res.resource_path.contains("::"):
		_add_button(text, res.resource_path)


func _add_button(text: String, path: String) -> void:
	var button := Button.new()
	button.text = text
	button.tooltip_text = path
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(open_file.bind(path))
	_rows.add_child(button)


## Opens a file in the editor: a scene in its tab, anything else in the Inspector.
func open_file(path: String) -> void:
	var editor: Object = _editor()
	if editor == null or not ResourceLoader.exists(path):
		return
	if path.ends_with(".tscn"):
		editor.call(&"open_scene_from_path", path)
		_status.text = "Aperta la scena %s (scheda in alto al centro)." % path.get_file()
	else:
		editor.call(&"edit_resource", load(path))
		_status.text = "Aperto %s: guarda l'Inspector qui sopra e cambia un numero." % path.get_file()


## Runs the palette build in a separate headless Godot, then asks the editor to rescan.
func apply_palettes() -> void:
	var editor: Object = _editor()
	if editor == null:
		return
	var output: Array = []
	var args: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", THEME_BUILD_PATH, "--", "--apply"]
	var code: int = OS.execute(OS.get_executable_path(), args, output, true)
	var log_text: String = "\n".join(output).strip_edges()
	var last: String = log_text.get_slice("\n", log_text.count("\n")) if not log_text.is_empty() else ""
	_palette_result.text = ("Fatto: temi aggiornati. " if code == 0 else "Errore (codice %d). " % code) + last
	(editor.call(&"get_resource_filesystem") as Object).call(&"scan")


func _editor() -> Object:
	if not Engine.is_editor_hint() or not Engine.has_singleton(&"EditorInterface"):
		return null
	return Engine.get_singleton(&"EditorInterface")


## The exported Resource fields of `res`, in declaration order.
func _resource_fields(res: Resource) -> Array[String]:
	var fields: Array[String] = []
	for prop: Dictionary in res.get_property_list():
		if int(prop["usage"]) & PROPERTY_USAGE_EDITOR and int(prop["type"]) == TYPE_OBJECT and prop["name"] != "script":
			fields.append(String(prop["name"]))
	return fields


func _tres_in(dir_path: String) -> Array[String]:
	var paths: Array[String] = []
	for file: String in DirAccess.get_files_at(dir_path):
		if file.ends_with(".tres"):
			paths.append(dir_path.path_join(file))
	paths.sort()
	return paths
