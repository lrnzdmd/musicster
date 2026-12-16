extends Node

## The windowed transfer of `TrackRelay` without a network (docs/LOCAL_MUSIC_PLAN.md, Phase 3): the
## host's bookkeeping through `chunk_sender`, the guest's chunks and stall timer called directly.
## The two-process, byte-exact run over real ENet is `test_track_relay`.

const PEER: int = 2
const OTHER_PEER: int = 3
const SIZE: int = TrackRelay.CHUNK_BYTES * 9 + 123

var failures: int = 0
var sent: Array[Dictionary] = []


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	await _run()
	TrackRelay.end_match()
	TrackRelay.chunk_sender = Callable()
	TrackRelay.stall_timeout_seconds = TrackRelay.FETCH_TIMEOUT_SECONDS
	print("TRACK RELAY WINDOW RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _run() -> void:
	NetworkManager.players = {1: {"name": "Host"}, PEER: {"name": "Guest"}, OTHER_PEER: {"name": "Other"}}
	TrackRelay.end_match()
	TrackRelay.chunk_sender = _record
	var clip: PackedByteArray = _bytes(SIZE, 7)
	var token: String = _item(clip)

	# Foreign and unknown requests are refused and send nothing.
	check(not TrackRelay.begin_transfer(99, token), "a peer outside the match is refused")
	check(not TrackRelay.begin_transfer(PEER, "00ff"), "a token that is not of the match is refused")
	check(sent.is_empty() and TrackRelay._outgoing.is_empty(), "a refusal sends nothing and keeps nothing")

	# A clip larger than the window completes byte-exact, never above the caps.
	check(TrackRelay.begin_transfer(PEER, token), "a peer of the match may fetch")
	check(sent.size() == TrackRelay.WINDOW_CHUNKS, "the host sends one window and waits (%d chunks)" % sent.size())
	# A guest asks again only after giving up: the transfer restarts and the old one stops counting.
	check(TrackRelay.begin_transfer(PEER, token) and sent.size() == TrackRelay.WINDOW_CHUNKS * 2 and int(sent[TrackRelay.WINDOW_CHUNKS].offset) == 0, "a repeated request restarts the transfer from the start")
	check(TrackRelay.bytes_in_flight(PEER) == TrackRelay.WINDOW_CHUNKS * TrackRelay.CHUNK_BYTES, "the abandoned window no longer counts in flight")
	sent = sent.slice(TrackRelay.WINDOW_CHUNKS)
	var guest: Dictionary = {}
	var delivered: int = 0
	while delivered < sent.size():
		var chunk: Dictionary = sent[delivered]
		delivered += 1
		_deliver(guest, chunk)
		TrackRelay.acknowledge(PEER, token, int(chunk.offset))
	check(guest.get("data", PackedByteArray()) == clip, "a clip of %d chunks arrives byte-exact" % sent.size())
	check(TrackRelay._outgoing.is_empty(), "a finished transfer leaves no host state")
	check(TrackRelay.peak_peer_bytes_in_flight <= TrackRelay.WINDOW_CHUNKS * TrackRelay.CHUNK_BYTES, "the window held (peak %d)" % TrackRelay.peak_peer_bytes_in_flight)

	# Several transfers to one peer share the per-peer cap.
	sent.clear()
	TrackRelay.peak_peer_bytes_in_flight = 0
	var tokens: Array[String] = [_item(_bytes(SIZE, 1)), _item(_bytes(SIZE, 2)), _item(_bytes(SIZE, 3))]
	for t: String in tokens:
		TrackRelay.begin_transfer(PEER, t)
	check(TrackRelay.bytes_in_flight(PEER) <= TrackRelay.MAX_PEER_BYTES_IN_FLIGHT, "three transfers to one peer stay under the cap (%d)" % TrackRelay.bytes_in_flight(PEER))
	var guard: int = 0
	var cursor: int = 0
	while cursor < sent.size() and guard < 1000:
		guard += 1
		var chunk: Dictionary = sent[cursor]
		cursor += 1
		TrackRelay.acknowledge(PEER, str(chunk.token), int(chunk.offset))
		if TrackRelay.bytes_in_flight(PEER) > TrackRelay.MAX_PEER_BYTES_IN_FLIGHT:
			check(false, "cap exceeded while draining")
			break
	check(TrackRelay._outgoing.is_empty() and sent.size() == 30, "all three transfers drained (%d chunks)" % sent.size())
	check(TrackRelay.peak_peer_bytes_in_flight <= TrackRelay.MAX_PEER_BYTES_IN_FLIGHT, "peak in flight never passed the cap (%d <= %d)" % [TrackRelay.peak_peer_bytes_in_flight, TrackRelay.MAX_PEER_BYTES_IN_FLIGHT])

	# Stale and foreign acks are ignored.
	sent.clear()
	TrackRelay.begin_transfer(PEER, token)
	var before: int = TrackRelay.bytes_in_flight(PEER)
	TrackRelay.acknowledge(OTHER_PEER, token, 0)
	TrackRelay.acknowledge(PEER, "00ff", 0)
	TrackRelay.acknowledge(PEER, token, TrackRelay.CHUNK_BYTES) # not the oldest unacknowledged chunk
	TrackRelay.acknowledge(PEER, token, 99 * TrackRelay.CHUNK_BYTES) # never sent
	check(TrackRelay.bytes_in_flight(PEER) == before and sent.size() == TrackRelay.WINDOW_CHUNKS, "foreign, unknown, out-of-order and unsent acks change nothing")
	TrackRelay.acknowledge(PEER, token, 0)
	TrackRelay.acknowledge(PEER, token, 0) # a repeat
	check(sent.size() == TrackRelay.WINDOW_CHUNKS + 1, "a real ack frees exactly one chunk, a repeat nothing")

	# A cancelled transfer frees the peer's budget for the others.
	var second: String = _item(_bytes(SIZE, 4))
	TrackRelay.begin_transfer(PEER, second)
	check(TrackRelay.bytes_in_flight(PEER) == TrackRelay.MAX_PEER_BYTES_IN_FLIGHT, "a second transfer only gets what the cap leaves")
	TrackRelay.cancel_transfer(PEER, token)
	TrackRelay._pump(PEER)
	check(not TrackRelay._outgoing.get(PEER, {}).has(token) and TrackRelay._outgoing[PEER].has(second), "a cancel drops only that transfer")
	check(TrackRelay.bytes_in_flight(PEER) == TrackRelay.WINDOW_CHUNKS * TrackRelay.CHUNK_BYTES, "the freed budget goes to the remaining transfer (%d)" % TrackRelay.bytes_in_flight(PEER))

	# A disconnect clears the peer's transfers, and only its own.
	TrackRelay.begin_transfer(OTHER_PEER, token)
	TrackRelay.forget_peer(PEER)
	check(not TrackRelay._outgoing.has(PEER) and TrackRelay._outgoing.has(OTHER_PEER), "a disconnect drops that peer's transfers only")
	TrackRelay.end_match()
	check(TrackRelay._outgoing.is_empty(), "end_match drops every transfer")

	await _test_stall()


## The guest gives up after `stall_timeout_seconds` without progress, not after that long in total.
func _test_stall() -> void:
	TrackRelay.stall_timeout_seconds = 0.4
	var url: String = TrackRelay.SCHEME + "aabb"
	var results: Array = []
	var on_fetched: Callable = func(got_url: String, bytes: PackedByteArray) -> void: results.append([got_url, bytes])
	TrackRelay.fetched.connect(on_fetched)
	TrackRelay._incoming[url] = {"progress_msec": Time.get_ticks_msec()}
	TrackRelay._watch_stall(url)
	var clip: PackedByteArray = _bytes(TrackRelay.CHUNK_BYTES * 4, 5)
	var checksum: String = TrackRelay.checksum_of(clip)
	for i in 4:
		await get_tree().create_timer(0.25).timeout # 1.0 s in all: longer than the timeout
		if i < 3:
			TrackRelay._chunk("aabb", clip.size(), checksum, i * TrackRelay.CHUNK_BYTES, clip.slice(i * TrackRelay.CHUNK_BYTES, (i + 1) * TrackRelay.CHUNK_BYTES))
	check(results.is_empty() and TrackRelay._incoming.has(url), "a transfer that keeps advancing outlives the timeout")
	await get_tree().create_timer(0.7).timeout
	check(results.size() == 1 and (results[0][1] as PackedByteArray).is_empty() and not TrackRelay._incoming.has(url), "a transfer with no progress fails after the timeout")
	TrackRelay.fetched.disconnect(on_fetched)


## Guest side: what `_chunk` does with one piece, without the ack RPC.
func _deliver(guest: Dictionary, chunk: Dictionary) -> void:
	var url: String = TrackRelay.SCHEME + str(chunk.token)
	if not guest.has("started"):
		guest.started = true
		guest.data = PackedByteArray()
		TrackRelay._incoming[url] = {"progress_msec": Time.get_ticks_msec()}
	var done: Array = []
	var on_fetched: Callable = func(_u: String, bytes: PackedByteArray) -> void: done.append(bytes)
	TrackRelay.fetched.connect(on_fetched)
	TrackRelay._chunk(str(chunk.token), int(chunk.size), str(chunk.checksum), int(chunk.offset), chunk.data)
	TrackRelay.fetched.disconnect(on_fetched)
	if not done.is_empty():
		guest.data = done[0]


func _record(peer: int, token: String, size: int, checksum: String, offset: int, data: PackedByteArray) -> void:
	sent.append({"peer": peer, "token": token, "size": size, "checksum": checksum, "offset": offset, "data": data})


func _item(bytes: PackedByteArray) -> String:
	var token: String = TrackRelay._mint({"kind": TrackRelay.Kind.CLIP, "path": ""}).trim_prefix(TrackRelay.SCHEME)
	TrackRelay._served[token] = bytes
	return token


static func _bytes(size: int, seed_value: int) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(size)
	for i in size:
		bytes[i] = (i * 31 + seed_value + (i >> 8)) & 0xFF
	return bytes
