extends Node

## Test suite for Step 8: Chat drawer, and ExitConfirm, RemotePause, GameOverPodium modals.
## Run with: godot --headless --path godot res://tests/test_chat_and_modals.tscn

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
	# 1. Check theme roles in both themes
	var dark_theme: Theme = load("res://themes/neo-dark.tres")
	var light_theme: Theme = load("res://themes/neo-light.tres")
	check(dark_theme != null and light_theme != null, "Both themes loaded successfully")

	var surface_roles: Array[String] = ["ChassisTerminal", "ChassisHeader", "ModalShell"]
	for role in surface_roles:
		var has_dark: bool = dark_theme.has_stylebox("panel", role)
		var has_light: bool = light_theme.has_stylebox("panel", role)
		check(has_dark, "Theme neo-dark has surface role " + role)
		check(has_light, "Theme neo-light has surface role " + role)

	var label_roles: Array[String] = ["ChatMessageSelf", "ChatMessagePeer"]
	for role in label_roles:
		var has_dark: bool = dark_theme.has_color("font_color", role) and dark_theme.has_font_size("font_size", role)
		var has_light: bool = light_theme.has_color("font_color", role) and light_theme.has_font_size("font_size", role)
		check(has_dark, "Theme neo-dark has label role " + role)
		check(has_light, "Theme neo-light has label role " + role)

	# 2. Test ChatBox
	var chat_scene: PackedScene = load("res://scenes/ui/ChatBox.tscn")
	check(chat_scene != null, "ChatBox.tscn loads successfully")

	var chat: ChatBox = chat_scene.instantiate() as ChatBox
	add_child(chat)
	await get_tree().process_frame

	check(chat.panel_container != null, "chat.panel_container bound via %PanelContainer")
	check(chat.header_btn != null, "chat.header_btn bound via %HeaderButton")
	check(chat.title_lbl != null, "chat.title_lbl bound via %TitleLabel")
	check(chat.messages_list != null, "chat.messages_list bound via %MessagesList")
	check(chat.input_line != null, "chat.input_line bound via %LineEdit")
	check(chat.send_btn != null, "chat.send_btn bound via %SendButton")

	# Test message broadcast styling
	chat._broadcast_message("Alice", "Ciao a tutti!")
	var peer_msg: Label = (chat.messages_list.get_child(0) as ChatLine).text_label()
	check(peer_msg != null and peer_msg.theme_type_variation == &"ChatMessagePeer", "peer message uses ChatMessagePeer variation")

	var my_name: String = "Giocatore 1"
	chat._broadcast_message(my_name, "Risposta mia")
	var self_msg: Label = (chat.messages_list.get_child(1) as ChatLine).text_label()
	check(self_msg != null and self_msg.theme_type_variation == &"ChatMessageSelf", "self message uses ChatMessageSelf variation")

	# Test expand toggle
	check(not chat.is_expanded, "Chat initially collapsed")
	chat._toggle_expanded()
	check(chat.is_expanded, "Chat expands on header toggle")
	chat._toggle_expanded()
	check(not chat.is_expanded, "Chat collapses on header toggle")

	# 3. Test ExitConfirmModal
	var exit_scene: PackedScene = load("res://scenes/overlays/ExitConfirmModal.tscn")
	check(exit_scene != null, "ExitConfirmModal.tscn loads successfully")

	var exit_modal: ExitConfirmModal = exit_scene.instantiate() as ExitConfirmModal
	add_child(exit_modal)
	await get_tree().process_frame

	check(exit_modal.title_lbl != null, "exit_modal.title_lbl bound via %TitleLabel")
	check(exit_modal.subtitle_lbl != null, "exit_modal.subtitle_lbl bound via %SubtitleLabel")
	check(exit_modal.confirm_btn != null, "exit_modal.confirm_btn bound via %ConfirmButton")
	check(exit_modal.cancel_btn != null, "exit_modal.cancel_btn bound via %CancelButton")

	exit_modal.set_context(ExitConfirmModal.ExitContext.ABORT_MATCH)
	check(exit_modal.title_lbl.text == tr("EXIT_ABORT_TITLE"), "ExitContext.ABORT_MATCH sets match title")

	var exit_resumed: Array = [false]
	exit_modal.resumed.connect(func(): exit_resumed[0] = true)
	exit_modal.on_esc()
	check(exit_resumed[0], "ExitConfirmModal on_esc emits resumed")

	# 4. Test RemotePauseOverlay
	var pause_scene: PackedScene = load("res://scenes/overlays/RemotePauseOverlay.tscn")
	check(pause_scene != null, "RemotePauseOverlay.tscn loads successfully")

	var pause_overlay: RemotePauseOverlay = pause_scene.instantiate() as RemotePauseOverlay
	add_child(pause_overlay)
	await get_tree().process_frame

	check(pause_overlay.title_lbl != null, "pause_overlay.title_lbl bound via %TitleLabel")
	check(pause_overlay.subtitle_lbl != null, "pause_overlay.subtitle_lbl bound via %SubtitleLabel")
	check(pause_overlay.resume_btn != null, "pause_overlay.resume_btn bound via %ResumeButton")
	check(pause_overlay.abort_btn != null, "pause_overlay.abort_btn bound via %AbortButton")

	pause_overlay.set_paused_by("Bob")
	check(pause_overlay.subtitle_lbl.text.contains("Bob"), "RemotePauseOverlay displays pauser name")

	# The others' view: nobody but the pauser can resume, so ESC does nothing and RIPRENDI is hidden.
	var pause_resumed: Array = [false]
	pause_overlay.resumed.connect(func(): pause_resumed[0] = true)
	pause_overlay.on_esc()
	check(not pause_resumed[0], "RemotePauseOverlay on_esc does nothing for a player who did not pause")
	check(not pause_overlay.resume_btn.visible, "RemotePauseOverlay hides RIPRENDI for the others")
	check(pause_overlay.wait_pips.visible, "RemotePauseOverlay shows the waiting pips for the others")
	# The pauser's view: handed a resume callback, ESC resumes.
	var resume_called: Array = [false]
	pause_overlay.set_resume_callback(func(): resume_called[0] = true)
	check(pause_overlay.resume_btn.visible, "RemotePauseOverlay shows RIPRENDI for the pauser")
	check(not pause_overlay.wait_pips.visible, "RemotePauseOverlay hides the waiting pips for the pauser")
	pause_overlay.on_esc()
	check(pause_resumed[0] and resume_called[0], "RemotePauseOverlay on_esc resumes for the pauser")

	# 4.5. Test PauseMenuModal
	var pause_menu_scene: PackedScene = load("res://scenes/overlays/PauseMenuModal.tscn")
	check(pause_menu_scene != null, "PauseMenuModal.tscn loads successfully")

	var pause_menu: PauseMenuModal = pause_menu_scene.instantiate() as PauseMenuModal
	check(pause_menu is BaseModal, "PauseMenuModal extends BaseModal")
	add_child(pause_menu)
	await get_tree().process_frame

	check(pause_menu.header != null, "pause_menu.header bound via %Header")
	check(pause_menu.resume_btn != null, "pause_menu.resume_btn bound via %ResumeButton")
	check(pause_menu.settings_btn != null, "pause_menu.settings_btn bound via %SettingsButton")
	check(pause_menu.pause_btn != null, "pause_menu.pause_btn bound via %PauseButton")
	check(pause_menu.exit_btn != null, "pause_menu.exit_btn bound via %ExitButton")

	check(pause_menu.header.title == tr("PAUSE_MENU_TITLE"), "PauseMenuModal header title matches tr")
	check(pause_menu.resume_btn.text == tr("PAUSE_MENU_RESUME"), "PauseMenuModal resume_btn matches tr")
	check(pause_menu.settings_btn.text == tr("PAUSE_MENU_SETTINGS"), "PauseMenuModal settings_btn matches tr")
	check(pause_menu.pause_btn.text == tr("PAUSE_MENU_PAUSE"), "PauseMenuModal pause_btn matches tr")
	check(pause_menu.exit_btn.text == tr("PAUSE_MENU_EXIT"), "PauseMenuModal exit_btn matches tr")

	var menu_resumed: Array = [false]
	pause_menu.resumed.connect(func(): menu_resumed[0] = true)
	pause_menu.on_esc()
	check(menu_resumed[0], "PauseMenuModal on_esc emits resumed")

	# 4.6. The waiting room's menu: same modal, no PAUSA, leaving asks about the room
	var room_menu: PauseMenuModal = pause_menu_scene.instantiate() as PauseMenuModal
	room_menu.context = PauseMenuModal.Context.WAITING_ROOM
	add_child(room_menu)
	await get_tree().process_frame
	check(not room_menu.pause_btn.visible, "waiting room menu has no PAUSA")
	check(room_menu.resume_btn.text == tr("WR_MENU_RESUME") and room_menu.header.kicker == tr("PODIUM_WAITING_ROOM"), "waiting room menu is worded for the room")
	var stack_before: int = OverlayManager.modal_stack.size()
	room_menu.exit_btn.pressed.emit()
	check(OverlayManager.modal_stack.size() == stack_before + 1 and OverlayManager.modal_stack.back() is ExitConfirmModal, "waiting room menu EXIT asks to leave the room")
	OverlayManager.clear_all_modals()

	# 5. Test GameOverPodium
	var podium_scene: PackedScene = load("res://scenes/overlays/GameOverPodium.tscn")
	check(podium_scene != null, "GameOverPodium.tscn loads successfully")

	var podium: GameOverPodium = podium_scene.instantiate() as GameOverPodium
	check(podium is BaseModal, "GameOverPodium extends BaseModal")
	add_child(podium)
	await get_tree().process_frame

	check(podium.title_lbl != null, "podium.title_lbl bound via %TitleLabel")
	check(podium.winner_lbl != null, "podium.winner_lbl bound via %WinnerLabel")
	check(podium.rankings_list != null, "podium.rankings_list bound via %RankingsList")
	check(podium.rematch_btn != null, "podium.rematch_btn bound via %RematchButton")
	check(podium.waiting_room_btn != null, "podium.waiting_room_btn bound via %WaitingRoomButton")
	check(podium.menu_btn != null, "podium.menu_btn bound via %MenuButton")

	podium.setup([
		{"name": "Alice", "score": 10, "tokens": 3},
		{"name": "Bob", "score": 7, "tokens": 1}
	], "Alice")
	check(podium.winner_lbl.text.contains("Alice"), "Podium displays winner Alice")
	# Places 1-3 stand on podium steps (2-1-3), places 4+ are rows.
	check(podium.podium_steps.get_child_count() == 2, "Podium puts 2 players on 2 steps")
	check(podium.rankings_list.get_child_count() == 0, "Podium has no extra rows for 2 players")
	check(podium.winner_score_lbl.text.begins_with("10/"), "Winner block shows the winner's score")
	check(podium.winner_caption.text == tr("GOP_CAPTION_WON"), "Winner block caption is the single-winner one")
	var first_step: Control = podium.podium_steps.get_child(0) as Control
	var plinth: PanelContainer = first_step.get_child(first_step.get_child_count() - 1) as PanelContainer
	check(plinth.theme_type_variation == &"PodiumStepFirst", "The winner stands on the PodiumStepFirst plinth")

	podium.setup([
		{"name": "Alice", "score": 10, "tokens": 3}, {"name": "Bob", "score": 7, "tokens": 1},
		{"name": "Carol", "score": 5, "tokens": 0}, {"name": "Dan", "score": 4, "tokens": 2},
		{"name": "Eve", "score": 1, "tokens": 0}
	], "Alice")
	check(podium.podium_steps.get_child_count() == 3, "Podium puts 5 players on 3 steps")
	check(podium.rankings_list.get_child_count() == 2, "Podium lists places 4 and 5 as rows")
	var row0: Control = podium.rankings_list.get_child(0) as Control
	check(row0.theme_type_variation == &"RankRow", "A podium row uses the RankRow variation")
	check(podium.rematch_btn.theme_type_variation == &"ActionGo", "GIOCA ANCORA is ActionGo in every mode")
	check(podium.waiting_room_btn.theme_type_variation == &"ActionSecondary", "SALA D'ATTESA is ActionSecondary in every mode")
	check(podium.waiting_room_btn.text == "PODIUM_WAITING_ROOM" and tr(podium.waiting_room_btn.text) == "SALA D'ATTESA", "WaitingRoomButton text matches tr")
	check(podium.menu_btn.theme_type_variation == &"ActionSecondary", "ESCI AL MENU is ActionSecondary in every mode")
	check(not podium.waiting_room_btn.visible, "WaitingRoomButton is hidden in single player")

	var wr_requested: Array = [false]
	podium.waiting_room_requested.connect(func(): wr_requested[0] = true)
	podium.waiting_room_btn.pressed.emit()
	check(wr_requested[0], "GameOverPodium waiting_room_btn emits waiting_room_requested")

	var menu_requested: Array = [false]
	podium.menu_requested.connect(func(): menu_requested[0] = true)
	podium.on_esc()
	check(menu_requested[0], "GameOverPodium on_esc emits menu_requested")

	# Clean up test instances
	chat.queue_free()
	exit_modal.queue_free()
	pause_overlay.queue_free()
	podium.queue_free()

	print("\n--- Chat and Modals verification summary ---")
	if failures == 0:
		print("All Step 8 verification checks passed successfully!")
	else:
		print("FAILURES: %d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
