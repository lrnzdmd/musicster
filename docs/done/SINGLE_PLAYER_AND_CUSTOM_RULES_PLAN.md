# Plan: Single Player Mode, Clean Authority Architecture & Custom Match Rules

> **Status:** COMPLETED & VERIFIED  
> **Authors:** Dr. GanjaWeed & Antigravity  
> **Target Scope:** `godot/core/GameRules.gd`, `godot/core/GameSession.gd`, `godot/data/models/BaseGameMode.gd`, `godot/scenes/app/GameScene.gd`, `godot/scenes/app/LobbyScene.gd`, `godot/scenes/app/WaitingRoomScene.gd`, `godot/scenes/overlays/SinglePlayerModal.*`, `godot/scenes/overlays/GameRulesModal.*`, `godot/scenes/overlays/PlayModal.*`  

---

## 1. Overview & Objectives

1. **Establish a Proper Single Player Mode**:
   - Provide an explicit local single-player session flow started from the Lobby via a dedicated modal dialog (`SinglePlayerModal`).
   - Eliminate all low-level Godot `MultiplayerAPI` errors caused by unconfigured peers, unconditioned RPC invocations, and order-of-operation evaluation bugs (`multiplayer.is_server()` called when `multiplayer.multiplayer_peer == null`).
2. **Custom Match Rules System (`GameRulesModal`)**:
   - Introduce an interactive rules customization modal with responsive sliders and real-time numeric badges.
   - Accessible across all match setup surfaces: `SinglePlayerModal`, `WaitingRoomScene`, and `PlayModal`.
   - In multiplayer, rules customized by the host are broadcasted to all connected clients via RPC.
3. **Bot Game Foundation**:
   - Lay the UI foundation in `SinglePlayerModal` (choice between Solo vs Bot game, bot count slider from 1 to `MAX_PLAYERS - 1`).
   - Phase 2 (Bot Game implementation) is deferred as **[TODO PLANNING]**.

---

## 2. Technical Diagnosis: MultiplayerAPI Errors in Solo Mode

When running a solo match (`_start_solo_match`), `NetworkManager.disconnect_session()` closes any active peer (`multiplayer.multiplayer_peer = null`).

In Godot 4, querying or calling multiplayer functions on a null peer produces engine errors:
1. **Unsafe Guard Order**:
   In `GameScene.gd` (lines 213, 1141, 1147, 1197, 1210):
   ```gdscript
   if multiplayer.is_server() or not multiplayer.has_multiplayer_peer():
   ```
   Because GDScript evaluates left-to-right, calling `multiplayer.is_server()` on a null peer immediately triggers:
   `ERROR: Condition "!multiplayer_peer.is_valid()" is true. Returning: false`.
2. **Unconditioned RPC Calls**:
   In `GameScene.gd` lines 1354 and 1394 (`_server_handle_skip` and `_server_handle_trade`):
   ```gdscript
   rpc("_sync_tokens", peer_tokens)
   ```
   These are executed without checking `if multiplayer.has_multiplayer_peer():`, generating `ERR_UNCONFIGURED`.
3. **Hardcoded Assumptions**:
   Fuzzy title/artist guess tolerance (`0.70`) and title guess token rewards (`+ 1`) in `GameScene.gd` are hardcoded rather than bound to `GameRules.active_mode`.

---

## 3. Architecture & New Components

### 3.1 Session & Authority Architecture
- `GameSession.is_single_player: bool = false`: Explicit flag set when entering solo mode.
- In `GameScene.gd`, define a single authority helper:
  ```gdscript
  func _is_authority_or_solo() -> bool:
      return not multiplayer.has_multiplayer_peer() or multiplayer.is_server()
  ```
  *(Ensures `has_multiplayer_peer()` is evaluated before any call to `is_server()`)*.
- Safe dispatch pattern:
  ```gdscript
  func _broadcast_or_call(method_name: StringName, args: Array) -> void:
      if multiplayer.has_multiplayer_peer():
          rpc.callv(method_name, args)
      else:
          callv(method_name, args)
  ```

### 3.2 Extended Game Rules (`BaseGameMode.gd`)
Extend `BaseGameMode` with configurable properties, serialization, and deserialization:
- `timeline_length: int = 10` (Cards needed to win, range: 5–20)
- `starting_anchor_cards: int = 1` (Initial face-up anchor cards on timeline, range: 1–3)
- `starting_tokens: int = 2` (Tokens given at match start, range: 0–5)
- `trade_cost: int = 3` (Tokens to trade/buy a card, range: 1–5)
- `skip_cost: int = 1` (Tokens to skip turn, range: 0–3)
- `naming_reward_tokens: int = 1` (Tokens rewarded for guessing title/artist, range: 0–3)
- `fuzzy_tolerance: float = 0.70` (Levenshtein matching tolerance ratio, range: 0.50–0.95 / 50%–95%)

Methods:
- `to_dict() -> Dictionary`
- `from_dict(d: Dictionary) -> void`
- `reset_to_defaults() -> void`

---

## 4. Modal Specifications

### 4.1 `SinglePlayerModal` (`godot/scenes/overlays/SinglePlayerModal.tscn`)
Inherits `BaseModal` (`ModalShell` variation).

```
+-------------------------------------------------------------+
|                     GIOCATORE SINGOLO                   [X] |
+-------------------------------------------------------------+
|                                                             |
|  TIPO DI PARTITA                                            |
|  (o) Partita in Solitario                                   |
|  ( ) Partita con Bot   [--- Slider: 1-7 Bot ---] [ 3 BOT ]  |
|                                                             |
|  MODALITÀ DI GIOCO                                          |
|  [ Dropdown: Classico                      v ] [ REGOLE ⚙ ] |
|                                                             |
|  MAZZO DI CARTE                                             |
|  [ Dropdown: Megamix 1 (Hitster IT)        v ]              |
|                                                             |
|          [ ANNULLA ]             [ AVVIA PARTITA ]          |
+-------------------------------------------------------------+
```

- **Match Type**: Radio / Toggle buttons between "Partita in Solitario" and "Partita con Bot".
- **Bot Slider**: Range 1 to `MAX_PLAYERS - 1` (default: 3). Disabled when "Partita in Solitario" is selected.
- **Game Mode OptionButton**: Populated from `GameRules.modes`.
- **Rules Button (`[ REGOLE ⚙ ]`)**: Opens `GameRulesModal`.
- **Deck OptionButton**: Populated from `DeckManager.get_available_deck_paths()`.
- **Start Button**: Commits configuration and transitions to `SceneRouter.AppScene.GAME`.

### 4.2 `GameRulesModal` (`godot/scenes/overlays/GameRulesModal.tscn`)
Inherits `BaseModal` (`ModalShell` variation).

```
+-------------------------------------------------------------+
|                REGOLE DELLA PARTITA                     [X] |
+-------------------------------------------------------------+
|                                                             |
|  Carte per vincere:         [--- Slider: 5 - 20 ---] [ 10 ] |
|  Carte iniziali (ancora):   [--- Slider: 1 - 3  ---] [  1 ] |
|  Gettoni iniziali:          [--- Slider: 0 - 5  ---] [  2 ] |
|  Costo scambio carta:       [--- Slider: 1 - 5  ---] [  3 ] |
|  Costo salto brano:         [--- Slider: 0 - 3  ---] [  1 ] |
|  Ricompensa indovina titolo:[--- Slider: 0 - 3  ---] [  1 ] |
|  Tolleranza Titolo/Artista: [--- Slider: 50% - 95% ] [ 70% ]|
|                                                             |
|  [ PREDEFINITI ]               [ ANNULLA ]       [ CONFERMA ]|
+-------------------------------------------------------------+
```

- Real-time numerical badges updated on slider input.
- Read-only mode if opened by a non-host client in `WaitingRoomScene`.
- **PREDEFINITI**: Resets all sliders to standard preset for the current mode.
- **CONFERMA**: Emits `rules_confirmed(rules_data)` and closes.

---

## 5. Macro-Plan Phases

### Phase 1: Single Player Modal, Clean Authority & Custom Rules

- [x] **1.1 Engine Authority & Guard Fixes (`GameScene.gd`, `GameSession.gd`)**:
  - Add `GameSession.is_single_player`.
  - Invert and sanitize all `is_server` and `has_multiplayer_peer` checks.
  - Guard all RPC invocations or route through `_broadcast_or_call`.
  - Bind fuzzy matching tolerance and title reward in `GameScene.gd` to `GameRules.active_mode`.
- [x] **1.2 Game Rules Model Parameter Expansion (`BaseGameMode.gd`, `ClassicGameMode.gd`, `GameRules.gd`)**:
  - Add `starting_anchor_cards`, `naming_reward_tokens`, `fuzzy_tolerance`.
  - Implement dictionary export/import (`to_dict` / `from_dict`) and reset methods.
- [x] **1.3 Build `GameRulesModal` (`.tscn` & `.gd`)**:
  - Style with Balatro tokens (`ModalShell`, `ActionPrimary`, `ActionSecondary`, `HSlider`, `Badge`).
  - Implement bidirectional synchronization between sliders and badges.
- [x] **1.4 Build `SinglePlayerModal` (`.tscn` & `.gd`)**:
  - Implement solo vs bot selection, bot slider, mode & deck dropdowns.
  - Wire `[ REGOLE ⚙ ]` button to open `GameRulesModal`.
- [x] **1.5 Integrate into Menus**:
  - `LobbyScene.gd`: Button "GIOCATORE SINGOLO" opens `SinglePlayerModal`.
  - `WaitingRoomScene`: Add `[ REGOLE ⚙ ]` next to `GameModeOption`. Sincronize customized rules to peers via RPC `_sync_custom_rules`.
  - `PlayModal`: Add mode selection and `[ REGOLE ⚙ ]` button in host setup area.
- [x] **1.6 Verification**:
  - Run headless check (`godot --headless --path godot --quit`).
  - Verify complete elimination of `MultiplayerAPI` console errors in solo gameplay.
  - Verify customized rules apply accurately in play (victory threshold, token costs, fuzzy matching tolerance).

---

### Phase 2: Bot Game (Game with Bots)
> **Pianificazione definita in [`docs/working/BOT_SYSTEM_PLAN.md`](./BOT_SYSTEM_PLAN.md)**  
> *(Include architettura dei profili di difficoltà, anti-RNG bag distribution, roster bot configurabile in `SinglePlayerModal` e turn runner locale).*
