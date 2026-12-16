extends Node

## Two real ENet processes on loopback 17784: --relay-host / --relay-client (docs/LOCAL_MUSIC_PLAN.md,
## Phase 3). The host owns a tagged MP3 and a cover; the client never sees the file:
##   - it receives a playable clip of a `relay://` url, over several chunks of the relay channel;
##   - the clip bytes hold no title, artist, file name, path, and no ID3/APE/Xing/LAME marker
##     (the anti-spoiler check);
##   - a second fetch is answered from memory, the cover arrives and becomes a texture;
##   - a token of an earlier match and an invented one are refused;
##   - `AudioDirector` plays the url like an iTunes preview;
##   - the card the match would send at the verdict carries the five public keys only.
## The `_harness_*` RPCs are test input and output (they carry the secrets the client then looks
## for), never a production payload.

const PORT: int = 17784
const TIMEOUT_SEC: float = 40.0
const Mp3Fixtures := preload("res://tests/mp3_fixtures.gd")
const SCRATCH_DIR: String = "user://test_track_relay"
const TITLE: String = "Segreto Assoluto"
const ARTIST: String = "Banda Misteriosa"
## About 52 s of audio: the 30 s clip is ~480 KB, several relay chunks.
const SONG_FRAMES: int = 2000

var is_host: bool = false
var failures: int = 0
var elapsed: float = 0.0
var sent: bool = false
var finishing: bool = false


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	is_host = OS.get_cmdline_user_args().has("--relay-host")
	NetworkManager.local_player_name = "Host" if is_host else "Guest"
	NetworkManager.roster_updated.connect(_roster_changed)
	if is_host:
		var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
		if peer.create_server(PORT, 2) != OK:
			get_tree().quit(1)
			return
		NetworkManager.peer = peer
		NetworkManager.is_host = true
		NetworkManager.room_code = "TEST"
		NetworkManager.players = {1: {"name": "Host"}}
		multiplayer.multiplayer_peer = peer
	elif NetworkManager.join_room("127.0.0.1", PORT, "TEST") != OK:
		get_tree().quit(1)


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed > TIMEOUT_SEC and not finishing:
		print("[FAIL] relay test timed out")
		get_tree().quit(1)


## Host: once the guest is in, a match starts on a deck with one local song and its urls go to
## the guest, with the secrets it must not find in the bytes.
func _roster_changed(roster: Dictionary) -> void:
	if not is_host or sent or roster.size() != 2:
		return
	sent = true
	var root: String = ProjectSettings.globalize_path(SCRATCH_DIR)
	var path: String = root.path_join("%s - %s.mp3" % [ARTIST, TITLE])
	Mp3Fixtures.write(path, Mp3Fixtures.tagged_song(TITLE, ARTIST, SONG_FRAMES))
	var card: Card = Card.new()
	card.source = Card.SOURCE_LOCAL
	card.local_path = path
	card.artist = ARTIST
	card.title = TITLE
	card.year = 1984
	card.isrc = "ITXX08400001"
	card.art_url = ArtCache.store_local_art(Mp3Fixtures.png())
	var deck: Deck = Deck.new()
	deck.cards.append(card)
	var stale: String = TrackRelay.begin_match(deck).cards[0].url
	var live: Card = TrackRelay.begin_match(deck).cards[0]
	check(live.url != stale and TrackRelay.is_relay_url(live.url), "every match mints new tokens")
	check(not live.url.contains(path.md5_text()) and not live.url.contains(TITLE.md5_text()), "a token is not derived from the file or the song")
	await get_tree().create_timer(0.3).timeout
	_harness_urls.rpc(live.url, live.art_url, stale, live.to_dict(), [TITLE, ARTIST, path, path.get_file(), "1984", "ITXX08400001"])


@rpc("authority", "call_remote", "reliable")
func _harness_urls(audio: String, cover: String, stale: String, verdict_card: Dictionary, secrets: Array) -> void:
	var clip: PackedByteArray = await TrackRelay.fetch(audio)
	check(clip.size() > TrackRelay.CHUNK_BYTES, "the clip arrives, over more than one chunk (%d bytes)" % clip.size())
	var stream: AudioStreamMP3 = AudioStreamMP3.new()
	stream.data = clip
	check(absf(stream.get_length() - TrackRelay.CLIP_PROFILE.clip_seconds) < 0.1, "the clip is a playable MP3 of the profile's length (%.2f s)" % stream.get_length())
	var markers: Array = secrets + ["ID3", "TAG", "APETAGEX", "Xing", "Info", "LAME", "image/png"]
	var found: Array[String] = []
	for marker: String in markers:
		if _contains(clip, marker.to_utf8_buffer()):
			found.append(marker)
	check(found.is_empty(), "the clip holds no title, artist, file name, path or tag (found: %s)" % [found])
	var again: PackedByteArray = await TrackRelay.fetch(audio)
	check(again == clip, "a second fetch is the same clip, from memory")
	var cover_bytes: PackedByteArray = await TrackRelay.fetch(cover)
	check(cover_bytes == Mp3Fixtures.png(), "the cover arrives")
	var texture: Array = []
	ArtCache.load_art_async(cover, func(tex: Texture2D) -> void: texture.append(tex))
	await get_tree().process_frame
	check(texture.size() == 1 and texture[0] != null, "ArtCache shows a relayed cover")
	check((await TrackRelay.fetch(stale)).is_empty(), "a token of an earlier match is refused")
	check((await TrackRelay.fetch(TrackRelay.SCHEME + "00112233445566778899aabbccddeeff")).is_empty(), "an invented token is refused")
	AudioDirector.music_volume = 0.0
	AudioDirector.play_stream_url(audio)
	if not AudioDirector.has_stream() or AudioDirector.get_track_length() <= 0.0:
		await AudioDirector.stream_started
	check(AudioDirector.get_track_length() > 0.0 and AudioDirector.current_track_url == audio, "AudioDirector plays a relay url")
	AudioDirector.stop_stream()
	check(verdict_card.keys() == ["year", "artist", "title", "url", "artUrl"], "the verdict card has the public keys only (%s)" % [verdict_card.keys()])
	var wire: String = JSON.stringify(verdict_card)
	check(not wire.contains(str(secrets[2])) and not wire.contains(str(secrets[5])), "no path and no ISRC in the verdict card")
	_harness_done.rpc_id(1, failures)
	finishing = true
	print("TRACK RELAY CLIENT RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	await get_tree().create_timer(0.5).timeout
	get_tree().quit(0 if failures == 0 else 1)


@rpc("any_peer", "call_remote", "reliable")
func _harness_done(client_failures: int) -> void:
	finishing = true
	check(client_failures == 0, "the guest passed its checks")
	await get_tree().create_timer(0.3).timeout # the last acks travel on another channel than this call
	check(TrackRelay.peak_peer_bytes_in_flight > 0 and TrackRelay.peak_peer_bytes_in_flight <= TrackRelay.MAX_PEER_BYTES_IN_FLIGHT, "the host never had more than the cap in flight (%d)" % TrackRelay.peak_peer_bytes_in_flight)
	check(TrackRelay._outgoing.is_empty(), "every acknowledged transfer left the host's books")
	TrackRelay.end_match()
	check((await TrackRelay.fetch("relay://anything")).is_empty() and TrackRelay._items.is_empty(), "a finished match forgets every token")
	_remove_tree(ProjectSettings.globalize_path(SCRATCH_DIR))
	print("TRACK RELAY HOST RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


static func _contains(haystack: PackedByteArray, needle: PackedByteArray) -> bool:
	var at: int = haystack.find(needle[0])
	while at >= 0 and at + needle.size() <= haystack.size():
		if haystack.slice(at, at + needle.size()) == needle:
			return true
		at = haystack.find(needle[0], at + 1)
	return false


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub: String in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file_name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)
