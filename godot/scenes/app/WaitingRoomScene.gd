extends Control

## Waiting Room Scene for Musicster.
## Handles synchronized player roster, Game Mode selection, deck selection, and match start.
## Nodes are looked up through scene unique names (%Name), so the layout can be
## rearranged in the editor without breaking the script.

@onready var player_list_box: VBoxContainer = %PlayerList
@onready var game_mode_option: OptionButton = %GameModeOption
@onready var rules_btn: Button = %RulesButton
@onready var deck_option: OptionButton = %DeckOption
@onready var ready_btn: Button = %ReadyButton
@onready var start_btn: Button = %StartGameButton
@onready var leave_btn: Button = %LeaveButton
@onready var status_lbl: Label = %RoomStatusLabel
@onready var room_code_lbl: Label = %RoomCodeLabel
@onready var invite_btn: Button = %InviteButton
@onready var menu_btn: Button = %MenuButton

@onready var roster_header_lbl: Label = %RosterHeader
@onready var add_bot_btn: Button = %AddBotButton
## The room's band: every player's avatar on stage, a ready one jumping.
@onready var band: AvatarBand = %Band

const LIST_ROW_SCENE: PackedScene = preload("res://scenes/ui/components/ListRow.tscn")

var is_local_ready: bool = false
## The peers of the last roster seen, to tell who joined or left.
var _known_peers: Array = []

# The roster rows and the status chips used to be StyleBoxFlat and Color
# literals right here. They are theme roles now: RosterRow/RosterRowHost/
# RosterRowReady/RosterRowBot, RosterName, Badge* and BadgeText*.

func _ready() -> void:
	leave_btn.pressed.connect(_on_leave_pressed)
	ready_btn.pressed.connect(_on_ready_pressed)
	start_btn.pressed.connect(_on_start_pressed)
	if rules_btn:
		rules_btn.pressed.connect(_on_rules_pressed)
	if add_bot_btn:
		add_bot_btn.pressed.connect(_on_add_bot_pressed)

	NetworkManager.player_joined.connect(_on_roster_updated)
	_known_peers = NetworkManager.players.keys()
	NetworkManager.roster_updated.connect(func(players: Dictionary):
		_play_roster_change_sounds(players)
		# A guest's first roster is what tells it the room's track.
		AudioDirector.start_waiting_music(NetworkManager.room_waiting_track())
		_refresh_roster()
		_update_host_controls()
		if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
			rpc("_sync_custom_rules", GameRules.get_active_mode_dict(), GameRules.get_active_mode_type())
	)
	NetworkManager.player_left.connect(_on_player_left)
	NetworkManager.server_disconnected.connect(_on_server_disconnected)
	NetworkManager.join_refused.connect(_on_removed_from_room)
	NetworkManager.room_reach_changed.connect(_on_room_reach_changed)
	invite_btn.pressed.connect(_on_invite_pressed)
	menu_btn.pressed.connect(PauseMenuModal.open_for_waiting_room)

	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		for peer_id in NetworkManager.players.keys():
			if peer_id != 1 and not NetworkManager.players[peer_id].get("is_bot", false):
				NetworkManager.players[peer_id]["ready"] = false
		NetworkManager.rpc("_sync_roster", NetworkManager.players)

	_setup_game_modes()
	_setup_decks()
	_refresh_roster()
	_update_host_controls()
	_update_room_code()
	invite_btn.visible = NetworkManager.can_invite()
	# Back from a match, the room is open to joiners again.
	_publish_room_info()

## Opens Steam's invite dialog; without the overlay (the game was not started from Steam) the
## friends list of the Steam client is the way to invite.
func _on_invite_pressed() -> void:
	SoundManager.play_chip_clack()
	if not NetworkManager.invite_friends():
		MessageModal.show_message(tr("WR_INVITE_NO_OVERLAY_TITLE"), tr("WR_INVITE_NO_OVERLAY_BODY"), MessageModal.Kind.INFO)

## Tells the room's listing (a Steam lobby; nothing on ENet) which mode and deck are picked, and
## whether a late joiner is still welcome. The transport decides what to do with it.
func _publish_room_info(joinable: bool = true) -> void:
	var deck_name: String = ""
	var deck_dict: Dictionary = DecksManager.get_available_deck_paths()
	for key: String in deck_dict:
		if deck_dict[key] == GameSession.selected_deck_path:
			deck_name = key
			break
	NetworkManager.update_room_info(GameRules.get_mode_name(GameRules.get_active_mode_type()), deck_name, joinable)

## Called by SceneRouter when entering the room: the music is the room's, the same for everybody.
func on_enter(_data: Dictionary = {}) -> void:
	AudioDirector.start_waiting_music(NetworkManager.room_waiting_track())
	var welcome: TutorialModal = Tutorials.show_intro(&"screen_waiting_room")
	if welcome != null:
		welcome.closed.connect(func() -> void:
			Tutorials.show_intro(GameRules.active_mode.tutorial_id())
		, CONNECT_ONE_SHOT)
	else:
		Tutorials.show_intro(GameRules.active_mode.tutorial_id())

## Called by SceneRouter when leaving the room (a match starts, or the player goes back).
func on_exit() -> void:
	AudioDirector.stop_waiting_music(true)

# The badge shows the code a guest has to present when connecting over the
# internet; the transport then tells the host whether the room can be reached from outside.
func _update_room_code() -> void:
	if not room_code_lbl:
		return
	var code: String = NetworkManager.room_code if NetworkManager.is_host else NetworkManager.provided_code
	room_code_lbl.text = tr("WR_ROOM") + code if not code.is_empty() else tr("WAITING_ROOM_CODE")

func _on_room_reach_changed() -> void:
	_update_room_code()
	# A Steam lobby exists only once Steam answered: the invite appears with it.
	invite_btn.visible = NetworkManager.can_invite()
	if not NetworkManager.is_host or not room_code_lbl:
		return
	match NetworkManager.room_reach():
		NetTransport.Reach.PUBLIC:
			if not NetworkManager.room_public_address().is_empty():
				room_code_lbl.text = tr("WR_ROOM_ADDRESS") % [NetworkManager.room_code, NetworkManager.room_public_address(), NetworkManager.DEFAULT_PORT]
		NetTransport.Reach.LOCAL_ONLY:
			room_code_lbl.text = tr("WR_ROOM_FORWARD") % [NetworkManager.room_code, NetworkManager.DEFAULT_PORT]

func _setup_game_modes() -> void:
	game_mode_option.clear()
	for mode: int in GameRules.modes:
		game_mode_option.add_item(GameRules.get_mode_name(mode), mode)
	game_mode_option.select(game_mode_option.get_item_index(GameRules.get_active_mode_type()))
	game_mode_option.item_selected.connect(_on_mode_selected)
	game_mode_option.disabled = not multiplayer.is_server()

func _on_mode_selected(index: int) -> void:
	if multiplayer.is_server():
		GameRules.set_mode(game_mode_option.get_item_id(index))
		rpc("_sync_custom_rules", GameRules.get_active_mode_dict(), GameRules.get_active_mode_type())
		_publish_room_info()

var available_deck_keys: Array = []

func _setup_decks() -> void:
	deck_option.clear()
	var deck_dict: Dictionary = DecksManager.get_available_deck_paths()
	available_deck_keys = deck_dict.keys()

	var selected_idx: int = 0
	for i in range(available_deck_keys.size()):
		var deck_name: String = available_deck_keys[i]
		deck_option.add_item(deck_name, i)
		if deck_dict[deck_name] == GameSession.selected_deck_path:
			selected_idx = i

	deck_option.selected = selected_idx
	deck_option.disabled = not multiplayer.is_server()
	deck_option.item_selected.connect(_on_deck_selected)

func _on_deck_selected(idx: int) -> void:
	if not multiplayer.is_server():
		return
	var deck_dict: Dictionary = DecksManager.get_available_deck_paths()
	var deck_name: String = available_deck_keys[idx]
	GameSession.selected_deck_path = deck_dict[deck_name]
	rpc("_sync_deck_selection", GameSession.selected_deck_path, idx)
	_publish_room_info()

@rpc("authority", "call_local")
func _sync_deck_selection(path: String, idx: int) -> void:
	GameSession.selected_deck_path = path
	deck_option.selected = idx

func _are_all_players_ready() -> bool:
	for peer_id in NetworkManager.players.keys():
		var pinfo: Dictionary = NetworkManager.players[peer_id]
		var is_bot: bool = pinfo.get("is_bot", false)
		if is_bot:
			continue
		if not pinfo.get("ready", false):
			return false
	return true

func _update_host_controls() -> void:
	var is_host: bool = multiplayer.is_server()
	start_btn.visible = is_host
	ready_btn.visible = not is_host
	if is_host:
		var all_ready: bool = _are_all_players_ready()
		start_btn.disabled = not all_ready
		status_lbl.text = tr("WR_ALL_READY") if all_ready else tr("WR_WAITING_READY")
	if add_bot_btn:
		add_bot_btn.visible = is_host
		add_bot_btn.disabled = (NetworkManager.players.size() >= NetworkManager.MAX_PLAYERS)

func _on_add_bot_pressed() -> void:
	if not multiplayer.is_server():
		return
	if NetworkManager.players.size() >= NetworkManager.MAX_PLAYERS:
		return
	SoundManager.play_chip_clack()

	var existing_names: Array = []
	for p in NetworkManager.players.values():
		existing_names.append(p.get("name", ""))

	var bot_name: String = BotPlayer.get_random_name(existing_names)
	var bot_id: int = _get_next_bot_id()

	NetworkManager.players[bot_id] = {
		"name": bot_name,
		"ready": true,
		"tokens": GameRules.active_mode.starting_tokens,
		"is_host": false,
		"is_bot": true,
		"difficulty": BotDifficultyProfile.DifficultyLevel.MEDIO
	}

	NetworkManager.rpc("_sync_roster", NetworkManager.players)
	_refresh_roster()
	_update_host_controls()

func _get_next_bot_id() -> int:
	var id: int = 100
	while NetworkManager.players.has(id):
		id += 1
	return id

func _on_remove_bot_pressed(bot_id: int) -> void:
	if not multiplayer.is_server():
		return
	SoundManager.play_chip_clack()
	if NetworkManager.players.has(bot_id):
		NetworkManager.players.erase(bot_id)
		NetworkManager.rpc("_sync_roster", NetworkManager.players)
		_refresh_roster()
		_update_host_controls()

func _on_bot_difficulty_changed(bot_id: int, new_diff: int) -> void:
	if not multiplayer.is_server():
		return
	if NetworkManager.players.has(bot_id):
		NetworkManager.players[bot_id]["difficulty"] = new_diff
		NetworkManager.rpc("_sync_roster", NetworkManager.players)

func _refresh_roster() -> void:
	for child in player_list_box.get_children():
		child.queue_free()

	var player_count: int = NetworkManager.players.size()
	if roster_header_lbl:
		roster_header_lbl.text = tr("WR_PLAYERS_COUNT") % player_count

	var is_local_server: bool = multiplayer.is_server()
	var all_ready: bool = _are_all_players_ready()
	var on_stage: Array = []
	for stage_peer: int in NetworkManager.players.keys():
		var stage_info: Dictionary = NetworkManager.players[stage_peer]
		on_stage.append({"avatar": Avatars.def_for_peer(stage_peer), "ready": bool(stage_info.get("is_bot", false)) or bool(stage_info.get("ready", false))})
	band.show_players(on_stage)
	for peer_id in NetworkManager.players.keys():
		var pinfo: Dictionary = NetworkManager.players[peer_id]
		var is_host: bool = pinfo.get("is_host", false)
		var is_bot: bool = pinfo.get("is_bot", false)
		var is_ready: bool = true if is_bot else pinfo.get("ready", false)

		# Player row card: the panel is a theme role, one per state. The state is
		# chosen here; how it looks is not.
		var row: ListRow = LIST_ROW_SCENE.instantiate() as ListRow
		if is_host:
			row.theme_type_variation = &"RosterRowHost"
		elif is_bot:
			row.theme_type_variation = &"RosterRowBot"
		elif is_ready:
			row.theme_type_variation = &"RosterRowReady"
		else:
			row.theme_type_variation = &"RosterRow"
		row.separation = 10
		row.title_variation = &"RosterName"
		row.set_title(pinfo.get("name", "Giocatore"))
		# Only the face of the avatar: a whole sticker would not fit the row.
		row.add_leading(AvatarDisc.make_face(Avatars.def_for_peer(peer_id), str(pinfo.get("name", "")), NetworkManager.player_color(peer_id), 36.0))
		row.get_title_label().text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING

		if is_bot:
			# Bot badge
			row.add_trailing(_create_badge("BOT", &"BadgeBot", &"BadgeTextBot"))

			var bot_diff: int = pinfo.get("difficulty", BotDifficultyProfile.DifficultyLevel.MEDIO)
			if is_local_server:
				# Host can change difficulty
				var diff_opt: OptionButton = OptionButton.new()
				diff_opt.custom_minimum_size = Vector2(130, 32)
				diff_opt.add_item("Facile", BotDifficultyProfile.DifficultyLevel.FACILE)
				diff_opt.add_item("Medio", BotDifficultyProfile.DifficultyLevel.MEDIO)
				diff_opt.add_item("Difficile", BotDifficultyProfile.DifficultyLevel.DIFFICILE)
				diff_opt.add_item("Esperto", BotDifficultyProfile.DifficultyLevel.ESPERTO)
				diff_opt.selected = bot_diff
				var target_pid: int = peer_id
				diff_opt.item_selected.connect(func(idx: int): _on_bot_difficulty_changed(target_pid, idx))
				row.add_trailing(diff_opt)
			else:
				# Guests see read-only difficulty badge
				var diff_name: String = BotDifficultyProfile.get_difficulty_name(bot_diff).to_upper()
				row.add_trailing(_create_badge(diff_name, &"BadgeDifficulty", &"BadgeTextDifficulty"))

			# Ready badge
			row.add_trailing(_create_badge("PRONTO", &"BadgeReady", &"BadgeTextReady"))

			# Remove bot button (host only)
			if is_local_server:
				var remove_btn: Button = _create_remove_button()
				var target_pid: int = peer_id
				remove_btn.pressed.connect(func(): _on_remove_bot_pressed(target_pid))
				row.add_trailing(remove_btn)
		else:
			# Human player
			if is_host:
				row.add_trailing(_create_badge("HOST", &"BadgeHost", &"BadgeTextHost"))

			if is_ready:
				row.add_trailing(_create_badge("PRONTO", &"BadgeReady", &"BadgeTextReady"))
			else:
				row.add_trailing(_create_badge("IN ATTESA", &"BadgeWaiting", &"BadgeTextWaiting"))

			# Kick (host only, never the host itself): rooms can be public, so the host can show
			# someone the door.
			if is_local_server and not is_host:
				var kick_btn: Button = _create_remove_button()
				kick_btn.tooltip_text = tr("WR_KICK") if ThemeManager.TOOLTIPS_ENABLED else ""
				var target_pid: int = peer_id
				var target_name: String = pinfo.get("name", "")
				kick_btn.pressed.connect(func(): _on_kick_pressed(target_pid, target_name))
				row.add_trailing(kick_btn)

		player_list_box.add_child(row)

	if is_local_server:
		start_btn.disabled = not all_ready
		status_lbl.text = tr("WR_ALL_READY") if all_ready else tr("WR_WAITING_READY")

## The host's "remove from the room" button of a roster row (a bot, or a kicked player).
func _create_remove_button() -> Button:
	var remove_btn: Button = Button.new()
	remove_btn.icon = UiIcons.CLOSE
	remove_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	remove_btn.custom_minimum_size = Vector2(36, 32)
	remove_btn.theme_type_variation = &"ActionDanger"
	return remove_btn

func _on_kick_pressed(peer_id: int, player_name: String) -> void:
	SoundManager.play_chip_clack()
	ConfirmModal.ask(tr("WR_KICK_TITLE"), tr("WR_KICK_BODY") % player_name, tr("WR_KICK"), NetworkManager.kick_player.bind(peer_id))

## A status chip. The caller picks WHICH one by role; the theme decides what it
## looks like, so an artist can retune every chip from the theme editor.
func _create_badge(text: String, panel_role: StringName, text_role: StringName) -> PanelContainer:
	var badge_panel: PanelContainer = PanelContainer.new()
	badge_panel.theme_type_variation = panel_role

	var label: Label = Label.new()
	label.text = text
	label.theme_type_variation = text_role
	badge_panel.add_child(label)

	return badge_panel

func _on_roster_updated(id: int, _info: Dictionary) -> void:
	_refresh_roster()
	_update_host_controls()
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and id != 1:
		rpc_id(id, "_sync_custom_rules", GameRules.get_active_mode_dict(), GameRules.get_active_mode_type())

func _on_rules_pressed() -> void:
	SoundManager.play_chip_clack()
	var rules_modal_scene: PackedScene = preload("res://scenes/overlays/GameRulesModal.tscn")
	var modal: GameRulesModal = rules_modal_scene.instantiate() as GameRulesModal
	var is_host: bool = multiplayer.has_multiplayer_peer() and multiplayer.is_server()
	modal.setup(GameRules.get_active_mode_dict(), not is_host)
	if is_host:
		modal.rules_confirmed.connect(func(new_rules: Dictionary):
			GameRules.apply_custom_rules(new_rules)
			rpc("_sync_custom_rules", new_rules, GameRules.get_active_mode_type())
		)
	OverlayManager.push_modal(modal)

@rpc("authority", "call_local")
func _sync_custom_rules(rules: Dictionary, mode_type: int = GameRules.GameModeType.CLASSIC) -> void:
	GameRules.set_mode(mode_type)
	# The items are in registration order, not key order: select by the mode's id.
	game_mode_option.select(game_mode_option.get_item_index(mode_type))
	GameRules.apply_custom_rules(rules)
	Tutorials.show_intro(GameRules.active_mode.tutorial_id())

## `player_joined` only ever fires for the local peer, and `player_left` not for a removed bot or
## a kick: the roster itself says who arrived and who went. A roster without the local peer is the
## room being torn down, and stays silent.
func _play_roster_change_sounds(players: Dictionary) -> void:
	var peers: Array = players.keys()
	if players.has(multiplayer.get_unique_id()):
		if peers.any(func(peer: Variant) -> bool: return not _known_peers.has(peer)):
			SoundManager.play("player_join")
		if _known_peers.any(func(peer: Variant) -> bool: return not peers.has(peer)):
			SoundManager.play("player_leave")
	_known_peers = peers

func _on_player_left(_id: int) -> void:
	_refresh_roster()
	_update_host_controls()

func _on_ready_pressed() -> void:
	is_local_ready = not is_local_ready
	ready_btn.text = tr("WR_CANCEL_READY") if is_local_ready else tr("WAITING_READY")
	SoundManager.play("ready_on" if is_local_ready else "ready_off")
	var my_id: int = multiplayer.get_unique_id()
	rpc_id(1, "_submit_ready", my_id, is_local_ready)

@rpc("any_peer")
func _submit_ready(peer_id: int, ready_state: bool) -> void:
	if not multiplayer.is_server():
		return
	if NetworkManager.players.has(peer_id):
		NetworkManager.players[peer_id]["ready"] = ready_state
		NetworkManager.rpc("_sync_roster", NetworkManager.players)

func _on_start_pressed() -> void:
	if not multiplayer.is_server():
		return
	var roster_error: String = GameRules.active_mode.roster_error(NetworkManager.players.size())
	if not roster_error.is_empty():
		MessageModal.show_message(tr("SP_NEED_OPPONENTS_TITLE"), roster_error, MessageModal.Kind.WARNING)
		return
	var deck_error: String = DecksManager.get_match_error(GameSession.selected_deck_path, NetworkManager.players.size())
	if not deck_error.is_empty():
		MessageModal.show_message(tr("SP_DECK_TOO_SMALL"), deck_error, MessageModal.Kind.WARNING)
		return
	rpc("_start_match", GameRules.get_active_mode_type(), GameRules.get_active_mode_dict())

@rpc("authority", "call_local")
func _start_match(mode_type: int = GameRules.GameModeType.CLASSIC, rules: Dictionary = {}) -> void:
	GameRules.set_mode(mode_type)
	GameRules.apply_custom_rules(rules)
	GameSession.bots_roster.clear()
	for pid in NetworkManager.players.keys():
		var pinfo: Dictionary = NetworkManager.players[pid]
		if pinfo.get("is_bot", false):
			GameSession.bots_roster.append({
				"peer_id": pid,
				"name": pinfo.get("name", "Bot"),
				"difficulty": pinfo.get("difficulty", BotDifficultyProfile.DifficultyLevel.MEDIO)
			})
	# Nobody joins a match in progress (a no-op for a guest: only the host publishes).
	_publish_room_info(false)
	SoundManager.play("match_start")
	SceneRouter.change_scene(SceneRouter.AppScene.GAME)

func _on_leave_pressed() -> void:
	GameSession.bots_roster.clear()
	NetworkManager.disconnect_session()
	SceneRouter.change_scene(SceneRouter.AppScene.LOBBY)

func _on_server_disconnected() -> void:
	_back_to_lobby_with(tr("HOST_DISCONNECTED_TITLE"), tr("HOST_DISCONNECTED_BODY"))

## Guest: the host removed this player (a kick), and said so before hanging up.
func _on_removed_from_room(reason: NetworkManager.Refusal) -> void:
	_back_to_lobby_with(tr("WR_REMOVED_TITLE"), tr(NetworkManager.REFUSAL_KEYS.get(reason, "PM_CONNECT_FAILED")))

## Same order as `MatchLifecycle`: the message first, then the lobby under it.
func _back_to_lobby_with(title: String, body: String) -> void:
	GameSession.bots_roster.clear()
	NetworkManager.disconnect_session()
	MessageModal.show_message(title, body, MessageModal.Kind.ERROR)
	SceneRouter.change_scene(SceneRouter.AppScene.LOBBY)
