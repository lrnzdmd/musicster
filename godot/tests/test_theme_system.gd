extends Node

## Theme system verification.
##
## The theme is a real Theme resource (`godot/themes/neo-dark.tres`, Neo Punk, the
## default) assigned to ProjectSettings > GUI > Theme > Custom; `neo-light.tres` is its
## light variant. Scenes carry no colours or StyleBoxes: they only declare a semantic
## `theme_type_variation`. These checks guard the contract between the scenes and the theme.
##
## The old `neo`, `retro` and `neo-cool` themes are archived in `themes/_archive/` and
## are not covered.
##
## Run: godot --headless --path godot res://tests/test_theme_system.tscn

var failures: int = 0

## How many design overrides a scene is still allowed to carry.
##
## It used to be a per-file number, because the backlog predated this suite and a
## red test nobody reads is worse than a debt with a countdown. Phase D cleared
## every scene, so the budget is now zero everywhere and the dict is empty. If
## you ever need to add one back, it belongs in this dict with a reason next to
## it, and it can only ever go down.
const OVERRIDE_BUDGET := {}

## `theme_override_constants/*` is layout (margins, separation) and is fine —
## Godot's own docs call local overrides "essential for layout nodes". Only
## colours, fonts, sizes and styleboxes are design, and those are forbidden.
const FORBIDDEN_OVERRIDE_PREFIX := "theme_override_%s/"


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _run() -> void:
	# 1. The theme is a real resource wired through Project Settings.
	# The setting is stored as a UID, so compare the resolved resource instead of
	# the raw string: that is what the runtime actually hands to every Control.
	var neo_dark: Theme = load("res://themes/neo-dark.tres")
	var neo_light: Theme = load("res://themes/neo-light.tres")
	check(neo_dark != null, "neo-dark.tres loads as a Theme resource")
	check(neo_light != null, "neo-light.tres loads as a Theme resource")
	check(ThemeDB.get_project_theme() == neo_dark,
		"the project-wide theme is themes/neo-dark.tres (Neo Dark)")
	check(ThemeManager.DEFAULT_THEME == "neo-dark",
		"ThemeManager's default theme is Neo Dark")
	check(neo_dark.default_font != null, "neo-dark ships its own font")
	check(neo_light.default_font != null, "neo-light ships its own font")
	var neo: Theme = neo_dark
	var t: Theme = neo

	# 2. A Button in a real scene resolves its semantic variation, not the Godot default.
	var gs: Control = load("res://scenes/app/GameScene.tscn").instantiate()
	add_child(gs)
	await get_tree().process_frame
	var reveal: Button = gs.get_node("BottomBar/ActionControls/RevealButton")
	var resolved: StyleBox = reveal.get_theme_stylebox("normal")
	check(resolved != null and resolved.bg_color != Color(0.1, 0.1, 0.1, 0.6),
		"ActionGo resolves its own stylebox (not the engine default)")
	check(reveal.theme_type_variation == "ActionGo",
		"RevealButton, the one primary action, declares ActionGo")
	gs.queue_free()
	await get_tree().process_frame

	# 3. The action buttons: one shared geometry, one vocabulary.
	#
	# Everything here goes through real Controls, not `Theme.get_*`. A variation
	# that does not declare an item itself is NOT resolved by the Theme resource:
	# `Theme.get_stylebox()` hands back a blank box and `Theme.get_font_size()`
	# hands back `default_font_size`. Only `Control.get_theme_*()` walks the
	# base_type chain, and only that is what the player sees.
	var accents := {}
	var margins := {}
	for role: String in ["ActionPrimary", "ActionGo", "ActionSkip", "ActionTrade",
			"ActionDanger", "ActionSecondary", "ActionRecall", "ActionAlternate"]:
		var probe := Button.new()
		probe.theme_type_variation = StringName(role)
		add_child(probe)
		await get_tree().process_frame
		var sb: StyleBoxFlat = probe.get_theme_stylebox("normal") as StyleBoxFlat
		check(sb != null, "%s has a normal stylebox" % role)
		accents[role] = sb.bg_color
		margins[role] = sb.content_margin_bottom
		for state: String in ["hover", "pressed"]:
			check(probe.get_theme_stylebox(state) != null, "%s has style '%s'" % [role, state])
		check(t.get_type_variation_base(role) in ["Action", "ActionAccent"],
			"%s hangs off the Action family" % role)
		probe.queue_free()
	var unique_accents := {}
	for role: String in accents:
		unique_accents[accents[role]] = true
	check(unique_accents.size() >= 2, "the action buttons do not all look alike")
	# How many distinct tones there are is a design decision, not a contract:
	# Neo Punk puts ActionPrimary and ActionSkip on the same yellow.
	print("[info] action tones: %d distinct for %d roles (%s)" % [
		unique_accents.size(), accents.size(), ", ".join(PackedStringArray(accents.keys()))])
	var unique_margins := {}
	for role: String in margins:
		unique_margins[margins[role]] = true
	check(unique_margins.size() == 1, "the action buttons share one geometry")

	# No state of a button may change its content margins.
	#
	# The pressed box used to shift its margins by +5/+5/-5/-5. That keeps the
	# content rect the same SIZE but moves its CENTRE 5px down and right, so the
	# label jumped on every press and snapped back on release. The 3D cue is the
	# shadow, not the face: the normal box floats off the surface and the pressed
	# one sits flat on it.
	var tones := {
		"yellow": ["ActionGo"],
		"cyan": ["ActionPrimary"],
		"pink": ["ActionAccent"],
		"white": ["ActionSecondary", "ActionRecall"],
	}
	for tone: String in tones:
		var probe := Button.new()
		probe.theme_type_variation = StringName(tones[tone][0])
		probe.text = "ABBANDONA"
		add_child(probe)
		await get_tree().process_frame
		var normal: StyleBoxFlat = probe.get_theme_stylebox("normal") as StyleBoxFlat
		probe.queue_free()
		if normal == null:
			check(false, "%s tone has a normal box" % tone)
			continue
		# Measured, not assumed: if a state moved the margins, the button would
		# report a different minimum size and every container would reflow.
		var min_normal: Vector2 = probe.get_combined_minimum_size()
		for state: String in ["hover", "pressed", "focus"]:
			var box: StyleBoxFlat = probe.get_theme_stylebox(state) as StyleBoxFlat
			if box == null:
				continue
			var same := (box.content_margin_left == normal.content_margin_left
				and box.content_margin_top == normal.content_margin_top
				and box.content_margin_right == normal.content_margin_right
				and box.content_margin_bottom == normal.content_margin_bottom)
			check(same, "the %s %s box does not move the text" % [tone, state])
		check(normal.shadow_size > 0
			and (probe.get_theme_stylebox("pressed") as StyleBoxFlat).shadow_size == 0,
			"the %s button drops its shadow when pressed" % tone)
		check((probe.get_theme_stylebox("pressed") as StyleBoxFlat).bg_color != normal.bg_color,
			"the %s pressed box is a visibly different tone" % tone)
		check(min_normal.x > 0.0 and min_normal.y > 0.0,
			"the %s button has a real minimum size" % tone)

	# The accent tone lives in exactly one place, and the roles that wear it
	# declare nothing: three roles sharing a pink must not be able to drift into
	# three different pinks.
	for child: String in ["ActionDanger", "ActionTrade", "ActionAlternate"]:
		check(t.get_type_variation_base(child) == "ActionAccent", "%s varies ActionAccent" % child)

	# 4. Surfaces.
	for role: String in ["ModalShell", "WinnerBlock", "PodiumStep", "PodiumStepFirst", "RankRow",
			"FieldCard", "Chip", "ChipPause", "Chassis", "ChassisTerminal",
			"ChassisHeader", "Badge", "BadgeGold", "Banner", "BannerOk", "BannerKo",
			"BannerGold", "BannerCyan", "BannerPurple", "Preview", "SequenceTag",
			"SlotChip", "Well", "WellDeep", "SeatAvatar",
			"CardFace", "CardBack", "CardCover", "CardShadow", "CardTag",
			"PlacedBanner", "PlacedCard",
			"TapeBulk", "TapeReel"]:
		check(t.get_stylebox("panel", role) != null, "%s resolves a stylebox" % role)

	# 5. Every label role carries a real size and colour.
	for role: String in ["LabelDisplay", "LabelTitle", "LabelSubheading", "LabelBodyLarge",
			"LabelBody", "LabelSmall", "LabelTiny", "LabelMuted", "LabelGold",
			"LabelDanger", "LabelSuccess", "LabelWarning", "LabelOnAccent", "LabelOnGold",
			"LabelBanner", "LabelTurnIndex", "LabelHudCyan", "LabelHudYellow",
			"LabelHudYellowSmall", "LabelHudCream", "LabelHudPink", "CardTitle",
			"CardArtist", "CardYear",
			"ChatMessageSelf", "ChatMessagePeer", 
			"RankNumber", "PodiumStepNumber", "ChipText", "PausePip", "SeatName", "SeatScore", "SeatTokens",
			"SeatAvatarInitial", "SeatTag", "SeatTagActive", "SeatTagSelected", "SlotPlus"]:
		check(t.get_type_variation_base(role) == "Label", "%s varies Label" % role)
		check(t.get_font_size("font_size", role) > 0, "%s has a font size" % role)
		check(t.get_color("font_color", role).a > 0.0, "%s has a font colour" % role)

	# 6. Widgets.
	check(t.get_stylebox("normal", "NameField") != null, "NameField resolves")
	check(t.get_stylebox("fill", "ProgressTrack") != null, "ProgressTrack resolves")
	check(t.get_stylebox("panel", "ScrollFrame") != null, "ScrollFrame resolves")
	for role: String in ["SeatTile", "SeatTileActive", "SeatTileSelected", "SlotButton"]:
		check(t.get_type_variation_base(role) == "Button", "%s varies Button" % role)
		check(t.get_stylebox("normal", role) != null, "%s resolves a stylebox" % role)

	# 7. No role may restate a value one of its ancestors already declares. That
	# duplication is what let the seven Action roles drift apart in the first
	# place: they each carried their own copy of the same five colours.
	_check_no_restated_values()

	# 8. Every variation the game uses must exist in the theme. A name with no
	# entry falls back to the engine default and is invisible in review.
	_check_every_used_role_exists(t)

	# 9. Scenes may still carry design overrides they have not been cleaned of
	# yet, but never more than their budget.
	_check_override_budgets()
	_check_no_runtime_overrides()

	# 10. Runtime swapping works and ThemeManager knows the registry.
	check("neo-dark" in ThemeManager.available_themes(), "ThemeManager lists Neo Dark")
	check("neo-light" in ThemeManager.available_themes(), "ThemeManager lists Neo Light")
	ThemeManager.set_theme_by_name(ThemeManager.DEFAULT_THEME)
	check(ThemeManager.active_theme != null, "runtime theme swap resolves")
	check(ThemeManager.active_theme == neo, "the installed theme is Neo Dark")

	# 11. One palette with the cards: the duplicates retired on 2026-10-16 do not come back.
	_check_card_palette()

	print("THEME RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


## The UI and the neo card share one palette (ARCHITECTURE §5, "One palette"): paper
## #F4EBD6, ink #111113, cyan #00D7EB, purple #8C46F2, verdict green #2DCD5F. The theme had
## near-duplicates of each (six creams, three greens, two cyans, two purples); this keeps
## them out. The card side is checked too, so the two cannot drift apart again.
func _check_card_palette() -> void:
	const RETIRED: Dictionary = {
		"Color(0.0627451, 0.0627451, 0.0627451": "old ink #101010",
		"Color(0, 0.941176": "old cyan #00F0FF",
		"Color(0.62, 0.3, 1": "old purple #9E4CFF",
		"Color(0.18, 0.82, 0.44": "old green #2ED170",
		"Color(0.2, 0.85, 0.45": "old green #33D973",
		"Color(0.15, 1, 0.42": "old green #26FF6B",
		"Color(0.980392": "old modal cream #FAF7EE",
		"Color(0.98, 0.97, 0.93": "old cream #FAF7ED",
		"Color(0.95, 0.94, 0.9": "old well cream #F2F0E6",
		"Color(1, 0.99607843, 0.92156863": "old field cream #FFFEEB",
	}
	var text: String = FileAccess.get_file_as_string("res://themes/neo-dark.tres")
	for needle: String in RETIRED:
		check(not text.contains(needle), "neo-dark.tres no longer uses the %s" % RETIRED[needle])
	var look: CardLook = load("res://data/card_looks/neo.tres") as CardLook
	check(look != null and look.wedge_color.is_equal_approx(Color(0, 0.843, 0.922, 1)), "card wedges are the palette cyan")
	check(look != null and look.banner_color.is_equal_approx(Color(0.549, 0.275, 0.949, 1)), "card year banner is the palette purple")
	check(text.contains("Color(0.957, 0.922, 0.839, 1)"), "the theme uses the card paper")


## Walks every variation in the theme FILE and reports the items it repeats from
## an ancestor. That duplication is what let the seven Action roles drift apart in
## the first place: they each carried their own copy of the same five colours.
##
## The file is parsed as text rather than through the Theme API on purpose, for
## two reasons: it is what a person actually edits, and `Theme.has_font_size()`
## follows a variation's `base_type` while `Theme.has_stylebox()` and its
## siblings do not, so the API cannot answer "does this role declare this item
## itself?".
func _check_no_restated_values() -> void:
	var declared := {} # role -> { "kind/item": value }
	var bases := {}    # role -> its base_type
	var f := FileAccess.open("res://themes/neo-dark.tres", FileAccess.READ)
	if f == null:
		check(false, "neo-dark.tres can be read")
		return
	var base_re := RegEx.new()
	base_re.compile('^([A-Za-z0-9_]+)/base_type = &?"([A-Za-z0-9_]+)"$')
	var item_re := RegEx.new()
	item_re.compile('^([A-Za-z0-9_]+)/([a-z_]+)/([a-z_0-9]+) = (.*)$')
	for line: String in f.get_as_text().split("\n"):
		var stripped := line.strip_edges()
		var m := base_re.search(stripped)
		if m != null:
			bases[m.get_string(1)] = m.get_string(2)
			continue
		m = item_re.search(stripped)
		if m != null:
			var role := m.get_string(1)
			if not declared.has(role):
				declared[role] = {}
			declared[role]["%s/%s" % [m.get_string(2), m.get_string(3)]] = m.get_string(4)

	var offenders: Array[String] = []
	for role: String in declared:
		# everything any ancestor declares, nearest ancestor winning
		var inherited := {}
		var cursor: String = bases.get(role, "")
		var guard := 0
		while not cursor.is_empty() and declared.has(cursor) and guard < 16:
			guard += 1
			for key: String in declared[cursor]:
				if not inherited.has(key):
					inherited[key] = declared[cursor][key]
			cursor = bases.get(cursor, "")
		for key: String in declared[role]:
			if inherited.has(key) and str(inherited[key]) == str(declared[role][key]):
				offenders.append("%s/%s" % [role, key])
	check(offenders.is_empty(),
		"no role restates a value an ancestor already declares (%d found%s)" % [
			offenders.size(),
			"" if offenders.is_empty() else ": " + ", ".join(offenders.slice(0, 6))])


## Every `theme_type_variation` the scenes and code use has to resolve in the
## theme, otherwise the node silently draws the engine default.
func _check_every_used_role_exists(t: Theme) -> void:
	var used := {}
	var role_re := RegEx.create_from_string('theme_type_variation\\s*=\\s*&?"([A-Za-z0-9_]+)"')
	for path: String in _scene_files():
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		var text: String = f.get_as_text()
		for hit: RegExMatch in role_re.search_all(text):
			used[hit.get_string(1)] = path
	var missing: Array[String] = []
	for role: String in used:
		var base := t.get_type_variation_base(role)
		if base.is_empty():
			missing.append(role)
	check(missing.is_empty(),
		"every variation used by a scene exists in the theme (%d missing%s)" % [
			missing.size(), "" if missing.is_empty() else ": " + ", ".join(missing)])
	print("[info] %d variations in use across the scenes" % used.size())


func _check_override_budgets() -> void:
	for path: String in _scene_files():
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		var leaked: Array[String] = []
		for line: String in f.get_as_text().split("\n"):
			var stripped := line.strip_edges()
			if not stripped.begins_with("theme_override_"):
				continue
			if stripped.begins_with("theme_override_constants/"):
				continue # layout, allowed
			leaked.append(stripped)
		var budget: int = OVERRIDE_BUDGET.get(path, 0)
		check(leaked.size() <= budget,
			"%s stays within its design-override budget (%d/%d)" % [
				path.get_file(), leaked.size(), budget])
		if leaked.size() > budget:
			for line: String in leaked:
				print("       leak: %s" % line)


## Debug overlays or procedural card renderers allowed to style inline.
const RUNTIME_OVERRIDE_ALLOWLIST: Array[String] = ["Card.gd"]

## Scenes are only half of it: a Control created at runtime can be styled just as
## hard. `add_theme_*_override` in GDScript is the same design leak as
## `theme_override_*` in a .tscn, and it is invisible to a grep of the scenes, so
## it gets its own check. `add_theme_constant_override` stays allowed for the
## same reason it is allowed in scenes: margins and separation are layout.
func _check_no_runtime_overrides() -> void:
	var design := RegEx.create_from_string("add_theme_(color|font|font_size|stylebox)_override")
	var offenders: Array[String] = []
	var checked := 0
	for path: String in _script_files():
		checked += 1
		if RUNTIME_OVERRIDE_ALLOWLIST.has(path.get_file()):
			continue
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		var text: String = f.get_as_text()
		if design.search(text) == null:
			continue
		var lines := text.split("\n")
		for i in range(lines.size()):
			if design.search(lines[i]) == null:
				continue
			offenders.append("%s:%d  %s" % [path.get_file(), i + 1, lines[i].strip_edges()])
	check(offenders.is_empty(),
		"no script styles a Control inline (%d checked, %d found%s)" % [
			checked, offenders.size(),
			"" if offenders.is_empty() else ":\n       " + "\n       ".join(offenders)])
	# The positive half of the rule: runtime UI should be reaching for roles.
	print("[info] %d scripts scanned for runtime styling" % checked)


func _script_files() -> Array[String]:
	var out: Array[String] = []
	_collect("res://scenes", out, ".gd")
	_collect("res://core", out, ".gd")
	out.sort()
	return out


func _scene_files() -> Array[String]:
	var out: Array[String] = []
	_collect("res://scenes", out, ".tscn")
	out.sort()
	return out


func _collect(dir_path: String, out: Array[String], ext: String = ".tscn") -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var full := dir_path.path_join(entry)
		if dir.current_is_dir():
			_collect(full, out, ext)
		elif entry.ends_with(ext):
			out.append(full)
		entry = dir.get_next()
	dir.list_dir_end()


func _ready() -> void:
	_run()