extends Node

## Regression test: Timeline card rotation persistence across layout passes and rebuilds
##
## Run: godot --headless --path godot res://tests/test_timeline_rotation.tscn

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
	SettingsManager.drag_drop_enabled = true
	# 1. Deterministic rotation logic on PlacedCard
	var c_test: Card = Card.from_dict({"title": "Test Title", "artist": "Test Artist", "year": 2000})
	var rot_det: float = PlacedCard.calc_deterministic_rotation(c_test)
	check(abs(rot_det) >= 0.7 and abs(rot_det) <= 1.8, "calc_deterministic_rotation produces organic tilt: %.2f" % rot_det)
	
	var pc_auto: PlacedCard = PlacedCard.create(c_test, 1, false, 0.0)
	check(pc_auto.rotation_deg != 0.0, "PlacedCard.create(..., 0.0) automatically applies deterministic rotation: %.2f" % pc_auto.rotation_deg)

	var sample_cards = [
		{"title": "Love Theme from The Godfather", "artist": "Nino Rota", "year": 1972},
		{"title": "Futura", "artist": "Lucio Dalla", "year": 1980},
		{"title": "Sweet Dreams (Are Made of This)", "artist": "Eurythmics", "year": 1983},
		{"title": "Are You Gonna Be My Girl", "artist": "Jet", "year": 2003},
		{"title": "Nu juorno buono", "artist": "Rocco Hunt", "year": 2014}
	]
	for sc in sample_cards:
		var c_sample = Card.from_dict(sc)
		print("SAMPLE: ", sc.title, " rot=", PlacedCard.calc_deterministic_rotation(c_sample))

	# 2. TimelineView hierarchy & rotation preservation under Container sort passes
	var tv_scene: PackedScene = load("res://scenes/ui/TimelineView.tscn")
	check(tv_scene != null, "TimelineView.tscn loads cleanly")
	var tv: TimelineView = tv_scene.instantiate() as TimelineView
	add_child(tv)

	var c1: Card = Card.from_dict({"title": "What I Got", "artist": "Sublime", "year": 1996})
	var pc1: PlacedCard = PlacedCard.create(c1, 1, true, -3.2)
	var c2: Card = Card.from_dict({"title": "Gocce di memoria", "artist": "Giorgia", "year": 2007})
	var pc2: PlacedCard = PlacedCard.create(c2, 1, false, 2.8)

	# Setup Case 1: 1 card + placed mystery card + active slots
	tv.set_timeline([pc1], true, {}, [], 1)
	for _frame in range(5):
		await get_tree().process_frame

	var cards: Array[CardUI] = tv.get_card_nodes()
	check(cards.size() == 1, "1 card node found in Case 1")
	if cards.size() >= 1:
		check(is_equal_approx(cards[0].rotation_degrees, -3.2), "Card 1 rotation preserved across frames with slots (-3.2 deg)")

	# Check DashedSlotUnderlay existence under placed mystery card
	var placed_node: CardUI = tv.get_placed_card_node()
	check(placed_node != null, "Placed mystery card node exists in Case 1")
	if placed_node:
		var parent_wrapper: Node = placed_node.get_parent()
		check(parent_wrapper != null and parent_wrapper.has_node("DashedSlotUnderlay"), "DashedSlotUnderlay exists under placed mystery card")

	# Test Opzione 2: click without drag -> reveal_requested
	var counts: Dictionary = {"reveal": 0, "drag": 0}
	tv.reveal_requested.connect(func(): counts["reveal"] += 1)
	tv.placed_card_drag_started.connect(func(_pos, _slot): counts["drag"] += 1)

	var ev_down: InputEventMouseButton = InputEventMouseButton.new()
	ev_down.button_index = MOUSE_BUTTON_LEFT
	ev_down.pressed = true
	ev_down.global_position = Vector2(200, 200)
	tv._on_placed_mystery_gui_input(ev_down)

	var ev_up: InputEventMouseButton = InputEventMouseButton.new()
	ev_up.button_index = MOUSE_BUTTON_LEFT
	ev_up.pressed = false
	ev_up.global_position = Vector2(200, 200)
	tv._on_placed_mystery_gui_input(ev_up)
	check(counts["reveal"] == 1, "Click without drag triggers reveal_requested")

	# Test Opzione 2: drag beyond threshold -> placed_card_drag_started
	tv._on_placed_mystery_gui_input(ev_down)
	var ev_motion: InputEventMouseMotion = InputEventMouseMotion.new()
	ev_motion.global_position = Vector2(225, 200) # distance = 25px > 7px threshold
	tv._on_placed_mystery_gui_input(ev_motion)
	check(counts["drag"] == 1, "Drag exceeding threshold triggers placed_card_drag_started without flipping")

	# Setup Case 2: 2 placed cards, no slots
	tv.set_timeline([pc1, pc2], false, {}, [], -1)
	for _frame in range(5):
		await get_tree().process_frame

	cards = tv.get_card_nodes()
	check(cards.size() == 2, "2 card nodes found in Case 2")
	if cards.size() >= 2:
		check(is_equal_approx(cards[0].rotation_degrees, -3.2), "Card 1 rotation remains -3.2 deg")
		check(is_equal_approx(cards[1].rotation_degrees, 2.8), "Card 2 rotation is +2.8 deg")

	# Setup Case 4: 5 revealed cards + 1 placed mystery card (6 cards total)
	# Verifies alternating left/right tilt and subtle range (0.8..1.6 deg)
	var sample_pcs: Array[PlacedCard] = []
	for sc in sample_cards:
		var c_sample = Card.from_dict(sc)
		sample_pcs.append(PlacedCard.create(c_sample, 1, false, 0.0))
	tv.set_timeline(sample_pcs, true, {}, [], 2)
	for _frame in range(5):
		await get_tree().process_frame

	cards = tv.get_card_nodes()
	check(cards.size() == 5, "5 revealed card nodes present in Case 4")
	var placed_c4: CardUI = tv.get_placed_card_node()
	check(placed_c4 != null, "Placed mystery card present in Case 4")

	# Check full visual row: Card 0, Card 1, Mystery Card, Card 2, Card 3, Card 4
	var visual_rotations: Array[float] = [
		cards[0].rotation_degrees,
		cards[1].rotation_degrees,
		placed_c4.rotation_degrees,
		cards[2].rotation_degrees,
		cards[3].rotation_degrees,
		cards[4].rotation_degrees
	]
	var alternates_cleanly: bool = true
	var subtle_range_ok: bool = true
	for vi in range(visual_rotations.size()):
		var rot: float = visual_rotations[vi]
		if absf(rot) < 0.75 or absf(rot) > 1.65:
			subtle_range_ok = false
		if vi > 0:
			if (visual_rotations[vi - 1] > 0 and rot > 0) or (visual_rotations[vi - 1] < 0 and rot < 0):
				alternates_cleanly = false

	check(subtle_range_ok, "All 6 visual cards are in subtle rotation range (0.8..1.6 deg)")
	check(alternates_cleanly, "All 6 visual cards alternate signs (no 2 adjacent cards lean same way): %s" % str(visual_rotations))

	# Setup Case 5: Toggle disabled (card_rotation_enabled = false)
	tv.card_rotation_enabled = false
	for _frame in range(5):
		await get_tree().process_frame

	check(PlacedCard.calc_deterministic_rotation(c_test, 0.0) == 0.0, "calc_deterministic_rotation returns 0.0 for a zero tilt limit")
	check(PlacedCard.calc_slot_rotation(0, c_test, 0.0) == 0.0, "calc_slot_rotation returns 0.0 for a zero tilt limit")
	check(PlacedCard.create(c_test, 1, false, 2.0, 0.0).rotation_deg == 0.0, "PlacedCard.create lies straight for a zero tilt limit")
	check(PlacedCard.calc_deterministic_rotation(c_test) != 0.0, "turning one row's tilt off leaves the project table feel untouched")
	var flat := TableJuice.new()
	flat.rotation_enabled = false
	check(flat.max_variation() == 0.0, "a table feel with rotation off yields a zero tilt limit")
	check(tv.calc_placement_rotation(0, c_test) == 0.0, "tv.calc_placement_rotation returns 0.0 when rotation is disabled")

	var disabled_rotations_ok: bool = true
	for c in tv.get_card_nodes():
		if c.rotation_degrees != 0.0:
			disabled_rotations_ok = false
	var disabled_placed_node: CardUI = tv.get_placed_card_node()
	if disabled_placed_node and disabled_placed_node.rotation_degrees != 0.0:
		disabled_rotations_ok = false
	check(disabled_rotations_ok, "All timeline cards and placed mystery card have 0.0 rotation when card_rotation_enabled is false")

	# Setup Case 6: Custom variation slider (card_rotation_variation = 3.6 deg)
	tv.card_rotation_enabled = true
	tv.card_rotation_variation = 3.6
	tv.placed_card_rotation = 0.0
	var slider_pcs: Array[PlacedCard] = []
	for sc in sample_cards:
		var c_sample = Card.from_dict(sc)
		slider_pcs.append(PlacedCard.create(c_sample, 1, false, 0.0, tv.card_rotation_variation))
	tv.set_timeline(slider_pcs, true, {}, [], 2)
	for _frame in range(5):
		await get_tree().process_frame

	var slider_slot_rot: float = tv.calc_placement_rotation(0, c_test)
	check(absf(slider_slot_rot) >= 1.75 and absf(slider_slot_rot) <= 3.65, "tv.calc_placement_rotation scales to slider variation (1.8..3.6 deg): %.2f" % slider_slot_rot)

	var slider_range_ok: bool = true
	for c in tv.get_card_nodes():
		var r: float = absf(c.rotation_degrees)
		if r < 1.75 or r > 3.65:
			slider_range_ok = false
	var slider_placed_node: CardUI = tv.get_placed_card_node()
	if slider_placed_node:
		var pr: float = absf(slider_placed_node.rotation_degrees)
		if pr < 1.75 or pr > 3.65:
			slider_range_ok = false
	check(slider_range_ok, "All timeline cards scale rotation magnitude according to card_rotation_variation slider")

	# Restore defaults
	tv.card_rotation_enabled = true
	tv.card_rotation_variation = 1.6

	print("TIMELINE ROTATION RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
