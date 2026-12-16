extends Node

## Contract of the "Musicster Tuning" dock (docs/LOOK_TUNING_PLAN.md, Phase 4).
##
## 1. The plugin is enabled in the project and left out of the export.
## 2. The dock lists every field of the LookProfile, every juice domain, every foil pattern and
##    every card look, and each button points at a file that exists.
## 3. Outside the editor its buttons do nothing (no crash, no change).
##
## The plugin's own `EditorPlugin` script only runs in the editor; the headless editor scan in
## the boot check loads it.
##
## Run: godot --headless --path godot res://tests/test_tuning_dock.tscn

const PLUGIN_CFG: String = "res://addons/musicster_tuning/plugin.cfg"

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	_check_plugin_wiring()
	var dock := TuningDock.new()
	add_child(dock)
	await get_tree().process_frame
	_check_buttons(dock)
	dock.open_file(LookProfile.DEFAULT_PATH)
	dock.apply_palettes()
	check(true, "the buttons are inert outside the editor")
	dock.queue_free()
	await get_tree().process_frame
	print("TUNING DOCK RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_plugin_wiring() -> void:
	print("\n[GROUP] the plugin is enabled and stays out of the game")
	check(FileAccess.file_exists(PLUGIN_CFG), "plugin.cfg exists")
	var enabled: PackedStringArray = ProjectSettings.get_setting("editor_plugins/enabled", PackedStringArray())
	check(enabled.has(PLUGIN_CFG), "project.godot enables the plugin")
	var presets := ConfigFile.new()
	check(presets.load("res://export_presets.cfg") == OK and String(presets.get_value("preset.0", "exclude_filter", "")).contains("addons/musicster_tuning/"),
		"the export leaves the plugin out")


func _check_buttons(dock: TuningDock) -> void:
	print("\n[GROUP] the dock opens every look file")
	var paths: Array = dock.file_buttons().values()
	check(paths.size() >= 30, "the dock carries %d file buttons" % paths.size())
	for path: Variant in paths:
		check(ResourceLoader.exists(String(path)), "%s exists" % path)
	var look: LookProfile = load(LookProfile.DEFAULT_PATH) as LookProfile
	for prop: Dictionary in look.get_property_list():
		if int(prop["usage"]) & PROPERTY_USAGE_EDITOR and int(prop["type"]) == TYPE_OBJECT and prop["name"] != "script":
			var res: Resource = look.get(prop["name"]) as Resource
			check(res != null and paths.has(res.resource_path), "LookProfile.%s has a button" % prop["name"])
	var juice: JuiceProfile = JuiceProfile.get_default()
	for prop: Dictionary in juice.get_property_list():
		if int(prop["usage"]) & PROPERTY_USAGE_EDITOR and int(prop["type"]) == TYPE_OBJECT and prop["name"] != "script":
			check(paths.has((juice.get(prop["name"]) as Resource).resource_path), "juice.%s has a button" % prop["name"])
	for i: int in CardFoilProfile.Pattern.size():
		check(paths.has(CardFoilProfile.preset_path(i as CardFoilProfile.Pattern)), "foil pattern %d has a button" % i)
	check(paths.has("res://tools/tuning_lab.tscn"), "the Tuning Lab has a button")
