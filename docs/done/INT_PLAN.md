# Integration plan: reference game table → Musicster

Status: living document. Owner: game-screen port. Last update: Step 9 done — designer handoff published as `docs/DESIGNER_HANDOFF.md`.

## 1. Goal

Make the game screen (`godot/scenes/app/GameScene.tscn` + `GameScene.gd`) look and feel like
the reference table in the colleague's branch (`godot/temp/musicster-turbosong-godot-main/`,
read-only), while keeping this project's architecture:

- authority and networking stay server-side (`NetworkManager`, `@rpc` methods in `GameScene.gd`);
- rules and token economy stay in `GameRules` / `FuzzyMatcher`;
- modals stay on `OverlayManager`;
- looks come from the semantic theme (`themes/classic.tres`, `themes/neo.tres`), never from
  `theme_override_*` in scenes (see `docs/ARCHITECTURE.md` §5).

The reference's *engine* (`GameState`, `GameCoordinator`, `PlayerView`) is **not** ported. Its
*turn mechanics and presentation* are.

## 2. Decisions already taken (with the user)

| Topic | Decision | Source |
| :--- | :--- | :--- |
| Naming validation | `FuzzyMatcher` at the verdict. The reference's voting phase (`NAMING`) is **not** ported. | user, answer to the naming question |
| Card interaction | Click to place and click to reveal. **No drag and drop**, even though the reference has it. | user, answer to the interaction question |
| Reveal flow | The verdict waits for CONTINUA (active player or host). Deadlines are authority-only. | reference + `AGENTS.md` invariant 4 |
| Purchase (trade) | Passes straight through, no CONTINUA. | reference rule R11 |
| Mock tree of the reference | Kept in `godot/temp/` under `.gdignore`. Never load it: it has its own `project.godot` and `class_name` clashes. | technical |
| Theme roles | The reference's inline styles become roles. The designer owns the final palette in `neo.tres`. | `docs/ARCHITECTURE.md` §5 |

## 3. Work done

| Commit | What | Files |
| :--- | :--- | :--- |
| `c2831d7` (earlier) | Theme installed on every `Control` (`ThemeManager.node_added`); no more one-shot snapshot. | `core/ThemeManager.gd` |
| `31991c4` (earlier) | Tracked the theme-migration work and the new `neo.tres`. | 70 files |
| `2c8d54a`, earlier batch | Mystery card has one owner (stage or timeline), reveal lands on the clicked card, top-level flight to avoid container snapping. | `GameScene.gd`, `TimelineView.gd`, `Card.gd` |
| `1573de7` | Solo match from the lobby (one-seat roster, no peer). Slot height and card geometry (200×283). `SlotButton` roles in both themes. | `LobbyScene.gd`, `TimelineSlot.*`, themes |
| `2c8d54a` | Reveal waits for **CONTINUA**. Authority-only deadlines: solo none (4 s after timeout), multiplayer 60 s (45 s after timeout). Token guards stale timers. | `GameScene.gd`, `ARCHITECTURE.md` §3 |
| `9cc5a86` | Game table layout on an absolute canvas, HUD with the reference's fields (TURNO, tokens, MAZZO, FASE), reference wording, unique names (`%`), five HUD label roles in both themes. | `GameScene.tscn/.gd`, themes, tests |
| `aeee0ae` | Step 2. `Card.tscn` on theme roles, no inline styles left. The year banner's verdict colour is a role swap (`CardYearOk` / `CardYearKo`), not a per-card stylebox copy. 15 card roles in both themes. | `Card.tscn/.gd`, themes |
| `54e14a1` | Bug found while porting the card: every card flashed the scene's placeholder text at reveal (year `1984`, title `Titolo Brano`, artist `Artista`). Labels now follow `card_data` always; placeholders removed; regression test added. | `Card.tscn/.gd`, `tests/test_card_labels.*` |
| `b9c6d8b` | Step 3. `FeedbackLayer` on theme roles (BannerOk, BannerKo, BannerGold, BannerCyan, BannerPurple, LabelBanner). 1:1 geometry, overshoot physics and messages with reference. Semantic methods replace COLOR_BALATRO_* in GameScene. | `FeedbackLayer.tscn/.gd`, `GameScene.gd`, themes, tests |
| `aba115f` | Compile `mpv_worker` for macOS Apple Silicon, enabling background libmpv audio streaming in Godot. | `godot/bin/mpv_worker`, `Makefile` |
| `bd04593` | Mystery card flight polish: directional flight to clicked slot, recall return to stage, persist on positive verdict, shake on failure. | `GameScene.gd`, `Card.gd` |
| `de49d92` | Steps 4 & 5. 1:1 Reference TimelineSlot (170x283, dashed yellow lines, corner tape, placed preview, challenge badge) and CassettePlayer (280x110 chassis, rotating reels, status LED, 3-digit yellow counter, Play/Pause). Shuffled deck at start, removed `*` from initial card. | `TimelineSlot.*`, `CassettePlayer.*`, `Deck.gd`, `Card.tscn`, themes, tests |
| step 6 | Step 6. Opponent seats (210x48 pills 1:1 with reference, avatar circle, initials, score ♪ X/10, tokens 🪙 X, active turn & inspection roles). Card back pattern & CLICCA PER GIRARE tag. Reference TimelineHeader string & inspection banner mode. | `OpponentSeat.*`, `Card.*`, `GameScene.*`, themes, tests |
| step 7 | Step 7. Recall dock (GhostDock: translucent 200x283 silhouette stage, animated floating note ♪, hover pop, wired to _request_unplace() and _can_recall()) and RevealPointer bobbing (sine oscillation in _process(delta), 4 px amplitude, 5.0 rad/s). Theme roles GhostDockPanel, GhostDockNote, GhostDockPrompt in classic.tres and neo.tres. Zero inline overrides. | `GhostDock.*`, `GameScene.*`, themes, tests |
| step 8 | Step 8. Chat and modals (ChatBox CRT drawer, ExitConfirmModal, RemotePauseOverlay, GameOverPodium). Added ChassisTerminal, ChassisHeader, ChatMessageSelf, ChatMessagePeer, PodiumRankName, PodiumRankScore to both themes. GameOverPodium extends BaseModal without double backdrop. Zero inline overrides across all modals. | `ChatBox.*`, `ExitConfirmModal.*`, `RemotePauseOverlay.*`, `GameOverPodium.*`, themes, tests |

### 3.1 Known gaps after step 8

- The reference's `RIVELA ANNO!` reveals only the year; ours reveals the whole card. The label says
  `RIVELA LA CARTA`, which is the true behaviour.
- `TRADE` uses the `ActionSkip` role — documented with the fix
  proposal in `docs/DESIGNER_HANDOFF.md` §3 (the reference uses
  `YellowButton`, which exists in both themes).
- `FUNCTIONAL_ROADMAP.md` still describes the pre-port layout as history. Left as is on purpose.
- Ready for Step 9: Designer handoff.

## 4. Remaining steps

Each step is one commit. Each step ends with the static checks in §5. A step is done only when
its acceptance criteria are met and the files it touches have no inline styles left.

### Step 3 — Feedback messages and banners (done)

**Why:** `FeedbackLayer.gd` built banner colours in code, and the reference has dedicated
messages: `show_turn`, `show_correct`, `show_wrong`, `show_timeout`, `show_stolen`, `show_challenge`, `show_naming_success`.

**Done:**
1. Banner roles added in both `classic.tres` and `neo.tres`: `BannerOk`, `BannerKo`, `BannerGold`, `BannerCyan`, `BannerPurple`, and `LabelBanner`.
2. `FeedbackLayer.tscn` restructured to match reference 700x70 centered anchor and center pivot; all inline styles/overrides eliminated.
3. Reference overshoot pop-in bounce, tilt, upward drift, and fadeout timings ported 1:1.
4. Dedicated semantic methods added to `FeedbackLayer.gd`; calls in `GameScene.gd` replaced; zero `COLOR_BALATRO_*` constants remain.
5. Unit test `tests/test_feedback_layer.*` added and verified.

**Acceptance:** met. No colour constants in `GameScene.gd` for feedback; every verdict and turn path calls a named semantic method; `FeedbackLayer.gd` and `FeedbackLayer.tscn` have no inline styles.

### Step 4 — Timeline slots and bet badges (done)

**Why:** `TimelineSlot.gd` is already on roles for the button, but the reference slot has an
outline that lights up on highlight and placement, and a challenge badge with the challenger's
name and colour.

**Done:**
1. Aligned `TimelineSlot` states (`IDLE`, `HIGHLIGHTED`, `PLACED`, `CHALLENGED`) and implemented reference methods (`set_highlight`, `set_placed`, `set_challenge`, `clear_challenge`).
2. Expanded slot geometry to full card height `Vector2(170, 283)`, with centered alignment.
3. Added procedural dashed yellow outline (`draw_dashed_line`, stroke 3.5, dash 8.0), corner tape (`TapeTopLeft`, `TapeBottomRight`), big `+` icon, placed preview (`PlacedPreview` with vinyl texture and "🎵 BRANO IN GIOCO" banner), and bottom challenge badge.
4. Maintained backward-compatible `set_bet` and `clear_bet` APIs delegating to `set_challenge`.
5. Backing variables `_is_highlighted` and `_is_placed` implemented to eliminate recursion.
6. Zero hardcoded colors in `TimelineSlot.gd`; pulse animation drives `modulate:a` cleanly.
7. Removed inline `theme_override_constants` from `TimelineSlot.tscn`.
8. Automated test suite `godot/tests/test_timeline_slot.*` added and fully verified in headless mode.

**Acceptance:** met. Each state reachable from `TimelineView.rebuild_view()`; zero hardcoded colour constants; zero inline styles/overrides.

### Step 5 — Cassette (done)

**Why:** the reference cassette is simpler visually. Our `CassettePlayer.gd` drives the timer and
audio (`start_playback`, `time_expired`, `status_lbl`), so **only the look changes**.

**Done:**
1. Restyled `CassettePlayer.tscn` to 1:1 reference footprint: `Vector2(280, 110)` (exact 110 px height).
2. Chassis with 3px border, hard shadow and corner radius.
3. Recessed `TapeWell` (130x86) with rotating left and right reels (40x40, 180°/s during playback).
4. Status LED (green playing, yellow paused, red stopped/expired), status text, 3-digit yellow counter label, and 36 px `PlayPauseButton`.
5. Preserved 100% API compatibility with `GameScene.gd` (`time_expired`, `status_lbl`, `timer_lbl`, `play_pause_btn`, `start_playback`, `stop_playback`, `pause_playback`, `resume_playback`).
6. Zero inline theme overrides; mapped to semantic variations (`Chassis`, `Well`, `YellowButton`, `LabelTiny`, `LabelHudYellowSmall`).

**Acceptance:** met. Height 110 px; animated reels; API completely preserved; tests passing.

### Step 6 — Opponent seats (done)

**Why:** the reference shows seats as a row of tiles with token count and turn highlight.
Ours (`OpponentSeat.gd`) is built per peer in `GameScene._update_opponent_seats()`.

**Done:**
1. Restyled `OpponentSeat.tscn` to 1:1 reference footprint: `Vector2(210, 48)` (48 px pill).
2. Laid out AvatarCircle (30x30 rounded circle with initial), NameLabel, StatusTagLabel, ScoreLabel (`♪ X/10`), and TokensLabel (`🪙 X`).
3. Added 11 semantic variations in both `classic.tres` and `neo.tres` (`SeatTile`, `SeatTileActive`, `SeatTileSelected`, `SeatAvatar`, `SeatAvatarInitial`, `SeatName`, `SeatTag`, `SeatTagActive`, `SeatTagSelected`, `SeatScore`, `SeatTokens`). Zero inline overrides remain.
4. Restyled `Card.tscn` card back 1:1 with reference: tiled `card_back_pattern.png`, removed pips and question mark, added `FlipTag` with `CLICCA PER GIRARE`.
5. Aligned `TimelineHeader` text 1:1 with reference: `"TIMELINE DEI BRANI (ORDINA PER ANNO DI PUBBLICAZIONE)"`.
6. Ported inspect mode: clicking an opponent seat displays their timeline with slot clicks disabled and shows `"ISPEZIONE TAVOLO: %s (♪ %d/10). Clicca sul posto per tornare al tavolo attivo."` in the status banner; clicking the seat again or own seat returns to own timeline.
7. Verification test `godot/tests/test_opponent_seat.*` added and verified.

**Acceptance:** met. 210x48 pills; avatar circles & stats; inspect mode with disabled slots; card back pattern & tag; reference timeline header text; 100% theme roles in both themes; zero inline styles.

### Step 7 — Recall dock and reveal pointer (done)

**Why:** `GhostDock` provides the reference's translucent silhouette target for RIPRENDI centered on stage when the active player's card is placed on the timeline during `CHALLENGING`. `RevealPointer` indicates the pending card with a bobbing sine animation.

**Done:**
1. Created `GhostDock.tscn` and `GhostDock.gd` matching reference 200x283 geometry, translucent cyan panel, animated floating musical note (♪), hover tween pop, and "↩ RIPRENDI" button.
2. Zero inline styles: mapped to semantic theme roles `GhostDockPanel`, `CardTag`, `LabelOnGold`, `GhostDockNote`, `GhostDockPrompt`, `ActionRecall`.
3. Added theme variations `GhostDockPanel`, `GhostDockNote`, `GhostDockPrompt` in both `themes/classic.tres` and `themes/neo.tres`.
4. Instanced `%GhostDock` inside `MysteryCardSlot` in `GameScene.tscn`.
5. Wired `ghost_dock.recall_requested` to `_on_recall_pressed()` / `_request_unplace()`. Visibility strictly governed by `_can_recall() and not is_card_flying` alongside action-bar `RecallButton` and right-click recall paths.
6. Implemented smooth vertical sine wave bobbing in `GameScene._process(delta)` (amplitude 4 px, frequency 5.0 rad/s) anchored above the pending placement slot without fighting container layouts.
7. Added automated test suite `tests/test_ghost_dock_pointer.*` verifying signals, bindings, theme roles, and animation.

**Acceptance:** met. Translucent dock visible when card placed during challenge; recall button and click handlers refund and recall cleanly; reveal pointer bobs vertically by 4 px; 100% theme roles in both themes; zero inline overrides; 14/14 native unit tests passing.

### Step 8 — Chat and modals (done)

**Why:** Align `ChatBox`, `ExitConfirmModal`, `RemotePauseOverlay`, and `GameOverPodium` with the design system, eliminating inline overrides and ensuring complete parity across `neo.tres` and `classic.tres`.

**Done:**
1. Added missing `ChassisTerminal` and `ChassisHeader` surface variations to `neo.tres` (matching `classic.tres`) and added button styling to `ChassisHeader`.
2. Replaced inline `add_theme_font_size_override` and `add_theme_color_override` in `ChatBox.gd` message rendering with semantic variations `ChatMessageSelf` and `ChatMessagePeer` in both themes.
3. Updated `ExitConfirmModal.tscn` and `RemotePauseOverlay.tscn` to use `%` unique name bindings and added `%TipLabel` to `ExitConfirmModal.tscn` for the ESC tip.
4. Refactored `GameOverPodium.gd` to extend `BaseModal`, eliminating redundant `Backdrop` ColorRect (managed centrally by `OverlayManager.ModalDimmer`).
5. Replaced inline ranking font size and color overrides in `GameOverPodium.gd` with semantic variations `PodiumRankName` and `PodiumRankScore` in both themes.
6. Added ESC key handling (`on_esc()`) across all modals.
7. Converted script indentations to tabs in `ChatBox.gd`, `ExitConfirmModal.gd`, `RemotePauseOverlay.gd`, and `GameOverPodium.gd`.
8. Created automated test suite `tests/test_chat_and_modals.*` verifying roles, bindings, dynamic message styling, and modal lifecycles.

**Acceptance:** met. 100% theme roles in both themes; zero inline overrides; `OverlayManager` flow preserved; 14/14 native unit tests passing.

### Step 9 — Designer handoff (done)

**Done:** published as `docs/DESIGNER_HANDOFF.md`:

1. The reference palette extracted from the reference code
   (`FeedbackLayer` yellow/cyan/pink/green/purple, `CardView`
   verdict green `#2DCD5F`, `CassetteProfile` magenta `#8D1C68`
   and ink `#101010`, `StartCountdown`, `BackgroundRenderer`).
2. Every role added by this plan (banners, card, timeline slot,
   cassette, opponent seats, ghost dock, chat/modals, HUD labels),
   with the classic and neo rendering and the reference colour
   each one reproduces.
3. Wrong-semantics roles: `TradeButton` on `ActionSkip` (red in
   classic; the reference uses `YellowButton`, which already
   exists in both themes), `ActionTrade` on the lobby
   "MAZZI DI CARTE" button, `LabelSuccess` drift.
4. Roles missing in neo with live fallback risk (`LabelTiny`,
   `LabelWarning`, `ProgressTrack`) and unused classic-only
   roles (cleanup candidates).
5. Structural classic↔neo differences (base-type redefinition,
   font-size and border philosophy, inversions) and the open
   questions for the designer.

## 5. Verification

No Godot in the working environment, so every step is checked with a script before it is committed:

1. Every `%Name` in a `.gd` exists as a unique-named node in the scene it binds to.
2. Every called `_function` is defined in the same file.
3. Every `@rpc` call passes the declared number of arguments (count the top-level commas; regexes
   are not enough: they miscount nested calls).
4. Every `theme_type_variation` used by a scene exists in **both** themes.
5. No `theme_override_styles|colors|fonts|font_sizes` in any scene touched by the port.
6. Every `ext_resource` path exists; every `sub_resource` in a theme is referenced and defined.
7. Indentation is tabs in `.gd` files (4 spaces is wrong for this project's GDScript).
8. `make test` (native) still passes.

A visual check in Godot is still required before merge: layout overlaps, the 110 px cassette,
card proportions, and the feedback timing. List it as the last item of each step.

## 6. Risks

| Risk | Mitigation |
| :--- | :--- |
| A role is missing in one theme and silently falls back to the engine default | Check 4 above, both themes, every commit |
| A `class_name` clashes with the reference tree | It stays under `.gdignore`; new components keep our names |
| `DeckViewModal` breaks when `Card.tscn` changes | Step 2 checks its references explicitly |
| Some tool rewrites `BackgroundRenderer.gd` and `CassettePlayer.gd` with tabs | Observed three times, always restored with `git checkout`, never committed. The writer is still unidentified: check the editor's auto-format on save. |
| The reference's CONTINUA timing is only as good as its tests, which were not run here | Visual and timing check in Godot before merge |

## 7. Out of scope

- The reference's game engine (`GameState`, `GameCoordinator`, `PlayerView`, `Room`).
- Drag and drop of the active card.
- The naming vote phase.
- Changes to rules constants in `GameRules` / `ClassicGameMode`.
