extends Node

## *Ordina la Mano* (docs/GAME_DESIGN_PROPOSALS.md §1.6): the scoring, the private hands and a
## solo match with a bot played through the scene.
##
## Run: godot --headless --path godot res://tests/test_hand_sort.tscn

var failures: int = 0

func check(value: bool, label: String) -> void:
	print("[ok] " if value else "[FAIL] ", label)
	if not value:
		failures += 1

func _ready() -> void:
	_check_rules()
	_check_match()
	var container: Control = Control.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)
	OverlayManager.modal_container = container
	await _check_scene()
	OverlayManager.modal_container = null
	GameRules.set_mode(GameRules.GameModeType.CLASSIC)
	print("HAND SORT RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)

func _hand(years: Array) -> Array[Card]:
	var hand: Array[Card] = []
	for index: int in years.size():
		hand.append(Card.from_dict({"title": "Song %d" % index, "artist": "Band", "year": years[index], "url": "https://example.invalid/%d.m4a" % index}))
	return hand

func _check_rules() -> void:
	print("\n[GROUP] scoring")
	var mode := HandSortGameMode.new()
	var hand: Array[Card] = _hand([1990, 1970, 2005, 1985, 1960])
	var perfect: Dictionary = mode.points_for([4, 1, 3, 0, 2], hand)
	check(perfect["points"] == 7 and perfect["perfect"], "a perfect hand: one point a card plus two")
	var two_swapped: Dictionary = mode.points_for([1, 4, 3, 0, 2], hand)
	check(two_swapped["points"] == 4 and two_swapped["right"] == [true, false, true, true, true], "one point per card of the longest run in order (got %s)" % [two_swapped])
	# docs/GAME_AUDIT.md §3.8: B C D E A has four cards in order and one out of place.
	var sorted_hand: Array[Card] = _hand([1960, 1970, 1985, 1990, 2005])
	var one_out: Dictionary = mode.points_for([1, 2, 3, 4, 0], sorted_hand)
	check(one_out["points"] == 4 and one_out["right"] == [true, true, true, true, false] and not one_out["perfect"], "B C D E A scores 4, the A marked out of the run")
	var reversed: Dictionary = mode.points_for([4, 3, 2, 1, 0], sorted_hand)
	check(reversed["points"] == 1 and reversed["right"].count(true) == 1, "a reversed hand keeps one card")
	check(HandSortGameMode.longest_ordered_run([1980, 1980, 1975]) == [true, true, false], "equal years count as in order")
	var same_year: Array[Card] = _hand([1980, 1980, 1990, 2000, 2010])
	check(mode.points_for([1, 0, 2, 3, 4], same_year)["perfect"], "two cards of the same year are interchangeable")
	check(not mode.is_valid_order([0, 1, 2, 3]) and not mode.is_valid_order([0, 0, 1, 2, 3]) and mode.is_valid_order([4, 3, 2, 1, 0]), "an order is a full permutation of the hand")
	check(mode.points_for(mode.bot_order(hand, 1.0), hand)["perfect"], "the best bot sorts perfectly")

func _check_match() -> void:
	print("\n[GROUP] HandSortMatch")
	var mode := HandSortGameMode.new()
	mode.timeline_length = 2
	var state := HandSortMatch.new()
	state.setup(mode, [1, 2])
	var pool: Array[Card] = _hand([1971, 1999, 1984, 2003, 1962, 1977, 2011, 1990, 1966, 1995])
	var next: Array = [0]
	state.deal(func() -> Card:
		next[0] += 1
		return pool[next[0] - 1]
	)
	check(state.hands[1].size() == 5 and state.hands[2].size() == 5 and state.hands[1] == state.hands[2], "everybody is dealt the same hand of five")
	var urls: Array[String] = state.hand_urls(1)
	check(urls.size() == 5 and urls[0].begins_with("https://"), "a client gets its own URLs only")
	check(not state.submit(1, [0, 1, 2], 1) and not state.submit(3, [0, 1, 2, 3, 4], 1) and not state.submit(1, [0, 1, 2, 3, 4], 0), "malformed, outsider and stale orders are refused")
	check(state.submit(1, [4, 0, 2, 1, 3], 1) and not state.submit(1, [0, 1, 2, 3, 4], 1), "one order per player")
	check(not state.all_submitted(), "waits for everybody")
	var result: Dictionary = state.resolve()
	check(result["results"][1]["perfect"] and result["scores"][1] == 7, "the sorted hand scores seven")
	check((result["results"][2]["cards"] as Array).size() == 5, "a missing order is scored as dealt and revealed")
	check(result["results"][1]["order"] == [4, 0, 2, 1, 3] and result["results"][2]["order"] == [0, 1, 2, 3, 4], "the result carries every player's order for the reveal table")
	check(not state.is_over(), "one hand of two")

func _check_scene() -> void:
	print("\n[GROUP] HandSortScene")
	GameRules.set_mode(GameRules.GameModeType.ORDINA_LA_MANO)
	var mode: HandSortGameMode = GameRules.active_mode as HandSortGameMode
	mode.timeline_length = 1
	NetworkManager.players = {1: {"name": "Host"}, 2: {"name": "Bot", "is_bot": true, "difficulty": BotDifficultyProfile.DifficultyLevel.ESPERTO}}
	GameSession.selected_deck_path = "res://data/decks/megamix-1.json"
	var scene: HandSortScene = load("res://scenes/app/HandSortScene.tscn").instantiate() as HandSortScene
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	check(scene.match_state != null and scene.seat_nodes.size() == 2, "the host deals and seats both players")
	scene._start_hand()
	await get_tree().process_frame
	check(scene.phase == HandSortMatch.SORTING and scene.hand_row.items.size() == 5 and scene.my_urls.size() == 5, "my hand of five face-down cards arrives")
	var hand: Array[Card] = scene.match_state.hands[1]
	var sorted: Array = range(5)
	sorted.sort_custom(func(a: int, b: int) -> bool: return hand[a].year < hand[b].year)
	# A note marks a card (playtest 2026-10-19: hard to remember which song a moved card is).
	var marked: SortableCardItem = scene.hand_row.get_child(0) as SortableCardItem
	marked.note_field.text = "  Queen? "
	# Put the row in the right order through the row's own swaps.
	for place: int in 5:
		var item: SortableCardItem = null
		for candidate: SortableCardItem in scene.hand_row.items:
			if candidate.hand_index == sorted[place]:
				item = candidate
		var occupant: SortableCardItem = scene.hand_row.get_child(place) as SortableCardItem
		if occupant != item:
			scene.hand_row._swap(item, occupant)
	check(scene.hand_row.order() == sorted, "the row hands in the order it shows")
	check(marked.note() == "Queen?" and scene.hand_row.get_children().count(marked) == 1, "the note travels with its card wherever it moves")
	scene._submit_order()
	check(scene.my_submitted and scene.submitted_peers.has(1), "my order is in and the table knows")
	for step: int in 120:
		if scene.phase == HandSortMatch.REVEAL:
			break
		scene._process(1.0)
	check(scene.phase == HandSortMatch.REVEAL and int(scene.scores[1]) == 5 + mode.perfect_bonus, "the bot hands in and my perfect hand scores")
	var recap_rows: Array[Node] = scene.orders_recap.get_node("%Grid").get_children()
	check(scene.orders_recap.visible and recap_rows.size() == 2, "the reveal table has a line per player")
	var solution: Array[Dictionary] = HandOrderRecap.solution_entries(scene.last_result["results"][1])
	var in_order: bool = true
	for place: int in range(1, solution.size()):
		in_order = in_order and (solution[place - 1]["card"] as Card).year <= (solution[place]["card"] as Card).year
	check(solution.size() == 5 and in_order, "the solution row runs oldest to newest")
	check(solution.all(func(e: Dictionary) -> bool: return e["kind"] == VerdictMark.Kind.NONE), "the solution row carries no verdict")
	for step: int in 20:
		if scene.match_over:
			break
		scene._process(1.0)
	await get_tree().process_frame
	check(scene.match_over and scene.podium != null, "the last hand opens the podium")
	scene.on_exit()
	scene.queue_free()
	await get_tree().process_frame
