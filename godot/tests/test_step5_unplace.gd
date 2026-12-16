extends Node

## One full Classic turn on the offline host flow: place, recall (clock keeps running),
## move, reveal (alone: straight to the verdict, no betting window), next turn.
## Run: godot --headless --path godot res://tests/test_step5_unplace.tscn

var gs: Control
var failures: int = 0

func _ready() -> void:
    _watchdog()
    _run()

func _watchdog() -> void:
    await get_tree().create_timer(90.0).timeout
    print("[FAIL] TEST TIMEOUT")
    get_tree().quit(1)

func check(cond: bool, label: String) -> void:
    if cond:
        print("[ok]   ", label)
    else:
        failures += 1
        print("[FAIL] ", label)

func _wait_until(pred: Callable, timeout: float) -> bool:
    var start: int = Time.get_ticks_msec()
    while (Time.get_ticks_msec() - start) / 1000.0 < timeout:
        if pred.call():
            return true
        await get_tree().process_frame
    return pred.call()

func _run() -> void:
    AudioDirector.music_volume = 0.15
    # Own deck fixture and roster, so the suite does not depend on the decks on disk.
    var cards: Array = []
    for index: int in range(12):
        cards.append({"title": "Track %d" % index, "artist": "Artist", "year": 1970 + index, "url": ""})
    var fixture_path: String = "user://step5_%d.json" % OS.get_process_id()
    var fixture: FileAccess = FileAccess.open(fixture_path, FileAccess.WRITE)
    fixture.store_string(JSON.stringify({"name": "Step 5", "cards": cards}))
    fixture.close()
    GameSession.selected_deck_path = fixture_path
    NetworkManager.players = {1: {"name": "Human"}}
    GameRules.set_mode(GameRules.GameModeType.CLASSIC)

    var scene: PackedScene = load("res://scenes/app/GameScene.tscn")
    gs = scene.instantiate() as Control
    add_child(gs)

    # 1. Wait for the match countdown and the first listening turn
    var started: bool = await _wait_until(func() -> bool: return gs.cassette_player.is_playing, 12.0)
    check(started, "first turn started (cassette playing)")
    check(gs.cassette_player.time_left > 55.0, "listening window is 60 s")
    check(gs.peer_timelines.get(1, []).size() == 1, "anchor card present")
    check(not gs.recall_btn.visible, "recall hidden while nothing is placed")
    check(gs.skip_btn.visible and gs.trade_btn.visible, "skip/trade visible while nothing is placed")

    # 2. Active player places the mystery card in slot 0: still listening
    gs._on_slot_chosen(0)
    check(not gs.is_challenging_phase, "placing does not open the betting phase")
    check(gs.submitted_placement_slot == 0, "placement slot recorded")
    check(gs.cassette_player.is_playing, "clock keeps running with the card down")
    check(gs.recall_btn.visible, "recall button visible with the card down")
    check(not gs.skip_btn.visible and not gs.trade_btn.visible, "skip/trade hidden with the card down")

    # 3. Opponents cannot bet before the reveal
    gs.peer_tokens[2] = 2
    gs._server_place_bet(2, 1)
    check(gs.current_bets.is_empty() and gs.peer_tokens.get(2, -1) == 2, "no bet before the reveal")

    # 4. Recall through a REAL right-click event on the placed mystery card node
    await _wait_until(func() -> bool: return not gs.stage_flight.is_flying and gs.timeline_view.get_node_or_null("ScrollContainer/CenterPadding/CardRow/PlacedMysteryCard") != null, 2.0)
    var placed_card: Node = gs.timeline_view.get_node_or_null("ScrollContainer/CenterPadding/CardRow/PlacedMysteryCard")
    check(placed_card != null, "placed mystery card node exists in timeline")
    if placed_card == null:
        get_tree().quit(1)
        return
    gs.cassette_player.time_left = 60.0
    var right_click := InputEventMouseButton.new()
    right_click.button_index = MOUSE_BUTTON_RIGHT
    right_click.pressed = true
    right_click.global_position = placed_card.get_global_rect().get_center()
    placed_card.gui_input.emit(right_click)

    check(gs.submitted_placement_slot == -1, "placement cleared")
    check(gs.cassette_player.is_playing, "clock still running after recall")
    check(gs.cassette_player.time_left <= 60.0 and gs.cassette_player.time_left > 55.0, "recall does not reset the clock")
    check(gs.timeline_view.placed_slot == -1, "placed card removed from timeline")
    check(gs.peer_timelines.get(1, []).size() == 1, "timeline unchanged (anchor only)")
    check(not gs.recall_btn.visible, "recall hidden after recall")

    # 5. Place again, then move it: the card is the active player's until the reveal
    await _wait_until(func() -> bool: return not gs.stage_flight.is_flying, 2.0)
    gs._on_slot_chosen(0)
    await _wait_until(func() -> bool: return not gs.stage_flight.is_flying, 2.0)
    gs._on_slot_chosen(1)
    check(gs.submitted_placement_slot == 1, "placed card moved to slot 1")
    check(not gs.is_turn_transitioning and gs.turn_number == 1, "no verdict while listening")

    # 6. Reveal by LEFT-clicking the placed card. Playing alone there is nobody to bet,
    #    so the reveal goes straight to the verdict (no betting window).
    var placed_card2: Node = gs.timeline_view.get_node_or_null("ScrollContainer/CenterPadding/CardRow/PlacedMysteryCard")
    check(placed_card2 != null, "placed card present before reveal click")
    var left_click := InputEventMouseButton.new()
    left_click.button_index = MOUSE_BUTTON_LEFT
    left_click.pressed = true
    left_click.global_position = placed_card2.get_global_rect().get_center()
    placed_card2.gui_input.emit(left_click)
    var left_release := InputEventMouseButton.new()
    left_release.button_index = MOUSE_BUTTON_LEFT
    left_release.pressed = false
    left_release.global_position = placed_card2.get_global_rect().get_center()
    placed_card2.gui_input.emit(left_release)
    check(not gs.is_challenging_phase, "solo: no betting phase after the reveal")
    check(gs.is_turn_transitioning, "solo: the reveal resolves the turn at once")

    # 7. The verdict is shown and CONTINUA starts the next turn
    var revealed: bool = await _wait_until(func() -> bool: return gs.is_awaiting_continue, 6.0)
    check(revealed, "the verdict awaits continue")
    if gs.is_awaiting_continue:
        gs._request_continue()
    var resolved: bool = await _wait_until(func() -> bool: return gs.turn_number == 2, 5.0)
    check(resolved, "continue button resolved the turn and started the next one")

    DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture_path))
    print("TEST RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
    get_tree().quit(0 if failures == 0 else 1)
