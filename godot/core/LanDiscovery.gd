extends Node

## LanDiscovery manages UDP LAN broadcast announcements and discovery for Musicster rooms.
## Uses PacketPeerUDP on BROADCAST_PORT to broadcast room metadata or listen for hosts.

const BROADCAST_PORT: int = 7778
const BROADCAST_INTERVAL: float = 1.0
const ROOM_TIMEOUT: float = 3.5
const PACKET_PREFIX: String = "MUSICSTER_ROOM"

signal room_found(room_info: Dictionary)
signal room_lost(ip: String)
signal rooms_updated(rooms: Array[Dictionary])

# Active discovered rooms: ip -> room_info dictionary
var discovered_rooms: Dictionary = {}

# Broadcasting state (when acting as server/host)
var is_broadcasting: bool = false
var broadcast_peer: PacketPeerUDP = null
var broadcast_timer: float = 0.0

var host_name: String = "MusicsterHost"
var game_port: int = 7777
var max_players: int = 8
var room_code: String = ""

# Listening state (when searching for rooms)
var is_listening: bool = false
var listener_peer: PacketPeerUDP = null

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS

func _process(delta: float) -> void:
    if is_broadcasting:
        _process_broadcasting(delta)
    if is_listening:
        _process_listening(delta)

# ---------------------------------------------------------
# Broadcaster API (Server / Host)
# ---------------------------------------------------------

func start_broadcasting(p_host_name: String, p_game_port: int = 7777, p_max_players: int = 8, p_room_code: String = "") -> Error:
    stop_broadcasting()

    host_name = p_host_name
    game_port = p_game_port
    max_players = p_max_players
    room_code = p_room_code

    broadcast_peer = PacketPeerUDP.new()
    broadcast_peer.set_broadcast_enabled(true)
    var err: Error = broadcast_peer.set_dest_address("255.255.255.255", BROADCAST_PORT)
    if err != OK:
        push_warning("LanDiscovery: Failed to set broadcast address: %d" % err)
        broadcast_peer.close()
        broadcast_peer = null
        return err

    is_broadcasting = true
    broadcast_timer = BROADCAST_INTERVAL # Trigger immediately
    return OK

func stop_broadcasting() -> void:
    is_broadcasting = false
    if broadcast_peer:
        broadcast_peer.close()
        broadcast_peer = null

func _process_broadcasting(delta: float) -> void:
    broadcast_timer += delta
    if broadcast_timer >= BROADCAST_INTERVAL:
        broadcast_timer = 0.0
        _send_broadcast_packet()

func _send_broadcast_packet() -> void:
    if not broadcast_peer:
        return

    var current_player_count: int = NetworkManager.players.size() if NetworkManager else 1
    if current_player_count < 1:
        current_player_count = 1

    # Format: MUSICSTER_ROOM|HostName|PlayersCount|MaxPlayers|Port|RoomCode
    # The code travels on the LAN so guests there join with one click; it is
    # never sent outside the local network.
    var message: String = "%s|%s|%d|%d|%d|%s" % [
        PACKET_PREFIX,
        host_name,
        current_player_count,
        max_players,
        game_port,
        room_code
    ]

    var packet: PackedByteArray = message.to_utf8_buffer()
    var err: Error = broadcast_peer.put_packet(packet)
    if err != OK:
        push_warning("LanDiscovery: Error sending broadcast packet: %d" % err)

# ---------------------------------------------------------
# Listener API (Client / Browser)
# ---------------------------------------------------------

func start_listening() -> Error:
    if is_listening and listener_peer and listener_peer.is_bound():
        return OK

    stop_listening()
    discovered_rooms.clear()

    listener_peer = PacketPeerUDP.new()
    var err: Error = listener_peer.bind(BROADCAST_PORT, "*")
    if err != OK:
        push_warning("LanDiscovery: Failed to bind listener on port %d: %d" % [BROADCAST_PORT, err])
        listener_peer.close()
        listener_peer = null
        return err

    is_listening = true
    return OK

func stop_listening() -> void:
    is_listening = false
    if listener_peer:
        listener_peer.close()
        listener_peer = null
    discovered_rooms.clear()
    rooms_updated.emit(get_discovered_rooms())

func get_discovered_rooms() -> Array[Dictionary]:
    var result: Array[Dictionary] = []
    for ip in discovered_rooms.keys():
        result.append(discovered_rooms[ip])
    return result

func _process_listening(delta: float) -> void:
    _check_incoming_packets()
    _cleanup_expired_rooms(delta)

func _check_incoming_packets() -> void:
    if not listener_peer or not listener_peer.is_bound():
        return

    var updated: bool = false
    while listener_peer.get_available_packet_count() > 0:
        var packet: PackedByteArray = listener_peer.get_packet()
        var sender_ip: String = listener_peer.get_packet_ip()
        var packet_str: String = packet.get_string_from_utf8()

        if packet_str.begins_with(PACKET_PREFIX):
            var parts: PackedStringArray = packet_str.split("|")
            if parts.size() >= 5:
                var r_host_name: String = parts[1]
                var r_player_count: int = parts[2].to_int()
                var r_max_players: int = parts[3].to_int()
                var r_port: int = parts[4].to_int()
                var r_room_code: String = parts[5] if parts.size() >= 6 else ""

                var is_new: bool = not discovered_rooms.has(sender_ip)
                var room_data: Dictionary = {
                    "ip": sender_ip,
                    "host_name": r_host_name,
                    "players_count": r_player_count,
                    "max_players": r_max_players,
                    "port": r_port,
                    "room_code": r_room_code,
                    "last_seen": 0.0
                }
                discovered_rooms[sender_ip] = room_data

                if is_new:
                    room_found.emit(room_data)
                updated = true

    if updated:
        rooms_updated.emit(get_discovered_rooms())

func _cleanup_expired_rooms(delta: float) -> void:
    var expired_ips: Array[String] = []
    for ip in discovered_rooms.keys():
        var room_data: Dictionary = discovered_rooms[ip]
        room_data["last_seen"] = room_data.get("last_seen", 0.0) + delta
        if room_data["last_seen"] > ROOM_TIMEOUT:
            expired_ips.append(ip)

    if expired_ips.size() > 0:
        for ip in expired_ips:
            discovered_rooms.erase(ip)
            room_lost.emit(ip)
        rooms_updated.emit(get_discovered_rooms())
