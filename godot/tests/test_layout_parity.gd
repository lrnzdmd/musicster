extends Node

## Game screen layout verification (legacy parity): cassette bottom-left,
## action bar to its right, timeline above them toward the centre.
## Run: godot --headless --path godot res://tests/test_layout_parity.tscn

var failures: int = 0

func check(cond: bool, label: String) -> void:
    if cond:
        print("[ok]   ", label)
    else:
        failures += 1
        print("[FAIL] ", label)

func _run() -> void:
    var scene: PackedScene = load("res://scenes/app/GameScene.tscn")
    var gs: Control = scene.instantiate() as Control
    add_child(gs)
    await get_tree().process_frame
    await get_tree().process_frame

    var vp: Vector2 = Vector2(1920, 1080)
    var cassette: Rect2 = (gs.cassette_player as Control).get_global_rect()
    var actions: Rect2 = (gs.get_node("BottomBar/ActionControls") as Control).get_global_rect()
    var timeline: Rect2 = gs.timeline_view.get_global_rect()
    var mystery: Rect2 = gs.mystery_card.get_global_rect()
    var hud: Rect2 = (gs.get_node("TopHud") as Control).get_global_rect()
    var seats: Rect2 = (gs.get_node("SeatsRow") as Control).get_global_rect()

    print("cassette=", cassette, " actions=", actions)
    print("timeline=", timeline, " mystery=", mystery)
    print("hud=", hud, " seats=", seats, " viewport=", vp)

    # 1. Cassette pinned bottom-left
    check(cassette.position.x <= 40.0, "cassette is on the left edge")
    check(cassette.end.y >= vp.y - 40.0, "cassette is at the bottom edge")

    # 2. Action bar to the right of the cassette, same bottom row
    check(actions.position.x >= cassette.end.x - 1.0, "action bar starts right of the cassette")
    check(abs(actions.end.y - cassette.end.y) <= 60.0, "action bar shares the cassette bottom row")

    # 3. Timeline above the bottom row, horizontally centred
    check(timeline.end.y <= cassette.position.y + 1.0, "timeline sits above the cassette row")
    check(abs((timeline.position.x + timeline.size.x / 2.0) - vp.x / 2.0) <= 4.0, "timeline is horizontally centred")

    # 4. Mystery card stage between the seats row and the timeline
    check(mystery.position.y > seats.end.y, "mystery card is below the seats row")
    check(mystery.end.y <= timeline.position.y + 1.0, "mystery card is above the timeline")
    check(abs((mystery.position.x + mystery.size.x / 2.0) - vp.x / 2.0) <= 6.0, "mystery card is horizontally centred")

    # 5. Mystery card is vertically centred in the stage area and STAYS there:
    #    the removed idle bob used to overwrite position.y every frame, which left
    #    the card pinned near the top of the stage and never returning home.
    # 6. The 2026-10-15 rework removed the duplicate affordances on purpose: RIPRENDI and
    #    RIVELA live in the action bar and on the placed card, the phase banner says what to do.
    check(not gs.has_node("%GhostDock"), "no GhostDock duplicating recall")
    check(not gs.has_node("%RevealPointer"), "no RevealPointer duplicating reveal")

    var stage: Rect2 = (gs.get_node("StageArea") as Control).get_global_rect()
    var centred_y: float = stage.position.y + (stage.size.y - mystery.size.y) * 0.5
    check(abs(mystery.position.y - centred_y) <= 2.0, "mystery card is vertically centred in the stage")
    await get_tree().create_timer(1.5).timeout
    check(abs((gs.mystery_card.get_global_rect()).position.y - centred_y) <= 2.0, "mystery card stays home (no idle drift)")

    # 7. A full table (8 players, the maximum) keeps every badge on screen: from six
    #    players on the seats switch to their compact layout.
    var full: Array = [1, 2, 3, 4, 5, 6, 7, 8]
    gs.peer_order = full
    for pid in full:
        gs.peer_timelines[pid] = []
    gs._update_seats()
    for i in range(6):
        await get_tree().process_frame
    var all_inside: bool = true
    for seat in gs.seats_row.get_children():
        var r: Rect2 = (seat as Control).get_global_rect()
        if r.position.x < 0.0 or r.end.x > vp.x:
            all_inside = false
    check(gs.seats_row.get_child_count() == 8, "eight badges for a full table")
    check(all_inside, "every badge of a full table is on screen")

    # 8. Same table with the longest target the rules allow (20 cards): the pips share the
    #    badge width instead of widening it, so nothing grows and nothing leaves the screen.
    var old_target: int = GameRules.active_mode.timeline_length
    GameRules.active_mode.timeline_length = 20
    gs._update_seats()
    for i in range(6):
        await get_tree().process_frame
    var fits: bool = true
    var no_growth: bool = true
    for seat in gs.seats_row.get_children():
        var r20: Rect2 = (seat as Control).get_global_rect()
        if r20.position.x < 0.0 or r20.end.x > vp.x:
            fits = false
        var panel: Control = (seat as PlayerSeat).panel
        if panel.size.x > panel.custom_minimum_size.x + 0.5:
            no_growth = false
    check(fits, "a full table with a 20-card target stays on screen")
    check(no_growth, "20 pips do not widen any badge")
    GameRules.active_mode.timeline_length = old_target

    # 9. Active match vertical clearance: when a turn is in progress (active seat
    #    expanded with TUO TURNO tag, PhaseBanner shown, Timeline cards + slots populated),
    #    every horizontal band must have positive vertical clearance (zero overlap).
    gs.peer_order = [1, 2, 3, 4]
    gs.has_turn_started = true
    gs.active_peer_id = 1
    gs.last_turn_name = "Giocatore 1"
    for pid in gs.peer_order:
        var anchor: Card = Card.new()
        anchor.title = "Test Song"
        anchor.artist = "Test Artist"
        anchor.year = 1995
        var arr: Array[PlacedCard] = [PlacedCard.create(anchor, pid, true)]
        gs.peer_timelines[pid] = arr
    gs.hud.update_hud()
    gs._refresh_displayed_timeline()
    await get_tree().create_timer(0.45).timeout
    await get_tree().process_frame

    var hud_r: Rect2 = (gs.get_node("TopHud") as Control).get_global_rect()
    var seats_r: Rect2 = (gs.get_node("SeatsRow") as Control).get_global_rect()
    var banner: Control = gs.phase_banner
    var banner_r: Rect2 = banner.get_global_rect()
    var stage_r: Rect2 = gs.mystery_card.get_global_rect()
    var tl_area_r: Rect2 = (gs.get_node("TimelineArea") as Control).get_global_rect()
    var tl_header_r: Rect2 = (gs.get_node("TimelineArea/TimelineHeader") as Control).get_global_rect()
    var tl_view_r: Rect2 = gs.timeline_view.get_global_rect()
    var bottom_r: Rect2 = (gs.get_node("BottomBar") as Control).get_global_rect()

    var plate: Control = banner.get_node("Panel/Pad/Row/Texts/TitlePlate") as Control
    var plate_r: Rect2 = plate.get_global_rect()
    print("ACTIVE HUD=", hud_r, " SEATS=", seats_r, " BANNER=", banner_r, " PLATE=", plate_r)
    print("ACTIVE STAGE=", stage_r, " TL_AREA=", tl_area_r, " BOTTOM=", bottom_r)

    check(hud_r.end.y <= seats_r.position.y, "TopHud does not overlap SeatsRow in active match")
    check(banner.is_inside_tree() and banner.visible, "PhaseBanner is inside TopHud and visible in active match")
    check(absf(plate_r.size.y - hud_r.size.y) <= 1.0 and absf(plate_r.position.y - hud_r.position.y) <= 1.0, "PhaseBanner plate matches top-bar row height and vertical alignment")
    check(seats_r.end.y <= stage_r.position.y, "SeatsRow does not overlap MysteryCard in active match")
    check(stage_r.end.y <= tl_area_r.position.y, "MysteryCard does not overlap TimelineArea in active match")
    check(tl_header_r.end.y <= tl_view_r.position.y + 1.0, "TimelineHeader does not overlap TimelineView")
    check(tl_area_r.end.y <= bottom_r.position.y, "TimelineArea does not overlap BottomBar in active match")

    print("LAYOUT RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
    get_tree().quit(0 if failures == 0 else 1)

func _ready() -> void:
    _run()
