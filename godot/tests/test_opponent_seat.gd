extends Node

## Card back checks (shader back, flip tag). The Opponent Seat pill it once tested is retired.
## Run with: godot --headless --path godot res://tests/test_opponent_seat.tscn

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
	# OpponentSeat was retired (every mode uses PlayerSeat); only the card back is left here.
	# 2. Test Card Back
	var card_scene: PackedScene = load("res://scenes/ui/Card.tscn")
	check(card_scene != null, "Card.tscn loads successfully")
	var card: CardUI = card_scene.instantiate() as CardUI
	add_child(card)
	await get_tree().process_frame

	check(card.find_child("PatternRect", true, false) == null, "the flat pattern texture is gone from the card back")
	var back_mat: ShaderMaterial = card.card_back.material as ShaderMaterial
	check(back_mat != null and back_mat.shader != null, "the card back is drawn by a shader")
	check(card.flip_lbl != null, "FlipLabel exists in card back")
	check(card.flip_lbl.text == "CARD_FLIP_HINT" and tr("CARD_FLIP_HINT") == TranslationServer.translate("CARD_FLIP_HINT"), "FlipLabel is the CARD_FLIP_HINT key (translated on screen)")

	# 3. Test GameScene Timeline Header
	var game_scene: PackedScene = load("res://scenes/app/GameScene.tscn")
	check(game_scene != null, "GameScene.tscn loads successfully")
	var gs_instance: Control = game_scene.instantiate() as Control
	var header: Label = gs_instance.find_child("TimelineHeader", true, false) as Label
	check(header != null, "TimelineHeader exists in GameScene")
	check(header.text == "GAME_TIMELINE_HEADER", "TimelineHeader is the GAME_TIMELINE_HEADER key (translated on screen)")
	gs_instance.queue_free()

	print("OPPONENT SEAT TEST RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
