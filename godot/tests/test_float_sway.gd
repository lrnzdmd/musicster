extends Node

## FloatSway (docs/REFACTOR_PLAN.md, Phase 7): the sway of the Lobby's logo, subtitle badge,
## sticker and cassette is a node with exported numbers, not code in `LobbyScene.gd`.
##
## 1. The shipped Lobby sways exactly as the code it replaced did: the expected values below are
##    the old formulas, written out.
## 2. The rest place is kept: a swayed node returns to it when the sway ends.
## 3. `LobbyScene.gd` carries no sway code any more.
##
## Run: godot --headless --path godot res://tests/test_float_sway.tscn

const SAMPLE_TIMES: Array[float] = [0.0, 0.4, 1.0, 2.5, 7.3, 31.0]
const TOLERANCE: float = 0.0001

var lobby: Control
var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	lobby = (load("res://scenes/app/LobbyScene.tscn") as PackedScene).instantiate() as Control
	add_child(lobby)
	await get_tree().process_frame
	_check_lobby_sways()
	await _check_rest_is_kept()
	_check_script_lost_its_sway()
	print("FLOAT SWAY RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _sway(path: String) -> FloatSway:
	return lobby.get_node(path) as FloatSway


func _check_lobby_sways() -> void:
	print("\n[GROUP] the Lobby sways like the code it replaced")
	var logo: FloatSway = _sway("CenterContainer/VBoxContainer/TitleBox/LogoTexture/LogoSway")
	var badge: FloatSway = _sway("CenterContainer/VBoxContainer/SubtitleBadge/BadgeSway")
	var sticker: FloatSway = _sway("CassetteProfile/ProntoSticker/StickerSway")
	var profile: FloatSway = _sway("CassetteProfile/ProfileSway")
	check(logo != null and badge != null and sticker != null and profile != null, "the four sway nodes are in the scene")
	if logo == null or badge == null or sticker == null or profile == null:
		return
	var logo_rest: Vector2 = logo.rest_position
	var sticker_rest_y: float = sticker.rest_position.y
	check(logo_rest == Vector2.ZERO, "the logo rests at the origin of its box, as the old absolute formulas assumed")
	var off: Array[String] = []
	for t: float in SAMPLE_TIMES:
		for sway: FloatSway in [logo, badge, sticker, profile]:
			sway.apply(t)
		var logo_node: Control = logo.swayed() as Control
		_close(logo_node.rotation_degrees, sin(t * 0.95) * 0.85, "logo rotation t=%s" % t, off)
		_close(logo_node.position.y, logo_rest.y + sin(t * 1.3) * 2.5, "logo y t=%s" % t, off)
		_close(logo_node.position.x, logo_rest.x + cos(t * 0.8) * 1.2, "logo x t=%s" % t, off)
		_close(badge.swayed().rotation_degrees, 0.8 + cos(t * 1.2) * 0.35, "badge rotation t=%s" % t, off)
		_close(sticker.swayed().rotation_degrees, -5.0 + sin(t * 2.2) * 0.75, "sticker rotation t=%s" % t, off)
		_close(sticker.swayed().position.y, sticker_rest_y + sin(t * 2.2) * 2.0, "sticker y t=%s" % t, off)
		_close(profile.swayed().rotation_degrees, sin(t * 1.1) * 0.25, "cassette rotation t=%s" % t, off)
	check(off.is_empty(), "every sampled rotation and position matches the old formulas %s" % [off.slice(0, 4)])


func _close(got: float, want: float, label: String, out: Array[String]) -> void:
	if absf(got - want) > TOLERANCE:
		out.append("%s: %s != %s" % [label, got, want])


func _check_rest_is_kept() -> void:
	print("\n[GROUP] a swayed node keeps its rest place")
	var holder := Control.new()
	holder.position = Vector2(120.0, 80.0)
	holder.rotation_degrees = 3.0
	add_child(holder)
	var sway := FloatSway.new()
	sway.rotation_amplitude = 10.0
	sway.x_amplitude = 20.0
	sway.y_amplitude = 20.0
	holder.add_child(sway)
	await get_tree().process_frame
	sway.apply(1.0)
	check(holder.position != Vector2(120.0, 80.0) and not is_equal_approx(holder.rotation_degrees, 3.0), "the node sways while the sway runs")
	check(sway.swayed() == holder, "an empty target means the parent")
	holder.remove_child(sway)
	check(holder.position.is_equal_approx(Vector2(120.0, 80.0)) and is_equal_approx(holder.rotation_degrees, 3.0), "leaving the tree puts the node back where it was")
	sway.free()
	holder.free()


func _check_script_lost_its_sway() -> void:
	print("\n[GROUP] LobbyScene.gd carries no sway code")
	var source: String = FileAccess.get_file_as_string("res://scenes/app/LobbyScene.gd")
	check(not source.contains("sin(") and not source.contains("cos("), "no sine or cosine left in LobbyScene.gd")
	check(not source.contains("func _process"), "LobbyScene.gd has no per-frame update any more")
