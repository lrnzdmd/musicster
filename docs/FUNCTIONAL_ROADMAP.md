# Functional Roadmap: Full Parity with Legacy C++

This document is the record of how the Godot 4.7 port reached 100% operational
parity with the legacy C++ version. **Every step is complete.** The legacy build
has since been removed from the repository, so the `Legacy Reference` paths below
(`native/src/...`) no longer resolve — they are kept because each step documents
*what behaviour had to be matched*, which is still the spec for those rules. Use
`git log` if you need to look at a removed file.

---

## 1. Executive Summary of Parity Status

| Area / Feature | Legacy C++ | Current Godot 4.7 | Status & Gap |
| :--- | :--- | :--- | :--- |
| **Intro & Cinematic Sequence** | Berlusconizard + Timeline cues | IntroScene.tscn + Audio stinger | **Complete** |
| **Main Menu & Settings** | Balatro theme, profile, settings | LobbyScene + SettingsModal | **Complete** |
| **LAN Auto-Discovery** | UDP 7777 / 7778 broadcast | LanDiscovery.gd + PlayModal | **Complete** |
| **Waiting Room** | Deck selection, player roster | WaitingRoomScene.tscn | **Complete** |
| **Audio Streaming** | Direct AAC preview streaming, decoded in RAM by the OS codec | aac_audio GDExtension + AudioDirector.gd | **Complete** |
| **Authoritative Rules** | HitsterGame state machine | GameRules.gd + GameScene RPCs | **Complete** |
| **In-Game Top HUD Bar** | Settings gear, pause, stat chips | Complete with gear, pause, chips & turn badge | **Complete** |
| **Cassette Console Controls** | Play/Stop button, manual pause | Interactive ASCOLTA/STOP button with pause/resume | **Complete** |
| **Retro CRT Chat Window** | Draggable, minimizable window | Draggable clamped CRT window with unread counter | **Complete** |
| **Opponent Timeline Inspect** | Click opponent seat to inspect | Interactive seat selection switching timeline view | **Complete** |
| **Card Unplace / Undo Action** | Right-click to unplace card | Right-click placed card + RIPRENDI CARTA button | **Complete** |
| **Game Screen Layout** | Cassette bottom-left, action bar right, timeline above | BottomRow (cassette + actions) + BottomTimeline restructured | **Complete** |
| **Card Reveal Trigger** | Active player clicks placed card (`revealNow`) | Left-click on placed card reveals, no betting timer | **Complete** |
| **Card Placement Input** | Slot click / drag | Click-to-place only (drag & idle bob removed) | **Complete** |
| **Placement Relocation** | Click slot during challenge | Active player can relocate card, refunding conflicting bets | **Complete** |
| **Manual Bet Withdrawal** | Unplace/undo bet | Opponents can withdraw active bet via RITIRA SCOMMESSA (+1 token) | **Complete** |
| **Chronological Theft** | Find correct chronological slot | Stolen cards inserted chronologically into thief's timeline | **Complete** |
| **UI Theme** | Balatro constants in C++ | Editable `neo-dark.tres` (default) + `neo-light.tres` (Neo Punk) + semantic type variations | **Complete** |

---

## 2. Planned Implementation Steps

### Step 1: Complete In-Game HUD Bar (`HudBar`) — [COMPLETED]
- **Legacy Reference**: `native/src/components/HudBar.cpp`
- **Result**:
  1. In-game **Impostazioni (Gear Button `⚙`)** opens `SettingsModal` directly during a match.
  2. In-game **MENU / PAUSA** button opens `ExitConfirmModal` and cleanly pauses cassette audio and match timers.
  3. Header formatted with turn index label (*"TURNO X"*), dynamic turn badge (*"TUO TURNO"* with distinctive border vs *"Di turno: Nome"*), and stat chips (*"🎴 X/10 CARTE"*, *"🪙 Y GETTONI"*).

### Step 2: Interactive Cassette Console Controls — [COMPLETED]
- **Legacy Reference**: `native/src/components/CassettePanel.cpp:320-330`
- **Result**:
  1. Added interactive transport button to cassette deck: **`ASCOLTA ▶ / STOP ■`**.
  2. Allows active player to pause and resume the playback manually (`AudioDirector.pause_stream()` / `resume_stream()`).
  3. Updates cassette status text and LED indicators reflecting manual pause state (`IN PAUSA`).

### Step 3: Floating, Draggable & Minimizable CRT Chat Window — [COMPLETED]
- **Legacy Reference**: `native/src/components/ChatComponent.cpp` & `DraggableWindow.hpp`
- **Result**:
  1. `ChatBox` converted to a draggable window clamped to viewport bounds.
  2. Header toggle collapses/expands the window with unread notification badge count.
  3. Auto-scrolls to latest message on receive and resets unread count on expansion.

### Step 4: Interactive Opponent Seat Timeline Inspection — [COMPLETED]
- **Legacy Reference**: `native/src/components/OpponentSeats.cpp`
- **Result**:
  1. Opponent seat tiles function as interactive tabs.
  2. Selecting an opponent switches `TimelineView` to show that opponent's cards in read-only mode (*"Timeline: NomeAvversario"*).
  3. Selecting the local player's seat switches back to own timeline (*"Timeline: La tua"*).

### Step 5: Card Unplace / Undo Placement Rule — [COMPLETED]
> Superseded on 2026-10-15 by the Classic turn rework (see `HANDOUT.md`): placing no longer opens the challenge phase, recall keeps the clock running, and the reveal opens a 10 s betting window.
- **Legacy Reference**: `native/src/game/HitsterGame.cpp` (`unplace()`), `native/tests/test_rules.cpp` (`testUnplaceCard`)
- **Result**:
  1. While the challenge phase is open, the active player can recall the placed mystery card with the orange **`RIPRENDI CARTA`** action-bar button *or* by right-clicking the face-down placed card in the timeline (`TimelineView.recall_requested` signal).
  2. Server-side `_server_unplace_card` validates it is the active player, the phase is Challenging and a card is placed; it refunds `challenge_cost` to every bettor (no cap, matching `HitsterGame::unplace`), clears bets and returns to Listening.
  3. The pending 5s resolve timer is invalidated with a `challenge_timer_token` generation counter, so a stale timer can never resolve a recalled turn.
  4. The full 30s listening window is restored on every peer (`CassettePlayer.start_playback(30.0, current_track_url)`), and the mystery card flies back to the stage.
  5. Action-bar visibility follows the legacy policy: SALTA/SCAMBIA hide during the challenge phase, RIPRENDI CARTA shows in their place; buttons only appear on your turn.
  6. Related fixes surfaced by the parity tests: `_server_place_bet` no longer double-appends bets (the unplace refund would have paid twice), and `turn_number` is now an explicit `turn_sequence` counter instead of being derived from the deck draw pointer `current_deck_index`.

### Step 7: Click-to-Reveal Verdict & Click-to-Place (No Drag) — [COMPLETED]
> Superseded on 2026-10-15 by the Classic turn rework (see `HANDOUT.md`): the reveal now opens a 10 s betting window (closing early once every opponent has bet, passed with NON SCOMMETTO or has no tokens; none in solo games), the listening window is 120 s, and recall no longer restores it.
- **Legacy Reference**: `native/src/game/HitsterGame.cpp` (`revealNow()` / `completeReveal()`), `native/src/components/TimelineArea.cpp:392-397` (`revealNow` on click), `canFlipCard` in `TimelineArea.cpp:360`
- **Result**:
  1. **Click-to-reveal**: during the challenge phase the ACTIVE player reveals the verdict by left-clicking their face-down placed card (legacy `revealNow`, gated by `isMyTurn && Challenging && placedIndex` — the Godot `_can_reveal()`).
  2. **No betting-phase timer**: the 5s auto-resolve timer was removed. The turn resolves only on the reveal click or on the 30s listening timeout — matching the legacy, where `place()` sets `phaseDeadlineAt_ = 0` and the reveal is user-driven. (A betting-window timer can be reintroduced later if desired.)
  3. **Listening timeout parity**: if the 30s window expires with no card placed, the track is discarded and revealed directly as *TEMPO SCADUTO* (`_on_listening_timeout` -> `_server_resolve_turn`), exactly like `HitsterGame::update`; the challenge phase is no longer entered for a card nobody committed.
  4. **Right-click still recalls** the placed card (Step 5); left-click reveals. Both live on the same `PlacedMysteryCard` node in `TimelineView`.
  5. Recall restores the full 30s listening window, so a recalled card re-enters a live (non-timeout) listening phase.

### Step 9: Single Editable Theme Resource — [COMPLETED]
- **Problem**: 561 `theme_override_*` properties across 21 scenes and 59 hand-written StyleBoxFlat resources, with the same gold spelled five different ways and the seven modal shells duplicated verbatim.
- **Result**:
  1. `godot/themes/neo.tres` is a real Theme resource assigned to `ProjectSettings > GUI > Theme > Custom`. It opens in the editor and is the single source of truth for the look. (Since then superseded by `neo-dark.tres`, the default, and `neo-light.tres`; `neo.tres` is archived in `themes/_archive/`.)
  2. Scenes declare a semantic `theme_type_variation` (`ActionTrade`, `ModalShell`, `Well`, `LabelGold`, ...) instead of inline styling. Zero colour/font/style overrides remain; only `theme_override_constants` (margins and separation) stay inline as layout metrics.
  3. Design unification: seven duplicated modal shells became `ModalShell` + `ModalShellDanger`; the four beveled action buttons share one generated geometry and differ only by accent; six cassette wells became `Well` + `WellDeep`; `TurnBorder`/`CardRim` became `AccentUnderline`; 21 ad-hoc font sizes became a closed type scale.
  4. `ThemeManager` is only a runtime theme swapper; `godot/tools/theme_build.gd -- --new=<name>` bootstraps a *new* theme (a copy of a shipped one, with its palette) and refuses to overwrite an existing file (it replaced `theme_scaffold.gd`, now in `tools/_archive/`).
  5. `godot/tools/dev/migrate_theme.py` performs the bulk migration (path-based node matching, refuses ambiguous names, prunes orphaned sub-resources and recomputes `load_steps`).
- **Note**: a `Window.theme` does not reliably propagate to Controls in every Godot build, which is why the theme is applied via Project Settings rather than `root.theme`.

### Step 8: Click-to-Place Only, Idle Bob & Drag-and-Drop Removed — [COMPLETED]
- **Legacy Reference**: `native/src/components/TimelineArea.cpp` (`canPlace` slot click) & `HitsterGame::place()`
- **Result**:
  1. **Drag-and-drop removed**: the mystery card is committed by clicking a timeline slot (`_on_slot_chosen`), which already slid the card into position. The drag handlers (`_on_mystery_card_drag_*`, `_spring_back_mystery_card`), the magnetic-slot helpers and `CardUI` drag state are gone.
  2. **Idle bob removed**: the bug was that `Card._process` overwrote `position.y` every frame with `sin(time)*3.5`, fighting the container layout. The mystery card was pinned near the top of the stage instead of centred, and after any interaction it stayed displaced instead of returning home. With bob and drag-position writes gone, the card now rests at the true centred stage position and reliably returns there every turn.
  3. Hover feedback no longer translates the card (scale + golden rim only), so it can never fight the container slot.

### Step 6: Legacy Game Screen Layout Restoration — [COMPLETED]
- **Legacy Reference**: `native/src/components/GameLayout.cpp` (cassette rect, action bar baseline, timeline origin)
- **Result**:
  1. `MainLayout` restructured to mirror the legacy screen geometry: `CassettePlayer` is pinned bottom-left inside `BottomRow`, the action bar sits to its right (same bottom row), and `BottomTimeline` (timeline title + `TimelineView`) sits above them, horizontally centred.
  2. The mystery-card stage stays centred between the opponents row and the timeline, matching the legacy centre band.

### Step 10: Chronological Insertion of Stolen Cards — [COMPLETED]
- **Legacy Reference**: `native/src/game/HitsterGame.cpp` & `native/src/common/Timeline.cpp`
- **Result**:
  1. When a placed card is stolen by an opponent during the verdict resolution, it is inserted into the winning opponent's timeline using `GameRules.find_correct_index(target_timeline, card.year)`.
  2. Prevents misplaced or out-of-order insertions when the original player's slot index differs from the thief's timeline layout.
  3. Verified by dedicated test suite `test_theft_chronological.tscn`.

### Step 11: Dynamic Placement Relocation & Opponent Bet Withdrawal — [COMPLETED]
- **Result**:
  1. **Active player relocation**: While the challenging phase is active, the active player can click any other timeline slot to relocate their placed mystery card. If an opponent had already bet on that slot, their bet is cancelled and refunded (+1 challenge token).
  2. **Opponent manual bet withdrawal**: Opponents with an active bet see the bottom-centered `RITIRA SCOMMESSA (+1 🪙)` action button (`WithdrawBetButton`), allowing them to withdraw their wager and recover their token before the reveal.
  3. Interactive states, slot hover cursors, and RPC synchronisation (`_server_relocate_placement`, `_server_withdraw_bet`) fully verified by automated test suite (`test_relocate_placement.tscn`).

---

## 3. Verification Protocol

Each step must be verified with:
1. Godot headless engine compilation test (`--headless --path godot --quit`).
2. Native C++ unit tests to ensure no regression on core rules logic (`make test` / `hitster_tests.exe`).
3. Interactive multi-seat match verification in Godot.
