extends Node

## Contract of "colours from the theme, never from code" (docs/REFACTOR_PLAN.md, Phase 3).
##
## 1. No script under `scenes/` asks which theme is active: a colour that differs between
##    neo-dark and neo-light is a theme item, read with `get_theme_color()`.
## 2. Scripts that draw (`_draw()`) carry no design colour literals. Neutral multipliers
##    (`Color(1, 1, 1, a)`, `Color(0, 0, 0, a)`) and `Color.WHITE/BLACK/TRANSPARENT` are fine.
## 3. Every drawing type is declared in BOTH shipped themes with the same items, so switching
##    theme never falls back to an engine default (black).
##
## Run: godot --headless --path godot res://tests/test_theme_colours.tscn

## Theme types that hold the colours of drawing scripts (no `base_type`: never a variation).
const DRAW_TYPES: Array[String] = [
	"TimelineSlot", "DashedUnderlay", "TurnClock", "VuMeter", "CassetteArt", "TableBackground",
	"ClipTimeline", "GenreIcons", "VerdictMark", "AvatarSticker",
]
## Lists theme names for the player to pick from: naming a theme is its job.
const THEME_NAME_ALLOWLIST: Array[String] = ["SettingsModal.gd"]
## Debug overlays whose colours are deliberately loud and theme-independent.
const DRAW_COLOUR_ALLOWLIST: Array[String] = ["Card.gd"]

const THEME_QUESTION_PATTERN: String = "is_light_theme|active_theme_name\\s*[!=]=|get\\(\"active_theme_name\"\\)"
const THEME_NAME_PATTERN: String = "\"neo-(dark|light)\""
## A numeric Color literal whose RGB is not all 0 or all 1, a hex colour, or a named colour.
## `Color(c.r, c.g, c.b, a)` built from variables is not a literal and passes.
const DESIGN_COLOUR_PATTERN: String = "Color\\(\\s*\"#|Color\\.(?!WHITE\\b|BLACK\\b|TRANSPARENT\\b)[A-Z_]+\\b|Color\\((?!\\s*(1(\\.0+)?\\s*,\\s*1(\\.0+)?\\s*,\\s*1(\\.0+)?|0(\\.0+)?\\s*,\\s*0(\\.0+)?\\s*,\\s*0(\\.0+)?)\\s*[,)])\\s*\\d"

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	_check_scripts("res://scenes")
	_check_theme_parity()
	check(not ThemeManager.has_method("is_light_theme"), "ThemeManager no longer offers is_light_theme()")
	print("THEME COLOURS RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_scripts(root: String) -> void:
	print("\n[GROUP] scripts never ask for the theme and never paint design colours")
	var question := RegEx.create_from_string(THEME_QUESTION_PATTERN)
	var theme_name := RegEx.create_from_string(THEME_NAME_PATTERN)
	var design_colour := RegEx.create_from_string(DESIGN_COLOUR_PATTERN)
	var asking: Array[String] = []
	var naming: Array[String] = []
	var painting: Array[String] = []
	for path: String in _scripts(root):
		var file: String = path.get_file()
		var source: String = FileAccess.get_file_as_string(path)
		if question.search(source) != null:
			asking.append(file)
		if theme_name.search(source) != null and not THEME_NAME_ALLOWLIST.has(file):
			naming.append(file)
		if source.contains("func _draw(") and not DRAW_COLOUR_ALLOWLIST.has(file):
			for line: String in source.split("\n"):
				var code: String = line.split("#")[0] if not line.contains("Color(\"#") else line
				if design_colour.search(code) != null:
					painting.append("%s: %s" % [file, line.strip_edges()])
	check(asking.is_empty(), "no script asks which theme is active %s" % [asking])
	check(naming.is_empty(), "no script names a theme %s" % [naming])
	check(painting.is_empty(), "no drawing script hardcodes a design colour %s" % [painting])


func _check_theme_parity() -> void:
	print("\n[GROUP] drawing types exist in both themes with the same items")
	var dark: Theme = load("res://themes/neo-dark.tres")
	var light: Theme = load("res://themes/neo-light.tres")
	for type_name: String in DRAW_TYPES:
		var dark_items: Array = _items(dark, type_name)
		var light_items: Array = _items(light, type_name)
		check(not dark_items.is_empty(), "neo-dark declares %s" % type_name)
		check(dark_items == light_items, "%s has the same items in both themes (dark %s, light %s)" % [type_name, dark_items, light_items])


func _items(t: Theme, type_name: String) -> Array:
	var items: Array = []
	for item: String in t.get_color_list(type_name):
		items.append("colors/" + item)
	for item: String in t.get_constant_list(type_name):
		items.append("constants/" + item)
	items.sort()
	return items


func _scripts(dir_path: String) -> Array[String]:
	var out: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return out
	for sub: String in dir.get_directories():
		out.append_array(_scripts(dir_path.path_join(sub)))
	for file: String in dir.get_files():
		if file.ends_with(".gd"):
			out.append(dir_path.path_join(file))
	return out
