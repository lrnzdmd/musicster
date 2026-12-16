extends Node

## Owns the application-wide UI theme. It does not choose the cards' look: that is the player's
## card skin (`CardSkins`), so any skin goes with any theme.
##
## The default theme lives in `res://themes/neo-dark.tres`, a normal Theme
## resource editable in the Godot editor and already assigned to
## ProjectSettings > GUI > Theme > Custom, so every Control inherits it.
##
## Scenes never hard-code colours or StyleBoxes: they declare a semantic
## `theme_type_variation` (e.g. `ActionTrade`, `ModalShell`, `Well`) and this
## resource decides how it looks. Changing the whole look of the game is either
## editing `neo-dark.tres` / `neo-light.tres` or pointing the project setting at
## another `.tres`.
##
## This autoload only adds RUNTIME theme switching (used by Settings and useful
## for A/B-ing a new look) on top of that.

## Themes that can be selected at runtime, keyed by the name used in Settings.
## The old `neo`, `retro` and `neo-cool` themes are archived in `themes/_archive/`
## (see the README there); a saved setting naming one falls back to the default.
const THEMES := {
	"neo-dark": "res://themes/neo-dark.tres",
	"neo-light": "res://themes/neo-light.tres",
}

## Neo Dark (Neo Punk) is the game's main and default theme; Neo Light is its
## light variant. Both are covered by the test suite.
const DEFAULT_THEME := "neo-dark"

## Marks a Control whose `theme` this autoload owns, so a swap never clobbers a
## theme a scene deliberately authored on its own node.
const OWNED_META := &"_musicster_theme_owned"

## TEMPORARY kill switch for hover tooltips. They are being reworked, and the
## current ones are visually noisy while iterating on layouts. Set to true to
## bring them all back: every assignment in the project goes through `tip()` or
## an explicit `TOOLTIPS_ENABLED` guard, so this one flag is the whole change.
## The strings themselves stay in place, ready for the real implementation.
const TOOLTIPS_ENABLED := false

## Builds a tooltip body from one key per line, or returns "" while tooltips are
## off. Every call site keeps its text; only the presentation is switched off.
static func tip(lines: Array) -> String:
	return "" if not TOOLTIPS_ENABLED else "\n".join(PackedStringArray(lines))

var active_theme: Theme = null
var active_theme_name: String = DEFAULT_THEME

## Emitted after a theme is applied, so live UI can react.
signal theme_changed(theme_name: String)

## True once a theme has actually been installed. Guards the no-op case:
## `SettingsManager.apply_settings()` runs on every slider tick, and reloading the
## resource plus re-walking the tree each time would be pure waste.
var _applied: bool = false


func _ready() -> void:
	_setup_font_fallbacks()
	# The project setting already provides the theme; we only track its name and
	# keep the reference handy for runtime switching.
	var res_path: String = THEMES.get(DEFAULT_THEME, "")
	if not res_path.is_empty() and ResourceLoader.exists(res_path):
		active_theme = load(res_path)
	active_theme_name = DEFAULT_THEME
	# Connected before Main.tscn is instanced, so every Control is caught as it
	# enters the tree instead of being missed by a one-shot walk.
	get_tree().node_added.connect(_on_node_added)


## Configures CJK and Korean font fallbacks so non-Latin scripts (Chinese, Japanese, Korean)
## render properly across macOS, Windows, and Linux without missing characters ("tofu").
func _setup_font_fallbacks() -> void:
	var cjk: SystemFont = load("res://assets/fonts/cjk_fallback.tres")
	var ja: SystemFont = load("res://assets/fonts/ja_fallback.tres")
	var ko: SystemFont = load("res://assets/fonts/ko_fallback.tres")
	var fallbacks: Array[Font] = []
	if cjk:
		fallbacks.append(cjk)
	if ja:
		fallbacks.append(ja)
	if ko:
		fallbacks.append(ko)

	var font_paths: Array[String] = [
		"res://assets/fonts/SpaceGrotesk-Bold.ttf",
		"res://assets/fonts/space_grotesk.ttf",
		"res://assets/fonts/CrimsonText-Bold.ttf",
		"res://assets/fonts/CrimsonText-Regular.ttf",
		"res://assets/fonts/m6x11.ttf",
	]
	for path: String in font_paths:
		if ResourceLoader.exists(path):
			var font: FontFile = load(path)
			if font:
				font.fallbacks = fallbacks


## Swaps the active theme at runtime. Unknown names fall back to the default.
func set_theme_by_name(theme_name: String) -> void:
	var resolved: String = theme_name if THEMES.has(theme_name) else DEFAULT_THEME
	if _applied and resolved == active_theme_name:
		return
	var res_path: String = THEMES[resolved]
	if not ResourceLoader.exists(res_path):
		push_warning("[ThemeManager] Tema sconosciuto: %s" % theme_name)
		return

	active_theme = load(res_path)
	active_theme_name = resolved
	_applied = true
	_install(active_theme)
	theme_changed.emit(resolved)
	print("[ThemeManager] Tema applicato: ", resolved)


## Restores the project's default theme (from ProjectSettings) to the live scene.
func reset_to_project_theme() -> void:
	active_theme = null
	active_theme_name = DEFAULT_THEME
	_applied = false
	_install(null)
	theme_changed.emit(DEFAULT_THEME)


func available_themes() -> PackedStringArray:
	var names := PackedStringArray()
	for key: String in THEMES.keys():
		names.append(key)
	return names


## Applies the theme to the whole live UI, or clears it (null) back to ProjectSettings.
##
## The theme is assigned to EVERY Control rather than to the root of each branch,
## on purpose:
##
##  1. A `Window.theme` does not reliably propagate to Controls in every Godot
##     build (see docs/ARCHITECTURE.md 5), and the UI here is not one Control
##     branch anyway: `SceneRouter` parents the current scene to `Main/SceneSlot`
##     and `OverlayManager` parents modals to `Main/OverlayLayer`, both
##     `CanvasLayer`s, so a Control added there has no themed Control ancestor.
##  2. Large parts of the UI are built at runtime and exist in no `.tscn` to
##     inherit from: modals, roster rows, chat lines, timeline slots, podium
##     rankings, OpponentSeat chips. Relying on inheritance leaves exactly those
##     unthemed.
##
## Since a Control with its own `theme` stops propagation to its children, the walk
## is depth-first and stamps children before parents: each assignment then only
## touches already-correct descendants instead of re-resolving the whole subtree.
func _install(theme: Theme) -> void:
	var window: Window = get_tree().root
	if window:
		window.theme = theme
	_retheme_descendants(window, theme)


func _retheme_descendants(node: Node, theme: Theme) -> void:
	var children: Array[Node] = node.get_children()
	for child: Node in children:
		if not (child is Window):
			_retheme_descendants(child, theme) # children first
	var control := node as Control
	if control == null or not control.has_meta(OWNED_META):
		return
	if control.theme != theme:
		control.theme = theme


## Fires for every node as it enters the tree, so a scene, a modal or any widget
## generated at runtime is themed the moment it is created. This is what keeps the
## invariant true without SceneRouter, OverlayManager or the widgets themselves
## having to know anything about themes.
func _on_node_added(node: Node) -> void:
	if active_theme == null or not node.is_inside_tree():
		return
	var control := node as Control
	if control == null or control.theme == active_theme:
		return # not a Control, or already carrying the active theme
	if control.theme != null and not control.has_meta(OWNED_META):
		return # the scene deliberately authored its own theme
	control.set_meta(OWNED_META, true)
	control.theme = active_theme
