extends Node

## Contract of the juice foundation (docs/REFACTOR_PLAN.md, Phase 1).
##
## 1. `data/juice/default.tres` loads as a `JuiceProfile` and every spec in it is filled in
##    (an empty sub-resource would crash a component mid-animation).
## 2. The `Juice` helpers land on the rest value and one channel never runs two tweens.
## 3. Migrated files keep no juice `const`: the numbers live in the profile only.
## 4. Button juice lives in `ButtonJuice` only.
## 5. No tween in `scenes/` or `core/` takes a literal duration or interval: it comes from a spec.
##
## Run: godot --headless --path godot res://tests/test_juice_profile.tscn

## Files whose juice moved into `JuiceProfile`. A file joins this list when it is migrated.
const MIGRATED: Array[String] = [
	"res://scenes/ui/PlayerSeat.gd",
	"res://scenes/ui/TokenWallet.gd",
	"res://scenes/ui/ActiveEffectsStrip.gd",
	"res://scenes/ui/TurnClock.gd",
	"res://scenes/ui/PhaseBanner.gd",
	"res://scenes/ui/TimelineSlot.gd",
	"res://scenes/ui/PowerCard.gd",
	"res://scenes/ui/Card.gd",
	"res://scenes/ui/StageDeckPile.gd",
	"res://scenes/ui/VuMeter.gd",
	"res://scenes/ui/BaseModal.gd",
	"res://scenes/overlays/StartCountdown.gd",
	"res://scenes/overlays/GameOverPodium.gd",
	"res://scenes/overlays/PlayModal.gd",
	"res://scenes/overlays/RemotePauseOverlay.gd",
	"res://scenes/ui/components/PulsePips.gd",
	"res://scenes/app/GameScene.gd",
	"res://scenes/app/LobbyScene.gd",
	"res://scenes/app/MusicabandaScene.gd",
	"res://scenes/app/MusicQuizScene.gd",
	"res://scenes/ui/TurnStinger.gd",
	"res://scenes/app/Main.gd",
	"res://scenes/ui/ChatBox.gd",
	"res://scenes/ui/MusicabandaFeedback.gd",
	"res://core/OverlayManager.gd",
]
## A tween step whose duration (or interval) is a number written in the code. A raw Godot call
## has the property as its second argument (`tween_property(node, "x", value, 0.2)`); a spec call
## passes the tween first (`spec.tween_property(tween, node, ^"x", value)`) and is not matched.
const LITERAL_TWEEN_PATTERN: String = "(?m)(tween_property\\(\\s*[^,\\n]+,\\s*\\^?\"[^\"]*\",[^\\n]*,\\s*\\d+(\\.\\d+)?\\s*\\)\\s*(\\.|$)|tween_interval\\(\\s*\\d)"
## Names the pattern catches that are not juice: board zoom limits and padding (layout), and
## how long a seat names the power just fired (game information, not an animation).
## `CHANNEL_*` / `CH_*` names are `Juice` channel ids, never numbers.
const CONST_ALLOWLIST: Array[String] = [
	"MIN_CARD_SCALE", "MAX_CARD_SCALE", "CARD_SCALE_STEP", "CARD_SCALE_PADDING", "POWER_FLASH_MSEC",
]
const JUICE_CONST_PATTERN: String = "(?m)^const\\s+(\\w*(?:_TIME|_SCALE|PUNCH|POP_|FLASH|SHAKE|WOBBLE|SQUASH)\\w*)"

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	_check_default_profile()
	await _check_helpers()
	_check_no_juice_consts()
	_check_button_juice_is_single()
	_check_no_literal_tweens()
	await _check_deck_pile()
	print("JUICE PROFILE RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_default_profile() -> void:
	print("\n[GROUP] the default profile loads and is complete")
	check(ResourceLoader.exists(JuiceProfile.DEFAULT_PATH), "data/juice/default.tres exists")
	var profile: JuiceProfile = JuiceProfile.get_default()
	check(profile != null and profile.resource_path == JuiceProfile.DEFAULT_PATH, "get_default() returns the shipped file")
	check(JuiceProfile.resolve(null) == profile, "resolve(null) falls back to the default")
	var local := JuiceProfile.new()
	check(JuiceProfile.resolve(local) == local, "resolve(override) keeps the override")
	var empty: Array[String] = []
	_collect_empty_specs(profile, "profile", empty)
	check(empty.is_empty(), "no spec of the default profile is empty %s" % [empty])
	var fresh: Array[String] = []
	_collect_empty_specs(JuiceProfile.new(), "new", fresh)
	check(fresh.is_empty(), "script defaults fill every spec %s" % [fresh])


## Walks every exported Resource field; a null one is reported by its path.
func _collect_empty_specs(res: Resource, path: String, out: Array[String]) -> void:
	for prop: Dictionary in res.get_property_list():
		if prop.type != TYPE_OBJECT or not (prop.usage & PROPERTY_USAGE_STORAGE) or not (prop.usage & PROPERTY_USAGE_EDITOR):
			continue
		if prop.name == "script":
			continue
		var value: Variant = res.get(prop.name)
		var child_path: String = "%s.%s" % [path, prop.name]
		if value == null:
			out.append(child_path)
		elif value is Resource and not (value is Texture2D or value is Shader):
			_collect_empty_specs(value, child_path, out)


func _check_helpers() -> void:
	print("\n[GROUP] Juice helpers land on rest and never fight on a channel")
	var node := Control.new()
	add_child(node)
	var fast := TweenSpec.make(0.05, Tween.TRANS_QUAD)

	var first: Tween = Juice.punch(node, PunchSpec.make(1.5, fast))
	check(node.scale.is_equal_approx(Vector2.ONE * 1.5), "punch jumps to rest * scale")
	var second: Tween = Juice.pop(node, PopSpec.make(Vector2(0.1, 0.1), fast, 1.3, fast), Vector2(2, 2))
	check(not first.is_valid(), "a new tween on the same channel kills the previous one")
	check(node.scale.is_equal_approx(Vector2(0.2, 0.2)), "pop starts at rest * from_scale")
	var flash: Tween = Juice.flash(node, FlashSpec.make(Color(2, 2, 2), fast))
	check(second.is_valid() and flash.is_valid(), "different channels run together")
	Juice.shake(node, ShakeSpec.make(PackedFloat32Array([-4.0, 3.0]), 0.02, 2.0), 10.0)
	await second.finished
	await get_tree().create_timer(0.15).timeout
	check(node.scale.is_equal_approx(Vector2(2, 2)), "pop ends on rest")
	check(node.modulate.is_equal_approx(Color.WHITE), "flash ends on rest")
	check(is_equal_approx(node.position.x, 10.0), "shake ends on rest")

	var pulse: Tween = Juice.pulse(node, PulseSpec.make(1.0, 0.5, 0.05))
	check(Juice.running(node, &"pulse") == pulse, "running() finds the pulse")
	Juice.stop(node, &"pulse")
	check(not pulse.is_valid() and Juice.running(node, &"pulse") == null, "stop() kills the pulse")

	var spring := SpringSpec.make(10.0)
	check(is_equal_approx(spring.step_f(0.0, 1.0, 0.1), 1.0 - exp(-1.0)), "spring closes 1 - e^(-decay*dt) of the gap")
	node.queue_free()


## The Classic deck pile lays its cards out from `JuiceProfile.table`, not from constants.
func _check_deck_pile() -> void:
	print("\n[GROUP] the deck pile follows the profile")
	var local := JuiceProfile.new()
	local.table.deck_offsets.assign([Vector2(-10, 0), Vector2(10, 0), Vector2(0, 5)])
	local.table.deck_angles.assign([-20.0, 20.0, 0.0])
	local.table.deck_jitter = Vector2.ZERO
	local.table.deck_jitter_rotation = 0.0
	local.table.deck_mirror_each_turn = false
	var pile := StageDeckPile.new()
	pile.juice = local
	pile.size = Vector2(300, 300)
	add_child(pile)
	await get_tree().process_frame
	var cards: Array[CardUI] = []
	for child: Node in pile.get_children():
		if child is CardUI:
			cards.append(child as CardUI)
	check(cards.size() == 3, "one card per entry of deck_offsets (got %d)" % cards.size())
	pile.show_pile(40, 2, false)
	check(cards.size() == 3 and is_equal_approx(cards[0].rotation_degrees, -20.0), "the bottom card wears deck_angles[0]")
	var centre_x: float = (pile.size.x - LayoutProfile.get_default().table_card_size().x) * 0.5
	check(cards.size() == 3 and is_equal_approx(cards[1].position.x, centre_x + 10.0), "each card sits at its deck_offsets entry")
	pile.show_pile(1, 2, false)
	check(cards.size() == 3 and not cards[0].visible and cards[2].visible, "the pile thins out when the deck runs low")
	pile.queue_free()


func _check_no_juice_consts() -> void:
	print("\n[GROUP] migrated files keep no juice const")
	var regex := RegEx.create_from_string(JUICE_CONST_PATTERN)
	for path: String in MIGRATED:
		var source: String = FileAccess.get_file_as_string(path)
		check(not source.is_empty(), "%s is readable" % path.get_file())
		var found: Array[String] = []
		for m: RegExMatch in regex.search_all(source):
			var const_name: String = m.get_string(1)
			if not CONST_ALLOWLIST.has(const_name) and not const_name.begins_with("CHANNEL_") and not const_name.begins_with("CH_"):
				found.append(const_name)
		check(found.is_empty(), "%s declares no juice const %s" % [path.get_file(), found])


func _check_button_juice_is_single() -> void:
	print("\n[GROUP] button hover/press juice lives in ButtonJuice only")
	var offenders: Array[String] = []
	_scan_for("res://scenes","juicy_button", offenders)
	check(offenders.is_empty(), "no scene script binds its own juicy buttons %s" % [offenders])


func _check_no_literal_tweens() -> void:
	print("\n[GROUP] no tween takes a literal duration")
	var regex := RegEx.create_from_string(LITERAL_TWEEN_PATTERN)
	var offenders: Array[String] = []
	for root: String in ["res://scenes", "res://core"]:
		_scan_regex(root, regex, offenders)
	check(offenders.is_empty(), "every tween duration comes from JuiceProfile %s" % [offenders])


func _scan_regex(dir_path: String, regex: RegEx, out: Array[String]) -> void:
	for sub: String in DirAccess.get_directories_at(dir_path):
		_scan_regex(dir_path.path_join(sub), regex, out)
	for file: String in DirAccess.get_files_at(dir_path):
		if not file.ends_with(".gd"):
			continue
		for m: RegExMatch in regex.search_all(FileAccess.get_file_as_string(dir_path.path_join(file))):
			out.append("%s: %s" % [file, m.get_string().strip_edges()])


func _scan_for(dir_path: String, needle: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_scan_for(dir_path.path_join(sub), needle, out)
	for file: String in dir.get_files():
		if file.ends_with(".gd") and FileAccess.get_file_as_string(dir_path.path_join(file)).contains(needle):
			out.append(file)
