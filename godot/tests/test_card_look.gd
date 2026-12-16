extends Node

## Test suite for the CardLook resource and the card skins (`CardSkins`, `CardSkinCatalog`): the
## look a card wears is the player's skin, never the UI theme's; a timeline wears its owner's skin.
##
## Run: godot --headless --path godot res://tests/test_card_look.tscn

var failures: int = 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)

func _ready() -> void:
	# Launched on its own, the scene reads the developer's settings.json: start from the default
	# skin whatever they chose, and give it back at the end.
	var developer_skin: StringName = CardSkins.local_skin
	CardSkins.set_local(&"")
	# 1. Resource instantiation
	var look := CardLook.new()
	check(look != null, "CardLook class can be instantiated")
	check(look.to_pixel_rect(Rect2(0, 0, 500, 750), 140.0).size == Vector2(140.0, 210.0), "CardLook design space is 500 units wide")

	# 2. The skin catalogue: neo is the default, vintage is listed, an unknown id is the default.
	var theme_manager: Node = get_node_or_null("/root/ThemeManager")
	check(theme_manager != null, "ThemeManager autoload exists")
	check(not theme_manager.has_method("get_card_look"), "the UI theme no longer chooses a card look")
	var skins: Array[CardSkin] = CardSkins.available()
	check(skins.size() >= 2 and skins[0].id == &"neo" and CardSkins.catalog.has(&"vintage"), "the catalogue lists neo first (the default) and vintage")
	for skin: CardSkin in skins:
		check(skin.look != null and skin.look.front_material != null and skin.look.back_material != null, "%s has a look with both faces" % skin.id)
		check(tr(skin.name_key) != skin.name_key, "%s has a name in strings.csv" % skin.id)
	check(CardSkins.resolve(&"nope") == &"neo" and CardSkins.resolve(&"") == &"neo", "an unknown or empty skin is the default")
	var dark_look: CardLook = CardSkins.look_of(&"neo")
	check(dark_look != null and CardSkins.local_look() == dark_look, "a player who never chose wears neo")
	if dark_look != null:
		check(dark_look.cover_rect.size.x > 300.0, "neo-dark cover_rect is populated")
		check(dark_look.front_material != null and dark_look.back_material != null,
			"neo-dark look carries front and back materials")

		# 3. Coordinate conversion helper: design units (card width = 500) scale linearly.
		var pixel_cover: Rect2 = dark_look.to_pixel_rect(dark_look.cover_rect, 140.0)
		var expected_side: float = dark_look.cover_rect.size.x * 140.0 / 500.0
		check(absf(pixel_cover.size.x - expected_side) < 0.05, "to_pixel_rect(cover_rect, 140) scales the width")
		check(absf(pixel_cover.size.y - dark_look.cover_rect.size.y * 140.0 / 500.0) < 0.05, "to_pixel_rect(cover_rect, 140) scales the height")

	# 5. CardUI node exports card_look property
	var card_scene: PackedScene = load("res://scenes/ui/Card.tscn")
	var card: CardUI = card_scene.instantiate() as CardUI
	check(card != null, "Card.tscn instantiates as CardUI")
	check("card_look" in card, "CardUI exposes card_look property")
	card.queue_free()

	# 6. Regression: switching theme at runtime with a revealed card on screen crashed in
	#    _sync_front_params (two lines still called the node's own null `material` after the
	#    loop variable was renamed to `mat`).
	var live: CardUI = card_scene.instantiate() as CardUI
	add_child(live)
	live.setup(Card.from_dict({"title": "Brano", "artist": "Artista", "year": 1984}), true)
	await get_tree().process_frame
	theme_manager.set_theme_by_name("neo-light")
	await get_tree().process_frame
	await get_tree().process_frame
	var paper: ShaderMaterial = live.card_surface.material as ShaderMaterial
	check(paper != null and paper.get_shader_parameter(&"cover_rect") is Vector4, "front gets its cover_rect after a live theme switch")
	theme_manager.set_theme_by_name("neo-dark")
	await get_tree().process_frame
	check(is_instance_valid(live), "switching back to neo-dark keeps the card alive")
	live.queue_free()

	# 7. Neo card back is drawn by the neo back shader, not by the old stylebox + pattern PNG.
	var back_card: CardUI = card_scene.instantiate() as CardUI
	add_child(back_card)
	await get_tree().process_frame
	await get_tree().process_frame
	var neo_back: ShaderMaterial = back_card.card_back.material as ShaderMaterial
	check(neo_back != null, "neo back carries a ShaderMaterial")
	check(neo_back != null and neo_back.shader != null and neo_back.shader.resource_path == "res://assets/shaders/card_back_neo.gdshader",
		"neo back uses card_back_neo.gdshader")
	check(neo_back != null and neo_back.get_shader_parameter(&"card_size") == back_card.card_back.size,
		"neo back card_size matches the node size")
	var neo_look: CardLook = CardSkins.look_of(&"neo")
	var expected_radius: float = neo_look.corner_radius
	check(neo_back != null and absf(float(neo_back.get_shader_parameter(&"corner_radius")) - expected_radius) < 0.01,
		"neo back corner_radius is the look's design-unit value")
	var neo_front: ShaderMaterial = back_card.card_surface.material as ShaderMaterial
	check(neo_front != null and absf(float(neo_front.get_shader_parameter(&"card_corner_radius")) - expected_radius) < 0.01,
		"neo front and back share one corner radius (design units)")
	# The year banner is drawn by the neo front shader, not by a themed panel.
	check(neo_front != null and (neo_front.get_shader_parameter(&"banner_rect") as Vector4).z > 0.0,
		"neo front shader receives the year banner rect from the look")
	check(not (back_card.year_banner is PanelContainer), "year banner node draws nothing itself (no panel)")
	back_card.setup(Card.from_dict({"title": "T", "artist": "A", "year": 1990}), true)
	back_card.show_verdict(true)
	var verdict_mat: ShaderMaterial = back_card.card_surface.material as ShaderMaterial
	check(verdict_mat != null and int(verdict_mat.get_shader_parameter(&"banner_verdict")) == 1, "verdict recolours the shader banner")
	check(back_card.verdict_mark != null and back_card.verdict_mark.visible and back_card.verdict_mark.kind() == VerdictMark.Kind.RIGHT,
		"a right verdict also draws the tick (colour-blind cue)")
	back_card.show_verdict(false)
	check(int(verdict_mat.get_shader_parameter(&"banner_verdict")) == 2, "wrong verdict recolours the shader banner")
	check(back_card.verdict_mark.kind() == VerdictMark.Kind.WRONG, "a wrong verdict draws the cross")
	await get_tree().process_frame
	var mark_rect: Rect2 = back_card.verdict_mark.get_rect()
	check(mark_rect.has_area() and Rect2(Vector2.ZERO, back_card.size).encloses(mark_rect), "the mark sits on the card, where the look puts it")
	back_card.setup(Card.from_dict({"title": "T", "artist": "A", "year": 1990}), true)
	check(back_card.verdict_mark.kind() == VerdictMark.Kind.NONE, "a reused card loses the mark of its previous verdict")
	# Text style comes from the look: size, colour and outline are applied to the labels in code.
	var tstyle: CardTextStyle = neo_look.title_style
	check(tstyle != null and back_card.title_lbl.get_theme_font_size(&"font_size") == tstyle.font_size, "title label takes its size from the look")
	check(tstyle != null and back_card.title_lbl.get_theme_color(&"font_color") == tstyle.font_color, "title label takes its colour from the look")
	check(not back_card.title_lbl.has_theme_font_size_override(&"font_size") or tstyle != null, "no override without a style")
	# Regression: a short credit must never lose characters ("U2" shown as "U"). The label is wider
	# than the measured text and does not trim; a long one ends in an ellipsis inside its clip.
	back_card.setup(Card.from_dict({"title": "One", "artist": "U2", "year": 1992}), true)
	await get_tree().process_frame
	await get_tree().process_frame
	var artist: Label = back_card.artist_lbl
	var measured: float = artist.get_theme_font("font").get_string_size("U2", HORIZONTAL_ALIGNMENT_LEFT, -1, artist.get_theme_font_size("font_size")).x
	check(artist.size.x > measured, "short artist label is wider than its text")
	check(artist.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING, "short artist label never trims")
	back_card.setup(Card.from_dict({"title": "One", "artist": "Una Band Con Un Nome Lunghissimo Davvero", "year": 1992}), true)
	await get_tree().process_frame
	await get_tree().process_frame
	check(artist.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS and artist.size.x <= artist.get_parent().size.x + 0.01,
		"long artist label ends in an ellipsis inside its clip")
	check(back_card.find_child("PatternRect", true, false) == null, "the flat pattern texture is gone from the back")

	# The theme does not choose the look: under either theme the neo skin keeps the neo back shader.
	theme_manager.set_theme_by_name("neo-light")
	await get_tree().process_frame
	await get_tree().process_frame
	var light_back: ShaderMaterial = back_card.card_back.material as ShaderMaterial
	check(light_back != null and light_back.shader != null and light_back.shader.resource_path == "res://assets/shaders/card_back_neo.gdshader",
		"neo-light back uses card_back_neo.gdshader")
	theme_manager.set_theme_by_name("neo-dark")
	await get_tree().process_frame
	await get_tree().process_frame
	var neo_back_again: ShaderMaterial = back_card.card_back.material as ShaderMaterial
	check(neo_back_again != null and neo_back_again.shader != null and neo_back_again.shader.resource_path == "res://assets/shaders/card_back_neo.gdshader",
		"neo back shader is kept after switching back from neo-light")
	back_card.queue_free()

	# 7. The two accent colours are picked in the CardLook and reach both faces of the card.
	var neo_card_look: CardLook = CardSkins.look_of(&"neo")
	check(neo_card_look != null and neo_card_look.wedge_color != neo_card_look.banner_color, "neo look carries distinct wedge and banner colours")
	var tinted: CardUI = card_scene.instantiate() as CardUI
	var custom: CardLook = neo_card_look.duplicate() as CardLook
	custom.wedge_color = Color(0.1, 0.2, 0.3)
	custom.banner_color = Color(0.4, 0.5, 0.6)
	tinted.card_look = custom
	add_child(tinted)
	tinted.setup(Card.from_dict({"title": "T", "artist": "A", "year": 2000}), true)
	await get_tree().process_frame
	await get_tree().process_frame
	var front_mat: ShaderMaterial = tinted.card_surface.material as ShaderMaterial
	var back_mat2: ShaderMaterial = tinted.card_back.material as ShaderMaterial
	check(front_mat != null and Color(front_mat.get_shader_parameter(&"wedge_color")).is_equal_approx(custom.wedge_color), "front wedges take the look's wedge_color")
	check(front_mat != null and Color(front_mat.get_shader_parameter(&"banner_color")).is_equal_approx(custom.banner_color), "year banner takes the look's banner_color")
	check(back_mat2 != null and Color(back_mat2.get_shader_parameter(&"wedge_color")).is_equal_approx(custom.wedge_color), "the back wears the same wedge colour as the front")
	# Every shipped look: what CardUI sets in code (the colours, the sizes, the foil) lives on the
	# CardLook or in the code only, never as a stale copy in a material.
	for skin: CardSkin in CardSkins.available():
		var shipped: CardLook = skin.look
		for mat: ShaderMaterial in [shipped.front_material, shipped.back_material]:
			var copies: Array[StringName] = []
			for param: StringName in CardLook.CODE_DRIVEN_PARAMS:
				if mat.get_shader_parameter(param) != null:
					copies.append(param)
			check(copies.is_empty(), "%s: authored %s keeps no copy of a code-driven value %s" % [skin.id, mat.shader.resource_path.get_file(), copies])
	# The tuning plugin strips them before a save; the strip removes exactly those.
	var dirty: CardLook = neo_card_look.duplicate(true) as CardLook
	dirty.front_material.set_shader_parameter(&"wedge_color", Color.RED)
	dirty.back_material.set_shader_parameter(&"card_tilt", 0.5)
	var removed: int = dirty.strip_code_driven()
	check(removed == 2 and dirty.front_material.get_shader_parameter(&"wedge_color") == null and dirty.back_material.get_shader_parameter(&"card_tilt") == null,
		"strip_code_driven() removes the code-driven copies (%d)" % removed)
	tinted.queue_free()

	await _test_skins(card_scene, theme_manager)
	CardSkins.set_local(developer_skin)

	print("CARD LOOK RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


## The local skin repaints the cards that wear it, a card's own look wins, the theme changes
## nothing, a timeline wears its owner's skin, and the setting reaches `CardSkins`.
func _test_skins(card_scene: PackedScene, theme_manager: Node) -> void:
	var vintage: CardLook = CardSkins.look_of(&"vintage")
	var neo: CardLook = CardSkins.look_of(&"neo")
	var plain: CardUI = card_scene.instantiate() as CardUI
	var owned: CardUI = card_scene.instantiate() as CardUI
	owned.card_look = neo
	add_child(plain)
	add_child(owned)
	plain.setup(Card.from_dict({"title": "T", "artist": "A", "year": 1975, "genre": "Rock"}), true)
	var changed: Array[StringName] = []
	CardSkins.skin_changed.connect(func(id: StringName) -> void: changed.append(id))
	CardSkins.set_local(&"vintage")
	await get_tree().process_frame
	await get_tree().process_frame
	check(changed == [&"vintage"] and plain._look == vintage and plain._using_retro, "choosing vintage repaints a card that wears the local skin")
	check(owned._look == neo and not owned._using_retro, "a card with its own look keeps it")
	var sleeve: ShaderMaterial = plain.card_surface.material as ShaderMaterial
	check(plain.genre_badge.visible and (sleeve.get_shader_parameter(&"badge_rect") as Vector4).z > 0.0, "the vintage sleeve shows the genre badge")
	var frame: Vector4 = sleeve.get_shader_parameter(&"frame_rect")
	var art: Vector4 = sleeve.get_shader_parameter(&"cover_rect")
	check(frame.z > 0.0 and art.z > 0.0 and art.z < frame.z and art.x > frame.x, "the vintage cover sits inside its two rings, drawn by the shader (no theme stylebox)")
	theme_manager.set_theme_by_name("neo-light")
	await get_tree().process_frame
	check(plain._look == vintage, "switching the UI theme keeps the card skin")
	theme_manager.set_theme_by_name("neo-dark")
	CardSkins.set_local(&"vintage")
	check(changed.size() == 1, "choosing the skin already worn repaints nothing")

	var saved_players: Dictionary = NetworkManager.players
	NetworkManager.players = {7: {"name": "Guest", "card_skin": "neo"}, 8: {"name": "Bot", "is_bot": true}}
	check(CardSkins.look_for_peer(7) == neo, "a player's cards wear the skin in the roster")
	check(CardSkins.look_for_peer(8) == vintage and CardSkins.look_for_peer(99) == vintage, "a seat without a skin wears the viewer's")
	var timeline: TimelineView = (load("res://scenes/ui/TimelineView.tscn") as PackedScene).instantiate() as TimelineView
	add_child(timeline)
	var placed: PlacedCard = PlacedCard.new()
	placed.card = Card.from_dict({"title": "T", "artist": "A", "year": 1980})
	timeline.owner_peer = 7
	timeline.set_timeline([placed] as Array[PlacedCard])
	var row_cards: Array[Node] = timeline.find_children("*", "CardUI", true, false)
	var row_card: CardUI = row_cards[0] as CardUI if row_cards.size() == 1 else null
	check(row_card != null and row_card.card_look == neo, "a timeline wears its owner's skin")
	# Mid-hand, with no rebuild: the owner picks another skin and the roster arrives.
	NetworkManager.players[7]["card_skin"] = "vintage"
	NetworkManager.roster_updated.emit(NetworkManager.players)
	check(row_card != null and row_card.card_look == vintage and row_card._using_retro, "the owner's new skin repaints the cards already on the row")
	# The viewer's own timeline (no roster entry offline) follows a local change at once.
	timeline.owner_peer = 99
	CardSkins.set_local(&"neo")
	check(row_card != null and row_card.card_look == neo and not row_card._using_retro, "a local change repaints this player's own row at once")
	CardSkins.set_local(&"vintage")
	NetworkManager.players = saved_players
	timeline.queue_free()

	var saved_skin: String = SettingsManager.card_skin
	SettingsManager.card_skin = "neo"
	SettingsManager.apply_card_skin()
	check(CardSkins.local_skin == &"neo", "the setting chooses the local skin")
	SettingsManager.card_skin = saved_skin
	SettingsManager.apply_card_skin()
	CardSkins.set_local(&"neo")
	plain.queue_free()
	owned.queue_free()
