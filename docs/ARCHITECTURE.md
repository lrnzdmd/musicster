# Architecture (Godot 4.7)

This document describes the architecture of **Musicster** in **Godot Engine 4.7**.

Musicabanda and Musicabanda Hardcore use separate authority state and a shared
presentation scene, described in §10. Only Hardcore hides candidate metadata.

MusicQuiz also uses listen-server authority, but its candidate cards are intentionally
face-up for everyone. The Classic anti-spoiler rules below apply to Classic; in MusicQuiz
the chosen index and other players' answers are private until the reveal (see §9).

---

## 1. Architectural Principles

1. **Listen-Server Authority**: The hosting peer acts as the authoritative server. It enforces turn timing, placement validity, theft sequencing, and score progression. Client peers only receive projected views and state synchronization RPCs.
2. **Anti-Spoiler Guarantee**: Hidden card data (title, artist, year) is never sent to clients during the listening phase. Only the audio preview URL and active seat identifier are transmitted.
3. **Decoupled Autoload Services**: Audio streaming, SFX, network transport, settings persistence, and LAN discovery live in independent Autoload singletons.
4. **Stacked Modal System**: All dialogs, settings, and full-screen overlays are managed through a centralized `OverlayManager` controlling modal order, focus trapping, and ESC key cancellation.

---

## 2. Core Subsystems

```mermaid
flowchart TD
    subgraph Presentation ["Presentation Layer"]
        Main["Main.tscn (Topology & Background)"]
        SceneRouter["SceneRouter (Screen Swapping)"]
        OverlayManager["OverlayManager (Modal Stack)"]
        GameScene["GameScene.tscn (Match Orchestrator)"]
        Lobby["LobbyScene.tscn"]
        WaitingRoom["WaitingRoomScene.tscn"]
        SinglePlayerModal["SinglePlayerModal.tscn"]
        GameRulesModal["GameRulesModal.tscn"]
    end

    subgraph CoreServices ["Core Autoload Singletons"]
        NetworkManager["NetworkManager (room, roster, RPCs; peer from a NetTransport)"]
        LanDiscovery["LanDiscovery (UDP 7778 Broadcast)"]
        SteamService["SteamService (Steam client, optional)"]
        AudioDirector["AudioDirector (HTTP or relay → RAM → AAC/MP3 decode)"]
        TrackRelay["TrackRelay (relay:// clips, ENet channel 3)"]
        LocalMusicLibrary["LocalMusicLibrary (MP3 folder scan)"]
        MusicBrainzClient["MusicBrainzClient (years, genres, covers, 1 req/s)"]
        SoundManager["SoundManager (SFX AudioStreamPool)"]
        SettingsManager["SettingsManager (JSON Persistence)"]
        CardSkins["CardSkins (card looks, per player)"]
        Avatars["Avatars (avatar stickers, per player)"]
        DeckRepository["DeckRepository (JSON Decks)"]
    end

    subgraph GameLogic ["Game Logic & Rules"]
        GameRules["GameRules.gd (Pure Functions)"]
        FuzzyMatcher["FuzzyMatcher.gd (Guess Evaluation)"]
        BotPlayer["BotPlayer.gd (Bag Distribution & Heuristics)"]
        BotDifficultyProfile["BotDifficultyProfile.gd (Difficulty Profiles)"]
    end

    Main --> SceneRouter
    Main --> OverlayManager
    SceneRouter --> Lobby
    SceneRouter --> WaitingRoom
    SceneRouter --> GameScene
    OverlayManager --> SinglePlayerModal
    OverlayManager --> GameRulesModal

    GameScene --> NetworkManager
    GameScene --> AudioDirector
    GameScene --> SoundManager
    GameScene --> GameRules
    GameScene --> FuzzyMatcher
    GameScene --> BotPlayer
    BotPlayer --> BotDifficultyProfile
    WaitingRoom --> DeckRepository
    Lobby --> LanDiscovery
    AudioDirector --> TrackRelay
    TrackRelay --> NetworkManager
    LocalMusicLibrary --> MusicBrainzClient
```

### Steam (`SteamService`, 2026-10-20)

`SteamService` is the only script that talks to the Steam client (GodotSteam GDExtension in
`addons/godotsteam/`, reached through `Engine.get_singleton("Steam")` so the game parses where it
does not load). In `_ready` it initialises Steam with embedded callbacks on `APP_ID` (480 until
Musicster has its own), keeps `steam_id` / `persona_name`, and turns invites into `join_requested`
(running) or `pending_lobby_id` (a `+connect_lobby` launch, taken once with `take_pending_lobby()`).
It shuts Steam down in `_exit_tree`, never inside a Steam callback (that crashed exports on exit).
Steam is **optional**: headless, test runs and machines without the client leave `is_available`
false and the game on ENet. Lobbies and the Steam `MultiplayerPeer` live in `SteamTransport` (§3),
behind `NetworkManager`; it reaches the singleton through `SteamService.api()`, and the small
identity helpers (`persona_name_of`, `is_friend`) live here.

**Rich Presence** (Phase 6). `SteamService.presence_for(where, mode, players, max, lobby_id, joinable)`
is a pure function of where the player is (`Presence.MENU` / `WAITING_ROOM` / `IN_MATCH`); `Main.gd`
sets it on every scene change, roster change and reach change. While the waiting room has a free seat
it carries `connect = "+connect_lobby <id>"`, so "Join game" on a friend works: running, it arrives as
GodotSteam's `join_game_requested` and is re-emitted as `join_requested`, the invite's path. The
`steam_display` tokens are defined in `tools/steampipe/rich_presence_*.vdf` and show only once uploaded
for Musicster's own App ID.

### Audio Streaming (AudioDirector + aac_audio)

`AudioDirector.gd` plays the card preview (Apple Music AAC/M4A) without writing anything to disk and without spawning an external process:

1. `HTTPRequest` downloads the URL into a `PackedByteArray` in RAM (30 s timeout, 32 MB body limit).
2. `AacDecoder.decode_m4a(body)` from the `aac_audio` GDExtension (`godot/src/aac_audio`) runs on a `Thread`. It uses the OS codec: AudioToolbox on macOS, Media Foundation on Windows. It returns signed 16-bit little-endian interleaved PCM.
3. The result comes back on the main thread through `call_deferred`, is wrapped in an `AudioStreamWAV` that loops forever over the whole clip, and plays on an `AudioStreamPlayer` created by `AudioDirector`.
4. Pause and resume toggle the player's `stream_paused`. `stop_stream()` forgets the track it waited for, so a late download or decode of a previous track only fills the cache and never starts playing.

Track level is `music_volume × 0.7`, clamped to 10–100% and converted to dB with `linear_to_db`.

**Sound effects are data (2026-10-21).** `SoundManager` has no table of its own: it loads
`data/sfx/default.tres` (`SfxCatalog`, one `SfxEntry` per effect: `id`, `stream`, `enabled`,
`volume_db`, `pitch_rand`, `max_voices`, `cooldown`) and `play(id)` returns null for an unknown or
disabled id. The catalog is `LookProfile.sfx`, so the tuning dock lists it; an entry previews itself
in the inspector. Code asks by literal name (`SoundManager.play("chat_message")`); a `@tool` script,
which cannot name the autoload, calls `SfxCatalog.play_in_game(id)` (inert in the editor).
`tests/test_sfx.tscn` fails when a literal in the scripts is not an entry. Files: `audio/sfx/`
(Kenney, CC0; credits in `audio/CREDITS.txt`).

**The cache and the prefetch (2026-10-19, GAME_AUDIT §2.5).** Every track goes through a small
cache in RAM (`CACHE_LIMIT` = 3: the one playing plus two fetched ahead; a decoded 30 s preview is
about 5 MB of PCM). *Ordina la Mano* raises it for its hand with `reserve_cache(hand + 1)` and
prefetches every card on the deal, so listening to a card again never downloads it while the clock
runs; `reserve_cache(0)` on exit puts it back. `prefetch(url)` downloads (or relays) and decodes a track without playing it;
`play_stream_url(url)` of a cached track attaches it to the player in the same call, so a mode that
prefetches its next track switches with no gap. A load starts deferred, so `notify_when_loaded`
(called right after `play_stream_url`) is never late. `stop_stream()` only clears the player and
`_wanted` (the track the current request waits for): a download still running goes on into the
cache, and a load that ends for any track other than `_wanted` never starts playing. A track that
fails leaves the cache (a later request tries again); when it was the one asked for, the request
stops and `stream_failed(url)` fires. `notify_when_loaded(url, done)` calls `done(true)` when the
current track is on the player (at once, deferred, when it already is or when `url` is empty) and
`done(false)` when it fails. Nothing is ever written to disk.

**Measured once (`TrackLevel`).** Right after the decode, on the same thread, `TrackLevel.measure`
mixes the start of the track (at most 45 s) through a playback of its own, in windows of 2048
frames, and returns:
- `gain_db`: the gain to an RMS of −14 dBFS over the non-silent windows, clamped to −12…+6 dB; a
  boost never lifts the measured peak past −1 dBFS (GAME_AUDIT §4.2);
- `lead_in`: the silence before the first window above −45 dBFS, minus one window, at most 8 s.
  `get_track_lead_in()` is where Intro Flash starts its track (GAME_AUDIT §3.9).

The player's `volume_db` is the volume setting plus `get_track_gain_db()` while `normalize_volume`
(the "Normalizza volume" setting, `SettingsManager.normalize_volume`, default on) is set; a muted
volume stays at −80 dB. The gain lives on the player, while `PowerAudio` ducks and mutes the scene
bus, so the two never fight. The measure's numbers are pipeline constants of `TrackLevel`, not
`JuiceProfile` fields: they are not the feel of an animation. `tests/test_track_level.tscn`.

**Menu music (`MenuMusic`, 2026-10-20).** The lobby's loop and the waiting room's are one `MenuMusic`
each (`core/MenuMusic.gd`: its own `AudioStreamPlayer` on the Music bus, its own fades, a level of
`linear_to_db(lobby_music_volume) + offset_db`), so the lobby fading out never stops the room's music
starting; `duck_lobby_music()` / `restore_lobby_music()` / the volume setting treat both alike. The
waiting room plays `res://audio/waitingroom-<name>.mp3` (`AudioDirector.WAITING_TRACKS`: `electro`,
`jazz`) at `WAITING_MUSIC_OFFSET_DB` (−8 dB) under the lobby, which with the files' own levels (about 2 dB
hotter than the lobby's) nets out around 6 dB softer. The host draws the track in `host_room()` and keeps it
in its own roster entry (`players[1]["waiting_track"]`): every `_sync_roster` carries it to the guests, with
no new RPC, and `NetworkManager.room_waiting_track()` reads it. The scene starts it in `on_enter` (and on
every roster update, for a guest whose first roster has just arrived) and stops it in `on_exit`.
`tests/test_menu_music.tscn`.

Public API used by callers: `play_stream_url(url)`, `prefetch(url)`, `is_cached(url)`, `pause_stream()`, `resume_stream()`, `stop_stream()`, `has_stream()`, `is_track_loaded()`, `notify_when_loaded(url, done)`, `get_track_lead_in()`, `get_track_gain_db()`, and the signals `stream_started`, `stream_paused`, `stream_resumed`, `stream_failed`.

**A player's own MP3 (`relay://`, 2026-10-18).** A `relay://<token>` url goes to
`TrackRelay.fetch(url)` instead of HTTP: the host reads its own clip at once (solo and bots need no
network), a client asks the host. The bytes are MP3 frames and play as an `AudioStreamMP3` (looping, `seek`
and `get_length` work like the WAV path; Godot decodes MP3 itself, no extension). A clip goes through the
same cache and measure as a preview. `play_preview_file` (the deck builder) shares `_load_mp3` but is not
cached. Details under §8 "The players' own MP3s".

The path above is identical on every platform: the only per-OS part is the codec behind
`AacDecoder.decode_m4a`. The `mpv_worker.exe` process that used to handle Windows
(spawned and suspended with `NtSuspendProcess`) was removed once the Media
Foundation backend was built and verified. libmpv is no longer part of the
project at all.

---

## 3. Network & Turn Pipeline

### Rooms and transports (2026-10-20)

`NetworkManager` owns the room: roster, room code, registration, card-skin sync, colours and every
roster RPC. *How* the `MultiplayerPeer` is made belongs to a `NetTransport` (`core/net/`):
`open_host()`, `close()`, `reach` (can players outside the LAN join: `UNKNOWN` / `PUBLIC` /
`LOCAL_ONLY`, with `public_address`) and `round_trip_seconds()`. `EnetTransport` is today's only one:
ENet server on UDP 7777, `LanDiscovery` announce, UPnP on a thread (`use_upnp`, off in the suite);
a UPnP answer that arrives after its room closed is undone, not applied. Transports live as long as
`NetworkManager` (worker threads hold their methods) and are reset by `close()`. Screens read
`room_reach()`, `room_public_address()` and `round_trip_seconds()` on `NetworkManager`, never the
transport.

**The Steam transport** (`core/net/SteamTransport.gd`, Phase 3). `host_room()` picks it when
`SteamService.is_available`, ENet otherwise. Hosting makes the server peer at once
(`SteamMultiplayerPeer.create_host(0)`, so `host_room()` still answers with an Error) and creates a
**public** lobby behind it; on `lobby_created` it publishes the metadata and `reach` becomes `PUBLIC`
with no address (the waiting room then shows the room code alone, no "forward UDP 7777"). Joining
(`NetworkManager.join_lobby(lobby_id, password)`) is asynchronous: `joinLobby` -> `lobby_joined` ->
`create_client(lobby owner's SteamID, 0)` -> `peer_opened` -> the multiplayer API takes the peer and
the usual `connected_to_server` -> `_register_player` follows. A lobby that is gone, full, not a
Musicster room or silent for `JOIN_TIMEOUT_SEC` ends in `join_failed`, which `NetworkManager` turns
into `connection_failed`. Neither the `Steam` singleton nor the peer class is named in the script (the
extension may be missing): the singleton comes from `SteamService.api()`, the peer from `ClassDB`.
The lobby metadata (`game`, `version`, `host`, `mode`, `deck`, `players`, `max`, `locked`,
`joinable`, `code`) is built and parsed by pure static functions; `locked` says a password exists,
the password never leaves the host. The waiting room keeps it current through
`NetworkManager.update_room_info(mode, deck, joinable)` (a no-op on ENet), the player count follows
the roster. `request_room_list()` searches with the filters `game = musicster` and `version = ours`
(App ID 480 is shared with every developer) and answers `room_list_received(rooms)` with one
Dictionary per room (`lobby_id, host_name, mode, deck, players, max, locked, joinable, code,
is_friend`); `SteamTransport.friends_only()` narrows it. On ENet the list is always empty.
The roster entry of a human carries `steam_id` and `steam_name`, filled by the host from the
transport (0 / "" on ENet and for bots); the chosen name stays the displayed one.

**The Epic Online Services (EOS) transport** (`core/net/EosTransport.gd`, `core/EosService.gd`).
Used for standalone and itch.io releases to provide public online lobbies and P2P NAT punchthrough
without Steam. `EosService` initializes EOS with credentials (`data/eos/config.json` or
`user://eos_config.json`) and connects anonymously via EOS Connect `Device ID` (zero-login for players).
The Device ID is the machine's identity: `EosService._login_machine_async` creates it once and reuses
it (`DuplicateNotAllowed` is the normal answer), so a machine keeps its Product User ID across runs.
EOSG's `HAuth.login_anonymous_async` is **not** used: it deletes the Device ID first, which made a
new EOS user on every launch. The ID lives in the OS user's secure storage, not in the EOS cache
folder, so two copies on one machine are the same user; `-- --eos-new-id` replaces it for a test
copy (and the new ID stays the machine's afterwards). On quit `EosService.shutdown()` releases the
platform, otherwise the SDK keeps the process alive.
The host gate on EOS: `EosTransport.puid_for_peer` is the P2P connection's remote user
(`EOSGMultiplayerPeer.get_peer_user_id`), and `admits()` lets in only a PUID that is a member of the
room's lobby (re-reading the SDK's member list once if needed); `NetworkManager` gives a guest not yet
listed one more look after `MEMBERSHIP_GRACE_SEC`, then refuses it with NOT_IN_LOBBY. A kick records
the PUID too (`_kicked_puids`), so a kicked player reconnecting with a new peer id is still refused,
and `NetTransport.kick_from_lobby` removes the player from the EOS lobby. Guests' roster entries carry
`puid`.
Hosting creates an `EOSGMultiplayerPeer` server (`create_server(SOCKET_NAME)`, auto-accepting P2P
requests; the host gate decides who stays) and registers a public lobby via `HLobbies`; joining
resolves the lobby, reads its owner's Product User ID and opens a client with
`create_client(SOCKET_NAME, host_puid)` — **socket first, host second**, the EOSG order. Opening the
client is only the request: the guest is in when `connected_to_server` fires, and a join that has
not connected within `JOIN_TIMEOUT_SEC` (20 s) ends in `join_failed(TIMEOUT)`. The peer's P2P
events (`incoming_connection_request`, `peer_connection_*`) are printed for diagnosis.
`request_room_list()` searches the `musicster` bucket. Without valid
credentials or in headless/offline runs, `EosService.is_available` stays false and `NetworkManager`
falls back cleanly to ENet.

**Send rate and ping (Phase 5).** Steam sends each connection at a fixed rate (`SendRateMin` =
`SendRateMax`, default 256 KB/s; it does not estimate bandwidth). The host re-tunes every connection
when a guest connects or leaves (`NetTransport.tune_for_guests()`, a no-op on ENet):
`SteamTransport.send_rate_for(guests)` shares `HOST_UPLOAD_BUDGET` between them within
`SEND_RATE_FLOOR`..`SEND_RATE_CEILING`, because every guest fetches the same relayed clip at once.
`round_trip_seconds()` reads the connection's ping through `get_peer(id).get_connection_handle()`.

**Invites.** `scenes/app/Main.gd` handles both paths, as it owns the app's global events:
`SteamService.join_requested` (overlay / friends list while running) and `take_pending_lobby()` (a
`+connect_lobby` cold start, taken when the menu appears). It joins only from the intro or lobby
screens; in the waiting room an invite is answered with a message ("leave first"), during a match
only logged (a modal would cover the table). On `join_accepted` it opens the waiting room; a
`WRONG_PASSWORD` refusal opens `PasswordPromptModal` and joins again with the typed password; any
other failure is a `MessageModal` with `last_join_problem_key()`. In the waiting room **INVITA**
calls `NetworkManager.invite_friends()` (Steam's overlay invite dialog); without the overlay (a game
not started from Steam) it says to invite from the Steam friends list.

**The Play modal (Phase 4).** Screens ask `NetworkManager.has_online_rooms()`, never "is this Steam?".
Online, the modal shows a password field and **CREA STANZA** (`room_password` + `host_room()`), **CREA
IN RETE LOCALE** (`host_lan_room()`: ENet with UPnP off, plan §6.3), the room browser
(`request_room_list()` every `ROOM_LIST_REFRESH_SEC` and on AGGIORNA, `SteamTransport.joinable_only()`
and, with SOLO AMICI, `friends_only()`), and a code field that looks the code up in a fresh list
(`room_with_code()`); the LAN list and the manual IP stay below as "RETE LOCALE". Offline it is the old
LAN modal with a hint that Steam is not running. Both lists build their rows with one
`_make_room_row()`. A locked room asks its password in `PasswordPromptModal` before `join_lobby()`.

**Kick and closed rooms.** The host's roster rows of humans have a remove button:
`NetworkManager.kick_player(peer_id)` refuses the player with `KICKED` and, on Steam, keeps its SteamID
refused until the room closes (on ENet there is no stable identity to ban). While a match is played
`room_joinable` is false (`update_room_info(..., false)` at `_start_match`, true again when the waiting
room opens), so a join is refused with `MATCH_STARTED` on every transport, and the lobby is marked
not joinable so Steam itself turns the join away (`JoinFailure.NOT_JOINABLE`).

**Joining.** A guest's `_register_player(name, code, skin, version)` is checked by
`_admission_refusal()` in this order: game version (`application/config/version`) equal to the
host's; a SteamID the host kicked (`KICKED`); a match in progress (`MATCH_STARTED`); then the
transport's gate. On ENet that is the room code. On a lobby transport
(`checks_membership()`) it is **lobby membership** (`admits(peer_id)`: the peer's SteamID is a
member of the lobby, else `NOT_IN_LOBBY`) and, if the host set `room_password`, the `code` argument
must equal it (`WRONG_PASSWORD`; the guest sends `provided_password` there). Last, room size (a bot
gives its seat to a human). `Refusal` values travel on the wire and are only appended. A refused guest receives `_join_refused(reason, host_version)` and leaves by
itself; the host hangs up after `REFUSAL_GRACE_SEC` if it has not. On the guest, `join_accepted`
fires on the first roster that names it and `join_refused(reason)` with a `Refusal`;
`connection_succeeded` only means the transport connected. A join that fails before the host
answers carries a `NetTransport.JoinFailure` (`ROOM_FULL`, `ROOM_GONE`, `NOT_JOINABLE`, `TIMEOUT`,
`FAILED`; Steam's `EChatRoomEnterResponse` mapped by `failure_for_response()`), kept in
`last_failure`. Every screen shows either through `NetworkManager.last_join_problem_key()`, from
`REFUSAL_KEYS` / `FAILURE_KEYS`. The Play modal closes on `join_accepted`, so a refusal is shown
there. The version stays the last RPC argument: an older build calls with fewer
arguments, its call is rejected and it only sees the drop. `tests/test_net_transport.tscn`;
`tests/test_steam_lobby.tscn` covers the metadata, the search filters and the gate with a fake lobby
transport (no Steam needed).

The match follows a strictly synchronized turn lifecycle:

```
[Start Turn]
     │
     ▼
[Listening Phase (listening_timeout_seconds: 60s in Classic, a room rule of 15-180s; the track loops)]
  ├── HTTP download and in-RAM AAC decode via AudioDirector; a player's own MP3 is a
  │     relay:// url instead: the host cuts a tag-free clip and sends it on ENet channel 3
  │     (TrackRelay), so the turn RPC is the same for both sources
  ├── Active player places card (click on a slot; no drag & drop); track and clock keep running
  ├── Active player may move the placed card to any other slot
  ├── Active player may recall the card via RIPRENDI CARTA or right-click (the clock keeps running)
  ├── INDOVINA BRANO at any time before the reveal: freezes clock and track on every peer
  │     until the dialog closes (_client_naming_pause, host's time_left as reference)
  ├── The active player reveals with RIVELA (click the placed card or the button)
  └── Timeout: card placed -> Betting Phase; nothing placed -> TEMPO SCADUTO
     │
     ▼
[Betting Phase (vote_window_seconds, 10s in Classic; banner "FASE SCOMMESSE!")]
  ├── The placement is final: no move, no recall, no title guess
  ├── Opponents may place 1 bet on an alternate slot, or withdraw it (RITIRA SCOMMESSA, +1 token)
  ├── A bet moves by clicking another free slot (_server_move_bet: free, keeps its sequence)
  ├── NON SCOMMETTO: an opponent with tokens can pass (bots that decide not to bet pass too)
  ├── Closes early once every opponent has bet, passed or has no tokens; skipped entirely
  │     when nobody can bet, and in solo games (peer_order.size() < 2)
  ├── Timed by the host's cassette, like the listening window, so a game pause freezes it
  └── At expiry the verdict: first correct bet wins the steal (Sequence ID order)
     │
     ▼
[Verdict beat (1.2s)]
  ├── Reveal actual year, artist, and title
  ├── Insert PlacedCard into winner's timeline (stolen cards inserted chronologically via GameRules.find_correct_index)
  └── Raise is_awaiting_continue (a purchase skips this step)
     │
     ▼
[Awaiting CONTINUA]
  ├── Active player or host presses CONTINUA (the RIVELA button, relabelled)
  ├── Deadline, authority only: none in solo for a normal reveal, 4s in solo after a
  │   timeout; 60s in multiplayer, 45s after a timeout
  └── On continue: victory check (10 cards) or the next seat's turn
```

Naming (`FuzzyMatcher`, +1 token) is evaluated at the verdict, not voted: the vote phase of
the reference port is intentionally not ported.

**What `FuzzyMatcher.is_match` accepts (2026-10-19, audit §2.1).** Both sides are cleaned first:
accents folded (`é` → `e`, `ñ` → `n`), versions (`(Remastered 2011)`, ` - Live`), `feat.` and a
leading article stripped, symbols removed; letters of any script stay, and a name made only of
symbols is compared whole, so no target ever cleans to nothing. Then an answer matches when it is
equal, within the Levenshtein tolerance (the `fuzzy_tolerance` rule), or a *meaningful part*: the
shorter side has at least 3 characters and 50% of the longer one, or the guess is whole words of
the target with at least 4 characters and a third of it ("springsteen", "teen spirit"). So `e`
never names *Queen*, and a list of artists never names *ABBA*. `tests/test_fuzzy_matcher.tscn`
holds the audit's probe rows as negative cases.

---

## 4. UI Layering & Scaling

### The Classic game screen (2026-10-15 rework)

Top to bottom: the top bar (deck count, the `TurnClock` centred, pause/settings/menu), a
row of `PlayerSeat` badges in turn order (the local player included, marked TU), the one
`PhaseBanner`, the stage card, the timeline, and the action bar with the cassette on the
left. Rules the screen keeps:

- **The table always shows the turn in progress.** `viewing_peer_id` follows the active
  player; a badge click peeks at another timeline and a second click comes back.
- **One place says what is happening**: `GameScene._update_phase_banner()` derives title,
  subtitle and accent from the match state *and from who is looking* (the active player
  reads "TOCCA A TE!", the others "GIULIA STA ASCOLTANDO"). Per-player state lives in the
  badges (`_seat_status`). There is no other banner.
- **The clock is the host's cassette**, shown by `TurnClock` (listening, betting, paused)
  and, during betting, by the countdown inside the banner. The cassette's own play button
  and counter are hidden in Classic: a local pause would freeze one peer's clock only.
- **The action bar shows only what the local player can do**; when it is empty,
  `ActionHint` says why.
- Seats are built once and refreshed in place (`_update_seats`), so their tweens are not
  lost on every refresh.
- From six players on (`COMPACT_SEATS_FROM`) the badges switch to their compact layout so
  a full table of eight stays on screen.

- **Canvas Size**: `1920x1080` base resolution.
- **Aspect Scaling**: `canvas_items` stretch mode with letterboxing preserves crisp pixel fonts and sharp shader rendering.
- **Overlay Priority**: Overlays and modals sit on higher CanvasLayer indices, intercepting input and pausing underlying game interactions cleanly.

### Editor previews (2026-10-16)

`PlayerSeat`, `TurnClock`, `PhaseBanner`, `TokenWallet`, `PowerCard`, `ActiveEffectsStrip`
and `TimelineSlot` are `@tool` scripts with an **"Editor Preview"** inspector group: a
`preview_enabled` switch, a few `preview_*` values and `@export_tool_button`s that replay
their animations (Card +1, Token -1, Next phase, Jump to urgent, Hover in / out, …). Open
`godot/tools/juice_showcase.tscn` to see all of them at once; run it (F6) to see the same at
game speed. The rules live in `scenes/ui/components/EditorPreview.gd`:

- **Inert until asked.** With `preview_enabled` off (the default, and the only value any
  scene under `scenes/` may save) `_ready`, `_process`, `_draw`, notifications, inspector
  setters and the buttons do nothing in the editor. Opening `GameScene.tscn` therefore runs
  no game code and never dirties the scene.
- **Public API only.** A preview drives the component through the same methods a game scene
  calls (`set_tokens`, `show_phase`, `set_state`, …), so the editor shows what the game does.
- **No autoload in a preview path.** Autoloads do not exist in the editor: what a preview
  needs is a `preview_*` value (`PlayerSeat.setup_colored()` takes the player colour that
  `setup()` reads from `NetworkManager`). Translated strings with placeholders go through
  `EditorPreview.tr_format()`, which tolerates a bare key.
- **Plain exports.** `EditorPreview.Driver` re-applies the preview when one of the values
  returned by `_preview_values()` changes, so a new preview field is one `@export` line plus
  one entry in that list.
- **Juice edits show live (2026-10-18).** The Driver also watches
  `EditorPreview.signature(JuiceProfile.resolve(juice))`, a hash of every stored value of the
  profile and its nested resources (cached per frame, so many components share one walk). When it
  changes, the Driver calls `_apply_preview` and then the optional `replay` Callable passed as its
  fourth argument: a component whose loop captured its numbers when it started (the seat's breath
  and chip pulse, the paused clock's breath, a card's tilt and resting scale) restarts it there.
- **Autoplay.** `tools/showcase_autoplay.gd` (`ShowcaseAutoplay`) walks the previewing
  components of a showcase and presses one of their tool buttons every `interval`, so the
  animations keep playing while someone tunes them. It puts back every `preview_*` field a
  press changed before each save, so the showcase file does not drift.
- **The Tuning Lab (2026-10-20)** is the artists' single entry point: `tools/tuning_lab.tscn`, a
  `TabContainer` whose tabs are *Inizia qui* (tips), *HUD* and *Carte e foil* (the two showcases
  below, instanced), *Stinger* (a `TurnStinger` with `top_level` so it lays out on the whole
  window as in the game, replayed by its own autoplay), *Misure* (`tools/layout_preview.gd`, a
  `@tool` preview of `LayoutProfile` that rebuilds through `EditorPreview.Driver`) and *Sfondo*.
  Each section carries a `TuningNote` (`tools/tuning_note.tscn`): a badge — global file, this
  node only, or info — and an "Open in the editor" tool button that opens its file through the
  `EditorInterface` singleton (looked up with `Engine.get_singleton`, so the script still parses
  in an export). `ShowcaseAutoplay` pauses while a node under its root is selected in the editor
  (first restoring that node's `preview_*` values) and while its section is hidden, and writes
  its state to a `status_label`. Per-node override groups are named "… (this node only)" /
  "(this card only)" in the components. `tests/test_tuning_lab.tscn` covers tabs, notes, the
  hidden-tab pause and the sizes section.
- **The "Musicster Tuning" dock (2026-10-20)** is the project's only editor plugin
  (`addons/musicster_tuning/`, enabled in `project.godot`, left out of the export by
  `export_presets.cfg`). `plugin.gd` only docks a `TuningDock` (`tuning_dock.gd`), which builds
  its buttons from the `LookProfile` groups and fields, then each juice domain, each foil
  pattern and each card look, so a new LookProfile field shows up with no dock change. A
  button opens its file through `EditorInterface`; "Applica le palette ai temi" runs
  `tools/theme_build.gd -- --apply` in a headless child process (`OS.execute` on the editor
  binary) and rescans the filesystem. `tests/test_tuning_dock.tscn` checks the wiring and that
  every look file has a button. The dock sits *under* the Inspector (`DOCK_SLOT_RIGHT_BL`): in
  the Inspector's tab group it hid the Inspector it had just filled. Before every editor save the
  plugin's `_save_external_data()` calls `CardLook.strip_code_driven()` on each look: the editor
  writes every shader default into a look's materials when it is opened and saved, and the
  values `CardUI` sets in code (`CardLook.CODE_DRIVEN_PARAMS`: sizes, cover and badge rects, the
  look's colours, foil, foil motion — only those set on every look's path) must never be stale
  copies there; `test_card_look` fails on one.
- **Two showcases.** `tools/juice_showcase.tscn` holds the HUD pieces; `tools/card_showcase.tscn`
  holds `CardUI` (front, back, table tilt, long title; Flip, Hover, Verdict, Lift buttons),
  `StageDeckPile`, a timeline row, `VuMeter`, `ButtonJuice` (game and lobby styles) and
  `PowerBar`. A tilted card sits in a plain `Control` holder: a `Container` resets the rotation
  and scale of its direct children. `MusicBackground` previews the theme's own background (a
  copy of `bg_mat.tres` wearing `data/look/background_dark.tres`); its `EditorPreview.Driver`
  rebuilds it when either file changes in the inspector.

Adding a previewable component: copy the wiring documented at the top of `EditorPreview.gd`,
add an instance to the showcase and its scene to `tests/test_editor_previews.gd`.

**The verdict is a shape too (2026-10-19, colour-blind players).** Every right/wrong mark of every
mode goes through `CardUI.show_verdict`, so that is where the cue lives: a `VerdictMark`
(`scenes/ui/components/`, `@tool`, Editor Preview) child of `CardSurface` draws a disc with a tick or
a cross with lines (no glyph, no emoji). Its place is the look's `CardLook.verdict_mark_rect` (design
units, zero size = none), its colours the `VerdictMark` theme type (`ok_fill`, `ko_fill`, `glyph`,
`outline`, palette tokens in both themes), its pop the banner's (`_set_banner_pop`, so no juice field
of its own), and `_reset_banners` clears it on a reused card. With its own preview off it draws only
what its owner told it, so it is inert in every scene. `test_card_look` checks tick, cross, placement
and reset; the end-of-match recap rows wear one too.

### Reusable overlay widgets (2026-10-17)

Rows and small widgets that modals and lobby screens used to build node by node in code are
scenes under `godot/scenes/ui/components/`, each a `.tscn` plus a `@tool` script that stays
inert in the editor:

| Widget | Used by | API in short |
| :--- | :--- | :--- |
| `TrackRow` | DeckBuilder, Collection, DeckView | `TrackRow.create(mode)`, `setup(card, …)` resets a recycled row; title and artist in two columns in every mode; `removable` (a LIBRARY row offers "remove from library", shown on hover), `playable` (a VIEW row gets a play button); signals `play_pressed`, `add_pressed`, `remove_pressed`, `year_pressed` (DECK: correct the year), `selected`; a hand-corrected card wears `YearChipFixed` |
| `DecadeChips` (HBox) | DeckBuilder, DeckView, RandomDeckModal | single choice with an ALL chip (`decade_selected`) or `multi_select` (`selection_changed`, `set_all`); `set_counts()` feeds songs per decade for `show_counts` / `disable_empty`; `select()`, `selected()`, `selected_decades()`; static `decades()` and `decade_label()` are the one spelling of a decade |
| `DeckTile` | Collection | `setup(path, title)`, `set_info(sub, decades)`, `set_selected`, `set_active`, `get_mosaic()`; signal `pressed(path)` |
| `PreviewPlayer` (Node) | DeckBuilder, DeckView | `play/stop/toggle(card)`, `playing_changed`; owns music ducking and stops itself on exit |
| `SearchField` (LineEdit) | DeckBuilder, DeckView | `debounce_sec`, `search_changed(text)`, `clear_search()` |
| `SettingRow` | SettingsModal, GameRulesModal | `kind` SLIDER/STEPPER/TOGGLE, range exports, `format` Callable, `modified` dot, `value_changed` |
| `ListRow` | PlayModal LAN rooms, WaitingRoom roster, SinglePlayer bots | `set_title`, `add_leading`, `add_trailing`, `set_main`; the look is the row's `theme_type_variation` |
| `ModeTile` (Button) | SinglePlayerModal | `setup(mode, key, description, max_players)`, `chosen` |
| `PulsePips` | PlayModal search, RemotePauseOverlay | `start/stop`; timing in `JuiceProfile.modals` |
| `GenreIcons` (HBox) | TrackRow, DominantGenre | `show_genre(genre)` (returns the families) / `show_families(families)`: one icon per `GenreCatalog` family, at most two, head first; `icon_size`, `accent`, `keep_space` (an empty slot keeps its width so titles line up); tint = `ink` / `ink_accent` of the `GenreIcons` theme type |
| `DominantGenre` (HBox) | DeckView (sentence), DeckBuilder header (`compact`: the name only) | `show_counts(GenreCatalog.head_counts(cards))`; hidden while no card has a known genre |
| `GenrePicker` (OptionButton) | DeckBuilder library filter | `set_counts(GenreCatalog.family_counts(cards))` → "Tutti i generi" + one entry per family with songs ("Rock · 45", with its icon); `selected_family()`, `family_selected(family)`; look = `GenrePicker` theme type (icon colours, `icon_max_width`, `item_icon` for the open list) |
| `RecapRow` | GameOverPodium ("Brani della partita") | `RecapRow.create()`, `setup(card, outcome, got_it)`: cover (`ArtCache`, a ♪ until it loads), year chip, title and artist, a `VerdictMark` and the outcome text (`LabelSuccess` when somebody got it, `LabelMutedCaption` otherwise); look = `TrackRow` |
| `VerdictMark` (Control) | CardUI, RecapRow | `show_mark(is_right)`, `clear()`, `kind()`: a disc with a tick or a cross drawn from lines; colours of the `VerdictMark` theme type |

A screen instances these and fills them; it does not create `PanelContainer`/`HBoxContainer`
rows itself (`tests/test_overlay_widgets.tscn`). `RuleStepper` was folded into `SettingRow`. The deck
screens build no container in code any more (their budget in that test is zero).

### Match components (2026-10-17)

The three game screens (`GameScene` Classic, `MusicQuizScene`, `MusicabandaScene`) used to carry
their own copies of the pause protocol, the seat row, the clock cache, the card-fit rule and the
host-disconnect handler, and the copies had drifted. They are now child nodes of each scene
(`scenes/ui/components/`, set up in the `.tscn`, reached by unique name). A mode keeps its rules
and its `_server_*` logic and feeds these data; **they never decide a rule**, so the server
authority of §3 is unchanged.

| Component | What it owns | The mode provides |
| :--- | :--- | :--- |
| `PauseSync` | who paused, the request/resume RPCs, the `RemotePauseOverlay`; signal `pause_changed(paused, by_name, is_authority)` | what pausing means (stop the cassette, mute effects) by connecting to the signal |
| `MatchLifecycle` | host lost → `on_exit()`, close the session, tell the player, lobby; `player_left(peer)` forwarded; `open_pause_menu()`, `open_exit_modal()`, `return_to_waiting_room()` | the rules reaction to a player leaving (`_player_left`), and an idempotent `on_exit()` |
| `SeatsRowView` + `SeatModel` | creates, refreshes and removes the `PlayerSeat`s, the compact layout (`compact_from`) and the spacing | one `SeatModel` per player (cards or points, tokens, active, status) built from its state |
| `MatchClock` | the "restyle only on change" cache over `TurnClock`; "PRONTI" while the `TapeDrop` holds | mode, caption and seconds each frame |
| `TapeDrop` | the instant a timed phase starts (clock and music together), host-decided; see "Turn handoff" below | `load_tape` / `hold_clock` per phase, and `consume(delta)` for its clocks |
| `AdaptiveCardRow` | the stepped card scale rule: `min/max/step/padding` exports, `snap_down()`, `fit()` | what fits (it knows its own layout) |
| `MatchRecap` (2026-10-19) | the songs of the match for the podium and its award lines; the per-card stats (`CardStats`) | at each reveal, on every peer: `record(card, results)` (or `record_answers`, `record_own`, `record_buzzer`) |

- **Recap (2026-10-19).** Every mode scene (all six, `test_match_components`) has a `MatchRecap`. The mode
  calls it where a card is revealed on that peer, with who got it: `MatchRecap.result(peer, Kind, seconds)`,
  kinds `RIGHT`, `WRONG`, `STOLE`, `NAMED`. It records only what that peer was already shown, so nothing new
  travels and nothing is ahead of the reveal (Musicabanda's verdict now carries the answered card as
  `"card"`). Classic goes through the variant (`ClassicVariant.record_reveal`, one line in `_broadcast_verdict`),
  so a variant can add its own results. `GameOverPodium.setup` finds it (`MatchRecap.find(tree)`, a group) and
  `take()`s it: one `RecapRow` per song beside the ranking, and up to two award lines under the winner. The
  awards come from the recorded kinds, not from asking the mode: most `STOLE` ("più furti"), the longest run
  of right answers (≥ 3), most `NAMED` (≥ 2), the lowest average `seconds` among right answers (≥ 2, Intro
  Flash records how much the booker heard). Taking empties the recap, so a rematch starts afresh.
- **"ULTIMI BRANI" (2026-10-21).** `MatchRecap.recorded(card, outcome, got_it)` fires on every record and
  `emptied` on `take()`. `RecentSongsPanel` (`scenes/ui/components/`, `@tool`, Editor Preview, juice
  `JuiceProfile.recent_songs`, theme roles `RecentSongs` / `RecentSongsCaption`) listens to it and keeps the
  last `max_rows` songs as `RecapRow`s, newest on top: the empty right side of the table, beside the stage,
  now teaches the songs during the match. It is in `GameScene` (and so every Classic variant),
  `AnswerRoundScene` (3 rows, clear of the `YearRuler`) and `IntroFlashScene`, anchored top-right under the
  seats. Not in *Ordina la Mano* (it records every player's whole hand at once) nor in MusicQuiz /
  Musicabanda (their option cards span the screen). Like the recap it only shows what this peer was shown.
- **"SCOMMESSE" (2026-10-21).** Its mirror on the left of the Classic table: `BetLedgerPanel` with one
  `BetLedgerRow` per bet, in `seq` order (the steal priority), each with a compact `BetToken` (colour and
  order, as on the slot), "tra il 1972 e il 1983" from the years around its slot, and its state: DECIDING,
  CONFIRMED, then at the verdict WON / RIGHT_LATE / MISSED. Up for everybody (the player on turn included)
  from the moment the bets open until the next turn (`HudPresenter._ledger_turn`), even when the window
  closed at once with no bet ("Nessuno ha scommesso"); a quiet line names who passes, has no tokens, is
  thinking or (once closed) did not bet. The panel
  decides nothing: `HudPresenter.update_bet_ledger()` builds the rows from state every peer already has
  (`current_bets`, `betting_confirmed`, `betting_passed`, `peer_tokens`, the verdict's winner and the
  card year from `compose_verdict`), so nothing new travels and nothing shows before the reveal. The winner
  is the verdict's thief, or where bets do not steal (`bets_steal()`, Timeline Condivisa) the first right
  bet on a wrong placement. Rows are kept by bettor, so only a new bet pops in. `test_bet_pass` §8.
- **Per-card stats.** `CardStats` (`data/models/`, a pure store with a `shared()` instance, no autoload) keeps
  `song_key -> {plays, tries, right}` in `user://card_stats.json`. `MatchRecap.record` adds one play per reveal,
  one try per human result (bots and `NAMED` excluded) and one hit per `RIGHT`/`STOLE`; it is written when the
  podium takes the recap and when the scene leaves. The key is artist + title, which a relayed local card has
  as well, so no relay token or file path is ever looked up. `--isolated-settings` keeps it in memory only.
  `tests/test_match_recap.tscn`.

- **Pause.** Any player may pause, only the pauser may resume — and if the pauser leaves the room,
  the authority lifts the pause (`NetworkManager.player_left`), or the table would stay frozen. The RPCs live on `PauseSync`, so
  the node needs the same name and path on every peer, which a scene node guarantees. The host's
  decision uses the RPC sender, not an id the client claims, so a forged resume is refused
  (`tests/test_pause_sync.tscn`, two ENet processes). Pauses caused by a modal (settings, the exit
  dialog) remain each scene's own `OverlayManager` hooks; `PauseSync.announce()` lets the Classic
  scene tell clients when the host's exit dialog pauses the table.
- **Leaving.** One sequence for every mode: `on_exit()` first (once the session is closed the
  scene's `_process` has no peer to ask), then `disconnect_session()`, the message, the lobby.
  `on_exit()` runs twice (here and by the router) and must be safe. `PauseSync.reset()` closes a
  pause overlay silently, which the Quiz and Musicabanda `on_exit()` did not do before.
- **A player leaving the Classic table** (fixed 2026-10-17; it used to be only logged): the host
  takes them out of `peer_order` and out of the betting window (`_client_player_removed` tells every
  peer). If it was their turn mid-play, the turn is void and the next seat plays; if the verdict was
  already on its way it finishes and the continue step lands on the next seat; a table left with one
  player ends the match with the podium. Their timeline stays in the data for the podium.

Adding a mode: a rules script and a scene that picks the components it needs.

### Turn handoff: `TapeDrop` and `TurnStinger` (2026-10-19)

Playtests showed three problems at the start of a turn: players did not notice whose turn it was,
the banner left before it could be read, and the 30 s clock ran while it was on screen. A fourth
one was hidden: the track downloads and decodes only after the clock starts, so a slow network
spent seconds of the turn on silence. The rule that fixes all four is **the clock starts with the
music**, at one instant decided by the host: the *tape drop*.

- **`TapeDrop`** (`scenes/ui/components/TapeDrop.gd`, a child node `%TapeDrop` of every mode
  scene, wired in the `.tscn` to `CassettePlayer` and `PauseSync`) owns that instant. A mode calls
  `tape_drop.load_tape(seconds, url, kind, actor)` on every peer instead of
  `cassette.start_playback` (or `hold_clock(kind, actor)` for a phase whose clock is not the
  cassette, like the MusicQuiz choice), and feeds its own clocks, bots and effect timers with
  `delta = tape_drop.consume(delta)`. While held, the cassette is armed (`arm_playback`: full time
  shown, a new track downloaded paused) and `consume` returns 0.
- **The host drops the tape** when the lead-in is over (reading time + count-in, from
  `StingerJuice.lead_in_seconds(kind)`) **and** every connected player reported the track loaded
  (`AudioDirector.is_stream_ready()`), or `audio_wait_max_seconds` went by. It sends the drop by
  RPC; every peer's cassette starts the clock and the music together. Clients report readiness for
  the cue the host announced (`_client_arm(cue)`), so a late or stale message never drops the wrong
  tape; a client that never hears the drop lets go after the longest legal wait.
- **Kinds.** `TURN` (full reading and count-in), `PHASE` (bets open, guessing: shorter reading),
  `TRACK` (a new track in the same phase: no count-in, only the wait for the download), `NONE`
  (starts at once). A phase that moves on before the drop calls `end_hold()` (Musicabanda: the
  player answered); a phase that starts or stops the armed cassette itself ends the hold too.
- **Early start.** Any click, tap or key (not ESC) of the player the phase belongs to (`actor`), or
  of the only human at the table, asks the host to drop at once (`_server_skip`, checked against
  the RPC sender), once the banner has been up `skip_min_seconds` (a stray click never skips the
  reading). The track still has to be loaded.
- **The rules never ask the UI.** `TurnStinger` and `MatchClock` only listen: the stinger counts
  in on `beat`, says the tape is loading on `waiting_for_tape` and leaves on `dropped`; the clock
  shows "PRONTI" (paused look, full time) while held, and the switch back to the mode's look is its
  pop. Re-triggering a banner can never move a deadline.
- **`TurnStinger` has two tiers.** `ACTOR` (the player the phase belongs to): dimmed table, full
  banner, count-in pips, "CLICCA PER PARTIRE SUBITO". `SPECTATOR` (everybody else): a smaller
  banner above the table, no dimming, and on the drop it flies into the seat of the player whose
  turn it is (`play_turn(is_me, name, sub, seats_row.seat_for(peer))`), where the active seat keeps
  "who" on screen. A banner with no tape behind it leaves after `hold_seconds`.
- **Tests drive time by hand.** `consume(delta)` also advances the hold, so a test calling
  `scene._process(2.0)` moves the lead-in with its clock; a frame already advanced that way is not
  counted again by the node's own `_process` (which runs the hold for Classic, whose clock is the
  cassette). Contract: `tests/test_tape_drop.tscn`; the two-peer half (host decides, client follows,
  the loading barrier, who may start early): `tests/test_tape_drop_network.tscn`.

### Parts of the Classic screen (2026-10-17)

`GameScene.gd` is split into scene-owned parts, child nodes in `GameScene.tscn` that get the scene
in `setup(self)` (`GameScene` has a `class_name` for that). They are **not** reusable widgets: they
read the turn state from the scene and call back into it, so the scene still owns the turn flow,
the RPCs and every rule; a part owns *how* something looks or moves. The server-authority methods
(`_server_*`) and the RPC declarations stay on the scene, so the wire protocol (RPC names and
paths) did not change.

| Part | Owns |
| :--- | :--- |
| `CardDragController` | picking the stage card up, the follow and slot magnetism, the drop, the cancel, picking a placed card up again; `can_drag_stage()` / `can_drag_placed()` |
| `CardFlightAnimator` | every flight of the stage card: `fly_to_slot()`, `fly_back()` (recall), `cancel_return()`; the `top_level` hand-over, `rest_pos()`, `is_flying` |
| `HudPresenter` | what the screen tells the player: the bets list (`update_bet_ledger()` → `BetLedgerPanel`, run from `update_hud()` and `update_action_bar()`), the phase banner, the action bar (visibility, enabled state, tooltips, the "why is it greyed out" reason), the hint, the clock (over `MatchClock`) and what the verdict says about the title/artist claim (`claim_announcement` / `announce_claim`, a spectator stinger when the verdict banner lands); `update_action_bar()` is what the scene calls when the state changes |

| `BettingController` | the betting window, both halves together: `server_place_bet`, `server_move_bet`, `server_withdraw_bet`, `server_pass_bet`, `server_confirm_bet` (the only place that decides a bet is legal, same `_is_remote_client()` guards as before), their `client_*` / `broadcast_*` renderers, the bots' bets, and `server_close_if_done()` which closes the window early |

**RPC entry points stay on the scene.** For the betting RPCs the scene keeps the `@rpc` declaration
and exactly one line that delegates (`_server_place_bet` → `betting.server_place_bet`), so the RPC
names, modes and node paths are what they were and `multiplayer.get_remote_sender_id()` still works.
A betting rule changes in `BettingController`, never in the stub; `test_game_scene_parts` fails if a
stub grows. **Every `_server_*` that takes a `peer_id` checks it with `GameScene._sent_by(peer_id)`**
(the RPC sender, or 0 when the host calls it for itself or a bot): a guest can put any id in an
argument, so without it one guest could bet, withdraw, reveal, skip or CONTINUA in another player's
name (`test_classic_network` sends a forged CONTINUA). Every RPC of the Classic screen is
`"reliable"`, like those of the other modes: a lost verdict or turn start over the internet is a
frozen table, not a glitch. The bet *state* (`current_bets`, `bet_sequence`, `betting_passed`, `betting_confirmed`,
`peer_tokens`) is mirrored on every peer and stays on the scene.

`tests/test_game_scene_parts.tscn` plays a drag, a cancel, a drop, a re-pick and a recall on a real
single-player match, checks the HUD, checks the delegating stubs, and keeps a ceiling on the scene's
line count that only goes down. `tests/test_classic_network.tscn` runs the first turn of a Classic
match between two ENet processes: place, reveal, bet, withdraw, bet again, confirm, verdict.

### Data and settings clean-up (2026-10-17)

- **Decks.** `data/models/DeckManager.gd` is gone (it was one letter from the `DecksManager` autoload and mostly
  forwarded to it). What was real in it — reading a deck JSON — is `Deck.load_json(path)`; discovery, saving and
  deleting are `DecksManager`'s. `SongLibrary` is *not* a duplicate of `DecksManager`: the manager reads and writes
  the library *file*, `SongLibrary` is the in-memory search index (by decade, sorted, balanced draw) the deck
  builder uses. Their only shared code, the song key, is now `Card.make_key(artist, title)`.
- **Settings.** `SettingsManager.apply_settings()` is `apply_audio()` + `apply_display()` + `apply_theme()` +
  `apply_card_skin()` + `apply_language()`. A volume slider calls only `apply_audio()`, the fullscreen toggle
  `apply_display()`, the theme picker `apply_theme()`, the card-look picker `apply_card_skin()`; the full call is for
  start-up and for the settings modal's revert.
- **The retro look is live again, as the Vintage card skin (2026-10-18).** `Card._using_retro`, the two `*_vintage`
  shaders and `RetroWear` paint `data/card_looks/vintage.tres` (moved out of the archive). The
  archived *theme* `themes/_archive/retro.tres`, `BackgroundRenderer`/`TableBackground.tscn` (not instanced by any
  scene) and the `TableBackground` colour items that only they read are what restoring the retro UI theme would
  need, and stay for that.
### Authored animation: the intro and the sway (2026-10-17)

- **`IntroTimeline`** (`data/models/IntroTimeline.gd`, shipped as `data/intro/default.tres`, assigned
  in `IntroScene.tscn`) holds every cue time and every look parameter of the intro, in inspector
  groups: the cues, the head spin-in, the skip prompt, the screen shake, the jaw and the mouth glow,
  the fire, the title, the subtitle. `IntroScene.gd` plays the intro as a function of time,
  `_update_timeline(t, delta)`, and reads all of it from the resource; only the layout of the art
  (head position, pivot, mouth offsets) stays as constants.
- **Scrubbing in the editor.** `IntroScene` is `@tool`. Open `IntroScene.tscn`, turn on
  `preview_enabled` and drag `preview_time` (0-10 s): the head, jaw, fire, title and fade show that
  moment, silently. Turning the preview off, or closing the scene, puts every node the intro drives
  back as the scene saved it. Like every preview it is off in the saved scene and inert until asked.
  (The "skip" hint's final fade-out depends on the previous frame, so it does not show when
  scrubbing straight into the last second.)
- **Not an `AnimationPlayer`.** The intro is made of formulas (a sum of four sines for the shake, the
  jaw chatter, the golden shimmer sweep), not keyframes; baking them into tracks would give an
  artist hundreds of keys nobody can edit, so the formulas stay in code and their numbers are the
  resource. `tests/test_intro_timeline.tscn` replays the intro at 23 moments against
  `tests/golden/intro_timeline.json`: after an *intended* change run it with `-- --update-golden`.
- **`FloatSway`** (`scenes/ui/components/`) is a node that tilts and drifts its parent (or `target`):
  each channel is `offset + amplitude * sin(time * speed + phase)`. The Lobby's logo, subtitle badge,
  sticker and cassette use it instead of a `_process` in `LobbyScene.gd`. In the editor it runs only
  while `preview_enabled` is on, and puts the node back when it is turned off, before a save and on
  close. `tests/test_float_sway.tscn` pins the Lobby numbers to the old formulas.
- The start countdown and the podium pop already read their timings from `JuiceProfile.modals`
  (Phase 1), so Phase 7 left them as they are.

### Juice profile (2026-10-17)

Every animation number (durations, curves, punch and pop scales, flash colours, shakes,
breaths, drag springs, card tilt) lives in **one** Resource, `godot/data/juice/default.tres`
(`JuiceProfile`). Open it in the inspector to retune the game; press the preview buttons of
`tools/juice_showcase.tscn` to see the change without starting a match.

Since 2026-10-19 each top-level field is its own file (`data/juice/hud/seat.tres`,
`data/juice/cards/card.tres`, `buttons.tres`, `modals.tres`, `flight.tres`, `table.tres`,
`powers.tres`, …) referenced by `default.tres`, so an artist opens one short file per domain;
`get_default()` / `resolve()` are unchanged. A new component's juice is saved to its own file
the same way (`screens` — `ScreenJuice`, the background crossfade and the chat dock — was the
first, on 2026-10-20). `test_juice_profile` also fails on a raw `tween_property(node, "prop",
value, <number>)` or `tween_interval(<number>)` anywhere in `scenes/` or `core/`.

**Sizes are `LayoutProfile`** (`data/look/layout.tres`, 2026-10-20): the table card width
(timeline, mystery card, deck pile, open slot), the answer card width (MusicQuiz, Musicabanda)
and the modal width classes (`BaseModal.size_class`). Cards are always 2:3. A component reads
`LayoutProfile.get_default()`; a per-node size export defaults to (0, 0) = the profile, the same
"empty = project default" rule as `juice`. These are base sizes: `AdaptiveCardRow` and the
board zoom still fit cards to the screen.

The players' identity colours are `PlayerColorSet` (`data/look/player_colors.tres`), read by
`NetworkManager.player_color()`; they are theme-independent because every peer derives a
colour from the peer id with the same list. `tests/test_look_profile.tscn` fails on an embedded domain and on an export with
no `##` doc comment (the Inspector tooltip).

**`LookProfile` — the front door** (`data/models/LookProfile.gd`, `data/look/default.tres`,
`docs/LOOK_TUNING_PLAN.md`). One inspector that points at every look and feel file: juice,
card skins, genre icons, both palettes, both themes, both background materials, the intro and
the local clip profile. It copies nothing and the game never loads it (it would pull both
themes into memory); `tests/test_look_profile.tscn` fails if a field stops pointing at the
path the runtime reads. A new tunable file joins it as a new field.

- **Specs** (`data/models/juice/`): `TweenSpec` (duration, transition, easing, delay) is the
  building block; `PunchSpec`, `PopSpec`, `FlashSpec`, `ShakeSpec`, `HoverSpec`, `PulseSpec`
  and `SpringSpec` describe one kind of effect each and hold `TweenSpec`s.
- **Groups**: `JuiceProfile` has one field per component, grouped by use — HUD (`seat`,
  `wallet`, `effects`, `clock`, `banner`, `vu_meter`), Cards (`card`, `power_card`, `slot`),
  `buttons`, `modals` (BaseModal, StartCountdown, GameOverPodium), `flight` (GameScene drag and
  card flights) and `table` (the tilt of cards on a timeline, and the Classic `StageDeckPile`:
  one card per `deck_offsets`/`deck_angles` entry, per-turn mirror and jitter, shading).
  `StageDeckPile` is `@tool` with an Editor Preview on the `DeckPile` node of `GameScene.tscn`.
- **One default, local override.** Each component exports `juice: JuiceProfile` and reads
  `JuiceProfile.resolve(juice)`: empty means the project default. Values are read when an
  animation starts, so an edit shows on the next play.
- **`Juice` helpers** (`core/Juice.gd`, static, works in `@tool` code): `punch`, `pop`, `flash`,
  `shake`, `hover_in/out`, `pulse`, `tween_from/to` and `begin` for bespoke sequences. Every
  tween is registered on a *channel* (by default the animated property) of the node it animates
  and kills the previous tween of that channel, so two effects never fight over one property.
- **`ButtonJuice`** (`scenes/ui/components/`) is the only source of button hover/press
  feedback: a node under the button, or `ButtonJuice.attach(button)` for code-built ones. Its
  `style` picks the GAME or LOBBY look of `JuiceProfile.buttons`.
- **Table feel** is no longer global state: `PlacedCard.calc_*`/`create` take the tilt limit as
  a parameter (default: the profile's `table`), and a `TimelineView` row keeps its own
  `card_rotation_enabled`/`card_rotation_variation`, seeded from the profile.

Adding an effect: a field with its default on the component's group class. Adding a component:
a new group class plus one field on `JuiceProfile`. A `.tres` saved before the field existed
still loads and uses the script default. `tests/test_juice_profile.tscn` fails when a migrated
file declares a juice `const` again, when a spec of the default profile is empty, or when a
scene binds its own button tweens.

## 5. Theme System

The look of the game is governed by the Neo design system, with two theme flavors:
- `godot/themes/neo-dark.tres` (**Neo Dark**, the default): deep indigo arcade synthesizer aesthetic (`#15122A` shell, `#1B1735` cards, `#0B0916` inset wells) with high-contrast glowing accents and crisp light typography (`#F8F3DC`). It is wired into `ProjectSettings > GUI > Theme > Custom` and `ThemeManager.DEFAULT_THEME = "neo-dark"`.
- `godot/themes/neo-light.tres` (**Neo Light**): cream paper look (`#F4EBD6` shell and cards) with solid ink borders and dark typography.
These are the only two entries in `ThemeManager.THEMES` and the only two themes in Settings.
Neo Dark is the main, shipping and default theme verified by `tests/test_theme_system.tscn`,
with Neo Light verified alongside it.

The old themes — `neo.tres` (the original Neo Punk, superseded by `neo-dark.tres`),
`retro.tres` (vintage vinyl sleeve, formerly `classic.tres`) and `neo-cool.tres` — are archived
in `godot/themes/_archive/` (the old neo card look in `data/card_looks/_archive/`). A
`.gdignore` keeps Godot from importing them; the README there explains how to restore one. A
saved `settings.json` naming an archived theme falls back to Neo Dark. The retro *card* is no
longer tied to a theme: it is the Vintage card skin (below).

### The one look that is not a role

A `Theme` carries styleboxes, colours and fonts, but **no material and no shader uniform**.
The **cards** are therefore drawn by shaders rather than by roles. Both the vintage and the neo
looks put a `canvas_item` shader on the card nodes, replacing the front's `CardFace` and the
back's `CardBack` stylebox (the flat pattern texture of the back is gone from `Card.tscn`).

**Card skins (2026-10-18): the look is the player's, not the theme's.**
- **Catalogue.** A card skin (`CardSkin`: `id`, `name_key`, `look`) is listed in `CardSkinCatalog`
  (`data/card_skins/catalog.tres`): `neo` (`data/card_looks/neo.tres`, first, so the default) and `vintage`
  (`data/card_looks/vintage.tres`).
- **Who wears what.** The autoload `core/CardSkins.gd` holds the local skin (`SettingsManager.card_skin`,
  "Aspetto carte" in Settings; an unknown or empty id is the default) and emits `skin_changed`.
  - `CardUI._resolve_look()` takes the node's own `card_look`, otherwise `CardSkins.local_look()`; in the editor it
    takes the catalogue's default.
  - A card repaints on `skin_changed` and on `theme_changed` (the labels' fonts are still theme roles, identical in
    both themes).
  - `ThemeManager` has no card-look map any more, so any skin goes with any theme.
- **Online, each timeline wears its owner's skin.**
  - `_register_player(name, code, card_skin)` sends it, and the host keeps `players[id].card_skin` (resolved
    against its catalogue). The roster carries it to everyone. It is cosmetic, so it reveals nothing about the
    cards.
  - `GameScene` sets `timeline_view.owner_peer = viewing_peer_id` before `set_timeline`.
    `TimelineView._make_card_node` stamps that peer's look (`CardSkins.look_for_peer`) on every card of the row.
  - Everything else wears the viewer's skin: the face-down deck, the stage card, the quiz and band options, the deck
    screens. So do bots, which have no `card_skin`.
- **A change is instant, mid-hand.**
  - `CardSkins.set_local` emits `skin_changed`, and the cards that wear the local skin repaint.
  - It also calls `NetworkManager.share_card_skin`: the host updates its own entry, a guest sends
    `_update_card_skin` (host-checked), and either way `_sync_roster` goes to everyone.
  - `TimelineView` listens to both `skin_changed` and `roster_updated`, and restamps the cards already on its row.
  - Nothing waits for the next hand or the next room.
- **Unlocking** is not built yet (`docs/PROGRESSION_PROPOSALS.md` #33): every skin of the catalogue is available.

### Avatars (2026-10-27)

The players' avatars are sprite stickers of music characters, the twin of the card skins.

- **The data.** `AvatarCatalog` (`data/avatars/catalog.tres`, `AvatarCatalog.get_default()`, which also works
  in the editor) lists `AvatarDef`s: an `id` (saved and sent over the wire, never rename a shipped one), a
  `name_key` and `frames` (the poses, PNGs in `assets/avatars/<id>/`). The first entry is the default. The
  catalogue also says which frame each `AvatarCatalog.Pose` shows: `IDLE` 0 (standing), `TURN` 2 (pointing),
  `CHEER` 1 (jumping), `WIN` 3 (kneeling).
- **Who wears what.** The autoload `core/Avatars.gd` holds the local avatar (`SettingsManager.avatar`, picked in the
  lobby) and emits `avatar_changed`. `Avatars.def_for_peer(id)` gives the roster's `players[id].avatar`, a stable
  unlocked character for a bot (picked by peer id), and the local avatar for a peer the roster does not name.
- **Online.** `_register_player(name, code, card_skin, avatar, version)` sends it, the host resolves it against its
  catalogue, and the roster carries it to everyone. A change goes through `NetworkManager.share_avatar` /
  `_update_avatar` like the card skin. It is cosmetic only.
- **The sticker.** `scenes/ui/components/AvatarSticker` is a `@tool` Control whose sprite is drawn `overflow`
  times its own box, so it pokes out of what it sits on. The tilt and the pose pop are `SeatJuice` ("Avatar
  sticker"). A locked character is tinted with the theme item `AvatarSticker/silhouette` and wears a "?".
- **Where it shows.** `PlayerSeat` (replacing the round initial disc): `_refresh_avatar()` picks the pose from the
  turn and the status, `WON` > on turn > `BET_PLACED` > idle. Compact seats still hide it. The lobby profile
  (`%AvatarButton`) shows the local avatar and opens `AvatarPickerModal`, a grid of `AvatarTile`s. The podium
  (`GameOverPodium._avatar_of`, `AvatarSticker.make`) wears them too: the winner block and the first step kneel,
  the other steps cheer, the rows stand; a name it cannot match to a peer keeps the `AvatarDisc`. The pause
  overlay wears the pauser's whole sticker. The waiting-room roster rows and the bot rows of `SinglePlayerModal`
  show only the face: `AvatarDisc.make_face` / `apply_face` puts `AvatarDef.face_texture()` (the
  `face_region` of the first frame, an `AtlasTexture`) in the disc, clipped by the disc's own stylebox
  (`clip_children`). Reactions: `PlayerSeat.react(pose)` overrides the seat's pose for `SeatJuice.sticker_react_hold`
  (`HudPresenter.react_to_verdict`: right = CHEER, wrong = SAD, theft = thief CHEER + robbed SAD); `SAD` also slumps the
  sticker. `TurnStinger.play_turn` reads the character from the seat it gets (`PlayerSeat.avatar_def()`). The waiting
  room shows an `AvatarBand`; `SeatsRowView.react` drives the answer modes' results (best = WIN, scoring = CHEER, none = SAD)
  and Musicabanda (caster = TURN, answer = CHEER/SAD); the main menu has an `AvatarCameo` (`ScreenJuice` "Lobby cameo"); the
  podium's last place is SAD; the achievement toast reveals an avatar it gives; a bot's character is `Avatars.bot_def(name)`
  (stable per bot name); per-character stats `avatar_matches@<id>` / `avatar_wins@<id>` and `daily_avatar_wins`
  (`Avatars.daily_def()`, the musician of the day) feed the picker and three COLLECTION achievements; chat messages are `ChatLine` scenes; `BetLedgerRow` has the bettor's face. The bet token (`BetToken`) shows the bettor's face on its plate the same way (an `AvatarDisc`
  `%Face`; the slot passes `Avatars.def_for_peer(bet.peer_id)`), and the name and the order "#n" moved to a tag
  just under the token (roles `BetTokenTag` / `BetTokenTagText`, the cream "TU" chip of the seats). Without an
  avatar the plate shows the order, as before; the compact token of the bets list keeps only the order.
- **Unlocks.** `ProgressionConfig.base_avatars` (six free), the other five are `AvatarReward`s on achievements;
  `Progression.is_avatar_unlocked` / `unlocker_of_avatar`. While `enforce_unlocks` is off every avatar is open.
  Not done yet: a saved avatar that later becomes locked is still worn.

Each skin's `CardLook` resource has a `front_material`,
`back_material` and optional `wear_material` are the `ShaderMaterial`s artists tune in the
inspector. A look with a `wear_material` is laid out as the vintage sleeve, any other as the
comic front. The neo card's two accents are colour pickers on the look (`wedge_color` for the corner
wedges of both faces, `banner_color` for the year banner; the year text colour is
`year_style.font_color`): `Card.gd` writes them into each card's own copy of both materials, so
front and back always match. These are the shaders the looks attach:

| Face | Shader | Where it is attached |
| :--- | :--- | :--- |
| retro back | `card_back_vintage.gdshader` | `CardBack` |
| retro front, pass 1 (paper, cover art, the two cover rings, note pip, genre stamp, bands, multi-layer foil) | `card_front_vintage.gdshader`, `overlay_pass = false` (`#include "card_foil_common.gdshaderinc"`) | `CardSurface` |
| retro front, pass 2 (wear) | same shader, `overlay_pass = true` | `RetroWear`, a transparent sibling drawn on top |
| neo front (paper, wedges, cover/LP, banner, outlines, multi-layer foil) | `card_neo.gdshader` (`#include "card_foil_common.gdshaderinc"`) | `CardSurface` |
| neo back | `card_back_neo.gdshader` | `CardBack` |
| hot-stamped foil typography | `card_text_foil.gdshader` (`#include "card_foil_common.gdshaderinc"`) | `YearLabel`, `TitleLabel`, `ArtistLabel` (active when `foil_text > 0`) |

### Multi-Layer Internal Card Shader Foil System (2026-10-19)

Holographic foil effects are built **directly inside the card shaders** (`card_neo.gdshader` and `card_front_vintage.gdshader` via `assets/shaders/card_foil_common.gdshaderinc`), paired with hot-stamped foil typography (`assets/shaders/card_text_foil.gdshader`), and configured by `CardFoilProfile` (`data/models/CardFoilProfile.gd`).

**Where each foil number lives (one knob, one place — 2026-10-20):**
- **Per pattern:** one file per pattern, `data/card_foil/<index>_<name>.tres`, loaded by
  `CardFoilProfile.preset()`. There are no coded presets any more. A `CardLook`'s `foil_presets`
  point at these shared files (the vintage look used to embed copies, which had drifted from
  the code); a look-only variant is a unique entry. `test_card_foil` checks both.
- **Global rhythm:** `JuiceProfile.card` (`data/juice/cards/card.tres`): the foil clock
  (`foil_idle_shimmer_speed`), the light orbit (`foil_light_speed`), drag boost and reactivity.
- **Per card (showcase tryouts):** `CardUI.foil_intensity` / `foil_sparkle` multiply the preset;
  `foil_shimmer_speed` / `foil_light_speed` (`-1` = inherit) replace the juice clock rates. The
  shader's `shimmer_speed` uniform is always the preset's own value, so an override is applied
  once (it used to drive both the clock and the uniform, squaring its effect).

**Why an internal multi-layer shader instead of a flat overlay node:**
1. **True Physical Print Layering (Under Shadows & Outlines)**: Real TCG foil cards (MTG, Pokémon, Yu-Gi-Oh) are printed in physical layers on metallic mylar. By integrating foil directly inside `card_neo.gdshader` and `card_front_vintage.gdshader`, each structural element of the card is foiled at its exact depth *before* upper layers and drop shadows are composited on top:
   - **Layer 1 (`paper_foil`)**: Base cardstock background.
   - **Layer 2 (`wedge_foil`)**: Diagonal Neo Punk wedges / vintage decorative bands — foiled *underneath* the hard drop shadows cast by the year banner and album cover box.
   - **Layer 3 (`banner_foil`)**: Interior fill of the year banner, while its thick black comic-book outline and offset drop shadow remain crisp ink black.
   - **Layer 4 (`art_foil`)**: Album cover art and procedural vinyl record (`placeholder`). On the procedural vinyl LP, the corner box background and center record label shimmer with the holo pattern while the black vinyl disc stays deep glossy black with two opposite **conical anisotropic LP diffraction lobes** and rainbow groove arcs that rotate physically with `card_tilt` and `light_pos`.
   - **Layer 5 (`rim_foil`)**: Raised metallic inner bevel inside the outer black border.
   - **Layer 6 (`over_glint`)**: Pinpoint micro-crystal star glints inside the card silhouette.
2. **Hot-Stamped Foil Typography (`text_foil` via `card_text_foil.gdshader`)**: Secret Rare, Starlight, Etched, Ghost, Gold Star, and Oil Slick cards apply hot-stamped metallic/prismatic foil to `YearLabel`, `TitleLabel`, and `ArtistLabel`. The shader separates the dark glyph outline pass from the bright glyph fill pass so the black text outline remains 100% solid black while the interior of each character gleams with synchronized tilt-reactive foil.
3. **Physical Motion Reactivity**: All foil passes (`CardSurface` and the 3 labels) share synchronized uniforms driven by `CardUI`:
   - `card_tilt`: tabletop lean and flight orientation.
   - `motion_offset`: integrated translation velocity during drags and flights.
   - `light_pos`: cursor tracking on hover, or smooth Lissajous drift when idle.
   - `custom_time`: continuous ambient shimmer.

All motion and physics feel numbers live in `JuiceProfile.card` (`data/juice/default.tres`): `foil_motion_reactivity`, `foil_tilt_reactivity`, `foil_light_follow_speed`, and `foil_idle_shimmer_speed`.

The vintage cover frame (a brick-red ring outside the look's `cover_rect`, a teal one on it, the art
`cover_frame_thickness` inside) is drawn by the front shader since 2026-10-18. It used to be the
`CardCoverFrameOuter`/`Mid` styleboxes of the retro *theme*, which the neo themes switch off, so the
skin lost its frame under them. `Card._sync_front_params` now computes the art and frame rects from
the look alone; the `CoverFrameOuter` nodes and their two theme roles no longer draw anything.

The two retro shaders `#include` `vintage_common.gdshaderinc`, so they share its uniforms and
its helpers: paper colours, the wear map, the grain, and the wear layers (consumed ink, fibres,
spots, cracks, crease, scratches, worn edge). The back needs only **one** pass — it has nothing
on top of it but its own frame and bands — so it mixes the wear in directly; the front needs
**two** because a `canvas_item` shader only affects the node it is assigned to, never its
children. The paper goes under the labels, the cover frames and the bands, and the wear goes
over everything, which is what makes the text and the frames look printed on an aged sheet
rather than pasted on it.

`Card.gd` duplicates the look's materials per card (the authored ones are never written to) and
writes only the uniforms that depend on the card, which every shader groups under
**"Driven by code do not edit"** in the inspector. Colours, wear and every other knob are
values of the authored material and live nowhere else. In the editor the card resolves the same
look (default theme, since autoloads do not run there) and rebuilds itself whenever the look or
one of its materials is edited, so the editor preview and the game run the same code path.
A few details it owns:

- **`paper_seed`** is pushed to the retro back, paper and wear passes and to the neo back, so one
  card wears the same on both sides. It is derived from the card data, which means it differs per
  song but is identical on every peer — the same reason the note pips are seeded.
  On the neo back it only drives the tiny hand-cut wobble of the wedges.
- **`card_size`** is pushed to the back and the front on every resize; the shaders are authored
  in a 500-unit design space and divide by it, so the card renders the same proportions at any
  size.
- **`corner_radius`** (design units, card width = 500) is pushed unchanged to both neo faces, so
  they share one silhouette. The retro pair both read the value from `vintage_common`.
- **`cover_rect`** (the album art, the one thing left legible by taking less wear) is
  recomputed whenever the front resizes or becomes visible.
- **`badge_rect`** is the look's `genre_badge_rect` in pixels while the card's genre names a family
  (`GenreCatalog.head`), zero otherwise: the neo front paints a disc there (`genre_badge_color`, outline and
  shadow like the banner) and `Card.gd` lays the `GenreBadge` TextureRect with the family's icon on it
  (`genre_icon_color`, `genre_icon_inset`). It sits on the bottom-right corner of the cover, astride its frame,
  so the shader paints it after the cover; the vintage sleeve has none. Like the credits it is on the front only,
  so it shows no earlier than the reveal.
- **`draw_stripes`** (default on) draws the bottom-right bands in the retro front's paper pass. It
  exists so there is only ever one set of bands: `RetroCardDecor` is the alternative owner,
  and turning `draw_stripes` off hands them back to the `RetroDecor` role colours.

Each shader owns its own palette through `source_color` uniforms, so restyling a paper means
editing a shader, not a `.tres`. Every card gets its own `ShaderMaterial`: they share one
compiled program via the cached `Shader` resource, but a single shared material would let one
card's `card_size` uniform overwrite another's.

This is the only exception to "the theme decides".

### One palette with the cards (2026-10-16)

The neo card is the reference look, and the UI uses **its** colours — the theme no longer
carries near-duplicates of them:

| Token | Value | Theme literal | Where |
| :--- | :--- | :--- | :--- |
| ink | `#111113` | `Color(0.067, 0.067, 0.075, a)` | every outline, hard shadow, dark text |
| paper | `#F4EBD6` | `Color(0.957, 0.922, 0.839, 1)` | the card, modal shells |
| paper bright | `#FFF9EC` | `Color(1, 0.976, 0.925, 1)` | fields, option buttons, badges |
| paper shade | `#EADFC4` | `Color(0.918, 0.875, 0.769, 1)` | recessed wells, slider tracks |
| cream text | `#FAF2DB` | `Color(0.98, 0.95, 0.86, 1)` | text on purple/pink/dark plates (the card's year text) |
| cyan | `#00D7EB` | `Color(0, 0.843, 0.922, a)` | card wedges, primary buttons, setup accent |
| purple | `#8C46F2` | `Color(0.549, 0.275, 0.949, 1)` | card year banner, pause/info accent |
| yellow | `#FFE600` | `Color(1, 0.9019608, 0, 1)` | commit buttons, selection, moments |
| pink | `#FF2A6D` | `Color(1, 0.16470589, 0.42745098, 1)` | danger, verdict wrong |
| green | `#2DCD5F` | `Color(0.176, 0.804, 0.373, 1)` | verdict right |

`CardLook` (`wedge_color`, `banner_color`) and `NetworkManager.PLAYER_COLORS` use the same
values. `test_theme_system` fails if a retired duplicate (old `#00F0FF` cyan, `#9E4CFF`
purple, the extra creams and greens, `#101010` ink) comes back, or if the card look drifts.

### The card language in the UI

Every surface should look printed by the same press as the cards, without turning into a
card. The card's elements each have one job in the UI:

- **Paper + thick ink outline + hard offset shadow** (no blur): the material of modal shells
  and of every HUD plate (the HUD stays dark, it only takes the outline and the shadow).
- **Corner wedges**: `CornerMarks` (`scenes/ui/CornerMarks.gd`), a Control that draws the
  card's 45° wedges with colour, size and inset from the theme (`CornerMarks`,
  `CornerMarksAlert`, `CornerMarksPause`, `CornerMarksMoment`, `CornerMarksSeat`,
  `CornerMarksGhost`). It is the first child of a `PanelContainer`, so it draws under the
  content. Wedges go on "object" surfaces only: modals, the active seat, the phase banner.
  A wedge colour that is data (a player's) uses `CornerMarksSeat` (white) tinted with
  `self_modulate`.
- **Year banner → plate**: `ModalTitlePlate` (+ `Alert`/`Pause`/`Moment`) and the phase
  banner's title plate — a colour block with ink outline and hard shadow. Text on cyan/yellow
  is ink (`ModalTitle`), on purple/pink cream (`ModalTitleLight`).
- **Cover frame**: `CoverFrame` around any album art outside the card.
- **Vinyl**: only where audio plays or something loads.

Restraint: one accent per surface; wedges are small fixed marks, never a scaled card; buttons
keep their own look; no grain, no texture, no decoration without a job.

**Modal anatomy.** `ModalShell` (paper, 5 px ink, radius 16, 8 px hard shadow) → first child
`CornerMarks` in the family variation → `MarginContainer` → `ModalHeader`
(`scenes/ui/ModalHeader.tscn`: kicker, title plate, optional `ModalClose`; `tone` picks the
family: SETUP cyan for forms and browsers, ALERT pink, PAUSE purple, MOMENT yellow) → body →
footer with the quiet action on the left and the commit action on the right. Height follows the
content. `OverlayManager` tints every modal but the top one, so a stacked modal stands out.
`ModalClose` is a physical 40×40 badge button (3 px ink border, 3 px hard shadow, radius 8)
with a bold SpaceGrotesk `X`, white on normal and lighting up in accent pink on hover (`#FF2A6D`).

**Lobby atmosphere & dynamic background.** `LobbyScene` reacts to `ThemeManager.theme_changed`:
with a `neo-*` theme active (always, now that the other themes are archived), it renders `MusicBackground` (`scenes/ui/MusicBackground.tscn` +
`assets/shaders/background_neo.gdshader`), an animated Mondrian-style composition of 45-degree
colour fields driven in real time by the spectrum analyzer on the audio bus. The material is built
from two files (2026-10-20): `assets/materials/bg_mat.tres` holds the shapes, motion and pattern
shared by both themes, and a `BackgroundColors` (`data/look/background_dark.tres` /
`background_light.tres`, picked by the theme constant `TableBackground/light_material`) holds the
19 values that differ — colours and shading — pushed as uniforms of the same names. The old
per-theme copies (`bg_mat_dark.tres` and an unused `bg_mat_light.tres`) duplicated ~60 shared
parameters and are gone; a rebuilt material matched the old ones on all 244 uniforms. The table
felt behind the waiting room and matches is `assets/materials/table_felt.tres` (it was embedded
in `Main.tscn`). **GPU cost (2026-10-21):** in the game the shader is drawn not on the root
`ColorRect` but on a `ColorRect` inside an internal `SubViewportContainer` / `SubViewport`, sized
`render_shrink` times smaller and redrawn every `redraw_every_frames` frames
(`data/look/background_perf.tres`, `BackgroundPerf`, `LookProfile.background_perf`); a hidden node
stops redrawing. The editor and its preview keep the material on the root node at full size, and
`_shader_target` is the node that wears it. The active config (`resolve_active_config`) is solved in
`vertex()` and reaches `fragment()` as flat varyings, since it depends on uniforms and `TIME` only. For a non-neo theme (only the archived `retro` today) the vintage
`TableBackground` (`scenes/ui/BackgroundRenderer.gd`) is retained. Both background nodes are preserved and toggled at runtime.

### The contract

A Control declares **what it is**, never **how it looks**:

```gdscript
[node name="TradeButton" type="Button" parent="BottomBar/ActionControls"]
theme_type_variation = "ActionTrade"
```

Rules that keep the theme maintainable:

1. **No `theme_override_colors/*`, `theme_override_fonts/*`, `theme_override_font_sizes/*`
   or `theme_override_styles/*` anywhere — and no `add_theme_*_override` in GDScript
   either.** A Control built at runtime is just as easy to hard-wire as one saved in a
   `.tscn`, and it is invisible to a grep of the scenes. Godot's own docs say local
   overrides are "less useful for the visual flair of your UI, especially if you aim for
   consistency".
2. **`theme_override_constants/*` is allowed** — the same docs call local overrides
   "essential for layout nodes", and margins and `separation` are exactly that.
3. **No role may restate a value one of its ancestors already declares.** A role declares
   its delta, not its family. This is what keeps the families from drifting apart.
4. **A variation that the theme does not define is a bug**, not a fallback: the node draws
   the engine default and nobody can see it in review.
5. **A layout node carries no variation.** A `VBoxContainer` has no stylebox and no colour;
   a variation on one is a no-op copied from a neighbour.

`godot/tests/test_theme_system.gd` enforces all five.

### The hierarchy

The theme **redefines the native base types** (`Button`, `Label`, `LineEdit`), so those hold
the family defaults, and variations sit on top of them:

```
Button                      the family's typography and colours: near-black text,
  └─ Action                 Space Grotesk Bold 24, no focus ring, one grey disabled box
       ├─ ActionPrimary       yellow     the main call to action
       ├─ ActionSkip          yellow     pass your turn
       ├─ ActionTrade         pink       spend tokens
       ├─ ActionDanger        pink       destructive confirm
       ├─ ActionSecondary     white      the quiet option
       └─ ActionRecall        white      recall a placed card
```

Godot resolves a theme item through the variation chain and then the control class
(`docs/ARCHITECTURE.md` §5, and *Introduction to GUI skinning* upstream): a variation can
chain onto another variation, which is what makes "declare only your delta" possible. The
six action buttons therefore share one geometry by construction and cannot drift apart.

The palette is Neo Punk's original four button looks, restored 2026-10-13:

| Tone | Meaning | Roles |
| :--- | :--- | :--- |
| **Cyan** `#00D7EB` (the card wedges; was `#00F0FF` until 2026-10-16) | the call to action on a screen | `ActionPrimary`, `ActionDensePrimary` |
| **Yellow** `#FFE600` | the action you commit to | `ActionGo`, `ActionDenseGo` |
| **Pink** `#FF2A6D` | stands out | `ActionAccent` → `ActionDanger`, `ActionTrade`, `ActionAlternate` |
| **White** `#FFFFFF` | quiet | `ActionSecondary`, `ActionRecall` |

The cyan and the yellow are the same semantic — "the button you are meant to press" —
painted two different colours, which is how Neo Punk was designed and how it looked
before the theme was restructured. Restoring it was the owner's call; the cost is that
"primary" is not one colour, so a new button's colour is a choice rather than a rule.

The pink is two levels. `ActionAccent` carries the tone; its children say **which kind of
"stands out"** and declare nothing else:

```
Action
  ├─ ActionPrimary       cyan
  ├─ ActionGo            yellow
  ├─ ActionSecondary     white
  ├─ ActionRecall        white
  ├─ ActionSkip          white
  └─ ActionAccent        the pink — an action that stands out from the main flow
       ├─ ActionDanger      destroys something
       ├─ ActionTrade       costs tokens
       └─ ActionAlternate   another way to play
```

**A role is named after what the element is, never after its consequence.** That is why
"play alone" is `ActionAlternate` and not `ActionDanger`: it wears the same pink, but its
name says what it *is*, and if the artist later recolours danger to a deep crimson, the
single-player button is not dragged along by a word that does not apply to it.

### Two meanings may share a look

`ActionSecondary` and `ActionSkip` are both white because "the quiet option" and
"give up your turn" want the same visual weight. What is not allowed is two
*meanings* for one name, or one name for two meanings.

### One primary per screen

Yellow means "this is the action you are meant to take". A screen with two yellow
buttons has no yellow one. This is why the lobby's *GIOCATORE SINGOLO* is white
and only *MULTIPLAYER* is yellow, and why a repeated action in a long list is
white with yellow marking the rare state rather than the other way round: in the
deck builder sixty `+ AGGIUNGI` buttons are white and the handful already in the
deck are yellow.

A **selection** highlight is not a competing primary — the active tab, the active
filter and the selected row stay yellow on purpose.

### Changing a button's colour

1. **One button only**: change that node's `theme_type_variation` in the scene.
   One line, visible in the diff, moves nothing else. The right answer almost
   always.
2. **One tone, everywhere**: edit the shared stylebox of that tone in `neo-dark.tres` (and its
   counterpart in `neo-light.tres`)
   — yellow `StyleBoxFlat_eivnx`/`icrr1`/`gy0x5`, cyan `nodqj`/`ngdnr`/`m1s5h`,
   pink `accent`/`accent_hover`/`accent_pressed`, white `ttj4i`/`n0imt`/`0hh13`.
   Every button of that tone follows at once, dense variants included.
   A pressed box is always `normal +5/+5/-5/-5` on the content margins — that is
   what makes the button look pushed down, and the test checks all three tones
   agree on it. Neo Punk has four button tones, not three.
3. **One tone on one screen**: do not touch the theme, use road 1.

### Two button sizes, and a closed type ladder

There are exactly **two button sizes** in the theme: **24** standard, and **14** dense
(`ActionDensePrimary`, `ActionDenseSecondary`, `ActionDenseDanger`, one line each because
they inherit the whole look from the tone they vary). A dense button can never drift away
from its standard-sized twin.

Text comes from the closed ladder. A role here says "this size, no opinion about the
colour"; use one when you need a size and nothing else:

| Role | Size | Role | Size |
| :--- | --- | :--- | --- |
| `LabelTiny` | 12 | `LabelLarge` / `LabelBodyLarge` | 18 |
| `LabelCaption` | 13 | `LabelSubheading` / `LabelGold` | 20 |
| `LabelBody` / `LabelSmall` / `LabelMuted` | 14 | `LabelHeading` | 24 |
| `LabelMedium` | 16 | `LabelTitle` | 28 |
| | | `LabelDisplay` | 120 |

Tone labels carry their own size, which is why the ladder exists at all. For a tone at a
ladder size, vary the ladder role and set only the colour — `LabelMutedCaption` and
`LabelDangerCaption` are one line each.

### Role vocabulary

| Family | Base | Roles |
| :--- | :--- | :--- |
| Actions | `Action` → `Button` | `ActionPrimary`, `ActionSkip`, `ActionSecondary`, `ActionRecall` |
| Pink tone | `ActionAccent` → `Action` | `ActionDanger`, `ActionTrade`, `ActionAlternate` |
| Commit action | `Action` | `ActionGo`, `ActionSkip` |
| Dense actions | same tones at 14px | `ActionDensePrimary`, `ActionDenseSecondary`, `ActionDenseDanger` |
| Opponent seats (MusicQuiz) | `Button` | `SeatTile`, `SeatTileActive`, `SeatTileSelected` |
| Classic player badges | `PanelContainer` / `Panel` / `Label` | `PlayerSeat`, `PlayerSeatActive` (white border, tinted with `self_modulate`), `PlayerSeatAvatar`, `PlayerSeatInitial`, `PlayerSeatName`, `PlayerSeatTokens`, `PlayerSeatScore`, `SeatPip`, `SeatPipEmpty`, `SeatStatus`, `SeatStatusListen`, `SeatStatusGuessing`, `SeatStatusAction`, `SeatStatusGood`, `SeatStatusBad`, `SeatStatusText`, `SeatStatusTextLight`, `SeatYouTag`, `SeatYouText`, `SeatTurnTag` |
| Phase banner and clock | `PanelContainer` / `Label` | `PhasePlate`, `PhasePlateCyan`, `PhasePlatePurple`, `PhasePlateKo`, `PhasePlateOk`, `PhaseTitle`, `PhaseTitleLight`, `PhaseTitleCyan`, `PhaseTitlePurple`, `PhaseTitleKo`, `PhaseTitleOk`, `PhaseSubtitle`, `PhaseCountdown`, `ClockDigits`, `ClockDigitsBetting`, `ClockDigitsUrgent`, `ClockDigitsPaused`, `ClockCaption`, `ClockCaptionBetting`, `ClockCaptionUrgent`, `ClockCaptionPaused`, `ActionHint` |
| Timeline slot | `Button` | `SlotButton` |
| Body text | `Label` | `LabelBody`, `LabelBodyLarge`, `LabelSmall`, `LabelMuted`, `LabelSubheading`, `LabelTitle`, `LabelDisplay` |
| Ladder (size, no tone) | `Label` | `LabelTiny` 12, `LabelCaption` 13, `LabelMedium` 16, `LabelHeading` 24 |
| Tone at ladder size | varies a ladder role | `LabelMutedCaption`, `LabelDangerCaption` |
| Tone labels | `Label` | `LabelGold`, `LabelSuccess`, `LabelWarning`, `LabelOnAccent`, `LabelOnGold`, `LabelBanner`, `LabelTurnIndex` |
| HUD labels | `Label` | `LabelHudCyan`, `LabelHudYellow`, `LabelHudYellowSmall`, `LabelHudCream`, `LabelHudPink`, `LabelHudPurpleSmall` |
| Chat and podium | `PanelContainer` / `Label` | `ChatMessageSelf`, `ChatMessagePeer`, `WinnerBlock`, `PodiumWinnerName`, `PodiumStep`, `PodiumStepFirst`, `PodiumStepNumber`, `RankRow`, `RankNumber` |
| Intro and countdown | `Label` | `IntroTitle`, `IntroTitleShimmer`, `CountdownStep`, `CountdownVia` |
| Seats, dock, slot | `Label` | `SeatName`, `SeatScore`, `SeatTokens`, `SeatAvatarInitial`, `SeatTag`, `SeatTagActive`, `SeatTagSelected`, `SlotPlus` |
| Card | `Label` | `CardYear`, `CardTitle`, `CardArtist` |
| Modals | `PanelContainer` / `Panel` / `Label` / `Button` | `ModalShell`, `ModalTitlePlate`, `ModalTitlePlateAlert`, `ModalTitlePlatePause`, `ModalTitlePlateMoment`, `ModalTitle`, `ModalTitleLight`, `ModalKicker`, `ModalSection`, `ModalClose`, `FieldCard`, `FieldLabel`, `FieldHint`, `ChangedDot`, `Chip`, `ChipPause`, `ChipText`, `ChipTextLight`, `PausePip`, `Segment` (toggle: white, yellow when pressed) |
| Browsers | `PanelContainer` / `Label` / `Button` / `Control` / `OptionButton` | `DeckTile`, `DeckTileSelected`, `TabChip`, `TabChipActive`, `YearChip`, `YearChipFixed` (a hand-corrected year), `YearChipText`, `TrackRow`, `TrackRowSelected`, `TrackRemoveButton` (quiet until hovered, pink fill on hover), `OptionDense` (14px dropdown, like `ActionDense*`), `StatChip`, `VinylMark`, `DecadeBar` |
| Card language | `Control` / `PanelContainer` | `CornerMarks`, `CornerMarksAlert`, `CornerMarksPause`, `CornerMarksMoment`, `CornerMarksSeat`, `CornerMarksGhost`, `CornerMarksOk`, `CornerMarksPower`, `PowerCostPlate`, `ScrewMarks`, `CoverFrame` |
| Form controls (base types) | native | `CheckBox` (check and radio icons), `CheckButton` (switch), `OptionButton`, `PopupMenu`, `HSlider`, `HSeparator`, `VScrollBar`, `TextEdit`, `TooltipPanel`/`TooltipLabel` — icons in `assets/textures/ui/*.svg` |
| Device bodies | `PanelContainer` | `Chassis`, `ChassisTerminal`, `ChassisHeader` |
| Recessed | `PanelContainer` | `Well`, `WellDeep`, `Preview`, `SeatAvatar` |
| Small surfaces | `PanelContainer` | `Badge`, `BadgeGold`, `SequenceTag`, `SlotChip`, `PlacedBanner`, `PlacedCard` |
| Banners | `PanelContainer` | `Banner`, `BannerOk`, `BannerKo`, `BannerGold`, `BannerCyan`, `BannerPurple` |
| Card surfaces | `PanelContainer` | `CardFace`, `CardBack`, `CardCover`, `CardTag`, `CardCoverFrameOuter`, `CardCoverFrameMid` |
| Bet token | `Control` + `Label` | type `BetToken` (colours `accent`, `ink`, `neutral`, no base type) and the text roles `BetTokenName`, `BetTokenSeq` (see below) |
| Waiting room | `PanelContainer` / `Label` | `RosterRow`, `RosterRowHost`, `RosterRowReady`, `RosterRowBot`, `RosterName`, `RowPlain` (a `ListRow` with no panel, e.g. the bot rows of the single-player form), `BadgeBot`, `BadgeReady`, `BadgeHost`, `BadgeWaiting`, `BadgeDifficulty`, `BadgeText*` |
| Cassette | `PanelContainer` | `CassetteBody`, `CassetteWindow`, `CassettePlate`, `CassetteSticker`, `TapeBulk`, `TapeReel`, `CardShadow` |
| Inputs | `LineEdit` | `NameField`, `NameFieldGhost` (transparent, for a field printed on a plate) |
| Progress | `ProgressBar` | `ProgressTrack` |
| Scroll | `ScrollContainer` | `ScrollFrame` |

### Interface icons: Lucide, tinted by the button (2026-10-20)

The buttons that carry a symbol (close, play/stop, previous/next, plus/minus, listen, settings,
the arrow or tick at the end of a caption) wear a Lucide icon (https://lucide.dev/icons/, ISC
licence) from `assets/textures/ui/icons/` (licence file next to them): white strokes on a
transparent ground, so the button's theme colours them. A button whose icon never changes has it in
its scene (`icon = ...`, `icon_alignment = 1` for an icon-only button, `2` for one after the
caption); an icon picked at run time is a constant of `UiIcons` (`scenes/ui/UiIcons.gd`). The
colour is the theme's `icon_*_color` of the button's variation: `ActionGo`, `ActionDanger`,
`ModalClose`, `TrackPlayButton`, `TrackRemoveButton` and `TrackAddedButton` declare them, and
`IconPrimary`, `IconDensePrimary`, `IconSecondary` and `IconDenseSecondary` are the same looks as
their `Action*` base plus the icon colours (they exist because the coin on the price buttons is
a coloured icon that a tint would spoil, so `ActionPrimary` and `ActionSecondary` stay untinted).
A new icon button therefore uses one of these variations, never a `theme_override_colors/*`.
Not Lucide, on purpose: the coin (`assets/textures/ui/coin.svg`, the game's own token), the
musical-note pips (a project rule) and the drawn marks (`VerdictMark`). The genre icons
(`assets/icons/genres/`) are Lucide too, with their own import scale and `LICENSES.md`. The procedural gear (`IconGear`) is gone.

### Colours of drawing scripts (2026-10-17)

A script that paints with `_draw()` or tints nodes in code takes its colours from a theme
type of its own, never from a literal and never by asking which theme is active:
`TimelineSlot`, `DashedUnderlay`, `TurnClock`, `VuMeter`, `CassetteArt`
(`profile_*` items), `TableBackground` and `VerdictMark`. These types have no `base_type` (no Control wears
them as a variation); the script reads `get_theme_color(&"item", &"Type")` and redraws on
`NOTIFICATION_THEME_CHANGED`, which fires on every Control when `ThemeManager` swaps the theme.
A difference between neo-dark and neo-light is therefore a different value in the two `.tres`
files — even a non-colour switch, like `TableBackground/constants/light_material`, which picks
the light or dark background material. Both themes must declare the same items, and
`tests/test_theme_colours.tscn` fails on a theme-name check under `scenes/`, on a design
colour literal in a drawing script, or on an item missing from one theme.

### When the colour is data, not design

Some colours are not a finite set the designer picks — they come from a value at runtime.
Two of them are the same colour, the player's, and the pattern is the same for both:

- **The bet token** on a slot someone has bet on (2026-10-20): `BetToken` is a square drawn by
  `assets/shaders/bet_token.gdshader` (signed-distance music objects: vinyl, guitar pick, compact disc,
  speaker cone, snare drum, tambourine; which one, the outline, the sheen and the plate are
  `BetTokenLook`, `data/look/bet_token.tres`, a field of `LookProfile` and so a button of the tuning
  dock; a node may override it; the showcase lines all six up with `preview_shape`); the shader takes the bettor's colour as
  `primary_color` and the plate and the lines (`accent`, `ink`) from the theme type `BetToken`. The
  name and the order of the bet are `Label`s on the plate, which the script keeps on the plate the
  shader draws (same centre and radius, `PLATE_FIT` per shape). It replaced the wide `BetBadge` /
  `BetBadgeTinted` panel ("SFIDA: name #n"), whose roles, stylebox and strings are gone. The size is
  `LayoutProfile.bet_token_size`, the pop-in `SlotJuice.bet_token_pop`. `tests/test_bet_token.tscn`.
- **The avatar disc** (podium, pause overlay, bot rows): `SeatAvatar` is white with a black border,
  tinted the same way. `PlayerSeat` and the lobby profile wear an `AvatarSticker` instead (§5 "Avatars").

The avatar keeps its border and dark text black, because `0 * anything` is `0`. The geometry and
the border remain theme-owned; only the fill is a value. (The token takes the colour as a shader
parameter instead of `modulate`, since its plate must stay cream.)

A bet that carries no colour wears the theme's `BetToken/neutral`.

### Where a player's colour comes from

`NetworkManager.player_color(peer_id)` — **derived, not negotiated**:

```gdscript
PLAYER_COLORS[posmod(peer_id - 1, PLAYER_COLORS.size())]
```

Every machine runs the same arithmetic on the same number, so all peers agree without a
single network message, and a late joiner can compute the colour of players it never saw
join. The palette is Neo Punk's own, with eight entries against `MAX_PLAYERS = 8`, so two
players in the same room never collide; beyond eight they start repeating.

It is a function rather than stored state on purpose. Nothing to synchronise means
nothing to desynchronise, and the badge and the avatar cannot disagree — both call the
same function.

### Adding a role

1. Look for a role that already is what you need. If one exists, you are done.
2. If not, pick the **family base** in the table above and add a variation of it,
   declaring only what differs.
3. Use the theme editor's **Add Preview** to drop the real `.tscn` into it and see the
   screen next to the style you are editing.
4. `godot/tests/test_theme_system.tscn` will tell you if you restated something you
   inherited, or used a name the theme does not define.

### Changing the look

- **Same look, tweaked**: to recolour, edit the colour in the theme's palette
  (`data/palettes/neo-dark.tres`, see "One palette per theme" below) and run
  `tools/theme_build.gd -- --apply`; for shapes, margins and fonts edit `neo-dark.tres` (and
  `neo-light.tres`) in the editor.
- **Different look**: `godot --headless --path godot --script res://tools/theme_build.gd -- --new=my-theme`
  copies a shipped theme and its palette under a new name (it never overwrites); register the name
  in `ThemeManager.THEMES`, edit the palette, `--apply`. (The old `theme_scaffold.gd` is archived in
  `tools/_archive/`: its role list had drifted from the real themes.) To use it from the project
  setting instead, point that at the new `.tres`, or call `ThemeManager.set_theme_by_name()` at
  runtime.

### One palette per theme (2026-10-17)

A theme spells its colours as ~600 `Color(r, g, b, a)` literals, so changing the brand cyan meant
finding every one. `ThemePalette` (`data/models/ThemePalette.gd`, one `.tres` per theme in
`data/palettes/`) names the colours that matter: `ink`, `cyan`, `yellow`, `pink`, `purple`, `cream`,
and the surface and neutral tones each theme uses (31 tokens in `neo-dark`, 28 in `neo-light`; they
cover about 80% of the colour literals). A token is an RGB; each use keeps its own alpha.

- **To recolour:** edit a token in the palette resource, then
  `godot --headless --path godot --script res://tools/theme_build.gd -- --apply`. Every literal that
  wore the old colour is rewritten; nothing else in the theme file changes, so every StyleBox keeps its
  geometry. Without `--apply` the tool only checks and lists what would change (exit 1 if the theme is
  out of date).
- **How it knows what wears the cyan** after you edited it: `data/palettes/<theme>.worn.json` is the
  palette as the theme was last built; a literal is matched against the *worn* colours (within half an
  8-bit step) and rewritten with the *current* ones. The tool maintains the file.
- **Off-palette colours** (about 100 per theme, mostly used once or twice) are left as written and the
  tool lists the most used. Giving one a token is how the tail shrinks; `tests/test_theme_palette.tscn`
  caps their number and only ever lets it go down.
- The first `--apply` snapped 39 literals that were within half an 8-bit step of a token onto it
  (the largest change was 0.0020 of a channel, invisible).

`ThemeManager` is only a runtime swapper — it deliberately holds no palette or StyleBox of
its own, so there is a single source of truth.

### Verifying a theme change

`godot/tools/dev/theme_audit.gd` instantiates every scene and dumps the **resolved** look of
every Control — not what the theme declares, what the node actually draws, and which type in
the chain supplied each item:

```bash
AUDIT_OUT=/tmp/raw.txt AUDIT_OUT_VALUES=/tmp/values.txt \
  godot --headless --path godot res://tools/dev/theme_audit.tscn
```

Diff the values file across a change. A restructuring that moves values up to their
ancestors changes every `@Role` annotation while the look stays identical, so the values file
is the one that answers "did this change what the player sees?".

To **see** it, `godot/tools/dev/ui_render.gd` renders every modal (with the states that need
data), a stacked pair and a real solo Classic match to PNG with the real `Main.tscn`. It needs
a window (not `--headless`):

```bash
UI_RENDER_OUT=/tmp/shots/ UI_RENDER_LOCALE=it \
  godot --path godot --resolution 1920x1080 -s res://tools/dev/ui_render.gd
# UI_RENDER_ONLY=ExitConfirmModal,game_classic  UI_RENDER_SIZE=1280x720
```

### How the theme reaches a Control

Godot resolves a theme item in a fixed order: local overrides → up the tree, each
Control's own `theme` → the **project theme** (`ProjectSettings > GUI > Theme >
Custom`) → the engine default. The project theme is a global fallback, not an
inherited one: it is consulted at any depth, **including inside a `CanvasLayer`**
where a Control has no themed ancestor. The scenes live under `Main/SceneSlot`
and the modals under `Main/OverlayLayer`, both `CanvasLayer`s, so that case is
the normal one here — and it works.

Measured, not assumed: with `ThemeManager` fully disabled, a `Button` under
`Main/OverlayLayer` still resolved the right stylebox and font size. So
`ThemeManager` is **not** what themes the game; it exists only for **runtime
switching** (Settings lets you pick Neo Dark or Neo Light) and stamps the tree
only when asked to. This was documented the other way round until 2026-10-13.

That distinction matters for one more reason. The project setting is stored as a
**`res://` path, not a `uid://`**. A uid only resolves through the editor's
`uid_cache.bin`; when it does not, the editor shows every Control unstyled with an
empty "Theme Type Variation" dropdown **while the running game still looks
correct**, because the game loads the theme by path and stamps it. A path needs
no cache, so the editor and the game cannot disagree.


## 6. Localization (i18n)

The game uses **Godot 4's built-in CSV translation pipeline** with Italian as the
fallback locale; English and Castilian Spanish (`es`) are the added languages.

### Files

| File | Role |
| :--- | :--- |
| `godot/translations/strings.csv` | Source of truth (`keys,it,en,es`, one row per key, RFC-4180 `QUOTE_ALL`). |
| `godot/translations/strings.{it,en,es}.translation` | Imported binary resources (auto-generated by editor, gitignored). |
| `project.godot` | Lists the `.translation` files under `[internationalization]` → `locale/translations`. |
| `godot/core/SettingsManager.gd` | Persists `language` and provides `set_language()` + `country_code()` for iTunes. |
| `godot/scenes/overlays/SettingsModal.tscn` + `.gd` | Language selector (`OptionButton` bound to `SettingsManager.set_language()`). |
| `godot/core/ItunesClient.gd` | Reads `SettingsManager.country_code()` per request (IT→IT, en→US, etc.). |

### Key Conventions

- **Keys**: `SCREAMING_SNAKE_CASE` prefixed by context (`BTN_`, `PHASE_`, `TIP_`, `LABEL_`, `MODAL_`, `MODE_`, `DIFF_`, `FEEDBACK_`, etc.).
- **Format strings**: the key *contains* the placeholder (`"SALTA BRANO (-%d 🪙)"`), code does `tr("KEY") % value`.
- **Multi-line tooltips**: built at runtime with `_tip([...])` from one key per line. **Do not put `\n` in a CSV cell** — the reader does not unescape it.
- **Static text in scenes**: `text = "KEY"` in the `.tscn`. Auto-translate is on by default (`is_auto_translating()` is `true`), so the screen shows the translation while `.text` holds the key.
- **Dynamic text in GDScript**: `tr("KEY")` or `tr("KEY") % args`. For autoloads that are not `Node`-based, use `TranslationServer.translate("KEY")` directly.

### Settings & Runtime

- `SettingsManager.language` defaults to `"it"` (from `ThemeManager.DEFAULT_THEME`).
- `SettingsManager.set_language(lang)` → `TranslationServer.set_locale(lang)` → `save_settings()`.
- Language selector in `SettingsModal` calls `SettingsManager.set_language()`.
- iTunes store front follows the language via `SettingsManager.country_code()`: `it→IT`, `en→US`, `es→ES`, `fr→FR`, `de→DE`, fallback `US`.
- `ItunesClient` calls `SettingsManager.country_code()` at request time; no static cache.

### Import & Build

**After any CSV edit, run the import** so the new keys appear in the packed `.translation` resources:

```bash
godot --headless --path godot --import
```

The import generates `strings.it.translation`, `strings.en.translation` and `strings.es.translation`. To add another language, add a column to the CSV, list the new `.translation` in `project.godot`, and add an entry to the selector in `SettingsModal.gd`. `project.godot` points to those, **not** the CSV. Without the import, new keys fall back to the raw key at runtime.

### Testing

- `tests/test_theme_system.gd` validates that no role restates an ancestor value and no runtime overrides exist.
- `test_chat_and_modals`, `test_opponent_seat`, `test_feedback_layer`, `test_singleplayer_rules`, `test_musicquiz_scene` compare against `tr("KEY")` or the CSV value instead of Italian literals.
- All 15 test suites pass on Godot 4.7.2.

### Still Open

- `NOTIFICATION_TRANSLATION_CHANGED` refresh for dynamic labels when the locale changes at runtime.
- `tests/test_localization.tscn` suite for CSV integrity (no empty cells, no duplicates, locale switch changes output).
- Native English and Spanish review of translations (the `es` column was machine-translated and only checked for keys, placeholders and length).
- Documentation updates: this section, `USER_GUIDE.md` language setting entry.


## 6. Who draws the card in play

The live card has exactly **one** visible rendering at any moment, and two nodes are
capable of drawing it:

| Node | Owner of the card when |
| :--- | :--- |
| `StageArea/MysteryCardSlot/MysteryCard` | listening, in flight, or after a recall |
| `TimelineView`'s `PlacedMysteryCard` | a placement is on the board, during the challenge and during the verdict beat |

`GameScene._sync_mystery_card_visibility()` is the only writer of that choice, and it runs
after every state transition. Two bugs came from having no such rule:

- Both cards were on screen at once. `GameScene` flew the stage card onto the slot while
  `TimelineView` built a face-down card at that same slot, and the verdict revealed the
  stage card, leaving the placeholder face-down on top of it — on a wrong guess it stayed
  there for the rest of the turn, because the row was only rebuilt on the valid branch.
- The stage card lives inside a `CenterContainer`, which re-asserts its children's position,
  rotation and scale on every sort. Those sorts are triggered by unsynchronised UI updates
  (the action bar toggling visibility, the opponent seats rebuilding), so the flush landed
  on a different frame per peer and the card parked on the timeline on one client and
  snapped back to the stage on another. The card now leaves the container for the duration
  of a flight (`_enter_top_level` / `_exit_top_level`, capturing and restoring the global
  position because `top_level` changes the space `position` lives in) and is handed back
  when it lands.

The reveal is reachable two ways — left-click on the face-down card and the `RevealButton`
in the action bar — both funnelling into `_request_reveal()`. The `RevealPointer` and the
stage `GhostDock` were deleted in the 2026-10-15 layout rework: they duplicated the action
bar, and the phase banner now says what to do.

---

## 7. Single Player, Custom Rules & Bot AI Architecture

### Unified Authority Execution Model
`GameScene.gd` uses a unified authority guard:
```gdscript
func _is_server_authority() -> bool:
	return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()
```
This guarantees that in solo mode (or when playing locally with bots), the local game loop acts as the sole authoritative judge without relying on an active network socket or generating Godot `MultiplayerAPI` console warnings.

### Custom Match Rules (`GameRulesModal`)
- Rule properties (timeline length, starting tokens, max tokens, skip/trade costs, anchor cards, listening timer, and fuzzy match tolerance) are defined on `BaseGameMode` / `ClassicGameMode` and managed via `GameRules`.
- `ClassicGameMode.reset_to_defaults()` calls the base reset and then sets only Classic's delta
  (name, 60 s listening timer, 10 s betting window); each Classic-table mode calls it through
  `super` the same way, so the base rules (`verdict_cooldown_seconds`, the round income, power
  prices) reset on every mode. `ClassicGameMode.rule_fields()` lists the listening-timer row
  (15–180 s) and a Classic-table mode adds its rows to `super.rule_fields()`.
- The rules dictionary is serializable (`to_dict()` / `from_dict()`). In multiplayer, the host broadcasts rules to joining peers via `rpc("_sync_custom_rules", ...)`.
- **A mode describes itself (2026-10-17).** No screen asks "is this mode X?": a mode names its
  scene (`scene_path()`), its roster limits (`min_players`, `max_players`, `roster_error()`),
  its rules-modal rows (`uses_classic_rules()`, `target_rule()`, `shows_fuzzy_rule()`,
  `rule_fields()`), its setup summary (`summary_text()`) and its podium score
  (`podium_score_text()`). `GameRules.get_active_mode_type()` looks the key up by identity;
  `GameModeType` values travel over the network, so new modes are only appended.
  `tests/test_match_components.tscn` walks the scene of every registered mode.

### Bot AI System (`BotDifficultyProfile` & `BotPlayer`)
- **Difficulty Resource**: `BotDifficultyProfile` defines 4 levels (`FACILE`, `MEDIO`, `DIFFICILE`, `ESPERTO`). Each profile exports:
  - `placement_accuracy`: Target success probability (40%, 60%, 75%, 90%).
  - `decision_bag_size`: Size of the decision bag (Tetris-style shuffle) ensuring expected distribution over short cycles without harsh PRNG streaks.
  - `max_slot_error`: Max proximity error offset for misses, simulating realistic chronological errors.
  - `challenge_aggressiveness` & `token_safety_reserve`: Propensity to bet on opponent turns.
  - `naming_knowledge`: Probability of attempting a Title/Artist claim.
  - `think_time_min` / `think_time_max`: Deliberate reaction/listening delays shared by all modes: Easy 8–12 s, Medium 7–11 s, Hard 6–10 s, Expert 5–9 s. Classic naming and challenge bets also wait; Musicabanda Hardcore has a separate delayed typing action.
- **Bot Lifecycle**:
  - `BotPlayer` maintains independent decision bags (`placement_bag`, `challenge_bag`, `naming_bag`) that refill and shuffle automatically.
  - In `GameScene`, bot turns are orchestrated server-side by `_handle_bot_active_turn()` and `_evaluate_bot_challenge_bet()`.
  - In multiplayer `WaitingRoomScene`, the host can add bots (peer IDs 100+), choose their difficulty, and remove them. State is synchronized to guests via `NetworkManager.rpc("_sync_roster")`. Both host and clients render bots with `🤖` badges and can trigger card reveals.

---

## 8. In-Game Deck Builder & Global Song Library Architecture

### Global Catalog (`SongLibrary.gd`)
- The in-memory index over `decks/library.json` (the file is `DecksManager`'s): by decade, sorted by year then
  artist, text search, `decade_counts()`, removal (`remove_card`) and the balanced random draw
  (`get_random_balanced_selection(count, decades, exclude)`, round-robin across the chosen decades, skipping the
  song keys in `exclude` when the draw is added to a deck rather than replacing it).
- Adding a song that is already in keeps the fresher metadata, with two exceptions (`SongLibrary._merge`):
  the player's own file beats an iTunes preview of the same song (`Card.outranks`), and a card with
  `year_fixed` keeps its year against any later match.
- In the editor the tracked fixture library is merged in at start (missing tracks only); a release starts empty.

### In-Engine iTunes Client (`ItunesClient.gd`)
- Autoload singleton querying the public Apple Music / iTunes Search and Lookup APIs via Godot's `HTTPRequest`. Every query targets the Italian store (`DEFAULT_COUNTRY = "IT"`, temporary until localization lands — see `docs/ideas/LOCALIZATION.md`).
- Features RegEx query sanitization (removes live/remaster/feature parenthesized text), automatic multi-step query fallbacks, release year extraction, and rate-limiting throttling (350ms between requests) to prevent HTTP 429 blocks.
- **Lookup API support**: `parse_apple_music_link` detects pasted `music.apple.com` artist/album/song links (and bare numeric ids of 6+ digits); `lookup_link` / `lookup_artist_songs` / `lookup_album_songs` / `lookup_song` resolve ids the Search API cannot find by name — some artists (e.g. Prophilax) are absent from the Search index entirely, and only the Lookup API returns their tracks.
- **Artist catalog**: `search_artists` resolves a name to artist ids through song results (the Search API has no `entity=artist` — it rejects the parameter with "Invalid value(s) for key(s): [resultEntity]"); artists whose name contains the query rank first so song-title hits do not surface unrelated artists.
- **Artist-id cache** (`user://itunes_artist_ids.json`): every resolved artist name → id is remembered, so the name works as a plain text query forever after its first resolution.
- Provides asynchronous batch text resolution (`batch_resolve_text_list`) with progress signals (`batch_progress`, `track_resolved(track, current, total)`, `track_failed`, `batch_completed`, `batch_cancelled`). A line is split by the pure `TrackLineParser.parse()` (`data/models/`, shared with the MP3 import's file-name fallback): fields are separated by a spaced dash (or an en dash), so `Jay-Z`, `a-ha` and dashed titles stay whole; a bare `-` is only the fallback.
- `smart_search` always returns typed arrays, early returns included (a caller assigns them into `Array[Dictionary]`).
- `check_preview(url)` asks a preview with a HEAD request (nothing downloaded): `ALIVE`, `DEAD` (a 4xx: the link expired) or `UNKNOWN` (offline — never reported as dead).

### The players' own MP3s (`LocalMusicLibrary.gd`, 2026-10-18)
Phase 1 of `docs/LOCAL_MUSIC_PLAN.md`. The autoload scans a folder on a `Thread` (`scan_folder`, signals
`scan_progress` / `scan_completed(cards, failed)` / `scan_cancelled`, shaped like `ItunesClient.batch_*`) and
reads only the head and the tail of each file. Two pure classes in `data/models/local_music/` do the parsing:
`AudioTagReader` (ID3v2.2/2.3/2.4 and ID3v1: title, artist, year, original year, ISRC, cover) and `Mp3File`
(the frame layout: `probe(head, size, tail)` gives an exact duration from a Xing/VBRI header and a CBR estimate
otherwise; `parse(bytes)` walks and indexes every frame, for the Phase 3 clip cut). A file without tags is named
by `TrackLineParser.from_file_name`. The scan never writes the library: the deck builder adds the cards.

A local card is `source = "local"` with a host-only `local_path` and **no `url`**; its cover is
`ArtCache.store_local_art()` (`localart://<md5>`, kept in the art disk cache). `Card.audio_ref()` is the file or
the url, `Card.can_play()` is false for a missing file, and `Deck.count_playable()` leaves missing files out of
playability. In the deck, adding a local file whose song is there as an iTunes preview swaps it in place in the
same undo step (`DeckDraft.upgrades`); a scan does the same for the open deck's iTunes copies and for its local
cards whose file moved, which is how a moved collection is relinked. `tests/test_local_import.tscn` covers it
with synthesised MP3s (`tests/mp3_fixtures.gd`, shared by the local music suites).

**In a match (Phase 3).** The six mode scenes take their deck from `GameSession.load_match_deck()`, which on the
host passes it through `TrackRelay.begin_match(deck)`: an in-memory copy where every local card is a
`Card.public_copy` (year, artist, title, `url` and `art_url` only) with fresh `relay://<token>` urls for its
clip and its cover. Tokens are 16 random bytes minted per match; the token → file map lives only on the host
and is forgotten when the scene goes back to the lobby or the waiting room (`end_match`), or when the next
match begins. A local card whose file is gone is looked up in the song library by `song_key` (a rescanned
folder) and otherwise left out of the match. So every existing RPC — the url of the turn, the card at the
verdict, the anchor cards, quiz options — carries no path, no tag and no ISRC without any of them changing.

A client's `TrackRelay.fetch(url)` sends `_request(token)` to the host on **ENet channel 3** (match RPCs use
0, so a clip never delays them; the default channel count of `NetworkManager`'s peer already includes it). The
host answers only a peer in `NetworkManager.players`, only for a token of the running match; it cuts the clip
the first time (`ClipPicker.window` with `data/local_music/default_clip.tres`, a `LocalClipProfile`: 30 s around
the middle ± 20 s, or the hand-placed `Card.clip_start_ms`; `Mp3File.cut` copies whole frames one by one, so
no ID3/APE tag, Xing/Info frame or junk survives), keeps it in RAM for the match, and sends it in 64 KB
chunks, **never as a burst**: Steam's relay queues ~512 KB per connection and silently drops reliable messages
beyond that, so the host keeps at most `WINDOW_CHUNKS` (3) chunks of a transfer unacknowledged, and at most
`MAX_PEER_BYTES_IN_FLIGHT` (256 KB) across all transfers to one peer. The client answers every chunk it
accepted with `_ack(token, offset)` (channel 3), which lets the host send the next one. Acks from a peer that
has no such transfer, repeats and offsets never sent are ignored. A client that gives up on a transfer (bad
chunk, no progress) sends `_cancel(token)`, so its unacknowledged chunks stop holding the peer's budget; a
request for a transfer still in flight restarts it from the first byte (a client only asks again after giving
up). The host forgets a peer's transfers when it disconnects (`multiplayer.peer_disconnected`) and all of them
at `end_match`. The first chunk carries the total size and a SHA-256 the client checks. A refusal, a bad chunk or
20 s **without progress** (`FETCH_TIMEOUT_SECONDS`; a slow transfer that keeps advancing is not cut) gives
empty bytes. A cover travels the same way and `ArtCache` keeps it in memory only.
`tests/test_track_relay_window.tscn` covers the window, the per-peer cap, acks, disconnects and the progress
timeout without a network; `tests/test_mp3_clip.tscn` covers the window, the cut and the host side; `tests/test_track_relay.tscn` (two
processes, `MULTI_PROCESS`) the transfer and the anti-spoiler check: the bytes a client receives hold no title,
artist, file name, path or tag marker.

**Choosing the clip (Phase 4).** A deck row of a local card has a clip chip next to the year (`TrackRow`,
`clip_pressed`; it wears the year chip's looks: `YearChip` for automatic, `YearChipFixed` for a clip placed by
hand). It opens `ClipEditModal`: the song length is measured from the file (the scan only estimated it), the
window is a `ClipTimeline` (`scenes/ui/components/`, `@tool` with an Editor Preview, colours of its own
`ClipTimeline` theme type in both themes) that drags in whole seconds and shades the reach of the random offset
(`ClipPicker.reach_ms`); ASCOLTA plays the file from the window start through the modal's own `PreviewPlayer`.
Confirming is one `DeckDraft.set_clip_start()` step (`Card.with_clip_start()`, a copy; -1 = automatic). A
placed clip survives what swaps a card: `DeckDraft._swap_in` (a rescan, a MusicBrainz year) and
`SongLibrary._merge` (a rescan into the library). Saving the deck writes each local card's clip onto the
library's card with `SongLibrary.set_clip_starts()`, bypassing `_merge` so that going back to automatic sticks.

**The year (Phase 2).** `YearResolver` (pure, `data/models/local_music/`) decides, in order: a hand-corrected
year → MusicBrainz on a confident match → the original-release tag (`TDOR`/`TORY`) → the year tag. MusicBrainz
lists every version of a hit (live takes, remasters, compilations) and ranks them alike, so the year is the
**earliest** first release among the answers that are this song: an ISRC lookup when the tags have one, otherwise
a recording search (100 results; live/demo/remix disambiguations and recordings more than 15% off the file's
length are dropped), plus a release-group search for the song's own Single/EP (compilations excluded).
`core/MusicBrainzClient.gd` (autoload) asks: one request every 1.1 s for **every** caller (`reserve_slot` queues
coroutines), an identifying User-Agent, 503s retried with backoff, 404 read as "not found". Answers are cached in
`user://musicbrainz_cache.json` (a "not found" expires after 30 days); `enabled = false` turns off network and
cache, which the tests do. `WebArtistResolver` goes through it too. After a scan, `_on_scan_finished` applies the
cached years at once and the deck builder runs `LocalMusicLibrary.check_years(cards)` as a second stage
(progress, cancel; it stops at the first network failure); `years_checked(updated, unreachable, cancelled)`
puts the changed cards in the library, the listed files and the open deck's local cards (one undo step).
`tests/test_year_resolver.tscn` reads saved real answers from `tests/fixtures/musicbrainz/`; no test touches the
network.

**The genre (2026-10-18).** `Card.genre` is song data, saved as the optional `genre`
key and left out when empty, so a deck written before it stays byte-identical. It travels with `public_copy`
(a client only gets a card at the verdict). An iTunes card takes `primaryGenreName` as it is ("Rock",
"Hip-Hop/Rap"; `ItunesClient.map_results` / `resolve_single_track`). Decks written before that are filled by the
dev tool `tools/dev/genre_backfill.gd` (one artist search per artist, matched by preview URL, then title; local cards
are skipped; a backup goes to `decks/_genre_backup/`). A local card takes the **most voted**
MusicBrainz genre, lowercase as MusicBrainz names it ("progressive rock"): `YearResolver.from_recordings` now
also returns the matched recording's id, `GenreResolver.recording_of` picks the ISRC one, then the searched one
(a match found only through a release group gives no genre), and `find_year` spends one more request on
`recording/<id>?inc=genres+artist-credits` (the ISRC endpoint does not take `inc=genres`).
`GenreResolver.from_recording` (pure, `data/models/local_music/`) takes the recording's own top-voted genre,
otherwise the votes of its credited artists summed; on a tie the first listed wins. The answer and the cache
entry carry `"genre"`; a cache entry with a year but no `"genre"` key predates genres and is asked again.
`LocalMusicLibrary.with_musicbrainz` applies year and genre together (a hand-corrected year stays, the genre
still comes). A known genre survives what swaps a card: `SongLibrary._merge` and `DeckDraft._swap_in` keep it
when the newer card has none. The ID3 `TCON` frame is not read. `tests/test_song_genre.tscn`, on a saved real
recording lookup.

**Covers from the Cover Art Archive (2026-10-18).** A local file with no embedded cover (`APIC`) gets one at the
year check, at no extra MusicBrainz request:
- **Lookup.** The genre lookup is `recording/<id>?inc=genres+artist-credits+releases+release-groups`, and the pure
  `CoverResolver.group_of_recording` (`data/models/local_music/`) picks the release group to show.
  - It never picks a compilation, live or remix record while another is listed; then an official release; then an
    Album over a Single over an EP; then the earliest.
  - Bohemian Rhapsody gets *A Night at the Opera*, not the single or *Greatest Hits*.
  - Without a recording, the group of the release-group search that dated the song is used
    (`YearResolver.from_release_groups` returns `"group"`; `CoverResolver.group_of_answers`).
- **Cache.** `find_year` returns `"cover_group"`, and the cache entry keeps it. `cached_year(..., want_cover)`
  treats an entry without that key as never asked, but only for a card with no cover, so the rest of the library
  is not asked again.
- **Download.** `MusicBrainzClient.fetch_cover(group)` gets `https://coverartarchive.org/release-group/<id>/front-250`.
  This is another host with no 1 request/s limit; the redirects to archive.org are followed, and a 404 or offline
  gives empty bytes.
- **Storage.** `LocalMusicLibrary.with_fetched_cover` keeps the bytes with `ArtCache.store_local_art`, so the cover
  is a `localart://<md5>` like an embedded one. It travels at the verdict through `TrackRelay` like any local cover:
  no MBID and no URL reaches a peer.
- **Precedence.** A cover the card has (the file's own) is never replaced (`CoverResolver.apply`).
  `CoverResolver.keep_cover` makes `SongLibrary._merge` and `DeckDraft._swap_in` keep a fetched cover when a rescan
  brings the card back without one. Only a `localart://` cover is carried: an iTunes art URL on a local card would
  not reach the peers.
- `tests/test_cover_resolver.tscn`, on a saved real lookup with 25 releases.

**Genre families and their icons (2026-10-18).** The genre is free text from two sources, so the UI never
shows it raw: `GenreCatalog` (`data/models/`, pure static) folds it into one of 20 **families** (`FAMILIES`:
rock, metal, punk, pop, hiphop, electronic, disco, jazz, soul, classical, country, folk, reggae, latin, world,
soundtrack, children, holiday, comedy, modern). It lowercases the text, turns punctuation into spaces and
matches the longest known phrase first (`FAMILY_WORDS`, Italian and English store names and MusicBrainz names);
the weak words (`indie`, `alternative`, `vocal`, …) count only when nothing else matched. A **hybrid** shows
two icons (`MAX_FAMILIES`), the head first: in English the last word is the head ("jazz rap" is hip hop, then
jazz), the occasion families (`PRIORITY`: modern, holiday, children, soundtrack, comedy) lead anything, and
`HYBRIDS` names the ones whose words would mislead ("synthpop" = pop + electronic, "reggaeton" = modern +
latin). **modern** is the owner's family for the newest sounds (trap, drill, hyperpop, phonk, reggaeton, …):
its icon is the poop. `head(genre)` is the family a card counts under; `head_counts(cards)` and `dominant()`
give a deck's dominant family (a tie goes to the family met first); `family_counts(cards)` and
`has_family(genre, family)` count and test every family of a genre, head or not, for the deck builder's genre
filter (`SongLibrary.search_cards(query, decade, family)`; "jazz rap" is found under hip hop and jazz).
`Card.search_text` holds the genre too, so a text filter finds "rock". The icons are white Lucide SVGs (ISC) in
`assets/icons/genres/`, one style (2 px outlines on the 24 px grid, imported at `svg/scale=5.333` so they stay
sharp when drawn larger; which Lucide icon and why in its `LICENSES.md`), mapped in `data/genres/default.tres` (a `GenreIconSet`) and tinted by
whoever draws them. `tests/test_genre_catalog.tscn` covers the folding, the order, the dominant family, the
filter and its `GenrePicker`, and that every family has an icon and a name (`GENRE_*` keys).

**Recognised files are locked; the others the player describes (owner's rule, 2026-10-18).** A local card whose
year came from MusicBrainz (`year_source == "musicbrainz"`) cannot be changed at all: `Card.year_editable()` is
false, so even its year chip ignores clicks. Every other local card is `Card.info_editable()`: its year chip, in
the library, the I MIEI FILE list and the deck, opens `TrackInfoModal` (title, artist, and the year with the
year correction's `YearPicker`). Confirming builds `Card.with_info()` — `year_source = "user"`, `year_fixed`, so
neither MusicBrainz nor a merge overwrites it — and, since the title and artist are the song's key, the new card
*replaces* the old one: `DeckDraft.replace_card()` (one undo step; refused when the deck already holds that
song) and `SongLibrary.replace_card()` (the old entry leaves). A rescan reads the old tags again, so
`LocalMusicLibrary._on_scan_finished` gives every file found in `SongLibrary.described_files()` (by path) the
player's description back. iTunes cards keep the plain year correction (`YearEditModal`).

**Editions: not split yet (owner's decision, 2026-10-18).** The plan's Phase 5 — a commercial export with no
iTunes code or data in the `.pck`, and a private one with it — is postponed to much later. Today there is one
export preset and every build has both sources: `ItunesClient` is still an autoload, and the CERCA and INCOLLA
TESTO tabs and VERIFICA AUDIO are always there. Whoever does the split starts from Phase 5 of
`docs/LOCAL_MUSIC_PLAN.md`; outside the tests only `DeckBuilderModal.gd` calls `ItunesClient`, and only
`ItunesClient` uses `WebArtistResolver`.

### The deck being edited (`DeckDraft`, 2026-10-18)
`data/models/DeckDraft.gd` is the deck in the builder: its cards, the duplicate check (`Card.song_key`), the
year/decade statistics, undo/redo and the unsaved-changes check against the last load or save. It is pure data —
the builder renders it and calls it. Every edit is **one undo step** however many cards it touches (a whole search
result, a random fill, a merge from another deck, a preview refresh); a step is a snapshot of the card list, which
works because cards are never mutated in place: correcting a year swaps in `Card.with_year()` (a copy with
`year_fixed`). The history keeps `MAX_UNDO` (100) steps. `tests/test_deck_draft.tscn` covers it.

### Deck Builder Modal (`DeckBuilderModal.gd`)
- Four left-panel tabs: **LIBRERIA GLOBALE** (filter, `DecadeChips`, "+ AGGIUNGI TUTTI (n)", rows that can also
  leave the library), **I MIEI FILE** (folder dialog, scan progress, the files found, then the MusicBrainz year check;
  badges for a missing file or a missing year; the year chip of a file MusicBrainz did not recognise opens
  `TrackInfoModal`, a local deck row's clip chip opens `ClipEditModal`), **CERCA** (smart search: one query runs both sources. A query that is exactly an artist name,
  or a cached one, brings that artist's full Lookup catalog first, then the Search API track matches, deduplicated
  by URL; pasted Apple Music links and bare ids resolve through the Lookup API; the web resolver lives in the scene,
  not in code), **INCOLLA TESTO** (batch import; the lines it could not match are listed with a CERCA shortcut and
  stay in the box to retry).
- Every row shows the icons of its genre (`TrackRow` → `GenreIcons`); the deck header names the dominant genre
  next to the count (`DominantGenre`, compact, fed by `DeckDraft.stats().genres`). The library tab filters by
  genre next to its search field (`GenrePicker`, the families of the whole library with their song counts;
  it combines with the text and the decade).
- The deck panel: count with **INDIETRO / AVANTI** (undo/redo, also Ctrl+Z / Ctrl+Y when no text field has focus
  and no modal is above), playability bar, decade histogram, a deck search and a sort (`ADDED`, `YEAR`, `ARTIST`,
  `TITLE` — the list is sorted, the saved deck keeps its order), a status line for the last action, and
  **CASUALE…** (`RandomDeckModal`), **DA UN MAZZO ▼** (adds another deck's songs), **VERIFICA AUDIO** (checks every
  preview; expired ones are looked up again and swapped in one undo step, the rest are badged) and **SVUOTA**.
- A deck row's year chip opens `YearEditModal` (the answer rounds' `YearPicker`); a reissue whose title says
  Live/Remastered/… (`Card.version_tag()`) and whose year was not corrected carries a warning badge. On save the
  corrected cards are also written to the library.
- Losing work always asks through `ConfirmModal`: emptying the deck, removing a song from the library, closing with
  unsaved changes (header ×, ANNULLA, ESC). A click beside the panel does nothing (`close_on_backdrop = false`).
- All three lists use `VirtualList`; deck changes repaint once per frame (`_queue_deck_ui`).

### `ConfirmModal`, `RandomDeckModal`, `YearEditModal`
- `ConfirmModal.ask(title, body, confirm_label, on_confirm, destructive = true)`: cancel is the button, ESC or the
  backdrop; `destructive` paints the confirm button pink and the header as an alert.
- `RandomDeckModal.open(deck_keys, on_generated)`: size (25…300), decades (`DecadeChips` multi-select with the
  library's counts), replace or add; `generated(cards, replace)`.
- `YearEditModal.edit(card, on_chosen)`: `year_chosen(card, year)`.

### Deck view (`DeckViewModal.gd`)
A `VirtualList` of selectable, playable `TrackRow`s; `DecadeChips` with each decade's count (empty decades
disabled); the card preview, its text and the listen button; the dominant genre (`DominantGenre`, its icon and
"Genere dominante: Rock (45 carte)") above a statistics line (year span, artists, the most frequent artist, cards
without audio). Each row shows its genre's icons. Up/Down move the selection, Space/Enter play or stop it.

### Collection (`CollectionModal.gd`)
Deck tiles are `DeckTile` scenes. **ELIMINA** asks first. **DUPLICA** saves "<name> (copia)"; **ESPORTA** copies
the deck's JSON to the clipboard and **IMPORTA** saves the deck JSON on the clipboard as a new deck
(`DecksManager.import_deck_text`, refused when it holds no song).

### Custom Deck Persistence (`DecksManager.gd`, `Deck.load_json`)
- Discovery: `get_available_deck_paths()` (each deck's own name) and `_fast()` (file names, no parsing) walk the
  `decks/` folder once (`_deck_files`); a title clash gets a numbered suffix.
- `deck_slug()` + `new_deck_file_name()` are the only place a deck name becomes a file name, and a **new** deck
  never takes an existing file ("rock.json", "rock_2.json"…); an edited deck keeps its file. `save_new_deck`,
  `duplicate_deck`, `import_deck_text` build on them.
- `delete_deck` only deletes files of the decks folder, never `library.json` (`ERR_UNAUTHORIZED` otherwise).
- `Deck.from_json_text(text, fallback_name)` parses the structured, Italian-key or plain-array shapes (null for
  text that is not a deck); `Deck.load_json` reads a file through it and never returns null.
- Immediate cross-mode availability: custom decks are automatically loaded by `CollectionModal`, `SinglePlayerModal`, and `WaitingRoomScene`.

### Deck Playability Thresholds & Capacity (`Deck.gd`)
- Playability calibration: minimum **25 cards per player** (`CARDS_PER_PLAYER = 25`, `MIN_PLAYABLE_CARDS = 25`, max table cap `MAX_PLAYERS_CAP = 8`).
- **Playable cards (2026-10-19).** Every count above is of `Deck.is_playable_card`: a year above 0
  and, for a local card, its file still there. `GameSession.load_match_deck` deals exactly those,
  so a card with no year (a local MP3 neither its tags nor MusicBrainz dated) never enters a
  match; the deck builder badges it `!` (`DB_WARN_NO_YEAR`) and the year chip fixes it.
- **Under Construction State**: Any deck with `< 25` cards is marked `[IN COSTRUZIONE]` (`is_under_construction() == true`) and cannot be selected for match play.
- **Player Capacity Scaling**:
  - `get_max_players_supported() -> int`: Returns `mini(8, card_count / 25)`.
  - `is_playable_for_players(player_count: int) -> bool`: Checks if `card_count >= player_count * 25`.
- **Balanced random decks**: `RandomDeckModal` offers 25, 50, 100, 150, 200 and 300 cards, any set of decades, and
  replace or add (see above).
- **Universal Deck Modification / Deletion**:
  - All decks, including official Megamix decks and custom user decks, can be edited and modified via `DeckBuilderModal` and saved or deleted via `DecksManager`.

### Advisory Balance Warnings (`DeckBuilderModal.gd`)
- The deck builder never blocks a card by year or decade: the only hard rule is exact-duplicate detection (`DeckDraft.has`, on `Card.song_key`). Balance feedback is advisory so the player stays in charge.
- `_get_track_warning_text()` badges a library track with a `!` (theme variation `LabelWarning`, amber) when the deck already holds `WARN_SAME_YEAR_CARDS` (3) cards of the same year, when the track's decade reaches `WARN_DECADE_SHARE` (40%) of a deck with at least `WARN_MIN_DECK_CARDS` (10) cards, or when its title is a reissue (`Card.version_tag()`). Deck rows badge an unchecked reissue and a preview the audio check found gone (`_deck_row_warning`). The badge tooltip explains the reason; the add button stays enabled.
- `_get_deck_warning_text()` summarizes over-represented decades in `DecadeWarningLabel`, above the deck list; `DeckDraft.stats()` is the shared year/decade histogram behind both (it also counts the genre families for the header).
- `LabelWarning` is a role of both shipped themes (a new theme made with `theme_build.gd --new` inherits it).
- **Difficulty from play (2026-10-19).** `_card_warnings()` (shared by library and deck rows) also badges a card
  `CardStats` calls too hard: played at least `WARN_HARD_MIN_PLAYS` (5) times and right less than
  `WARN_HARD_RATE` (20%) of the answers (`DB_WARN_TOO_HARD`). Every `TrackRow` shows `CardStats.difficulty()` as
  one to three ♪ pips in its `DifficultyLabel` (`LabelMutedCaption`, tooltip `DB_ROW_DIFFICULTY_TIP`), from
  `MIN_TRIES_RATED` (3) answers on: right ≥ 60% is 1 pip, under 30% is 3.

## 9. MusicQuiz

`GameRules` registers `MusicQuizGameMode` alongside Classic. `SceneRouter.AppScene.GAME`
selects `MusicQuizScene.tscn` for MusicQuiz and the existing `GameScene.tscn` for Classic.
Keeping the orchestrators separate avoids mixing chronological placement and quiz phases.
The new scene reuses `CardUI`, `CassettePlayer`, `ChatBox`, settings, exit confirmation,
and the podium. Quiz text uses existing light HUD/banner roles; the scoped
`MusicQuizChoice`, `MusicQuizChoiceSelected` and `MusicQuizContinue` roles inherit
Action geometry and add light outlined lettering/selection. No inline design
overrides are added. Truncated card titles have full metadata tooltips.

MusicQuiz uses Classic's screen grammar: `Chassis` top HUD with `TurnClock`
(SCELTA / RISPOSTA / PROSSIMO), a row of `PlayerSeat` (pips = score / target, tokens
hidden, "N PUNTI" above a 20-point target), one `PhaseBanner` as the only text feedback,
cassette bottom-left and chat bottom-right. During proposing the chooser gets "▶"
(private preview, "■" stops it) and "SCEGLI" under each card; clicking a card only
previews, so the choice is always explicit. Guessers get "È QUESTA!" (or click the card);
`_client_answered(peer, sequence)` tells everyone who answered without revealing what.
The reveal dims the other cards, lifts the chosen one and puts "NAME ✓/✗" tags under
the cards each player voted. Preview RPCs validate sender, phase, index and turn,
and send a URL only to that chooser. Switching phases stops/replaces the preview.
The centered timer is anchored to the middle half of its layout container and
uses a local-to-scene shader material (musicquiz_timer.gdshader): neon grooves,
travelling highlights and pink urgency in the final quarter. Scene-driven shader
time freezes on host pause; disabling CRT disables the shader's motion effects.

`MusicQuizGameMode` owns configurable rules (2–5 options, 5–120 seconds, the scoring awards,
and 1–100 points to win via the shared `timeline_length` key). No anchors or bets apply to
this mode. At least two participants, including bots, are required.

**Scoring: Dixit's storyteller rule (2026-10-19, `docs/GAME_AUDIT.md` §3.2).**
`resolve_musicquiz_guesses` returns an `outcome` (`OUTCOME_SOME/ALL/NONE/DUEL_RIGHT/DUEL_WRONG`):
- two or more guessers, some but not all right: the chooser and each right guesser get
  `points_storyteller_hit` (3), the wrong ones 0;
- all right or none right: the chooser 0, each guesser who answered `points_all_or_none` (2);
  a guesser who did not answer gets nothing, so idling never pays;
- one guesser (a table of two) has no middle ground, so the rule is symmetric: right pays the
  guesser `points_all_or_none`, wrong (or silent) pays the chooser the same;
- speed bonus: `MusicQuizMatch.submit_guess` records the guesser in `fast_peers` when the host's
  own shared clock says the answer came inside the first half (`is_fast_answer`,
  `SPEED_BONUS_SHARE`); a right one gets `speed_bonus_points` (1, 0 = off) and is listed in
  the result's `fast`. No client timestamp is ever read.
- tokens follow the same split (`tokens_storyteller_hit` 2, `tokens_all_or_none` 1) in
  `tokens_awarded`; the round income by place is unchanged.
- *Raddoppio* doubles a right answer's award; anything else becomes
  `-right_answer_points(guessers)` (3, or 2 in a duel), the all-or-none consolation included.
The reveal seat chip says "+N VELOCE!" for a fast right guesser and "SBAGLIATO +2" for a wrong
one paid by the all-or-none rule; the banner line is picked by `outcome`.

**Keyboard play (`docs/GAME_AUDIT.md` §4.2).** `MusicQuizScene._input`: 1–5 is a click on that
card (preview for the chooser, answer for a guesser), Enter picks the previewed card or presses
CONTINUA. The answer screens read keys in `_input`, not `_unhandled_input`, so a button the mouse
left focused cannot swallow Enter or the arrows; the shared static `AnswerKeys`
(`scenes/ui/components/`) refuses every shortcut while a modal or the chat is open or a
`LineEdit`/`TextEdit` has the focus, and never treats ESC as a shortcut.

`MusicQuizMatch` is authority-only, stateless with respect to rendering and networking.
It validates phase, turn sequence, roster, index bounds and one immutable answer per
opponent; resolution can award points only once. It reports all simultaneous winners.
Its public projection includes title, artist, year and artwork for all alternatives,
without audio URLs, chosen index or guesses. The guessing RPC sends only the chosen
stream URL. Reveal sends the full answer, submitted guesses, awards and updated scores.
Choice/guess RPCs derive the sender from `get_remote_sender_id()`, never a client argument.

The authority waits for every human scene's readiness acknowledgement before starting.
It runs proposing, guessing and results deadlines in `_process`: the chooser has the
configured response duration too, after which a random option is selected; opponents'
phase resolves at its deadline or when everyone has answered. Host or chooser can
continue from results, with a 60-second fallback. Local audio pause does not extend the
deadline. Host modal overlays pause the match globally; guest overlays do not pause it.
All alternatives are discarded per turn, and the full deck reshuffles on exhaustion.
Bots choose randomly and use an independent balanced recognition bag based on difficulty.
Results retain all winners at the target, and the podium uses points instead of cards.
Only the host can start a rematch. A leaving player is removed from eligible guessers;
if fewer than two remain, the current scores produce a final podium.
A chooser leaving before results cancels the pending turn and starts a new proposal.

MusicQuiz shares MusicabandaFeedback for staggered card entrances, control pulses,
localized expanding verdict outlines and score pops. Acceptance only plays a
neutral submission cue; green/red correctness feedback waits for official reveal.
Each peer highlights its own submitted card, or the proposed card for the chooser.
Awards remain the existing Quiz values, including zero; no new penalties.

See `docs/done/QUIZMODE.md` for the implementation record and verification commands.

## 10. Musicabanda and Hardcore

`MusicabandaGameMode` and `MusicabandaHardcoreGameMode` are registered separately;
GAME routes both to `MusicabandaScene`. `MusicabandaMatch` owns the authoritative
round/seat order, scores, tokens, deadlines, answer, effect clocks and private draft.
Each seat receives one 30-second listening turn per round, for three rounds.
Songs and skips keep the same deadline; a skip also takes `skip_seconds` (3, rules row 0-10) off
it, since the verdict after it does not run the clock. When the deadline passes the host reveals
the open question as a skip by nobody (`_client_skipped` with skipper 0, banner `PB_TIMEOUT`) and
`_turn_ends_after_verdict` hands the turn on after the verdict, instead of another question.
Tokens reset to 10/cap 10 every round. The podium ranks only the players still in `state.peers`.
Normal mode projects six face-up alternatives; Hardcore excludes all candidate
metadata. All actions validate sender, role, phase and turn/question IDs.

**The clock waits for the audio (2026-10-19, GAME_AUDIT §2.5).** The host deals each question one
ahead (`_next_deal`), and `_client_question` carries the next track's url: every peer prefetches it
with `AudioDirector.prefetch_next` once the current track is loaded, so the next question usually
starts from the cache. A question for a human on turn with a real url is dealt with
`wait_for_audio`: `MusicabandaMatch.audio_ready` is false, the turn clock, effects, cooldowns,
answers and powers hold on every peer (`audio_waiting`, clock caption CARICAMENTO), and the player
on turn reports through `AudioDirector.notify_when_loaded` → `_server_audio(turn, question, ok)`.
The host's `report_audio` starts the clock (`_client_audio_ready` broadcasts the remaining seconds
and resyncs the cassette's countdown) or, on a failed load, deals another question. A track that
does not start within `AUDIO_WAIT_SECONDS` (10 s) is dropped the same way; after
`AUDIO_MISSES_PER_TURN` (2) dropped tracks in one turn the turn stops waiting, so a dead network
cannot freeze the match. Bots on turn and empty urls (the headless tests) never wait. Dropped
tracks cost no time and no tokens.

Normal answers score +1 or -1; both outcomes discard the question. Hardcore exposes
no fields until INDOVINA. The server pauses the listening deadline and audio for a
20-second response window, evaluates submission/latest draft at expiry via Classic's
FuzzyMatcher, awards +1 for one match, +3 for both, -1 for neither, then draws the next
track after a 0.6-second VERDICT beat. That beat freezes listening/effect clocks
and rejects additional actions while preserving the selected controls for feedback.
Drafts are private and bounded to 128 characters per field. No retries, theft
or bets. Final highest scores win, including ties/negative scores.

Powers are the shared system of §11: opponents of the player on turn get the disturbances,
that player gets the helps. The paragraphs below describe the six original disturbances.
Opponents spend their own tokens on pitch (2/2s), slowdown (4/2s) or vuvuzela (5/5s).
Shared effect cooldowns are 3/5/8 seconds. `PowerAudio` (formerly `MusicabandaAudio`) creates a scene-owned
processing bus, uses AudioEffectPitchShift and playback rate 0.65. The recorded
vuvuzela loops on its own bus, sent to SFX so the pitch/slowdown processing never
touches it. All peers hear all effects, including the triggering opponent.
Naming/host pause freezes effect and cooldown clocks; new tracks/exit clear effects
and restore the original bus/rate. AudioDirector exposes get/set_playback_bus and
set_playback_rate for this ownership. The horn uses an independent peak-limited bus
(-1 dB ceiling) and follows the music volume rather than the SFX one, riding +9 dB
above the track with -3 dB music ducking; mute and restoration remain local audio
responsibilities.
Normal-only hide_titles/hide_artists each cost 2 tokens for 2 seconds with 4-second
cooldowns. Authority rejects both in Hardcore. Label alpha preserves card layout;
tooltips are suppressed while masked, and expiry/new cards restore both fields.
The normal-only crazy power (3 tokens, 5 seconds, 10-second cooldown) makes every option
card pulse between full size and crazy_scale_factor (default 0.65). Each card gets its own
random half-period (`JuiceProfile.powers`, default 0.16-0.5 s) and opening delay, so the row
shudders out of sync instead of pumping as a block; `OptionEffects` owns one looping Tween per
card and restores scale on expiry, on a new question and on exit. Hardcore rejects it as well.

The UI follows Classic: `Chassis` HUD with `TurnClock` (ASCOLTO / RISPOSTA / PROSSIMO),
`PlayerSeat` with `set_points` (open-ended score) and tokens, one `PhaseBanner`, and an
`ActiveEffectsStrip` under it listing every running disturbance with its sender and
seconds. The bottom bar holds the cassette, a `TokenWallet` (tokens out of `max_tokens`,
up to 30, previewing the spend on hover) and a `CenterDock` with the `PowerBar` (one
`PowerCard` per power: name, what it does, cost as coins, recharge bar or "NON BASTANO"; six
at a time, paged) and, for the player on turn, SALTA (and INDOVINA in hardcore) beside the helps.
MusicabandaFeedback renders expanding green/red outline rings around the chosen
card, target-anchored score pops and success/failure sounds. Hardcore fields get
separate verdict rings. Geometry follows the target's design-canvas transform
through container reflow; the screen never flashes. Its Panel/LabelDisplay-derived
theme roles own all visual styling. NameFieldVerdict keeps disabled answer text readable.
Card entrances and accepted action panels/buttons animate around their center.
Hardcore uses a centered listening prompt or input panel; transport buttons cannot
resume audio during naming. Rules expose rounds, time, economy, costs and Hardcore
tolerance. Only host can rematch; leaving seats are removed from future turns.

See `docs/done/MUSICABANDA.md` for policy details and tests.

## 11. Powers (2026-10-17)

The ten powers of `docs/GAME_DESIGN_PROPOSALS.md` §2 and the six original Musicabanda
disturbances share one system, used by Musicabanda and MusicQuiz.

| Piece | Where | Owns |
| :--- | :--- | :--- |
| `PowerSpec`, `PowerCatalog` | `data/models/powers/` | every power: kind (disturb/help), audio or not, default price, duration, cooldown, limit (once per turn / match), `needs_options`, `amount` (seconds stolen or given back) |
| `BaseGameMode.available_powers()`, `power_spec()`, `power_cost()` | the mode | which powers a mode offers (Hardcore drops the `needs_options` ones), a mode's change to a spec (MusicQuiz makes *50 e 50* once per match), prices as rules (`<id>_cost`) |
| `PowerState` | `data/models/powers/` | authority bookkeeping: charging, cooldowns (keyed by power for a disturbance, shared by all opponents; by `peer:power` for a help), effects per target, shields, spent limits, armed helps (`double_down`) |
| `MusicabandaMatch.fire_power`, `MusicQuizMatch.fire_power` | the match | phase, who may fire at whom, and what an instant power does (clock changes, *Bis* restart, the secret of *50 e 50* / *Indizio*) |
| `PowerBar` | `scenes/ui/components/` | the paged row of `PowerCard`s; `show_powers()` rebuilds only when the list changes, `refresh()` every frame |
| `OptionEffects` | `scenes/ui/components/` | what card powers do to the option cards on this screen: masks, dark covers, crazy, shuffle, dropped options |
| `PowerAudio` | `scenes/ui/` | what audio powers do to what this peer hears: pitch, slowdown, horn, tape jam (seeks), blackout (bus mute), *Bis* (seek 0) |
| `PowerFxJuice` | `JuiceProfile.powers` | how strong and fast each effect feels |

**Targets.** Musicabanda: every power lands on the player on turn (disturbances fired by the
others, helps by that player) and the whole table renders it (the stage is shared). MusicQuiz:
a disturbance lands on every guesser still answering but the firer, a help on the firer, and
each client renders only what landed on itself. *Paraorecchie* blocks audio disturbances on
the host: the shot is reported as blocked (`MB_SEAT_POWER_BLOCKED`), the tokens are spent.

**Secrets.** *50 e 50* and *Indizio del Decennio* send their result with a private RPC to the
firer only; only which options to drop, or the decade, ever leaves the host.

**Clocks.** MusicQuiz's guessing clock is shared, and `MusicQuizMatch.time_bonus` moves one
guesser's own clock (*Furto di Tempo* negative, *Bis* positive); a guesser is out when
`shared + bonus` runs out, and the turn resolves when every guesser answered or is out.

**MusicQuiz economy.** 4 tokens to start, 8 at most; the tokens follow the storyteller split
of §9 (`MusicQuizGameMode.tokens_earned`).

**Prices that depend on the targets.** `PowerState.can_fire` / `fire` take an optional `price`
(-1 = the mode's `power_cost`). MusicQuiz passes `MusicQuizGameMode.power_price(id, targets)`:
a disturbance costs `cost + floor((targets - 1) / disturbance_targets_per_token)` (2 by
default, 0 = fixed price), a help its plain cost, so a disturbance does not grow stronger for
free at a big table. The fire result carries the `price` charged. The client mirrors the
target count (`MusicQuizScene._disturbance_targets`) to show today's price: `PowerBar.show_powers`
with the same ids only calls `PowerCard.set_cost`. Musicabanda keeps the plain cost.

`tests/test_powers.tscn` covers the catalogue, `PowerState` and both modes' powers.

## 12. Answer-round modes: Bersaglio, Re della Decade, Prima o Dopo (2026-10-17)

Everybody answers the same track at once; answers stay on the host until the reveal.
`AnswerRoundScene` plays all three; `AnswerRoundGameMode` (subclassed by `BersaglioGameMode`,
`DecadeGameMode`, `PrimaODopoGameMode`) says what a round deals (`cards_per_round`,
`accepts_deal`), which widget answers (`answer_kind`: YEAR → `YearPicker`, DECADE →
`DecadePicker`, ORDER → `OrderPicker`), what an answer is worth (`points_for` with the
player's streak) and the tie-break (`distance_for`). `AnswerRoundMatch` holds rounds, hidden
answers, scores, streaks and distances. Bersaglio reveals on `YearRuler` (tags placed with
anchors at their year). Prima o Dopo has a `PLAY_FIRST` phase (track A, no answers) before the
answers open with track B. Clients receive stream URLs and the deck's year span only.
`tests/test_answer_round.tscn`.

**Deadline and bots (2026-10-21).** A year the player moved (`YearPicker.moved`) but did not lock
is sent when the local clock reaches zero, once per round (`sent_round`); the host resolves only
`SUBMIT_GRACE_SECONDS` (1 s) after its own zero, for those late locks, as *Ordina la Mano* does. A
missing answer adds the round's farthest distance + 1, so not answering never wins a tie-break.
In every simultaneous mode (here, *Ordina la Mano*, MusicQuiz's guessers) the host calls
`BotPlayer.hurry_when_humans_done` after each answer: once every human is in, the bots' pending
timers shrink to `BotPlayer.HURRY_SECONDS` instead of keeping the table waiting.

**Balance pass (2026-10-19, `docs/GAME_AUDIT.md` §3.4).**
- **Bersaglio** scores `max(0, 5 - ceil(distance / band_scale))` (`EXACT_POINTS`): exact 5, then
  a point less per year at 100%. `accepts_card` refuses `Card.has_doubtful_year()` — the deck
  builder's "!" (a reissue tag in the title, year not fixed by hand), shared through
  `Card.doubtful_year_tag()` so the builder and the mode cannot disagree.
  `AnswerRoundGameMode.playable_cards` drops the refused cards when the scene loads the deck,
  unless fewer than two rounds' worth would be left.
- **Re della Decade** (§3.5): `DecadeGameMode.accepted_decades(year)` is the own decade plus the
  neighbour within `boundary_years` (2, rules row, 0 = off): 1978–1981 count as '70s or '80s.
  `is_right` (so the points and the streak) uses it, the reveal lights every accepted button
  (`DecadePicker.show_answer` takes the list), and a bot's miss is always a really wrong decade.
- **Prima o Dopo** (§3.7): `AnswerRoundGameMode.arrange_deal(cards, start, round)` runs before
  each deal (default: nothing). `PrimaODopoGameMode.gap_band(round)` interpolates from
  `gap_first_min/max` (3–15) to `gap_last_min/max` (1–5); `arrange_deal` swaps in the first card
  after A inside the band, else the one whose gap misses it least (`gap_miss`), never the same
  year. Points 2 / 3 from three in a row / 4 from six (`RIGHT_POINTS`, `STREAK_STEPS`).
  **Replay of A**: the `OrderPicker` has a `ReplayA` button (`ActionDenseSecondary`, a spacer
  keeps column B level) that emits `replay_requested` once per round, offered from track B on.
  `AnswerRoundScene._replay_track_a` plays track A's URL (kept from `_client_round`) on the
  local cassette for at most `track_seconds`, then `_tick_replay` restarts track B for the rest
  of the window. Nothing goes to the host: timings for everyone else are unchanged.

## 13. Modes on the Classic table (2026-10-17)

*Sopravvivenza*, *Timeline Condivisa*, *Contro il Tempo*, *Scelta del Nemico* and *A Squadre*
are Classic with a twist. Their modes extend `ClassicGameMode` and return a `ClassicVariant`
(`scenes/app/variants/`) from `make_variant()`; `GameScene` calls the variant at fixed points
and the base variant is Classic itself:

| Hook | Called from | Used by |
| :--- | :--- | :--- |
| `anchor_boards` / `boards_synced` | `_initialize_game` (server) / `_sync_initial_boards` (all) | shared boards: one owner gets the anchors, the others' `peer_timelines` entries point at the same array (Condivisa: the table; Squadre: each team) |
| `start_turn` | first turn, `continue_after_reveal`, SALTA, a turn voided by a leaver | Scelta del Nemico runs the pick before `_server_start_turn` (so SALTA re-runs the pick) |
| `on_verdict` | `_server_resolve_turn` and SCAMBIA, before the verdict RPC | lives (and a life back to a thief), points, time penalty, chooser reward, the cards the chooser kept back |
| `decorate_verdict` | `HudPresenter`, the verdict banner | PRO: right but unnamed; Nemico: the years passed over |
| `continue_after_reveal`, `is_over`, `advance_seat` | `_server_continue_after_reveal`, `_player_left` | elimination, session end; Squadre alternates the teams, each member in turn, even after a leaver |
| `player_left` | `_player_left`, before Classic's own handling | Nemico: a pick whose chooser or target left is dealt again; Squadre: a team left empty ends the match |
| `allows_trade` | `HudPresenter`, `_server_handle_trade` | no SCAMBIA in Sopravvivenza, Condivisa, Contro il Tempo (a bought card would be a bought point or a dearer SALTA) |
| `awaits_continue` | the verdict RPC | Contro il Tempo: no CONTINUA |
| `betting_enabled`, `can_bet` | `BettingController`, the board | Condivisa: bets score a point but do not steal; Squadre: only the other team; Nemico: not the chooser |
| `process`, `clock_state`, `banner_state`, `decorate_seat` | `_process`, `HudPresenter`, `_update_seats` | session clock (held by the tape lead-in, not by naming), pick banner, lives (`SeatModel.points` + `points_key`) / points / team tag (`SeatModel.tag`) |
| `summary` | `_server_end_game` | the podium |

Variant state that every peer shows travels in `state()` through
`GameScene._client_variant_state`; a private event (the chooser's candidates) through
`_client_variant_event`, the answer back through `_server_variant_action`. The chooser of
*Scelta del Nemico* is a documented anti-spoiler exception: they see three candidates face up
(`EnemyPickModal`; 45 s by default, 10-120 s as a rule; each candidate has a listen button
driven by a `PreviewPlayer`, which the variant silences before it removes the modal so it cannot
cut the live track). *A Squadre* keeps the chat in each team (`ChatBox.team_of`). *Contro il
Tempo* keeps a per-deck record in `SettingsManager.time_attack_records`.
`tests/test_classic_variants.tscn`.

## 13b. The player's foil cards (2026-10-21)

The foil rendering already existed (`Card.foil_pattern`, -1 or a `CardFoilProfile.Pattern`, worn by
`CardUI.setup`; presets in `data/card_foil/`). What a player chooses lives outside the decks:
- **`FoilCollection`** (`data/models/`, a store like `CardStats`: `shared()`, `user://foil_collection.json`,
  in memory while `SettingsManager.persistence_enabled` is off) maps a deck key (the deck file's name, so
  the same after the move to `user://decks`) and a `Card.song_key` to a pattern. `set_pattern` refuses a
  locked pattern and a new foil past the limit; `apply(deck, cards, rules)` dresses cards (anything not
  chosen, or no longer unlocked, is plain).
- **`FoilUnlocks`** (`data/progression/foil_unlocks.tres`) is the one gate: `max_foils_per_deck` (10) and
  `unlocked_patterns` (all ten today). The progression will unlock patterns by changing this data; nothing
  else asks.
- **Chosen in the deck view:** `DeckViewModal` (a deck opened by path) shows `FoilPicker` under the
  preview (◀ pattern ▶, "NESSUNO" first, ←/→ on the keyboard, the count against the limit, the limit
  hint) and saves each step; `TrackRow` (VIEW) marks a foil card with a gold `Chip` "FOIL".
- **Worn in a match:** `GameSession.load_match_deck()` applies the host's collection, and `public_copy`
  keeps `foil_pattern` on the wire, so a revealed card shines for the whole table. A client never has the
  live card's data before the reveal, so a foil cannot spoil a song.
`tests/test_card_foil.tscn` (collection, limit, locks, the deck view's picker).

## 13c. Achievements (2026-10-26)

Plan and owner decisions: `docs/ACHIEVEMENTS_PLAN.md`. Events -> stats -> achievements, all local:
- **`Progression`** (autoload) owns the store, the catalog and the unlock set. `emit(stat, amount,
  payload)` moves a stat and evaluates only the achievements that read it (`AchievementCatalog.index()`);
  `begin_match` / `end_match` bracket a match; `recheck()` (at boot, deferred) unlocks retroactively.
  Opening is lazy and tests hand in their own store with `use_store()`.
- **Stats** are the keys of `ProgressStats` (a test fails on an unknown one); `ProgressSnapshot` keeps
  lifetime / match / streak / best per key. `ProgressionStore` saves lifetime + best + unlocked + seen +
  days in `user://progression.json` (silent under `--isolated-settings`).
- **Conditions** are resources (`StatAtLeast`, `StatAtMost`, `EventMatches`, `MatchEnd`, `CountDistinct`,
  `AllOf`, `AnyOf`); a new idea is a new subclass. **Rewards** (`CardSkinReward`, `FoilPatternReward`,
  `FoilSlotsReward`, `ThemeReward`, `TitleReward`, `AvatarReward`) fill an `UnlockSet` that is derived on
  demand, never stored. `ProgressionConfig.enforce_unlocks` (off) keeps every gate open; `DeckViewModal` and
  `GameSession` already read the foil rules through `Progression.foil_rules()`.
- **Feeding it:** `ProgressTracker` (match component, `%ProgressTracker` in the six mode scenes) listens to
  `MatchRecap.revealed` and emits for the local human only (bots and other peers never count);
  `GameOverPodium.setup` calls `tracker.finish()` **before** it takes the recap (taking it starts the next
  match). The parts that own a fact emit it themselves: `BettingController` (bets, tokens), `GameScene`
  (`_note_verdict_progress`: timeouts, token cap; `_sync_tokens`: skip/trade spending), `NetworkManager`
  (rooms hosted), `DecksManager.save_new_deck`, `DeckViewModal` (foils). Nothing travels on the wire.
- **Seen:** `AchievementToast` (in `Main`'s `ToastLayer`, queues, juice `JuiceProfile.progression`, SFX
  `achievement_unlocked`), `AchievementsModal` of `AchievementRow`s (lobby footer button, with the unseen count),
  and a "Trofei sbloccati" line under the podium awards.
`tests/test_achievements.tscn`.

## 13d. Tutorials (2026-10-27)

Plan and owner decisions: `docs/TUTORIAL_PLAN.md`. Built: Phases 1-4 & 6 (model, service, modal, full catalog, triggers, tips, achievement).
- **Data:** `TutorialCatalog` (`data/tutorials/catalog.tres`) of `TutorialDef`s (id, kind INTRO/TIP, guide
  avatar id, pages); a `TutorialPage` has title/body keys, an `AvatarCatalog.Pose`, an optional spotlight
  (a unique node name) and an optional diorama scene. Shipped catalog defines 25 tutorials (16 modes + 9 screens).
- **Ids:** a mode's is `BaseGameMode.tutorial_id()` (`mode_` + `mode_id()`), a screen's starts with
  `screen_`. Both are saved on disk once dismissed: never rename one.
- **`Tutorials`** (autoload, the twin of `Avatars`): `should_show(id)` (switch on, def with pages, not
  dismissed, not `silent`), `dismiss(id)` ("Non mostrare più"), `reset_all()` ("Rivedi i tutorial"),
  `dismissed_changed`. `silent` is true in headless runs, so no suite meets a modal. Emits `tip_requested`
  for non-modal tips via `show_tip()`.
- **Persistence & Progress:** `SettingsManager.tutorials_enabled` and `tutorials_dismissed` in `settings.json`.
  Dismissing updates stat `tutorials_completed` in `Progression`, unlocking achievement `studente_modello`.
- **Modal:** `Tutorials.show_intro(id, force)` pushes a `TutorialModal` (`scenes/overlays/`): the guide's
  `AvatarSticker` walks in and strikes each page's pose, a `TutorialBubble` pops and types the page, `PagePips`
  (♪) mark the page, INDIETRO / AVANTI / HO CAPITO!, and a `SettingRow` toggle "Non mostrare più" (ticked).
  Any close with it ticked dismisses. A click while the text types shows it whole. Juice
  `JuiceProfile.tutorial` (`data/juice/tutorial.tres`); theme roles `Tutorial*` in both themes.
- **Tips:** `TutorialTip` (`scenes/ui/components/TutorialTip.tscn`) placed on `ToastLayer` in `Main.tscn`:
  non-modal corner bubble auto-fading after 4.5s, `mouse_filter = MOUSE_FILTER_IGNORE`, listening to `tip_requested`.
- **Triggers & Replay:** Screen modals trigger their intro on first open; `SinglePlayerModal` awaits the mode intro
  before match launch; `WaitingRoomScene` triggers screen and mode intros; `SettingsModal` provides the toggle
  and reset button; `GameRulesModal` and `PauseMenuModal` provide "COME SI GIOCA" replay.
`tests/test_tutorials.tscn`.

## 14. Ordina la Mano (2026-10-17)

`HandSortScene`, `HandSortGameMode`, `HandSortMatch`. Everybody is dealt the **same** hand
(`HandSortMatch.deal` draws it once; 2026-10-20), so the reveal can compare orders. Each client
receives its stream URLs only (`_client_hand`, private until the reveal), sorts it in a `SortableCardRow` of
`SortableCardItem`s (Godot drag and drop to swap, or the arrows) and hands in the order of hand
indices; a client still sorting at its zero hands in what it has, and the host resolves
`SUBMIT_GRACE_SECONDS` after its own deadline. Same-year cards are interchangeable.
Each `SortableCardItem` has a `NoteField` (a `NameField` LineEdit, 16 characters; a click on the
card focuses it). The player writes what a card reminds them of, and since the note is part of
the item it moves with the card. It is local only: nothing about it is sent.
**Scoring (2026-10-19, `docs/GAME_AUDIT.md` §3.8):** `HandSortGameMode.points_for` scores the
length of the longest non-decreasing run of years in the player's order
(`longest_ordered_run`, an O(n²) DP for at most 7 cards; equal years are in order), plus
`perfect_bonus` for a perfect hand. Its `right` array marks the cards of that run (the
earliest one when several are as long), which `SortableCardRow.show_result` paints green.
**Reveal table (2026-10-20):** `HandSortMatch.resolve` also returns each player's `order` (hand
indices), so every peer gets everybody's order with the revealed cards. `HandOrderRecap`
(`scenes/ui/components/`) shows the right order on top and one `HandOrderRow` per player, each a
row of `HandOrderChip`s (letter = place in the dealt hand, year, `VerdictMark` tick or cross):
a letter is the same song on every line. The verdict cooldown of the mode is 15 s so there is
time to read it. `tests/test_hand_sort.tscn`.

## 15. Intro Flash (2026-10-17)

`IntroFlashScene`, `IntroFlashGameMode`, `IntroFlashMatch`. Each client loads the track paused
at 0 (`play_stream_url` then `pause_stream`, so it starts paused when decoded), and on
`_client_play` seeks to the lead-in and resumes; the host never sends more than the URL.
**One continuous track (2026-10-20, playtest: the four restarted fragments were too frantic):**
the track plays once for `track_seconds` (30 s rule), nothing restarts it. Phases: PREPARE
(the `TapeDrop` hold: until every human has the track or the drop's wait cap; the old
`stream_ready` reports were removed on 2026-10-21, nothing read them), PLAYING, BOOKED (the track is paused, the booker types),
REVEAL. A wrong answer locks the booker out and `IntroFlashMatch.resume()` lets the track go on
from the same spot (`_client_play` with `at_seconds > 0` resumes without seeking); `run` counts
those resumes so a booking made before a pause is refused. Points are by tier
(`IntroFlashGameMode.TIER_SHARES` of the track, 4/3/2/1) of `booked_at`, the second the winning
booking was made at (the winner's clamped own clock, never more than the host's `position`), not of
the time spent typing. The booking race itself is unchanged (§GAME_AUDIT 2.5), only its clock is
now the seconds played of the track instead of the seconds since a fragment started. The host's
`position` only advances while PLAYING. `FragmentSteps` lights the tier the local track is in.
The scene's `CassettePlayer` has `stop_stream_on_timeout = false`.
- The cassette's countdown is the track's and races the scene's own timer.
- On the host the track begins inside the scene's `_process`, so the cassette won the race and
  `stop_playback` threw the track away after the first second (playtest 2026-10-19).
- Now its timeout only pauses. The Classic cassette keeps the stop.
`tests/test_intro_flash.tscn`.

## Round income by place (2026-10-19)

`BaseGameMode.rank_income_most` / `rank_income_least` (rules of the rules modal through
`rank_income_rule_fields()`, both 0 = off) and `round_income(scores, peers)` → the pure
`RankIncome.amounts`.
- The last player gets `most`, the leader `least`, and the places in between a straight line (four
  players, 10/2: 10, 7, 5, 2).
- Tied players share the middle of their places.
- **Musicabanda** (10/2): the round budget. Round 1 gives `starting_tokens` to all; every later
  round sets each player to their place's amount in `MusicabandaMatch.next_turn`.
- **MusicQuiz** (6/2): when `turn % peers.size() == 0`, `MusicQuizMatch.resolve` adds the income
  after the turn's points, under `max_tokens`. The result carries `round_income`.
- **Classic and the modes on its table** give none: their tokens come from naming the song.
- `tests/test_rank_income.tscn`.
