# Refactor plan: reusable components and editor-tunable juice

Branch: `agents/refactor-ideas` · Written 2026-10-16 · Status: **Phases 0 and 2 done (2026-10-16), Phases 0 to 9 all done (2026-10-17); awaiting the owner's visual check before any merge**

This plan comes out of a full audit of `godot/` (game scenes, UI components, overlays, themes,
core singletons). It has two goals, set by the owner:

1. **Many reusable components.** Today the same behaviour is rewritten per scene: the pause
   RPCs three times, the pop/punch/flash animation five times, the button juice four times,
   the track row three times.
2. **Every visual setting and every juice parameter in a convenient place in the editor**, so
   developers and artists can see at edit time how things will look and move, without
   starting a match.

Every phase below is independent enough to ship on its own, in this order. Nothing here
changes a game rule: the server stays the sole authority (`AGENTS.md`, invariant 1).

---

## 0. Baseline (measured at the start)

| Metric | Value | Where |
| :--- | ---: | :--- |
| `const` declarations in game scripts | 417 | `scenes/`, `core/`, `data/` (tests excluded) |
| `@export` declarations | 148 | of which 28 in `CardLook.gd` alone |
| `Color(...)` literals in GDScript | 145 | `BackgroundRenderer` 19, `TurnClock` 12, `TimelineSlot` 7, … |
| HUD components with tunables and **0** `@export` | 6 | `PlayerSeat`, `PhaseBanner`, `TurnClock`, `TokenWallet`, `PowerCard`, `ActiveEffectsStrip` |
| Hover/pop/punch/flash implementations | 5 + 4 button-juice copies | see §2 |
| `GameScene.gd` | 2598 lines, 126 functions, 34 `@rpc` | five systems in one file |
| Pause/exit code duplicated across the three modes | ≈ 330 lines × 3 | `GameScene`, `MusicabandaScene`, `MusicQuizScene` |
| Nodes built with `.new()` in overlays | 88 in 7 modals | `DeckBuilderModal` 20, `CollectionModal` 20, … |
| Scripts picking colours by theme **name** | 4 | `TimelineSlot`, `TimelineView`, `MusicBackground`, `LobbyScene` |
| `Color(...)` literals in the two shipped themes | ≈ 1130 | `neo-dark.tres` 585, `neo-light.tres` 546, no shared palette |

**Already right, and the model to copy:** `CardLook` (a `@tool` Resource with inspector
groups), `BaseModal` + `ModalHeader` (13 overlays share them), the `@tool` drawn widgets that
read `get_theme_color()` (`CassetteArt`, `VuMeter`, `CornerMarks`, `VinylMark`, …), and the
theme contract tests.

**Done before this plan:** the old `neo`, `retro` and `neo-cool` themes were archived in
`themes/_archive/`; `neo-dark` (default) and `neo-light` are the only shipped themes.

---

## 1. Design principles (apply to every phase)

These are what make the code extensible later rather than just shorter now.

1. **Composition over inheritance.** A shared behaviour is a *child node* (or a Resource) that
   a scene adds, not a base class it must extend. A scene can use one, several or none, and
   a fourth game mode does not inherit two thousand lines it half-needs.
2. **Data in Resources, behaviour in scripts.** Numbers an artist would tweak (durations,
   scales, amplitudes, colours) live in a `@tool` Resource with `@export_group`s and
   `##` doc comments — the `CardLook` pattern. Scripts read them; they never restate them.
3. **One default, local override.** Every component exports `juice: JuiceProfile` (or its
   Resource) and falls back to the project default when empty. Restyling the whole game is
   one file; restyling one node is one inspector field.
4. **Leaf components do not reach out.** A widget gets its data through `setup()`/properties
   and reports through signals. No `get_parent()`, no `/root/...`, no autoload calls from
   inside a leaf widget — that is what blocks `@tool` previews (autoloads do not exist in the
   editor) and reuse in another scene. Services are injected by the scene that owns them.
5. **Theme decides colour.** A colour that is design comes from `get_theme_color()` on a
   theme type, declared in both `neo-dark.tres` and `neo-light.tres`. A colour that is data
   (a player's colour) is passed in. Code never asks *which* theme is active.
6. **Previewable.** Every visual component is `@tool`, guards runtime-only code with
   `Engine.is_editor_hint()`, and offers a preview state plus `@export_tool_button`s that
   trigger its animations in the editor.
7. **A contract test per rule.** Each phase adds a check (in the style of
   `test_theme_system`) so the rule cannot silently regress: no juice `const` in migrated
   files, no `is_light_theme()` in scenes, no `Color(` in `_draw` scripts outside an
   allowlist, and so on.

---

## 2. Phases

### Phase 0 — Safety net (small, first) — DONE

> **Outcome (2026-10-16):** `tests/run_all.gd` runs 31 runs (28 single-process suites + 3
> ENet host/client pairs), **31/31 green, ≈ 3 min**. Four suites that failed only because of
> the developer's machine state were fixed: `test_drag_drop_toggle` (saved settings),
> `test_card_look` (stale colour copies in the authored card materials, now removed from both
> looks and checked for every shipped look), `test_mystery_card_verdict_flight` (relied on the
> first deck in the user's decks folder), and the two ENet harnesses (they need two
> processes; the runner launches them as pairs, including the Musicabanda hardcore variant).

- **Test runner.** `godot/tests/run_all.gd` (`extends SceneTree`): runs every
  `tests/test_*.tscn` headless, prints one line per suite and a total. There is no CI, so this
  is the one command to run before and after every refactor step.
- **Test isolation.** `test_drag_drop_toggle` reads the developer's real `settings.json` and
  fails when `drag_drop_enabled` is saved as `false`. Give `SettingsManager` an overridable
  settings path (or a `reset_to_defaults()` for tests) and use it in the suite.
- **Known failure.** `test_card_look`: *"the authored material does not keep its own copy of
  the colours"* fails on `main` too. Investigate and fix (or correct the assertion) so the
  baseline is green.

**Done when:** `run_all` is green on a clean checkout with any `settings.json`.

### Phase 1 — Juice foundation: `JuiceProfile` + `Juice` + `ButtonJuice` — DONE

> **Outcome (2026-10-17):** `data/juice/default.tres` holds every animation number of the
> migrated files; `core/Juice.gd` turns specs into channel-keyed tweens; `ButtonJuice` replaces
> `_bind_juicy_button` and the Lobby copy and now also juices Musicabanda and Quiz.
> Differences from the sketch below: the profile has **one group class per component**
> (`SeatJuice`, `ClockJuice`, … in `data/models/juice/`) instead of six flat groups — a new
> component is a new class, not a longer file, and two people never edit the same group;
> `PulseSpec` was added for the looping breaths; `ShakeSpec` is a hand-drawn offset list (exact
> replay of today's shakes) rather than amplitude/frequency/decay. Migrated: the six HUD
> components plus `TimelineSlot`, `Card`/`PowerCard` hover, `BaseModal`, `StartCountdown`,
> `GameOverPodium`, GameScene drag springs/flights/burn, Quiz option emphasis, table feel.
> Numbers and curves are unchanged; the deliberate behaviour changes are that a new tween on a
> channel kills the old one (game buttons no longer stack tweens, `BaseModal.close()` twice
> closes once) and a `TimelineView` row's tilt is local, not global.
> `tests/test_juice_profile.tscn` guards it; `run_all` is green (33 runs).

**Problem.** Pop/punch/flash/shake are re-implemented in `PlayerSeat`, `TokenWallet`,
`ActiveEffectsStrip`, `TurnClock`, `PhaseBanner` and `PowerCard`, with the same constants
copied (`POP_FROM` ×3, `FLASH_GAIN` ×2, `TICK_PUNCH_SCALE` ×2). Card hover exists twice
(`Card.gd:704-751`, `PowerCard.gd:260-303`). Button juice exists in `GameScene.gd:2569` and
again in `LobbyScene.gd:117-201`; Musicabanda and Quiz have none.

**Build:**

- `data/models/juice/` — small `@tool` Resources, one per effect, each with a doc comment
  per field:
  - `TweenSpec` (duration, transition, ease, delay) — the building block.
  - `PopSpec` (from scale, overshoot, `TweenSpec`), `PunchSpec` (scale, in/out specs),
    `FlashSpec` (gain colour, duration), `ShakeSpec` (amplitude, frequency, decay, axis),
    `HoverSpec` (scale, lift, shadow offset), `SpringSpec` (decay rate for the
    `_exp_decay_*` drag follow).
- `JuiceProfile` (`@tool` Resource) groups them by *use*, not by effect:
  `Buttons`, `Cards`, `HUD`, `Modals`, `Drag & Flight`, `Table feel`. New effects are new
  fields; old `.tres` files keep loading with the new defaults.
- `data/juice/default.tres` — the one project-wide profile. `JuiceProfile.get_default()`
  loads and caches it.
- `core/Juice.gd` — `class_name Juice`, **static** helpers, not an autoload:
  `Juice.pop(node, spec)`, `punch`, `flash`, `shake`, `hover_in/out`. Each returns its
  `Tween` and kills the previous tween of the same kind on that node (stored in node meta),
  which removes the tween fights that the DeckView zoom bug came from.
- `scenes/ui/components/ButtonJuice.gd` — a `Node` you drop under any `BaseButton`. It
  connects hover/press itself and reads `juice.buttons`. Replaces `_bind_juicy_button` and
  the Lobby copy; Musicabanda and Quiz get it for free.
- **Table feel:** `PlacedCard.rotation_enabled` / `max_rotation_variation` (`static var`
  written by `GameScene`) move into `JuiceProfile.table`. `PlacedCard.calc_*` take the
  values as parameters, so the data model stays free of global state.

**Migrate:** the six HUD components, `Card`/`PowerCard` hover, `BaseModal` open/close,
`StartCountdown`, `GameOverPodium` pop, the drag spring and flight durations in `GameScene`.

**Contract test:** migrated files declare no `const` matching
`_TIME|_SCALE|PUNCH|POP_|FLASH|SHAKE|WOBBLE|SQUASH`, and no file other than `ButtonJuice`
connects hover tweens to buttons.

### Phase 2 — Editor previews — DONE

> **Outcome (2026-10-16, done before Phase 1 at the owner's request):** the seven components
> are `@tool` and previewable; `scenes/ui/components/EditorPreview.gd` holds the shared contract
> (inert until `preview_enabled`, public API only, no autoloads) and a `Driver` that re-applies a
> preview when an inspector value changes, so `preview_*` fields stay plain exports.
> `tools/juice_showcase.tscn` shows 17 instances; `tests/test_editor_previews.tscn` (66 checks)
> guards the contract. Verified in a headless editor: previews apply in the showcase, the
> components stay inert inside `GameScene.tscn` / `MusicabandaScene.tscn`, no scene is modified.
> Differences from the sketch below: no single `preview_state` enum (each component exposes the
> fields its public API takes, which keeps the preview honest), button labels without symbols,
> and the three game scenes are **not** `@tool` — they become previewable through their parts
> in Phases 5–6. The buttons replay today's constants; Phase 1 will move those into
> `JuiceProfile` without touching the previews.

**Problem.** `PlayerSeat`, `PhaseBanner`, `TurnClock`, `TokenWallet`, `PowerCard`,
`TimelineSlot`, `ActiveEffectsStrip` and the three game scenes are not `@tool`: nobody can see
a pop, a panic shake or a compact seat without playing.

**Build:**

- Make each component `@tool`. Runtime paths (`SoundManager`, `GameSession`, network) go
  behind `Engine.is_editor_hint()` or are injected (principle 4).
- Each gets a `@export_group("Preview")` with a `preview_state` enum (e.g. `PlayerSeat`:
  idle / active / listening / KO / compact; `TurnClock`: listening / betting / panic / paused)
  and `@export_tool_button` actions (`"▶ Pop"`, `"▶ Punch"`, `"▶ Shake"`, `"▶ Panic"`).
  Preview state is never saved into gameplay: it is applied only in the editor.
- `tools/juice_showcase.tscn` — every component side by side, wired to one `JuiceProfile`.
  An artist edits the profile and presses the buttons; that is the tuning workflow.

**Contract test:** every script in `scenes/ui/` whose scene is listed in the showcase is `@tool`
and instantiates in the editor without errors (run headless with `--editor` hint emulation
or by instancing under a `@tool` harness).

### Phase 3 — Colours from the theme, never from code — DONE

> **Outcome (2026-10-17):** no script under `scenes/` asks which theme is active and
> `ThemeManager.is_light_theme()` is gone. New theme types, declared with the same items in
> both shipped themes: `TimelineSlot` (rest, highlight, plus_rest), `DashedUnderlay` (outline),
> `TurnClock` (chassis, fills per mode, borders), `VuMeter`, `IconGear`, `TableBackground`
> (MusicBackground base colour + `light_material` constant, BackgroundRenderer palette) and new
> `profile_*` items on the existing `CassetteArt` type (no separate `Cassette` type). Scripts
> read `get_theme_color()` and refresh on `NOTIFICATION_THEME_CHANGED`. Values are today's,
> except the few literals that used the retired ink `#101010` / cyan `#00F0FF`, which now use
> the palette ink and cyan (as `test_theme_system` requires). The Lobby's dead theme-name
> branch was removed. `tests/test_theme_colours.tscn` guards it.

**Problem.** `TimelineSlot.gd:130-155`, `TimelineView.gd:524`, `MusicBackground.gd:52,80`
and `LobbyScene.gd:51` branch on the theme name; `BackgroundRenderer`, `TurnClock`
(`:144-175`), `IconGear` and `CassetteProfile` hardcode colours in `_draw()`.

**Build:**

- New theme types with colour/constant entries in **both** shipped themes: `TimelineSlot`
  (rest, highlight, plus, rest alpha), `DashedUnderlay`, `TurnClock` (chassis, fill per mode,
  panic, border), `TableBackground`, `IconGear`, `Cassette`. The neo-light purple slot
  becomes a theme value instead of a code branch.
- Scripts read `get_theme_color()` / `get_theme_constant()` and redraw on
  `NOTIFICATION_THEME_CHANGED` (no `ThemeManager.theme_changed` subscription needed).
- Delete `ThemeManager.is_light_theme()` once unused.

**Contract test:** no `is_light_theme` or `active_theme_name ==` under `scenes/`; no
`Color(` in scripts that implement `_draw()` except an explicit allowlist (debug guides).

### Phase 4 — Reusable overlay widgets — DONE

> **Outcome (2026-10-17):** the seven widgets below exist as `.tscn` + `@tool` script and
> replace the code-built rows of DeckBuilder/Collection/DeckView (`TrackRow`, `PreviewPlayer`,
> `SearchField`), Settings/GameRules (`SettingRow`, which absorbed `RuleStepper`), PlayModal,
> WaitingRoom and SinglePlayer (`ListRow`, `ModeTile`) and the two pip pulses (`PulsePips`,
> timing in `JuiceProfile.modals`). New theme role `RowPlain` replaces a panel style the bot
> rows cleared in code. Deliberate differences: SettingsModal no longer re-applies settings
> or clicks when it opens; the DeckView preview retries after a failed download like the
> builder; the two Settings toggles sit above the dropdown grid. `GameOverPodium` rows were
> left in code (podium-specific). Done with 3 parallel **sonnet** subagents.
> `tests/test_overlay_widgets.tscn` guards it.

**Problem.** 88 nodes built in code across 7 modals; the track row is built three times
(`DeckBuilderModal:187`, `CollectionModal:368`, `DeckViewModal:167`), the preview-audio logic
twice (`DeckViewModal:235-308`, `DeckBuilderModal:868-880`), the pip pulse twice
(`PlayModal`, `RemotePauseOverlay`), slider rows by hand in `GameRulesModal`/`SettingsModal`.

**Build (each a `.tscn` + script under `scenes/ui/components/`, `@tool` where visual):**

| Component | Replaces | Extensible via |
| :--- | :--- | :--- |
| `TrackRow` | the three row builders | `mode` enum (library / deck / view) + signals (`play`, `add`, `remove`) |
| `PreviewPlayer` (Node) | both preview implementations | `play(card)`, `stop()`, `playing_changed` signal; owns duck/restore |
| `SettingRow` | slider/stepper + value label + changed dot | `kind` (slider / stepper / toggle), `format` callable |
| `ModeTile` | `SinglePlayerModal` per-mode buttons | takes a `BaseGameMode` |
| `ListRow` | LAN room row, roster row | slots for leading/trailing content |
| `PulsePips` | the two pip pulse loops | `JuiceProfile` |
| `SearchField` | hand-wired debounce timers | `debounce_sec`, `search_changed(text)` |

`BaseModal` reads its open/close animation from `juice.modals`.

**Contract test:** overlay scripts contain no `PanelContainer.new()`/`HBoxContainer.new()`
building a row (rows are instanced from scenes).

### Phase 5 — Match components shared by the three modes — DONE

> **Outcome (2026-10-17):** `PauseSync`, `MatchLifecycle`, `SeatsRowView` (+ `SeatModel`),
> `MatchClock` and `AdaptiveCardRow` are nodes of all three mode scenes (Classic, MusicQuiz,
> Musicabanda; Classic has no `AdaptiveCardRow`, its timeline scales differently) and the
> copies are gone; `StartCountdown` is now a scene node in all three. Fixed on the way: the
> Quiz and Musicabanda pause handler assigned to a parameter that shadowed the `paused` member;
> the pause RPCs trusted a peer id sent by the client (now the RPC sender); Quiz/Musicabanda
> `on_exit()` left the pause overlay open; Classic's host-lost handler did not call `on_exit()`
> and its `on_exit()` crashed when called twice. **Not changed:** `GameScene._player_left` still
> only logged (fixed after Phase 9, see the HANDOUT), the settings/exit modal pause hooks stay per scene, and
> `COMPACT_SEATS_FROM` is now one export (`compact_from`) with the same value. Difference from
> the sketch: card fitting stays in each scene (Quiz scales columns, Musicabanda the whole
> row) around the shared stepping rule, and `MatchLifecycle` does not handle ESC (the
> `OverlayManager` already does). Done by the lead
> alone: no subagent was needed. `tests/test_match_components.tscn` and
> `tests/test_pause_sync.tscn` (two ENet processes) guard it.

**Problem.** Seats, clock, countdown, adaptive card scale, pause, exit and disconnect are
written three times, and the copies have drifted: `GameScene._server_disconnected` does not
call `on_exit()`, the other two do; `GameScene._player_left` only prints.

**Build (child nodes; a mode scene adds the ones it uses):**

- `PauseSync` — all pause RPCs (`_request_pause` … `_sync_remote_pause`). Emits `paused(by)`
  / `resumed`; the mode decides what pausing means. Same node path on every peer, so its
  RPCs work as children.
- `MatchLifecycle` — exit, server disconnect, player left, ESC → exit modal. One behaviour
  for all modes (fixes the drift above).
- `SeatsRowView` — builds and refreshes `PlayerSeat`s from an array of `SeatModel`
  (`RefCounted`: peer, name, colour, status, score, tokens). Owns the compact threshold
  (`COMPACT_SEATS_FROM`, currently defined three times) as an `@export`.
- `MatchClock` — presenter over `TurnClock` with the mode/caption change cache.
- `AdaptiveCardRow` — the card scaling algorithm from Musicabanda/Quiz, exported
  min/max/step/base height.
- `StartCountdown` lives in each scene as a node (GameScene already does this; the other two
  build it in code).

The mode scenes keep their own rules and `_server_*` logic and feed these components data.
A fourth mode is then a rules script plus a scene that picks components.

### Phase 6 — Split `GameScene.gd` — DONE (target not fully reached)

> **Outcome (2026-10-17):** four scene-owned parts (child nodes of `GameScene.tscn`, handed the
> scene in `setup()`; `GameScene` gained a `class_name`), one commit each with the full suite run:
> `CardDragController` and `CardFlightAnimator` (the plan's two card parts), `HudPresenter` and
> `BettingController`. `GameScene.gd` went from 2152 to 1526 lines (blank lines included; ~1300
> without) — **not** the ~900 of the target: the turn flow, the verdict (`_broadcast_verdict`,
> ~140 lines), the naming flow, skip/trade, the bots and the RPC declarations are still there.
> Candidates for a next cut, in order of risk: a verdict presenter, the naming flow, skip/trade.
> Differences from the sketch: the parts are not reusable widgets — they read the scene's state
> and call back into it, because the turn state is one thing and splitting it would have meant
> rewriting the rules; the RPC declarations stay on the scene as one-line delegates (the wire
> protocol, names and paths, did not change); drag and flights are two parts that share the
> `top_level` hand-over instead of the plan's two ranges. Fixed on the way: the dropped
> `_drag_drop_rotation` (written, never read) and `tools/card_benchmark.gd` (a removed argument).
> Guards: `tests/test_game_scene_parts.tscn` (drag/flight/HUD behaviour, no moved function left
> on the scene, betting stubs stay one-liners, a line ceiling that only goes down) and
> `tests/test_classic_network.tscn` (a Classic turn between two ENet processes; the Classic
> betting RPCs had no network test before).

Presentation first, authority last. Each extraction is its own commit with the full suite run.

| Extract to | From (current lines) | Notes |
| :--- | :--- | :--- |
| `CardDragController` | 267-496 | drag, magnetism, drop, cancel shake; reads `juice.drag` |
| `CardFlightAnimator` | 915-965, 1636-1662, 1742-1812 | flights and reveal shake |
| `HudPresenter` | 2278-2598 | banner, action bar, clock (via Phase 5 parts) |
| `BettingController` | 1016-1573 | server and client halves stay together; host-only methods keep the `_server_` prefix and the same guards |

Target: `GameScene.gd` under ~900 lines, owning turn flow and the authoritative rules only.

### Phase 7 — Animations authored in the editor — DONE (with one deliberate change)

> **Outcome (2026-10-17):** `IntroTimeline` (a `@tool` Resource, `data/intro/default.tres`) holds
> the 22 `K_*` cues and every inline frequency, amplitude and colour of `IntroScene`; the scene
> is `@tool` and can be scrubbed in the editor with `preview_enabled` + `preview_time`.
> `FloatSway` replaces the Lobby's hand-written sway (logo, badge, sticker, cassette) and is
> shown in `tools/juice_showcase.tscn`. **Change from the plan:** no `AnimationPlayer` for the
> intro — its motion is formulas, not keyframes, so tracks would have meant baking hundreds of
> keys nobody can edit; the numbers are the resource and the time is scrubbable instead. The
> start-countdown and podium timings were already in `JuiceProfile` (Phase 1). Nothing changed
> visually: `tests/test_intro_timeline.tscn` compares 23 replayed moments with a golden file taken
> from the old code, and `tests/test_float_sway.tscn` pins the Lobby to the old formulas. Done
> by the lead alone (no subagent).

- `IntroScene`: the 22 `K_*` constants and inline frequencies become an `AnimationPlayer`
  timeline (property, method and audio tracks). Artists scrub it in the editor.
- `FloatSway` — a `@tool` component node (amplitudes, frequencies, phase per axis) that
  animates its parent. First user: the Lobby logo and subtitle (`LobbyScene.gd:102-115`).
- `StartCountdown` and `GameOverPodium` sequences read their timings from `JuiceProfile`
  or move to an `AnimationPlayer`.

### Phase 8 — One palette for both themes (largest, last) — DONE (generation included, off-palette tail remains)

> **Outcome (2026-10-17):** `ThemePalette` (`@tool` Resource) plus one palette per theme in
> `data/palettes/` (31 tokens for `neo-dark`, 28 for `neo-light`, found by clustering the colour
> literals of the real themes and named by role; they cover about 80% of the ~600 literals of
> each). `tools/theme_build.gd` does what the plan staged in two steps at once: the **check**
> (default, exit 1 when a theme is out of date) and the **generation** (`--apply`), plus
> `--new=<name>` to start a theme from a copy. Recolouring is text-level, so every StyleBox keeps
> its geometry, and each use keeps its alpha. The one idea the sketch lacked: after a token is
> edited the theme no longer contains the old colour, so the tool keeps `<theme>.worn.json`, the
> palette as last built, and matches literals against that. `tools/theme_scaffold.gd` is retired
> to `tools/_archive/` (its role list had drifted; `--new` copies the real one). The first
> `--apply` snapped 39 near-token literals (largest change 0.0020 of a channel, i.e. half an 8-bit
> step; no non-colour text changed). **Still open:** about 103 / 86 distinct off-palette colours per
> theme, mostly used once or twice; `tests/test_theme_palette.tscn` caps them so the tail only
> shrinks. Not checked by eye in the editor or a real match. Done by the lead alone.

- `ThemePalette` (`@tool` Resource): named colour tokens (ink, cream, cyan, yellow, pink,
  purple, slate, surfaces). One instance per theme: `palette_dark.tres`, `palette_light.tres`.
- `tools/theme_build.gd` (`EditorScript`) rewrites the colours of `neo-dark.tres` /
  `neo-light.tres` from their palette, keeping every stylebox's geometry. Step one is only a
  **check** (every colour in a theme belongs to its palette); generation comes after.
- Retire `tools/theme_scaffold.gd` into it.

### Phase 9 — Non-visual clean-up — DONE (retro path kept on purpose)

> **Outcome (2026-10-17):** `data/models/DeckManager.gd` is deleted. It was not just deprecated
> forwarding: 17 call sites used it, and its real content — reading a deck JSON — is now
> `Deck.load_json`; discovery, saving and deleting go to `DecksManager`. `SongLibrary` turned out
> *not* to duplicate `DecksManager` (the manager reads and writes the library file, the library is
> the in-memory search index), so it stays; the one thing they shared, the song key, is a single
> `Card.make_key` (which also frees `Card` from depending on the `SongLibrary` autoload).
> `SettingsManager.apply_settings()` is split into `apply_audio/display/theme/language`, and the
> settings modal's volume sliders, fullscreen toggle and theme picker call only their own part.
> **Retro code path:** kept, on purpose — it is exactly what restoring the archived retro theme
> needs; `docs/ARCHITECTURE.md` §4 "Data and settings clean-up" lists what to delete together if the
> archive is abandoned. `tests/test_data_cleanup.tscn` guards all of this. Done by the lead alone.

- Delete the deprecated `data/models/DeckManager.gd` (one letter from the `DecksManager`
  autoload); fold what `SongLibrary` duplicates into `DecksManager` or make it a true view.
- Split `SettingsManager.apply_settings()` into audio, display and theme parts.
- Decide the fate of the retro code path (`Card._using_retro`, `card_*_vintage` shaders,
  `BackgroundRenderer`, `tools/card_geom.gd`): keep while the archive may be restored, or
  remove with the archive.

---

## 3. How the work is run

- All work lands on `agents/refactor-ideas`, one phase at a time, in coherent commits that say
  *why*. A phase is merged to `main` only after Dr. GanjaWeed has checked it visually.
- Before every commit: `godot --headless --path godot --quit`, `tests/run_all`, and for anything
  visual a real export to a scratch path (the editor and the packed scene differ —
  `docs/DEVELOPER_GUIDE.md` §3).
- `docs/ARCHITECTURE.md` gains a "Juice & components" section in Phase 1 and is updated in the
  same commit as each phase. `docs/HANDOUT.md` gets an entry per phase.
- `.gd` files keep tabs; UI strings stay Italian; no emojis in game text.

## 4. Expected result

| | Before | After |
| :--- | :--- | :--- |
| Where an artist tunes juice | ~100 constants in ~20 scripts | one `JuiceProfile` in the inspector, live-previewed |
| Seeing an animation | start a match | press a button in the inspector / showcase |
| Light vs dark colours | code branches on the theme name | theme entries in both `.tres` |
| Adding a game mode | copy ~1000 lines of a scene | rules script + scene picking components |
| `GameScene.gd` | 2598 lines | ≲ 900 lines |
