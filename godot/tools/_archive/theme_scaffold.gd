extends Node

## DEV TOOL — scaffolds a starter Theme resource from a palette of design tokens.
##
## This is NOT the source of truth for the game's look: `godot/themes/neo-dark.tres`
## (default) and `neo-light.tres` are normal, hand-editable Theme resources. This tool only exists to bootstrap a
## NEW theme (e.g. `neon.tres`) with the same set of semantic roles, so a designer
## does not have to hand-write ~60 StyleBoxes from scratch.
##
## It never overwrites an existing theme file.
##
## Run: godot --headless --path godot res://tools/theme_scaffold.tscn
## Output path comes from the SCAFFOLD_OUT environment variable.

const OUT_PATH := "res://themes/scaffold.tres"

# --- Design tokens (starter look) -------------------------------------------
# The scenes previously spelled the same gold five different ways; unified here.

const GOLD := Color(0.97, 0.75, 0.2)
const DANGER := Color(0.88, 0.2, 0.28)
const SUCCESS := Color(0.18, 0.68, 0.36)
const INFO := Color(0.0, 0.58, 0.88)
const WARNING := Color(0.843, 0.431, 0.098)

const SURFACE := Color(0.09, 0.11, 0.15, 0.96)
const SURFACE_ALT := Color(0.12, 0.14, 0.17, 0.94)
const SURFACE_DEEP := Color(0.04, 0.05, 0.07, 1.0)
const SURFACE_GLASS := Color(0.13, 0.16, 0.22, 0.85)
const SURFACE_TERMINAL := Color(0.06, 0.08, 0.07, 0.94)
const SURFACE_CHASSIS := Color(0.12, 0.13, 0.16, 0.95)

const BORDER := Color(0.28, 0.32, 0.38)
const BORDER_STRONG := Color(0.24, 0.27, 0.33)
const BORDER_DARK := Color(0.18, 0.2, 0.25)

const TEXT := Color(0.95, 0.97, 1.0)
const TEXT_ON_ACCENT := Color(1, 1, 1)
const TEXT_MUTED := Color(0.6, 0.65, 0.72)
const TEXT_DISABLED := Color(0.65, 0.68, 0.72, 0.75)
const SHADOW := Color(0, 0, 0, 0.85)
const DISABLED_BG := Color(0.16, 0.18, 0.22, 0.85)
const DISABLED_BORDER := Color(0.1, 0.12, 0.16, 0.9)

const RADIUS := 8
const RADIUS_PANEL := 12
const RADIUS_PILL := 16

const FONT_TINY := 11
const FONT_SMALL := 15
const FONT_BODY := 18
const FONT_BODY_LARGE := 20
const FONT_SUBHEADING := 24
const FONT_HEADING := 28
const FONT_TITLE := 36
const FONT_DISPLAY := 110
const FONT_TURN := 26

const FONT_PATH := "res://assets/fonts/m6x11.ttf"


func _ready() -> void:
	var out: String = OS.get_environment("SCAFFOLD_OUT")
	if out.is_empty():
		out = OUT_PATH
	if FileAccess.file_exists(out):
		print("[scaffold] '%s' already exists — refusing to overwrite." % out)
		get_tree().quit(1)
		return

	var theme := Theme.new()
	theme.default_font = load(FONT_PATH)
	_build_buttons(theme)
	_build_labels(theme)
	_build_panels(theme)
	_build_widgets(theme)

	var err := ResourceSaver.save(theme, out)
	if err != OK:
		print("[scaffold] save failed: %d" % err)
		get_tree().quit(1)
		return
	print("[scaffold] wrote %s" % out)
	get_tree().quit(0)


# --- Buttons -----------------------------------------------------------------

func accent_for(role: String) -> Color:
	match role:
		"ActionGuess": return INFO
		"ActionSkip": return DANGER
		"ActionTrade": return SUCCESS
		"ActionRecall": return WARNING
		"ActionPrimary": return DANGER
		"ActionDanger": return DANGER
		_: return BORDER


func _build_buttons(t: Theme) -> void:
	# Beveled family: the in-game action row. Identical geometry by construction,
	# only the accent differs, so the four buttons can never drift apart again.
	for role in ["ActionGuess", "ActionSkip", "ActionTrade", "ActionRecall"]:
		var accent := accent_for(role)
		t.set_type_variation(role, "Button")
		t.set_stylebox("normal", role, _bevel(accent, 1.0))
		t.set_stylebox("hover", role, _bevel(accent, 1.14))
		t.set_stylebox("pressed", role, _bevel(accent, 0.82))
		t.set_stylebox("disabled", role, _bevel(accent, 0.0))
		t.set_stylebox("focus", role, _focus_ring())
		_button_text(t, role, FONT_BODY)

	# Flat family: menus and modals.
	for role in ["ActionPrimary", "ActionSecondary", "ActionDanger"]:
		var accent := accent_for(role)
		# The destructive confirm reads heavier: no drop shadow, thicker border.
		var destructive: bool = role == "ActionDanger"
		var base_bg: Color = SURFACE_ALT if role == "ActionSecondary" else accent
		t.set_type_variation(role, "Button")
		t.set_stylebox("normal", role, _flat(base_bg, accent.darkened(0.4), 3 if destructive else 2, not destructive))
		t.set_stylebox("hover", role, _flat(accent.lightened(0.12) if not destructive else base_bg, accent, 3 if destructive else 2, not destructive))
		t.set_stylebox("pressed", role, _flat(accent.darkened(0.18) if not destructive else base_bg, accent.darkened(0.5), 2, false))
		t.set_stylebox("disabled", role, _flat(DISABLED_BG, DISABLED_BORDER, 1, false))
		t.set_stylebox("focus", role, _flat(accent, GOLD, 3, false))
		_button_text(t, role, FONT_BODY)

	# Opponent seats: quiet tiles that only light up on hover / when it is your turn.
	# Quiz choices inherit the menu family and retain its light text/shadow.
	t.set_type_variation("MusicQuizChoice", "ActionSecondary")
	t.set_font_size("font_size", "MusicQuizChoice", 14)
	t.set_type_variation("MusicQuizChoiceSelected", "MusicQuizChoice")
	t.set_stylebox("disabled", "MusicQuizChoiceSelected", _flat(GOLD, BORDER_DARK, 2, true))
	t.set_type_variation("MusicQuizContinue", "MusicQuizChoice")
	t.set_type_variation("MusicabandaPower", "MusicQuizChoice")
	for state: String in ["normal", "hover", "pressed"]:
		t.set_stylebox(state, "MusicabandaPower", _flat(DANGER, BORDER_DARK, 2, true))
	for state: String in ["normal", "hover", "pressed"]:
		t.set_stylebox(state, "MusicQuizContinue", _flat(GOLD, BORDER_DARK, 2, true))

	t.set_type_variation("SeatTile", "Button")
	t.set_stylebox("normal", "SeatTile", _flat(Color(0.12, 0.14, 0.16, 0.9), BORDER, 2, false))
	t.set_stylebox("hover", "SeatTile", _flat(Color(0.18, 0.22, 0.26, 0.95), GOLD, 2, false))
	t.set_stylebox("pressed", "SeatTile", _flat(Color(0.18, 0.22, 0.26, 0.95), GOLD, 2, false))
	t.set_stylebox("disabled", "SeatTile", _flat(Color(0.12, 0.14, 0.16, 0.9), BORDER, 2, false))
	t.set_stylebox("focus", "SeatTile", _focus_ring())
	_button_text(t, "SeatTile", FONT_BODY)


func _button_text(t: Theme, role: String, font_size: int) -> void:
	# Balatro bevels need high-contrast light text with a solid drop shadow.
	t.set_color("font_color", role, TEXT_ON_ACCENT)
	t.set_color("font_hover_color", role, TEXT_ON_ACCENT)
	t.set_color("font_pressed_color", role, TEXT_ON_ACCENT.lightened(0.1))
	t.set_color("font_focus_color", role, TEXT_ON_ACCENT)
	t.set_color("font_disabled_color", role, TEXT_DISABLED)
	t.set_color("font_shadow_color", role, SHADOW)
	t.set_color("font_outline_color", role, Color(0, 0, 0, 0.4))
	t.set_constant("shadow_offset_x", role, 2)
	t.set_constant("shadow_offset_y", role, 3)
	t.set_constant("outline_size", role, 2)
	t.set_font_size("font_size", role, font_size)


## intensity: 1 normal, >1 hover, <1 pressed, 0 disabled.
func _bevel(accent: Color, intensity: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var bottom := 6
	var top := 2
	var m_top := 10.0
	var m_bottom := 14.0
	var sh_size := 4
	var sh_y := 3.0
	var sh_a := 0.4

	if is_zero_approx(intensity):
		sb.bg_color = DISABLED_BG
		sb.border_color = DISABLED_BORDER
		bottom = 4; m_top = 11.0; m_bottom = 11.0; sh_size = 0
	elif intensity > 1.0:
		sb.bg_color = accent.lightened(intensity - 1.0)
		sb.border_color = accent.darkened(0.26)
		bottom = 7; m_top = 8.0; m_bottom = 16.0; sh_size = 6; sh_y = 4.0; sh_a = 0.5
	elif intensity < 1.0:
		sb.bg_color = accent.darkened(1.0 - intensity)
		sb.border_color = accent.darkened(0.5)
		top = 5; bottom = 2; m_top = 14.0; m_bottom = 10.0; sh_size = 2; sh_y = 1.0; sh_a = 0.25
	else:
		sb.bg_color = accent
		sb.border_color = accent.darkened(0.4)

	sb.set_border_width_all(2)
	sb.border_width_top = top
	sb.border_width_bottom = bottom
	sb.set_corner_radius_all(RADIUS)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = m_top
	sb.content_margin_bottom = m_bottom
	if sh_size > 0:
		sb.shadow_color = Color(0, 0, 0, sh_a)
		sb.shadow_size = sh_size
		sb.shadow_offset = Vector2(0, sh_y)
	return sb


func _flat(bg: Color, border: Color, border_width: int, shadow: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 16.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.35)
		sb.shadow_size = 6
		sb.shadow_offset = Vector2(0, 3)
	return sb


func _focus_ring() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = Color(1, 1, 1, 0.75)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(RADIUS)
	return sb


# --- Labels ------------------------------------------------------------------

func _build_labels(t: Theme) -> void:
	# Closed type scale: nothing else is allowed to invent a font size.
	var scale := {
		"LabelDisplay": [FONT_DISPLAY, GOLD, 3],
		"LabelTitle": [FONT_TITLE, TEXT, 2],
		"LabelHeading": [FONT_HEADING, TEXT, 2],
		"LabelSubheading": [FONT_SUBHEADING, TEXT, 2],
		"LabelBodyLarge": [FONT_BODY_LARGE, TEXT, 2],
		"LabelBody": [FONT_BODY, TEXT, 1],
		"LabelSmall": [FONT_SMALL, TEXT, 1],
		"LabelTiny": [FONT_TINY, TEXT_MUTED, 1],
		"LabelMuted": [FONT_BODY, TEXT_MUTED, 1],
		"LabelTurnIndex": [FONT_TURN, GOLD, 2],
		"LabelWarning": [FONT_BODY, WARNING, 2],
		"LabelGold": [FONT_BODY, GOLD, 2],
		"LabelDanger": [FONT_BODY, DANGER, 2],
		"LabelSuccess": [FONT_BODY, SUCCESS, 2],
		"LabelInfo": [FONT_BODY, INFO, 2],
		"LabelOnAccent": [FONT_BODY, TEXT_ON_ACCENT, 1],
	}
	for role: String in scale:
		var spec: Array = scale[role]
		t.set_type_variation(role, "Label")
		t.set_font_size("font_size", role, int(spec[0]))
		t.set_color("font_color", role, spec[1])
		t.set_color("font_shadow_color", role, SHADOW)
		t.set_color("font_outline_color", role, Color(0, 0, 0, 0.4))
		t.set_constant("shadow_offset_x", role, int(spec[2]))
		t.set_constant("shadow_offset_y", role, int(spec[2]))
		t.set_constant("outline_size", role, 2)
	t.set_type_variation("MusicabandaPointsOk", "LabelDisplay")
	t.set_color("font_color", "MusicabandaPointsOk", Color(0.15, 1, 0.42, 1))
	t.set_font_size("font_size", "MusicabandaPointsOk", 56)
	t.set_type_variation("MusicabandaPointsKo", "MusicabandaPointsOk")
	t.set_color("font_color", "MusicabandaPointsKo", Color(1, 0.12, 0.18, 1))


# --- Panels ------------------------------------------------------------------

func _build_panels(t: Theme) -> void:
	t.set_type_variation("MusicabandaFlashOk", "Panel")
	t.set_stylebox("panel", "MusicabandaFlashOk", _feedback_ring(Color(0.15, 1, 0.42, 1)))
	t.set_type_variation("MusicabandaFlashKo", "MusicabandaFlashOk")
	t.set_stylebox("panel", "MusicabandaFlashKo", _feedback_ring(Color(1, 0.12, 0.18, 1)))
	# One modal box for all seven overlays (they were seven copies of the same style).
	t.set_type_variation("ModalShell", "PanelContainer")
	t.set_stylebox("panel", "ModalShell", _well(SURFACE, GOLD, RADIUS_PANEL, 2))
	t.set_type_variation("ModalShellDanger", "PanelContainer")
	t.set_stylebox("panel", "ModalShellDanger", _well(SURFACE, DANGER, RADIUS_PANEL, 3))

	# Device bodies.
	t.set_type_variation("Chassis", "PanelContainer")
	t.set_stylebox("panel", "Chassis", _well(SURFACE_CHASSIS, BORDER_STRONG, 10, 4))
	t.set_type_variation("ChassisTerminal", "PanelContainer")
	t.set_stylebox("panel", "ChassisTerminal", _well(SURFACE_TERMINAL, SUCCESS.darkened(0.45), 8, 2))
	t.set_type_variation("ChassisHeader", "Panel")
	t.set_stylebox("panel", "ChassisHeader", _well(Color(0.1, 0.16, 0.12, 1), SUCCESS.darkened(0.45), 6, 2))

	# Recessed surfaces: every "well" of the cassette deck shares one role.
	t.set_type_variation("Well", "PanelContainer")
	t.set_stylebox("panel", "Well", _well(Color(0.07, 0.08, 0.1, 1), BORDER_DARK, 8, 2))
	t.set_type_variation("WellDeep", "PanelContainer")
	t.set_stylebox("panel", "WellDeep", _well(SURFACE_DEEP, BORDER_DARK, 4, 2))

	# Small informational surfaces.
	t.set_type_variation("Chip", "PanelContainer")
	t.set_stylebox("panel", "Chip", _well(SURFACE_ALT, BORDER, 6, 2))
	t.set_type_variation("Badge", "PanelContainer")
	t.set_stylebox("panel", "Badge", _pill(SURFACE_ALT, INFO.darkened(0.4)))
	t.set_type_variation("BadgeGold", "PanelContainer")
	t.set_stylebox("panel", "BadgeGold", _pill(GOLD, GOLD.darkened(0.4)))
	t.set_type_variation("Banner", "PanelContainer")
	t.set_stylebox("panel", "Banner", _well(SURFACE, GOLD, RADIUS_PANEL, 3))
	t.set_type_variation("InnerPanel", "PanelContainer")
	t.set_stylebox("panel", "InnerPanel", _well(SURFACE_GLASS, Color(0, 0, 0, 0), 6, 0))
	t.set_type_variation("Preview", "PanelContainer")
	t.set_stylebox("panel", "Preview", _well(SURFACE_GLASS, BORDER, 8, 1))
	t.set_type_variation("BetBadge", "PanelContainer")
	t.set_stylebox("panel", "BetBadge", _well(DANGER, GOLD.lightened(0.2), 4, 1))
	t.set_type_variation("SequenceTag", "PanelContainer")
	t.set_stylebox("panel", "SequenceTag", _well(GOLD, Color(0, 0, 0, 0), 8, 0))
	t.set_type_variation("SlotChip", "PanelContainer")
	t.set_stylebox("panel", "SlotChip", _well(DANGER, GOLD, 28, 3))

	# Transparent box carrying a single coloured underline: turn indicator, card rim.
	t.set_type_variation("AccentUnderline", "Panel")
	t.set_stylebox("panel", "AccentUnderline", _underline(GOLD, 8))

	t.set_type_variation("Led", "Panel")
	t.set_stylebox("panel", "Led", _well(Color(1, 1, 1, 1), Color(0, 0, 0, 0), 1, 0))


func _feedback_ring(accent: Color) -> StyleBoxFlat:
	var ring: StyleBoxFlat = _well(Color.TRANSPARENT, accent, 10, 5)
	ring.draw_center = false
	ring.shadow_color = Color(accent, 0.5)
	ring.shadow_size = 14
	return ring

func _well(bg: Color, border: Color, radius: int, border_width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border_width > 0 and border.a > 0.0:
		sb.set_border_width_all(border_width)
		sb.border_color = border
	return sb


func _underline(accent: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0)
	sb.set_corner_radius_all(radius)
	sb.border_width_bottom = 3
	sb.border_color = accent
	return sb


func _pill(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := _well(bg, border, RADIUS_PILL, 2)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	return sb


# --- Widgets -----------------------------------------------------------------

func _build_widgets(t: Theme) -> void:
	t.set_type_variation("NameField", "LineEdit")
	t.set_stylebox("normal", "NameField", _well(Color(0.05, 0.06, 0.09, 0.95), BORDER, 6, 1))
	t.set_stylebox("focus", "NameField", _well(Color(0.07, 0.08, 0.12, 0.95), GOLD, 6, 2))
	t.set_color("font_color", "NameField", TEXT)
	t.set_color("font_selected_color", "NameField", TEXT)
	t.set_color("selection_color", "NameField", INFO.darkened(0.3))
	t.set_color("caret_color", "NameField", GOLD)
	t.set_font_size("font_size", "NameField", FONT_BODY)
	t.set_type_variation("NameFieldVerdict", "NameField")
	t.set_color("font_uneditable_color", "NameFieldVerdict", TEXT)
	t.set_stylebox("read_only", "NameFieldVerdict", t.get_stylebox("normal", "NameField"))

	t.set_type_variation("ProgressTrack", "ProgressBar")
	t.set_stylebox("background", "ProgressTrack", _well(Color(0.08, 0.09, 0.11, 1), Color(0, 0, 0, 0), 3, 0))
	t.set_stylebox("fill", "ProgressTrack", _well(GOLD, Color(0, 0, 0, 0), 3, 0))

	t.set_type_variation("ScrollFrame", "ScrollContainer")
	t.set_stylebox("panel", "ScrollFrame", _well(Color(0.06, 0.08, 0.11, 0.75), BORDER_DARK, 8, 1))
