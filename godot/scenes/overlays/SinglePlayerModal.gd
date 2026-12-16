class_name SinglePlayerModal
extends BaseModal

## Modal overlay allowing players to configure a single player match:
## pick the game mode (tiles), then solo or bots (a segmented choice), the bots themselves,
## the deck and the rules. A mode that needs opponents disables SOLO instead of failing
## after AVVIA.

enum MatchType {
	SOLO,
	BOTS
}

## Bots a match can hold, and how many rows of the list show before it scrolls.
const MAX_BOTS: int = 7
const VISIBLE_BOT_ROWS: int = 4
const BOT_ROW_HEIGHT: float = 44.0
const BOT_ROW_GAP: float = 6.0

const MODE_TILE_SCENE: PackedScene = preload("res://scenes/ui/components/ModeTile.tscn")
const LIST_ROW_SCENE: PackedScene = preload("res://scenes/ui/components/ListRow.tscn")

@onready var header: ModalHeader = %Header
@onready var cancel_btn: Button = %CancelButton
@onready var start_btn: Button = %StartButton

@onready var solo_btn: Button = %SoloSegment
@onready var bots_btn: Button = %BotsSegment
@onready var solo_reason: Label = %SoloReason

@onready var modes_grid: GridContainer = %ModesGrid
@onready var bots_section: VBoxContainer = %BotsSection
@onready var add_bot_btn: Button = %AddBotButton
@onready var bots_scroll: ScrollContainer = %BotsScroll
@onready var bots_list: VBoxContainer = %BotsList

@onready var rules_btn: Button = %RulesButton
@onready var rules_summary: Label = %RulesSummary
@onready var deck_option: OptionButton = %DeckOption

var selected_match_type: MatchType = MatchType.SOLO
var available_deck_keys: Array = []
var custom_rules: Dictionary = {}
var selected_mode: int = 0
var _mode_group: ButtonGroup = ButtonGroup.new()

func _ready() -> void:
	super._ready()

	header.close_pressed.connect(close)
	cancel_btn.pressed.connect(close)
	start_btn.pressed.connect(_on_start_pressed)
	rules_btn.pressed.connect(_on_rules_pressed)

	var type_group: ButtonGroup = ButtonGroup.new()
	solo_btn.button_group = type_group
	bots_btn.button_group = type_group
	solo_btn.toggled.connect(_on_solo_toggled)
	bots_btn.toggled.connect(_on_bots_toggled)
	add_bot_btn.pressed.connect(_on_add_bot_pressed)

	_build_mode_tiles()
	_populate_decks()

	# Populate initial 2 bots for bot mode
	var rnd_name: String = BotPlayer.get_random_name(_get_current_bot_names())
	_add_bot_row(rnd_name, BotDifficultyProfile.DifficultyLevel.MEDIO)
	rnd_name = BotPlayer.get_random_name(_get_current_bot_names())
	_add_bot_row(rnd_name, BotDifficultyProfile.DifficultyLevel.MEDIO)

	_update_match_type_ui()
	_refresh_mode_dependent()

# --- Game mode tiles -------------------------------------------------------------------------

func _build_mode_tiles() -> void:
	selected_mode = GameRules.get_active_mode_type()
	for mode_key: int in GameRules.modes.keys():
		var mode: BaseGameMode = GameRules.modes[mode_key]
		var tile: ModeTile = MODE_TILE_SCENE.instantiate() as ModeTile
		tile.button_group = _mode_group
		tile.setup(mode, mode_key, tr("MODE_DESC_%s" % GameRules.GameModeType.keys()[mode_key]), mini(mode.max_players, MAX_BOTS + 1))
		tile.button_pressed = mode_key == selected_mode
		tile.chosen.connect(_on_mode_tile_pressed)
		modes_grid.add_child(tile)
func _on_mode_tile_pressed(mode_key: int) -> void:
	SoundManager.play_chip_clack()
	selected_mode = mode_key
	GameRules.set_mode(mode_key)
	custom_rules.clear()
	_refresh_mode_dependent()

## Everything that follows from the chosen mode: whether SOLO is allowed, and the rules line.
func _refresh_mode_dependent() -> void:
	var needed: int = GameRules.active_mode.min_players
	var solo_allowed: bool = needed <= 1
	var bots_allowed: bool = GameRules.active_mode.max_players > 1
	solo_btn.disabled = not solo_allowed
	bots_btn.disabled = not bots_allowed
	solo_reason.visible = not solo_allowed or not bots_allowed
	solo_reason.text = tr("SP_SOLO_NEEDS_OPPONENTS") % needed if not solo_allowed else tr("SP_SOLO_ONLY")
	if not solo_allowed and selected_match_type == MatchType.SOLO:
		bots_btn.button_pressed = true
	elif not bots_allowed and selected_match_type == MatchType.BOTS:
		solo_btn.button_pressed = true
	_update_rules_summary()

func _update_rules_summary() -> void:
	var rules: Dictionary = custom_rules if not custom_rules.is_empty() else GameRules.get_active_mode_dict()
	rules_summary.text = GameRules.active_mode.summary_text(rules)

# --- Decks ------------------------------------------------------------------------------------

func _populate_decks() -> void:
	deck_option.clear()
	var deck_dict: Dictionary = DecksManager.get_available_deck_paths()
	available_deck_keys = deck_dict.keys()

	var selected_idx: int = 0
	for i in range(available_deck_keys.size()):
		var d_name: String = available_deck_keys[i]
		deck_option.add_item(d_name, i)
		if deck_dict[d_name] == GameSession.selected_deck_path:
			selected_idx = i

	deck_option.selected = selected_idx

# --- Solo / bots ------------------------------------------------------------------------------

func _on_solo_toggled(toggled: bool) -> void:
	if toggled:
		selected_match_type = MatchType.SOLO
		_update_match_type_ui()

func _on_bots_toggled(toggled: bool) -> void:
	if toggled:
		selected_match_type = MatchType.BOTS
		_update_match_type_ui()

func _update_match_type_ui() -> void:
	bots_section.visible = (selected_match_type == MatchType.BOTS)

func _get_current_bot_names() -> Array:
	var names: Array = []
	for child in bots_list.get_children():
		var name_edit: LineEdit = _bot_part(child, "NameEdit") as LineEdit
		if name_edit:
			names.append(name_edit.text.strip_edges())
	return names

## A named control of a bot row; the rows are ListRows, so the controls sit one level down.
func _bot_part(row: Node, part_name: String) -> Node:
	return row.find_child(part_name, true, false)

func _on_add_bot_pressed() -> void:
	SoundManager.play_chip_clack()
	var rnd_name: String = BotPlayer.get_random_name(_get_current_bot_names())
	_add_bot_row(rnd_name, BotDifficultyProfile.DifficultyLevel.MEDIO)

func _add_bot_row(b_name: String, b_diff: int) -> void:
	if bots_list.get_child_count() >= MAX_BOTS:
		return

	var row: ListRow = LIST_ROW_SCENE.instantiate() as ListRow
	row.theme_type_variation = &"RowPlain"
	row.custom_minimum_size = Vector2(0, BOT_ROW_HEIGHT)

	# The disc wears the colour and the face this bot will have at the table; _update_bot_ui_states
	# keeps them in step with the row's position.
	var avatar: AvatarDisc = AvatarDisc.make(b_name, Color.WHITE, 34.0)
	avatar.name = "Avatar"
	row.add_leading(avatar)

	var name_edit: LineEdit = LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.text = b_name
	name_edit.custom_minimum_size = Vector2(160, 40)
	name_edit.theme_type_variation = &"NameField"
	name_edit.text_changed.connect(func(_t: String) -> void: _update_bot_ui_states())
	row.set_main(name_edit)

	var diff_opt: OptionButton = OptionButton.new()
	diff_opt.name = "DiffOption"
	diff_opt.custom_minimum_size = Vector2(160, 40)
	diff_opt.add_item(tr("DIFF_EASY"), BotDifficultyProfile.DifficultyLevel.FACILE)
	diff_opt.add_item(tr("DIFF_MEDIUM"), BotDifficultyProfile.DifficultyLevel.MEDIO)
	diff_opt.add_item(tr("DIFF_HARD"), BotDifficultyProfile.DifficultyLevel.DIFFICILE)
	diff_opt.add_item(tr("DIFF_EXPERT"), BotDifficultyProfile.DifficultyLevel.ESPERTO)
	diff_opt.selected = b_diff
	row.add_trailing(diff_opt)

	# Removing a bot is routine, not destructive: a quiet white button, not a pink one.
	var remove_btn: Button = Button.new()
	remove_btn.name = "RemoveBtn"
	remove_btn.icon = UiIcons.CLOSE
	remove_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	remove_btn.custom_minimum_size = Vector2(40, 40)
	remove_btn.theme_type_variation = &"IconDenseSecondary"
	remove_btn.pressed.connect(func() -> void: _remove_bot_row(row))
	row.add_trailing(remove_btn)
	bots_list.add_child(row)
	_update_bot_ui_states()

func _remove_bot_row(row: Node) -> void:
	if bots_list.get_child_count() <= 1:
		return
	SoundManager.play_chip_clack()
	bots_list.remove_child(row)
	row.queue_free()
	_update_bot_ui_states()

func _update_bot_ui_states() -> void:
	var rows: Array = bots_list.get_children()
	var count: int = rows.size()
	add_bot_btn.disabled = (count >= MAX_BOTS)

	# The list grows with the bots up to VISIBLE_BOT_ROWS, then it scrolls: no half-cut rows.
	var shown: int = mini(count, VISIBLE_BOT_ROWS)
	bots_scroll.custom_minimum_size.y = shown * BOT_ROW_HEIGHT + maxi(shown - 1, 0) * BOT_ROW_GAP

	var idx: int = 1
	for r: Node in rows:
		var name_edit: LineEdit = _bot_part(r, "NameEdit") as LineEdit
		var avatar: AvatarDisc = _bot_part(r, "Avatar") as AvatarDisc
		if avatar and name_edit:
			# Bots take peer ids 2, 3, ... in the order of the rows (see _on_start_pressed).
			avatar.apply(name_edit.text, NetworkManager.player_color(idx + 1), 34.0)
			avatar.apply_face(Avatars.bot_def(name_edit.text))
		var rem_btn: Button = _bot_part(r, "RemoveBtn") as Button
		if rem_btn:
			rem_btn.disabled = (count <= 1)
		idx += 1

# --- Rules, start -----------------------------------------------------------------------------

func _on_rules_pressed() -> void:
	SoundManager.play_chip_clack()
	var rules_modal_scene: PackedScene = preload("res://scenes/overlays/GameRulesModal.tscn")
	var modal: GameRulesModal = rules_modal_scene.instantiate() as GameRulesModal
	modal.setup(custom_rules, false)
	modal.rules_confirmed.connect(func(new_rules: Dictionary) -> void:
		custom_rules = new_rules
		_update_rules_summary()
	)
	OverlayManager.push_modal(modal)

func _on_start_pressed() -> void:
	SoundManager.play_card_place()

	# Apply selected deck
	var deck_dict: Dictionary = DecksManager.get_available_deck_paths()
	if deck_option.selected >= 0 and deck_option.selected < available_deck_keys.size():
		var d_name: String = available_deck_keys[deck_option.selected]
		GameSession.selected_deck_path = deck_dict.get(d_name, GameSession.selected_deck_path)

	# Apply selected game mode
	GameRules.set_mode(selected_mode)

	# Refuse to start when the selected deck cannot seat every player
	var seats: int = 1
	if selected_match_type == MatchType.BOTS:
		for row in bots_list.get_children():
			if not row.is_queued_for_deletion():
				seats += 1
	var deck_error: String = DecksManager.get_match_error(GameSession.selected_deck_path, seats)
	# The UI already disables SOLO for a mode that needs opponents; this is the backstop.
	if seats < GameRules.active_mode.min_players:
		MessageModal.show_message(tr("SP_NEED_OPPONENTS_TITLE"), tr("SP_NEED_OPPONENTS_BODY"), MessageModal.Kind.WARNING)
		return
	var roster_error: String = GameRules.active_mode.roster_error(seats)
	if not roster_error.is_empty():
		MessageModal.show_message(tr("SP_NEED_OPPONENTS_TITLE"), roster_error, MessageModal.Kind.WARNING)
		return
	if not deck_error.is_empty():
		MessageModal.show_message(tr("SP_DECK_TOO_SMALL"), deck_error, MessageModal.Kind.WARNING)
		return

	# Apply any customized rules if specified
	if not custom_rules.is_empty():
		GameRules.apply_custom_rules(custom_rules)

	# Clean session
	NetworkManager.disconnect_session()
	GameSession.reset_session()

	var human_name: String = NetworkManager.local_player_name if not NetworkManager.local_player_name.is_empty() else tr("SP_PLAYER_DEFAULT")

	if selected_match_type == MatchType.SOLO:
		GameSession.is_single_player = true
		GameSession.bots_roster.clear()

		NetworkManager.players[1] = {
			"name": human_name,
			"ready": true,
			"tokens": GameRules.active_mode.starting_tokens,
			"is_host": true,
			"is_bot": false
		}
	else:
		GameSession.is_single_player = false
		GameSession.bots_roster.clear()

		NetworkManager.players[1] = {
			"name": human_name,
			"ready": true,
			"tokens": GameRules.active_mode.starting_tokens,
			"is_host": true,
			"is_bot": false
		}

		var bot_idx: int = 2
		for row in bots_list.get_children():
			if row.is_queued_for_deletion():
				continue
			var name_edit: LineEdit = _bot_part(row, "NameEdit") as LineEdit
			var diff_opt: OptionButton = _bot_part(row, "DiffOption") as OptionButton
			var b_name: String = name_edit.text.strip_edges() if name_edit else ""
			if b_name.is_empty():
				b_name = "Bot " + str(bot_idx)
			var b_diff: int = diff_opt.selected if diff_opt else int(BotDifficultyProfile.DifficultyLevel.MEDIO)

			GameSession.bots_roster.append({
				"peer_id": bot_idx,
				"name": b_name,
				"difficulty": b_diff
			})

			NetworkManager.players[bot_idx] = {
				"name": b_name,
				"ready": true,
				"tokens": GameRules.active_mode.starting_tokens,
				"is_host": false,
				"is_bot": true,
				"difficulty": b_diff
			}
			bot_idx += 1

	close()
	var mode_tut_id: StringName = GameRules.active_mode.tutorial_id()
	if Tutorials.should_show(mode_tut_id):
		var tut_modal: TutorialModal = Tutorials.show_intro(mode_tut_id)
		if tut_modal != null:
			await tut_modal.closed
	SceneRouter.change_scene(SceneRouter.AppScene.GAME)
