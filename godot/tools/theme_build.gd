extends SceneTree

## DEV TOOL — dresses a theme in its palette (docs/REFACTOR_PLAN.md, Phase 8).
##
## `data/palettes/<theme>.tres` names the colours of a theme (`ThemePalette`). Edit a colour there,
## then run this tool and every place the theme wears that colour is rewritten, keeping each
## one's alpha and touching nothing else (every StyleBox keeps its geometry). Colours that are
## in no palette entry are left alone and listed.
##
##   godot --headless --path godot --script res://tools/theme_build.gd
##       checks both themes and lists what would change (exit 1 when a theme is out of date)
##   godot --headless --path godot --script res://tools/theme_build.gd -- --apply
##       rewrites the themes and updates `<theme>.worn.json`
##   ... -- --theme=neo-dark          only one theme
##   ... -- --new=my-theme [--from=neo-dark]
##       starts a NEW theme: copies the theme and its palette under a new name (it never
##       overwrites). Then register it in `ThemeManager.THEMES`, edit its palette, `--apply`.
##       This replaces the old `theme_scaffold.gd`, which drifted from the real role list.

const THEMES: Array[String] = ["neo-dark", "neo-light"]
const TOP_OFF_PALETTE: int = 12


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var apply: bool = args.has("--apply")
	var only: String = ""
	var new_name: String = ""
	var from: String = "neo-dark"
	for arg: String in args:
		if arg.begins_with("--theme="):
			only = arg.trim_prefix("--theme=")
		elif arg.begins_with("--new="):
			new_name = arg.trim_prefix("--new=")
		elif arg.begins_with("--from="):
			from = arg.trim_prefix("--from=")
	if not new_name.is_empty():
		quit(0 if create_theme(from, new_name) else 1)
		return
	var stale: bool = false
	for theme_name: String in THEMES:
		if not only.is_empty() and only != theme_name:
			continue
		if not build(theme_name, apply):
			stale = true
	quit(1 if (stale and not apply) else 0)


## Checks (or, with `apply`, rewrites) one theme. Returns true when the theme wears its palette.
func build(theme_name: String, apply: bool) -> bool:
	var palette_path: String = "res://data/palettes/%s.tres" % theme_name
	var worn_path: String = "res://data/palettes/%s.worn.json" % theme_name
	var palette: ThemePalette = load(palette_path) as ThemePalette
	if palette == null:
		printerr("[theme_build] no palette at ", palette_path)
		return false
	var theme_text: String = FileAccess.get_file_as_string(palette.theme_path)
	var worn: Dictionary = ThemePalette.load_worn(worn_path)
	if worn.is_empty():
		worn = palette.tokens # a palette never built yet is taken to be worn as it stands
	var result: Dictionary = ThemePalette.recolor(theme_text, worn, palette.tokens)
	var snapshot_current: bool = ThemePalette.same_tokens(worn, palette.tokens)
	var info: Dictionary = ThemePalette.report(theme_text, palette.tokens)
	print("[theme_build] %s: %d colours, %d on the palette (%d exact, %d near), %d off it; %d to rewrite, %d of a removed token"
		% [theme_name, info["literals"], int(info["exact"]) + int(info["near"]), info["exact"], info["near"], info["off"], result["changed"], result["removed"]])
	_print_off_palette(info["off_colors"])
	var up_to_date: bool = int(result["changed"]) == 0 and snapshot_current
	if apply:
		if int(result["changed"]) > 0:
			var file: FileAccess = FileAccess.open(palette.theme_path, FileAccess.WRITE)
			file.store_string(String(result["text"]))
			file.close()
		ThemePalette.save_worn(worn_path, palette.tokens)
		print("[theme_build] %s: rewritten %d colours, snapshot updated" % [theme_name, result["changed"]])
	elif not up_to_date:
		print("[theme_build] %s is OUT OF DATE: run with -- --apply" % theme_name)
	return up_to_date


func _print_off_palette(off_colors: Dictionary) -> void:
	var entries: Array = []
	for key: String in off_colors:
		entries.append([key, int(off_colors[key])])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var shown: PackedStringArray = []
	for i: int in mini(TOP_OFF_PALETTE, entries.size()):
		shown.append("%s x%d" % [entries[i][0], entries[i][1]])
	if not shown.is_empty():
		print("  most used off-palette colours (%d distinct): %s" % [entries.size(), ", ".join(shown)])


## Copies `from` and its palette to a new theme called `new_name`. Never overwrites.
func create_theme(from: String, new_name: String) -> bool:
	var theme_to: String = "res://themes/%s.tres" % new_name
	var palette_to: String = "res://data/palettes/%s.tres" % new_name
	if FileAccess.file_exists(theme_to) or FileAccess.file_exists(palette_to):
		printerr("[theme_build] ", new_name, " already exists, nothing written")
		return false
	var source: ThemePalette = load("res://data/palettes/%s.tres" % from) as ThemePalette
	if source == null:
		printerr("[theme_build] no palette named ", from)
		return false
	var copy: ThemePalette = source.duplicate(true) as ThemePalette
	copy.theme_path = theme_to
	var file: FileAccess = FileAccess.open(theme_to, FileAccess.WRITE)
	file.store_string(FileAccess.get_file_as_string(source.theme_path))
	file.close()
	ResourceSaver.save(copy, palette_to)
	ThemePalette.save_worn("res://data/palettes/%s.worn.json" % new_name, copy.tokens)
	print("[theme_build] created %s and %s. Next: add \"%s\" to ThemeManager.THEMES, edit the palette, run --apply." % [theme_to, palette_to, new_name])
	return true
