extends Node

## The shared Musicabanda/MusicQuiz UI components: PowerCard, TokenWallet,
## ActiveEffectsStrip and the points mode of PlayerSeat. Exercises the public API
## and checks the theme roles each state ends up with.
##
## Run: godot --headless --path godot res://tests/test_ui_components.tscn

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


## The new translation keys may not be in strings.csv yet; this makes the test
## independent of that and still goes through the real tr() path.
func _register_texts() -> void:
	var texts: Dictionary = {
		"PWR_RECHARGE": "RECHARGE %ds",
		"PWR_NOT_ENOUGH": "NOT ENOUGH",
		"WALLET_TITLE": "YOUR TOKENS",
		"FX_FROM": "from %s",
		"SEAT_POINTS": "%d POINTS",
	}
	for locale: String in ["it", "en", "es"]:
		var translation: Translation = Translation.new()
		translation.locale = locale
		for key: String in texts:
			translation.add_message(key, texts[key])
		TranslationServer.add_translation(translation)


func _click_event() -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event


func _make_card(effect: String, cost: int) -> PowerCard:
	var card: PowerCard = load("res://scenes/ui/PowerCard.tscn").instantiate() as PowerCard
	add_child(card)
	card.setup(effect, "Hide titles", "Hides the song titles", cost)
	return card


func _test_power_card() -> void:
	var card: PowerCard = _make_card("pitch", 3)
	var hovers: Array = []
	var unhovers: Array = []
	var activations: Array = []
	card.hovered.connect(func(effect: String, cost: int) -> void: hovers.append([effect, cost]))
	card.unhovered.connect(func(effect: String) -> void: unhovers.append(effect))
	card.activated.connect(func(effect: String) -> void: activations.append(effect))
	await get_tree().process_frame
	check(card.custom_minimum_size == Vector2(170, 150), "PowerCard asks for 170x150")
	check((card.get_node("%Title") as Label).text == "HIDE TITLES", "title is shown upper-case")
	check((card.get_node("%Title") as Label).autowrap_mode != TextServer.AUTOWRAP_OFF, "title wraps")
	check((card.get_node("%Description") as Label).text == "Hides the song titles", "description is shown")

	# READY: purple card, yellow coins, hover and click work.
	card.set_state(10, 0.0, 0.0, true)
	check(card.get_state() == PowerCard.State.READY, "enough tokens and allowed is READY")
	check(card.theme_type_variation == &"PowerCard", "READY uses the purple card role")
	var coins: HBoxContainer = card.get_node("%Coins") as HBoxContainer
	check(coins.get_child_count() == 3, "one coin dot per token of the price")
	check((coins.get_child(0) as Panel).theme_type_variation == &"PowerCoin", "READY coins are yellow")
	check((card.get_node("%CostLabel") as Label).text == "3", "the cost number is shown")
	check(not (card.get_node("%Caption") as Label).visible, "READY has no caption")
	card.mouse_entered.emit()
	check(hovers == [["pitch", 3]], "hovering a READY card emits hovered(effect, cost)")
	check(card.theme_type_variation == &"PowerCardHover", "hover turns the border yellow")
	check((coins.get_child(0) as Panel).theme_type_variation == &"PowerCoinSpend", "hover turns the coins pink")
	await get_tree().create_timer(0.4).timeout
	check(absf(card.scale.x - JuiceProfile.get_default().power_card.hover.scale) < 0.01, "hover scales the card up")
	check(is_equal_approx(card.pivot_offset.y, card.size.y), "the card scales from its bottom edge")
	card.gui_input.emit(_click_event())
	check(activations == ["pitch"], "clicking a READY card emits activated")
	card.mouse_exited.emit()
	check(unhovers == ["pitch"], "leaving emits unhovered")
	check(card.theme_type_variation == &"PowerCard", "leaving restores the purple border")
	card.mouse_exited.emit()
	check(unhovers.size() == 1, "leaving twice emits unhovered once")

	# POOR: dimmed, grey coins, pink caption, no signals.
	hovers.clear()
	activations.clear()
	card.set_state(2, 0.0, 0.0, true)
	check(card.get_state() == PowerCard.State.POOR, "fewer tokens than the cost is POOR")
	check(card.theme_type_variation == &"PowerCardDim", "POOR dims the card")
	check((coins.get_child(0) as Panel).theme_type_variation == &"PowerCoinOff", "POOR coins are grey")
	var caption: Label = card.get_node("%Caption") as Label
	check(caption.visible and caption.text == tr("PWR_NOT_ENOUGH"), "POOR shows the not-enough caption")
	check(caption.theme_type_variation == &"PowerCaptionPoor", "the POOR caption is pink")
	card.mouse_entered.emit()
	card.gui_input.emit(_click_event())
	check(hovers.is_empty() and activations.is_empty(), "a POOR card neither hovers nor activates")
	card.mouse_exited.emit()

	# COOLDOWN: the bar shrinks and the caption counts the seconds.
	card.set_state(10, 2.5, 5.0, true)
	var bar: ProgressBar = card.get_node("%CooldownBar") as ProgressBar
	check(card.get_state() == PowerCard.State.COOLDOWN, "a running cooldown is COOLDOWN")
	check(bar.visible and is_equal_approx(bar.value, 0.5), "the bar shows left / total")
	check(caption.text == tr("PWR_RECHARGE") % 3, "the caption rounds the seconds up")
	check(caption.theme_type_variation == &"PowerCaptionRecharge", "the cooldown caption is cyan")
	check(not (card.get_node("%CostRow") as Control).visible, "COOLDOWN replaces the price with the bar")
	card.set_state(10, 1.2, 5.0, true)
	check(is_equal_approx(bar.value, 0.24) and caption.text == tr("PWR_RECHARGE") % 2, "bar and seconds follow the cooldown")
	card.mouse_entered.emit()
	card.gui_input.emit(_click_event())
	check(hovers.is_empty() and activations.is_empty(), "a recharging card neither hovers nor activates")

	# The cooldown ends under a resting mouse: the card becomes READY and hovered.
	card.set_state(10, 0.0, 5.0, true)
	check(card.get_state() == PowerCard.State.READY, "cooldown over is READY again")
	check(hovers == [["pitch", 3]], "a card that becomes READY under the mouse emits hovered")
	# ...and leaving READY while hovered tells the wallet to stop previewing.
	card.set_state(1, 0.0, 5.0, true)
	check(unhovers.size() == 2 and card.theme_type_variation == &"PowerCardDim", "turning POOR while hovered emits unhovered")
	card.mouse_exited.emit()

	# LOCKED: dimmed and silent.
	card.set_state(10, 0.0, 0.0, false)
	check(card.get_state() == PowerCard.State.LOCKED, "not allowed is LOCKED")
	check(not caption.visible and card.theme_type_variation == &"PowerCardDim", "LOCKED is dimmed with no caption")
	check((card.get_node("%Title") as Label).theme_type_variation == &"PowerTitleDim", "LOCKED dims the title")
	card.set_state(1, 0.0, 0.0, false)
	check(card.get_state() == PowerCard.State.POOR, "poor wins over locked")
	card.set_state(1, 3.0, 4.0, false)
	check(card.get_state() == PowerCard.State.COOLDOWN, "cooldown wins over poor")

	# punch() settles back to rest.
	card.set_state(10, 0.0, 0.0, true)
	card.punch()
	check(card.scale.x > 1.0, "punch() pops the card")
	await get_tree().create_timer(0.8).timeout
	check(is_equal_approx(card.scale.x, 1.0) and card.modulate == Color.WHITE, "punch() settles back")

	# A huge price still fits the card; setup before the node is ready is buffered.
	var late: PowerCard = load("res://scenes/ui/PowerCard.tscn").instantiate() as PowerCard
	late.setup("crazy", "Crazy", "Chaos", 10)
	late.set_state(10, 0.0, 0.0, true)
	add_child(late)
	check((late.get_node("%Coins") as Control).get_child_count() == PowerCard.MAX_COIN_DOTS, "coin dots are capped")
	check((late.get_node("%CostLabel") as Label).text == "10", "the number still shows the real cost")
	check(late.get_state() == PowerCard.State.READY, "state set before _ready is applied in _ready")
	late.hide()
	card.queue_free()
	late.queue_free()


func _test_wallet() -> void:
	var wallet: TokenWallet = load("res://scenes/ui/TokenWallet.tscn").instantiate() as TokenWallet
	wallet.set_tokens(7, 10)
	add_child(wallet)
	await get_tree().process_frame
	var count: Label = wallet.get_node("%Count") as Label
	var preview: Label = wallet.get_node("%Preview") as Label
	var dots: Container = wallet.get_node("%Dots") as Container
	check(wallet.custom_minimum_size == Vector2(260, 150), "TokenWallet asks for 260x150")
	check(count.text == "7", "set_tokens before _ready is applied in _ready")
	check(dots.get_child_count() == 10, "one dot per slot")
	check((dots.get_child(6) as Panel).theme_type_variation == &"PowerCoin", "owned dots are yellow")
	check((dots.get_child(7) as Panel).theme_type_variation == &"PowerCoinOff", "empty slots are grey")
	check(preview.text.is_empty(), "no preview at rest")
	# A Label translates its text key when it draws, so the stored text stays the key.
	check((wallet.get_node("Column/Caption") as Label).text == "WALLET_TITLE" and tr("WALLET_TITLE") != "WALLET_TITLE", "the caption is the wallet title key, which resolves")

	wallet.preview_spend(5)
	check(preview.text == "→ 2", "preview_spend shows what is left after the spend")
	check((dots.get_child(1) as Panel).theme_type_variation == &"PowerCoin", "dots that stay are yellow")
	check((dots.get_child(2) as Panel).theme_type_variation == &"PowerCoinSpend", "the last `cost` owned dots turn pink")
	check((dots.get_child(6) as Panel).theme_type_variation == &"PowerCoinSpend", "...up to the last owned one")
	check((dots.get_child(7) as Panel).theme_type_variation == &"PowerCoinOff", "empty slots stay grey")
	wallet.preview_spend(5)
	wallet.clear_preview()
	check(preview.text.is_empty(), "clear_preview empties the preview")
	check((dots.get_child(2) as Panel).theme_type_variation == &"PowerCoin", "clear_preview restores the dots")
	wallet.clear_preview()
	wallet.preview_spend(0)
	check(preview.text.is_empty(), "a zero cost is no preview")

	# Loss: pink digits and a punch; gain: bright punch; both settle.
	wallet.set_tokens(4, 10)
	check(count.text == "4" and count.theme_type_variation == &"WalletCountLoss", "a loss turns the digits pink")
	check(count.scale.x > 1.0, "a loss punches the number")
	await get_tree().create_timer(0.8).timeout
	check(count.theme_type_variation == &"WalletCount" and is_equal_approx(count.scale.x, 1.0), "the loss punch settles back")
	wallet.set_tokens(6, 10)
	check(count.text == "6" and count.modulate.r > 1.0, "a gain flashes bright")
	await get_tree().create_timer(0.8).timeout
	check(count.modulate == Color.WHITE and count.rotation == 0.0, "the gain flash settles back")
	wallet.set_tokens(6, 10)
	count.scale = Vector2.ONE
	wallet.set_tokens(6, 10)
	check(is_equal_approx(count.scale.x, 1.0), "repeating a value does not replay the punch")
	wallet.preview_spend(2)
	check(preview.text == "→ 4", "the preview follows the count")
	wallet.set_tokens(3, 10)
	check(preview.text == "→ 1", "the preview follows a count change")
	wallet.clear_preview()

	# More slots than fit: smaller dots, count clamped to the slots.
	wallet.set_tokens(99, 20)
	check(dots.get_child_count() == 20 and count.text == "20", "a new slot count rebuilds the dots and clamps the count")
	check((dots.get_child(0) as Control).custom_minimum_size.x < 18.0, "many slots get smaller dots")
	wallet.queue_free()


## Rules allow 1-30 tokens: the wallet must keep its width and show every dot.
func _test_wallet_slots() -> void:
	var reference_size: Vector2 = Vector2.ZERO
	for slots: int in [10, 20, 30]:
		var wallet: TokenWallet = load("res://scenes/ui/TokenWallet.tscn").instantiate() as TokenWallet
		add_child(wallet)
		wallet.set_tokens(slots - 3, slots)
		await get_tree().process_frame
		await get_tree().process_frame
		var dots: GridContainer = wallet.get_node("%Dots") as GridContainer
		var smallest: float = 1000.0
		for dot: Node in dots.get_children():
			smallest = minf(smallest, (dot as Control).custom_minimum_size.x)
		var content_width: float = wallet.size.x - 36.0
		if slots == 10:
			reference_size = wallet.size
		check(dots.get_child_count() == slots, "%d slots: every dot is present" % slots)
		check(wallet.size.x == 260.0, "%d slots: the wallet stays 260 px wide" % slots)
		check(dots.get_combined_minimum_size().x <= content_width, "%d slots: the dots fit inside the wallet" % slots)
		check(smallest >= TokenWallet.DOT_SIZE_MIN, "%d slots: dots stay legible (smallest %d px)" % [slots, int(smallest)])
		check(is_equal_approx(wallet.size.y, reference_size.y), "%d slots: the wallet keeps its height" % slots)
		check((dots.get_child(slots - 4) as Panel).theme_type_variation == &"PowerCoin" and (dots.get_child(slots - 1) as Panel).theme_type_variation == &"PowerCoinOff", "%d slots: owned and empty dots are styled" % slots)
		if slots == 30:
			check(dots.columns == 15, "30 slots wrap into two even rows")
		wallet.queue_free()


func _chip_label(strip: ActiveEffectsStrip, chip_index: int, label_index: int) -> Label:
	return strip.get_child(chip_index).get_child(0).get_child(label_index) as Label


func _test_strip() -> void:
	var strip: ActiveEffectsStrip = load("res://scenes/ui/ActiveEffectsStrip.tscn").instantiate() as ActiveEffectsStrip
	add_child(strip)
	await get_tree().process_frame
	check(strip.get_combined_minimum_size().y >= 44.0, "an empty strip keeps its height")
	strip.add_effect("pitch", "Pitch", "Marco", 2.0)
	check(strip.get_effect_count() == 1 and strip.has_effect("pitch"), "add_effect shows a chip")
	check(strip.get_child(0).theme_type_variation == &"EffectChip", "the chip uses the purple chip role")
	check(_chip_label(strip, 0, 0).text == "PITCH", "the chip title is upper-case")
	check(_chip_label(strip, 0, 1).text == tr("FX_FROM") % "Marco", "the chip names the sender")
	check(_chip_label(strip, 0, 2).text == "2s", "the chip shows the seconds left")
	strip.add_effect("crazy", "Crazy", "Anna", 5.0)
	check(strip.get_effect_count() == 2 and strip.get_child_count() == 2, "a second effect gets its own chip")
	strip.add_effect("pitch", "Pitch+", "Luca", 4.0)
	check(strip.get_effect_count() == 2 and strip.get_child_count() == 2, "the same effect replaces its chip")
	check(_chip_label(strip, 0, 0).text == "PITCH+" and _chip_label(strip, 0, 1).text == tr("FX_FROM") % "Luca", "the replacement keeps its place and shows the new data")
	check(_chip_label(strip, 0, 2).text == "4s", "the replacement restarts the timer")

	# Ticking by itself.
	await get_tree().create_timer(1.3).timeout
	check(_chip_label(strip, 0, 2).text == "3s", "the seconds tick down by themselves")

	strip.remove_effect("crazy")
	check(not strip.has_effect("crazy") and strip.get_effect_count() == 1, "remove_effect forgets the effect at once")
	await get_tree().create_timer(0.5).timeout
	check(strip.get_child_count() == 1, "the removed chip leaves the row after shrinking out")
	strip.remove_effect("nope")
	check(strip.get_effect_count() == 1, "removing an unknown effect does nothing")

	# Expiry removes the chip.
	strip.add_effect("short", "Short", "", 0.3)
	check(not _chip_label(strip, 1, 1).visible, "an empty sender hides the from caption")
	await get_tree().create_timer(0.9).timeout
	check(not strip.has_effect("short") and strip.get_child_count() == 1, "a chip removes itself at zero")
	strip.add_effect("none", "None", "x", 0.0)
	check(not strip.has_effect("none"), "a zero duration shows no chip")

	strip.clear()
	check(strip.get_effect_count() == 0 and strip.get_child_count() == 0, "clear() drops every chip")
	check(strip.get_combined_minimum_size().y >= 44.0, "a cleared strip keeps its height")
	strip.remove_effect("pitch")
	strip.queue_free()


func _make_seat(peer: int) -> PlayerSeat:
	var seat: PlayerSeat = load("res://scenes/ui/PlayerSeat.tscn").instantiate() as PlayerSeat
	seat.setup(peer, "Anna", peer == 1)
	return seat


func _test_seat() -> void:
	# Classic stays as it was.
	var classic: PlayerSeat = _make_seat(2)
	add_child(classic)
	classic.set_cards(3, 10)
	await get_tree().process_frame
	check(classic.avatar.sprite_offset == classic._fx().sticker_offset and classic.avatar.sprite_offset.x < 0.0, "seat avatar is shifted left to clear the score")
	check(classic.score_label.text == "♪ 3/10", "Classic still shows the note counter")
	check(classic.pips_box.visible and classic.tokens_label.visible, "Classic still shows pips and tokens")
	check(classic.score_label.theme_type_variation == &"PlayerSeatScore", "Classic keeps the muted score role")

	# Points mode set before the seat is ready is applied in _ready.
	var seat: PlayerSeat = _make_seat(1)
	seat.set_points(3)
	seat.set_tokens_visible(false)
	add_child(seat)
	await get_tree().process_frame
	check(seat.score_label.text == tr("SEAT_POINTS") % 3, "set_points before _ready shows the points")
	check(seat.score_label.theme_type_variation == &"PlayerSeatPoints", "points use the stronger role")
	check(not seat.pips_box.visible, "points mode hides the pips")
	check(not seat.tokens_label.visible, "set_tokens_visible(false) hides the tokens")

	seat.set_points(5)
	check(seat.score_label.text == tr("SEAT_POINTS") % 5, "set_points updates the label")
	check(seat.score_label.scale.x > 1.0 and seat.score_label.modulate.r > 1.0, "gaining points punches the label")
	await get_tree().create_timer(0.8).timeout
	check(is_equal_approx(seat.score_label.scale.x, 1.0) and seat.score_label.modulate == Color.WHITE, "the punch settles back")
	seat.set_points(5)
	check(is_equal_approx(seat.score_label.scale.x, 1.0), "repeating the points does not replay the punch")
	seat.set_points(2)
	check(seat.score_label.text == tr("SEAT_POINTS") % 2 and is_equal_approx(seat.score_label.scale.x, 1.0), "losing points updates without a punch")
	seat.set_cards(4, 10)
	check(seat.score_label.text == tr("SEAT_POINTS") % 2, "set_cards does not overwrite the points")
	seat.set_compact(true)
	check(seat.score_label.visible and not seat.avatar.visible, "compact keeps the points visible")
	seat.set_tokens_visible(true)
	check(seat.tokens_label.visible, "set_tokens_visible(true) shows the tokens again")
	classic.set_compact(true)
	check(not classic.score_label.visible, "compact still hides the Classic counter")
	classic.queue_free()
	seat.queue_free()


func _run() -> void:
	_register_texts()
	await _test_power_card()
	await _test_wallet()
	await _test_wallet_slots()
	await _test_strip()
	await _test_seat()
	print("UI COMPONENTS RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _ready() -> void:
	_run()
