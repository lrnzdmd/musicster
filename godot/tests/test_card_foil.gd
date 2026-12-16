extends Node

## Test suite for holographic foil system, presets, shader uniforms, and reactive physics.
##
## Run: godot --headless --path godot res://tests/test_card_foil.tscn

var failures: int = 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)

func _ready() -> void:
	var developer_skin: StringName = CardSkins.local_skin
	CardSkins.set_local(&"")

	print("\n[GROUP] CardFoilProfile model and 10 iconic TCG presets")
	_test_foil_profile_presets()

	print("\n[GROUP] Card data model serialization and duplication")
	_test_card_model_foil()

	print("\n[GROUP] CardUI node overlay, shader uniforms and reactivity")
	await _test_card_ui_foil_overlay()

	print("\n[GROUP] The player's foil collection, its limit and the unlocked patterns")
	_test_foil_collection()

	print("\n[GROUP] The deck view chooses foils")
	await _test_deck_view_foil()

	CardSkins.set_local(developer_skin)
	print("\nCARD FOIL RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _test_foil_profile_presets() -> void:
	var expected_patterns: Array[int] = [
		CardFoilProfile.Pattern.RAINBOW_SHEEN,
		CardFoilProfile.Pattern.COSMOS_GALAXY,
		CardFoilProfile.Pattern.SECRET_PRISMATIC,
		CardFoilProfile.Pattern.STARLIGHT_CROSSHATCH,
		CardFoilProfile.Pattern.ETCHED_RELIEF,
		CardFoilProfile.Pattern.REVERSE_PILLAR,
		CardFoilProfile.Pattern.GHOST_ETHEREAL,
		CardFoilProfile.Pattern.MOSAIC_DUEL,
		CardFoilProfile.Pattern.GOLD_STAR_GLITTER,
		CardFoilProfile.Pattern.OIL_SLICK_RAISED,
	]
	check(expected_patterns.size() == 10, "exactly 10 iconic foil patterns defined")

	for p: int in expected_patterns:
		var prof: CardFoilProfile = CardFoilProfile.preset(p as CardFoilProfile.Pattern)
		var name_str: String = CardFoilProfile.get_pattern_name(p as CardFoilProfile.Pattern)
		var insp_str: String = CardFoilProfile.get_pattern_inspiration(p as CardFoilProfile.Pattern)
		var path: String = CardFoilProfile.preset_path(p as CardFoilProfile.Pattern)
		check(ResourceLoader.exists(path), "preset %d ships as its own file %s" % [p, path])
		check(prof != null and prof.resource_path == path, "preset %d (%s) loads from its file" % [p, name_str])
		check(prof.pattern == p, "preset %d has matching pattern index" % p)
		check(prof.intensity > 0.0, "preset %d has positive intensity" % p)
		check(not name_str.is_empty() and name_str != "Unknown", "preset %d has name: %s" % [p, name_str])
		check(not insp_str.is_empty(), "preset %d has inspiration credit: %s" % [p, insp_str])


func _test_card_model_foil() -> void:
	var standard_card := Card.new()
	check(standard_card.foil_pattern == -1, "new Card defaults to non-foil (foil_pattern == -1)")
	check(not standard_card.is_foil(), "standard card reports is_foil() == false")

	var dict_standard: Dictionary = standard_card.to_dict()
	check(not dict_standard.has("foilPattern"), "non-foil card omits foilPattern in to_dict for backward compatibility")

	var foil_card: Card = standard_card.with_foil(CardFoilProfile.Pattern.SECRET_PRISMATIC)
	check(foil_card.foil_pattern == CardFoilProfile.Pattern.SECRET_PRISMATIC, "with_foil sets foil_pattern")
	check(foil_card.is_foil(), "foil card reports is_foil() == true")

	var dict_foil: Dictionary = foil_card.to_dict()
	check(dict_foil.has("foilPattern") and dict_foil["foilPattern"] == CardFoilProfile.Pattern.SECRET_PRISMATIC,
		"foil card serializes foilPattern in to_dict")

	var restored: Card = Card.from_dict(dict_foil)
	check(restored.foil_pattern == CardFoilProfile.Pattern.SECRET_PRISMATIC, "from_dict restores foil_pattern")
	check(restored.is_foil(), "restored card is_foil() == true")

	var dup: Card = foil_card.duplicate_full()
	check(dup.foil_pattern == foil_card.foil_pattern, "duplicate_full preserves foil_pattern")

	var pub: Card = foil_card.public_copy("relay://token", "cover://art")
	check(pub.foil_pattern == foil_card.foil_pattern, "public_copy preserves foil_pattern on the wire")


func _test_card_ui_foil_overlay() -> void:
	var card_scene: PackedScene = load("res://scenes/ui/Card.tscn") as PackedScene
	check(card_scene != null, "Card.tscn loads")
	var card_ui: CardUI = card_scene.instantiate() as CardUI
	add_child(card_ui)
	await get_tree().process_frame

	var mat: ShaderMaterial = card_ui.card_surface.material as ShaderMaterial
	check(mat != null and mat.shader != null, "CardSurface has valid internal ShaderMaterial")
	check(bool(mat.get_shader_parameter("foil_active")) == false, "foil_active is false on non-foil card")
	check(card_ui.title_lbl.material == null, "TitleLabel has no foil material on non-foil card")

	var c_foil: Card = Card.from_dict({
		"title": "Master of Puppets",
		"artist": "Metallica",
		"year": 1986,
		"foilPattern": CardFoilProfile.Pattern.COSMOS_GALAXY
	})
	card_ui.setup(c_foil, true) # face up
	await get_tree().process_frame

	check(card_ui.foil_enabled, "setup with foil card enables foil_enabled")
	check(card_ui.foil_pattern == CardFoilProfile.Pattern.COSMOS_GALAXY, "setup assigns correct foil_pattern")
	check(bool(mat.get_shader_parameter("foil_active")) == true, "Internal shader foil_active is true on foil card")
	check(int(mat.get_shader_parameter("foil_pattern")) == CardFoilProfile.Pattern.COSMOS_GALAXY,
		"Internal shader uniform foil_pattern matches COSMOS_GALAXY")
	check(float(mat.get_shader_parameter("foil_art_weight")) > 0.0, "Cosmos Galaxy foils the art/vinyl layer")
	check(is_zero_approx(float(mat.get_shader_parameter("foil_paper_weight"))), "Cosmos Galaxy keeps paper background matte")

	# Test flipping face-down hides CardSurface
	card_ui.flip_to_back()
	await get_tree().create_timer(0.4).timeout
	check(not card_ui.card_surface.visible, "CardSurface is hidden when card is flipped face-down")

	# Test flipping face-up reveals CardSurface
	card_ui.flip_to_front()
	await get_tree().create_timer(0.4).timeout
	check(card_ui.card_surface.visible, "CardSurface is visible when flipped back face-up")

	# Test cycling all 10 patterns updates internal shader parameters and hot-stamped text foil
	for i: int in range(10):
		card_ui.foil_pattern = i as CardFoilProfile.Pattern
		await get_tree().process_frame
		check(int(mat.get_shader_parameter("foil_pattern")) == i,
			"Internal shader uniform foil_pattern updated to %d" % i)
		var preset: CardFoilProfile = CardFoilProfile.preset(i as CardFoilProfile.Pattern)
		if preset.text_foil > 0.0:
			check(card_ui.title_lbl.material is ShaderMaterial,
				"Pattern %d (%s) attaches hot-stamped foil shader to TitleLabel" % [i, CardFoilProfile.get_pattern_name(i as CardFoilProfile.Pattern)])
		else:
			check(card_ui.title_lbl.material == null,
				"Pattern %d (%s) keeps TitleLabel non-foiled" % [i, CardFoilProfile.get_pattern_name(i as CardFoilProfile.Pattern)])

	# Verify reactive motion uniforms update during process on both front shader and text foil shader
	card_ui.foil_pattern = CardFoilProfile.Pattern.SECRET_PRISMATIC
	card_ui.rotation_degrees = 5.0
	card_ui.global_position += Vector2(100.0, 50.0)
	card_ui._process(0.016)
	var tilt_val: float = float(mat.get_shader_parameter("card_tilt"))
	check(abs(tilt_val) > 0.0, "Card tilt passes to internal shader uniform card_tilt: %.4f" % tilt_val)
	var t_mat: ShaderMaterial = card_ui.title_lbl.material as ShaderMaterial
	check(t_mat != null and is_equal_approx(float(t_mat.get_shader_parameter("card_tilt")), tilt_val),
		"Hot-stamped text shader receives synchronized card_tilt")

	# Verify CardJuice contains foil physics parameters and speed controls
	var fx: CardJuice = JuiceProfile.resolve(null).card
	check(fx.foil_motion_reactivity > 0.0, "CardJuice has foil_motion_reactivity")
	check(fx.foil_tilt_reactivity > 0.0, "CardJuice has foil_tilt_reactivity")
	check(fx.foil_light_follow_speed > 0.0, "CardJuice has foil_light_follow_speed")
	check(fx.foil_idle_shimmer_speed > 0.0, "CardJuice has foil_idle_shimmer_speed")
	check(fx.foil_light_speed > 0.0, "CardJuice has foil_light_speed")
	check(fx.foil_drag_boost > 0.0, "CardJuice has foil_drag_boost")

	# Verify shader receives shimmer_speed and pattern_speed
	check(float(mat.get_shader_parameter("shimmer_speed")) > 0.0, "Shader has valid shimmer_speed uniform")
	check(float(mat.get_shader_parameter("pattern_speed")) > 0.0, "Shader has valid pattern_speed uniform")

	# The per-card shimmer override drives the clock only: the uniform stays the pattern's own
	# speed, so the override is never applied twice.
	var secret: CardFoilProfile = CardFoilProfile.preset(CardFoilProfile.Pattern.SECRET_PRISMATIC)
	card_ui.foil_shimmer_speed = 2.0
	check(is_equal_approx(float(mat.get_shader_parameter("shimmer_speed")), secret.shimmer_speed),
		"foil_shimmer_speed leaves the shimmer_speed uniform at the preset's value")
	var clock_before: float = card_ui._foil_time
	card_ui._process(0.1)
	var clock_fast: float = card_ui._foil_time - clock_before
	card_ui.foil_shimmer_speed = -1.0
	clock_before = card_ui._foil_time
	card_ui._process(0.1)
	var clock_default: float = card_ui._foil_time - clock_before
	check(clock_fast > clock_default, "foil_shimmer_speed speeds up the foil clock instead")

	# Verify foil light position is NOT tied to mouse cursor
	var initial_light: Vector2 = mat.get_shader_parameter("light_pos")
	card_ui.is_hovered = true
	card_ui._process(0.016)
	var light_after_hover: Vector2 = mat.get_shader_parameter("light_pos")
	# Light glides smoothly on its ambient orbit, not jumping to mouse
	check(light_after_hover != card_ui.get_local_mouse_position(),
		"Foil light position is decoupled from mouse position")

	# Verify card drag/movement increases foil dynamics
	var time_at_rest_before: float = card_ui._foil_time
	card_ui._process(0.1)
	var delta_at_rest: float = card_ui._foil_time - time_at_rest_before

	card_ui.set_drag_lift(true)
	var time_drag_before: float = card_ui._foil_time
	card_ui._process(0.1)
	var delta_drag: float = card_ui._foil_time - time_drag_before
	check(delta_drag > delta_at_rest, "Foil shimmer and light move faster when card is dragged")
	card_ui.set_drag_lift(false)

	# Verify all resources loaded by CardUI in the editor are @tool scripts (no PlaceholderScriptInstance)
	for script_path: String in [
		"res://data/models/CardSkinCatalog.gd",
		"res://data/models/CardSkin.gd",
		"res://data/models/CardLook.gd",
		"res://data/models/CardFoilProfile.gd",
		"res://data/models/GenreCatalog.gd",
		"res://data/models/GenreIconSet.gd",
		"res://data/models/Card.gd",
	]:
		var scr: GDScript = load(script_path) as GDScript
		check(scr != null and scr.is_tool(), "%s is a @tool script for editor preview resolution" % script_path)

	# Verify vintage look has default_foil_enabled and 10 editable foil_presets so all retro cards shine with foil in-game
	var vintage_look: CardLook = CardSkins.look_of(&"vintage")
	check(vintage_look != null and vintage_look.default_foil_enabled, "vintage.tres has default_foil_enabled = true")
	check(vintage_look != null and vintage_look.foil_presets.size() == 10, "vintage.tres lists 10 foil presets")
	var shared: bool = vintage_look != null
	for i: int in (vintage_look.foil_presets.size() if vintage_look != null else 0):
		var entry: CardFoilProfile = vintage_look.foil_presets[i]
		shared = shared and entry != null and entry.resource_path == CardFoilProfile.preset_path(i as CardFoilProfile.Pattern)
	check(shared, "vintage.tres points at the shared preset files instead of drifting copies")
	var neo_look: CardLook = CardSkins.look_of(&"neo")
	check(neo_look != null and neo_look.foil_preset_for(1).resource_path == CardFoilProfile.preset_path(CardFoilProfile.Pattern.COSMOS_GALAXY),
		"neo.tres falls back to the same shared preset files")
	var retro_card: CardUI = card_scene.instantiate() as CardUI
	retro_card.card_look = vintage_look
	add_child(retro_card)
	retro_card.setup(Card.from_dict({"title": "Bohemian Rhapsody", "artist": "Queen", "year": 1975}), true)
	await get_tree().process_frame
	var retro_mat: ShaderMaterial = retro_card.card_surface.material as ShaderMaterial
	check(retro_mat != null and bool(retro_mat.get_shader_parameter("foil_active")) == true,
		"retro/vintage card automatically activates foil in-game without explicit foilPattern on the song")
	var retro_pattern: int = int(retro_mat.get_shader_parameter("foil_pattern"))
	check(retro_pattern >= 0 and retro_pattern <= 9,
		"retro/vintage card picks a deterministic foil pattern (%d) from song metadata" % retro_pattern)
	retro_card.queue_free()

	card_ui.queue_free()



func _song(index: int) -> Card:
	return Card.from_dict({"title": "Song %d" % index, "artist": "Artist", "year": 1980 + index, "url": "https://example.invalid/%d.m4a" % index})


func _test_foil_collection() -> void:
	var rules := FoilUnlocks.new()
	rules.max_foils_per_deck = 2
	rules.unlocked_patterns = [0, 3]
	var store: FoilCollection = FoilCollection.open("user://test_foil_collection.json", false)
	check(FoilUnlocks.get_default().max_foils_per_deck == 10 and FoilUnlocks.get_default().unlocked_patterns.size() == 10, "shipped rules: ten foils per deck, every pattern unlocked")
	check(FoilCollection.deck_key("user://decks/megamix-1.json") == "megamix-1" and FoilCollection.deck_key("res://decks/megamix-1.json") == "megamix-1", "a deck is keyed by its file name, wherever it lives")
	var a: Card = _song(1)
	var b: Card = _song(2)
	var c: Card = _song(3)
	check(store.set_pattern("deck", a.song_key, 3, rules) and store.pattern_of("deck", a.song_key) == 3, "a card is made foil with an unlocked pattern")
	check(not store.set_pattern("deck", b.song_key, 5, rules) and store.pattern_of("deck", b.song_key) == -1, "a locked pattern is refused")
	check(store.set_pattern("deck", b.song_key, 0, rules) and store.count("deck") == 2, "a second foil fits the limit")
	check(not store.can_foil("deck", c.song_key, rules) and not store.set_pattern("deck", c.song_key, 0, rules), "past the limit a new foil is refused")
	check(store.can_foil("deck", a.song_key, rules) and store.set_pattern("deck", a.song_key, 0, rules), "a foil card can still change pattern at the limit")
	check(store.set_pattern("deck", b.song_key, -1, rules) and store.count("deck") == 1 and store.set_pattern("deck", c.song_key, 3, rules), "removing one frees a place")
	check(store.count("other") == 0, "each deck has its own foils")
	var cards: Array[Card] = [a, b, c]
	b.foil_pattern = 7
	store.apply("deck", cards, rules)
	check(a.foil_pattern == 0 and b.foil_pattern == -1 and c.foil_pattern == 3, "the collection dresses the deck's cards, every other card plain")
	rules.unlocked_patterns = [0]
	store.apply("deck", cards, rules)
	check(c.foil_pattern == -1 and store.pattern_of("deck", c.song_key) == 3, "a pattern no longer unlocked is not worn, the choice is kept")


func _test_deck_view_foil() -> void:
	var saved: FoilCollection = FoilCollection._shared
	FoilCollection._shared = FoilCollection.open("user://test_foil_collection.json", false)
	var container := Control.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)
	OverlayManager.modal_container = container
	var modal: DeckViewModal = (load("res://scenes/overlays/DeckViewModal.tscn") as PackedScene).instantiate() as DeckViewModal
	modal.set_deck("res://data/decks/megamix-1.json")
	OverlayManager.push_modal(modal)
	await get_tree().process_frame
	var picker: FoilPicker = modal.get_node("%FoilPicker") as FoilPicker
	check(picker.visible, "a deck opened by its path offers the foil choice")
	var card: Card = modal.filtered_cards[modal.inspected_card_idx]
	picker.step(1)
	check(card.foil_pattern == 0 and FoilCollection.shared().pattern_of("megamix-1", card.song_key) == 0, "stepping right makes the card foil with the first pattern, saved at once")
	check(modal.preview_card.foil_enabled and modal.preview_card.foil_pattern == 0, "the preview card wears it at once")
	picker.step(-1)
	check(card.foil_pattern == -1 and FoilCollection.shared().count("megamix-1") == 0, "stepping back to NESSUNO makes it plain again")
	OverlayManager.pop_modal(modal)
	container.queue_free()
	OverlayManager.modal_container = null
	FoilCollection._shared = saved
	await get_tree().process_frame
