# Steam Multiplayer Plan

Status (2026-10-20): **Phases 0-5 done, Phase 6 done as far as it goes without an App ID**
(Phases 4-6 verified on one account only), on App ID 480. The owner expects the Steamworks sign-up in
a month or two: everything that needs it is the **TODO list at the end of Phase 6**. **Next: one
two-account session over Phases 4-6; then guest reconnection (designed in Phase 6) or Phase 7.** Owner
decisions in §6.

## ▶ Resume here: the two-account session

Phases 4 and 5 were checked on one machine (Steam on and off, the suite). One session with two
accounts — **keep both `godot.log`** (`%APPDATA%\Godot\app_userdata\Musicster\logs\`) — should cover:

- Phase 4: a room appears in the other's list (and only with SOLO AMICI when they are friends), a
  locked room asks the password and refuses a wrong one, join by code, an invite to a locked room asks
  the password, kick (and the kicked account cannot come back), a join during a match is refused, the
  host leaving shows CONNESSIONE PERSA.
- Phase 5: a local-MP3 match — the guest's log lines `TrackRelay: … KB in … ms` and the host's
  `SteamTransport: send rate …`; an Intro Flash match (latency compensation reads the Steam ping); the
  guest pausing and then closing the game (the host's table must resume by itself).
- Phase 6: "Join game" on the host from the guest's Steam friends list while the guest's Musicster
  runs (Rich Presence `connect`; under App ID 480 the status text itself shows as Spacewar), and that a
  release build finds the decks in `%APPDATA%\Godot\app_userdata\Musicster\decks` (copied once from the
  old `decks/` next to the exe).

### What Phase 0 measured (inputs that still hold)

- **A reliable send that does not fit Steam's send buffer is dropped silently.** Godot's `rpc_id`
  returns `OK`, nothing is logged, the bytes never arrive. The buffer is ~512 KB per connection
  (Steam's default `SendBufferSize`), and TrackRelay queues a whole clip at once
  (`TrackRelay.gd:150`). So a local-MP3 match on Steam — part of Phase 3's exit — fails until
  TrackRelay keeps what it has in flight under that limit. That part of the Phase 5 work moves into
  Phase 3.
- **The relay carries ~250 KB/s per connection** by default (Steam's default send rate, 256 KB/s),
  steady with or without pacing.
- Guest peer ids are large and new on every connection (`1000301643`, then `1194800593`); the host
  is 1. Nothing may assume small or stable ids — map them to SteamIDs.
- Joining from the **friends list / invite while running** works. The overlay (Shift+Tab, and the
  invite dialog it hosts) did not open in a game started by double-click; recheck it launched
  through Steam before calling it a renderer problem. The `+connect_lobby` cold start is unchecked:
  Phase 3 implements it and checks it.

The test program stays in `tools/steam_spike/` for re-measuring (e.g. after changing the send-rate
or buffer config). **To run it again** — build the kit:

```powershell
powershell -ExecutionPolicy Bypass -File tools/steam_spike/build.ps1 -Godot "<path>\Godot_v4.7.2-stable_win64_console.exe"
```

It writes `tools/steam_spike/steam_spike_kit.zip` (gitignored).

**Run it:**

1. Two Windows PCs, two Steam accounts, logged in, **friends on Steam** (the test lobby is friends-only).
2. Both unzip the kit. Windows SmartScreen may block the unsigned exe: *More info* → *Run anyway*.
3. **The guest starts `Spike.exe` first.** It must already be running when the invite arrives: under
   App ID 480 accepting an invite would otherwise launch "Spacewar". Started without arguments it
   also hosts a lobby of its own and opens an invite dialog: the guest just closes that dialog; on
   accepting an invite Spike leaves its own lobby first (`leaving own lobby … to join …`).
4. The host starts `Spike.exe`: it creates the lobby, opens Steam's invite dialog and copies the
   lobby id to the clipboard. Invite the guest; the guest accepts from the overlay or friends list.
5. If the invite or the overlay does not work: the guest closes Spike and runs
   `.\Spike.console.exe +connect_lobby <id>` from a terminal in the kit folder.
6. **Keep both windows open about 40 s.** Expected lines: `peer_connected`, `RTT … ms` on both;
   on the guest `connected_to_server`, then `pass 1 channel 3: … KB/s` (burst) and `pass 2 channel 3:
   … KB/s` (paced); the host ends with `both passes sent`. Both press Shift+Tab and note whether the
   overlay appears.
7. Collect **both** `spike_log.txt` (next to each exe; every run is appended under a `--- run …`
   header, so a relaunch does not lose the first attempt).

Record every run in Phase 0 below and in `docs/HANDOUT.md`.

Musicster will ship on Steam. Today a remote match needs the host's UDP 7777 reachable from the
internet: UPnP when the router allows it, port forwarding by hand otherwise, and nothing at all
behind CGNAT. Steam solves exactly this: lobbies find the host, Steam Datagram Relay (SDR) carries
the packets, nobody types an IP or opens a port, and friends join from the Steam overlay.

This plan fixes the order of the work, says what is **required** for a Steam release, what is
**strongly recommended**, and what is **optional**. Each phase ends in a state that boots, passes
`tests/run_all.gd` and can be merged on its own.

---

## 1. Where we start

| Piece | Today | What Steam changes |
| :--- | :--- | :--- |
| Transport | `ENetMultiplayerPeer` in `NetworkManager.host_room` / `join_room` | A Steam `MultiplayerPeer` over Steam Networking Sockets (SDR relay, no ports) |
| Finding a room | `LanDiscovery` UDP broadcast on 7778 (LAN), or IP + room code typed by hand | Steam lobbies: friend invites, overlay "Join game", lobby list |
| Reachability | UPnP thread in `NetworkManager`, `WR_ROOM_FORWARD` text in the waiting room | Gone in the Steam build: SDR relays every packet |
| Who may join | 4-character room code checked in `_register_player` | Membership of the Steam lobby (+ the code stays for code-joins) |
| Identity | Typed player name, peer id from ENet | Steam persona name and avatar, SteamID mapped to the peer id |
| Game RPCs | `@rpc` on the high-level multiplayer API | **Unchanged.** A Steam peer is a `MultiplayerPeer`, so every `@rpc` in the mode scenes, `PauseSync`, `TrackRelay`, `ChatBox` keeps working |

The last row is the reason this plan is mostly about `NetworkManager`, the Play modal and the
waiting room, not about the modes. The server-authority rules of `docs/ARCHITECTURE.md` §3 do not
move: the lobby owner is the host peer (id 1) and stays the only authority.

Things already compatible, to keep that way:

- **Player colours** are derived from the peer id (`NetworkManager.player_color`), so they work with
  any peer id a Steam peer assigns.
- **Bots** take ids from 100 upward and `_register_player` already relocates a bot whose id a human
  takes; this must keep holding with Steam peer ids.
- **`TrackRelay`** sends 64 KB chunks on channel 3; Steam's reliable message limit is 512 KB, so the
  chunk size fits. Bandwidth does not necessarily fit — see Phase 5.
- **Previews and album art** are fetched over HTTP by each peer itself: no change.

---

## 2. Decisions taken up front

1. **Library: GodotSteam as a GDExtension**, not a custom-engine (module) build. The project runs on
   the stock Godot 4.7.2 editor and already ships one GDExtension (`aac_audio`); a module build
   would mean a custom editor and custom export templates for every developer and artist.
   Phase 0 confirms the GDExtension build for Godot 4.7.x includes a Steam `MultiplayerPeer`
   (GodotSteam's own, or the `SteamMultiplayerPeer` extension). If neither works on 4.7, stop and
   take this back to the owner before writing code.
2. **The Steam peer goes behind the high-level multiplayer API.** No game code calls Steam
   networking functions directly; only the transport layer does.
3. **ENet stays.** It remains the transport for the test suite (Steam cannot run two clients of one
   account on one machine, and headless tests have no Steam client), for LAN play without Steam and
   for developer builds. Steam is chosen at boot when the Steam client is running and initialised;
   otherwise the game falls back to ENet as today.
4. **One transport seam, not two code paths.** `NetworkManager` keeps the roster, the room code and
   the RPCs; *how* a peer is created, how a room is announced and how a guest finds it move behind
   a small transport interface with two implementations (`EnetTransport`, `SteamTransport`).
   Screens talk to `NetworkManager` only and never ask "are we on Steam?" — same principle as
   "no screen asks is this mode X?" (`AGENTS.md` §3).
5. **No host migration.** If the host leaves, the match ends as it does today. Steam would hand
   lobby ownership to someone else, but the match state lives only on the host. Reconnection
   (Phase 6) is about guests, not about the host.
6. **Development uses App ID 480 (Spacewar)** until Musicster has its own App ID. Lobbies created
   under 480 are shared with every other developer testing on it, so our lobby searches must
   always filter on a Musicster-specific metadata key (`game = musicster`) and the build version.

---

## 3. Phases, in order

Legend: **[R]** required for a Steam release · **[S]** strongly recommended for a Steam release ·
**[O]** optional / later.

### Phase 0 — Spike and accounts **[R]**

Throwaway branch, nothing merged except notes in `docs/HANDOUT.md`.

- Owner: Steamworks partner account, Steam Direct fee, the Musicster App ID, tax/bank forms. This
  has lead time (identity and payment checks), start it now.
- Install GodotSteam (GDExtension) for Godot 4.7.2 into a scratch copy of the project and verify:
  - `Steam.steamInitEx()` succeeds with App ID 480 and the Steam client running; fails cleanly
    without it.
  - Two machines (or a machine and a VM) with two Steam accounts: create a lobby, join it by
    invite, open a Steam `MultiplayerPeer`, call an `@rpc` both ways.
  - The peer honours `transfer_channel` (TrackRelay uses channel 3) and reliable/unreliable modes.
  - Which peer ids the Steam peer hands out (host is 1? guests random like ENet?).
  - A Windows **export** (not only the editor) runs with `steam_api64.dll` next to the exe, and the
    Steam overlay (Shift+Tab) draws on top of the Forward+/Vulkan renderer.
- Record the exact versions (GodotSteam, Steamworks SDK) in `docs/DEVELOPER_GUIDE.md`.

**Exit:** a yes/no on decision 1, with versions written down.

**Results so far (2026-10-20, one account, this machine):**

- **Decision 1 holds.** GodotSteam GDExtension **4.23.1** (Steamworks SDK **1.65**, MIT, Codeberg
  release `v4.23.1`, plugin for Godot 4.4+) loads in stock Godot 4.7.2 and registers
  `SteamMultiplayerPeer` itself (parent `MultiplayerPeerExtension`) — the separate ExpressoBits
  extension is not needed and must not be installed next to it (same class names).
- `SteamMultiplayerPeer` API: `host_with_lobby(lobby_id)`, `connect_to_lobby(lobby_id)`,
  `create_host/create_client(…, virtual_port)`, `get_steam_id_for_peer_id`,
  `get_peer_id_for_steam_id`, props `no_delay`, `no_nagle`, `server_relay`, `debug_level`.
  Hosting with a lobby gives `unique_id = 1`, `is_server() = true`; `transfer_channel = 3` is accepted.
- `steamInitEx(480, …)` succeeds with the Steam client running, in the editor binary and in a
  **Windows export**. The export copies `libgodotsteam…dll` and `steam_api64.dll` next to the exe
  by itself, and runs **without** `steam_appid.txt` (the App ID passed to `steamInitEx` is enough).
- `steamInitEx(…, true)` (embedded callbacks) needs the SceneTree, so it belongs in an autoload's
  `_ready`, never in `_init`.
- **Rule for Phase 1:** never call `steamShutdown()` from inside a Steam callback — the export
  crashed on exit with `0xC0000005` every time; deferred to the next frame it exited clean 3/3.
- Constants for Phase 5: `NETWORKING_CONFIG_SEND_RATE_MIN = 10`, `…_MAX = 11`
  (`setGlobalConfigValueInt32` / `setConnectionConfigValueInt32`).
- The plugin ships an editor "updater" (`godotsteam_plugin.gd`, `editor/`): not needed, leave it
  out of the repo.

**Two-account run 1 (2026-10-20, two PCs):** join by **overlay invite while running** works; host
is peer 1, the guest got peer id `1000301643` (large, ENet-like, not the account id); RPCs both ways,
RTT 20-22 ms. The 1 MiB channel-3 burst never completed on the guest (`peer_disconnected 1`, no
total), and the log could not say whether the host closed early or the burst broke the connection.

**Two-account run 2 (2026-10-20, same PCs, spike with timestamps and two passes):**

- Invite while running worked again; guest peer id `1194800593` (new id, so ids are per connection).
  RTT 23 / 33 ms.
- **Pass 1, burst** (16 × 64 KB queued in one frame, as TrackRelay does): exactly **8 chunks = 512 KB**
  arrived, ~257 ms apart; the other 8 never did. Every `rpc_id` returned `OK` and no error was logged
  on either side — the reliable messages past Steam's ~512 KB send buffer were dropped silently.
- **Pass 2, paced** (one chunk every 50 ms, still faster than the link): 11 chunks arrived (offsets
  0-589824 and 720896), 655360 and the last four were lost — the buffer filled up again.
- **Throughput ~250 KB/s** in both passes (64 KB per ~257 ms): Steam's default send rate.
- Overlay: Shift+Tab did not open it in either PC (Spike started by double-click, not from Steam);
  the invite went through the friends list.

**Exit reached: decision 1 holds** (GodotSteam 4.23.1 / Steamworks 1.65, written down in
`docs/DEVELOPER_GUIDE.md` §3). Carried into Phase 3: TrackRelay's in-flight limit, the
`+connect_lobby` cold start, the overlay launched through Steam. The test program is
`tools/steam_spike/`; how to build and run it is in "Resume here" at the top of this file.

### Phase 1 — Steam bootstrap **[R]**

- `core/SteamService.gd` autoload: initialises Steam once, runs the callbacks every frame, exposes
  `is_available()`, the local SteamID and persona name, and signals for lobby/join events. Without
  Steam (editor without the client, tests, LAN builds) it reports unavailable and does nothing else.
- Release builds call `restartAppIfNecessary(<app id>)` so a game started outside Steam relaunches
  through it. `steam_appid.txt` exists **only** next to developer runs, never in a shipped depot.
- `bin/` gets the GodotSteam libraries, **committed** (§6.2), with their version documented in
  `docs/DEVELOPER_GUIDE.md` §3.
- `run_all.gd` must stay green with Steam absent: a test proves `SteamService` is inert headless.

**Exit:** the game boots identically with and without Steam; the shipped export runs from Steam.

**Done (2026-10-20):** `core/SteamService.gd`, GodotSteam in `godot/addons/godotsteam/`,
`tests/test_steam_service.tscn`. Steam is reached only through `Engine.get_singleton("Steam")`;
`restartAppIfNecessary` is skipped while `APP_ID` is 480. The game started windowed with the Steam
client open logs `SteamService: on, app 480, <name>`. The relaunch-through-Steam path can only be
checked once Musicster has its own App ID.

### Phase 2 — Transport seam (pure refactor) **[R]**

- Move peer creation, `LanDiscovery` and the UPnP worker out of `NetworkManager` into
  `EnetTransport`. `NetworkManager` keeps roster, room code, `_register_player`, card-skin sync,
  colours and signals.
- No visible change, no Steam code yet. All network tests (`test_classic_network`,
  `test_musicquiz_network`, `test_musicabanda_network`, `test_track_relay`, `test_pause_sync`,
  `test_tape_drop_network`) pass untouched — that is the proof the seam is right.
- Add a **build/protocol version** to `_register_player`: the host refuses a guest from another
  build with a clear message. Mismatched RPC signatures between two game versions fail silently
  today; on Steam, with auto-updates arriving at different times, this will happen. **[R]**

**Done (2026-10-20):** `core/net/NetTransport.gd` + `EnetTransport.gd` (ENet, LAN, UPnP with a
`use_upnp` switch Phase 4 will turn off in the Steam build); the IntroFlash latency compensation asks
`NetworkManager.round_trip_seconds()` instead of reading ENet. Join checks in order: version, code,
size; the host sends the reason (`Refusal`) before hanging up and the Play modal now closes on
`join_accepted`, so the reason is shown (before, a wrong code closed the modal and the guest landed
in the lobby without a word). `tests/test_net_transport.tscn` (two processes) covers the three
outcomes; the other network suites pass unchanged. Details: `docs/ARCHITECTURE.md` §3 "Rooms and
transports".

### Phase 3 — Steam lobbies and the Steam peer **[R]**

- `SteamTransport`: hosting creates a **public** Steam lobby (§6.5) and a Steam peer as
  server; joining joins the lobby, reads the owner's SteamID and connects a client peer to it.
- Lobby metadata: `game`, protocol version, mode, deck name, player count, room code, joinable
  flag (false once the match has started). The waiting room keeps it current.
- Join paths, all ending in the same `NetworkManager` join:
  - invite from the overlay / friends list (`GameLobbyJoinRequested` callback while running);
  - cold start from an invite (`+connect_lobby <id>` on the command line);
  - typing the room code (lobby search filtered on the code key — the code stays useful for
    friends who are not Steam friends).
- Gate: the host accepts a peer only if its SteamID is a member of the lobby; the code check stays
  for the ENet path. Map peer id ⇄ SteamID in `NetworkManager.players` (`steam_id` field).
- Player name stays the one the player chose; the Steam persona name travels next to it in the
  roster (`steam_name`) for a display to be designed later (§6.4).
- Leaving: closing the peer also leaves the lobby; the host leaving ends the match as today.
- Room capacity stays `MAX_PLAYERS` (8): the lobby is created with the same limit.
- **TrackRelay stops bursting** (Phase 0, run 2): it keeps at most a few chunks in flight per guest,
  well under Steam's ~512 KB send buffer, and sends the next when the guest acknowledges one (or
  raises `SendBufferSize` on the connection — measure with the spike). Otherwise the clip of a local
  MP3 is cut at 512 KB without an error and the guest waits for `FETCH_TIMEOUT_SECONDS`.
- Check the overlay (Shift+Tab, invite dialog) with the game launched through Steam.

**Done (backend, 2026-10-20)** on `agents/steam-phase3-lobby`: `core/net/SteamTransport.gd`;
`NetworkManager.join_lobby()`, `request_room_list()` / `room_list_received`, `update_room_info()`,
`room_password`, `Refusal.WRONG_PASSWORD` / `NOT_IN_LOBBY`; `steam_id` / `steam_name` in the roster;
invites routed in `scenes/app/Main.gd` (running and `+connect_lobby`); the waiting room publishes
mode, deck and joinable. Design in `docs/ARCHITECTURE.md` §3; logic tested in
`tests/test_steam_lobby.tscn`. Hosting uses `create_host(0)` (so `host_room()` still returns an Error
at once) and joining uses `create_client(owner, 0)` — **neither is two-account tested**: Phase 0
proved only `host_with_lobby` / `connect_to_lobby`. If `create_host` / `create_client` do not connect
across two accounts, switch to the proven pair (the lobby must then exist before the peer, which makes
`host_room()` asynchronous). Also unchecked: `lobby_created` / `lobby_joined` field order in
GodotSteam 4.23.1, the lobby list result, `getFriendRelationship`, `setLobbyJoinable`, the
`+connect_lobby` cold start, the membership gate with real lobby members, and the 20 s join watchdog.
Not done here: the overlay check, typing a room code to find a lobby (the list carries each room's
`code`; Phase 4 matches it).

**TrackRelay in-flight limit, done** on `agents/steam-phase3-relay`: windowed, ack-driven transfer
(`WINDOW_CHUNKS` 3, `MAX_PEER_BYTES_IN_FLIGHT` 256 KB, `_ack`/`_cancel` on channel 3, a 20 s
*no-progress* timeout); `tests/test_track_relay_window.tscn`. A 30 s clip is ~470 KB at 128 kbps,
~700 KB at 192, ~1.2 MB at 320.

**Two-account match (2026-10-20, owner-reported):** the owner and a friend, on the debug export of
`agents/steam-phase3`, report that everything worked: join by invite from the friends list, a
Classic match, a MusicQuiz and a local-MP3 match. **No logs were kept**, so there are no numbers
(peer ids, clip times) and nothing written down about which code paths ran; it does imply that
`create_host` / `create_client` connect across two accounts and that the relay window delivers
clips over Steam. Still unchecked: password, room list, `+connect_lobby` cold start (no UI to drive
them before Phase 4), the overlay. Merged into `main`.

**Exit:** two Steam accounts on two networks, both behind NAT with no ports open, play a full
Classic match, a MusicQuiz and a match with a local MP3 (relay).

### Phase 4 — Play modal and waiting room UI **[R]**

Following the existing patterns: rows from `scenes/ui/components/`, strings in
`translations/strings.csv` (Italian), looks as theme variations in both themes.

- Play modal: **CREA STANZA** (public; with an optional **password** field that sets
  `NetworkManager.room_password`), **INVITA AMICI** (opens the overlay invite dialog), the **public
  room browser** (`request_room_list()`, a `ListRow` per room, lock icon on `locked`, joinable only)
  with a **friends-only filter** toggle (`SteamTransport.friends_only()`), **ENTRA CON CODICE**, and a
  password prompt when joining a locked room (`join_lobby(id, password)`; also for invites, which are
  refused with `WRONG_PASSWORD` until then). LAN discovery and the IP field move to a "Rete locale"
  section on the ENet path (§6.3).
- Public rooms come with a chat: the host needs a **kick** action (a `disconnect_peer` plus a ban for
  the life of the room), and name filtering/reporting are considered (§6.5).
- Toasts for an invite ignored because the player is already in a room.
- The Steam build does not start the UPnP worker at all (§6.3).
- Waiting room: the "forward UDP 7777" and "address:port" texts disappear on Steam; in their place
  the room code and an INVITA button. Seats can show the Steam avatar (optional, see Phase 7).
- Clear Italian errors for: Steam not running, lobby full, match already started, wrong version,
  host left, lobby no longer exists.
- `docs/USER_GUIDE.md` multiplayer and troubleshooting sections rewritten (port forwarding becomes
  a LAN/advanced footnote).

**Done (2026-10-20)** on `agents/steam-phase4`:
- **Play modal:** password field + CREA STANZA, CREA IN RETE LOCALE (`host_lan_room()`, UPnP off with
  Steam on), STANZE ONLINE (auto-refresh every 10 s + AGGIORNA, SOLO AMICI, joinable rooms only, lock
  label), ENTRA with the code; RETE LOCALE below. Without Steam, a hint and the old LAN modal.
  Screens ask `NetworkManager.has_online_rooms()`.
- **`PasswordPromptModal`** for locked rooms, from the list and after an invite refused with
  WRONG_PASSWORD.
- **Waiting room:** INVITA (overlay dialog, or a message pointing to the Steam friends list when the
  overlay is off), the host's kick (`kick_player`, SteamID refused until the room closes), the guest
  sent back to the menu with a message when kicked or when the host leaves.
- **Errors:** `Refusal.KICKED` / `MATCH_STARTED` (appended), `NetTransport.JoinFailure` for the
  failures before the host answers (Steam's enter response mapped), one key table in
  `NetworkManager` (`last_join_problem_key()`). Late joins are refused while a match is played, on
  ENet too.
- **Invite while in a room:** a message in the waiting room, only a log line in a match.
- **Not done:** Steam avatars in the seats (optional, Phase 7), name filtering and a report flow
  (considered: rooms are only joinable from the waiting room and the host can kick; revisit if
  public rooms bring trouble), seats showing `steam_name`. Visual check on one account only.

### Phase 5 — Robustness under real network conditions **[R]**

- **TrackRelay throughput.** A clip goes to every guest through the relay at Steam's default send
  rate, **measured at ~250 KB/s per connection** (Phase 0, run 2; the in-flight limit itself is
  Phase 3). A large clip × 7 guests can miss `FETCH_TIMEOUT_SECONDS` (20 s), and the host's upload
  is shared by all guests. Pick: raise the connection's send-rate config
  (`NETWORKING_CONFIG_SEND_RATE_MIN/MAX`), prefetch the next local track during the current turn,
  shrink the clip profile, or a mix.
- Disconnect handling: a guest dropping mid-turn (active player, bettor, voter), the host dropping,
  Steam connection-state changes, a guest's game crashing. Every mode must reach a sane state; most
  of this goes through `MatchLifecycle` / `PauseSync`, so fix it there, once.
- Latency: SDR adds relay hops. Re-check the betting window and "first correct bet wins" ordering
  (sequence ids are assigned by the host, so ordering stays fair; only perceived lag changes).
- Packet loss and lag simulation on the ENet path for tests where possible.

**Done (2026-10-20)** on `agents/steam-phase5`:
- **Send rate.** Steam does not estimate bandwidth: it sends at `SendRateMin/Max` (to be set equal;
  default 256 KB/s, which is what Phase 0 measured). Every guest fetches the same clip when a track
  starts, so the host's upload is the rate times the guests. `SteamTransport.tune_for_guests()` (called
  by `NetworkManager` on every peer connect/disconnect, host only) shares `HOST_UPLOAD_BUDGET` (2 MB/s,
  a 16 Mbit/s uplink) between the guests, within `SEND_RATE_FLOOR` (256 KB/s) and
  `SEND_RATE_CEILING` (1 MB/s) per connection (`setConnectionConfigValueInt32`). Expected: a 30 s
  320 kbps clip (1.2 MB) in ~1.2 s with 1-2 guests, ~2.3 s with 4, ~4 s with 7. The guest now logs
  `TrackRelay: <KB> in <ms> (<KB/s>)` for every clip, so the next two-account test measures it.
  **Prefetch not done**: with these numbers a clip is a second or a few, well inside the 20 s
  no-progress timeout; revisit only if the logs say otherwise.
- **Disconnects.** Audited the six modes' `_player_left` (Classic, MusicQuiz, Musicabanda,
  AnswerRound, HandSort, IntroFlash): each takes the leaver out on the host, voids or passes a turn
  that was theirs, closes a betting/answer window the leaver was holding, and ends a match left too
  small; the host leaving goes through `MatchLifecycle`. One hole, fixed in `PauseSync`: only the
  pauser may resume, so **a pauser who dropped froze the table for good** — the authority now lifts
  the pause when the pauser leaves (`tests/test_match_components.tscn`). A crashed guest reaches the
  host as the same `peer_disconnected` once Steam times the connection out.
- **Latency.** `SteamTransport.round_trip_seconds()` reads the connection's ping
  (`get_peer(id).get_connection_handle()` -> `getConnectionRealTimeStatus`), so Intro Flash's latency
  compensation works on Steam too (it read 0 before). Bet ordering needed no change: sequence ids are
  the host's.
- **Not done:** packet-loss/lag simulation in the suite (ENet has no built-in loss injection; the
  two-process tests stay loss-free). **Not two-account checked:** the rates, the ping's dictionary
  shape (`ping_ms_from_status` accepts it at the top level or under `connection_status`), and the
  host's log line `SteamTransport: send rate … KB/s to each of … guests`.

### Phase 6 — Release platform work **[R]** unless marked

- **[R] Build pipeline:** SteamPipe depot config (`app_build` / `depot_build` VDFs) and a documented
  `steamcmd` upload, scripted under `tools/dev/`. Depot contents: exe, `.pck`, `libaac_audio`,
  GodotSteam libs, `steam_api64.dll`; no `steam_appid.txt`, no `tests/`, no `addons/musicster_tuning`.
- **[R] Store side:** store page, capsule art, trailer/screenshots, content survey, "Coming Soon"
  live ahead of launch, build review. Owner work, but it gates the release date.
- **[S] Rich Presence:** "In sala d'attesa", "Classic — 7/10 carte"; `steam_player_group` so friends
  see who plays together; `connect` so "Join game" works from the friends list. Cheap, high value
  for a party game.
- **[S] Steam Cloud** for `settings.json`, user decks and `card_stats.json` (Auto-Cloud needs no
  code, only paths in Steamworks). Local-MP3 decks hold machine-specific file paths: decide whether
  they sync and how a missing file shows up.
- **[S] Guest reconnection:** a guest who drops can rejoin the same lobby and get their seat back
  (match by SteamID). Without it, one Wi-Fi hiccup ends a 30-minute match for that player.
- **[S] Steam Deck check:** the Windows build under Proton. `aac_audio` uses Media Foundation for
  AAC; whether Proton provides that codec is an open question and decides whether previews play
  at all on Deck/Linux. If not: a Linux backend for `aac_audio` (or another decoder) becomes its own
  plan.

**Done without the App ID (2026-10-20)** on `agents/steam-phase6`:
- **Build pipeline:** `tools/steampipe/` (repo root, not `godot/tools/dev/`: it is not Godot content,
  like `tools/steam_spike/`). `build.ps1` makes a release export into `output/content`, checks the depot
  (required files present; no `steam_appid.txt`, `*.console.exe`, `*.pdb`) and, given the IDs, writes
  the VDFs from the templates and uploads with `steamcmd`. Run today it stages and verifies (141 MB)
  and stops. The export preset now also excludes `tests/*` and `tools/*` from the `.pck`.
- **Rich Presence:** `SteamService.presence_for()` / `set_rich_presence()`, driven by `Main.gd` on every
  scene, roster and reach change: `steam_display` = `#Status_Menu` / `#Status_Waiting` /
  `#Status_Playing` with `mode`, `players`, `max`; `steam_player_group(_size)` = the lobby; `connect` =
  `+connect_lobby <id>` while the waiting room has a free seat. "Join game" from the friends list
  arrives as `join_game_requested` and goes the invite's way (`SteamService.join_requested`). Token
  files: `tools/steampipe/rich_presence_{italian,english}.vdf`. The "7/10 carte" progress was left out:
  it would need every mode to report its score to a global; the mode name says enough for a friend.
- **User data out of the install folder:** release decks moved from next to the exe to
  `user://decks`, with a one-time copy of the old folder (`DecksManager.migrate_legacy_decks`). On Steam
  the exe's folder is the install folder: an uninstall would have deleted every user deck, and Steam
  Cloud would not have seen them. Everything the player owns is now under
  `%APPDATA%\Godot\app_userdata\Musicster\`.
- **Steam Cloud, decided:** Auto-Cloud (no code), see the TODO below for the exact rules. Local-MP3
  decks sync too: on another PC their cards show as missing files, which the game already handles
  (`Card.is_missing_file`, left out of a match by `TrackRelay.begin_match`, relinked by a rescan through
  `song_key`).

**Guest reconnection — designed, not built.** Seat-by-SteamID needs more than a lobby rejoin:
- **Peer ids change on every connection** (Phase 0: the same account got `1000301643`, then
  `1194800593`), and every mode keys its state by peer id — turn order, timelines, scores, bets,
  answers — and so does the player colour (`NetworkManager.player_color`). A rejoiner needs a
  *logical player id* that survives the connection, or a rebind of every structure in six modes.
- **A rejoining client has no state:** each mode builds its client view from a stream of RPC events,
  with no snapshot to replay. Every mode needs a `snapshot()` on the host and a `_client_restore()`.
- The host side: keep the leaver's seat for a grace period (`_player_left` today removes it at once),
  pause the table meanwhile, let `MATCH_STARTED` admit the held SteamID.
- Order of work: (1) logical player ids in `NetworkManager` (peer id ⇄ player id, colour by player id),
  (2) the grace seat + admission, (3) snapshot/restore mode by mode, Classic first, each with a
  two-process ENet test (a guest drops and comes back). Its own plan when picked up.

**Steam Deck / Proton — not checked:** needs a Deck or Linux with Proton. The question stands: does
Proton's Media Foundation decode AAC (`aac_audio`)? If not, previews are silent there; local MP3s
(Godot's own decoder) and the CC0 deck (format to choose with that in mind) would still play.

**TODO once Musicster has its App ID** (owner: Steamworks sign-up, Steam Direct fee):
1. `SteamService.APP_ID` = the real id (keep `DEV_APP_ID` = 480). From then on
   `restartAppIfNecessary` relaunches a release started outside Steam — check it once.
2. Steamworks → SteamPipe: create the Windows depot; `tools/steampipe/build.ps1 -AppId … -DepotId …
   -SteamCmd … -SteamUser … -Upload -SetLive beta`; install from the beta branch and play a match.
3. Steamworks → Community → Rich Presence: upload `rich_presence_italian.vdf` and
   `rich_presence_english.vdf`; check a friend sees "In sala d'attesa · Classic · 3/8" and "Join game".
4. Steamworks → Steam Cloud → Auto-Cloud: quota (a few MB), root `WinAppDataRoaming`, subdirectory
   `Godot/app_userdata/Musicster`, patterns `settings.json`, `card_stats.json`, `decks/*.json`.
   Not the caches (`art_cache/`, `musicbrainz_cache.json`, `itunes_artist_ids*.json`), not `logs/`.
5. Re-run the overlay check (Shift+Tab, invite dialog) on a game started from the Steam library.
6. Store side (owner): store page, capsule art, trailer, screenshots, content survey, Coming Soon,
   build review.
7. Lobbies: with our own App ID the `game = musicster` filter stays (harmless), the shared-480 caveat
   of §2.6 goes away.

### Phase 7 — Optional, after the multiplayer release works **[O]**

- Achievements and stats (ideas in `docs/PROGRESSION_PROPOSALS.md`), and the Time Attack record as
  a Steam leaderboard.
- Avatars in seats, waiting room and podium.
- Matchmaking refinements to the public room browser (Phase 4): language and region filters, name
  filtering and a report flow (§6.5).
- macOS release: signing, notarisation, second depot, `aac_audio` for Intel Macs (§6.6). Cut it
  if it gets in the way of the Windows release.
- Steam Input / full controller play (needed for "Deck Verified", not for Deck playable).
- Workshop for user decks (they are JSON; preview URLs and licensing need a look first).
- Remote Play Together: lets friends without the game join through streaming; would need local
  (same-screen) seats, which the game does not have.

---

## 4. Summary: what is required

| Must have for Steam | Should have | Optional |
| :--- | :--- | :--- |
| Phase 0 spike + App ID | Rich Presence | Achievements, stats, leaderboards |
| `SteamService` bootstrap, restart-through-Steam | Steam Cloud | Avatars |
| Transport seam + protocol version check | Guest reconnection | Public lobby browser |
| Steam lobbies, invites, Steam peer | Steam Deck / Proton audio check | Steam Input, Deck Verified |
| Play modal + waiting room on Steam, LAN kept, no UPnP | | Workshop decks |
| TrackRelay bandwidth + disconnect handling | | macOS release |
| SteamPipe build + store page | | |
| CC0 deck shipped, opaque tokens for its cards (own plan, §6.1) | | |

Order is fixed: 0 → 1 → 2 → 3 → 4 → 5 → 6, then 7 in any order. Phase 2 may run in parallel with
Phase 0/1 (it touches no Steam code), in its own worktree.

---

## 5. Verification

- `godot --headless --path godot --quit` and `tests/run_all.gd` after every phase; the suite stays
  on ENet and must never need Steam.
- New tests where logic is pure: lobby metadata / version check, peer ⇄ SteamID mapping, transport
  selection with Steam absent. Steam itself is verified by hand.
- Manual matrix per release candidate, **always on an export uploaded through SteamPipe** to a beta
  branch, never only the editor: 2 accounts on different networks; 4+ players; invite while
  running and from cold start; join by code; local MP3 deck; guest drop; host drop; wrong version.
- Every Steam-side manual check gets a dated entry in `docs/HANDOUT.md`.

---

## 6. Owner decisions (2026-10-20)

1. **Music in the shipped game.** The Steam build ships **100 CC0 songs** only; players build their
   own decks from their MP3s alone. A player's file never leaves their machine: only the in-RAM clip
   buffer travels (what `TrackRelay` already does — tag-free MPEG frames, `relay://` tokens).
   Consequences for this plan:
   - The CC0 songs are installed on every peer, so a CC0 card needs no relay and no HTTP: every
     peer plays it from its own install. Only user-MP3 cards go through `TrackRelay` (Phase 5
     bandwidth work stays).
   - The hidden-information rule still holds: a CC0 card on the wire must not carry its title,
     artist or year before the reveal, nor a `res://` path that names the song. It needs the same
     kind of opaque token the relay uses. **This is a new requirement**, to design with the CC0 deck.
   - Shipping the CC0 deck (format, packing, removing the Apple-preview decks and the iTunes import
     from the Steam build) is its own plan, a prerequisite of the release, not part of the
     networking phases.
2. **GodotSteam libraries are committed** to `godot/bin/` (unlike `libaac_audio`, which is built).
   Record the version and the source of the download in `docs/DEVELOPER_GUIDE.md`.
3. **LAN in the Steam build (decided by the plan): kept, UPnP dropped.** LAN discovery and direct IP
   stay as a "Rete locale" section of the Play modal: the ENet path exists anyway for the tests,
   and it lets a LAN party play with Steam offline. UPnP and the "forward UDP 7777" text go away
   from the Steam build: with SDR nobody needs an open port, and an internet-reachable port is
   attack surface for no gain. UPnP stays only in non-Steam builds.
4. **Player name: editable, Steam name shown too.** The roster carries both the chosen name and
   the Steam persona name (`steam_name`, empty off Steam). How the Steam name is shown (tooltip,
   second line on the seat, podium) is decided later; Phase 3 only puts it in the roster.
5. **Rooms: every Steam lobby is public (owner decision 2026-10-20, replaces "friends-only plus
   join-by-code, public later").** Players browse a list of the open Musicster rooms, can filter it to
   friends' rooms, and a host can set an optional password that a guest must enter. The lobby is
   only an advertisement: the host still gates every peer (lobby membership, then the password;
   `locked` in the metadata says a password exists, the password itself never leaves the host). The
   room browser, the friends toggle and the password field are Phase 4; the backend exists since
   Phase 3. Public rooms bring strangers into a game with a chat, so a **host kick** is a needed
   Phase 4 item; name filtering, reporting, language and region filters stay optional (Phase 7).
6. **macOS: optional, cut if it costs too much.** First release is **Windows only**. macOS needs an
   Apple developer account, signing and notarisation, a second depot, the GodotSteam macOS build
   and an `aac_audio` build for Intel Macs (today it is arm64 only). Tracked in Phase 7.

---

## 7. Docs to update when the work lands

`docs/ARCHITECTURE.md` §2 (new autoload) and §3 (transport, lobby, join paths),
`docs/DEVELOPER_GUIDE.md` §3 (GodotSteam setup, App ID 480, two-account testing, SteamPipe),
`docs/USER_GUIDE.md` (multiplayer, troubleshooting), `AGENTS.md` (layout, environment table,
invariant 1 for the lobby gate), and this file's status line.
