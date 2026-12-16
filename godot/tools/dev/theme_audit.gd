extends Node

## DEV TOOL — dumps the RESOLVED look of every Control in every scene.
##
## A theme is a lookup chain, not a file: what a button actually paints comes
## from its local overrides, its type variation, the variations above that, the
## control classes in between, the project theme and finally the engine default.
## Reading `neo-dark.tres` tells you what was DECLARED; this tells you what is DRAWN.
##
## For every Control it records only the items the project theme actually
## contributes, and which type in the chain supplied each one. Items that fall
## through to the engine default are recorded as `<engine>`, because an
## unstyled fallback is invisible in review and is exactly what we are hunting.
##
## Run it before a change and after it, then diff: anything that moved is a
## decision, not an accident.
##
## Run: godot --headless --path godot res://tools/dev/theme_audit.tscn
## Output: AUDIT_OUT env var, defaults to a temp file. Print the path when done.

const OUT_DEFAULT := "user://theme_audit.txt"

const STYLE_NAMES := ["normal", "hover", "pressed", "disabled", "focus", "panel", "background", "fill"]
const COLOR_NAMES := [
	"font_color", "font_hover_color", "font_pressed_color", "font_disabled_color", "font_focus_color",
	"font_shadow_color", "font_outline_color", "font_selected_color", "font_readonly_color",
	"selection_color", "caret_color", "placeholder_color", "font_uneditable_color",
]
const FONT_SIZE_NAMES := ["font_size", "outline_size"]
const FONT_NAMES := ["font"]
const CONST_NAMES := [
	"separation", "outline_size", "shadow_offset_x", "shadow_offset_y",
	"h_separation", "v_separation", "minimum_character_width",
]

var _theme: Theme
var _SOURCE_RE := RegEx.new()


func _ready() -> void:
	_SOURCE_RE.compile(" @\\S+")
	_theme = ThemeDB.get_project_theme()
	await get_tree().process_frame
	var out_path: String = OS.get_environment("AUDIT_OUT")
	if out_path.is_empty():
		out_path = OUT_DEFAULT
	var lines: Array[String] = []
	var scene_files := _collect_scenes("res://scenes")
	lines.append("theme_audit: %d scenes, theme=%s, roles=%d" % [
		scene_files.size(), ProjectSettings.get_setting("gui/theme/custom", ""), _all_roles().size()])
	for scene_path: String in scene_files:
		await _audit_scene(scene_path, lines)
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	print("[theme_audit] wrote %d lines to %s" % [lines.size(), out_path])

	# A second file with the provenance stripped. Restructuring the theme moves
	# values up to their ancestors, so the "@Role" annotations move even when the
	# look does not: diff THIS file to prove the look held still.
	var values_path := OS.get_environment("AUDIT_OUT_VALUES")
	if not values_path.is_empty():
		var stripped: Array[String] = []
		for line: String in lines:
			stripped.append(_strip_source(line))
		var fv := FileAccess.open(values_path, FileAccess.WRITE)
		fv.store_string("\n".join(stripped))
		fv.close()
		print("[theme_audit] wrote values-only fingerprint to %s" % values_path)
	get_tree().quit(0)


## "    styles/normal @ActionPrimary = flat(...)" -> "    styles/normal = flat(...)"
## Only item lines are touched; node paths may legitimately contain an "@".
func _strip_source(line: String) -> String:
	if not line.begins_with("    "):
		return line
	return _SOURCE_RE.sub(line, "", true)


func _collect_scenes(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return found
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var full := dir_path.path_join(entry)
		if dir.current_is_dir():
			found.append_array(_collect_scenes(full))
		elif entry.ends_with(".tscn"):
			found.append(full)
		entry = dir.get_next()
	dir.list_dir_end()
	found.sort()
	return found


## Every type the theme declares, variations and base types alike.
func _all_roles() -> Array[String]:
	var names: Array[String] = []
	for type_name: String in _theme.get_type_list():
		names.append(type_name)
	return names


## The resolution chain for a control: its variation, then each variation's own
## base in turn (this is the part that only works if variations are chained),
## then the control class and its parent classes. Godot consults them in this
## order, so this is the order the audit has to read them in.
func _chain_for(variation: String, cls: String) -> Array[String]:
	var chain: Array[String] = []
	var cursor := variation
	while not cursor.is_empty() and not chain.has(cursor):
		chain.append(cursor)
		var base: String = _theme.get_type_variation_base(cursor)
		cursor = base if base != "" else ""
	# A variation whose base is a native class stops the walk; continue with the
	# class itself so a role that varies `Label` and `Button` both get a look.
	var class_cursor := cls
	while not class_cursor.is_empty() and not chain.has(class_cursor):
		chain.append(class_cursor)
		class_cursor = ClassDB.get_parent_class(class_cursor)
	return chain


## The first type in the chain that declares `name`, or "" when the item falls
## through to the engine default.
func _source_of(chain: Array[String], kind: String, name: String) -> String:
	for type_name: String in chain:
		match kind:
			"styles":
				if _theme.has_stylebox(name, type_name):
					return type_name
			"colors":
				if _theme.has_color(name, type_name):
					return type_name
			"font_sizes":
				if _theme.has_font_size(name, type_name):
					return type_name
			"fonts":
				if _theme.has_font(name, type_name):
					return type_name
			"constants":
				if _theme.has_constant(name, type_name):
					return type_name
	return ""


func _audit_scene(scene_path: String, lines: Array[String]) -> void:
	var packed: PackedScene = load(scene_path)
	if packed == null:
		lines.append("%s :: LOAD FAILED" % scene_path)
		return
	var node: Node = packed.instantiate()
	if node == null:
		lines.append("%s :: INSTANTIATE FAILED" % scene_path)
		return
	add_child(node)
	await get_tree().process_frame
	lines.append("=== %s" % scene_path)
	_walk(node, NodePath("."), lines)
	lines.append("=== end %s" % scene_path)
	node.queue_free()
	await get_tree().process_frame


func _walk(node: Node, rel: NodePath, lines: Array[String]) -> void:
	var control := node as Control
	if control != null and not control.theme_type_variation.is_empty():
		_fingerprint(control, rel, lines)
	for child: Node in node.get_children():
		_walk(child, NodePath("%s/%s" % [rel, child.get_name()]), lines)


func _fingerprint(control: Control, rel: NodePath, lines: Array[String]) -> void:
	var cls := control.get_class()
	var chain := _chain_for(control.theme_type_variation, cls)
	lines.append("  %s <%s> var=%s chain=%s" % [
		rel, cls, control.theme_type_variation, "/".join(chain)])
	# The SOURCE comes from the theme (which type in the chain declares it); the
	# VALUE comes from the control, because Theme.get_* looks at one type only
	# and does not follow a variation's base_type, while Control.get_theme_* is
	# the cascade that actually decides what gets drawn.
	for style_name: String in STYLE_NAMES:
		var src := _source_of(chain, "styles", style_name)
		if src.is_empty():
			continue # engine default: not this theme's business
		lines.append("    styles/%s @%s = %s" % [style_name, src,
			_describe(control.get_theme_stylebox(style_name))])
	for color_name: String in COLOR_NAMES:
		var src := _source_of(chain, "colors", color_name)
		if src.is_empty():
			continue
		lines.append("    colors/%s @%s = %s" % [color_name, src,
			control.get_theme_color(color_name).to_html(true)])
	for size_name: String in FONT_SIZE_NAMES:
		var src := _source_of(chain, "font_sizes", size_name)
		if src.is_empty():
			continue
		lines.append("    font_sizes/%s @%s = %d" % [size_name, src,
			control.get_theme_font_size(size_name)])
	for font_name: String in FONT_NAMES:
		var src := _source_of(chain, "fonts", font_name)
		if src.is_empty():
			continue
		var f: Font = control.get_theme_font(font_name)
		lines.append("    fonts/%s @%s = %s" % [font_name, src, "null" if f == null else f.resource_name])
	for const_name: String in CONST_NAMES:
		var src := _source_of(chain, "constants", const_name)
		if src.is_empty():
			continue
		lines.append("    constants/%s @%s = %d" % [const_name, src,
			control.get_theme_constant(const_name)])


## A stable, human-readable rendering of a StyleBox. Two styleboxes that look the
## same print the same string, so the diff only moves when the look moves.
func _describe(sb: StyleBox) -> String:
	if sb is StyleBoxEmpty:
		return "empty"
	var flat := sb as StyleBoxFlat
	if flat == null:
		return sb.get_class()
	return "flat(bg=%s bw=%s bc=%s r=%s m=%s sh=%s/%s/%s dc=%s)" % [
		flat.bg_color.to_html(true),
		"%d/%d/%d/%d" % [flat.border_width_left, flat.border_width_top,
			flat.border_width_right, flat.border_width_bottom],
		flat.border_color.to_html(true),
		"%d/%d/%d/%d" % [flat.corner_radius_top_left, flat.corner_radius_top_right,
			flat.corner_radius_bottom_right, flat.corner_radius_bottom_left],
		"%s/%s/%s/%s" % [str(flat.content_margin_left), str(flat.content_margin_top),
			str(flat.content_margin_right), str(flat.content_margin_bottom)],
		flat.shadow_color.to_html(true), flat.shadow_size,
		"%d,%d" % [int(flat.shadow_offset.x), int(flat.shadow_offset.y)],
		flat.draw_center,
	]