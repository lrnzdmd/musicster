extends Node

## The players' own MP3s in a match (docs/LOCAL_MUSIC_PLAN.md, Phase 3): the host streams a short,
## tag-free clip of each local track to the other peers over the match's own ENet connection, so
## nobody but the host needs the files.
##
## Every mode already sends a client one url per track and nothing else. A local card gets a url
## of its own scheme, `relay://<token>`, in the host's in-memory copy of the match deck
## (`begin_match`, through `GameSession.load_match_deck`); `AudioDirector` and `ArtCache` hand
## such a url to `fetch`, which asks the host for the bytes. No mode changes its wire protocol.
##
## Spoiler and privacy rules, each checked by `tests/test_track_relay.tscn`:
## - a token is random and minted per match, never derived from the file, its path or its tags,
##   so a client cannot learn "token X is song Y" once and recognise it in the next match;
## - the clip is MPEG frames only (`Mp3File.cut`): no ID3/APE tag, no Xing/Info frame;
## - the token -> file map lives only on the host and only for the match; the copy of the card
##   the match sends around is `Card.public_copy`, which has no path;
## - only the host answers, only for a token of the running match, only to a peer of the match.
##
## Transfer (windowed, host-driven by the guest's acks). Steam's relay keeps about 512 KB queued per
## connection and silently drops reliable messages beyond that (measured 2026-10-20), so the host
## never bursts a clip. It sends a chunk only while the bytes it has sent to that peer and the peer
## has not yet acknowledged stay under `MAX_PEER_BYTES_IN_FLIGHT` (all transfers to the peer
## together) and under `WINDOW_CHUNKS` chunks for the transfer itself; every chunk the guest
## accepts is answered with `_ack`, which frees room for the next one; a guest that gives up sends
## `_cancel`. The host forgets a peer's transfers when it disconnects and every transfer at `end_match`. The guest's
## `stall_timeout_seconds` counts time without progress, not the whole transfer.

## Fired on the asking peer when the bytes of a url have arrived (empty: refused or failed).
signal fetched(url: String, bytes: PackedByteArray)

const SCHEME: String = "relay://"
## ENet channel of the transfers: the match RPCs use channel 0, so a clip in flight never holds
## them up (reliable packets are ordered per channel only).
const CHANNEL: int = 3
const CHUNK_BYTES: int = 64 * 1024
## Chunks one transfer may have sent and not yet acknowledged.
const WINDOW_CHUNKS: int = 3
## Bytes all the transfers to one peer may have in flight together: 4 chunks = 256 KB, half of
## Steam's ~512 KB per-connection queue, so the match RPCs (same connection) and the queue's own
## overhead always fit, and two clips fetched at once share the budget instead of adding up.
const MAX_PEER_BYTES_IN_FLIGHT: int = 4 * CHUNK_BYTES
## Seconds without any progress (a chunk accepted) before the asking peer gives up.
const FETCH_TIMEOUT_SECONDS: float = 20.0
const TOKEN_BYTES: int = 16
const CLIP_PROFILE: LocalClipProfile = preload("res://data/local_music/default_clip.tres")

enum Kind { CLIP, COVER }

## Host: token -> {"kind", "path" | "art_url", "duration_ms", "clip_start_ms"} of the running match.
var _items: Dictionary = {}
## Host: token -> bytes already cut or read this match (each card is cut once, when first asked).
var _served: Dictionary = {}
## Asking peer: url -> {"size", "checksum", "data"} of a transfer in flight.
var _incoming: Dictionary = {}
## Asking peer: url -> bytes received this match.
var _received: Dictionary = {}
## Host: peer id -> {token -> {"bytes", "checksum", "sent", "acked"}} of the transfers in flight.
## `sent` and `acked` are byte offsets; `sent - acked` is what is in flight.
var _outgoing: Dictionary = {}
## Asking peer: seconds without progress before a transfer fails (a variable so tests can shorten it).
var stall_timeout_seconds: float = FETCH_TIMEOUT_SECONDS
## Host, test hook: when valid, called as (peer, token, size, checksum, offset, data) instead of the
## `_chunk` RPC, so the bookkeeping can be tested without a network.
var chunk_sender: Callable = Callable()
## Host, statistics for tests: the most bytes ever in flight to one peer.
var peak_peer_bytes_in_flight: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _crypto: Crypto = Crypto.new()
## Host, for the running match: the clips start at 0:00 of the file (`ClipPicker.intro_window`)
## instead of the middle window. Intro Flash sets it, since its fragments are the song's real
## intro (GAME_AUDIT §3.9). The clip is cut the same way, frames only, so nothing more leaks.
## Every new match (`begin_match`, `end_match`) turns it off again.
var clips_from_start: bool = false


func _ready() -> void:
	_rng.randomize()
	SceneRouter.scene_changed.connect(_on_scene_changed)
	multiplayer.peer_disconnected.connect(forget_peer)


## Host, match start: a copy of `deck` whose local cards are `Card.public_copy`s with fresh
## `relay://` urls for their clip and cover. A local card whose file is gone is looked up in the
## song library (a rescanned folder may have moved it) and left out when it is not found. The
## tokens of any previous match are forgotten first.
func begin_match(deck: Deck) -> Deck:
	end_match()
	var match_deck: Deck = Deck.new()
	match_deck.name = deck.name
	match_deck.description = deck.description
	for card: Card in deck.cards:
		if not card.is_local():
			match_deck.cards.append(card)
			continue
		var path: String = _current_path(card)
		if path.is_empty():
			continue
		var audio: String = _mint({"kind": Kind.CLIP, "path": path, "duration_ms": card.duration_ms, "clip_start_ms": card.clip_start_ms})
		var cover: String = "" if card.art_url.is_empty() else _mint({"kind": Kind.COVER, "art_url": card.art_url})
		match_deck.cards.append(card.public_copy(audio, cover))
	return match_deck


## Every token, clip and received byte is forgotten (a match ended, or a new one starts).
func end_match() -> void:
	clips_from_start = false
	_items.clear()
	_served.clear()
	_incoming.clear()
	_received.clear()
	_outgoing.clear()
	peak_peer_bytes_in_flight = 0
	ArtCache.forget_prefix(SCHEME)


func is_relay_url(url: String) -> bool:
	return url.begins_with(SCHEME)


## The bytes behind a `relay://` url: read on the spot when this peer is the host (solo and bots
## need no network), asked from the host otherwise. Empty when refused, failed or timed out.
func fetch(url: String) -> PackedByteArray:
	var token: String = url.trim_prefix(SCHEME)
	if _items.has(token):
		return _serve(token)
	if _received.has(url):
		return _received[url]
	if multiplayer.multiplayer_peer == null or multiplayer.is_server():
		return PackedByteArray()
	if not _incoming.has(url):
		_incoming[url] = {"progress_msec": Time.get_ticks_msec(), "started_msec": Time.get_ticks_msec()}
		_request.rpc_id(1, token)
		_watch_stall(url)
	var got: Array = [""]
	while got[0] != url:
		got = await fetched
	return got[1]


## Host: the bytes of a token of the running match, cut or read the first time they are asked.
func _serve(token: String) -> PackedByteArray:
	if _served.has(token):
		return _served[token]
	var item: Dictionary = _items.get(token, {})
	var bytes: PackedByteArray = PackedByteArray()
	if item.get("kind") == Kind.CLIP:
		bytes = cut_clip(FileAccess.get_file_as_bytes(str(item.path)), int(item.clip_start_ms), CLIP_PROFILE, _rng, clips_from_start)
	elif item.get("kind") == Kind.COVER:
		bytes = ArtCache.local_art_bytes(str(item.art_url))
	if not bytes.is_empty():
		_served[token] = bytes
	return bytes


## The clip a match plays from a whole MP3 file: the `ClipPicker` window (from 0:00 with
## `from_start`), cut by `Mp3File.cut`.
func cut_clip(file_bytes: PackedByteArray, clip_start_ms: int, profile: LocalClipProfile, rng: RandomNumberGenerator, from_start: bool = false) -> PackedByteArray:
	var mp3: Mp3File = Mp3File.parse(file_bytes)
	if not mp3.valid:
		return PackedByteArray()
	var window: Dictionary = ClipPicker.intro_window(mp3.duration_ms, profile) if from_start else ClipPicker.window(mp3.duration_ms, clip_start_ms, profile, rng)
	return Mp3File.cut(file_bytes, mp3, int(window.start_ms), int(window.length_ms))


## A peer asks the host for a token's bytes; the host checks it may and pushes them in chunks.
@rpc("any_peer", "call_remote", "reliable", CHANNEL)
func _request(token: String) -> void:
	if not multiplayer.is_server():
		return
	var peer: int = multiplayer.get_remote_sender_id()
	if peer <= 0:
		return # not from the network: an answer to peer 0 would go to everyone
	if not begin_transfer(peer, token):
		_refuse.rpc_id(peer, token)


## Host: starts sending a token's bytes to a peer, within the window. False when refused (a peer
## outside the match, a token that is not of the running match, nothing to send). A guest only asks
## again for a token after it gave up on it, so a request for a transfer still in flight restarts it
## from the first byte instead of leaving the guest waiting on a transfer it no longer reads.
func begin_transfer(peer: int, token: String) -> bool:
	if not NetworkManager.players.has(peer) or not _items.has(token):
		return false
	cancel_transfer(peer, token)
	var bytes: PackedByteArray = _serve(token)
	if bytes.is_empty():
		return false
	if not _outgoing.has(peer):
		_outgoing[peer] = {}
	_outgoing[peer][token] = {"bytes": bytes, "checksum": checksum_of(bytes), "sent": 0, "acked": 0}
	_pump(peer)
	return true


## Host: sends chunks to a peer, transfer by transfer, while the window and the peer's byte cap
## leave room.
func _pump(peer: int) -> void:
	var transfers: Dictionary = _outgoing.get(peer, {})
	var progressed: bool = true
	while progressed:
		progressed = false
		for token: String in transfers:
			var transfer: Dictionary = transfers[token]
			var size: int = (transfer.bytes as PackedByteArray).size()
			var in_flight: int = int(transfer.sent) - int(transfer.acked)
			if int(transfer.sent) >= size or in_flight >= WINDOW_CHUNKS * CHUNK_BYTES:
				continue
			if bytes_in_flight(peer) + CHUNK_BYTES > MAX_PEER_BYTES_IN_FLIGHT:
				return
			_send_chunk(peer, token, transfer)
			progressed = true


func _send_chunk(peer: int, token: String, transfer: Dictionary) -> void:
	var bytes: PackedByteArray = transfer.bytes
	var offset: int = int(transfer.sent)
	var data: PackedByteArray = bytes.slice(offset, offset + CHUNK_BYTES)
	transfer.sent = offset + data.size()
	peak_peer_bytes_in_flight = maxi(peak_peer_bytes_in_flight, bytes_in_flight(peer))
	if chunk_sender.is_valid():
		chunk_sender.call(peer, token, bytes.size(), transfer.checksum, offset, data)
	else:
		_chunk.rpc_id(peer, token, bytes.size(), transfer.checksum, offset, data)


## Host: bytes sent to a peer, across all its transfers, that it has not acknowledged yet.
func bytes_in_flight(peer: int) -> int:
	var total: int = 0
	for transfer: Dictionary in _outgoing.get(peer, {}).values():
		total += int(transfer.sent) - int(transfer.acked)
	return total


## The guest accepted the chunk at `offset` of a transfer.
@rpc("any_peer", "call_remote", "reliable", CHANNEL)
func _ack(token: String, offset: int) -> void:
	if not multiplayer.is_server():
		return
	var peer: int = multiplayer.get_remote_sender_id()
	if peer > 0:
		acknowledge(peer, token, offset)


## Host: a peer acknowledged the chunk at `offset`. Only the next unacknowledged chunk of a
## transfer that peer really has counts; anything else (unknown transfer, another peer's, a
## repeat, an offset never sent) is ignored.
func acknowledge(peer: int, token: String, offset: int) -> void:
	var transfers: Dictionary = _outgoing.get(peer, {})
	if not transfers.has(token):
		return
	var transfer: Dictionary = transfers[token]
	if offset != int(transfer.acked) or offset >= int(transfer.sent):
		return
	transfer.acked = mini(offset + CHUNK_BYTES, int(transfer.sent))
	if int(transfer.acked) >= (transfer.bytes as PackedByteArray).size():
		transfers.erase(token)
		if transfers.is_empty():
			_outgoing.erase(peer)
	_pump(peer)


## Host: a peer left; whatever was still on its way to it is dropped.
func forget_peer(peer: int) -> void:
	_outgoing.erase(peer)


## The asking peer gave up on a transfer (a rejected chunk, or no progress).
@rpc("any_peer", "call_remote", "reliable", CHANNEL)
func _cancel(token: String) -> void:
	if not multiplayer.is_server():
		return
	var peer: int = multiplayer.get_remote_sender_id()
	if peer > 0:
		cancel_transfer(peer, token)
		_pump(peer)


## Host: drops a peer's transfer, so its unacknowledged bytes stop holding the peer's budget.
func cancel_transfer(peer: int, token: String) -> void:
	var transfers: Dictionary = _outgoing.get(peer, {})
	transfers.erase(token)
	if transfers.is_empty():
		_outgoing.erase(peer)


## One piece of a transfer; the last one completes it if the size and the checksum hold.
@rpc("authority", "call_remote", "reliable", CHANNEL)
func _chunk(token: String, size: int, checksum: String, offset: int, data: PackedByteArray) -> void:
	var url: String = SCHEME + token
	if not _incoming.has(url):
		return # not asked, or already timed out
	var transfer: Dictionary = _incoming[url]
	if not transfer.has("size"):
		transfer.merge({"size": size, "checksum": checksum, "data": PackedByteArray()})
	var received: PackedByteArray = transfer.data
	if offset != received.size() or size != int(transfer.size):
		_finish(url, PackedByteArray())
		return
	received.append_array(data)
	transfer.data = received
	transfer.progress_msec = Time.get_ticks_msec()
	if multiplayer.multiplayer_peer != null and not multiplayer.is_server():
		_ack.rpc_id(1, token, offset)
	if received.size() < size:
		return
	_finish(url, received if received.size() == size and checksum_of(received) == checksum else PackedByteArray())


@rpc("authority", "call_remote", "reliable", CHANNEL)
func _refuse(token: String) -> void:
	_finish(SCHEME + token, PackedByteArray())


func _finish(url: String, bytes: PackedByteArray) -> void:
	# A failed transfer tells the host, or its unacknowledged chunks would hold this peer's budget
	# for the rest of the match.
	if bytes.is_empty() and _incoming.has(url) and multiplayer.multiplayer_peer != null and not multiplayer.is_server():
		_cancel.rpc_id(1, url.trim_prefix(SCHEME))
	# The relay's real throughput, for the log of a two-account test (Phase 5 sized the send rate).
	var started: int = int(_incoming.get(url, {}).get("started_msec", -1))
	if not bytes.is_empty() and started >= 0:
		var ms: int = maxi(1, Time.get_ticks_msec() - started)
		print("TrackRelay: %d KB in %d ms (%d KB/s)" % [bytes.size() / 1024, ms, bytes.size() * 1000 / 1024 / ms])
	_incoming.erase(url)
	if not bytes.is_empty():
		_received[url] = bytes
	fetched.emit(url, bytes)


## Asking peer: checks back after `stall_timeout_seconds`; a transfer that advanced meanwhile gets
## another wait, one that did not fails.
func _watch_stall(url: String) -> void:
	get_tree().create_timer(stall_timeout_seconds).timeout.connect(_on_stall_check.bind(url))


func _on_stall_check(url: String) -> void:
	if not _incoming.has(url):
		return
	var idle: float = (Time.get_ticks_msec() - int(_incoming[url].progress_msec)) / 1000.0
	if idle >= stall_timeout_seconds - 0.001:
		_finish(url, PackedByteArray())
	else:
		get_tree().create_timer(stall_timeout_seconds - idle).timeout.connect(_on_stall_check.bind(url))


static func checksum_of(bytes: PackedByteArray) -> String:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish().hex_encode()


func _mint(item: Dictionary) -> String:
	var token: String = _crypto.generate_random_bytes(TOKEN_BYTES).hex_encode()
	_items[token] = item
	return SCHEME + token


## Where a local card's file is now: its own path, or the library's copy of the same song when the
## folder was rescanned somewhere else. "" when neither exists.
func _current_path(card: Card) -> String:
	if not card.is_missing_file():
		return card.local_path
	var known: Variant = SongLibrary.songs.get(card.song_key)
	if known is Card and (known as Card).is_local() and not (known as Card).is_missing_file():
		return (known as Card).local_path
	return ""


func _on_scene_changed(new_scene: SceneRouter.AppScene) -> void:
	if new_scene == SceneRouter.AppScene.LOBBY or new_scene == SceneRouter.AppScene.WAITING_ROOM:
		end_match()
