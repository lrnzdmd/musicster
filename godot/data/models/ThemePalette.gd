@tool
class_name ThemePalette
extends Resource

## The named colours one theme is dressed in (docs/REFACTOR_PLAN.md, Phase 8).
##
## A theme (`themes/neo-dark.tres`) is hundreds of StyleBoxes and each spells its colours as
## numbers, so "make the cyan a bit greener" used to mean finding forty `Color(0, 0.843, 0.922, …)`.
## The palette names the colours that matter (`ink`, `cyan`, `yellow`, …); edit one here, then run
## `tools/theme_build.gd --apply` and every place the theme wears that colour changes with it,
## keeping each one's own alpha. A colour that is in no palette entry is "off-palette": it stays
## as written and is listed by the tool, so the tail can be cleaned up (or promoted to a token).
##
## How the tool knows what "wears the cyan" after you edited it: next to each palette lies
## `<theme>.worn.json`, the palette as the theme was last built. A literal is matched against the
## WORN colours and rewritten with the CURRENT ones. `theme_build.gd` updates the file; do not.
##
## All the logic is in static functions on plain text, so the tests exercise it without files.

## A literal belongs to a token when every RGB channel is this close (half a step of 8-bit colour).
const MATCH_TOLERANCE: float = 0.0025

## The theme file this palette dresses.
@export_file("*.tres") var theme_path: String = ""
## Colour tokens, by name. Use lower_snake_case; alpha is ignored (each use keeps its own).
@export var tokens: Dictionary[StringName, Color] = {}

# =============================================================================
# Reading a theme
# =============================================================================

static var _literal: RegEx = RegEx.create_from_string("Color\\(\\s*([-\\d.eE]+)\\s*,\\s*([-\\d.eE]+)\\s*,\\s*([-\\d.eE]+)\\s*,\\s*([-\\d.eE]+)\\s*\\)")


## Every `Color(r, g, b, a)` literal of a theme text, in order: `{start, end, color}`.
static func literals(text: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m: RegExMatch in _literal.search_all(text):
		out.append({
			"start": m.get_start(),
			"end": m.get_end(),
			"color": Color(m.get_string(1).to_float(), m.get_string(2).to_float(), m.get_string(3).to_float(), m.get_string(4).to_float()),
		})
	return out


## The token of `tokens` whose RGB is within `MATCH_TOLERANCE` of `color`, or `&""`.
static func token_of(tokens: Dictionary, color: Color) -> StringName:
	var best: StringName = &""
	var best_distance: float = MATCH_TOLERANCE + 1.0
	for key: StringName in tokens:
		var distance: float = rgb_distance(tokens[key], color)
		if distance <= MATCH_TOLERANCE and distance < best_distance:
			best = key
			best_distance = distance
	return best


## Largest difference over the three colour channels.
static func rgb_distance(a: Color, b: Color) -> float:
	return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))


static func same_rgb(a: Color, b: Color) -> bool:
	return a.r == b.r and a.g == b.g and a.b == b.b


## `#RRGGBB` of a colour, for reports.
static func hex(color: Color) -> String:
	return "#" + color.to_html(false).to_upper()


## How a theme text relates to a set of tokens:
## `literals` (total), `exact` (RGB identical to a token), `near` (within tolerance but not
## identical), `off` (no token), `uses` (token name -> how many literals wear it), and
## `off_colors` (hex -> count, the colours that are in no token).
static func report(text: String, tokens: Dictionary) -> Dictionary:
	var uses: Dictionary = {}
	var off_colors: Dictionary = {}
	var exact: int = 0
	var near: int = 0
	var off: int = 0
	var all: Array[Dictionary] = literals(text)
	for item: Dictionary in all:
		var color: Color = item["color"]
		var token: StringName = token_of(tokens, color)
		if token == &"":
			off += 1
			var key: String = hex(color)
			off_colors[key] = int(off_colors.get(key, 0)) + 1
			continue
		uses[token] = int(uses.get(token, 0)) + 1
		if same_rgb(tokens[token], color):
			exact += 1
		else:
			near += 1
	return {"literals": all.size(), "exact": exact, "near": near, "off": off, "uses": uses, "off_colors": off_colors}


# =============================================================================
# Dressing a theme in a palette
# =============================================================================

## Rewrites the literals of `text`: each one that wears a token of `worn` takes the colour that
## token has in `current`, keeping its own alpha. Returns `{text, changed, removed}`:
## `changed` literals were rewritten, `removed` literals wear a token `current` no longer has
## (left as they are).
static func recolor(text: String, worn: Dictionary, current: Dictionary) -> Dictionary:
	var out: String = ""
	var cursor: int = 0
	var changed: int = 0
	var removed: int = 0
	for item: Dictionary in literals(text):
		var color: Color = item["color"]
		var token: StringName = token_of(worn, color)
		if token == &"":
			continue
		if not current.has(token):
			removed += 1
			continue
		var target: Color = current[token]
		if same_rgb(target, color):
			continue
		out += text.substr(cursor, int(item["start"]) - cursor)
		out += var_to_str(Color(target.r, target.g, target.b, color.a))
		cursor = int(item["end"])
		changed += 1
	out += text.substr(cursor)
	return {"text": out, "changed": changed, "removed": removed}


# =============================================================================
# The worn snapshot
# =============================================================================

## The palette a theme was last built with, from `<theme>.worn.json` (`{name: [r, g, b]}`).
static func load_worn(path: String) -> Dictionary:
	var worn: Dictionary = {}
	if not FileAccess.file_exists(path):
		return worn
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary:
		for key: Variant in (data as Dictionary):
			var rgb: Array = (data as Dictionary)[key]
			worn[StringName(String(key))] = Color(float(rgb[0]), float(rgb[1]), float(rgb[2]), 1.0)
	return worn


## Writes the snapshot. Keys are sorted so the file diffs well.
static func save_worn(path: String, tokens: Dictionary) -> void:
	var data: Dictionary = {}
	var names: Array = tokens.keys()
	names.sort()
	for key: Variant in names:
		var c: Color = tokens[key]
		data[String(key)] = [c.r, c.g, c.b]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "\t"))
	file.close()


## True when two token sets name the same colours (RGB, to float precision).
static func same_tokens(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for key: Variant in a:
		if not b.has(key) or rgb_distance(a[key], b[key]) > 0.000001:
			return false
	return true
