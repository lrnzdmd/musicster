extends Node

## Comprehensive verification test for TimelineView horizontal scrolling and gestures
##
## Run: godot --headless --path godot res://tests/test_timeline_scroll.tscn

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
    # 1. Load scene and check hierarchy
    var tl_scene: PackedScene = load("res://scenes/ui/TimelineView.tscn")
    check(tl_scene != null, "TimelineView.tscn loads as PackedScene")

    var root_control := Control.new()
    root_control.size = Vector2(1280, 720)
    root_control.custom_minimum_size = Vector2(1280, 720)
    add_child(root_control)

    var tl: TimelineView = tl_scene.instantiate() as TimelineView
    check(tl != null, "TimelineView instantiates")
    root_control.add_child(tl)
    tl.size = Vector2(1280, 270)

    var sc: ScrollContainer = tl.scroll_container
    check(sc != null, "ScrollContainer is present")
    var center_padding: Control = tl.get_node("ScrollContainer/CenterPadding") as Control
    var card_row: Control = tl.card_row

    # 2. Check mouse filters in scene
    check(center_padding.mouse_filter == Control.MOUSE_FILTER_IGNORE, "CenterPadding mouse_filter is IGNORE")
    check(card_row.mouse_filter == Control.MOUSE_FILTER_IGNORE, "CardRow mouse_filter is IGNORE")
    check(sc.mouse_filter == Control.MOUSE_FILTER_PASS, "ScrollContainer mouse_filter is PASS")

    # 3. Initial state with no cards
    check(tl._get_max_scroll() == 0.0, "Initial max_scroll is 0.0")

    # 4. Populate timeline with 12 cards: at rest the slots are 44 px squares, so it
    #    takes more cards than it used to for the row to overflow the 1280 px container.
    var cards: Array[PlacedCard] = []
    for i in range(12):
        var c := Card.new()
        c.title = "Song %d" % i
        c.artist = "Artist %d" % i
        c.year = 1970 + i * 5
        var pc := PlacedCard.new()
        pc.card = c
        pc.starting = (i == 0)
        cards.append(pc)

    tl.set_timeline(cards, true)

    # Wait for layout updates
    await get_tree().process_frame
    await get_tree().process_frame

    var max_scroll: float = tl._get_max_scroll()
    check(max_scroll > 500.0, "max_scroll is > 500px after populating cards (was %.1f)" % max_scroll)
    check(sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_NEVER, "horizontal_scroll_mode is SHOW_NEVER")
    var hbar_check: HScrollBar = sc.get_h_scroll_bar()
    check(hbar_check != null and not hbar_check.visible, "HScrollBar is hidden and not visible")

    # 5. Direct mouse wheel on ScrollContainer
    var initial_target: float = tl.target_scroll_h
    var wheel_down := InputEventMouseButton.new()
    wheel_down.button_index = MOUSE_BUTTON_WHEEL_DOWN
    wheel_down.pressed = true
    wheel_down.position = Vector2(500, 100)
    wheel_down.global_position = Vector2(500, 100)

    sc.emit_signal("gui_input", wheel_down)
    check(tl.target_scroll_h == initial_target + TimelineView.WHEEL_STEP, "Wheel down on ScrollContainer advances target by WHEEL_STEP")

    # Process several frames to verify smooth scrolling towards target
    for _step in range(10):
        tl._process(0.016)
    check(sc.scroll_horizontal > 0, "Smooth scroll horizontal position advanced towards target (is %d)" % sc.scroll_horizontal)

    # Wheel up
    var wheel_up := InputEventMouseButton.new()
    wheel_up.button_index = MOUSE_BUTTON_WHEEL_UP
    wheel_up.pressed = true
    wheel_up.position = Vector2(500, 100)
    wheel_up.global_position = Vector2(500, 100)

    sc.emit_signal("gui_input", wheel_up)
    check(tl.target_scroll_h == initial_target, "Wheel up on ScrollContainer decrements target by WHEEL_STEP")

    # 6. Unhandled mouse wheel (e.g. over a card or timeline slot)
    var unhandled_wheel := InputEventMouseButton.new()
    unhandled_wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
    unhandled_wheel.pressed = true
    unhandled_wheel.position = Vector2(400, 100)
    unhandled_wheel.global_position = tl.global_position + Vector2(400, 100)

    tl._unhandled_input(unhandled_wheel)
    check(tl.target_scroll_h == initial_target + TimelineView.WHEEL_STEP, "Unhandled wheel over timeline advances target_scroll_h")

    # 7. Dragging horizontal scrollbar directly
    var hbar: HScrollBar = sc.get_h_scroll_bar()
    hbar.value = 500.0
    tl._process(0.016)
    check(sc.scroll_horizontal == 500, "Dragging scrollbar value preserves scroll_horizontal without snap-back")
    check(tl.target_scroll_h == 500.0, "Dragging scrollbar syncs target_scroll_h")

    # 8. Pan drag gesture on empty mat area
    var drag_down := InputEventMouseButton.new()
    drag_down.button_index = MOUSE_BUTTON_LEFT
    drag_down.pressed = true
    drag_down.position = Vector2(600, 50)
    drag_down.global_position = Vector2(600, 50)

    sc.emit_signal("gui_input", drag_down)
    check(tl.is_dragging == true, "Mouse down on ScrollContainer initiates dragging")

    var drag_move := InputEventMouseMotion.new()
    drag_move.position = Vector2(500, 50)
    drag_move.global_position = Vector2(500, 50)
    drag_move.velocity = Vector2(-150, 0)

    sc.emit_signal("gui_input", drag_move)
    check(tl.target_scroll_h == 600.0, "Drag motion 100px left increases scroll offset by 100px (target=%.1f)" % tl.target_scroll_h)

    var drag_up := InputEventMouseButton.new()
    drag_up.button_index = MOUSE_BUTTON_LEFT
    drag_up.pressed = false
    drag_up.position = Vector2(500, 50)
    drag_up.global_position = Vector2(500, 50)

    sc.emit_signal("gui_input", drag_up)
    check(tl.is_dragging == false, "Mouse up ends drag state")

    # 9. Two-finger Pan gesture (trackpad support)
    var pan_before: float = tl.target_scroll_h
    var pan_event := InputEventPanGesture.new()
    pan_event.delta = Vector2(1.0, 0.0)

    tl._handle_scroll_input(pan_event)
    check(tl.target_scroll_h > pan_before, "Pan gesture advances target_scroll_h")

    # 10. scroll_to_slot helper
    tl.scroll_to_slot(5)
    check(tl.target_scroll_h > 0.0, "scroll_to_slot(5) sets a valid target scroll")

    # 11. Verify zero leaked inline overrides in TimelineView.tscn
    var f := FileAccess.open("res://scenes/ui/TimelineView.tscn", FileAccess.READ)
    var txt := f.get_as_text()
    var leaked := 0
    for line in txt.split("\n"):
        if line.begins_with("theme_override_styles") or line.begins_with("theme_override_colors") or line.begins_with("theme_override_fonts") or line.begins_with("theme_override_font_sizes"):
            leaked += 1
    check(leaked == 0, "TimelineView.tscn has no leaked style/color/font overrides")

    print("TIMELINE SCROLL RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
    get_tree().quit(0 if failures == 0 else 1)
