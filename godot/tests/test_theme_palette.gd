extends Node

## Contract of the theme palettes (docs/REFACTOR_PLAN.md, Phase 8).
##
## 1. Each shipped theme has a palette (`data/palettes/<theme>.tres`) whose tokens are unique,
##    named in lower_snake_case and actually worn by the theme.
## 2. The theme WEARS its palette: nothing is left to rewrite and the snapshot `<theme>.worn.json`
##    equals the palette. Edit a token without running `tools/theme_build.gd --apply` and this
##    fails, saying so.
## 3. The off-palette tail only shrinks: the number of distinct colours that are in no token
##    is capped. When you add a colour to a theme, give it a token; when you clean the tail up,
##    lower the cap.
## 4. The recolouring itself: a changed token reaches every use, alpha is kept, other colours are
##    left alone, and a second pass changes nothing.
##
## Run: godot --headless --path godot res://tests/test_theme_palette.tscn

const THEMES: Array[String] = ["neo-dark", "neo-light"]
## Distinct off-palette colours allowed per theme. Only ever lowered.
const OFF_PALETTE_BUDGET: Dictionary = {"neo-dark": 103, "neo-light": 86}
const TOKEN_NAME_PATTERN: String = "^[a-z][a-z0-9_]*$"

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	for theme_name: String in THEMES:
		_check_theme(theme_name)
	_check_recolor()
	print("THEME PALETTE RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_theme(theme_name: String) -> void:
	print("\n[GROUP] %s wears its palette" % theme_name)
	var palette: ThemePalette = load("res://data/palettes/%s.tres" % theme_name) as ThemePalette
	check(palette != null, "the palette loads")
	if palette == null:
		return
	check(FileAccess.file_exists(palette.theme_path), "it dresses a theme that exists (%s)" % palette.theme_path)
	var name_rule := RegEx.create_from_string(TOKEN_NAME_PATTERN)
	var bad_names: Array[String] = []
	for token: StringName in palette.tokens:
		if name_rule.search(String(token)) == null:
			bad_names.append(String(token))
	check(bad_names.is_empty(), "every token is lower_snake_case %s" % [bad_names])

	var text: String = FileAccess.get_file_as_string(palette.theme_path)
	var info: Dictionary = ThemePalette.report(text, palette.tokens)
	var unused: Array[String] = []
	for token: StringName in palette.tokens:
		if not (info["uses"] as Dictionary).has(token):
			unused.append(String(token))
	check(unused.is_empty(), "every token is worn somewhere in the theme %s" % [unused])
	check(int(info["near"]) == 0, "no colour is 'near' a token without being it (%d are)" % int(info["near"]))

	var worn: Dictionary = ThemePalette.load_worn("res://data/palettes/%s.worn.json" % theme_name)
	check(ThemePalette.same_tokens(worn, palette.tokens), "the snapshot equals the palette (else run: tools/theme_build.gd -- --apply)")
	var result: Dictionary = ThemePalette.recolor(text, worn, palette.tokens)
	check(int(result["changed"]) == 0 and int(result["removed"]) == 0, "nothing is left to rewrite in the theme (%d would change)" % int(result["changed"]))

	# A dry run on the real theme: turn the most used accent into red and count what moves.
	var recoloured: Dictionary = palette.tokens.duplicate()
	recoloured[&"cyan"] = Color(1.0, 0.0, 0.0)
	var dry: Dictionary = ThemePalette.recolor(text, palette.tokens, recoloured)
	check(int(dry["changed"]) == int((info["uses"] as Dictionary).get(&"cyan", 0)) and int(dry["changed"]) > 0,
		"changing `cyan` would rewrite exactly its %d uses in the theme" % int((info["uses"] as Dictionary).get(&"cyan", 0)))
	var after: Dictionary = ThemePalette.report(dry["text"], recoloured)
	check(int(after["literals"]) == int(info["literals"]) and int(after["off"]) == int(info["off"]), "the dry run keeps every colour literal and the off-palette tail as they were")

	var distinct_off: int = (info["off_colors"] as Dictionary).size()
	var budget: int = int(OFF_PALETTE_BUDGET[theme_name])
	check(distinct_off <= budget, "%d off-palette colours (budget %d)" % [distinct_off, budget])


func _check_recolor() -> void:
	print("\n[GROUP] recolouring")
	var worn: Dictionary = {&"cyan": Color(0.0, 0.843, 0.922), &"ink": Color(0.067, 0.067, 0.075)}
	var current: Dictionary = {&"cyan": Color(0.1, 0.9, 0.5), &"ink": Color(0.067, 0.067, 0.075)}
	var text: String = "a = Color(0, 0.843, 0.922, 1)\nb = Color(0.0, 0.843, 0.922, 0.25)\nc = Color(0.067, 0.067, 0.075, 0.6)\nd = Color(0.9, 0.2, 0.2, 1)\n"
	var result: Dictionary = ThemePalette.recolor(text, worn, current)
	var out: String = result["text"]
	check(int(result["changed"]) == 2, "both uses of the changed token are rewritten")
	check(out.contains("Color(0.1, 0.9, 0.5, 1)") and out.contains("Color(0.1, 0.9, 0.5, 0.25)"), "the new colour is written and each use keeps its own alpha")
	check(out.contains("Color(0.067, 0.067, 0.075, 0.6)") and out.contains("Color(0.9, 0.2, 0.2, 1)"), "an unchanged token and an off-palette colour are left alone")
	var again: Dictionary = ThemePalette.recolor(out, current, current)
	check(int(again["changed"]) == 0 and again["text"] == out, "a second pass changes nothing")
	var dropped: Dictionary = ThemePalette.recolor(text, worn, {&"ink": Color(0.067, 0.067, 0.075)})
	check(int(dropped["changed"]) == 0 and int(dropped["removed"]) == 2, "a token the palette lost is reported, not guessed")
	check(ThemePalette.token_of(worn, Color(0.0, 0.8441, 0.9219)) == &"cyan", "a colour within half an 8-bit step belongs to the token")
	check(ThemePalette.token_of(worn, Color(0.0, 0.85, 0.922)) == &"", "a colour further away belongs to none")
