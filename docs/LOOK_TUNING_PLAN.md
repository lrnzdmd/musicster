# Look & Tuning Plan

Phased plan to give every look and feel number of the game **one home**, and to give artists
**one way in** to tune it from the editor. Written 2026-10-19 from a read-only audit of the
codebase (inventory of the knobs, audit of the showcase tooling, review of the architecture
rules and the tests that enforce them).

Companion documents: `docs/REFACTOR_PLAN.md` (the plan that introduced `JuiceProfile`, the
editor previews and the palettes), `docs/ARCHITECTURE.md` §4-5 (the rules this plan must keep),
`docs/ARTIST_GUIDE.md` (what the artists read; rewritten in Phase 5).

---

## 1. Where we are

### 1.1 The knobs live in at least nine homes

| Home | Where | Notes |
| :--- | :--- | :--- |
| `JuiceProfile` | `data/models/juice/`, `data/juice/default.tres` | 24 classes, ~310 exports, one 30 KB file with 173 embedded sub-resources: a single nested tree in the Inspector |
| `CardLook` | `data/models/CardLook.gd`, `data/card_looks/{neo,vintage}.tres` | Well grouped; `vintage.tres` pushes 149 raw shader parameters |
| `CardFoilProfile` | `data/models/CardFoilProfile.gd` | The 10 pattern presets are code (`create_preset()`), copied into `CardLook.foil_presets` by a tool button |
| Card skins | `data/card_skins/catalog.tres` | Selection of looks, fine |
| `IntroTimeline` | `data/intro/default.tres` | Fine |
| Palettes | `data/palettes/*.tres` | Reach the themes only through `tools/theme_build.gd --apply` from the command line |
| Themes | `themes/neo-{dark,light}.tres` | ~3500 lines each; rule "no overrides in scenes" holds |
| Shader defaults & materials | `assets/shaders/**` (262 uniforms), `assets/materials/bg_mat*.tres` | Three near-identical background materials, 81 parameters each |
| Code | `scenes/**`, `core/**` | ~124 `const float`, ~108 `Color(...)`, ~20 tweens with literal durations |

### 1.2 The same knob in several places

- **Foil shimmer speed** has six definitions: the shader default
  (`card_foil_common.gdshaderinc`), the `CardFoilProfile` export, the ten coded presets,
  `CardJuice.foil_idle_shimmer_speed`, a literal fallback in `Card.gd` when juice is null, and
  the per-card `foil_shimmer_speed` override (`-1` = inherit). Which one wins depends on the code
  path. Foil light speed has the same problem.
- **Foil presets** exist both as code and as serialized copies in `CardLook.foil_presets`; the
  two drift silently.
- **Card feel** (tilt, hover lift, shadow) is spread over `TableJuice`, `FlightJuice`,
  `CardJuice` and `HoverSpec`.
- **Card size** is written in six places with two different values: 140×210 in `Card.tscn`,
  `MusicQuizScene.gd`, `MusicabandaScene.gd`; 148×222 in `TimelineView.gd`, `StageDeckPile.gd`,
  `GameScene.tscn`. `Card.gd` also assumes the 2:3 ratio (`width * 1.5`). The timeline slot is
  its own pair of constants (168×252, `TimelineSlot.gd`).
- **Juice constants left in scenes** despite the rule: `MusicQuizScene.gd` (pop scales, alphas,
  chat dock offsets), literal tweens in `Main.gd`, `ChatBox.gd` (four copy-pasted lines),
  `OverlayManager.gd`, `StartCountdown.gd`, `MusicabandaFeedback.gd`, `PulsePips.gd`,
  `CardFlightAnimator.gd`, `Card.gd` (flip squash, marquee).

### 1.3 Why artists get lost

1. **Two showcases that overlap.** The guide says "to see everything open `juice_showcase`",
   but cards, foil and the deck pile live in `card_showcase`; TurnStinger and the intro are in
   neither.
2. **Autoplay overwrites what the artist is editing**, every 0.5 s, with no on-screen sign that
   it is running (`tools/showcase_autoplay.gd`). This is the most likely cause of "it does not do
   what I set".
3. **Instance vs shared resource is never explained.** Editing `foil_*` on a showcase card saves
   into the showcase scene only and never reaches the game; editing `data/juice/default.tres` is
   global. The Inspector does not say which one you are on.
4. **The resource must stay in the Inspector.** To see live changes to `default.tres` the artist
   must keep it open while clicking around the scene; selecting a node replaces it. The guide does
   not say so.
5. **Palettes are not live.** A token change needs `theme_build.gd --apply`, i.e. a developer.
6. **Dead or dev-only tools sit next to the showcases:** `card_geom` forces the archived retro
   theme; `card_preview` needs environment variables and a `/tmp` path; `card_benchmark`,
   `theme_audit`, `ui_render` are developer tools; there is no README.
7. **`ARTIST_GUIDE.md` has errors:** two sections numbered 9, a typo ("Aprile:"), the cheat sheet
   points to the wrong showcase, the "golden rule" (press F5) contradicts §4 (live in the editor).

---

## 2. Rules the plan keeps

From `AGENTS.md` and `docs/ARCHITECTURE.md` §4-5, enforced by the tests in brackets:

- Feel numbers live in `JuiceProfile`, played through `Juice`; components export
  `juice: JuiceProfile` and read `JuiceProfile.resolve(juice)` (`test_juice_profile`).
- Looks are theme variations in both themes, colours are palette tokens, no theme overrides in
  scenes (`test_theme_system`, `test_theme_palette`, `test_theme_colours`).
- Cards are the one exception: their look is the player's skin (`CardSkins`), not the theme
  (`test_card_look`, `test_card_foil`).
- `@tool` components are inert until `preview_enabled` is on; only the showcases save it on; leaf
  widgets use no autoloads (`test_editor_previews`).
- Rows and widgets are scenes (`test_overlay_widgets`).

**Rejected option:** a runtime `LookManager` autoload that merges everything and swaps with the
theme. It would break `resolve()` at 29 call sites, the "no autoload in a preview" rule, and
three test suites, while palettes stay build-time anyway.

---

## 3. Phases

Each phase is one or more commits on an `agents/*` branch, runs the boot check and
`run_all.gd`, and updates the docs it touches.

### Phase 0 — Clean-up (no risk)

- [x] Fix `ARTIST_GUIDE.md`: section numbering, the "Aprile" typo, the cheat sheet, the golden
  rule; add a "where is what" table, a "how to turn a preview on" recipe, "global or this node
  only", the Autoplay caveat and "keep the resource in the Inspector" (history arrow).
- [x] Delete `tools/card_geom.*` (stale, forces the archived retro theme).
- [x] Move developer-only tools (`card_benchmark`, `card_preview`, `theme_audit`, `ui_render`,
  `genre_backfill`, `migrate_theme.py`, `map_gamescene.json`) into `tools/dev/` with a
  `README.md`; only the showcases, `showcase_autoplay.gd` and `theme_build.gd` (until Phase 4)
  stay at the top of `tools/`. Living docs updated; historical notes (`HANDOUT.md`,
  `docs/working/`) keep the old paths.

### Phase 1 — One home: `LookProfile`

- [x] New root resource `LookProfile` (`data/models/LookProfile.gd`, `data/look/default.tres`),
  one `@export_group` per domain, each referencing the **external** file the game loads: Feel
  (juice), Cards (skins, genre icons), Colours (palettes), Shapes & Styles (themes),
  Background (materials), Intro, Local music. It is an editor front door only — the runtime
  never loads it — and `tests/test_look_profile.tscn` fails if a field drifts from the runtime
  path. Layout (Phase 2b) and `BackgroundProfile` (Phase 2) join it when they exist.
- [x] Split `data/juice/default.tres` into external per-domain files (`data/juice/hud/*.tres`,
  `data/juice/cards/*.tres`, `buttons.tres`, `modals.tres`, `flight.tres`, `table.tres`,
  `powers.tres`), keeping the root uid. 658 values compared before/after: identical.
  `get_default()` / `resolve()` and `test_juice_profile` are unchanged.
- [x] A `##` doc comment on every exported juice field (24 were missing), enforced by
  `test_look_profile`.

### Phase 2 — One knob, one place

- [x] **Foil:** pattern presets are files (`data/card_foil/<n>_<name>.tres`, `preset()`); the
  coded `create_preset()` and the vintage look's embedded copies are gone (the copies had
  drifted: 24 values, mostly the pre-"calm" 0.5 speeds — vintage cards now wear the calmed
  values like neo ones); the clock lives in the cards juice and a per-card override is applied
  once (it was squared); the literal fallbacks in `Card.gd` and the dead `mask_edge_smooth`
  knob are gone; every `CardFoilProfile` export has a tooltip. Per-card `foil_intensity` /
  `foil_sparkle` stay multipliers (1 = inherit) rather than `-1` sentinels.
- [x] **Card feel:** *not moved* — the fields stay where their component reads them
  (`CardJuice` at rest / hover, `FlightJuice` while dragged, `TableJuice` on the timeline), which
  is also how an artist thinks of the three moments. Moving them would rename fields used by
  many components for no gain in clarity; instead `ARTIST_GUIDE.md` §1 has a "card feel: where
  is what" table.
- [x] **Background:** one shared `bg_mat.tres` (shapes, motion, pattern) plus a
  `BackgroundColors` per theme (`data/look/background_{dark,light}.tres`, the 19 values that
  differ) instead of three copied materials (one of them unused). Rebuilt materials match the
  old ones on all 244 uniforms. The table felt moved out of `Main.tscn` to
  `assets/materials/table_felt.tres`; an orphaned logo-shine material in `LobbyScene.tscn`
  (no node used it) was removed. All are listed in `LookProfile` → Background.
- [x] **Leftover constants:** the `MusicQuizScene.gd` pops/alphas and vote tags, the score beat
  and press/enter of `MusicabandaFeedback`, the verdict beats of `GameScene.gd`, the modal
  dimmer, the background crossfade and the chat dock (now one loop instead of four copies) are
  juice fields (`CardJuice` "Quiz options" / "Score beat", `FlightJuice` "Verdict beat",
  `ModalJuice.dimmer_fade`, the new `ScreenJuice`); `test_juice_profile` now fails on any
  literal tween duration in `scenes/` or `core/`. Player colours are `PlayerColorSet`
  (`data/look/player_colors.tres`). Many §1.2 "literal tweens" from the audit were false
  positives (spec calls whose last argument is the target value). The MusicQuiz chat dock
  offsets are layout and wait for Phase 2b.

### Phase 2b — Sizes

| Element | Today | Target |
| :--- | :--- | :--- |
| Buttons | Theme: font size and stylebox content margins | Stays in the theme; documented in the guide |
| Modals | `custom_minimum_size` per scene | Sizes S/M/L/XL in the Layout domain, picked by an export on the modal shell |
| Cards | Six places, two values (§1.2) | One `card_base_size` in the Layout domain, read by all six; the 2:3 ratio is fixed, the artist tunes the scale |
| Timeline slots | Constants in `TimelineSlot.gd` | Derived: card size + `slot_padding` |

**Done (2026-10-20):** `LayoutProfile` (`data/look/layout.tres`, `LookProfile` → Sizes) with
`table_card_width` (148, timeline / mystery card / deck pile; an open slot is the same size —
`TimelineView` already set it, the slot's own 168×252 default only showed in the showcase) and
`option_card_width` (140, MusicQuiz / Musicabanda), height = width × 1.5. The six literals are
gone (`TimelineView.card_size` and `TimelineSlot.full_size` default to (0, 0) = the profile,
like `juice` = empty). Modals: `BaseModal.size_class` (Compact 460, Small 600, Medium 760,
Large 840, Wide 920) on 13 modals; their scene widths were removed. Three modals change by 20 px
to fit a class (EnemyPick 820→840, SinglePlayer 900→920, RandomDeck 940→920); the full-screen
browsers stay Custom. Renders of the Classic table and of SinglePlayerModal before/after
(`tools/dev/ui_render.gd`) show the table unchanged and the modal 20 px wider. Other `Card.tscn`
instances (deck view, enemy pick, order picker, sortable hand) keep their own scene sizes.

Risks: the card's text/cover layout in `CardLook` is in pixels for a 2:3 card (hence the fixed
ratio); a full 10-card timeline must still fit 1920×1080 (`AdaptiveCardRow` shrinks it);
`CardFlightAnimator` and slot drop areas must be re-checked by playing; layout tests follow.
Sizes are local only, the network is not involved.

### Phase 3 — The Tuning Lab

**Done (2026-10-20), with one change of plan:** the lab *hosts* the two showcases as tabs instead
of replacing them, so `test_editor_previews` (which pins them by node names and counts) and every
link to them keep working, and an artist can still open one alone. Delivered: `tools/tuning_lab.tscn`
(tabs Inizia qui, HUD, Carte e foil, Stinger, Misure, Sfondo), `TuningNote` signposts with a
global / this-node / info badge and an "Open in the editor" button, the autoplay pausing on
selection and on hidden tabs with an on-canvas status, a `LayoutPreview` for the sizes, the
showcases' header notes in Italian and their content growing downwards (it overflowed above the
tab bar), and the override groups renamed "… (this node only)" in 16 components plus `CardUI`
("Foil (this card only)", "Look override (this node only)"). Checked with real-window renders
of every tab. Original checklist, for reference:

- [x] *(changed: hosts them as tabs, see above)* One scene `tools/tuning_lab.tscn` replacing `juice_showcase` and `card_showcase`, with
  sections: HUD, Cards & Foil, Stinger & Intro, Backgrounds, Buttons & Modals, Layout (a full
  timeline, a MusicQuiz hand, one modal per size).
- [x] Each section has a visible label: **"editing: `data/juice/cards.tres` (global)"** or
  "this node only".
- [x] Autoplay is opt-in per section, **pauses itself while a node under it is selected**, and
  shows on screen when it is running.
- [x] Per-node overrides (`juice`, `card_look`, `foil_profile`) go in an Inspector group named
  "Override (this node only)".
- [x] *(not needed: the showcases stay)* `test_editor_previews` follows (today it pins two showcases by node names and counts).

### Phase 4 — The "Musicster Tuning" dock

**Done (2026-10-20).** `addons/musicster_tuning/` (enabled, excluded from the export): the dock
lists the LookProfile groups and fields, each juice domain, each foil pattern and each card look,
plus "Apri il Tuning Lab" and "Applica le palette ai temi". Instead of embedding an Inspector per
tab, a button opens its file in the editor's own Inspector — less code to keep working across
Godot versions. Checked by `test_tuning_dock` and a standalone render; the dock inside the real
editor still needs a look from an artist.

### Phase 5 — Docs

**Done along the way:** `ARTIST_GUIDE.md` is organised around the two entry points (§0 and §4:
the Tuning Lab and the dock), with the cheat sheet as the "I want to change X → open Y" table;
`ARCHITECTURE.md` §4-5 and `HANDOUT.md` follow each phase.

Original checklists, for reference:

#### Phase 4 (original)

- [x] *(buttons that open the editor's own Inspector instead of embedded Inspectors)* An editor plugin in `addons/musicster_tuning/` (excluded from the export): one tab per
  domain with that resource's Inspector already open, an "Open in Tuning Lab" button, and an
  "Apply palette" button running `theme_build --apply`.
- [x] It never touches game scenes, so the preview tests stay valid; a small test checks that
  the plugin loads.

#### Phase 5 (original)

- [x] Rewrite `docs/ARTIST_GUIDE.md` around two entry points only — the dock and the Tuning Lab —
  with a "I want to change X → open Y" table.
- [x] Update `docs/ARCHITECTURE.md` §4-5 and `docs/HANDOUT.md`.

---

## 4. To verify during implementation

- ~~Whether the `DeckPile` in `card_showcase` really has its preview on~~: it does.
- ~~The foil defaults quoted in `ARTIST_GUIDE.md` against `CardJuice.gd`~~: they match
  (0.35 / 0.30 / 1.6).
- Which components without an `EditorPreview.Driver` really reload live when the juice changes.
