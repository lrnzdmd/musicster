# Developer Guide (Godot 4.7)

This document provides setup, development guidelines, architecture conventions, and testing instructions for working on **Musicster** in Godot Engine 4.7.

---

## 1. Project Overview & Transition Context

- **Engine Version**: **Godot Engine 4.7.2+** (Forward+ / Vulkan renderer).
- **Target Resolution**: **1080p (1920x1080)** design canvas, scaled cleanly with `canvas_items` mode and `keep_aspect`.
- **Language**: **GDScript** with strict explicit static typing (`var x: int = 0`).
- **Indentation**: **tabs for `.gd`** (the Godot editor default — it rewrites files with tabs on save,
  so spaces just make them permanently dirty in `git status`) and **4 spaces for `.cpp` / `.hpp` / `.h`**.
- **Language Convention**:
  - UI text, toasts, dialogs, button titles, and error messages presented to the player are **Italian**.
  - Code, identifiers, comments, documentation, and commit messages are **English**.
- **Legacy C++ Code**: none. The port reached full parity and the old build was removed; its history
  is still reachable in the git log if a rule needs to be compared.

---

## 2. Directory Layout (`godot/`)

```text
godot/
├── assets/                     # Fonts, shaders, textures, audio SFX, icons
│   ├── fonts/                  # Pixel and typography fonts (e.g. m6x11.ttf)
│   ├── shaders/                # CanvasItem shaders (vortex.gdshader, crt_overlay.gdshader, logo_shine.gdshader)
│   └── sounds/                 # Sound effect WAV/MP3 files (chip_clack, card_place, token_bling, etc.)
│
├── core/                       # Autoloads and core business engines
│   ├── AudioDirector.gd        # In-RAM playback: HTTP → aac_audio decode, or a relay:// MP3 clip
│   ├── LocalMusicLibrary.gd    # The players' own MP3s: threaded folder scan, MusicBrainz year check
│   ├── MusicBrainzClient.gd    # MusicBrainz API: years and genres, one request every 1.1 s, cache in user://
│   ├── TrackRelay.gd           # Per-match relay:// tokens; the host sends tag-free clips on ENet channel 3
│   ├── SoundManager.gd         # SFX bus and audio playback manager (+6dB boost)
│   ├── SettingsManager.gd      # Persistent JSON settings manager (volume, CRT, player name)
│   ├── SteamService.gd         # Steam client: init (App ID 480 for now), identity, invites; optional
│   ├── NetworkManager.gd       # The room: roster, room code, registration and version check, RPCs
│   ├── net/                    # NetTransport (how a room's peer is made) + EnetTransport (ENet, LAN, UPnP)
│   ├── LanDiscovery.gd         # UDP broadcast room announcer and listener (port 7778)
│   ├── DeckRepository.gd       # Multi-directory JSON deck discovery & card parser
│   ├── FuzzyMatcher.gd         # Levenshtein & token-overlap matcher for Title/Artist guesses
│   └── GameRules.gd            # Authoritative placement validation and theft resolution pure functions
│
├── data/models/                # Data resources and domain models
│   ├── Card.gd                 # Card resource (title, artist, year, url, art_url)
│   ├── PlacedCard.gd           # Board card placement model (card, owner_peer_id, starting)
│   ├── Deck.gd                 # Deck resource collection
│   ├── BaseGameMode.gd         # Abstract base mode with custom rules serialization
│   ├── ClassicGameMode.gd      # Classic Hitster rule parameters
│   ├── BotDifficultyProfile.gd # Bot difficulty profiles (Facile, Medio, Difficile, Esperto)
│   ├── BotPlayer.gd            # Bot decision engine with anti-RNG bag distribution
│   └── local_music/            # Pure, file-free: AudioTagReader, Mp3File, YearResolver, ClipPicker,
│                               # LocalClipProfile (its values: data/local_music/default_clip.tres)
│
├── scenes/
│   ├── app/                    # Primary application scenes
│   │   ├── Main.tscn / .gd     # Root topology, ThemeManager, TableFeltBackground, SceneRouter, OverlayManager
│   │   ├── IntroScene.tscn     # Cinematic retro intro
│   │   ├── LobbyScene.tscn     # Main menu, logo shine, profile box, CRT toggle
│   │   ├── WaitingRoomScene.tscn # Lobby room, roster, bot adding (+ AGGIUNGI BOT), deck picker
│   │   └── GameScene.tscn      # Active match orchestrator, turn loop, bot execution, RPC dispatch
│   │
│   ├── ui/                     # Reusable UI widgets and screen components
│   │   ├── Card.tscn / .gd     # Card visual component with 3D flip, note pips, and hover lift
│   │   ├── CassettePlayer.tscn # Animated tape spools, VU meters, LED peak bars, turn digital timer
│   │   ├── TimelineView.tscn   # Scrollable timeline with inertial drag & bounce clamp
│   │   ├── TimelineSlot.tscn   # Balatro [+] expandable insertion slot, with its BetToken
│   │   ├── PlayerSeat.tscn     # Player badge (every mode): avatar sticker, pips or points, tokens, status chip, juicy turn state
│   │   ├── PhaseBanner.tscn    # Central banner (every mode): what is happening and what to do, with countdown
│   │   ├── TurnClock.tscn      # Top-bar clock (every mode): listening / betting / paused, urgent pulse
│   │   ├── PowerCard.tscn      # Musicabanda power: name, effect, cost in coins, recharge / not-enough states
│   │   ├── TokenWallet.tscn    # Musicabanda wallet: tokens out of max (up to 30), spend preview
│   │   ├── ActiveEffectsStrip.tscn # Musicabanda: chips of the running disturbances (sender, seconds)
│   │   ├── ChatBox.tscn        # In-game retro terminal CRT chat
│   │
│   └── overlays/               # Modals and overlay dialogs managed by OverlayManager
│       ├── BaseModal.gd        # Base modal dialog behavior with ESC key cancellation
│       ├── PlayModal.tscn      # Matchmaking dialog: Host room, Direct IP, LAN auto-discovery
│       ├── SinglePlayerModal.tscn # Solo match / Bot roster management modal
│       ├── GameRulesModal.tscn # Interactive custom match rules sliders and toggle modal
│       ├── CollectionModal.tscn # Deck tiles (DeckTile), detail, select/edit/duplicate/export/import/delete
│       ├── DeckBuilderModal.tscn # Deck builder: library/my files/search/batch tabs, the DeckDraft with undo/redo
│       ├── DeckViewModal.tscn  # Deck browser: virtual list, decade chips with counts, preview, statistics
│       ├── ConfirmModal.tscn   # "Are you sure?" before an action that loses work
│       ├── RandomDeckModal.tscn # Balanced random deck: size, decades, replace or add
│       ├── YearEditModal.tscn  # Corrects a card's year (reissue/compilation years from iTunes)
│       ├── TrackInfoModal.tscn # Title, artist and year of an MP3 MusicBrainz did not recognise
│       ├── ClipEditModal.tscn  # Chooses which part of an MP3 plays (ClipTimeline, ASCOLTA)
│       ├── SettingsModal.tscn  # Settings modal with independent Music and SFX volume sliders
│       ├── NamingDialog.tscn   # Title and artist guess dialog (+1 token reward)
│       ├── ExitConfirmModal.tscn # Balatro exit & pause confirmation dialog
│       ├── RemotePauseOverlay.tscn # Non-blocking pause notification overlay
│       ├── StartCountdown.tscn # Match countdown ("3-2-1-VIA!")
│       └── GameOverPodium.tscn # Post-game podium and victory presentation (dynamic target denominator)
```

---

### Where decks and the library live

`DecksManager` owns the `decks/` folder (`library.json` plus one JSON per deck):

- **Release:** `decks/` in the user data folder, `user://decks`
  (`%APPDATA%\Godot\app_userdata\Musicster\decks` on Windows). Up to 0.4 it sat next to the
  executable; on Steam that is the install folder, which an uninstall deletes and Steam Cloud does
  not sync. The first run of a newer build copies the old folder's JSON files once
  (`DecksManager.migrate_legacy_decks`) and leaves the old folder alone.
- **Editor:** `godot/decks/` (git-ignored). The editor never writes next to its own binary.
- **Editor only:** on every start the tracked fixture `godot/data/decks/library.json`
  (the four Megamix tracks, for testing) is merged into the runtime library. Missing
  tracks are added; existing entries are never overwritten.

---

## 3. Running & Verifying the Game

### Opening the Project in Godot Editor
```powershell
C:\Users\demed\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe --editor --path godot
```

### Running Headless Compilation & Syntax Verification
Always run headless verification before committing changes:
```powershell
C:\Users\demed\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe --headless --path godot --quit
```

### Verifying the UI in a Real Export
The editor and an exported build do **not** always load a scene the same way, so anything visual has to
be checked in an actual export before it is called done. Two traps found the hard way:

- **The editor binary and the export templates need different export templates.** The standard editor
  uses `export_templates/4.7.2.stable/`, the `.mono` editor looks for `4.7.2.stable.mono/`.
- **A stored `Control.pivot_offset` can vanish in the packed scene.** The cassette reels kept
  `pivot_offset = Vector2(20, 20)` when running from the editor, but the exported `SceneState` had no
  `pivot_offset` at all, so they orbited their top-left corner instead of spinning. Only those two
  nodes were affected; the other ten pivots in the project survived. Anything that rotates should
  therefore **derive its pivot from `size` in code** (`CassettePlayer._center_reels()`) and never rely
  on the stored value alone.

Export to a scratch path so the shipping build is not overwritten:
```powershell
Godot_v4.7.2-stable_win64.exe --headless --path godot --export-release "Windows Desktop" "F:/Builds/_debug/Musicster.exe"
# the preset keeps a console wrapper, so print() output can be captured
F:\Builds\_debug\Musicster.console.exe --quit-after 120
```

**One preset, one edition, for now.** `export_presets.cfg` has a single preset, "Windows Desktop", and
every build carries both track sources: iTunes and the players' own MP3s. The commercial/private split
(a commercial `.pck` with no iTunes code or data in it) is Phase 5 of `docs/LOCAL_MUSIC_PLAN.md`, postponed
by the owner; do not add an `itunes` feature tag or an exclude filter before that phase starts.

### Building the Audio GDExtension (aac_audio)
Audio is decoded in RAM by the `aac_audio` GDExtension (`AacDecoder.decode_m4a`), which is declared in
`godot/bin/aac_audio.gdextension`. Its sources are in `godot/src/aac_audio/` and it is built with SCons
against a godot-cpp checkout (`GODOT_CPP_DIR`, default `../../../../godot-cpp`):
```bash
cd godot/src/aac_audio
scons platform=macos arch=arm64 target=template_debug   # writes godot/bin/libaac_audio.*
```
The OS codec is used: AudioToolbox on macOS, Media Foundation on Windows. The built libraries are
gitignored, so build after a fresh clone. If the library is missing, `AudioDirector.gd` reports the
problem with `push_error` and the game keeps running without preview audio.

**Windows** builds both templates; the DLLs must match the names in the `.gdextension`
(`libaac_audio.windows.template_debug.x86_64.dll` and `...template_release.x86_64.dll`):
```powershell
cd godot\src\aac_audio
scons platform=windows arch=x86_64 target=template_debug   use_mingw=yes
scons platform=windows arch=x86_64 target=template_release use_mingw=yes
```
It cross-compiles from any host with MinGW (the godot-cpp SConstruct selects
`x86_64-w64-mingw32-*` automatically when `sys.platform` is not Windows), so WSL/Ubuntu with
`mingw-w64` and `pip install scons` works as well. Two platform quirks are already handled in
`backend_windows.cpp`:

- mingw-w64 ships no `<mfplat.h>`, so `MFCreateMFByteStreamOnStream` is declared by hand there; the
  Windows SDK header covers the MSVC builds.
- godot-cpp compiles with `-fno-exceptions`, like Godot itself, so the backend uses no `try`/`catch`
  and caps the decoded PCM at 64 MB (`kMaxPcmBytes`) instead of catching a failed allocation.

The C++ runtime is linked statically, so the DLL only imports `MFPlat`, `MFReadWrite`, `ole32` and
`SHLWAPI` from the system.

### Steam (GodotSteam GDExtension)
Steam support comes from the **GodotSteam GDExtension 4.23.1** (Steamworks SDK 1.65, MIT), committed
prebuilt in `godot/addons/godotsteam/` — unlike `aac_audio`, nothing to build. Only Windows x86_64
and macOS universal are kept; the `.gdextension` was trimmed to match and upstream's editor updater
plugin is left out. Plan and status: `docs/STEAM_MULTIPLAYER_PLAN.md`.

- **App ID:** `SteamService.APP_ID` is **480** (Valve's public test app, "Spacewar") until Musicster has
  its own. No `steam_appid.txt` is needed, in the editor or in an export, and one must never be
  committed or shipped (`tests/test_steam_service.tscn` checks the project).
- **When Steam is on:** the game started with the Steam client running and logged in. Headless runs and
  the test suite (`--isolated-settings`) never start it; without Steam the game plays on ENet as before.
  With Steam on, every room is hosted on Steam; to host on ENet with the client open (LAN, or the
  two-window test on one PC) start the game with `-- --no-steam` (`godot --path godot -- --no-steam`).
  The Steam room code (lobbies, the Steam peer, invites) therefore cannot run in the suite:
  `tests/test_steam_lobby.tscn` covers its pure logic (metadata, search filters, the admission gate
  with a fake lobby transport) and the lobby calls themselves are checked by hand with two accounts.
  The log says which: `SteamService: on, app 480, <name>` or `SteamService: off (<reason>)`.
- **Only `SteamService` talks to Steam**, through `Engine.get_singleton("Steam")` (so the game still
  parses where the extension does not load); the suite fails on any other script that does.
- **The export** copies `libgodotsteam…dll` and `steam_api64.dll` next to the exe by itself.
- **Testing multiplayer over Steam** needs two Steam accounts on two machines: one Steam client
  cannot run two copies of a game. The ENet tests stay the automated coverage. `tools/steam_spike/`
  (`build.ps1` zips a test kit) measures join, peer ids, RTT and channel-3 throughput between them.
- **Steam drops what does not fit its send buffer, silently.** Past ~512 KB queued on one
  connection, reliable RPCs vanish while `rpc_id` still returns `OK` (measured, Phase 0). Never queue
  a large payload in one frame on the Steam peer; keep it chunked and paced.
- **The Steam depot** is built by `tools/steampipe/build.ps1` (release export, depot check, VDFs,
  `steamcmd` upload once there is an App ID; `tools/steampipe/README.md`). The export preset leaves
  `tests/`, `tools/` and `addons/musicster_tuning/` out of the `.pck`.
- **Upgrading:** download the `gdextension-plugin` asset of a newer Codeberg release
  (`codeberg.org/godotsteam/godotsteam/releases`), replace the files under `win64/` and `osx/` (and
  the version line of the `.gdextension`), check the compatibility table in its readme, run the suite.
  Never install the ExpressoBits `SteamMultiplayerPeer` extension next to it: same class names.

### Verification Baseline

Musicabanda adds `test_musicabanda_rules.tscn`, `test_musicabanda_scene.tscn` and
`test_musicabanda_network.tscn`. The network harness uses two ENet processes on
UDP 17780 with user arguments `--banda-host` / `--banda-client`; add `--banda-hardcore`
to both to test private drafts, suspended listening time and naming expiry. Export
the scene harness as the temporary main scene for visual QA, restoring project.godot
afterwards, and use `--banda-screenshots=<absolute directory>` for screenshots.

MusicQuiz adds `tests/test_musicquiz_rules.tscn`, `test_musicquiz_flow.tscn` and
`test_musicquiz_scene.tscn` (scoring, private projections, invalid submissions,
deadlines, bots, rematches, podium and settings). `test_musicquiz_network.tscn`
runs real loopback ENet: launch two processes, respectively with user arguments
`-- --quiz-host` and `-- --quiz-client` (UDP 17779). Both exit 0 on success.
For visual QA, temporarily select `test_musicquiz_scene.tscn` as the main scene,
export to a scratch path, then restore `project.godot`. Run the exported executable
with `-- --quiz-screenshots=<absolute directory>` to save proposal, guessing,
results and podium PNGs. Standard export templates disable command-line scene
overrides. This test creates and deletes a synthetic fixture in `user://` so it
works without depending on the user's decks or raw JSON in the pack.
For an optional live AAC verification from the source project, pass
`-- --quiz-live-preview` to `test_musicquiz_scene.tscn`; it checks that ASCOLTA
downloads/decodes a tracked preview before committing the choice. The ENet test
now rotates the chooser between host and guest and exercises private preview RPCs.

The players' own MP3s (`docs/LOCAL_MUSIC_PLAN.md`) add `test_local_import`, `test_year_resolver`,
`test_song_genre`, `test_mp3_clip` and `test_track_relay`. No binary fixture is in the repo: the MP3s are synthesised by
`tests/mp3_fixtures.gd` (silent Layer III frames with hand-built ID3 tags), and the scans run on a
scratch folder under `user://` that the suite removes. **No test touches the network**: a suite that
can reach MusicBrainz sets `MusicBrainzClient.enabled = false` (no request, no cache), and the
answers `test_year_resolver` parses are real ones saved in `tests/fixtures/musicbrainz/`.
`test_track_relay` runs two ENet processes on UDP 17784 (`--relay-host` / `--relay-client`, in
`MULTI_PROCESS`); its client fails if the received bytes hold a title, an artist, a file name, a
path or a tag marker. To try a real folder, run the game, open the deck builder and use I MIEI FILE;
the year check then does talk to the live MusicBrainz API (one request every 1.1 s).

Verification is done in this order:

```powershell
# 1. everything parses and every autoload boots
Godot_v4.7.2-stable_win64.exe --headless --path godot --quit
# 2. every test suite (about 3 minutes); add `-- --only=card,theme` to run a subset
Godot_v4.7.2-stable_win64.exe --headless --path godot --script res://tests/run_all.gd
# 3. the game itself
Godot_v4.7.2-stable_win64.exe --path godot
# 4. anything visual, in a real export (see §3)
```

`godot/tests/` contains one self-checking scene per area — open a `.tscn` and run it, or
run them all with `tests/run_all.gd`:

- **Discovery is automatic**: every `tests/test_*.tscn` is a suite. A new test needs no
  registration unless it needs several processes (the ENet harnesses above): those are
  declared in `run_all.gd`'s `MULTI_PROCESS` table with the user arguments of each process.
- **One process per suite**, killed after 120 s. Pass/fail is the exit code, so a suite must
  end with `get_tree().quit(0 or 1)`; the runner repeats the suite's `[FAIL]` lines.
- **Crash on exit, retried once.** About 1-2 % of Godot 4.7 processes on Windows end with
  `0xC0000005` (access violation) *after* the suite printed its result and quit — in engine
  teardown, with no backtrace, in parallel and in sequence alike. A run that ends that way with
  no `[FAIL]` line is rerun once and shown as `[RETRY]`; the summary lists the suites that passed
  only on the retry. A crash that repeats, or a `[FAIL]`, still fails. A failure without a
  `[FAIL]` line prints the exit code and the last lines of output.
- **Settings isolation**: the runner passes `-- --isolated-settings`, so `SettingsManager`
  starts from its declared defaults and never writes `user://settings.json`. A suite that
  reads settings and may also be run on its own should start with
  `SettingsManager.persistence_enabled = false` and `SettingsManager.reset_to_defaults()`
  (see `test_drag_drop_toggle.gd`).
- **Data isolation**: a suite that starts a match sets `GameSession.selected_deck_path` to a
  bundled deck or a `user://` fixture, never relying on the developer's decks folder.

---

## 4. Coding Conventions & Best Practices

1. **Explicit Typing Everywhere**: Always specify types for variables, parameters, and return types (`func on_clicked(idx: int) -> void:`).
2. **Never Style a Control Inline**: add a `theme_type_variation` to the Control and let the theme decide how it looks — `godot/themes/neo-dark.tres` (Neo Punk, the main and default theme) and its light variant `neo-light.tres`; declare a new role in both. `theme_override_colors/*`, `theme_override_font_sizes/*` and `theme_override_styles/*` are forbidden in scenes — they were the source of 561 drifting overrides. `theme_override_constants/*` (margins, `separation`) is fine: those are per-container layout metrics, not design. The full role vocabulary and the rules are in `docs/ARCHITECTURE.md` §5.
3. **Robust Node Resolution**:
   - Avoid fragile static node paths that break when UI layouts change.
   - Use `find_child("NodeName", true, false)` with null checks or unique node names (`%NodeName`) in scene trees.
4. **Audio Safety & Spoiler Prevention**:
   - Live card audio is downloaded and decoded in RAM by `AudioDirector.gd` through the `aac_audio` GDExtension. Nothing is written to disk and no external process is started.
   - The server only broadcasts the audio stream URL during the listening turn; card title, artist, and year are never sent to clients until the card is revealed.
5. **Balatro Styling Rules**:
   - High-contrast white/light text with dark drop shadows (`BalatroTextLight`).
   - Procedural musical note pips (`♪`, `♫`, `♩`, `♬`) instead of traditional playing card suits.
   - 3D bevels with distinct pressed and disabled states on all interactive buttons.
