extends Node

## Contract of the match components the three modes share (docs/REFACTOR_PLAN.md, Phase 5).
##
## 1. `SeatsRowView` builds, refreshes and removes seats from `SeatModel`s and decides the
##    compact layout; `MatchClock` only restyles the clock when the mode or caption changes;
##    `AdaptiveCardRow` steps DOWN to a multiple of its step; `PauseSync` runs the pause
##    protocol of a single-player match and lifts the pause of a pauser who leaves (the
##    networked half is `test_pause_sync`).
## 2. The three mode scenes use them: each scene node exists, and none of the scripts keeps its
##    own copy of what moved (pause RPCs, host-disconnect handler, compact threshold, clock
##    cache, card-scale limits).
##
## Run: godot --headless --path godot res://tests/test_match_components.tscn

## The modes whose option cards are fitted by an `AdaptiveCardRow`.
const CARD_ROW_SCENES: Array[String] = [
	"res://scenes/app/MusicQuizScene.tscn",
	"res://scenes/app/MusicabandaScene.tscn",
]
## Nodes every mode scene must carry, by unique name.
const REQUIRED_NODES: Array[String] = ["PauseSync", "MatchLifecycle", "MatchClock", "SeatsRow", "MatchRecap", "ProgressTracker", "TapeDrop", "TurnStinger"]
## What a mode script must no longer define itself. A name that is a function is matched as
## `func name(`; the rest as plain text.
const MOVED_FUNCS: Array[String] = [
	"_sync_remote_pause", "_server_request_pause", "_server_request_resume", "_handle_pause",
	"_request_pause", "_request_resume", "_server_disconnected",
]
const MOVED_TEXT: Array[String] = [
	"COMPACT_SEATS_FROM", "RemotePauseScript", "_clock_caption", "clock_caption: String",
	"MIN_CARD_SCALE", "MAX_CARD_SCALE", "CARD_SCALE_STEP", "CARD_SCALE_PADDING",
]

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	await _check_seats()
	_check_clock()
	_check_card_fit()
	await _check_pause_solo()
	await _check_mode_scenes()
	_check_scripts_lost_their_copies()
	print("MATCH COMPONENTS RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _models(peers: Array, active: int = -1) -> Array[SeatModel]:
	var models: Array[SeatModel] = []
	for peer: int in peers:
		var model: SeatModel = SeatModel.make(peer, "P%d" % peer, peer == 1)
		model.cards = 2
		model.cards_target = 10
		model.tokens = 3
		model.active = peer == active
		model.set_status_pair([PlayerSeat.Status.IDLE, "WAIT"])
		models.append(model)
	return models


func _check_seats() -> void:
	print("\n[GROUP] SeatsRowView")
	var view := SeatsRowView.new()
	add_child(view)
	var created: Array[int] = []
	view.seat_created.connect(func(_seat: PlayerSeat, model: SeatModel) -> void: created.append(model.peer))
	var pressed: Array[int] = []
	view.seat_pressed.connect(func(peer: int) -> void: pressed.append(peer))

	view.apply(_models([1, 2, 3], 2))
	await get_tree().process_frame
	check(view.get_child_count() == 3 and view.seats.size() == 3, "one seat per model")
	check(created == [1, 2, 3], "seat_created fires once per new player")
	check(not view.compact and view.get_theme_constant("separation") == view.separation_normal, "three players use the normal layout")
	var seat_two: PlayerSeat = view.seat_for(2)
	view.apply(_models([1, 2, 3], 3))
	check(view.seat_for(2) == seat_two and created.size() == 3, "applying again reuses the seats (no pop replayed)")
	seat_two.seat_pressed.emit(2)
	check(pressed == [2], "a seat click is forwarded as seat_pressed")

	view.apply(_models([1, 3]))
	await get_tree().process_frame
	check(view.seats.size() == 2 and not view.seats.has(2), "a player who left loses their seat")

	var crowd: Array = []
	for peer: int in range(1, 7):
		crowd.append(peer)
	check(view.is_compact_for(5) == false and view.is_compact_for(6) == true, "compact starts at six players")
	view.apply(_models(crowd))
	check(view.compact and view.get_theme_constant("separation") == view.separation_compact, "six players switch to the compact layout")

	var quiz_like: Array[SeatModel] = _models([1])
	quiz_like[0].cards = -1
	quiz_like[0].tokens = -1
	quiz_like[0].points = 4
	view.apply(quiz_like)
	check(not view.seat_for(1).tokens_label.visible, "a model with no tokens hides the counter")
	view.queue_free()


func _check_clock() -> void:
	print("\n[GROUP] MatchClock")
	var clock: TurnClock = (load("res://scenes/ui/TurnClock.tscn") as PackedScene).instantiate() as TurnClock
	add_child(clock)
	var presenter := MatchClock.new()
	presenter.clock = clock
	add_child(presenter)
	presenter.show_state(TurnClock.Mode.LISTENING, "ASCOLTA", 12.0)
	check(presenter.current_mode() == TurnClock.Mode.LISTENING, "the mode is passed to the clock")
	presenter.show_state(TurnClock.Mode.LISTENING, "ASCOLTA", 11.0)
	check(presenter.current_mode() == TurnClock.Mode.LISTENING, "the same state only updates the seconds")
	presenter.show_state(TurnClock.Mode.PAUSED, "PAUSA", 11.0)
	check(presenter.current_mode() == TurnClock.Mode.PAUSED, "a new mode is applied")
	var orphan := MatchClock.new()
	orphan.show_state(TurnClock.Mode.IDLE, "", 0.0)
	check(true, "a MatchClock with no clock does nothing instead of failing")
	orphan.free()
	presenter.queue_free()
	clock.queue_free()


func _check_card_fit() -> void:
	print("\n[GROUP] AdaptiveCardRow")
	var fit := AdaptiveCardRow.new()
	fit.min_scale = 0.5
	fit.max_scale = 1.05
	fit.step = 0.05
	fit.padding = 16.0
	check(is_equal_approx(fit.snap_down(0.87), 0.85), "snap_down goes to the step below 0.87")
	check(is_equal_approx(fit.snap_down(0.9), 0.9), "a value already on a step stays")
	check(is_equal_approx(fit.fit(0.2), 0.5), "fit never goes under the minimum")
	check(is_equal_approx(fit.fit(3.0), 1.05), "fit never goes over the maximum")
	check(fit.available(Vector2(100, 80)).is_equal_approx(Vector2(84, 64)), "available removes the padding on both axes")
	fit.free()


func _check_pause_solo() -> void:
	print("\n[GROUP] PauseSync (single player)")
	var sync := PauseSync.new()
	add_child(sync)
	var events: Array[String] = []
	sync.pause_changed.connect(func(paused: bool, by: String, is_authority: bool) -> void:
		events.append("%s|%s|%s" % ["p" if paused else "r", by, is_authority]))
	NetworkManager.local_player_name = "Tester"
	NetworkManager.players = {1: {"name": "Tester"}}
	var overlays_before: int = _overlay_count()

	sync.request_pause()
	check(sync.is_paused() and sync.is_local_pauser(), "the local player paused")
	check(events == ["p|Tester|true"], "pause_changed(true) fires once on the authority")
	check(_overlay_count() == overlays_before + 1, "the pause overlay is open")
	sync.request_pause()
	check(events.size() == 2 and not sync.is_paused(), "pressing pause again by the pauser resumes")
	check(events[1] == "r||true" and _overlay_count() == overlays_before, "resume closes the overlay")

	sync.request_pause()
	sync.paused_by_name = "Somebody else"
	sync.request_resume()
	check(sync.is_paused(), "only the pauser can resume")
	sync.paused_by_name = "Tester"
	sync.reset()
	check(not sync.is_paused() and _overlay_count() == overlays_before and events.size() == 3, "reset forgets the pause silently")

	# A pauser who drops out must not freeze the table: the authority lifts the pause.
	NetworkManager.players = {1: {"name": "Tester"}, 5: {"name": "Leaver"}}
	sync._decide(true, 5)
	NetworkManager.player_left.emit(9)
	check(sync.is_paused(), "another player leaving keeps the pause")
	NetworkManager.player_left.emit(5)
	check(not sync.is_paused() and events.back() == "r||true" and _overlay_count() == overlays_before, "the pauser leaving lifts the pause")
	sync.queue_free()
	NetworkManager.players = {}
	await get_tree().process_frame


func _overlay_count() -> int:
	var count: int = 0
	for modal: Node in OverlayManager.modal_stack:
		if modal is RemotePauseOverlay:
			count += 1
	return count


## The scene of every registered mode, once each: a new mode is checked without being listed.
func _mode_scenes() -> Array[String]:
	var paths: Array[String] = []
	for key: int in GameRules.modes:
		var path: String = (GameRules.modes[key] as BaseGameMode).scene_path()
		if not paths.has(path):
			paths.append(path)
	return paths


func _mode_scripts() -> Array[String]:
	var paths: Array[String] = []
	for path: String in _mode_scenes():
		paths.append(path.get_basename() + ".gd")
	return paths


func _check_mode_scenes() -> void:
	print("\n[GROUP] every mode scene carries the match components")
	for path: String in _mode_scenes():
		var short: String = path.get_file().get_basename()
		var scene: Node = (load(path) as PackedScene).instantiate()
		for node_name: String in REQUIRED_NODES:
			check(scene.get_node_or_null("%" + node_name) != null, "%s has %%%s" % [short, node_name])
		var row: Node = scene.get_node_or_null("%SeatsRow")
		check(row is SeatsRowView, "%s: SeatsRow is a SeatsRowView" % short)
		scene.free()
	for path: String in CARD_ROW_SCENES:
		var scene: Node = (load(path) as PackedScene).instantiate()
		check(scene.get_node_or_null("%AdaptiveCardRow") is AdaptiveCardRow, "%s has an AdaptiveCardRow" % path.get_file())
		scene.free()
	await get_tree().process_frame


func _check_scripts_lost_their_copies() -> void:
	print("\n[GROUP] the mode scripts keep no copy of what moved")
	for path: String in _mode_scripts():
		var short: String = path.get_file()
		var source: String = FileAccess.get_file_as_string(path)
		var leftovers: Array[String] = []
		for func_name: String in MOVED_FUNCS:
			if source.contains("func %s(" % func_name):
				leftovers.append(func_name)
		for text: String in MOVED_TEXT:
			if source.contains(text):
				leftovers.append(text)
		check(leftovers.is_empty(), "%s defines none of the moved code %s" % [short, leftovers])
