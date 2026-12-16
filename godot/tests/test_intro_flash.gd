extends Node

## *Intro Flash* (docs/GAME_DESIGN_PROPOSALS.md §1.2): the booking race, the point tiers of the
## continuous track and the points, then a solo match driven through the scene.
##
## Run: godot --headless --path godot res://tests/test_intro_flash.tscn

var failures: int = 0

func check(value: bool, label: String) -> void:
	print("[ok] " if value else "[FAIL] ", label)
	if not value:
		failures += 1

func _ready() -> void:
	_check_match()
	var container: Control = Control.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)
	OverlayManager.modal_container = container
	await _check_scene()
	OverlayManager.modal_container = null
	GameRules.set_mode(GameRules.GameModeType.CLASSIC)
	print("INTRO FLASH RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)

func _check_match() -> void:
	print("\n[GROUP] IntroFlashMatch")
	var mode := IntroFlashGameMode.new()
	var state := IntroFlashMatch.new()
	state.setup(mode, [1, 2, 3])
	var card: Card = Card.from_dict({"title": "Bohemian Rhapsody", "artist": "Queen", "year": 1975, "url": "x"})
	check(mode.track_seconds == 30.0 and mode.tier_ends() == [5.0, 10.0, 20.0, 30.0], "a track plays 30 s, in tiers ending at 5, 10, 20 and 30 s")
	check(mode.points_at(0.0) == 4 and mode.points_at(5.0) == 4 and mode.points_at(5.1) == 3 and mode.points_at(15.0) == 2 and mode.points_at(29.0) == 1 and mode.points_at(99.0) == 1, "a right answer is worth 4, 3, 2 or 1 by the second it was booked at")
	state.start_track(card)
	check(state.phase == IntroFlashMatch.PLAYING and state.position == 0.0 and state.run == 0, "a track starts playing from its beginning")
	state.advance(2.0)
	check(state.book(2, 1) and not state.book(3, 1), "the first booking wins the race, the second is refused")
	state.advance(5.0)
	check(state.position == 2.0 and state.booked_at == 2.0, "the track stands still while somebody answers")
	check(state.answer(3, "Queen", 1).is_empty(), "only the booker answers")
	var wrong: Dictionary = state.answer(2, "Abba", 1)
	check(not wrong["right"] and state.locked_out.has(2) and not state.can_book(2), "a wrong answer locks the booker out of the track")
	check(state.phase == IntroFlashMatch.PLAYING and state.run == 1 and state.position == 2.0, "and the track goes on from the same spot, without starting over")
	state.advance(4.0)
	check(state.book(3, 1), "another player books")
	var right: Dictionary = state.answer(3, "queen", 1)
	check(right["right"] and right["points"] == 3 and state.scores[3] == 3, "the artist is enough; six seconds in is worth 3")
	state.start_track(card)
	state.advance(1.0)
	check(state.locked_out.is_empty() and state.book(2, 2), "a new track frees the locked-out players")
	check(state.answer(2, "bohemian rapsody", 2)["points"] == 4, "a small typo of the title still counts, 4 in the first seconds")
	state.start_track(card)
	state.advance(29.0)
	check(not state.is_time_up(), "29 seconds of 30 are not the whole track")
	state.advance(5.0)
	check(state.is_time_up() and state.position == 30.0, "the track ends after 30 s, and no further")
	var lonely := IntroFlashMatch.new()
	lonely.setup(mode, [1])
	lonely.start_track(card)
	lonely.book(1, 1)
	lonely.answer(1, "", 1)
	check(lonely.all_locked_out(), "with everybody locked out there is nothing left to play for")
	var short := IntroFlashGameMode.new()
	short.from_dict({"track_seconds": 20.0})
	var short_ends: Array[float] = short.tier_ends()
	check(is_equal_approx(short_ends[0], 20.0 / 6.0) and is_equal_approx(short_ends[2], 40.0 / 3.0) and is_equal_approx(short_ends[3], 20.0) and short.to_dict()["track_seconds"] == 20.0, "the tiers scale with the length of the track, a rule")
	_check_penalty(mode, card)
	_check_ready(mode, card)
	_check_booking_race(mode, card)

## GAME_AUDIT §3.9: a wrong answer in the first two tiers costs `wrong_penalty`.
func _check_penalty(mode: IntroFlashGameMode, card: Card) -> void:
	var state := IntroFlashMatch.new()
	state.setup(mode, [1, 2])
	state.start_track(card)
	state.advance(1.0)
	state.book(1, 1)
	var wrong: Dictionary = state.answer(1, "Abba", 1)
	check(wrong["penalty"] == 1 and state.scores[1] == -1 and state.locked_out[1] == 1, "a wrong answer at the start costs a point, below zero too")
	state.book(2, 1)
	state.answer(2, "", 1)
	check(state.scores[2] == -1, "running out of time is as wrong as a wrong answer")
	state.start_track(card)
	state.advance(12.0)
	state.book(1, 2)
	check(state.answer(1, "Abba", 2)["penalty"] == 0 and state.scores[1] == -1, "from the third tier on a wrong answer is free")
	var lenient := IntroFlashGameMode.new()
	lenient.from_dict({"wrong_penalty": 0})
	state.setup(lenient, [1])
	state.start_track(card)
	state.book(1, 1)
	check(state.answer(1, "Abba", 1)["penalty"] == 0 and state.scores[1] == 0, "a rule of 0 turns the penalty off")
	var restored := IntroFlashGameMode.new()
	restored.from_dict({"wrong_penalty": 3})
	check(restored.to_dict()["wrong_penalty"] == 3 and IntroFlashGameMode.new().wrong_penalty == 1, "the penalty is a rule, 1 by default")

## A booker who leaves. (Waiting for every human's track is `TapeDrop`'s job, GAME_AUDIT §2.5,
## tested in the scene below and in test_tape_drop.)
func _check_ready(mode: IntroFlashGameMode, card: Card) -> void:
	var state := IntroFlashMatch.new()
	state.setup(mode, [1, 2, 3])
	state.start_track(card)
	state.remove_peer(2)
	state.start_track(card)
	state.book(1, 2)
	check(state.remove_peer(1) and state.phase == IntroFlashMatch.PLAYING and state.booker == 0, "a booker who leaves lets the track go on")

## GAME_AUDIT §2.5: the smallest believed booking time wins, not the first packet to arrive.
func _check_booking_race(mode: IntroFlashGameMode, card: Card) -> void:
	check(is_equal_approx(IntroFlashMatch.clamp_booking_time(0.6, 1.0, 0.2), 0.75), "a claim earlier than the round trip allows is moved up to it")
	check(is_equal_approx(IntroFlashMatch.clamp_booking_time(-3.0, 0.02, 0.0), 0.0), "a claim is never negative")
	check(is_equal_approx(IntroFlashMatch.clamp_booking_time(9.0, 1.0, 0.0), 1.05), "a claim is never later than what the host has seen")
	check(is_equal_approx(IntroFlashMatch.clamp_booking_time(0.82, 1.0, 0.2), 0.82), "an honest claim is kept")
	var state := IntroFlashMatch.new()
	state.setup(mode, [1, 2, 3])
	state.start_track(card)
	state.advance(1.0)
	# The host (1) books at once at 0.9 s; the guest (2) pressed at 0.8 s on its own clock, and its
	# booking reaches the host 0.1 s later, at 1.0 s.
	check(state.offer_booking(1, 1, 0, 0.9, 0.9, 0.0) and state.booking_window_open(), "the first booking opens the window")
	check(not state.offer_booking(1, 1, 0, 0.1, 0.95, 0.0), "one booking per player and window")
	check(not state.offer_booking(3, 1, 1, 0.5, 0.95, 0.0), "a booking made in another run of the track is refused")
	check(state.offer_booking(2, 1, 0, 0.8, 1.0, 0.2) and not state.all_bookable_offered(), "a later packet still enters the window")
	check(state.tick_booking_window(0.1) == 0 and state.phase == IntroFlashMatch.PLAYING, "the window stays open for its time")
	check(state.tick_booking_window(IntroFlashMatch.BOOKING_WINDOW_SECONDS) == 2 and state.booker == 2 and state.phase == IntroFlashMatch.BOOKED, "the guest who pressed first wins, although the host's packet came first")
	check(is_equal_approx(state.booked_at, 0.8), "the answer is worth the second the winner booked at")
	state.start_track(card)
	state.advance(1.0)
	state.offer_booking(1, 2, 0, 0.9, 0.9, 0.0)
	state.offer_booking(2, 2, 0, 0.0, 1.0, 0.0)
	check(state.close_booking_window() == 1, "a cheater claiming 0 s is clamped and loses to an honest earlier press")
	state.start_track(card)
	state.advance(1.0)
	state.offer_booking(1, 3, 0, 0.5, 0.5, 0.0)
	state.offer_booking(2, 3, 0, 0.5, 0.5, 0.0)
	state.offer_booking(3, 3, 0, 0.6, 0.6, 0.0)
	check(state.all_bookable_offered() and state.close_booking_window() == 1, "everybody booked: the window can close at once; a tie goes to the first arrival")

func _check_scene() -> void:
	print("\n[GROUP] IntroFlashScene")
	GameRules.set_mode(GameRules.GameModeType.INTRO_FLASH)
	var mode: IntroFlashGameMode = GameRules.active_mode as IntroFlashGameMode
	mode.tracks_per_match = 2
	NetworkManager.players = {1: {"name": "Host"}}
	GameSession.selected_deck_path = "res://data/decks/megamix-1.json"
	var scene: IntroFlashScene = load("res://scenes/app/IntroFlashScene.tscn").instantiate() as IntroFlashScene
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	check(scene.match_state != null, "the host starts the match")
	scene._start_track()
	check(scene.phase == "PREPARE" and scene.book_button.disabled, "the track loads before anybody can book")
	check(scene.tape_drop.is_holding() and AudioDirector.has_stream(), "the handoff holds the track while it loads")
	# The track plays on the drop: the lead-in, plus the wait for the track if it is slow.
	for frame: int in 120:
		if scene.phase != "PREPARE":
			break
		scene._process(0.1)
		await get_tree().process_frame
	check(scene.phase == IntroFlashMatch.PLAYING and scene.playing and scene.tier == 0 and not scene.book_button.disabled, "the track plays and booking opens")
	# Regression (playtest 2026-10-19): the cassette's own countdown ends with the track and used to
	# stop it for good, so the next track could not be played.
	scene.cassette._process(mode.track_seconds + 0.1)
	check(AudioDirector.has_stream() and AudioDirector.is_paused, "the end of the cassette's countdown only pauses the track")
	scene.cassette.resume_playback()
	scene._process(7.0)
	check(scene.tier == 1 and scene.match_state.position >= 7.0 and scene.playing, "seven seconds in, the track goes on in the second tier")
	scene._request_book()
	check(scene.phase == IntroFlashMatch.BOOKED and scene.booker == 1 and scene.answer_panel.visible and not scene.playing, "booking pauses the track and opens my answer field")
	var booked_position: float = scene.match_state.position
	scene._process(3.0)
	check(is_equal_approx(scene.match_state.position, booked_position), "the track stands still while I answer")
	scene.answer_input.text = scene.match_state.card.artist
	scene._submit_answer()
	check(scene.phase == IntroFlashMatch.REVEAL and int(scene.scores[1]) == 3, "the right artist seven seconds in scores 3")
	scene._process(mode.verdict_cooldown_seconds + 0.1)
	check(scene.track_number == 2 and scene.phase == "PREPARE", "the next track loads after the reveal")
	for step: int in 80:
		if scene.phase == IntroFlashMatch.REVEAL:
			break
		scene._process(1.0)
	check(scene.phase == IntroFlashMatch.REVEAL and scene.last_reveal["winner"] == 0, "nobody booked: the whole track plays and is revealed")
	scene._process(mode.verdict_cooldown_seconds + 0.1)
	await get_tree().process_frame
	check(scene.match_over and scene.podium != null, "the last track opens the podium")
	scene.on_exit()
	scene.queue_free()
	await get_tree().process_frame
