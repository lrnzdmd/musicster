extends Node

## `BetToken` (scenes/ui/components/BetToken.tscn): the square marker of a bet, drawn by
## `assets/shaders/bet_token.gdshader`. The shader draws the token; here the parts around it are
## checked (what is handed to the shader, where the plate and its text sit, the theme, the size).
##
## Run: godot --headless --path godot res://tests/test_bet_token.tscn

var failures: int = 0

func check(value: bool, label: String) -> void:
	print("[ok] " if value else "[FAIL] ", label)
	if not value:
		failures += 1

func _ready() -> void:
	await _run()
	print("BET TOKEN RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)

func _run() -> void:
	var holder: Control = Control.new()
	holder.size = Vector2(200, 300)
	add_child(holder)
	var token: BetToken = (load("res://scenes/ui/components/BetToken.tscn") as PackedScene).instantiate() as BetToken
	holder.add_child(token)
	await get_tree().process_frame
	var material: ShaderMaterial = (token.get_node("%Art") as ColorRect).material as ShaderMaterial

	print("\n[GROUP] the shader")
	var shader: Shader = load("res://assets/shaders/bet_token.gdshader") as Shader
	check(shader != null and material != null and material.shader == shader, "the token draws with bet_token.gdshader")
	var uniforms: Array[String] = []
	for entry: Dictionary in shader.get_shader_uniform_list():
		uniforms.append(str(entry["name"]))
	for name: String in ["token_type", "primary_color", "accent_color", "ink_color", "border_width", "shine_intensity", "plate_center", "plate_radius"]:
		check(uniforms.has(name), "the shader has the uniform %s" % name)

	print("\n[GROUP] a bet")
	check(not token.visible, "the token starts hidden")
	token.show_bet("Dr. GanjaWeed", Color(1.0, 0.165, 0.427), 2)
	check(token.visible and token.player_name == "Dr. GanjaWeed" and token.seq == 2, "show_bet shows the bettor and the order")
	check((token.get_node("%NameLabel") as Label).text == "Dr. GanjaWeed" and (token.get_node("%SeqLabel") as Label).text == "#2", "the tag under the token carries the name and the order")
	check((token.get_node("%Tag") as Control).visible and (token.get_node("%PlateSeq") as Label).visible and not (token.get_node("%Face") as Control).visible, "without an avatar the plate shows the order")
	var face: AvatarDef = AvatarCatalog.get_default().avatar(&"slash")
	token.show_bet("Dr. GanjaWeed", Color(1.0, 0.165, 0.427), 2, face)
	var disc: AvatarDisc = token.get_node("%Face") as AvatarDisc
	check(disc.visible and (disc.get_child(1) as TextureRect).texture == face.face_texture() and not (token.get_node("%PlateSeq") as Label).visible, "with an avatar the plate shows the bettor's face")
	var tag: Control = token.get_node("%Tag")
	check(tag.get_global_rect().position.y >= token.get_global_rect().end.y - 0.5, "the tag sits just under the token")
	check((material.get_shader_parameter(&"primary_color") as Color).is_equal_approx(Color(1.0, 0.165, 0.427)), "the shader wears the bettor's colour")
	check((material.get_shader_parameter(&"accent_color") as Color).is_equal_approx(token.get_theme_color(&"accent", BetToken.THEME_TYPE)), "the plate colour is the theme's")
	token.show_bet("Solo", Color(0, 0, 0, 0), 0)
	check(not (token.get_node("%SeqLabel") as Label).visible, "a bet with no order shows no number")
	token.hide_bet()
	check(not token.visible and token.scale == Vector2.ONE, "hide_bet puts the token away")

	print("\n[GROUP] shapes and plate")
	token.show_bet("Marco", Color(0.1, 0.6, 0.9), 1)
	var look: BetTokenLook = BetTokenLook.new()
	token.look = look
	for shape: int in BetTokenLook.Shape.size():
		look.shape = shape as BetTokenLook.Shape
		token.look = look
		check(int(material.get_shader_parameter(&"token_type")) == shape, "shape %d reaches the shader" % shape)
		var plate: Control = token.get_node("%Plate")
		var centre: Vector2 = plate.position + plate.size * 0.5
		var expected: Vector2 = token.size * 0.5 + (material.get_shader_parameter(&"plate_center") as Vector2) * token.size * 0.5
		check(centre.distance_to(expected) < 0.5, "the text plate of shape %d is where the shader draws it" % shape)
		check(is_equal_approx(plate.size.x * 0.5, float(material.get_shader_parameter(&"plate_radius")) * token.size.x * 0.5), "and has the same radius")
	token.look = null
	check(token.resolved_look() == BetTokenLook.get_default() and BetTokenLook.get_default().resource_path == BetTokenLook.DEFAULT_PATH, "without an override the token wears data/look/bet_token.tres")

	print("\n[GROUP] size and theme")
	check(is_equal_approx(token.size.x, LayoutProfile.get_default().bet_token_size) and token.size.x == token.size.y, "the token is a square of LayoutProfile.bet_token_size")
	var dark: Theme = load("res://themes/neo-dark.tres")
	var light: Theme = load("res://themes/neo-light.tres")
	for theme: Theme in [dark, light]:
		for item: StringName in [&"accent", &"ink", &"neutral"]:
			check(theme.has_color(item, BetToken.THEME_TYPE), "%s has BetToken/%s" % [theme.resource_path.get_file(), item])
		check(theme.get_type_variation_base(&"BetTokenName") == &"Label", "%s has the BetTokenName role" % theme.resource_path.get_file())
		check(theme.get_type_variation_base(&"BetTokenSeq") == &"LabelHeading", "%s has the BetTokenSeq role" % theme.resource_path.get_file())
		check(not theme.get_type_list().has(&"BetBadge") and not theme.get_type_list().has(&"BetBadgeTinted"), "%s no longer has the bet badge roles" % theme.resource_path.get_file())
	var scene_text: String = FileAccess.get_file_as_string("res://scenes/ui/TimelineSlot.tscn")
	check(not scene_text.contains("ChallengeBadge") and scene_text.contains("BetToken"), "the slot scene has the token and no badge")
