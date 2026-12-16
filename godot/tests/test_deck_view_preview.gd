extends Node

## Verification test for DeckViewModal audio preview behavior:
## - Songs not in reproduction display "ASCOLTA" (DV_LISTEN).
## - Clicking "ASCOLTA" on another song stops the previous preview and starts its own.
## - Only the song currently playing displays "FERMA ANTEPRIMA" (DV_STOP).
## Run with: /Applications/Godot.app/Contents/MacOS/Godot --headless --path godot res://tests/test_deck_view_preview.tscn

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
	var modal_scene: PackedScene = load("res://scenes/overlays/DeckViewModal.tscn")
	check(modal_scene != null, "DeckViewModal.tscn loads successfully")

	var modal: DeckViewModal = modal_scene.instantiate() as DeckViewModal
	add_child(modal)
	await get_tree().process_frame

	var card1: Card = Card.from_dict({
		"title": "Song One",
		"artist": "Artist Alpha",
		"year": 1985,
		"spotify_url": "https://example.com/audio1.m4a"
	})
	var card2: Card = Card.from_dict({
		"title": "Song Two",
		"artist": "Artist Beta",
		"year": 1995,
		"spotify_url": "https://example.com/audio2.m4a"
	})
	var card3: Card = Card.from_dict({
		"title": "Song Three",
		"artist": "Artist Gamma",
		"year": 2005,
		"spotify_url": ""
	})

	var deck: Deck = Deck.new()
	deck.name = "Test Deck"
	deck.cards = [card1, card2, card3]
	modal.set_deck(deck)

	# 1. Initial state: Card 1 is inspected, nothing is playing
	check(modal.inspected_card_idx == 0, "Card 1 is initially inspected")
	check(modal.listen_btn.text == tr("DV_LISTEN"), "Initial button text is ASCOLTA")
	check(not modal.is_preview_playing, "No preview playing initially")
	check(modal._playing_card == null, "_playing_card is null initially")

	# Check card preview sizing and hover scale immunity
	check(modal.preview_card.custom_minimum_size == Vector2(210, 315), "Preview card custom_minimum_size is 210x315")
	check(modal.preview_card.scale == Vector2.ONE, "Preview card scale is 1.0 (no zoom hack)")
	check(modal.preview_card.hover_scale_enabled == false, "Preview card hover_scale_enabled is false")
	modal.preview_card._on_mouse_entered()
	check(modal.preview_card.scale == Vector2.ONE, "Preview card does not scale up on mouse entered")
	modal.preview_card._on_mouse_exited()
	check(modal.preview_card.scale == Vector2.ONE, "Preview card does not scale down on mouse exited")

	# 2. Start playing Card 1
	modal._on_listen_pressed()
	check(modal.is_preview_playing, "Preview starts after clicking listen on Card 1")
	check(modal._playing_card == card1, "Card 1 is now _playing_card")
	check(modal.listen_btn.text == tr("DV_STOP"), "Button on playing Card 1 says FERMA ANTEPRIMA")
	check(modal.audio_status_lbl.text == tr("DV_PLAYING"), "Status says IN RIPRODUZIONE")

	# 3. Switch to Card 2 while Card 1 is playing
	modal._select_card(1)
	check(modal.inspected_card_idx == 1, "Inspected card changed to Card 2")
	check(not modal._is_inspected_card_playing(), "Card 2 is not the card in reproduction")
	check(modal.listen_btn.text == tr("DV_LISTEN"), "Card 2 button shows ASCOLTA (not FERMA ANTEPRIMA)")
	check(modal.audio_status_lbl.text == tr("DV_READY"), "Card 2 status shows PRONTO")
	check(modal.is_preview_playing, "Preview is still running (Card 1)")

	# 4. Press ASCOLTA on Card 2: stops Card 1 and launches Card 2 directly
	modal._on_listen_pressed()
	check(modal.is_preview_playing, "Preview is active after clicking Card 2")
	check(modal._playing_card == card2, "Card 2 is now the active _playing_card")
	check(modal.listen_btn.text == tr("DV_STOP"), "Card 2 button now says FERMA ANTEPRIMA")
	check(modal.audio_status_lbl.text == tr("DV_PLAYING"), "Card 2 status says IN RIPRODUZIONE")

	# 5. Switch back to Card 1: should show ASCOLTA
	modal._select_card(0)
	check(modal.listen_btn.text == tr("DV_LISTEN"), "Card 1 shows ASCOLTA while Card 2 is playing")

	# 6. Switch back to Card 2: should show FERMA ANTEPRIMA
	modal._select_card(1)
	check(modal.listen_btn.text == tr("DV_STOP"), "Card 2 shows FERMA ANTEPRIMA when re-inspected")

	# 7. Press FERMA ANTEPRIMA on Card 2: stops playback
	modal._on_listen_pressed()
	check(not modal.is_preview_playing, "Playback stopped")
	check(modal._playing_card == null, "_playing_card cleared")
	check(modal.listen_btn.text == tr("DV_LISTEN"), "Card 2 button reverts to ASCOLTA")
	check(modal.audio_status_lbl.text == tr("DV_READY"), "Card 2 status reverts to PRONTO")

	# 8. Card 3 has no audio
	modal._select_card(2)
	check(modal.listen_btn.disabled, "Button disabled for card with no audio")
	check(modal.audio_status_lbl.text == tr("DV_NO_AUDIO"), "Status says NO AUDIO for Card 3")

	# 9. Cleanup
	modal._stop_audio_playback()
	modal.queue_free()
	await get_tree().process_frame

	print("DECK VIEW PREVIEW TEST RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
