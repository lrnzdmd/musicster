extends BaseModal

## Modal dialog for hosting or joining a multiplayer match.
##
## Online (Steam, `NetworkManager.has_online_rooms()`): rooms are created public with an optional
## password, listed in a browser that can narrow to friends' rooms, and joined from the list or by
## their code; the local network stays below as "Rete locale". Offline: LAN UDP broadcast
## discovery and direct IP, as before, with a hint that Steam is not running.
## Nodes are looked up through scene unique names (%Name), so the layout can be
## rearranged in the editor without breaking the script.

const LIST_ROW_SCENE: PackedScene = preload("res://scenes/ui/components/ListRow.tscn")
## Seconds between two automatic refreshes of the online room list while the modal is open.
const ROOM_LIST_REFRESH_SEC: float = 10.0

@onready var header: ModalHeader = %Header
@onready var name_input: LineEdit = %NameLineEdit
@onready var ip_input: LineEdit = %IpLineEdit
@onready var code_input: LineEdit = %CodeLineEdit
@onready var host_btn: Button = %HostButton
@onready var lan_host_btn: Button = %LanHostButton
@onready var password_box: VBoxContainer = %PasswordBox
@onready var password_input: LineEdit = %PasswordLineEdit
@onready var join_btn: Button = %JoinButton
@onready var status_lbl: Label = %StatusLabel
@onready var lan_rooms_list: VBoxContainer = %LanRoomsList
@onready var no_rooms_box: VBoxContainer = %NoRoomsBox
@onready var no_rooms_lbl: Label = %NoRoomsLabel
@onready var manual_toggle: Button = %ManualToggle
@onready var manual_box: VBoxContainer = %ManualBox
@onready var join_title: Label = %JoinTitle
@onready var offline_hint: Label = %OfflineHint
@onready var online_box: VBoxContainer = %OnlineBox
@onready var friends_toggle: Button = %FriendsToggle
@onready var refresh_btn: Button = %RefreshButton
@onready var online_rooms_list: VBoxContainer = %OnlineRoomsList
@onready var online_empty_lbl: Label = %OnlineEmptyLabel
@onready var online_code_input: LineEdit = %OnlineCodeEdit
@onready var online_code_btn: Button = %OnlineCodeButton

## The ENTRA buttons of both room lists, disabled while a join is in flight.
var _connect_buttons: Array[Button] = []
## Set while a join is in flight, so a dropped connection is reported as a
## refused room code instead of leaving the modal spinning forever.
var _awaiting_join: bool = false
## Every online room of the last answer, before the friends and joinable filters.
var _online_rooms: Array[Dictionary] = []
## A code typed in the online section, looked up in the next room list.
var _pending_code: String = ""
var _refresh_timer: Timer = null

func _ready() -> void:
	super._ready()
	header.close_pressed.connect(close)
	host_btn.pressed.connect(_host.bind(false))
	lan_host_btn.pressed.connect(_host.bind(true))
	join_btn.pressed.connect(_on_join_pressed)
	# The manual connection stays folded away until it is needed: most guests join from the list.
	manual_toggle.toggled.connect(func(open: bool) -> void: manual_box.visible = open)

	if not NetworkManager.local_player_name.is_empty():
		name_input.text = NetworkManager.local_player_name

	NetworkManager.join_accepted.connect(_on_join_succeeded)
	NetworkManager.join_refused.connect(func(_reason: NetworkManager.Refusal) -> void: _on_join_problem())
	NetworkManager.connection_failed.connect(_on_join_problem)
	NetworkManager.server_disconnected.connect(_on_join_problem)

	_setup_online()

	# Start LAN discovery listener
	if LanDiscovery:
		LanDiscovery.rooms_updated.connect(_on_lan_rooms_updated)
		LanDiscovery.start_listening()
		_update_lan_room_list(LanDiscovery.get_discovered_rooms())

	Tutorials.show_intro(&"screen_play")

var _online_setup_done: bool = false

func _exit_tree() -> void:
	if EosService and EosService.login_succeeded.is_connected(_setup_online):
		EosService.login_succeeded.disconnect(_setup_online)
	if LanDiscovery:
		if LanDiscovery.rooms_updated.is_connected(_on_lan_rooms_updated):
			LanDiscovery.rooms_updated.disconnect(_on_lan_rooms_updated)
		LanDiscovery.stop_listening()

## Online rooms: the browser, the password field and the LAN host button exist only where rooms
## are online; elsewhere a hint says why only the local network is offered.
func _setup_online() -> void:
	var online: bool = NetworkManager.has_online_rooms()
	online_box.visible = online
	password_box.visible = online
	lan_host_btn.visible = online
	offline_hint.visible = not online
	join_title.text = tr("PLAY_LAN_TITLE") if online else tr("PLAY_JOIN_TITLE")
	header.kicker = tr("PLAY_SUBTITLE_ONLINE") if online else tr("PLAY_SUBTITLE")
	if not online:
		if EosService and not EosService.unavailable_reason.is_empty():
			offline_hint.text = tr("PLAY_STEAM_OFF") + " [%s]" % EosService.unavailable_reason
		else:
			offline_hint.text = tr("PLAY_STEAM_OFF")
		if EosService and not EosService.is_available:
			if not EosService.login_succeeded.is_connected(_setup_online):
				EosService.login_succeeded.connect(_setup_online)
		return
	if _online_setup_done:
		_request_rooms()
		return
	_online_setup_done = true
	friends_toggle.visible = false
	refresh_btn.pressed.connect(_request_rooms)
	online_code_btn.pressed.connect(_on_online_code_pressed)
	online_code_input.text_submitted.connect(func(_t: String) -> void: _on_online_code_pressed())
	NetworkManager.room_list_received.connect(_on_room_list_received)
	_refresh_timer = Timer.new()
	_refresh_timer.wait_time = ROOM_LIST_REFRESH_SEC
	_refresh_timer.timeout.connect(_request_rooms)
	add_child(_refresh_timer)
	_refresh_timer.start()
	_request_rooms()

## Errors sit next to the fields they concern, and the row only exists while it has something to say.
func _set_status(message: String) -> void:
	status_lbl.text = message
	status_lbl.visible = not message.is_empty()

## The typed name, stored for the room; "" (and the error shown) when it is missing.
func _take_player_name() -> String:
	var player_name: String = name_input.text.strip_edges()
	if player_name.is_empty():
		_set_status(tr("PM_NAME_INVALID"))
		return ""
	NetworkManager.local_player_name = player_name
	return player_name

## Creates a room: online (with the typed password) or, with `lan`, on the local network.
func _host(lan: bool) -> void:
	if _take_player_name().is_empty():
		return
	SoundManager.play_card_place()
	var err: Error
	if lan:
		NetworkManager.room_password = ""
		err = NetworkManager.host_lan_room()
	else:
		NetworkManager.room_password = password_input.text.strip_edges()
		err = NetworkManager.host_room()
	if err == OK:
		close()
		SceneRouter.change_scene(SceneRouter.AppScene.WAITING_ROOM)
	else:
		_set_status(tr("PM_HOST_FAILED"))

func _on_join_pressed() -> void:
	var ip: String = ip_input.text.strip_edges()
	var code: String = code_input.text.strip_edges().to_upper()

	if name_input.text.strip_edges().is_empty():
		_set_status(tr("PM_NAME_INVALID"))
		return
	if ip.is_empty():
		_set_status(tr("PM_IP_INVALID"))
		return
	if code.is_empty():
		_set_status(tr("PM_CODE_MISSING"))
		return

	SoundManager.play_chip_clack()
	_connect_to_target(ip, NetworkManager.DEFAULT_PORT, code)

func _connect_to_target(ip: String, port: int, code: String) -> void:
	if _take_player_name().is_empty():
		return
	_begin_join(tr("PM_CONNECTING") + ip + "...")
	if NetworkManager.join_room(ip, port, code) != OK:
		_end_join(tr("PM_CONNECT_ERROR"))

## Joins an online room from the list or found by its code; a locked room asks for its password.
func _join_online_room(room: Dictionary) -> void:
	if _take_player_name().is_empty():
		return
	var lobby_id: Variant = room.get("lobby_id", 0)
	var host_name: String = String(room.get("host_name", ""))
	if bool(room.get("locked", false)):
		PasswordPromptModal.ask(_start_lobby_join.bind(lobby_id, host_name))
	else:
		_start_lobby_join("", lobby_id, host_name)

func _start_lobby_join(password: String, lobby_id: Variant, host_name: String) -> void:
	_begin_join(tr("PM_JOINING") % host_name)
	if NetworkManager.join_lobby(lobby_id, password) != OK:
		_end_join(tr("PM_CONNECT_ERROR"))

func _begin_join(status: String) -> void:
	_awaiting_join = true
	_set_status(status)
	_set_interaction_disabled(true)

func _end_join(status: String) -> void:
	_awaiting_join = false
	_set_status(status)
	_set_interaction_disabled(false)

func _set_interaction_disabled(disabled: bool) -> void:
	for btn: Button in [host_btn, lan_host_btn, join_btn, online_code_btn]:
		btn.disabled = disabled
	for btn in _connect_buttons:
		if is_instance_valid(btn):
			btn.disabled = disabled

func _on_join_succeeded() -> void:
	close()
	# A join this modal did not start (a Steam invite) is routed to the room by `Main`.
	if _awaiting_join:
		_awaiting_join = false
		SceneRouter.change_scene(SceneRouter.AppScene.WAITING_ROOM)

## A join this modal started ended without a seat: the host refused it, it failed before the host
## answered, or the connection dropped. `NetworkManager` knows why.
func _on_join_problem() -> void:
	if not _awaiting_join:
		return
	var key: String = NetworkManager.last_join_problem_key()
	_end_join(tr(key if not key.is_empty() else "PM_CONNECT_FAILED"))

# ---------------------------------------------------------
# Online rooms
# ---------------------------------------------------------

func _request_rooms() -> void:
	NetworkManager.request_room_list()

func _on_room_list_received(rooms: Array[Dictionary]) -> void:
	_online_rooms = rooms
	_render_online_rooms()
	if not _pending_code.is_empty():
		var code: String = _pending_code
		_pending_code = ""
		var room: Dictionary = EosTransport.room_with_code(rooms, code)
		if room.is_empty():
			_set_status(tr("PM_CODE_NOT_FOUND"))
		elif not bool(room.get("joinable", true)):
			_set_status(tr("PM_MATCH_STARTED"))
		else:
			_join_online_room(room)

func _on_online_code_pressed() -> void:
	var code: String = online_code_input.text.strip_edges().to_upper()
	if code.is_empty():
		_set_status(tr("PM_CODE_MISSING"))
		return
	SoundManager.play_chip_clack()
	# The code is looked up in a fresh list: the room may have opened a moment ago.
	_pending_code = code
	_request_rooms()

func _render_online_rooms() -> void:
	var rooms: Array[Dictionary] = EosTransport.joinable_only(_online_rooms)
	_clear_rows(online_rooms_list, online_empty_lbl)
	online_empty_lbl.visible = rooms.is_empty()
	online_empty_lbl.text = tr("PLAY_ONLINE_EMPTY")
	for room: Dictionary in rooms:
		var parts: PackedStringArray = []
		for key: String in ["mode", "deck"]:
			if not String(room.get(key, "")).is_empty():
				parts.append(String(room[key]))
		var detail: String = " · ".join(parts)
		var row: ListRow = _make_room_row(String(room.get("host_name", "Host")), detail,
				int(room.get("players", 1)), int(room.get("max", NetworkManager.MAX_PLAYERS)),
				bool(room.get("locked", false)), _join_online_room.bind(room))
		online_rooms_list.add_child(row)

# ---------------------------------------------------------
# Local network rooms
# ---------------------------------------------------------

func _on_lan_rooms_updated(rooms: Array[Dictionary]) -> void:
	_update_lan_room_list(rooms)

func _update_lan_room_list(rooms: Array[Dictionary]) -> void:
	_clear_rows(lan_rooms_list, no_rooms_box)

	if rooms.is_empty():
		no_rooms_box.visible = true
		no_rooms_lbl.text = tr("PLAY_SEARCHING")
		return

	no_rooms_box.visible = false

	for room in rooms:
		var r_ip: String = room.get("ip", "")
		var r_port: int = room.get("port", 7777)
		# The code travels with the LAN broadcast, so a guest on the same network
		# joins with one click and never has to read it out.
		var r_code: String = room.get("room_code", "")
		var row: ListRow = _make_room_row(room.get("host_name", "Host"), "", room.get("players_count", 1),
				room.get("max_players", 8), false, _join_lan_room.bind(r_ip, r_port, r_code))
		row.tooltip_text = r_ip if ThemeManager.TOOLTIPS_ENABLED else ""
		lan_rooms_list.add_child(row)

func _join_lan_room(ip: String, port: int, code: String) -> void:
	ip_input.text = ip
	code_input.text = code
	_connect_to_target(ip, port, code)

# ---------------------------------------------------------
# Room rows (both lists)
# ---------------------------------------------------------

## Removes the room rows of `list`, keeping its empty-state node, and forgets their buttons.
func _clear_rows(list: VBoxContainer, keep: Control) -> void:
	for child in list.get_children():
		if child != keep:
			list.remove_child(child)
			child.queue_free()
	_connect_buttons.assign(_connect_buttons.filter(func(btn: Button) -> bool:
		return is_instance_valid(btn) and not btn.is_queued_for_deletion()))

## One room: host name, what is played (`detail`, may be empty), seats, a lock for a password, and
## an ENTRA button that runs `on_enter`.
func _make_room_row(host_name: String, detail: String, players: int, max_players: int, locked: bool, on_enter: Callable) -> ListRow:
	# Row styled through the project theme, same as the podium rows.
	var row: ListRow = LIST_ROW_SCENE.instantiate() as ListRow
	row.theme_type_variation = &"RankRow"
	row.set_title(host_name)
	row.get_title_label().size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var texts: PackedStringArray = []
	if not detail.is_empty():
		texts.append(detail)
	if locked:
		texts.append(tr("PLAY_ROOM_LOCKED"))
	texts.append("%d/%d" % [players, max_players])
	for text: String in texts:
		var lbl: Label = Label.new()
		lbl.text = text
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lbl.theme_type_variation = &"FieldHint"
		row.add_trailing(lbl)

	var connect_btn: Button = Button.new()
	connect_btn.text = tr("PLAY_ENTER")
	connect_btn.custom_minimum_size = Vector2(96, 40)
	connect_btn.theme_type_variation = &"ActionDenseSecondary"
	connect_btn.disabled = _awaiting_join
	connect_btn.pressed.connect(func() -> void:
		SoundManager.play_chip_clack()
		on_enter.call()
	)
	row.add_trailing(connect_btn)
	_connect_buttons.append(connect_btn)
	return row
