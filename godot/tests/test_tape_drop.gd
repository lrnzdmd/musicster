extends Node

## Contract of the turn handoff (docs/ARCHITECTURE.md §4 "Turn handoff"), one player:
## 1. A loaded tape holds: the cassette is armed at full time, its countdown does not run and
##    `consume` gives the mode's clock nothing.
## 2. The drop comes after the lead-in, starts the cassette at full time and hands back the
##    time left over; a banner re-triggered meanwhile does not move it (rules never ask the UI).
## 3. A click of the only player starts at once; a track still loading holds the drop, up to
##    `audio_wait_max_seconds`.
## 4. A pause freezes the lead-in; a phase that moves on early (`end_hold`) keeps a paused tape
##    paused; a phase that starts the cassette itself ends the hold.
## 5. A bare track change has no count-in; `NONE` starts at once; `hold_clock` holds without
##    a cassette.
## 6. The stinger: the player's own banner counts in and offers the early start, a spectator's
##    banner does not dim the table and flies into the seat.
## The two-peer half (the host decides, the client follows, the loading barrier) is
## `test_tape_drop_network`.
##
## Run: godot --headless --path godot res://tests/test_tape_drop.tscn

var failures: int = 0
var tape: TapeDrop
var cassette: CassettePlayer
var pause_sync: PauseSync
var stinger: TurnStinger
var beats: Array[int] = []
var drops: int = 0
var waits: int = 0
var loading: bool = false


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	cassette = (load("res://scenes/ui/CassettePlayer.tscn") as PackedScene).instantiate() as CassettePlayer
	add_child(cassette)
	pause_sync = PauseSync.new()
	add_child(pause_sync)
	tape = TapeDrop.new()
	tape.cassette = cassette
	tape.pause_sync = pause_sync
	tape.audio_ready_check = func() -> bool: return not loading
	add_child(tape)
	stinger = (load("res://scenes/ui/TurnStinger.tscn") as PackedScene).instantiate() as TurnStinger
	stinger.tape_drop = tape
	add_child(stinger)
	tape.beat.connect(func(index: int, _count: int) -> void: beats.append(index))
	tape.dropped.connect(func() -> void: drops += 1)
	tape.waiting_for_tape.connect(func() -> void: waits += 1)
	await get_tree().process_frame
	_check_hold_and_drop()
	_check_skip_and_loading()
	_check_pause_and_early_end()
	_check_kinds()
	await _check_stinger()
	print("TAPE DROP RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _lead(kind: TapeDrop.Kind) -> float:
	return JuiceProfile.get_default().stinger.lead_in_seconds(kind)


func _check_hold_and_drop() -> void:
	print("\n[GROUP] hold and drop")
	var lead: float = _lead(TapeDrop.Kind.TURN)
	check(lead >= 1.5, "a turn leaves at least 1.5 s to read and count in (%.2f s)" % lead)
	tape.load_tape(30.0, "", TapeDrop.Kind.TURN, 1)
	check(tape.is_holding() and cassette.is_armed() and not cassette.is_playing and cassette.time_left == 30.0, "a loaded tape holds: the cassette is armed at full time")
	cassette._process(1.0)
	check(cassette.time_left == 30.0, "the cassette's countdown does not run while armed")
	check(tape.consume(0.5) == 0.0 and tape.is_holding(), "consume gives the clock nothing during the hold")
	stinger.play_turn(true, "Io")
	stinger.play_turn(true, "Io")
	var left: float = tape.consume(lead - 0.5 + 0.2)
	check(not tape.is_holding() and absf(left - 0.2) < 0.001, "the tape drops on the lead-in and hands back the 0.2 s left over (%.3f)" % left)
	check(drops == 1 and beats == [0, 1, 2], "one drop, after the three beats of the count-in %s" % [beats])
	check(cassette.is_playing and cassette.time_left == 30.0, "the drop starts the cassette at full time")
	check(tape.consume(0.25) == 0.25, "after the drop the clock gets all of its time")


func _check_skip_and_loading() -> void:
	print("\n[GROUP] early start and loading")
	var lead: float = _lead(TapeDrop.Kind.TURN)
	tape.load_tape(30.0, "", TapeDrop.Kind.TURN, 1)
	check(tape.can_skip_locally(), "the only player may start at once")
	var skip_min: float = JuiceProfile.get_default().stinger.skip_min_seconds
	tape.request_skip()
	tape.consume(0.016)
	check(tape.is_holding() and skip_min > 0.0, "a click right after the turn changes does not skip the reading")
	tape.consume(skip_min)
	check(not tape.is_holding() and cassette.is_playing, "after skip_min_seconds the click starts the tape without the rest of the count-in")

	loading = true
	waits = 0
	tape.load_tape(30.0, "", TapeDrop.Kind.TURN, 1)
	tape.consume(lead + 1.0)
	check(tape.is_holding() and waits == 1, "a track still loading holds the drop past the lead-in and says so")
	loading = false
	tape.consume(0.016)
	check(not tape.is_holding(), "the tape drops as soon as the track is loaded")

	loading = true
	var max_wait: float = JuiceProfile.get_default().stinger.audio_wait_max_seconds
	tape.load_tape(30.0, "", TapeDrop.Kind.TURN, 1)
	tape.consume(lead + max_wait - 0.1)
	check(tape.is_holding(), "the wait for a slow track lasts up to audio_wait_max_seconds")
	tape.consume(0.2)
	check(not tape.is_holding(), "then the tape drops anyway")
	loading = false


func _check_pause_and_early_end() -> void:
	print("\n[GROUP] pause, early end")
	var lead: float = _lead(TapeDrop.Kind.TURN)
	tape.load_tape(30.0, "", TapeDrop.Kind.TURN, 1)
	pause_sync.paused_by_name = "Qualcuno"
	tape.consume(lead + 1.0)
	check(tape.is_holding(), "a paused match freezes the lead-in")
	pause_sync.paused_by_name = ""
	tape.consume(lead + 0.1)
	check(not tape.is_holding(), "the count-in goes on after the pause")

	tape.load_tape(30.0, "", TapeDrop.Kind.TURN, 1)
	cassette.pause_playback("RISPOSTA")
	tape.end_hold()
	check(not tape.is_holding() and not cassette.is_armed() and not cassette.is_playing, "a phase that moves on early ends the hold and keeps the paused tape paused")
	cassette.resume_playback()
	check(cassette.is_playing, "the tape resumes as usual afterwards")

	tape.load_tape(30.0, "", TapeDrop.Kind.TURN, 1)
	cassette.start_playback(10.0, "")
	check(tape.consume(0.3) == 0.3 and not tape.is_holding(), "a phase that starts the cassette itself ends the hold")


func _check_kinds() -> void:
	print("\n[GROUP] kinds")
	check(_lead(TapeDrop.Kind.TRACK) == 0.0 and _lead(TapeDrop.Kind.PHASE) < _lead(TapeDrop.Kind.TURN), "a track change has no count-in, a phase a shorter one than a turn")
	tape.load_tape(20.0, "", TapeDrop.Kind.TRACK)
	check(tape.is_holding(), "a new track still waits until it is loaded")
	tape.consume(0.016)
	check(not tape.is_holding() and cassette.is_playing, "and drops at once when it is")
	tape.load_tape(20.0, "", TapeDrop.Kind.NONE)
	check(not tape.is_holding() and cassette.is_playing and not cassette.is_armed(), "NONE starts the cassette at once")
	tape.hold_clock(TapeDrop.Kind.PHASE, 1)
	cassette.start_playback(5.0, "")
	tape.consume(0.016)
	check(tape.is_holding(), "hold_clock holds without the cassette: a preview playing does not end it")
	tape.consume(_lead(TapeDrop.Kind.PHASE))
	check(not tape.is_holding(), "and drops on its own lead-in")


func _check_stinger() -> void:
	print("\n[GROUP] stinger tiers")
	var hint: Label = stinger.get_node("Center/PlateBox/Panel/Pad/VBox/Hint") as Label
	var count_in: Control = stinger.get_node("Center/PlateBox/Panel/Pad/VBox/CountIn") as Control
	tape.load_tape(30.0, "", TapeDrop.Kind.TURN, 1)
	stinger.play_turn(true, "Io")
	check(stinger.visible and count_in.visible and hint.visible and hint.text == tr("STINGER_SKIP_HINT"), "my banner counts in and says a click starts at once")
	tape.request_skip()
	tape.consume(JuiceProfile.get_default().stinger.skip_min_seconds)
	check(not stinger.is_showing(), "the drop sends my banner away")
	stinger.dismiss()

	var seat: Control = Control.new()
	seat.position = Vector2(100.0, 900.0)
	seat.size = Vector2(200.0, 80.0)
	add_child(seat)
	tape.load_tape(30.0, "", TapeDrop.Kind.TURN, 2)
	stinger.play_turn(false, "Anna", "", seat)
	check(stinger.visible and not hint.visible, "a spectator gets no early-start hint")
	await get_tree().create_timer(0.3).timeout
	var backdrop: ColorRect = stinger.get_node("Backdrop") as ColorRect
	check(backdrop.modulate.a <= JuiceProfile.get_default().stinger.spectator_backdrop_alpha + 0.01, "a spectator's banner does not dim the table")
	tape.request_skip()
	tape.consume(_lead(TapeDrop.Kind.TURN))
	var center: Control = stinger.get_node("Center") as Control
	await get_tree().create_timer(JuiceProfile.get_default().stinger.flight.duration * 0.5).timeout
	check(center.position.y > JuiceProfile.get_default().stinger.spectator_offset.y, "on the drop the spectator banner flies towards the seat")
	await get_tree().create_timer(1.0).timeout
	check(not stinger.visible and center.position == Vector2.ZERO, "it lands, hides and resets")
