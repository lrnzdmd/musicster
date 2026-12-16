extends SceneTree

## Renders every modal (and the states that need data) plus a real solo Classic match to PNG,
## with the real Main.tscn and theme, so a UI change can be compared before/after.
##
## Usage (needs a real window, not --headless):
##   UI_RENDER_OUT=C:/tmp/shots/ UI_RENDER_LOCALE=it \
##     godot --path godot --resolution 1920x1080 -s res://tools/dev/ui_render.gd
## Optional: UI_RENDER_ONLY=ExitConfirmModal,GameOverPodium (comma list of shot names),
##           UI_RENDER_SIZE=1280x720, UI_RENDER_THEME=neo-light.

const MODALS: Array[String] = [
	"ExitConfirmModal", "MessageModal", "NamingDialog", "RemotePauseOverlay",
	"GameOverPodium", "PlayModal", "SinglePlayerModal", "SettingsModal",
	"GameRulesModal", "CollectionModal", "DeckViewModal", "DeckBuilderModal",
	"AvatarPickerModal",
]
const DECK_PATH: String = "res://decks/megamix-1.json"

var _out: String = ""
var _only: PackedStringArray = PackedStringArray()

func _initialize() -> void:
	_out = OS.get_environment("UI_RENDER_OUT")
	if _out.is_empty():
		_out = OS.get_user_data_dir().path_join("ui_render/")
	if not _out.ends_with("/"):
		_out += "/"
	DirAccess.make_dir_recursive_absolute(_out)
	var only: String = OS.get_environment("UI_RENDER_ONLY")
	if not only.is_empty():
		_only = only.split(",", false)
	_run.call_deferred()

func _wanted(shot_name: String) -> bool:
	return _only.is_empty() or _only.has(shot_name)

func _wait(frames: int) -> void:
	for i in frames:
		await process_frame

func _shot(shot_name: String) -> void:
	await _wait(3)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out + shot_name + ".png")
	print("[ui_render] saved ", _out + shot_name + ".png")

func _push(om: Node, scene_name: String) -> Node:
	var inst: Node = load("res://scenes/overlays/%s.tscn" % scene_name).instantiate()
	om.push_modal(inst)
	return inst

func _pop(om: Node, modal: Node) -> void:
	om.pop_modal(modal)
	await _wait(10)

func _run() -> void:
	var size_env: String = OS.get_environment("UI_RENDER_SIZE")
	var win_size: Vector2i = Vector2i(1920, 1080)
	if size_env.contains("x"):
		var parts: PackedStringArray = size_env.split("x")
		win_size = Vector2i(int(parts[0]), int(parts[1]))
	root.size = win_size
	DisplayServer.window_set_size(win_size)
	var locale: String = OS.get_environment("UI_RENDER_LOCALE")
	if not locale.is_empty():
		TranslationServer.set_locale(locale)

	if root.get_node_or_null("Main") == null:
		root.add_child(load("res://scenes/app/Main.tscn").instantiate())
	await _wait(120)
	var theme_name: String = OS.get_environment("UI_RENDER_THEME")
	if not theme_name.is_empty():
		root.get_node("ThemeManager").set_theme_by_name(theme_name)
		await _wait(10)
	var om: Node = root.get_node("OverlayManager")
	om._setup_nodes()
	root.get_node("GameSession").selected_deck_path = DECK_PATH
	if _wanted("lobby"):
		# Straight past the intro. 2 = SceneRouter.AppScene.LOBBY (enums cannot be named from -s).
		root.get_node("SceneRouter").change_scene(2)
		await _wait(90)
		await _shot("lobby")

	for m: String in MODALS:
		if not _wanted(m):
			continue
		var inst: Node = _push(om, m)
		match m:
			"ExitConfirmModal":
				# 2 = ExitContext.ABORT_MATCH. Class names that pull in autoload references
				# cannot be compiled from a -s script, so the enum is not named here.
				inst.set_context(2)
			"GameOverPodium":
				# Each player wears an avatar of their own, as the roster of a real room would say.
				root.get_node("NetworkManager").players = {1: {"name": "Marco", "avatar": "freddie_mercury"}, 2: {"name": "Giulia", "avatar": "stevie_nicks"}, 3: {"name": "Dr. GanjaWeed", "avatar": "notorious_big"}, 4: {"name": "Picceleo", "avatar": "slash"}}
				inst.setup([
					{"id": 2, "name": "Giulia", "score": 10, "tokens": 3},
					{"id": 1, "name": "Marco", "score": 7, "tokens": 1},
					{"id": 3, "name": "Dr. GanjaWeed", "score": 5, "tokens": 0},
					{"id": 4, "name": "Picceleo", "score": 4, "tokens": 2},
				], "Giulia", 10)
			"MessageModal":
				var title_lbl: Label = inst.get_node_or_null("%TitleLabel")
				var body_lbl: Label = inst.get_node_or_null("%BodyLabel")
				if inst.has_method("setup"):
					inst.call("setup", tr("HOST_DISCONNECTED_TITLE"), tr("HOST_DISCONNECTED_BODY"))
				else:
					if title_lbl: title_lbl.text = tr("HOST_DISCONNECTED_TITLE")
					if body_lbl: body_lbl.text = tr("HOST_DISCONNECTED_BODY")
			"RemotePauseOverlay":
				root.get_node("NetworkManager").players = {2: {"name": "Giulia", "avatar": "stevie_nicks"}}
				inst.set_paused_by("Giulia")
			"NamingDialog":
				if inst.has_method("open"):
					inst.open()
			"DeckViewModal":
				await _wait(5)
				inst.set_deck(DECK_PATH)
		await _wait(70)
		await _shot(m)
		await _pop(om, inst)

	if _wanted("bet_tokens"):
		# Three bets on slots, each with its bettor's face and name tag; the last has no avatar.
		root.get_node("NetworkManager").players = {2: {"name": "Giulia", "avatar": "stevie_nicks"}, 3: {"name": "Marco", "avatar": "freddie_mercury"}}
		root.get_node("SceneRouter").change_scene(2)
		var layer := CanvasLayer.new()
		layer.layer = 50
		root.add_child(layer)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 80)
		row.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		layer.add_child(row)
		var bets: Array = [{"name": "Giulia", "seq": 1, "peer_id": 2, "color": 0xFF2A6D00}, {"name": "Marco", "seq": 2, "peer_id": 3, "color": 0x00D7EB00}, {"name": "Ospite", "seq": 3}]
		for bet: Dictionary in bets:
			var slot: Node = load("res://scenes/ui/TimelineSlot.tscn").instantiate()
			row.add_child(slot)
			slot.set_bet(bet)
		await _wait(60)
		await _shot("bet_tokens")
		layer.queue_free()
	if _wanted("AvatarPickerModal_locked"):
		# The unlocks as they will be once enforced: the earned avatars show as silhouettes.
		var config: Resource = root.get_node("Progression").config()
		config.enforce_unlocks = true
		var picker: Node = _push(om, "AvatarPickerModal")
		await _wait(70)
		await _shot("AvatarPickerModal_locked")
		await _pop(om, picker)
		config.enforce_unlocks = false
	if _wanted("AvatarPickerModal_tutorial"):
		# The picker's tutorial on top of it: its stickers must stay under the tutorial.
		var picker: Node = _push(om, "AvatarPickerModal")
		await _wait(10)
		var tutorial: Node = root.get_node("Tutorials").show_intro(&"screen_avatars", true)
		await _wait(70)
		tutorial.get_node("%Bubble").finish_typing()
		await _shot("AvatarPickerModal_tutorial")
		await _pop(om, tutorial)
		await _pop(om, picker)

	# The welcome tutorial on its first page (text typed out) and on its last.
	for tutorial_shot: Array in [["TutorialModal", 0], ["TutorialModal_last", -1]]:
		if not _wanted(tutorial_shot[0]):
			continue
		var tutorial: Node = root.get_node("Tutorials").show_intro(&"screen_welcome", true)
		await _wait(10)
		var bubble: Node = tutorial.get_node("%Bubble")
		var next_btn: BaseButton = tutorial.get_node("%NextButton")
		if int(tutorial_shot[1]) < 0:
			for i: int in tutorial.tutorial().pages.size() - 1:
				bubble.finish_typing()
				next_btn.pressed.emit()
		await _wait(70)
		bubble.finish_typing()
		await _shot(tutorial_shot[0])
		await _pop(om, tutorial)

	if _wanted("SinglePlayerModal_bots"):
		var sp: Node = _push(om, "SinglePlayerModal")
		await _wait(10)
		var bots_toggle: BaseButton = sp.get_node_or_null("%BotsSegment")
		if bots_toggle:
			bots_toggle.button_pressed = true
			if sp.has_method("_on_bots_toggled"):
				sp._on_bots_toggled(true)
		var add_bot: BaseButton = sp.get_node_or_null("%AddBotButton")
		if add_bot:
			add_bot.pressed.emit()
		await _wait(60)
		await _shot("SinglePlayerModal_bots")
		await _pop(om, sp)

	# The rules modal in the other modes (rows are built per mode) and read-only for a guest.
	for rules_shot: Array in [
		["GameRulesModal_quiz", "res://data/models/MusicQuizGameMode.gd", false],
		["GameRulesModal_banda", "res://data/models/MusicabandaGameMode.gd", false],
		["GameRulesModal_hardcore", "res://data/models/MusicabandaHardcoreGameMode.gd", false],
		["GameRulesModal_readonly", "", true],
	]:
		if not _wanted(rules_shot[0]):
			continue
		var game_rules: Node = root.get_node("GameRules")
		var saved_mode: Variant = game_rules.active_mode
		if not String(rules_shot[1]).is_empty():
			game_rules.active_mode = load(rules_shot[1]).new()
		var rules_modal: Node = load("res://scenes/overlays/GameRulesModal.tscn").instantiate()
		rules_modal.setup(game_rules.get_active_mode_dict(), rules_shot[2])
		om.push_modal(rules_modal)
		await _wait(70)
		await _shot(rules_shot[0])
		await _pop(om, rules_modal)
		game_rules.active_mode = saved_mode

	# Six players: three steps and three rows (Classic).
	if _wanted("GameOverPodium_six"):
		var pod6: Node = _push(om, "GameOverPodium")
		pod6.setup([
			{"id": 3, "name": "Dr. GanjaWeed", "score": 6, "tokens": 0},
			{"id": 2, "name": "Giulia", "score": 10, "tokens": 3},
			{"id": 1, "name": "Marco", "score": 7, "tokens": 1},
			{"id": 4, "name": "Picceleo", "score": 4, "tokens": 2},
			{"id": 5, "name": "Bot Alfa", "score": 3, "tokens": 1},
			{"id": 6, "name": "Bot Beta", "score": 1, "tokens": 0},
		], "Giulia", 10)
		await _wait(70)
		await _shot("GameOverPodium_six")
		await _pop(om, pod6)

	if _wanted("GameOverPodium_points"):
		var rules: Node = root.get_node("GameRules")
		var previous_mode: Variant = rules.active_mode
		rules.active_mode = load("res://data/models/MusicQuizGameMode.gd").new()
		var pod: Node = _push(om, "GameOverPodium")
		pod.setup([{"name": "Giulia", "score": 12}, {"name": "Marco", "score": 7}, {"name": "Dr. GanjaWeed", "score": 5}], "Giulia", 10)
		await _wait(70)
		await _shot("GameOverPodium_points")
		await _pop(om, pod)
		rules.active_mode = previous_mode

	# MessageModal in the other two kinds (0 = INFO, 1 = WARNING; the default, ERROR, is "MessageModal").
	for kind_shot: Array in [["MessageModal_info", 0], ["MessageModal_warning", 1]]:
		if _wanted(kind_shot[0]):
			var msg: Node = _push(om, "MessageModal")
			msg.call("setup", tr("SP_NEED_OPPONENTS_TITLE"), tr("MSG_QUIZ_NEEDS_PLAYERS_BODY"), kind_shot[1])
			await _wait(70)
			await _shot(kind_shot[0])
			await _pop(om, msg)

	# The pause overlay as seen by the player who paused (the default shot is the others' view).
	if _wanted("RemotePauseOverlay_pauser"):
		var pause: Node = _push(om, "RemotePauseOverlay")
		pause.set_paused_by("Giulia")
		pause.set_resume_callback(func() -> void: pass)
		await _wait(70)
		await _shot("RemotePauseOverlay_pauser")
		await _pop(om, pause)

	if _wanted("Stacked"):
		var below: Node = _push(om, "SinglePlayerModal")
		await _wait(20)
		var above: Node = _push(om, "MessageModal")
		# 1 = MessageModal.Kind.WARNING (enum values, not names: -s scripts cannot name autoload-dependent classes).
		above.call("setup", tr("SP_DECK_TOO_SMALL"), tr("MSG_QUIZ_DECK_SMALL_BODY"), 1)
		await _wait(60)
		await _shot("Stacked")
		await _pop(om, above)
		await _pop(om, below)

	if _wanted("DeckBuilderModal_edit"):
		var builder: Node = _push(om, "DeckBuilderModal")
		builder.setup_edit_deck(DECK_PATH)
		await _wait(90)
		await _shot("DeckBuilderModal_edit")
		await _pop(om, builder)

	if _wanted("DeckViewModal_filtered"):
		var view: Node = _push(om, "DeckViewModal")
		await _wait(5)
		view.set_deck(DECK_PATH, "MEGAMIX 1")
		view.get_node("%Decades").select(1980)
		view._on_decade_pressed(1980)
		view._select_card(2)
		await _wait(70)
		await _shot("DeckViewModal_filtered")
		await _pop(om, view)

	if _wanted("RandomDeckModal"):
		var random: Node = _push(om, "RandomDeckModal")
		await _wait(70)
		await _shot("RandomDeckModal")
		await _pop(om, random)

	if _wanted("YearEditModal"):
		var year_edit: Node = _push(om, "YearEditModal")
		var reissue: Card = Card.from_dict({"artist": "Queen", "title": "Bohemian Rhapsody (Remastered 2011)", "year": 2011})
		year_edit.setup(reissue)
		await _wait(70)
		await _shot("YearEditModal")
		await _pop(om, year_edit)

	if _wanted("ConfirmModal"):
		var confirm: Node = _push(om, "ConfirmModal")
		confirm.setup(tr("DB_DISCARD_TITLE"), tr("DB_DISCARD_BODY"), tr("DB_DISCARD_CONFIRM"), Callable())
		await _wait(70)
		await _shot("ConfirmModal")
		await _pop(om, confirm)

	if _wanted("slot_expanded"):
		# An open timeline slot at card size, next to a real card: the ghost wedges and the radius.
		var backdrop: ColorRect = ColorRect.new()
		backdrop.color = Color(0.07, 0.2, 0.14)
		backdrop.size = Vector2(1920, 1080)
		var top_layer: CanvasLayer = CanvasLayer.new()
		top_layer.layer = 100
		root.add_child(top_layer)
		top_layer.add_child(backdrop)
		var slot: Control = load("res://scenes/ui/TimelineSlot.tscn").instantiate()
		slot.full_size = Vector2(168, 252)
		backdrop.add_child(slot)
		slot.position = Vector2(200, 200)
		slot.setup(0, true)
		slot.set_expanded(true, false)
		var sample: Control = load("res://scenes/ui/Card.tscn").instantiate()
		backdrop.add_child(sample)
		sample.position = Vector2(420, 200)
		await _wait(30)
		await _shot("slot_expanded")
		top_layer.queue_free()
		await _wait(5)
	# Game screens. One match per run (the shot names pick the mode and the stage):
	#   game_classic / game_classic_betting / game_classic_verdict  - Classic, listening, bets, verdict
	#   game_classic_8                                              - Classic with seven bots
	#   game_musicabanda, game_hardcore, game_musicquiz             - the points modes
	for game_shot: String in ["game_classic", "game_classic_betting", "game_classic_verdict",
			"game_classic_8", "game_musicabanda", "game_musicabanda_powers", "game_hardcore", "game_musicquiz"]:
		if _wanted(game_shot):
			await _run_game(om, game_shot)
			break
	quit()


## Starts a match through the real SinglePlayerModal and takes the shots the name asks for.
func _run_game(om: Node, shot_name: String) -> void:
	var mode_idx: int = 0
	var bot_count: int = 2
	match shot_name:
		"game_classic_8":
			bot_count = 7
		"game_musicabanda", "game_musicabanda_powers":
			mode_idx = 1
		"game_hardcore":
			mode_idx = 2
		"game_musicquiz":
			mode_idx = 3
	var sp: Node = _push(om, "SinglePlayerModal")
	await _wait(10)
	var modes_grid: Node = sp.get_node_or_null("%ModesGrid")
	if modes_grid and mode_idx < modes_grid.get_child_count():
		var tile: BaseButton = modes_grid.get_child(mode_idx) as BaseButton
		if tile:
			tile.button_pressed = true
			if sp.has_method("_on_mode_tile_pressed"):
				sp._on_mode_tile_pressed(int(tile.get_meta("mode_key", mode_idx)))
	var bots_toggle: BaseButton = sp.get_node_or_null("%BotsSegment")
	if bots_toggle == null:
		bots_toggle = sp.get_node_or_null("%BotsCheckBox")
	if bots_toggle:
		bots_toggle.button_pressed = true
		if sp.has_method("_on_bots_toggled"):
			sp._on_bots_toggled(true)
	var add_bot: BaseButton = sp.get_node_or_null("%AddBotButton")
	for i in maxi(bot_count - 2, 0):
		if add_bot:
			add_bot.pressed.emit()
	var deck_opt: OptionButton = sp.get_node_or_null("%DeckOption")
	if deck_opt:
		for i in deck_opt.item_count:
			if deck_opt.get_item_text(i).to_upper().begins_with("MEGAMIX"):
				deck_opt.select(i)
				deck_opt.item_selected.emit(i)
				break
	await _wait(10)
	sp.get_node("%StartButton").pressed.emit()
	await _wait(900)
	var game: Node = _find_scene(root, ["GameScene", "MusicabandaScene", "MusicQuizScene"])
	await _shot(shot_name if shot_name != "game_classic_betting" and shot_name != "game_classic_verdict" else "game_classic")
	if shot_name == "game_musicabanda_powers" and game != null:
		# The power bar only shows on a bot's turn; force it on to see the power cards.
		game.set("active_peer", 0)
		await _wait(40)
		await _shot("game_musicabanda_powers")
	if shot_name == "game_classic_betting" or shot_name == "game_classic_verdict":
		if game != null and game.has_method("_on_slot_chosen"):
			game._on_slot_chosen(0)
		await _wait(240)
		await _shot("game_classic_betting")
	if shot_name == "game_classic_verdict":
		if game != null and game.has_method("_on_reveal_button_pressed"):
			game._on_reveal_button_pressed()
		await _wait(420)
		await _shot("game_classic_verdict")


func _find_scene(node: Node, names: Array) -> Node:
	if names.has(String(node.name)) and node.get_script() != null:
		return node
	for child: Node in node.get_children():
		var found: Node = _find_scene(child, names)
		if found != null:
			return found
	return null