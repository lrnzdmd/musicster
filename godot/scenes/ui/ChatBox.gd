class_name ChatBox
extends Control

## Multiplayer Chat Drawer / Window with retro CRT styling.
## Supports minimizable toggle, message history, auto-scroll, unread notification counter,
## and synchronized RPC delivery.

@onready var panel_container: PanelContainer = %PanelContainer if has_node("%PanelContainer") else null
@onready var header_btn: Button = %HeaderButton if has_node("%HeaderButton") else null
@onready var title_lbl: Label = %TitleLabel if has_node("%TitleLabel") else null
@onready var unread_badge: Label = %UnreadBadge if has_node("%UnreadBadge") else null
@onready var body_container: VBoxContainer = %BodyContainer if has_node("%BodyContainer") else null
@onready var messages_scroll: ScrollContainer = %MessagesScroll if has_node("%MessagesScroll") else null
@onready var messages_list: VBoxContainer = %MessagesList if has_node("%MessagesList") else null
@onready var input_line: LineEdit = %LineEdit if has_node("%LineEdit") else null
@onready var send_btn: Button = %SendButton if has_node("%SendButton") else null

var is_expanded: bool = false
var unread_count: int = 0
## A team match keeps the chat inside each team: given a peer id it returns their team, -1 for
## none. Empty (the default) = everybody reads everything.
var team_of: Callable = Callable()

var is_dragging: bool = false
var drag_offset: Vector2 = Vector2.ZERO
var _has_custom_drag_pos: bool = false
var _expand_tween: Tween = null

const SIZE_COLLAPSED: Vector2 = Vector2(280.0, 48.0)
const SIZE_EXPANDED: Vector2 = Vector2(320.0, 240.0)

func _ready() -> void:
	if header_btn:
		header_btn.gui_input.connect(_on_header_gui_input)
		header_btn.pressed.connect(_toggle_expanded)
	if send_btn:
		send_btn.pressed.connect(_on_send_pressed)
	if input_line:
		input_line.text_submitted.connect(func(_t): _on_send_pressed())

	_update_expanded_state(false)
	# Nobody to talk to in a solo match or against bots only: the chat stays off the table.
	if not NetworkManager.roster_updated.is_connected(_refresh_availability):
		NetworkManager.roster_updated.connect(_refresh_availability)
	_refresh_availability()

## True when at least one other human sits at the table, the only case where a chat is read.
func has_human_peers() -> bool:
	var my_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	for pid: Variant in NetworkManager.players:
		if int(pid) != my_id and not bool(NetworkManager.players[pid].get("is_bot", false)):
			return true
	return false

func _refresh_availability(_players: Dictionary = {}) -> void:
	visible = has_human_peers()

func _on_header_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.is_pressed():
				is_dragging = true
				drag_offset = get_global_mouse_position() - global_position
			else:
				is_dragging = false
	elif event is InputEventMouseMotion and is_dragging:
		var new_pos: Vector2 = get_global_mouse_position() - drag_offset
		if new_pos.distance_to(global_position) > 4.0:
			_has_custom_drag_pos = true
			var vp_size: Vector2 = get_viewport_rect().size
			var my_size: Vector2 = SIZE_EXPANDED if is_expanded else SIZE_COLLAPSED
			new_pos.x = clampf(new_pos.x, 10.0, maxf(10.0, vp_size.x - my_size.x - 10.0))
			new_pos.y = clampf(new_pos.y, 10.0, maxf(10.0, vp_size.y - my_size.y - 10.0))
			global_position = new_pos

func _toggle_expanded() -> void:
	is_expanded = not is_expanded
	if is_expanded:
		unread_count = 0
	_update_expanded_state(true)

func _update_expanded_state(animated: bool = false) -> void:
	var target_size: Vector2 = SIZE_EXPANDED if is_expanded else SIZE_COLLAPSED
	if _expand_tween and _expand_tween.is_valid():
		_expand_tween.kill()

	if is_expanded:
		if unread_badge:
			unread_badge.visible = false
	else:
		if body_container:
			body_container.visible = false
		if unread_badge:
			if unread_count > 0:
				unread_badge.text = " (" + str(unread_count) + ") "
				unread_badge.visible = true
			else:
				unread_badge.visible = false

	custom_minimum_size = target_size
	if panel_container:
		panel_container.custom_minimum_size = target_size

	if not _has_custom_drag_pos and anchor_right == 1.0 and anchor_bottom == 1.0:
		if animated and is_inside_tree():
			_expand_tween = create_tween().set_parallel(true)
			var expand: TweenSpec = JuiceProfile.get_default().screens.chat_expand
			var offsets: Dictionary = {^"offset_left": -target_size.x, ^"offset_top": -target_size.y, ^"offset_right": 0.0, ^"offset_bottom": 0.0}
			for property: NodePath in offsets:
				expand.tween_property(_expand_tween, self, property, offsets[property])
			if is_expanded:
				_expand_tween.chain().tween_callback(func() -> void:
					if body_container:
						body_container.visible = true
					if input_line:
						input_line.grab_focus()
				)
			return
		else:
			offset_left = -target_size.x
			offset_top = -target_size.y
			offset_right = 0.0
			offset_bottom = 0.0

	if body_container:
		body_container.visible = is_expanded
	if is_expanded and input_line and is_inside_tree():
		input_line.grab_focus()

func _on_send_pressed() -> void:
	if not input_line:
		return
	var msg: String = input_line.text.strip_edges()
	if msg.is_empty():
		return
	input_line.clear()

	var my_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var sender_name: String = "Giocatore " + str(my_id)
	if NetworkManager.players.has(my_id):
		sender_name = NetworkManager.players[my_id].get("name", sender_name)

	if not multiplayer.has_multiplayer_peer():
		_broadcast_message(sender_name, msg)
	elif team_of.is_valid() and int(team_of.call(my_id)) >= 0:
		# Team chat: the message goes to the sender's teammates only.
		for peer: int in NetworkManager.players:
			if peer == my_id:
				_broadcast_message(sender_name, msg)
			elif int(team_of.call(peer)) == int(team_of.call(my_id)) and not NetworkManager.players[peer].get("is_bot", false):
				rpc_id(peer, "_broadcast_message", sender_name, msg)
	else:
		rpc("_broadcast_message", sender_name, msg)

@rpc("any_peer", "call_local")
func _broadcast_message(sender: String, message: String) -> void:
	if not messages_list:
		return

	var my_id: int = multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var my_name: String = "Giocatore " + str(my_id)
	if NetworkManager.players.has(my_id):
		my_name = NetworkManager.players[my_id].get("name", my_name)

	# The line wears the sender's face: the peer that sent the rpc, or this player for its own.
	var sender_id: int = multiplayer.get_remote_sender_id() if multiplayer.has_multiplayer_peer() else 0
	if sender_id == 0:
		sender_id = my_id
	var line: ChatLine = ChatLine.create()
	messages_list.add_child(line)
	if sender == my_name:
		line.setup(sender, tr("CHAT_YOU") + message, &"ChatMessageSelf", Avatars.def_for_peer(my_id), NetworkManager.player_color(my_id))
	else:
		line.setup(sender, sender + ": " + message, &"ChatMessagePeer", Avatars.def_for_peer(sender_id), NetworkManager.player_color(sender_id))
		SoundManager.play("chat_message")

	if not is_expanded:
		unread_count += 1
		_update_expanded_state()

	if messages_scroll:
		await get_tree().process_frame
		messages_scroll.scroll_vertical = int(messages_scroll.get_v_scroll_bar().max_value)
