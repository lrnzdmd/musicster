# Tutorial Plan

A short, lively tutorial that appears the **first time** a player opens each mode or each
screen that needs explaining (Collection, Deck Builder, Achievements…), told by the game's own
avatar stickers, with a **"Non mostrare più"** check. Every page is one or two lines: the goal is
"you know what this button does", not a manual — `docs/USER_GUIDE.md` stays the manual.

Status: **Phases 1-4 & 6 done** (model, `Tutorials` service, settings, `TutorialModal`, catalog content with all 16 modes and 9 screens, triggers in all screens & waiting room & solo setup, `TutorialTip` non-modal notifications, achievement 'Studente modello', replay buttons, full test coverage).
The catalog holds all 25 tutorials (16 modes + 9 screens), and matches emit tips on ToastLayer. Owner decisions are settled in §8.
Deviation: the modal itself is not `@tool` (no modal is, `BaseModal` is not); its parts have the Editor
Preview and the whole modal is the `ui_render` shot.

## 1. What the player sees

```
 ┌────────────────────────────────────────────────────────────┐
 │                                                            │
 │   ┌──────┐   ╭───────────────────────────────────────╮     │
 │   │ (·‿·)│   │ CLASSICO                              │     │
 │   │ /|\  │ ◄─┤ Ascolta il brano e mettilo nella tua  │     │
 │   │ / \  │   │ linea del tempo: prima o dopo?        │     │
 │   └──────┘   ╰───────────────────────────────────────╯     │
 │   Elvis       [ diorama: a card flies into a slot ]        │
 │                                                            │
 │   ● ○ ○ ○        [☑ Non mostrare più]  [INDIETRO] [AVANTI] │
 └────────────────────────────────────────────────────────────┘
```

- A **guide character** (an `AvatarSticker`) slides in from the side and changes pose with the
  page: standing on the first, pointing when the page highlights something, jumping on the last
  ("HO CAPITO!"), sad on a "watch out" page (wrong placement, lost token).
- A **speech bubble** with the page title and one or two lines, typed in quickly.
- An optional **diorama**: a tiny live scene built from the real components (a `Card` flying into
  a `TimelineSlot`, a `BetToken` dropping, the `PowerBar` lighting up), so the explanation moves
  instead of being a screenshot that goes stale at the next restyle.
- An optional **spotlight**: the rest of the screen dims and one real node (by unique name) stays
  lit, the guide pointing at it — "questo è il tuo gettone".
- Page pips, INDIETRO / AVANTI, and on the last page **HO CAPITO**.
- The **"Non mostrare più"** check. ESC or the last button closes it.

## 2. Two kinds of tutorial

| Kind | When | Blocks? | Example |
| :--- | :--- | :--- | :--- |
| **Intro** (modal, 2-5 pages) | first open of a screen; first time a mode is chosen, *before* the match | yes, it is a modal, but never while a clock is running | "Musicabanda: i poteri" |
| **Tip** (one bubble, non-modal) | the first time a match event happens (bet window opens, first power affordable, the listening timer under 10 s) | **never**: corner bubble, auto-hides, clicks pass through | "Puoi scommettere che sbaglia: 1 gettone" |

Why two: in a multiplayer match the listening timer and the bet window are real-time and shared.
A modal there would cost the player the turn. So everything that needs reading happens in the
lobby/waiting room, and inside a match only tips appear.

### When a mode intro shows

- **Solo** (`SinglePlayerModal`): when the player confirms a mode not seen yet, before the scene
  change.
- **Multiplayer**: in the `WaitingRoomScene`, on every peer, when the room's mode becomes one that
  peer has not seen (the host changing mode, or joining a room). The waiting room has no clock, so a
  modal is fine. A player who still has it open when the host starts just gets it closed by the
  scene change; it will show again next time (it was not dismissed).
- **Replay**: a `COME SI GIOCA` button in the pause menu and in the rules modal opens the
  current mode's intro at any time, ignoring the "seen" flag. In a multiplayer match it opens over
  the pause, which `PauseSync` already handles.

## 3. Architecture (follows the patterns in place)

### Data — `data/tutorials/`

Same shape as achievements and avatars: data-driven resources, one catalog.

- `TutorialPage` (Resource): `title_key`, `body_key` (keys in `translations/strings.csv`),
  `pose` (`AvatarCatalog` pose: STAND / JUMP / TURN-point / WIN-kneel / SAD), `spotlight`
  (`StringName`, a unique node name, or empty), `diorama` (`PackedScene` or null).
- `TutorialDef` (Resource): `id` (`StringName`, saved on disk, never rename), `kind`
  (INTRO / TIP), `guide` (avatar id), `pages: Array[TutorialPage]`.
- `TutorialCatalog` (Resource): `data/tutorials/catalog.tres`, the list of every `TutorialDef`.

**A mode describes itself** (AGENTS §3): `BaseGameMode.tutorial_id() -> StringName` returns
`&"mode_" + mode_id()`. Variants that only change one rule can return their parent's id plus a
one-page delta (see §5). A screen declares `@export var tutorial_id: StringName` on its root
script; no screen asks "which screen am I?".

### Service — `core/Tutorials.gd` (autoload)

Twin of `Avatars` / `CardSkins`: a thin service, the only door to the catalog and the seen flags.

```gdscript
func should_show(id: StringName) -> bool        # enabled, not dismissed, catalog has it
func show_intro(id: StringName, force := false) -> void  # pushes TutorialModal via OverlayManager
func show_tip(id: StringName, anchor: Control = null) -> void
func dismiss(id: StringName) -> void            # the "Non mostrare più" path
func reset_all() -> void                        # Settings > "Rivedi i tutorial"
signal closed(id: StringName)
```

- **Persistence**: `SettingsManager.tutorials_seen: Array[String]` and
  `SettingsManager.tutorials_enabled: bool` in `settings.json` (no new file). Tests already run
  with settings isolated, and `Tutorials` stays silent in headless runs (`DisplayServer` headless
  or `persistence_enabled == false`), so no suite gets a modal popping up.
- `OverlayManager.push_modal` hosts the intro, so ESC, the dimmer and input blocking come free.
- Tips live on the `ToastLayer` in `Main` (where `AchievementToast` already lives), so they float
  above any screen and never take input.

### Scenes — `scenes/overlays/` and `scenes/ui/components/`

- `TutorialModal.tscn` (overlay): guide sticker + bubble + diorama slot + pips + buttons + check.
  The check is a `SettingRow`-style widget, not a hand-built `CheckBox`.
- `TutorialBubble.tscn` (component, `@tool`, "Editor Preview" group): the speech bubble with its
  tail, reused by the modal and by tips. Inert until the preview is on.
- `TutorialTip.tscn` (component): small sticker face + bubble, slides in, holds, slides out.
- `TutorialSpotlight.tscn`: a full-rect `Control` that draws the dim with a rounded cut-out over a
  target rect; its colours are theme items (`TutorialSpotlight/dim`), never literals.
- `scenes/ui/tutorial/dioramas/*.tscn`: one tiny scene per idea, built from real components
  (`Card`, `TimelineSlot`, `BetToken`, `PowerBar`, `DecadeChips`, `YearRuler`…). A diorama plays
  its loop with `Juice` helpers; the components' own previews stay off (`test_editor_previews`).

### Look and feel

- **Juice**: a new domain `data/juice/tutorial.tres` (`TutorialJuice`): guide slide-in, pose swap
  bounce, bubble pop, typewriter chars/s, page flip, spotlight fade, tip hold. No `const`, no literal
  durations (`test_juice_profile`).
- **Theme**: variations `TutorialPanel`, `TutorialBubble`, `TutorialBubbleTitle`,
  `TutorialPip`, `TutorialTip`, `TutorialCheck` in **both** `neo-dark.tres` and `neo-light.tres`,
  colours as palette tokens.
- **Sound**: reuse `SoundManager` cues — a soft pop per page, the `star_sparkle` on HO CAPITO.
- **Text**: Italian in the UI; keys `TUTORIAL_<ID>_<N>_TITLE` / `_BODY`. Italian and English
  written by hand; the other columns carry English until translated (as done for achievements).
- **Artists**: `docs/ARTIST_GUIDE.md` gets a section "Tutorial": where the juice file is, the theme
  roles, how to swap a guide or a pose in `catalog.tres`, how to preview a page in the editor
  (`TutorialModal` with "Editor Preview" → pick a `TutorialDef`). A button in the
  `musicster_tuning` dock and the `LookProfile` front door point to the same files.

### Guides — which star explains what

Only characters free from the first launch (`ProgressionConfig.base_avatars`), so a guide never
spoils a reward:

| Guide | Explains |
| :--- | :--- |
| `hippie_singer` | first launch, lobby, settings, waiting room (the house host) |
| `elvis_presley` | Classic and its variants |
| `freddie_mercury` | Music Quiz, Intro Flash |
| `david_bowie` | Musicabanda (powers) |
| `michael_jackson` | answer modes: Bersaglio, Re della Decade, Prima o Dopo |
| `john_lennon` | Collection, Deck Builder, Achievements, avatars |

## 4. Screens to cover

| Id | Where it triggers | Pages (Italian draft) |
| :--- | :--- | :--- |
| `screen_welcome` | first boot, `LobbyScene` | Benvenuto in Musicster! / Gioca da solo o con gli amici / Il tuo profilo: nome e personaggio / I Trofei sbloccano look e personaggi |
| `screen_play` | `PlayModal` | Crea una stanza o entra con un codice / Su Steam: invita gli amici / In LAN la stanza si trova da sola |
| `screen_waiting_room` | `WaitingRoomScene` | L'host sceglie modalità e mazzo / Premi PRONTO / Le regole si cambiano qui (spotlight) |
| `screen_collection` | `CollectionModal` | Ogni carta indovinata finisce qui / Le carte rare brillano (foil) / Filtra per decennio e genere |
| `screen_deck_builder` | `DeckBuilderModal` | Cerca un brano o un artista / Aggiungi le tue MP3 / L'anno si può correggere (`YearEditModal`) / Salva e gioca |
| `screen_deck_view` | `DeckViewModal` | Ascolta l'anteprima / Modifica il mazzo |
| `screen_achievements` | `AchievementsModal` | I Trofei / Cosa sbloccano / Il pallino NUOVO |
| `screen_avatars` | `AvatarPickerModal` | Scegli il tuo musicista / I lucchetti si aprono coi Trofei / Il musicista del giorno |
| `screen_settings` | `SettingsModal` | only one page: volumes, theme, look carta, "Rivedi i tutorial" |

## 5. Modes to cover

The registry is `GameRules.modes`: a test walks it and fails if a mode has no tutorial.

| Mode | Intro pages (Italian draft) | Tips in match |
| :--- | :--- | :--- |
| Classico | Ascolta il brano / Trascina la carta nella tua linea del tempo / Stesso anno: prima o dopo va bene / Indovina titolo e artista: +1 gettone / Arriva a 10 carte | bet window opens; first skip affordable; timer < 10 s; first trade (3 gettoni) |
| Pro / Esperto | *Classico* + one page: what changes (title/artist required, …) | — |
| Sopravvivenza, Timeline condivisa, Contro il tempo, Scelta del nemico, A squadre | one-page delta each, then link "Regole del Classico" | first event specific to the variant |
| Music Quiz | Ascolta / Scegli la risposta / Il 50:50 una volta per partita / Punti per la velocità | first power affordable |
| Musicabanda (+ Hardcore) | I poteri: disturbi e aiuti / Costano gettoni / Il gettone di classifica / Hardcore: … | first power affordable; first disturbance received ("ti hanno disturbato!") |
| Bersaglio | Indovina l'anno esatto / Più vicino = più punti | first result |
| Re della Decade | Scegli il decennio giusto | — |
| Prima o Dopo | Il brano è prima o dopo la carta? | — |
| Ordina la mano | Metti in ordine le carte della tua mano / Conferma | — |
| Intro Flash | Riconosci il brano dalle prime note / Più frammenti, meno punti | — |

Exact copy is written in Phase 3 by reading each mode's rules (`rule_fields()`,
`summary_text()`) so the tutorial never contradicts the rules modal.

## 6. Phases

| Phase | Content | Done when |
| :--- | :--- | :--- |
| **1. Model + service** | `TutorialPage/Def/Catalog`, `Tutorials` autoload, settings fields, `BaseGameMode.tutorial_id()` | `test_tutorials` passes: seen/dismiss/reset, silent in headless, catalog loads |
| **2. The modal** | `TutorialModal`, `TutorialBubble`, guide sticker with poses, pips, check, juice domain, theme roles in both themes, Editor Preview | modal previewed in editor and in a `ui_render` shot, both themes |
| **3. Screens + modes content** | all §4 and §5 intros, triggers in the screens / `SinglePlayerModal` / `WaitingRoomScene`, replay buttons, Settings "Rivedi i tutorial" | the test walks `GameRules.modes` and every screen with a `tutorial_id`: def exists, every key in `strings.csv`, every guide is a base avatar |
| **4. Tips** | `TutorialTip` on the `ToastLayer`, event hooks (bet window, power affordable, timer) through existing signals — no new `if mode ==` | a solo Classic match shows each tip once and never pauses |
| **5. Spotlight + dioramas** | `TutorialSpotlight`, the first 4-6 dioramas (card into slot, bet token, power bar, decade chips, year ruler, hand order) | real export checked (the pivot lesson from the cassette reels) |
| **6. Polish** | achievement "Studente modello" (finish every intro), translations, docs | docs updated, full `run_all.gd` green |

Each phase updates `docs/ARCHITECTURE.md` (a "Tutorials" section), `docs/ARTIST_GUIDE.md`,
`docs/USER_GUIDE.md` (how to turn them off / replay), and `docs/HANDOUT.md`.

## 7. Tests

New `tests/test_tutorials.tscn`:
- every mode in `GameRules.modes` resolves a `TutorialDef`;
- every key used by the catalog exists in `strings.csv` (`it` and `en` not empty);
- every guide is in `ProgressionConfig.base_avatars`; every pose exists in `AvatarCatalog`;
- `dismiss` survives a save/load of settings; `reset_all` clears it; a forced replay ignores it;
- with `tutorials_enabled = false` nothing shows; headless never shows;
- a tip never calls `OverlayManager.push_modal`.

Existing guards keep applying: `test_juice_profile`, `test_theme_system`, `test_theme_colours`,
`test_editor_previews`, `test_overlay_widgets`.

## 8. Owner decisions (decided 2026-10-27)

1. **The check's default: ticked** ("Non mostrare più" ☑). The default is "first time only"; a
   player who wants to see it again unticks it.
2. **Global switch: yes.** "Mostra i tutorial" in Settings, plus "Rivedi i tutorial" (reset).
3. **Guides: the table in §3** (free characters only).
4. **Multiplayer intros: in the waiting room** (§2); inside a match only tips.
5. **Dioramas: yes, very simplified.** One small looping animation per idea, a few components
   and one or two tweens each (a card dropping into a slot, a token falling, a chip lighting
   up), not a mini-match. A page without one is fine.
6. **Achievement "Studente modello": yes** (Phase 6), for finishing every intro.
