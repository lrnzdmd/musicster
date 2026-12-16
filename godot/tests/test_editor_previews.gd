extends Node

## Contract of the editor previews (docs/REFACTOR_PLAN.md, Phase 2; EditorPreview.gd).
##
## 1. Every previewable component is a `@tool` script whose preview is OFF by default.
## 2. No scene under `res://scenes/` saves a preview turned on: the game never runs one.
## 3. The showcase builds, and every preview button of every component works at runtime.
## 4. A preview button on an inert instance changes nothing.
##
## What runs in the editor itself (inert in GameScene.tscn, live in the showcase) is checked
## by opening the scenes in a headless editor; see the HANDOUT entry of Phase 2.
##
## Run: godot --headless --path godot res://tests/test_editor_previews.tscn

const COMPONENT_SCENES: Array[String] = [
	"res://scenes/ui/PlayerSeat.tscn",
	"res://scenes/ui/TurnClock.tscn",
	"res://scenes/ui/PhaseBanner.tscn",
	"res://scenes/ui/TokenWallet.tscn",
	"res://scenes/ui/PowerCard.tscn",
	"res://scenes/ui/ActiveEffectsStrip.tscn",
	"res://scenes/ui/TimelineSlot.tscn",
	"res://scenes/ui/components/ClipTimeline.tscn",
	"res://scenes/ui/Card.tscn",
	"res://scenes/ui/components/PowerBar.tscn",
	"res://scenes/ui/components/GenreIcons.tscn",
	"res://scenes/ui/components/DominantGenre.tscn",
	"res://scenes/ui/components/VerdictMark.tscn",
	"res://scenes/ui/components/BetToken.tscn",
	"res://scenes/ui/TurnStinger.tscn",
	"res://scenes/ui/components/RecentSongsPanel.tscn",
	"res://scenes/ui/components/BetLedgerPanel.tscn",
	"res://scenes/ui/components/AvatarSticker.tscn",
]
const SHOWCASE: String = "res://tools/juice_showcase.tscn"
const CARD_SHOWCASE: String = "res://tools/card_showcase.tscn"

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	_check_components()
	_check_no_scene_enables_a_preview("res://scenes")
	await _check_showcase()
	await _check_card_showcase()
	await _check_juice_signature()
	await _check_inert_buttons()
	print("EDITOR PREVIEWS RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_components() -> void:
	print("\n[GROUP] every component is a previewable @tool script, preview off by default")
	for path: String in COMPONENT_SCENES:
		var node: Node = (load(path) as PackedScene).instantiate()
		var script: GDScript = node.get_script() as GDScript
		var short: String = path.get_file().get_basename()
		check(script != null and script.is_tool(), "%s is a @tool script" % short)
		check("preview_enabled" in node and node.get("preview_enabled") == false, "%s preview is off by default" % short)
		check(node.has_method("_preview_values") and node.has_method("_apply_preview"), "%s implements the preview hooks" % short)
		check(_tool_buttons(node).size() > 0, "%s offers preview buttons" % short)
		node.free()


## A scene that saved `preview_enabled = true` would run a preview in the game.
func _check_no_scene_enables_a_preview(dir_path: String) -> void:
	print("\n[GROUP] no game scene saves a preview turned on (%s)" % dir_path)
	var offenders: Array[String] = []
	var scanned: int = 0
	for scene_path: String in _scenes_under(dir_path):
		var state: SceneState = (load(scene_path) as PackedScene).get_state()
		scanned += 1
		for node_index: int in state.get_node_count():
			for prop_index: int in state.get_node_property_count(node_index):
				if state.get_node_property_name(node_index, prop_index) == &"preview_enabled" \
						and state.get_node_property_value(node_index, prop_index) == true:
					offenders.append("%s:%s" % [scene_path, state.get_node_path(node_index)])
	check(scanned > 20, "scanned %d scenes" % scanned)
	check(offenders.is_empty(), "no preview enabled in game scenes %s" % ("" if offenders.is_empty() else str(offenders)))


func _check_showcase() -> void:
	print("\n[GROUP] the showcase runs every preview and every button")
	var showcase: Control = (load(SHOWCASE) as PackedScene).instantiate() as Control
	add_child(showcase)
	await _frames(5)

	var previews: Array[Node] = _previews_of(showcase)
	check(previews.size() >= 16, "showcase holds %d previewing components" % previews.size())
	for node: Node in previews:
		check(node.get("preview_enabled") == true, "%s previews in the showcase" % node.name)

	var seat: PlayerSeat = showcase.find_child("SeatActive", true, false) as PlayerSeat
	check(seat != null and seat.name_label.text == "DR. GANJA…", "the seat shows the preview name, clipped like in the game")
	check(seat != null and seat.status_label.text == "IN ASCOLTO", "the seat shows the preview status")
	var clock: TurnClock = showcase.find_child("Clock", true, false) as TurnClock
	check(clock != null and clock._digits.text != TurnClock.IDLE_TEXT, "the clock shows the preview seconds")
	var banner: PhaseBanner = showcase.find_child("Banner", true, false) as PhaseBanner
	check(banner != null and banner.visible and banner.title_label.text == "SCOMMESSE APERTE", "the banner shows the preview phase")
	check(banner != null and banner.countdown_label.visible and banner.countdown_label.text == "5", "the banner shows the preview countdown")
	var expected_states: Dictionary[String, PowerCard.State] = {
		"PowerReady": PowerCard.State.READY, "PowerCooldown": PowerCard.State.COOLDOWN,
		"PowerPoor": PowerCard.State.POOR, "PowerLocked": PowerCard.State.LOCKED,
	}
	for card_name: String in expected_states:
		var card: PowerCard = showcase.find_child(card_name, true, false) as PowerCard
		check(card != null and card.get_state() == expected_states[card_name], "%s shows its preview state" % card_name)
	var open_slot: TimelineSlot = showcase.find_child("SlotOpen", true, false) as TimelineSlot
	check(open_slot != null and open_slot.is_expanded(), "the open slot preview is expanded")
	var bet_slot: TimelineSlot = showcase.find_child("SlotBet", true, false) as TimelineSlot
	check(bet_slot != null and bet_slot.has_bet, "the bet slot preview carries a bet")

	await _check_autoplay(showcase, seat)

	var pressed: int = await _press_every_button(previews)
	check(pressed >= 40, "pressed %d preview buttons without stopping the run" % pressed)
	await get_tree().create_timer(0.6).timeout

	# A few buttons whose effect is easy to read back.
	var wallet: TokenWallet = showcase.find_child("Wallet", true, false) as TokenWallet
	var tokens_before: int = wallet._tokens
	wallet._preview_gain()
	check(wallet._tokens == mini(tokens_before + 1, wallet.preview_max_tokens), "Token +1 reaches the wallet")
	var effects: ActiveEffectsStrip = showcase.find_child("Effects", true, false) as ActiveEffectsStrip
	effects._preview_clear()
	effects._preview_add_effect()
	check(effects.get_effect_count() == 1, "Add effect shows a chip")
	var cards_before: int = seat._cards
	seat._preview_add_card()
	check(seat._cards == seat.preview_cards and seat._cards != cards_before, "Card +1 reaches the seat")
	var slot: TimelineSlot = showcase.find_child("SlotPulse", true, false) as TimelineSlot
	var was_open: bool = slot.is_expanded()
	slot._preview_toggle_open()
	check(slot.is_expanded() != was_open, "Open / fold reshapes the slot")

	showcase.queue_free()
	await _frames(2)


## The autoplay presses buttons by itself, and puts back every value it changed when it stops.
## It is turned off afterwards, so the rest of the checks drive the components alone.
func _check_autoplay(showcase: Node, seat: PlayerSeat) -> void:
	var autoplay: ShowcaseAutoplay = showcase.find_child("Autoplay", true, false) as ShowcaseAutoplay
	check(autoplay != null, "the showcase has an autoplay")
	if autoplay == null:
		return
	var fields_before: Array = seat._preview_values()
	autoplay.interval = 0.05
	await get_tree().create_timer(0.4).timeout
	check(autoplay._cursor > 0 or autoplay._presses.size() == 1, "the autoplay presses preview buttons")
	check(seat._preview_values() != fields_before, "the autoplay changed the first seat")
	autoplay.preview_enabled = false
	check(seat._preview_values() == fields_before, "stopping the autoplay puts the preview values back")
	await _frames(2)


func _check_card_showcase() -> void:
	print("\n[GROUP] the card showcase previews cards, the pile, the bar and the buttons")
	var showcase: Control = (load(CARD_SHOWCASE) as PackedScene).instantiate() as Control
	add_child(showcase)
	await _frames(5)

	var previews: Array[Node] = _previews_of(showcase)
	check(previews.size() >= 14, "card showcase holds %d previewing components" % previews.size())
	for node: Node in previews:
		check(node.get("preview_enabled") == true, "%s previews in the card showcase" % node.name)
	(showcase.find_child("Autoplay", true, false) as ShowcaseAutoplay).preview_enabled = false

	var front: CardUI = showcase.find_child("CardFront", true, false) as CardUI
	check(front != null and front.card_surface.visible and front.year_lbl.text == "1979", "the front card shows its preview credits")
	var back: CardUI = showcase.find_child("CardFaceDown", true, false) as CardUI
	check(back != null and back.card_back.visible and not back.card_surface.visible, "the back card shows its back")
	var tilted: CardUI = showcase.find_child("CardTilted", true, false) as CardUI
	check(tilted != null and not is_zero_approx(tilted.rotation_degrees), "the tilted card leans like on the table")
	var pile: StageDeckPile = showcase.find_child("DeckPile", true, false) as StageDeckPile
	check(pile != null and pile._cards.size() == JuiceProfile.get_default().table.deck_layers(), "the deck pile deals its layers")

	back._preview_flip()
	await get_tree().create_timer(0.5).timeout
	check(back.card_surface.visible and back.preview_front, "Flip turns the back card face up")
	front._preview_verdict_right()
	await get_tree().create_timer(0.8).timeout
	check(is_equal_approx(front.year_banner.scale.x, 1.0), "Verdict pops the banner and settles it")

	var pressed: int = await _press_every_button(previews)
	check(pressed >= 30, "pressed %d preview buttons without stopping the run" % pressed)
	await get_tree().create_timer(0.8).timeout
	showcase.queue_free()
	await _frames(2)


## The editor re-applies a preview when this signature of its juice changes: an edit deep in a
## spec must change it.
func _check_juice_signature() -> void:
	print("\n[GROUP] a juice edit changes the signature the editor previews watch")
	var profile: JuiceProfile = JuiceProfile.new()
	var before: int = EditorPreview.signature(profile)
	await _frames(1)
	check(EditorPreview.signature(profile) == before, "an untouched profile keeps its signature")
	profile.card.flip_open.duration += 0.1
	await _frames(1)
	check(EditorPreview.signature(profile) != before, "a nested TweenSpec edit changes the signature")
	var after_spec: int = EditorPreview.signature(profile)
	profile.table.deck_offsets[0] += Vector2.ONE
	await _frames(1)
	check(EditorPreview.signature(profile) != after_spec, "an array entry edit changes the signature")


## Outside a previewing instance the buttons must not touch the component.
func _check_inert_buttons() -> void:
	print("\n[GROUP] preview buttons do nothing while the preview is off")
	var seat: PlayerSeat = (load("res://scenes/ui/PlayerSeat.tscn") as PackedScene).instantiate() as PlayerSeat
	add_child(seat)
	await _frames(1)
	var cards_before: int = seat.preview_cards
	seat._preview_add_card()
	check(seat.preview_cards == cards_before and seat._cards == -1, "Card +1 is ignored on a seat without preview")
	var banner: PhaseBanner = (load("res://scenes/ui/PhaseBanner.tscn") as PackedScene).instantiate() as PhaseBanner
	add_child(banner)
	await _frames(1)
	banner._preview_replay_entrance()
	check(not banner.visible and banner.title_label.text.is_empty(), "Replay entrance is ignored on a banner without preview")
	var card: CardUI = (load("res://scenes/ui/Card.tscn") as PackedScene).instantiate() as CardUI
	add_child(card)
	await _frames(1)
	var front_before: bool = card.preview_front
	card._preview_flip()
	check(card.preview_front == front_before and not card.is_flipping, "Flip is ignored on a card without preview")
	seat.queue_free()
	banner.queue_free()
	card.queue_free()
	await _frames(1)


## The components the showcase file places (not the cards a pile or a bar builds inside, nor
## the parts of a component's own scene, like the icons of a `DominantGenre`).
func _previews_of(showcase: Node) -> Array[Node]:
	var previews: Array[Node] = []
	for node: Node in showcase.find_children("*", "", true, true):
		if "preview_enabled" in node and node.owner == showcase:
			previews.append(node)
	return previews


## Presses every button of every component, twice, with time to animate in between.
func _press_every_button(previews: Array[Node]) -> int:
	var pressed: int = 0
	for node: Node in previews:
		for button: String in _tool_buttons(node):
			for _round: int in 2:
				(node.get(button) as Callable).call()
				pressed += 1
				await _frames(2)
	return pressed


func _tool_buttons(node: Object) -> Array[String]:
	var names: Array[String] = []
	for prop: Dictionary in node.get_property_list():
		if int(prop["hint"]) == PROPERTY_HINT_TOOL_BUTTON:
			names.append(prop["name"])
	return names


func _scenes_under(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	for file: String in DirAccess.get_files_at(dir_path):
		if file.ends_with(".tscn"):
			found.append(dir_path.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir_path):
		found.append_array(_scenes_under(dir_path.path_join(sub)))
	return found


func _frames(count: int) -> void:
	for _i: int in count:
		await get_tree().process_frame
