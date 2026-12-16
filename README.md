# Musicster

> Guess the track, rebuild the timeline.

Desktop music card game built with **Godot Engine 4.7**, **typed GDScript**, and a custom **C++ GDExtension**. Listen to a track, guess its release year, and place it in chronological order on your timeline. First player to reach **10 cards** wins.

Version: **v0.1.1g** · Windows, Linux, and macOS · single-player and LAN multiplayer · Italian in-game UI.

---

## Documentation

| Document | Audience | Language |
| :--- | :--- | :---: |
| [`docs/USER_GUIDE.md`](docs/USER_GUIDE.md) | **Players.** Installation, rules, controls, multiplayer, troubleshooting. | IT |
| [`docs/DEVELOPER_GUIDE.md`](docs/DEVELOPER_GUIDE.md) | **Developers.** Build, tests, code recipes, style guide, debugging. | EN |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | **Developers.** System architecture and extension guidelines. | EN |

**Quickstart**

```bash
# Open and run the project in Godot 4.7+
godot --editor --path godot
```

To export a standalone build: **Ctrl+A -> Export** (`Windows Desktop`, `Linux`, or `macOS` presets in `godot/export_presets.cfg`). Full instructions are in [`docs/DEVELOPER_GUIDE.md`](docs/DEVELOPER_GUIDE.md).

---

## How to play

Each turn you listen to a track from the cassette player, place it on your timeline, and flip the card to reveal whether the placement was correct.

Players start with **2 tokens** (max 5) and **one face-up anchor card** marked with `*`. Every new card must be placed newer than the card to its left and older than the card to its right.

> **Same-year rule**: two tracks released in the same calendar year can be placed in any relative order — a 1980 track is valid both before and after another 1980 track.

You have **30 seconds** to place the card and can adjust its position before reveal. If the timer expires without a placement, the card is discarded.

Complete rules, button costs, opponent betting, and timers are documented in [`docs/USER_GUIDE.md`](docs/USER_GUIDE.md).

---

## Visual & UI design

- **Poker table & CRT feel**: dark felt shader (`#0C1610`) with animated swirl, diamond pattern, horizontal scanlines, and vignette.
- **3D mechanical buttons**: beveled edges, specular highlight, drop shadow, and physical press feedback.
- **Procedural musical suits**: vector note pips instead of standard card suits.
- **Vintage cassette player**: Hi-Fi chassis with screws, dual rotating reels, LED status badges, stereo 8-segment VU meters, and `ASCOLTA` / `PAUSA` controls.
- **Chips & confetti**: animated betting tokens and confetti on successful reveals.
- **Typography**: `m6x11.ttf` (HUD UI) and `SpaceGrotesk` (headings), both with Latin-1 support for Italian accents.

---

## Repository structure

```text
musicster/
├── .github/workflows/ci.yml # GDExtension builds (Linux/Win/macOS), Godot checks, exports
├── godot/                   # Godot 4.7 project
│   ├── project.godot
│   ├── core/                # Autoloads: audio, networking, theme, rules, session
│   ├── data/                # Models (Card, PlacedCard, Deck) and theme/look resources
│   ├── scenes/              # app/ (Main, Lobby, WaitingRoom, Game), ui/, overlays/
│   ├── themes/              # Project themes and theme_type_variation styles
│   ├── tests/               # Test scenes
│   ├── src/aac_audio/       # C++ GDExtension: in-RAM AAC decoding via OS codecs / FFmpeg
│   └── bin/                 # Compiled extension binaries + aac_audio.gdextension
├── tools/                   # Deck builder (Node.js) and helper scripts
└── docs/                    # User guide, developer guide, architecture docs
```

---

## Main commands

| Command | Purpose |
| :--- | :--- |
| `godot --editor --path godot` | Open the project in the Godot editor |
| `godot --path godot` | Launch the game |
| `godot --headless --path godot --quit` | Verify scripts and resources load without errors |
| Export via `Windows Desktop` / `Linux` / `macOS` | Build executable + `.pck` + native `aac_audio` library |
| `scons` in `godot/src/aac_audio/` | Compile the `aac_audio` C++ GDExtension |

> **Compiled native binaries are gitignored**: after cloning, either build `libaac_audio` locally with SCons (see [`docs/DEVELOPER_GUIDE.md`](docs/DEVELOPER_GUIDE.md)) or download the prebuilt artifacts from GitHub Actions.

---

## Deck JSON format (`user://decks/*.json`)

No decks are bundled with this repository; players create or import their own decks via the in-game DeckBuilder, local MP3 files, or JSON files:

```json
{
  "name": "Example Deck",
  "listname": "Example Deck",
  "description": "Example JSON structure for user-created decks.",
  "cards": [
    {
      "year": 1951,
      "artist": "Nat King Cole",
      "title": "Unforgettable",
      "url": "https://audio-ssl.itunes.apple.com/itunes-assets/.../mzaf_....plus.aac.m4a",
      "artUrl": "https://is1-ssl.mzstatic.com/image/thumb/.../100x100bb.jpg",
      "genre": "Pop"
    }
  ]
}
```

- Tracks do not have a numeric `id`: track identity is derived from normalized artist + title and its `url`.
- `year`: release year used by placement validation rules.
- `url`: direct HTTP audio URL (decoded in RAM without writing temporary files to disk; YouTube links are not supported).
- `artUrl` *(optional)*: cover image fetched and displayed **only after** reveal to avoid spoilers.
- `genre` *(optional)*: genre metadata (`primaryGenreName` or MusicBrainz tag).

Deck parsing lives in `godot/data/models/Deck.gd` (`Deck.load_json`); deck directory and library management lives in `godot/core/DecksManager.gd`.

---

## Architecture overview

```text
+-----------------------------------------------------------------+
|                    MUSICSTER (Godot 4.7)                        |
+------------------------------+----------------------------------+
|         CLIENT (UI)          |      LISTEN SERVER (Host)        |
|  - Control/Theme UI          |  - GameScene: authoritative state|
|  - AudioDirector (HTTP +     |  - Turn rules, betting, steals,  |
|    in-RAM decoding)          |    and token economy             |
|  - ENetMultiplayerPeer (UDP) |  - ENetMultiplayerPeer (UDP 7777)|
|  - Input, SFX, chat          |  - Cards, decks, resolution      |
+------------------------------+----------------------------------+
```

- **Languages**: Explicitly typed GDScript + custom C++ GDExtension (`aac_audio`) via `godot-cpp`.
- **Rendering**: Godot 4.7 Forward+, 1920x1080 base canvas with `canvas_items` stretch.
- **Networking**: ENet listen server on UDP `7777`; LAN broadcast discovery (`LanDiscovery.gd`, port `7778`).
- **Audio**: Audio previews are downloaded into RAM and decoded natively in memory — AudioToolbox on macOS, Media Foundation on Windows, and FFmpeg (`libavformat`/`libavcodec`/`libswresample`) on Linux — with no temporary files on disk and no external player processes.
- **CI**: GitHub Actions compiles `aac_audio` for Linux, Windows, and macOS, runs headless Godot 4.7.2 smoke tests, and produces exported builds for all three platforms.

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) for the full design and extension guidelines.

---

## Verification

```bash
# 1. Headless script & resource check
godot --headless --path godot --quit

# 2. Scene loading & look-profile contract checks
godot --headless --path godot res://tests/test_scene_loading.tscn
godot --headless --path godot res://tests/test_look_profile.tscn
```

---

## License

**Non-commercial study and portfolio project.** No bundled music decks or copyrighted audio tracks are included or redistributed in this repository (players build their own decks via the DeckBuilder or local audio files; previews are streamed strictly in RAM without saving to disk). Graphics, cards, and game UI elements are generated procedurally at runtime, except interface icons (`godot/assets/textures/ui/icons/`, [Lucide](https://lucide.dev), ISC license included in that folder) and genre icons (`godot/assets/icons/genres/`, also Lucide — see `LICENSES.md`).
