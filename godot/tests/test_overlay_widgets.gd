extends Node

## Contract of the reusable overlay widgets (docs/REFACTOR_PLAN.md, Phase 4).
##
## 1. Every widget in `scenes/ui/components/` that has a scene instantiates on its own, and
##    its script is `@tool` (visible in the editor).
## 2. Overlays and lobby screens do not build rows in code: a row is a scene (`TrackRow`,
##    `ListRow`, `SettingRow`, `ModeTile`) that the screen instances and fills. The few
##    containers that are not rows are counted in `CODE_BUILT_BUDGET`.
##
## Run: godot --headless --path godot res://tests/test_overlay_widgets.tscn

const WIDGETS: Array[String] = [
	"res://scenes/ui/components/TrackRow.tscn",
	"res://scenes/ui/components/SearchField.tscn",
	"res://scenes/ui/components/SettingRow.tscn",
	"res://scenes/ui/components/ListRow.tscn",
	"res://scenes/ui/components/PulsePips.tscn",
	"res://scenes/ui/components/ModeTile.tscn",
	"res://scenes/ui/components/DecadeChips.tscn",
	"res://scenes/ui/components/DeckTile.tscn",
	"res://scenes/ui/components/ClipTimeline.tscn",
	"res://scenes/ui/components/GenreIcons.tscn",
	"res://scenes/ui/components/DominantGenre.tscn",
	"res://scenes/ui/components/GenrePicker.tscn",
	"res://scenes/ui/components/VerdictMark.tscn",
	"res://scenes/ui/components/RecapRow.tscn",
	"res://scenes/ui/components/AvatarSticker.tscn",
	"res://scenes/ui/components/AvatarTile.tscn",
	"res://scenes/ui/components/AvatarBand.tscn",
	"res://scenes/ui/components/ChatLine.tscn",
	"res://scenes/ui/components/AvatarCameo.tscn",
]
## Screens whose rows must come from widget scenes.
const ROW_SCREENS: Array[String] = [
	"res://scenes/overlays/DeckBuilderModal.gd",
	"res://scenes/overlays/CollectionModal.gd",
	"res://scenes/overlays/DeckViewModal.gd",
	"res://scenes/overlays/RandomDeckModal.gd",
	"res://scenes/overlays/YearEditModal.gd",
	"res://scenes/overlays/ClipEditModal.gd",
	"res://scenes/overlays/TrackInfoModal.gd",
	"res://scenes/overlays/GameRulesModal.gd",
	"res://scenes/overlays/SettingsModal.gd",
	"res://scenes/overlays/PlayModal.gd",
	"res://scenes/overlays/RemotePauseOverlay.gd",
	"res://scenes/overlays/SinglePlayerModal.gd",
	"res://scenes/app/WaitingRoomScene.gd",
	"res://scenes/overlays/AvatarPickerModal.gd",
]
const ROW_BUILD_PATTERN: String = "\\b(PanelContainer|HBoxContainer)\\.new\\(\\)"
## Containers a screen still builds in code that are not rows, with the reason. Like the
## override budget of `test_theme_system`, a number here may only go down: the next widget
## (a `Badge`) takes it to zero. The deck tile became `DeckTile`, the resolver toolbar a node of
## `DeckBuilderModal.tscn`.
const CODE_BUILT_BUDGET := {
	"WaitingRoomScene.gd": 1, # status badge chip (`_create_badge`)
}

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	await _check_widgets()
	_check_no_code_built_rows()
	print("OVERLAY WIDGETS RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_widgets() -> void:
	print("\n[GROUP] every widget scene instantiates and is a @tool script")
	for path: String in WIDGETS:
		var short: String = path.get_file().get_basename()
		var packed: PackedScene = load(path) as PackedScene
		check(packed != null, "%s loads" % short)
		if packed == null:
			continue
		var node: Node = packed.instantiate()
		var script: GDScript = node.get_script() as GDScript
		check(script != null and script.is_tool(), "%s is a @tool script" % short)
		add_child(node)
		await get_tree().process_frame
		check(is_instance_valid(node) and node.is_inside_tree(), "%s enters the tree on its own" % short)
		node.queue_free()


func _check_no_code_built_rows() -> void:
	print("\n[GROUP] screens instance row scenes instead of building rows in code")
	var regex := RegEx.create_from_string(ROW_BUILD_PATTERN)
	for path: String in ROW_SCREENS:
		var source: String = FileAccess.get_file_as_string(path)
		var file: String = path.get_file()
		var count: int = regex.search_all(source).size()
		var budget: int = int(CODE_BUILT_BUDGET.get(file, 0))
		check(count <= budget, "%s builds at most %d containers in code (found %d)" % [file, budget, count])
