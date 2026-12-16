@tool
extends EditorPlugin

## Adds the "Musicster Tuning" dock (`TuningDock`) to the editor's right side, *under* the
## Inspector: a button opens its file in the Inspector, so both must be visible at once (in the
## Inspector's own tab group the dock hid the very Inspector it had just filled).
## Editor only; excluded from the export (`export_presets.cfg`).

var _dock: TuningDock


func _enter_tree() -> void:
	_dock = TuningDock.new()
	_dock.name = "Musicster Tuning"
	add_control_to_dock(DOCK_SLOT_RIGHT_BL, _dock)


## Before the editor saves, takes out of every card look the shader values `CardUI` sets in code
## (`CardLook.CODE_DRIVEN_PARAMS`): opening a look in the Inspector can make the editor write
## them all into the file, and a colour copied there drifts from the look's own.
func _save_external_data() -> void:
	for file: String in DirAccess.get_files_at(TuningDock.LOOKS_DIR):
		if not file.ends_with(".tres"):
			continue
		var path: String = TuningDock.LOOKS_DIR.path_join(file)
		var look: CardLook = load(path) as CardLook
		if look != null and look.strip_code_driven() > 0:
			ResourceSaver.save(look, path)


func _exit_tree() -> void:
	if _dock != null:
		remove_control_from_docks(_dock)
		_dock.queue_free()
		_dock = null
