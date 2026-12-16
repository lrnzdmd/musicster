class_name EnetTransport
extends NetTransport

## The ENet transport: a listen server on UDP `DEFAULT_PORT`, rooms announced on the LAN by
## `LanDiscovery`, and the router asked to forward the port with UPnP. It is the transport of LAN
## play, of direct-IP joins and of the whole test suite.

const DEFAULT_PORT: int = 7777
## UPnP discovery budget in milliseconds; the router answer is usually instant.
const UPNP_DISCOVER_TIMEOUT_MS: int = 2000

## Ask the router to forward the port when hosting. Off, the room is local-only unless the host
## forwards the port by hand (the test suite turns it off so it never touches a real router).
var use_upnp: bool = true

## The port of the open room, for the UPnP release.
var _port: int = DEFAULT_PORT
var _is_port_mapped: bool = false
## Bumped by every open and close, so a UPnP answer that arrives after its room closed is ignored.
var _session: int = 0


func open_host(max_players: int, host_name: String, room_code: String, port: int = DEFAULT_PORT) -> Error:
	var enet := ENetMultiplayerPeer.new()
	var err: Error = enet.create_server(port, max_players)
	if err != OK:
		return err
	peer = enet
	_port = port
	_session += 1
	if LanDiscovery:
		LanDiscovery.start_broadcasting(host_name, port, max_players, room_code)
	if use_upnp:
		_request_port_mapping(port)
	else:
		_set_reach(Reach.LOCAL_ONLY, "")
	return OK


## Connects to a host by address. The peer is in `peer` on OK.
func open_client(address: String, port: int = DEFAULT_PORT) -> Error:
	var enet := ENetMultiplayerPeer.new()
	var err: Error = enet.create_client(address, port)
	if err != OK:
		return err
	peer = enet
	_session += 1
	return OK


func close() -> void:
	_session += 1
	if LanDiscovery:
		LanDiscovery.stop_broadcasting()
	_release_port_mapping()
	super.close()


func round_trip_seconds(active_peer: MultiplayerPeer, peer_id: int) -> float:
	var enet: ENetMultiplayerPeer = active_peer as ENetMultiplayerPeer
	if enet == null:
		return 0.0
	var packet_peer: ENetPacketPeer = enet.get_peer(peer_id)
	if packet_peer == null:
		return 0.0
	return packet_peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) / 1000.0


# ---------------------------------------------------------
# UPnP: asking the router to forward the game port
# ---------------------------------------------------------
# Godot 4.7 ships the UPNP class, so no external dependency is needed. Discovery
# talks to the gateway over multicast and can block for the whole timeout, so it
# runs on a thread: a stalled router must never freeze the game.
# Everything is best effort — the host can always forward the port by hand, and
# guests on the local network never need the mapping at all.

var _upnp_workers: Array[Thread] = []

func _request_port_mapping(port: int) -> void:
	_is_port_mapped = false
	_set_reach(Reach.UNKNOWN, "")
	var worker := Thread.new()
	_upnp_workers.append(worker)
	worker.start(_port_mapping_worker.bind(port, _session))
	# Do NOT wait_to_finish() — that blocks the main thread.
	# The worker will call_deferred _finish_port_mapping when done.

func _port_mapping_worker(port: int, session: int) -> void:
	var upnp := UPNP.new()
	var success: bool = false
	var address: String = ""

	var found: int = upnp.discover(UPNP_DISCOVER_TIMEOUT_MS, 2, "InternetGatewayDevice")
	if found > 0:
		var device: UPNPDevice = upnp.get_device(0)
		if device != null and device.is_valid_gateway():
			# duration 0 keeps the mapping until we delete it ourselves.
			if upnp.add_port_mapping(port, port, "Musicster", "UDP", 0) == OK:
				success = true
				address = upnp.query_external_address()

	call_deferred("_finish_port_mapping", success, address, session)

func _finish_port_mapping(success: bool, address: String, session: int) -> void:
	if session != _session:
		# The room closed while the router answered: undo a mapping nobody will release.
		if success:
			_start_port_release(_port)
		return
	_is_port_mapped = success
	if not success:
		push_warning("EnetTransport: UPnP port mapping unavailable, the host must forward UDP %d manually" % _port)
	_set_reach(Reach.PUBLIC if success else Reach.LOCAL_ONLY, address)

func _release_port_mapping() -> void:
	if not _is_port_mapped:
		return
	_is_port_mapped = false
	_start_port_release(_port)

func _start_port_release(port: int) -> void:
	var worker := Thread.new()
	_upnp_workers.append(worker)
	worker.start(_port_release_worker.bind(port))
	# Fire and forget; no wait_to_free() on main thread.

func _port_release_worker(port: int) -> void:
	var upnp := UPNP.new()
	if upnp.discover(UPNP_DISCOVER_TIMEOUT_MS, 2, "InternetGatewayDevice") > 0:
		upnp.delete_port_mapping(port, "UDP")
