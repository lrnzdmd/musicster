# UI redesign plan: modals + the neo card language (Neo Punk)

Status: **complete on `agents/ui-card-language`** (2026-10-16).
Written 2026-10-16 on the owner's request after the game-mode restyle (`agents/modes-ui-rework`).
Revised the same day: the owner wants **the whole UI to share the feel of the neo cards, "without
forcing it"** — modals *and* the UI elements of the game scenes (§2, §7).

### Decisions (owner, 2026-10-16)

- **Palette**: the card's colours are the tokens — cyan `#00D7EB`, purple `#8C46F2` (§2.0.2).
- **Coins**: redrawn flat in the card style (ink-outlined disc, yellow fill, one highlight),
  everywhere they appear (G6).
- **Chat**: hidden in matches where nobody can read it (solo / bots only) (G7).
- **Wedges on the HUD**: only the active seat and the phase banner; not the top bar, not the
  cassette.
- Not answered, so the plan's recommendation or the status quo applies: modal header = title
  plate + corner wedges; button text colour unchanged; commit colours unchanged; SinglePlayer
  mode tiles yes; no IMPOSTAZIONI in the pause, no per-row mute; the podium winner gets a pop,
  no confetti. The mockup gate (phase 1) was waived by the go: before/after renders replace it.

Scope: the 12 modals on the `OverlayManager` stack (`godot/scenes/overlays/`) plus
`StartCountdown`, and the shared UI components of the game scenes (`godot/scenes/ui/`: top bar,
`PlayerSeat`, `PhaseBanner`, `TurnClock`, action bar, `CassettePlayer`, `ChatBox`,
`TimelineSlot`, `PowerCard`, `TokenWallet`, `ActiveEffectsStrip`), in the **Neo Punk** theme
(`themes/neo.tres`). The card itself is the reference and is not redesigned. `retro` and
`neo-cool` are not covered, as everywhere else.

Evidence: every modal was rendered at 1920×1080 with the real `Main.tscn` and theme (Godot 4.7.2,
Windows, Vulkan) by two scratch scripts kept outside the repo
(`%TEMP%\musicster_modal_render\render_modals.gd`, `render_extra.gd`; PNGs in `shots\`). They
render over the intro scene, **not over the game table**, so nothing below says how a modal
looks over a live match. A third script (`render_game.gd`) renders a real solo Classic match with
two bots (`game_classic_a/b.png`): that is the evidence for the game-scene part (§7). Not
rendered: Musicabanda/MusicQuiz screens (`PowerCard`, `TokenWallet`, `ActiveEffectsStrip` are
described from code and the HANDOUT only), the betting and verdict phases, multiplayer chat with
messages. Note: `tools/card_preview.tscn` is broken (`CardUI.setup()` now takes 2 arguments, the
tool passes 3) and `godot/temp/neo_preview.png` still shows the old yellow card. Also not rendered: `GameRulesModal` for Musicabanda/MusicQuiz (its rows are
built per mode), `RemotePauseOverlay` for the player who paused, `PlayModal` with LAN rooms found,
`DeckBuilderModal` with a deck in progress, any locale other than Italian.

---

## 1. Diagnosis — why the modals don't say what they are

The game screens now speak one language: dark device bodies with a coloured border (`Chassis`,
`TokenWallet`), one loud display title with outline and drop shadow (`PhaseTitle`), state in
colour-coded chips. The modals speak another one, and each speaks it differently:

1. **Every modal is the same cream sheet.** An "are you sure you want to abort?", a victory
   podium, a settings form and a 1440 px deck browser share one shell, one 28 px title and
   one layout (title, subtitle, separator, stuff, buttons). Nothing tells the player *what kind of
   moment* this is before they read. The only variation, `ModalShellDanger`, is used for
   everything that is not a form, including "you need more opponents".
2. **The form controls were never themed.** `neo.tres` defines no `CheckBox`, `CheckButton`,
   `OptionButton`, `PopupMenu`, `HSlider`, `HSeparator`, `VScrollBar` or `TextEdit`:
   - `CheckBox` and `OptionButton` inherit the **cyan `Button` box**: in Settings
     "Abilita Schermo Intero", "Neo Punk" and "Italiano" are three big cyan buttons next to the
     cyan SALVA ED ESCI (four primaries on one screen). In SinglePlayer the solo/bots choice — a
     radio pair — reads as two cyan buttons with a tiny engine checkbox inside.
   - Sliders and separators are the **engine's grey defaults** (Settings, GameRulesModal).
3. **No hierarchy inside the body.** Section titles (`LabelSubheading` 20), field labels
   (`LabelBody`/`LabelSmall` 14) and hints (`LabelMuted` 14) are all dark grey on cream with
   ≤6 px size steps; separators are 1 px grey lines. Long forms read as lists.
4. **Fixed heights, so dead space.** `custom_minimum_size` heights leave empty bands:
   SinglePlayer in solo mode (≈150 px under the footer), GameRulesModal (≈100 px above the footer),
   PlayModal (host card mostly empty, a reserved but empty status row), the podium (≈100 px
   between the ranking and the buttons), the pause overlay.
5. **Inconsistent chrome.** Close ✕: `ActionDenseDanger` 44 px in four modals, `ActionDanger`
   40 px in two, stretched to 44×60 in PlayModal — and pink, the "destroys something" tone, for an
   action that destroys nothing. Titles: `LabelTitle` 28 (most), `LabelHeading` 24 (DeckBuilder),
   `LabelDanger` 22 (alerts). Headers: centred in alerts/podium/naming, left-aligned elsewhere.
   Footers: centred pairs, left/right split, primary first or last depending on the modal.

### Concrete defects (observed in the renders or read in the code)

| # | Where | Defect |
| :-- | :--- | :--- |
| D1 | `GameOverPodium` (Classic) | Player names are `PodiumRankName` = near-white `#F2F2F2` **on cream: illegible**. Scores are yellow on cream (low contrast). The winner line is `LabelSuccess` 13 px — the most important sentence of the match is the smallest text in the modal. |
| D2 | `GameOverPodium` (points modes) | `setup()` swaps the buttons to `MusicQuizContinue`/`MusicQuizChoice`, which render tiny outlined text in the same 220×50 boxes: the two podiums of the game look different for no reason. |
| D3 | Settings, SinglePlayer | Unthemed `CheckBox`/`OptionButton`/`HSlider`/`HSeparator` (see 2 above). |
| D4 | `SinglePlayerModal` `REGOLE ⚙`, `DeckBuilderModal` `🎲 CASUALE BILANCIATO` | Emoji/pictograph mixed into text — forbidden by the UI rules. The ⚙ even renders as a lilac colour glyph. |
| D5 | `DeckBuilderModal.gd:246` | Library rows not in the deck get `ActionDensePrimary` (**cyan**): 869 cyan `+ AGGIUNGI`. **Regression** of the 2026-10-13 owner decision "the repeated action is white, yellow marks the rare state". |
| D6 | `CollectionModal.tscn` | `+ NUOVO MAZZO` and `MODIFICA` are `ActionDenseGo` (yellow) — **regression** of the same decision ("they compete with SCEGLI MAZZO, which is the CTA"). |
| D7 | `DeckViewModal.gd:129` | The selected card row is `ActionPrimary` (cyan); the theme's rule is that a **selection** is yellow. Rows are 24 px buttons whose text gets cut ("…The Platter"). |
| D8 | `ExitConfirmModal`, `MessageModal` | `ModalShellDanger` carries 32/28 content margins **and** the scene's `MarginContainer` adds 32/28 again: 64 px padding, the text floats in a pink frame. |
| D9 | `MessageModal` callers | Always the pink danger shell, but the callers are of two kinds: an **event** ("L'host si è disconnesso") and a **validation problem with a fix** ("Servono avversari", "Mazzo troppo piccolo"). Five call sites pass **hard-coded Italian**: `MusicQuizScene.gd:180,185`, `MusicabandaScene.gd:212`, `WaitingRoomScene.gd:343,347`. |
| D10 | `NamingDialog` | Not a `BaseModal`: no entrance animation, its own 60 % black `Backdrop` **on top of** `ModalDimmer` (88 %), so the screen is dimmed twice. Subtitle hard-codes "+1 gettone" while `RulesModal` lets the reward be 0–3. Empty fields make CONFERMA STIMA silently do nothing. Nothing says the clock is frozen for everyone while it is open. |
| D11 | `NamingDialog` + `OverlayManager` | **Likely bug (code reading, not reproduced):** the dialog has no `on_esc()`, so ESC makes `OverlayManager` call `pop_modal()` directly; `cancelled` is never emitted, so `GameScene` never calls `_request_naming_pause(false)` and the turn could stay frozen for every peer. Verify before the redesign. |
| D12 | `NamingDialog.gd`, `StartCountdown.gd` | Indented with **4 spaces** — AGENTS.md says `.gd` is tabs. |
| D13 | `PlayModal` | The IP field is squeezed to ~90 px and shows "127.0.0." while the host card is mostly empty. |
| D14 | `SettingsModal` | 140 px label column, but "Volume Brani in Gioco:" / "Volume Musica Lobby:" are wider, so the sliders start at three different x positions (Spanish will be worse: "Volumen de canciones en partida:"). Header "IMPOSTAZIONI AUDIO & SISTEMA" is longer than it needs to be. |
| D15 | `CollectionModal` | Preview pane is ~70 % empty white; the "use this deck" action becomes a grey disabled "MAZZO ATTIVO ✓" button (a state shown as a dead button); list says "MEGAMIX 1", the preview says "MEGAMIX1". |
| D16 | `SinglePlayerModal` (bots) | The bot list scroll is 160 px: the third bot is cut in half; every row has a pink 44 px ✕ (seven pink buttons with 7 bots). Choosing MusicQuiz with "solo" is allowed and only fails *after* AVVIA with a `MessageModal`. |
| D17 | `RemotePauseOverlay` (others' view) | The only button is a big pink ABBANDONA; nothing shows *who* paused beyond a sentence, and the expected action (wait) has no visual. |
| D18 | `OverlayManager` | A modal opened on top of another (e.g. "MAZZO TROPPO PICCOLO" over SinglePlayer, observed) is **not separated from it**: the dimmer sits under the whole stack, so two cream sheets merge into one. The modal underneath needs dimming too. |

---

## 2. Design direction: the neo card is the source

The card is the most finished object in the game and the owner's reference. Today the UI
around it speaks two other languages: the HUD is a **dark terminal** (thin neon line on black,
no shadow, `Chassis`/`PhaseBanner`/seats), the modals are a **cream form** (paper, 1 px grey
rules). The card is a **printed object**: warm paper, thick ink outline, flat colour blocks,
hard offset shadows. The goal is that every surface looks like it was **printed by the same
press as the cards** — not that everything becomes a card.

### 2.0 The card's grammar (measured from `card_neo.gdshader`, `card_back_neo.gdshader`, `CardLook`)

| Element | On the card | What it becomes in the UI |
| :--- | :--- | :--- |
| **Paper** | cream `#F4EBD6`, flat, no grain | the one light surface colour (modals, plates, light panels) |
| **Ink** | `#111113`; outline 11/500 of the card width (≈3.7 px at 168 px), corner radius 38/500 | the one outline colour; outline weights on a small scale (2 / 3 / 4 px); radius from one ratio |
| **Wedges** | cyan `#00D7EB` 45° corner cuts, with a tiny hand-cut wobble on the back | a **corner mark** on "object" surfaces (a modal, the active seat, the phase banner, power cards) — never on buttons, chips or inputs |
| **Year banner** | purple `#8C46F2` block, ink outline, hard offset shadow, cream text | the **plate**: the title/label block of a surface (modal titles, phase title, kickers), in the family colour |
| **Cover frame** | ink frame 6/500 + hard offset shadow 8/500 | the frame of **every** album art outside the card (Collection, DeckView, DeckBuilder, podium) |
| **Hard shadow** | offset, no blur, ink | the only shadow in the UI; HUD panels gain it, no soft glows |
| **Vinyl record** | the back: record, grooves, tonearm, screws | the **audio / waiting** motif only: loading, "searching rooms", empty states, cassette; screws only on device bodies |
| **Verdict** | green `#2DCD5F` / pink `#FF2A6D` | the only right/wrong colours in the UI |

### 2.0.1 Restraint rules ("senza forzature")

1. **One accent per surface.** A surface gets wedges *or* a plate *or* a coloured border, not
   all three — except modals and the phase banner, which are the "covers" of the UI.
2. **Wedges are fixed-size marks, not scaled cards.** 28–48 px depending on the surface size,
   two corners at most, same corners as the card front. A 1440 px modal does not get 300 px
   wedges.
3. **Buttons stay buttons.** The action buttons already share the card's grammar (ink border,
   hard shadow, flat fill): they are not touched beyond the palette.
4. **The HUD stays dark.** Dark plates read better on the felt than cream ones and keep the
   cards the brightest objects on the table. HUD panels change *material* (ink outline + hard
   shadow + one accent), not *value*.
5. **No literal card shapes where a card would be a lie.** A seat is not a card; a power *is*
   a card ("carta potere"), so `PowerCard` may look like one.
6. **No paper grain, no textures, no decoration without a job.** The vinyl appears only where
   something is playing or loading.

### 2.0.2 One palette for cards and UI

Measured in `neo.tres`: **6 creams** (`#FAF2DB`, `#FAF7EE`, `#FAF7ED`, `#FFFEEB`, `#F2F0E6`,
`#FFFACC`), **3 greens** (`#2ED170`, `#33D973`, `#26FF6B`), **2 cyans** (`#00F0FF`, `#43F6FF`),
**2 purples** (`#9E4CFF` and the card's `#8C46F2`), **2 pinks** (`#FF2A6D`, `#D91252`),
ink `#101010` against the card's `#111113`. The card picked one of each (2026-10-15, owner's
choice). Plan: one palette of named tokens (paper, ink, cyan, purple, yellow, pink, green,
plus 2–3 dark HUD values), written at the top of `neo.tres` and in ARCHITECTURE §5, used by
the theme **and** by `CardLook` (wedge/banner colours), with a `test_theme_system` check that
every colour in `neo.tres` belongs to the palette. Which cyan wins (`#00D7EB` card or `#00F0FF`
UI) is an owner decision (§8).

### 2.0.3 How it is built without breaking "the theme decides"

`StyleBoxFlat` already does paper, ink outline, radius and hard offset shadow (the modal shell
uses `shadow_offset` 8). It cannot draw wedges. Recommended: a small `CornerMarks` Control
(scenes/ui) that draws the two wedges with `draw_colored_polygon`, reading **colour and size
from the theme** (`get_theme_color("wedge", …)`, `get_theme_constant("size", …)`) with its own
theme type and variations (`CornerMarksAlert`, `CornerMarksMoment`…). The look stays in
`neo.tres`, no shader exception is added, no `add_theme_*_override`. Rejected: a UI shader
(a second exception to the theme rule) and 9-slice textures (colours baked into PNGs).

### 2.0.4 Modals in this language

**A modal is a large card laid on the table.** Card paper, thick ink outline, hard shadow, the
two wedges in the family colour, and the title on a **plate** (the year-banner treatment)
overlapping the top edge. This replaces the "ink header band" idea of the first draft, which is
kept only as the alternative to compare in the mockup.

### 2.1 Four families, one anatomy

| Family | Modals | Header accent | Tone of voice |
| :--- | :--- | :--- | :--- |
| **Alert** | ExitConfirm, MessageModal (error/warning), RemotePause | pink `#FF2A6D` (danger) / purple `#8C46F2` (pause, info) | a question or a fact, one decision |
| **Moment** | NamingDialog, GameOverPodium, StartCountdown | yellow `#FFE600` | the game talking, loud and short |
| **Setup** | PlayModal, SinglePlayerModal, GameRulesModal, SettingsModal | cyan `#00F0FF` | configure, then commit |
| **Browser** | CollectionModal, DeckViewModal, DeckBuilderModal | cyan | a workspace: list + detail |

Every modal is built from the same four slots:

```
      ┌──────────────────────┐
┌─────┤  TITLE PLATE         ├──────────────────────┬────◣ ← ModalShell: card paper, 4 px ink
│     └──────────────────────┘ (family colour,      │ ✕ ◥│    outline, card radius ratio, 8 px
│  KICKER (caption caps)        ink outline, hard   └────┘│    hard shadow; ◣◥ = CornerMarks
│                               shadow, cream text)       │    in the family colour
│──────────────────────────────────────────────────────────│
│  BODY  — sections as cards (Well), field rows on a grid  │ ← content height, no fixed min height;
│                                                          │    max height + scroll for long ones
│──────────────────────────────────────────────────────────│
│  [ quiet / tertiary ]                    [ PRIMARY ▶ ]   │ ← ModalFooter: fixed order everywhere
└──────────────────────────────────────────────────────────┘
```

- **Title plate** (`ModalTitlePlate`): the card's year banner at modal size — a block in the
  family colour, ink outline, hard offset shadow, title in display caps (~34 px). Cream text on
  purple/pink, ink text on yellow/cyan (contrast). It overlaps the top edge of the shell, the
  way the banner sits on the card. The kicker under it names the context ("ATTENZIONE",
  "IMPOSTAZIONI", "FINE PARTITA", "MUSICSTER CLASSIC · REGOLE").
- **Corner marks**: two `CornerMarks` wedges in the family colour, same corners as the card
  front. The close ✕ sits inside the top one.
- **Alternative for the mockup only**: the first draft's ink header band (closer to the HUD).
- **Close ✕**: one role `ModalClose`, 44×44, ink glyph on the corner wedge, no box of its own
  (closing is not destructive, so it is not pink). Shown only where closing is a valid "no" (setup/browser, not alerts or
  the podium, which close through their own buttons).
- **Footer**: quiet actions left, the commit action **right**, always. Alerts: the safe choice
  on the left, the consequence on the right. One primary per modal (theme rule).
- **Sizes**: three widths, by family — S 600 (alerts, moments), M 900 (setup), L 1440×880
  (browsers). Height = content, capped (setup 860, then the body scrolls).
- **One dimmer**: only `Main/OverlayLayer/ModalDimmer`. Modals carry no backdrop of their own.
  With two modals stacked, the dimmer moves to sit between the top modal and the rest (D18).
- **Album art** anywhere in a modal uses the card's cover frame (ink frame + hard shadow);
  loading and empty states use the vinyl motif (a small spinning record), not a sentence alone.
- **Motion**: keep `BaseModal`'s pop. Add one per-family beat: alerts shake 4 px once
  (danger only), moments pop the title, browsers none.

### 2.2 Body language

- **Sections** (`ModalSection`): caps 16 px, ink, with a short 3 px accent bar on the left —
  replaces 20 px grey subheading + 1 px separator.
- **Field rows on a grid**: label column sized to the longest label of the *current locale*
  (a `GridContainer`, not a fixed 140 px), control, value. Optional hint line under the label
  (`FieldHint`, 13 px muted) to explain what a value does.
- **Themed controls** (new in `neo.tres`): `HSlider` (ink 6 px track, accent fill, square
  ink-bordered grabber), `CheckButton` as a neon toggle switch, `OptionButton` as a white
  field with an ink border and chevron (the `NameField` look, not a button), `PopupMenu`
  (ink panel, cream text, cyan hover), `HSeparator` (2 px ink), `VScrollBar` (ink thumb),
  `TextEdit` (= `NameField`), tooltips (ink panel).
- **Segmented choice** (`Segment` role, toggle buttons in a `ButtonGroup`): white tiles, the
  pressed one yellow — the theme's own "selection is yellow" rule. Replaces radio checkboxes.
- **Steppers** for small integer ranges (− value +) instead of sliders: precise, readable, and
  the value sits between the buttons instead of in a detached badge.

---

## 3. Alert family

### ExitConfirmModal
Communicates: "you are about to leave *this* — here is what you lose".
- Header pink, kicker "ATTENZIONE", title the question (`EXIT_*_TITLE`, unchanged).
- Body: one sentence of consequence per context; for the host in a match add who else is
  affected ("Tutti i giocatori torneranno alla lobby.") — **check the actual behaviour first**.
- Footer: safe left (RESTA / RIPRENDI PARTITA, white), consequence right (pink). Key hints as
  small chips inside the buttons (`ESC`, `INVIO`) instead of the `TipLabel` sentence — **only if
  Enter really confirms** (EXIT_TIP claims it; not verified).
- Fix D8 (double padding): margins come from the stylebox *or* the `MarginContainer`, not both.

### MessageModal
Communicates: an event, or a problem the player can fix.
- API: `show_message(title, body, kind := Kind.ERROR, action := {})` with kinds
  `INFO` (purple header), `WARNING` (yellow), `ERROR` (pink). All 10 call sites (`grep show_message`) are
  updated, and the 5 hard-coded Italian ones become keys (`it`/`en`/`es`).
- Optional second button for a fix ("AGGIUNGI UN BOT", "CAMBIA MAZZO") when the caller can
  offer one; otherwise one primary "HO CAPITO".

### RemotePauseOverlay
Communicates: "the game is frozen; who froze it; what you can do".
- Header purple, big "PAUSA" title, a player chip (avatar disc in `NetworkManager.player_color`,
  reusing `SeatAvatar`) + "Giulia ha messo in pausa".
- Pauser: RIPRENDI as the primary (yellow, right), ABBANDONA pink dense on the left; optional
  IMPOSTAZIONI (owner question).
- Others: a waiting indicator (three pulsing ♪ pips) + "Solo Giulia può riprendere";
  ABBANDONA as a **dense** pink button so leaving is available but not the headline.

---

## 4. Moment family

### GameOverPodium (all modes — one look)
Communicates: who won, by how much, what now.
- Header yellow, kicker = mode name, title "PARTITA CONCLUSA!".
- **Winner block**: avatar disc in the player colour, name in display size (yellow, ink
  outline), score line under it ("10/10 CARTE" or "12 PUNTI").
- **Podium steps** for places 1–3 (three ink plinths of different heights with rank numbers),
  then rows for 4–8 (`RankRow`: rank chip, avatar, name, score; Classic adds the `SeatPip` card
  bar and tokens). Local player marked TU, as on the seats.
- One button set for every mode: GIOCA ANCORA (`ActionGo`, right), ESCI AL MENU (white, left).
  Removes the points-mode role swap (D2) and the illegible roles (D1).
- Confetti/pop on the winner block (the script comment promises confetti; there is none).
- Note: if only the host can start a rematch, clients need a state ("IN ATTESA DELL'HOST") —
  **check `rematch_requested` handling** before the mockup.

### NamingDialog
Communicates: "name it, win tokens — the clock is stopped for everyone".
- Becomes a `BaseModal` (animation, `on_esc()` that emits `cancelled` → fixes D11), loses its own
  backdrop (D10), tabs indentation (D12).
- Header yellow, title "INDOVINA IL BRANO"; a stake chip "+N GETTONI" built from the active
  rules (no hard-coded "+1"); a purple "TEMPO FERMO PER TUTTI" chip so the pause is visible.
- Two big fields (title, artist), CONFERMA disabled until both are filled, ANNULLA left.

### StartCountdown
Not on the modal stack (full-screen overlay with its own backdrop, which is right here). Light
touch: tabs indentation (D12); optionally a line under the number with the mode name and who
starts ("TOCCA A GIULIA") so the 3 seconds carry information.

---

## 5. Setup family

### SinglePlayerModal — the biggest UX gain
Communicates: "pick a game, pick opponents, go".
- **Mode first, as tiles** (Classic, Musicabanda, Hardcore, MusicQuiz): name, one-line
  description, players needed. A dropdown hides what the modes *are*; this is the place where a
  new player learns it.
- **Opponents as a segmented control** (SOLO / CONTRO I BOT). A mode that needs opponents
  disables SOLO with the reason under it, instead of failing after AVVIA (D16, prevention over
  error message).
- **Bot rows**: avatar disc in the bot's colour, name field, difficulty as a 4-step segment
  (F M D E) or a themed option, quiet ✕ (white, dense). The list grows with the modal up to the
  height cap, then scrolls — no half-cut rows.
- Deck row: current deck name + card count + "CAMBIA" (opens Collection) — or the themed option
  button; rules row: summary of the active rules ("10 carte · 2 gettoni · scambio 3") +
  "MODIFICA REGOLE" (no ⚙, D4).
- Footer: ANNULLA left, AVVIA PARTITA ▶ right.

### PlayModal (multiplayer)
- Name field stays on top (it is shared by both paths).
- Left card CREA STANZA: one line of explanation, one primary button, "Porta 7777" as a caption —
  compact, no void.
- Right card PARTECIPA: the LAN list is the hero — room rows (host name, mode, n/8 players,
  ENTRA white dense) and an animated empty state "RICERCA STANZE…" with pulsing ♪.
  "Connessione manuale" collapsed under a disclosure; when open: IP field full width, code field,
  CONNETTI (D13).
- Status/errors inline next to the field they concern; no empty reserved row.

### GameRulesModal
- Title carries the mode: kicker "MUSICSTER CLASSIC", title "REGOLE DELLA PARTITA".
- Rows grouped in sections: **VITTORIA** (carte per vincere, carte iniziali), **GETTONI**
  (iniziali, costo scambio, costo salto, ricompensa indovina), **INDOVINA** (tolleranza).
  Musicabanda/MusicQuiz rows (built in `GameRulesModal.gd:85`) slot into the same section
  template — **render each mode during the mockup**.
- Steppers for 0–3 / 1–5 ranges, slider only for 5–20 and the tolerance %. Each row has a hint
  ("Quante carte servono sulla linea del tempo per vincere") and a "modificato" dot when it
  differs from the default. Read-only mode (`setup(…, is_read_only)`) shows the same rows locked
  with a "SOLO L'HOST PUÒ MODIFICARE" chip.
- Footer: PREDEFINITI (quiet, left), ANNULLA, CONFERMA (right).

### SettingsModal
- Title "IMPOSTAZIONI"; two sections AUDIO and SCHERMO E LINGUA on the field grid (D14).
- Five volume rows: label, themed slider, value; optional mute toggle per row (owner question).
- Fullscreen as a toggle switch; theme and language as themed option fields (D3).
- Footer: ANNULLA left, SALVA ED ESCI right. ✕, ANNULLA and ESC all revert (current behaviour,
  keep).

---

## 6. Browser family

### CollectionModal
- Left: **deck tiles** instead of 24 px caps buttons — a 2×2 mosaic of album covers
  (`ArtCache`), name, "209 carte · 1–8 giocatori", a thin decade bar, badges ATTIVO /
  PERSONALIZZATO. Selected tile = yellow border (selection rule).
- Right: deck detail — name (one spelling, D15), description, stat chips, a decade histogram
  (the builder already computes it: `DeckBuilderModal._build_deck_stats`), sample tracks as rows
  with a cover thumb and ▶ preview.
- Actions: primary "GIOCA CON QUESTO MAZZO"; when it is already active, an ATTIVO badge in the
  header instead of a dead grey button. MODIFICA white, ELIMINA pink dense (custom decks only),
  VISUALIZZA CARTE white. `+ NUOVO MAZZO` white in the header (fix D6).

### DeckViewModal
- Compact rows (`TrackRow`: year chip · title · artist, 16 px, no truncation of short titles) or
  a grid of mini cards — the scene already has a `CardsGrid` that is unused. Selected row yellow
  (D7). Decade filter chips shared with the builder. Subtitle "209 carte" / "12 risultati".
- Preview pane is the strongest part today (real card + ASCOLTA): keep, add year/title/artist
  text under the card for accessibility.

### DeckBuilderModal
Already functional; fix the language, not the workflow.
- Fix D5 (white `+ AGGIUNGI`, yellow `INCLUSO ✓`) and D4 (no 🎲: "CASUALE BILANCIATO ▾").
- Tabs as real tabs (`TabChip` attached to the panel edge), not three buttons in a row.
- Right pane: a **playability progress bar** in its header ("0 / 25 per giocare da soli",
  thresholds for more players marked on the bar) replacing the footer sentence; an empty state
  ("Aggiungi brani dalla libreria a sinistra") instead of a blank well.
- Title "CREA MAZZO" (drop "(DECK BUILDER)").

---

## 7. Game-scene UI in the card language

Evidence: `game_classic_a/b.png` (solo Classic, 2 bots, listening phase). The action buttons and
the cards already agree; everything else on the HUD is "thin cyan line on black".

### 7.1 What the render shows

| # | Element | Observed |
| :-- | :--- | :--- |
| G1 | Top bar, seats, phase banner, cassette, chat | All the same material: black/navy fill, 3 px cyan line, no shadow. Reads as a terminal next to printed cards; the active seat differs from the others only by a brighter line. |
| G2 | Top bar ⚙ | Colour pictograph (lilac gear) inside a white button — same problem as D4. |
| G3 | `PhaseBanner` | Keeps its full height when the subtitle is empty (big empty black box), and its width changes between frames (≈1140 → 1080 px): the banner jumps. |
| G4 | Action bar | Disabled COMPRA CARTA is grey text on a grey box: unreadable, and it does not say why (not enough tokens). |
| G5 | `CassettePlayer` (Classic) | "IN RIPRODUZIONE…" printed twice, one line under the other. |
| G6 | Coins | The only gradient-shaded element on screen (raster gold coin); the card language is flat. |
| G7 | `ChatBox` | In a solo match with bots the empty "[ CHAT MULTIPLAYER ]" field still sits on the table, low contrast. |
| G8 | Palette | HUD cyan `#00F0FF` next to card cyan `#00D7EB`, theme purple `#9E4CFF` next to the year banner `#8C46F2`: visibly two cyans on the same screen (seat avatar vs card wedges). |

### 7.2 Per component (deltas, restraint rules of §2.0.1 apply)

- **All HUD plates** (`Chassis`, `PlayerSeat`, `PhaseBanner`, cassette, chat): keep the dark fill;
  switch to the card material — ink outer outline 3 px, card radius ratio, **hard offset shadow**
  (6 px ink) so they sit *on* the felt like the cards do. The coloured line becomes the one
  accent of the surface, not its whole identity.
- **`PlayerSeat`**: the avatar disc becomes a small **record label** (disc in the player colour
  with a thin ink ring and centre hole) — the vinyl motif where it means "this is a player of the
  music". Active seat: `CornerMarks` in its player colour instead of a brighter border; the
  "▼ DI TURNO" tag becomes a tiny plate. Pips stay.
- **`PhaseBanner`**: the title sits on a **plate** (year-banner treatment) in the phase colour,
  overlapping the top edge of the banner; the banner hugs its content (no empty subtitle row) and
  keeps a fixed width (G3). Verdict phases use the card verdict colours.
- **`TurnClock`**: unchanged digits; the caption ("TEMPO", "SCOMMESSE") on a small plate.
- **Action bar**: buttons unchanged except the palette; disabled state gets readable text and a
  reason in `ActionHint` ("SERVONO 3 GETTONI") (G4).
- **`CassettePlayer`**: already a device; give it the screws (it is the one object that *should*
  have them) and the hard shadow; fix the duplicated label (G5).
- **`TimelineSlot`**: the open slot's dashed outline takes the card's radius and proportions, with
  ghost wedges at 20 % so the slot reads as "a card goes here".
- **`PowerCard`** (Musicabanda): it *is* a card — card paper, ink outline, wedges, cost on a plate.
  Not rendered yet: verify against the approved Musicabanda layout before touching it.
- **`TokenWallet`**, **effect chips**: material only (outline + hard shadow); coins redrawn flat
  (ink-outlined disc, yellow fill, one highlight) everywhere they appear (G6) — **owner decision**,
  since the coin is a recognisable asset.
- **`ChatBox`**: hidden when nobody can read it (solo/bots only) — **owner decision** (G7).
- **Background felt**: out of scope.

These are **material and palette changes**: no layout of the approved game screens moves,
except the phase banner's height/width fix.

## 7b. Theme work (all in `neo.tres`, deltas only)

New base-type entries: `CheckBox`, `CheckButton`, `OptionButton`, `PopupMenu`, `HSlider`,
`HSeparator`, `VScrollBar`, `TextEdit`, `TooltipPanel`, `TooltipLabel`.

New roles (names say what the element *is*):

| Family base | Roles |
| :--- | :--- |
| `PanelContainer` | `ModalTitlePlate` (+ `…Alert`, `…Pause`, `…Moment`; the default is the setup/browser cyan), `ModalFooter`, `FieldCard`, `PodiumStep`, `PodiumStepFirst`, `RankRow`, `DeckTile`, `DeckTileSelected`, `StatChip`, `StakeChip`, `CoverFrame` (album art outside the card), `PhasePlate` (+ phase tones), `ClockPlate` |
| `Label` | `ModalTitle` (+ tone variants for text on light/dark plates), `ModalKicker`, `ModalSection`, `FieldLabel`, `FieldHint`, `PodiumWinnerName`, `RankNumber` |
| `Button` | `ModalClose`, `Segment`, `StepperButton`, `TabChip` |
| `CornerMarks` (new Control type, theme colours `wedge` + constant `size`) | `CornerMarks` (cyan), `CornerMarksAlert`, `CornerMarksPause`, `CornerMarksMoment`, `CornerMarksGhost` (timeline slot, 20 %); seat marks take the player colour from code, like `BetBadgeTinted` (the colour is data, not design) |

Changed, not new: the HUD styleboxes (`hud_plate`, `chassis_*`, `PlayerSeat*`, `PhaseBanner`,
cassette, chat, wallet) gain ink outline + hard shadow; all creams/greens/cyans/purples/pinks
collapse onto the palette tokens (§2.0.2).

Retire after migration: `ModalShellDanger` (its role moves to the plate), the
`PodiumRankName`/`PodiumRankScore` pair, the points-mode role swap in `GameOverPodium.gd`.
Update ARCHITECTURE §5 role vocabulary in the same commits.

---

## 8. Questions for the owner (answer before the mockup)

1. **Modal header**: the card-derived title plate + corner wedges (recommended, §2.0.4), or
   the first draft's ink band? The mockup shows both on the same four modals.
1b. **Palette**: which cyan and which purple become *the* tokens — the card's (`#00D7EB`,
   `#8C46F2`, chosen 2026-10-15) or the UI's (`#00F0FF`, `#9E4CFF`)? Recommended: the card's,
   since the card is the reference; the HUD cyan would get slightly deeper.
1c. **Coins** redrawn flat in the card style (G6), and **chat hidden** in solo/bot matches (G7)?
1d. **Wedges on the HUD**: only on the active seat and the phase banner (recommended), or also on
   the top bar and cassette? (Restraint rule 1 says no.)
2. **Button text colour**: AGENTS.md says "never black text on buttons — light text with a
   drop shadow", but Neo's documented `Button` family uses near-black text, and every render shows
   black text on cyan/yellow/pink. Which rule wins? This plan does not change button text until
   you decide.
3. **Commit colour**: should "start playing" actions (AVVIA PARTITA, GIOCA ANCORA, CREA STANZA)
   be yellow `ActionGo` and "confirm/save" actions stay cyan `ActionPrimary`? Today it is mixed.
4. **SinglePlayer mode tiles** instead of the dropdown: OK? (It is the largest layout change.)
5. **Pause**: add IMPOSTAZIONI to the pause screen? Per-row mute toggles in Settings?
6. **Podium**: confetti yes/no; and confirm who can trigger GIOCA ANCORA in multiplayer.

---

## 9. Phases

Each phase on its own `agents/modals-<topic>` branch, merged only when its renders and tests are
green. Sub-agents: at most 5, announced before use; if parallel, each in its own worktree.

| Phase | Content | Gate |
| :--- | :--- | :--- |
| 0 | Owner answers §8. Fix-only items that need no design (D11 verify + fix, D12 tabs, D9 hard-coded strings, D5/D6 regressions, D4/G2 pictographs, G3 banner jump, G5 duplicated cassette label, `tools/card_preview` repair) can land first as `agents/ui-fixes`. | owner OK |
| 1 | **Mockup**: Exit, Podium, SinglePlayer, Collection, **and one game frame** (listening phase, same as `game_classic_b.png`) — plate+wedges vs ink band for the modals, current vs card-material HUD for the game frame. Static images. | owner approves one direction |
| 2 | **Palette + foundation**: palette tokens and the colour test (§2.0.2), `CornerMarks`, theme base types (§7b), title plate / footer / close roles, a `ModalHeader.tscn` component (plate, kicker, close, marks) instanced by each modal, `tools/ui_render.gd` committed for before/after renders. | theme test green, render diff: palette change alone must be near-invisible |
| 3 | Alert family | renders + tests |
| 4 | Moment family | renders + tests |
| 5 | Setup family | renders + tests |
| 6 | Browser family | renders + tests |
| 7 | **Game-scene UI** (§7.2): HUD material, seats, phase banner plate, slots, cassette; then Musicabanda/MusicQuiz components after rendering them. | renders of every mode and phase + the game test suites |
| 8 | Docs: ARCHITECTURE §5 (palette, card language, `CornerMarks`, modal anatomy), CARD_LOOK_GUIDE (the card colours are now palette tokens), USER_GUIDE if a flow changed, HANDOUT entry per phase. | — |

### Constraints the implementation must respect
- **No `theme_override_{colors,fonts,font_sizes,styles}` and no `add_theme_*_override`**; only
  `theme_override_constants`. New roles declare only their delta. `test_theme_system` enforces it.
- `BaseModal` resolves `$CenterContainer/PanelContainer`, and every modal script has hard-coded
  path fallbacks. **Keep that path** (the header goes *inside* the panel) or update `BaseModal`,
  every script, and `test_chat_and_modals`, `test_layout_parity`, `test_scene_loading`.
- Every new or changed string gets `it`, `en`, `es` cells, then `godot --headless --path godot
  --import`. Design for Spanish length (+30–60 %).
- Mode-specific rule rows and bot rows are built in code: they must use the same roles as the
  scene-built rows.
- Italian in the UI, no emoji in text, procedural ♪ pips where an icon is needed.

## 10. Verification
- Before/after renders of every modal and every state listed at the top (incl. the ones not
  rendered yet), at 1920×1080 and 1280×720, in `it` and `es`.
- At least the alert and moment modals rendered **over a live game table**.
- Tests: `test_theme_system`, `test_scene_loading`, `test_layout_parity`, `test_chat_and_modals`
  (already fails 2 checks on `RemotePauseOverlay` — the pause redesign should fix or explain
  them), `test_deck_builder`, `test_singleplayer_rules`.
- Game phase: renders of Classic (listening, betting, verdict ok/ko, podium), Musicabanda and
  Hardcore (powers, effects), MusicQuiz (chooser, guesser, reveal), with 3 and 8 players; plus
  `test_ui_components`, `test_musicabanda_scene`, `test_musicquiz_scene`, `test_card_look`,
  `test_opponent_seat`, `test_timeline_slot`, `test_bet_pass`.
- Side by side: a card and every new surface in one frame, to check the "same press" feel.
- `tools/theme_audit.gd` values diff for each phase.
- A real Windows export for the visual sign-off (editor ≠ packed scene).
