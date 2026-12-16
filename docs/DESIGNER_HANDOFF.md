# Designer Handoff — Game Table Port (INT_PLAN Step 9)

Collected for the designer, as promised by `docs/INT_PLAN.md` Step 9.
The port reproduced the reference table
(`godot/temp/musicster-turbosong-godot-main/`, read-only) with semantic
theme roles instead of inline styles. **The designer owns the final
palette**; this document lists what each role currently renders, which
reference colour it reproduces, and the open questions.

Registered themes (`core/ThemeManager.gd`): **neo** — Neo Punk, the game's
theme (casino light), **retro** (dark table, gold — **renamed from `classic`**, and
redesigning its card as a vintage sleeve; see `HANDOUT.md`) and **neo-cool**
(midnight cyan — same roles as neo, shifted palette), both left to the
artists and no longer covered by the tests. All role lists below are
from the old `classic.tres` (now `retro.tres`) and `neo.tres`; neo-cool inherits neo's role set.

## 1. The reference palette (extracted from the reference code)

| Colour | Hex | Where it appears in the reference |
| :--- | :--- | :--- |
| yellow | `#FFE600` | `FeedbackLayer.COLOR_YELLOW`, slot highlight, active seat border, self chat |
| cyan | `#00F0FF` | `FeedbackLayer.COLOR_CYAN`, selected seat border, default avatar, seat score |
| pink | `#FF2A6D` | `FeedbackLayer.COLOR_PINK`, wrong-verdict year banner |
| green | `#2EF8A0` | `FeedbackLayer.COLOR_GREEN` (correct banner) |
| purple | `#B026FF` | `FeedbackLayer.COLOR_PURPLE` |
| verdict green | `#2DCD5F` | `CardView` correct-verdict colour |
| countdown | `#FEE440` / `#2EC4B6` | `StartCountdown` digits / "VIA!" |
| cassette magenta | `#8D1C68` | `CassetteProfile.cassette_color` |
| ink / darks | `#101010`, `#151515`, `#2A1E18` | `CassetteProfile.ink_black`, tape well, spool |
| reel greys | `#D8D8D8` / `#F0F0F0` | `CassetteProfile` reel holes / face |
| table | `#0F2517`, lime `#2DE170` | `BackgroundRenderer` |

## 2. Roles added by the port, and the reference colour they reproduce

### 2.1 Feedback banners (Step 3 — `FeedbackLayer`)

> **Removed on 2026-10-15.** `FeedbackLayer` was deleted with the Classic screen rework; the
> single `PhaseBanner` replaces it (roles `PhaseTitle*`, `PhaseSubtitle`, `PhaseCountdown`, on the
> same `Banner*` plates). See `ARCHITECTURE.md` §4 and §5. Kept below as history.

| Role | classic | neo | Reference | Verdict |
| :--- | :--- | :--- | :--- | :--- |
| `BannerOk` border | `#40C06A` (muted) | `#2EF8A0` | `COLOR_GREEN #2EF8A0` | neo exact; classic deliberately muted |
| `BannerKo` border | `#EA384C` (muted) | `#FF2A6D` | `COLOR_PINK #FF2A6D` | neo exact |
| `BannerGold` border | `#F8B636` | `#FFE600` | `COLOR_YELLOW #FFE600` | neo exact |
| `BannerCyan` border | `#00A2EB` | `#00F0FF` | `COLOR_CYAN #00F0FF` | neo exact |
| `BannerPurple` border | `#A45AF0` | `#B026FF` | `COLOR_PURPLE #B026FF` | neo exact |
| banner background | `#171C26` @0.96 | `#141414` @0.95 | — | both dark glass |
| `LabelBanner` | white 24 px | white 24 px | — | identical |

### 2.2 Card (Step 2 — `CardView`) — identical in both themes

| Role | Value | Reference |
| :--- | :--- | :--- |
| Neo wedges (`CardLook.wedge_color`) | cyan `#00D7EB`, both faces | colour picker on `data/card_looks/neo.tres` |
| Neo year banner (`CardLook.banner_color`) | purple `#8C46F2`, year text cream `#FAF2DB` (`year_style.font_color`) | colour picker on the look |
| Verdict fill of the banner | green `#2DCD5F` / pink `#FF2A6D` | `verdict_ok_color` / `verdict_ko_color` on the front material |
| `CardFace` / `CardBack` | replaced by the shaders (the stylebox is only a fallback) | — |
| `CardTitle` / `CardArtist` / `CardYear` | font only (16 / 13 / 24 px); size and colour come from the look's text styles, ink `#101010` | `ink_black #101010` |
| `CardTag` | gold `#FFE600`, the "click to flip" tag on the back | reference gold |
| `CardCover` / `CardShadow` | `#101010` | — |

### 2.3 Timeline slot (Step 4 — `TimelineSlot`)

| Role | classic | neo | Reference | Verdict |
| :--- | :--- | :--- | :--- | :--- |
| `SlotButton` | dark slate `#1E242E`, gold hover border | black `#101010`, **cyan** hover | highlight tweens to **`#FFE600`** | **classic matches, neo deviates** |
| `SlotPlus` | white 44 px @0.4 | white 44 px @0.4 | tweens to `#FFE600` on highlight | resting state ok |
| `SlotChip` (mystery card) | red `#E0334C` + gold border | pink `#FF2A6D` + black border | — | designer to pick |
| `PlacedCard` | `#241433` + 4 px `#FFE600` border | identical | — | matches reference gold rim |
| `PlacedBanner` | `#FFE600` | `#FFE600` | "🎵 BRANO IN GIOCO" banner | matches |
| `TapeBulk` (corner tape) | cream `#FFF2A6` @0.75 | identical | corner tape | matches |
| `LabelGold` / `LabelOnGold` | gold text | gold text | — | matches |

### 2.4 Cassette player (Step 5 — `CassettePlayer`)

| Role | classic | neo | Reference | Verdict |
| :--- | :--- | :--- | :--- | :--- |
| `Chassis` | slate `#222630` + black border | `#101010` + **cyan** border | chassis is **magenta `#8D1C68`** | **neither matches** — open question |
| `Well` | `#14161B` + `#0A0A0D` | identical | tape well `#151515` | matches |
| `TapeReel` | brown `#38291F` + `#59402E` | identical | spool `#2A1E18` | matches |
| `YellowButton` (Play/Pause) | `#FFE600`, 14 px | `#FFE600`, 24 px | yellow `#FFE600` | colour matches; **font 14 vs 24 drift** |
| `LabelHudYellowSmall` (counter) | `#FFE600`, 16 px | identical | 3-digit yellow counter | matches |
| `LabelTiny` (status text) | muted `#99A6B8`, 11 px | **MISSING in neo** | — | neo falls back to base Label |
| `Led` | white dot | **MISSING in neo** | — | unused by any scene (LED is a `ColorRect` in code) — cleanup candidate |

### 2.5 Opponent seats (Step 6 — `OpponentSeatItem`)

> Retired: `OpponentSeat` was removed; every mode now uses `PlayerSeat`. The table below is history.

| Role | classic | neo | Reference | Verdict |
| :--- | :--- | :--- | :--- | :--- |
| `SeatTileActive` border | `#F8C036` | `#FFE600` | active border `#FFE600` | neo exact |
| `SeatTileSelected` border | `#00F0FF` | `#00F0FF` | selected border `#00F0FF` | **exact** |
| `SeatAvatar` | cyan `#00F0FF` circle | identical | default avatar `#00F0FF` | **exact** |
| `SeatScore` | `#00F0FF`, 11 px | identical | cyan score text | **exact** |
| `SeatTokens` / `SeatTagActive` | `#F8C036` | `#FFE600` | yellow token/tag text | neo exact |
| `SeatTagSelected` | `#00F0FF` | `#00F0FF` | cyan | exact |
| `SeatTile` resting | dark `#1E242E` + `#47525E` | navy `#121821` + `#33405A` | reference seat: white @0.9 + `#101010` border | designer to pick |
| `SeatName` / `SeatTag` / `SeatAvatarInitial` | cream 13 px / `#99B3D9` 10 px / ink 15 px | identical | — | ok |

### 2.6 Ghost dock (Step 7 — `GhostDock`)

> **Removed on 2026-10-15** with its `GhostDock*` roles: it duplicated RIPRENDI CARTA in the action
> bar. Kept below as history.

| Role | classic | neo | Reference | Verdict |
| :--- | :--- | :--- | :--- | :--- |
| `GhostDockPanel` | `#141C2E` @0.72 + cyan `#00F0FF` @0.55 border | identical | translucent cyan silhouette | matches |
| `GhostDockNote` | `#00F0FF` @0.8, 36 px | identical | floating musical note | matches |
| `GhostDockPrompt` | cream @0.9, 12 px | identical | — | matches |
| `ActionRecall` (RIPRENDI) | orange `#D76E19` | white | reference `RecallButton` = **`WhiteButton`** | neo matches; classic deviates |

### 2.7 Chat & modals (Step 8 — `ChatBox`, `GameOverPodium`, …)

| Role | classic | neo | Reference | Verdict |
| :--- | :--- | :--- | :--- | :--- |
| `ChassisTerminal` (chat body) | `#0F1412` + green `#196032` border | `#141C2E` + cyan `#00F0FF` @0.5 | terminal casing | designer to pick |
| `ChassisHeader` (chat header) | `#1A291F` + green border | `#1F293D` + cyan `#00F0FF` @0.6 | — | designer to pick |
| `ChatMessageSelf` | gold `#F8C036`, 15 px | `#FFE600`, 15 px | yellow self messages | neo exact |
| `ChatMessagePeer` | green `#66F28C`, 15 px | `#00F0FF`, 15 px | peer messages | designer to pick |
| `PodiumRankName` / `PodiumRankScore` | cream 20 px / gold 20 px | cream / `#FFE600` | podium | neo exact |
| `ModalShell` | dark `#171C26` + gold border | cream `#FAF7EF` + black border | — | the classic↔neo inversion |
| `ModalShellDanger` | dark + red `#E0334C` | pink `#FFF2F5` + `#D91252` | — | ok |
| `NameField` | dark field + gold focus | cream field + cyan focus | — | ok |

### 2.8 HUD labels (commit 9cc5a86)

`LabelHudCream` 20 px, `LabelHudCyan` 22 px `#00F0FF`, `LabelHudPink` 18 px `#FF2A6D`, `LabelHudYellow` 22 px `#FFE600`, `LabelTurnIndex` 26 px gold — the cyan / pink / yellow accents match the reference palette in both themes (classic uses a deeper gold `#F8C036`).

## 3. Roles used with the wrong semantics

1. **`TradeButton` (GameScene, "COMPRA CARTA (-3 🪙)") uses `ActionSkip`.**
   The reference uses **`YellowButton`** for the same node — and `YellowButton`
   already exists in both themes (`#FFE600`). Today the trade button renders
   **red in classic** (`ActionSkip` = `ActionDanger` colours) and only matches
   the reference in neo. *Proposed fix: `TradeButton` → `YellowButton`, then
   align `YellowButton` font size (14 classic / 24 neo) with the action bar (18).*
2. **`ActionTrade` is used by LobbyScene's "MAZZI DI CARTE" button** (green in
   classic, pink in neo) — the name suggests the trade-card action, but it
   styles the deck-collection entry. Decide one semantic for `ActionTrade`.
3. **`LabelSuccess`**: green 18 px in classic, **cyan 13 px** in neo — the
   "success" meaning drifted between themes.
4. **`LabelOnAccent`**: white in classic, ink in neo (correct for each theme's
   surfaces — intentional, but confirm).

## 4. Missing in neo — live fallback risk

Roles defined in `classic.tres` but absent from `neo.tres`:

| Role | Used by | Effect in neo |
| :--- | :--- | :--- |
| `LabelTiny` | `CassettePlayer.tscn` (2 labels) | falls back to neo base Label (16 px ink instead of 11 px muted) |
| `LabelWarning` | `DeckBuilderModal.tscn` (⚠ badge) | falls back to neo base Label |
| `ProgressTrack` | `DeckBuilderModal.tscn` (batch progress bar) | engine-default ProgressBar |
| `BetBadge` | none (challenge badge renders via `SlotChip`/`LabelGold`) | wire it in or delete |

Unused classic-only roles (cleanup candidates): `Led`, `Chip`, `InnerPanel`,
`AccentUnderline`, `LabelHeading`, `LabelInfo`, `LabelOnLight`.

## 5. Structural differences between classic and neo (confirm intent)

- **neo redefines the base types** `Button`, `Label`, `LineEdit`
  (ink `#101010` on white/cream, 4 px black borders, radius 8); classic
  relies on the project defaults and layers variations on top.
- **Font sizes**: neo is larger on controls (buttons 24 vs 18,
  `LabelDanger` 22 vs 18) but smaller on body text (`LabelBody` 14 vs 18,
  `LabelMuted` 14 vs 18, `LabelTitle` 28 vs 36). The reference pins its
  action buttons at **17 px** via an inline override (forbidden by our
  conventions — decide the role font size instead).
- **Borders**: neo 4 px black + radius 8, flat; classic 2–3 px + radius
  10–12, gold focus rings, text drop shadows.
- **neo-only roles** (no classic twin): `PinkButton`, `WhiteButton` —
  `WhiteButton` is the reference's `RecallButton` and `ClaimButton` look.
- **Inversions between themes**: `ModalShell` (dark+gold ↔ cream+black),
  `Preview` (dark ↔ white), `ScrollFrame` (dark ↔ cream), `WellDeep`
  (dark ↔ cream — inconsistent with `Well`, which stays dark in both),
  `BadgeGold` (gold bg ↔ dark bg + gold border).

## 6. Open questions for the designer

1. Slot highlight: keep neo **cyan**, or move to the reference **`#FFE600`**
   yellow (as classic already does)?
2. Cassette chassis: reference **magenta `#8D1C68`**, or keep slate/black?
3. Trade button: switch to `YellowButton` (fixes the red classic look)?
4. Seat tiles: reference is white @0.9 + black border — keep neo navy?
5. Chat peer messages: green (classic) or cyan (neo)?
6. `ActionRecall`: white in neo matches the reference `WhiteButton`; orange
   in classic — unify?
7. Add `LabelTiny`, `LabelWarning`, `ProgressTrack` to neo (or reassign the
   CassettePlayer / DeckBuilder nodes to existing roles)?
8. `LabelSuccess` and `YellowButton` font-size drift between themes — align?

## 7. How to edit

> **Neo Punk (`neo.tres`) is the game's theme** as of 2026-10-13. `classic.tres`
> and `neo-cool.tres` stay in the registry for the artists to pick in Settings but
> are no longer covered by the test suite.
>
> **The action buttons changed**: `ActionPrimary` is now **yellow** (it was cyan,
> and the old yellow `ActionGuess` was folded into it). `PinkButton`,
> `WhiteButton` and `YellowButton` are gone — use `ActionPrimary` (yellow),
> `ActionDanger` / `ActionTrade` (pink), `ActionSecondary` / `ActionRecall`
> (white). `ActionSkip` is **white**: the in-game row is now INDOVINA yellow,
> SALTA white, COMPRA rosa — three tones, three meanings.
>
> **There are two button sizes now**: 24 (`Action*`) and 14 (`ActionDense*`).
> The modals and toolbars used eight different sizes between 12 and 20; they now
> use one. If you want a third size, that is a conversation, not a number.

- `godot/themes/neo.tres` is the theme to edit. `godot/themes/classic.tres` and
  `godot/themes/neo-cool.tres` are the artists' WIP.
  `neo.tres` is a plain Theme resource: variations are
  `RoleName/base_type`, `RoleName/colors/*`, `RoleName/font_sizes/*`,
  `RoleName/styles/*` (StyleBoxFlat sub-resources at the top of the file).
- Scenes must keep using `theme_type_variation` only — no
  `theme_override_colors|font_sizes|styles` (repo invariant, see
  `docs/ARCHITECTURE.md` §5). `theme_override_constants` (margins,
  separations) stays allowed.
- **A role declares only what differs from its family.** `Action` (a variation of
  `Button`) holds what all six action buttons share; each child carries its own
  three styleboxes and nothing else. If you find yourself copying a colour or a
  font size onto a role that already has it, that line belongs to the parent —
  and `tests/test_theme_system.tscn` will fail the build if you leave it.
- `godot/tools/dev/theme_audit.tscn` prints the **resolved** look of every Control in
  every scene, with the type that supplied each item. Use it to check a change
  without launching the game; see `docs/ARCHITECTURE.md` §5.
- Colours of a theme are named in its palette (`godot/data/palettes/`); change one there and run
  `godot/tools/theme_build.gd -- --apply` (`docs/ARCHITECTURE.md` §5, "One palette per theme"). The
  old scaffold generator is archived in `godot/tools/_archive/`.
