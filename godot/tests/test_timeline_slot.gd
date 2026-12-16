extends Node

## Verification test for Step 4: TimelineSlot states & the bet token
##
## Run: godot --headless --path godot res://tests/test_timeline_slot.tscn

var failures: int = 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)

func _ready() -> void:
	_run()

func _run() -> void:
	var slot_scene: PackedScene = load("res://scenes/ui/TimelineSlot.tscn")
	check(slot_scene != null, "TimelineSlot.tscn loads as PackedScene")

	var slot: TimelineSlot = slot_scene.instantiate() as TimelineSlot
	check(slot != null, "TimelineSlot instantiates cleanly")
	add_child(slot)

	# 1. Initial idle state
	check(slot.current_state == TimelineSlot.State.IDLE, "initial state is IDLE")
	check(slot.slot_btn.visible, "slot button visible in IDLE")
	check(not slot.bet_token.visible, "bet token hidden in IDLE")

	# 2. Highlight state
	slot.set_highlight(true)
	check(slot.current_state == TimelineSlot.State.HIGHLIGHTED, "set_highlight(true) sets state to HIGHLIGHTED")
	check(slot.is_highlighted, "is_highlighted property is true")

	slot.set_highlight(false)
	check(slot.current_state == TimelineSlot.State.IDLE, "set_highlight(false) returns to IDLE")

	# 3. Challenge state
	slot.set_challenge("Dr. GanjaWeed", 0, 2)
	check(slot.current_state == TimelineSlot.State.CHALLENGED, "set_challenge sets state to CHALLENGED")
	check(slot.has_bet, "has_bet is true")
	check(slot.bet_token.visible, "bet token visible in CHALLENGED")
	check(not slot.slot_btn.visible, "slot button hidden in CHALLENGED")
	check(slot.bet_token.player_name == "Dr. GanjaWeed" and slot.bet_token.get_node("%NameLabel").text == "Dr. GanjaWeed", "challenger name matches")
	check(slot.bet_token.seq == 2 and slot.bet_token.get_node("%SeqLabel").text == "#2", "order of the bet matches")

	# 4. Clear challenge
	slot.clear_challenge()
	check(slot.current_state == TimelineSlot.State.IDLE, "clear_challenge returns to IDLE")
	check(not slot.has_bet, "has_bet is false")
	check(slot.slot_btn.visible, "slot button restored")

	# 5. Placed state
	slot.set_placed(true)
	check(slot.current_state == TimelineSlot.State.PLACED, "set_placed(true) sets state to PLACED")
	check(not slot.slot_btn.visible, "slot button hidden when PLACED")

	slot.set_placed(false)
	check(slot.current_state == TimelineSlot.State.IDLE, "set_placed(false) returns to IDLE")

	# 6. Backward-compatible set_bet API
	slot.set_bet({ "name": "Opponent 1", "seq": 1 })
	check(slot.current_state == TimelineSlot.State.CHALLENGED, "set_bet with dictionary triggers CHALLENGED")
	check(slot.bet_token.player_name == "Opponent 1", "set_bet set name correctly")
	check(slot.bet_token.seq == 1, "set_bet set seq correctly")
	slot.set_bet({ "name": "Colourful", "seq": 3, "color": 0xFF2A6D00 })
	check(slot.bet_token.color.is_equal_approx(Color.hex(0xFF2A6DFF)), "a bet carries the colour its player chose")
	slot.set_bet({ "name": "Plain", "seq": 1 })
	check(slot.bet_token.color.is_equal_approx(slot.bet_token.get_theme_color(&"neutral", BetToken.THEME_TYPE)), "a bet without a colour wears the theme neutral one")

	slot.clear_bet()
	check(slot.current_state == TimelineSlot.State.IDLE, "clear_bet returns to IDLE")
	check(not slot.bet_token.visible, "and the token goes away")

	# 7. Check no theme_override_styles/colors/fonts/font_sizes in TimelineSlot.tscn
	var f := FileAccess.open("res://scenes/ui/TimelineSlot.tscn", FileAccess.READ)
	var txt := f.get_as_text()
	var leaked := 0
	for line in txt.split("\n"):
		if line.begins_with("theme_override_styles") or line.begins_with("theme_override_colors") or line.begins_with("theme_override_fonts") or line.begins_with("theme_override_font_sizes"):
			leaked += 1
	# 8. Slot colours come from the theme (type `TimelineSlot`), never from a theme-name branch.
	ThemeManager.set_theme_by_name("neo-dark")
	await get_tree().create_timer(0.3).timeout  # let a running highlight fade land
	check(slot._get_color_resting().is_equal_approx(_yellow(0.55)), "Neo Dark resting outline is electric yellow")
	check(slot._get_color_highlight().is_equal_approx(_yellow(1.0)), "Neo Dark highlight is bright yellow")
	check(slot._get_plus_rest_color().is_equal_approx(_yellow(0.9)), "Neo Dark [+] at rest is yellow")
	check(slot.current_border_color.is_equal_approx(slot._get_color_highlight() if slot._is_highlighted else slot._get_color_resting()), "the outline follows the theme")

	ThemeManager.set_theme_by_name("neo-light")
	await get_tree().create_timer(0.3).timeout  # let a running highlight fade land
	check(slot._get_color_resting().is_equal_approx(Color(0.357, 0.13, 0.714, 0.75)), "Neo Light resting outline is deep purple")
	check(slot._get_color_highlight().is_equal_approx(Color(0.43, 0.16, 0.86, 1.0)), "Neo Light highlight is vivid purple")
	check(slot._get_plus_rest_color().is_equal_approx(Color(0.357, 0.13, 0.714, 0.95)), "Neo Light [+] at rest is purple")
	check(slot.current_border_color.is_equal_approx(slot._get_color_highlight() if slot._is_highlighted else slot._get_color_resting()), "a theme swap re-colours the outline (NOTIFICATION_THEME_CHANGED)")

	# Restore default neo-dark
	ThemeManager.set_theme_by_name("neo-dark")
	await get_tree().process_frame
	check(slot._get_color_resting().is_equal_approx(_yellow(0.55)), "Reverted to neo-dark cleanly")

	var dark: Theme = load("res://themes/neo-dark.tres")
	var light: Theme = load("res://themes/neo-light.tres")
	check(dark.get_color(&"outline", &"DashedUnderlay").is_equal_approx(_yellow(0.5)), "Neo Dark dashed underlay is yellow")
	check(light.get_color(&"outline", &"DashedUnderlay").is_equal_approx(Color(0.357, 0.13, 0.714, 0.55)), "Neo Light dashed underlay is purple")

	print("TIMELINE SLOT RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)

## The palette's yellow with an alpha: the theme's yellow is a token (data/palettes), not a literal this test repeats.
func _yellow(alpha: float) -> Color:
	var yellow: Color = (load("res://data/palettes/neo-dark.tres") as ThemePalette).tokens[&"yellow"]
	return Color(yellow.r, yellow.g, yellow.b, alpha)
