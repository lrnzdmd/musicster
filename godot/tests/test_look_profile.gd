extends Node

## Contract of the look front door (docs/LOOK_TUNING_PLAN.md, Phase 1).
##
## 1. `data/look/default.tres` loads as a `LookProfile` and every field is filled in.
## 2. Every field points at the very file the game loads, so an edit made from the front door
##    is an edit of the game (a copy would silently drift).
## 3. Each top-level field of the juice profile is its own file, so an artist opens one short
##    file per domain instead of one tree of 170 nested resources.
## 4. Every exported field of the look classes has a `##` doc comment: it is the tooltip the
##    artist reads in the Inspector.
## 5. Sizes come from `data/look/layout.tres`: the table cards, the slots, the answer cards and
##    the modal panels follow it, and no scene script writes a card size of its own.
##
## Run: godot --headless --path godot res://tests/test_look_profile.tscn

## Scripts whose every export must carry a `##` tooltip (a folder means every script in it).
const DOCUMENTED: Array[String] = [
	"res://data/models/juice", "res://data/models/LookProfile.gd", "res://data/models/CardFoilProfile.gd",
	"res://data/models/PlayerColorSet.gd", "res://data/models/BackgroundColors.gd",
		"res://data/models/BackgroundPerf.gd",
	"res://data/models/LayoutProfile.gd", "res://data/models/SfxEntry.gd", "res://data/models/SfxCatalog.gd",
]
const EXPORT_LINE: String = "^@export(_range\\([^)]*\\)|_enum\\([^)]*\\)|_flags\\([^)]*\\))? var (\\w+)"

const MUSIC_BACKGROUND: Script = preload("res://scenes/ui/MusicBackground.gd")

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	var look: LookProfile = load(LookProfile.DEFAULT_PATH) as LookProfile
	check(look != null, "data/look/default.tres loads as a LookProfile")
	if look != null:
		_check_filled(look)
		_check_same_files(look)
	_check_juice_split()
	_check_tooltips()
	await _check_layout()
	print("LOOK PROFILE RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_filled(look: LookProfile) -> void:
	print("\n[GROUP] every field of the front door is filled in")
	for prop: Dictionary in look.get_property_list():
		if prop.type != TYPE_OBJECT or not (prop.usage & PROPERTY_USAGE_EDITOR) or prop.name == "script":
			continue
		check(look.get(prop.name) != null, "%s points at a file" % prop.name)


func _check_same_files(look: LookProfile) -> void:
	print("\n[GROUP] every field is the file the game loads")
	_same(look.juice, JuiceProfile.DEFAULT_PATH, "juice")
	_same(look.card_skins, CardSkins.CATALOG_PATH, "card_skins")
	_same(look.genre_icons, GenreCatalog.ICON_SET_PATH, "genre_icons")
	_same(look.bet_token, BetTokenLook.DEFAULT_PATH, "bet_token")
	_same(look.palette_dark, "res://data/palettes/neo-dark.tres", "palette_dark")
	_same(look.palette_light, "res://data/palettes/neo-light.tres", "palette_light")
	_same(look.player_colors, PlayerColorSet.DEFAULT_PATH, "player_colors")
	check(NetworkManager.PLAYER_COLORS.resource_path == PlayerColorSet.DEFAULT_PATH, "NetworkManager reads data/look/player_colors.tres")
	_same(look.layout, LayoutProfile.DEFAULT_PATH, "layout")
	_same(look.theme_dark, ThemeManager.THEMES["neo-dark"], "theme_dark")
	_same(look.theme_light, ThemeManager.THEMES["neo-light"], "theme_light")
	_same(look.background, MUSIC_BACKGROUND.MAT_PATH, "background")
	_same(look.background_dark, BackgroundColors.DARK_PATH, "background_dark")
	_same(look.background_light, BackgroundColors.LIGHT_PATH, "background_light")
	_same(look.background_perf, BackgroundPerf.DEFAULT_PATH, "background_perf")
	check(look.table_felt != null and _scene_uses("res://scenes/app/Main.tscn", look.table_felt.resource_path), "table_felt is the material Main.tscn wears")
	_same(look.local_clip, TrackRelay.CLIP_PROFILE.resource_path, "local_clip")
	_same(look.sfx, SfxCatalog.DEFAULT_PATH, "sfx")


func _same(res: Resource, runtime_path: String, field: String) -> void:
	var path: String = res.resource_path if res != null else "<null>"
	check(path == runtime_path, "%s is %s (got %s)" % [field, runtime_path, path])


## True when a node of the saved scene holds the resource at `res_path` (an external file, so
## an edit of that file is an edit of the scene).
func _scene_uses(scene_path: String, res_path: String) -> bool:
	var state: SceneState = (load(scene_path) as PackedScene).get_state()
	for node: int in state.get_node_count():
		for i: int in state.get_node_property_count(node):
			var value: Variant = state.get_node_property_value(node, i)
			if value is Resource and (value as Resource).resource_path == res_path:
				return true
	return false


func _check_juice_split() -> void:
	print("\n[GROUP] each juice domain is its own file")
	var juice: JuiceProfile = JuiceProfile.get_default()
	for prop: Dictionary in juice.get_property_list():
		if prop.type != TYPE_OBJECT or not (prop.usage & PROPERTY_USAGE_EDITOR) or prop.name == "script":
			continue
		var sub: Resource = juice.get(prop.name)
		var path: String = sub.resource_path if sub != null else ""
		check(path.begins_with("res://data/juice/") and not path.contains("::"), "juice.%s lives in its own file (%s)" % [prop.name, path])


func _check_layout() -> void:
	print("\n[GROUP] sizes follow the layout profile")
	var layout: LayoutProfile = LayoutProfile.get_default()
	check(layout.resource_path == LayoutProfile.DEFAULT_PATH, "get_default() returns data/look/layout.tres")
	check(is_equal_approx(layout.table_card_size().y, layout.table_card_width * LayoutProfile.CARD_RATIO), "cards stay 2:3")
	var row := TimelineView.new()
	check(row.card_size == layout.table_card_size(), "a timeline row uses the table card size")
	row.free()
	var slot: TimelineSlot = (load("res://scenes/ui/TimelineSlot.tscn") as PackedScene).instantiate() as TimelineSlot
	check(slot.full_size == Vector2.ZERO and slot._expanded_size() == layout.table_card_size(), "a slot opens to the table card size")
	slot.free()
	var modal: BaseModal = (load("res://scenes/overlays/ConfirmModal.tscn") as PackedScene).instantiate() as BaseModal
	add_child(modal)
	await get_tree().process_frame
	check(modal.size_class == LayoutProfile.ModalSize.SMALL and is_equal_approx(modal.panel_container.custom_minimum_size.x, layout.modal_small_width),
		"a Small modal panel is as wide as modal_small_width")
	modal.queue_free()
	var literal := RegEx.create_from_string("Vector2\\(\\s*1(40|48)(\\.0)?\\s*,\\s*2(10|22)(\\.0)?\\s*\\)")
	var offenders: Array[String] = []
	for path: String in ["res://scenes/app/MusicQuizScene.gd", "res://scenes/app/MusicabandaScene.gd", "res://scenes/app/GameScene.gd",
			"res://scenes/ui/TimelineView.gd", "res://scenes/ui/TimelineSlot.gd", "res://scenes/ui/StageDeckPile.gd", "res://scenes/ui/Card.gd"]:
		if literal.search(FileAccess.get_file_as_string(path)) != null:
			offenders.append(path.get_file())
	check(offenders.is_empty(), "no scene script writes a card size of its own %s" % [offenders])


func _check_tooltips() -> void:
	print("\n[GROUP] every look field has a tooltip")
	var regex := RegEx.create_from_string(EXPORT_LINE)
	for entry: String in DOCUMENTED:
		var files: Array[String] = []
		if entry.ends_with(".gd"):
			files.append(entry)
		else:
			for file: String in DirAccess.get_files_at(entry):
				if file.ends_with(".gd"):
					files.append(entry.path_join(file))
		for path: String in files:
			var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
			var bare: Array[String] = []
			for i: int in lines.size():
				var m: RegExMatch = regex.search(lines[i])
				if m != null and (i == 0 or not lines[i - 1].strip_edges().begins_with("##")):
					bare.append(m.get_string(2))
			check(bare.is_empty(), "%s documents every export %s" % [path.get_file(), bare])
