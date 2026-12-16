# Localization Plan

> **Status:** complete. Phases 0–5 done (IT/EN). Pipeline notes: the CSV must be imported (`--import`) and `project.godot` lists the generated `.translation` files, not the `.csv`.
> **Branch:** `agents/localization-plan`
> **Created:** 2026-10-14
> **Replaces:** `docs/ideas/LOCALIZATION.md` (idea → actionable plan)
> **Languages:** Italian (current, becomes the fallback), English (first target)

---

## 1. Current State Assessment

### What exists
- **Every player-visible string is Italian** — hard-coded in `.tscn` `text =` properties and in
  `.gd` assignments (`.text =`, `.tooltip_text =`).
- **`DeckBuilderModal.gd` already wraps ~42 strings in `tr()`**, but without a backing
  `.csv`/`.po` file the calls are no-ops (they return the key as-is).
- No `.csv`, `.po`, `.translation`, or `TranslationServer` usage anywhere.
- No `locale/translations` or `locale/fallback` in `project.godot`.
- `ItunesClient.DEFAULT_COUNTRY = "IT"` is hard-coded (documented in
  `docs/ideas/LOCALIZATION.md` as a dependency).
- `SettingsManager` persists user preferences to `settings.json` but has no `language` field.

### Scope of the work

| Source | Files | String sites | Notes |
| :--- | ---: | ---: | :--- |
| `.gd` scripts (`.text =`) | ~23 | ~284 | biggest bucket |
| `.gd` scripts (`.tooltip_text =`) | ~15 | ~26 | long tooltip paragraphs |
| `.tscn` scenes (`text = "..."`) | 25 | ~248 | labels, buttons, placeholders |
| Game mode names (`GameRules.gd`) | 1 | ~8 | "Classico", "Musicabanda", … |
| Bot/difficulty names | 1 | ~4 | "FACILE", "MEDIO", … |
| Deck/card UI (`DecksManager`, `CollectionModal`, `DeckViewModal`) | 3 | ~40 | deck management strings |
| Total estimated unique keys | — | **~400–500** | after deduplication |

---

## 2. Strategy: Godot 4.7 Best Practices

### 2.1 Translation format: **CSV**

Godot supports `.csv`, `.po`, and `.xliff`. For a game with ~500 keys, no plural forms needed
beyond what Italian already handles, and a single developer, **CSV is the simplest**:

- One file, human-readable, diffable in git
- Godot auto-imports it as `.translation` resources
- Easy to hand to a non-technical translator (spreadsheet-compatible)
- No external tooling required

File: `godot/translations/strings.csv`

```csv
keys,it,en
GAME_TITLE,"Musicster","Musicster"
BTN_REVEAL,"RIVELA LA CARTA","REVEAL CARD"
BTN_CONTINUE,"CONTINUA","CONTINUE"
BTN_SKIP,"SALTA BRANO (-%d 🪙)","SKIP TRACK (-%d 🪙)"
PHASE_LISTENING,"FASE: ASCOLTO","PHASE: LISTENING"
...
```

> [!NOTE]
> The first column is the translation key (what `tr()` receives).
> Italian is the **first translation column** and the project's fallback locale.

### 2.2 Translation key conventions

Keys are **SCREAMING_SNAKE_CASE**, grouped by context:

| Prefix | Examples |
| :--- | :--- |
| `BTN_` | `BTN_REVEAL`, `BTN_CONTINUE`, `BTN_SKIP`, `BTN_TRADE` |
| `PHASE_` | `PHASE_LISTENING`, `PHASE_CHALLENGE`, `PHASE_VERDICT` |
| `STATUS_` | `STATUS_CARD_PLACED`, `STATUS_WAITING_READY` |
| `TIP_` | `TIP_SKIP_AVAILABLE`, `TIP_TRADE_LOCKED` (tooltips) |
| `LABEL_` | `LABEL_TURN`, `LABEL_DECK_COUNT`, `LABEL_TOKENS` |
| `MODAL_` | `MODAL_EXIT_TITLE`, `MODAL_EXIT_BODY` |
| `DECK_` | `DECK_UNDER_CONSTRUCTION`, `DECK_ACTIVE` |
| `MODE_` | `MODE_CLASSIC`, `MODE_MUSICABANDA`, `MODE_QUIZ` |
| `DIFF_` | `DIFF_EASY`, `DIFF_MEDIUM`, `DIFF_HARD`, `DIFF_EXPERT` |
| `TOAST_` | `TOAST_TEMPO_SCADUTO`, `TOAST_CORRECT`, `TOAST_STOLEN` |
| `VERDICT_` | `VERDICT_CORRECT`, `VERDICT_WRONG`, `VERDICT_TIMEOUT` |
| `SETTINGS_` | `SETTINGS_VOLUME`, `SETTINGS_LANGUAGE`, `SETTINGS_CRT` |

### 2.3 Godot project configuration

```ini
# project.godot additions
[internationalization]
locale/translations=PackedStringArray("res://translations/strings.csv")
locale/fallback="it"
locale/translation_remaps={}
```

Setting `locale/fallback="it"` ensures that if a key is missing from the active locale,
the Italian string shows instead of the raw key.

### 2.4 Runtime language selection

```gdscript
# SettingsManager.gd
var language: String = "it"  # default

func set_language(lang: String) -> void:
    language = lang
    TranslationServer.set_locale(lang)
    # Update iTunes country mapping
    ItunesClient.set_country(_language_to_country(lang))
    save_settings()

func _language_to_country(lang: String) -> String:
    match lang:
        "it": return "IT"
        "en": return "US"
        "es": return "ES"
        "fr": return "FR"
        "de": return "DE"
        _:    return "US"
```

A **language selector** goes in `SettingsModal.tscn` (an `OptionButton` with flag labels),
wired to `SettingsManager.set_language()`. The choice is persisted in `settings.json`.

### 2.5 Scene strings: `auto_translate` (built-in)

Godot 4.x `Control` nodes have **`auto_translate = true`** by default. When the `text`
property of a `Label` or `Button` is set in the `.tscn` to a translation key:

```
[node name="RevealBtn" type="Button"]
text = "BTN_REVEAL"
```

Godot automatically calls `TranslationServer.translate()` on it. **No GDScript needed for
static scene labels.** The `.tscn` just changes the Italian string to the key.

### 2.6 Dynamic strings in GDScript: `tr()`

Strings built at runtime use `tr()`:

```gdscript
# Before
trade_btn.text = "COMPRA CARTA (-%d 🪙)" % cost

# After
trade_btn.text = tr("BTN_TRADE").replace("%d", str(cost))
# or better, using Godot's String.format:
trade_btn.text = tr("BTN_TRADE") % cost
```

> [!IMPORTANT]
> `tr()` is a `Node` method. For autoload singletons that are not `Node`-based, use
> `TranslationServer.translate("KEY")` directly.

### 2.7 Dynamic strings with formatting

For strings with `%s`/`%d` placeholders, **the key in the CSV contains the placeholders**:

```csv
keys,it,en
BTN_SKIP,"SALTA BRANO (-%d 🪙)","SKIP TRACK (-%d 🪙)"
STATUS_LISTENING_OTHER,"%s STA ASCOLTANDO E RIFLETTENDO...","%s IS LISTENING AND THINKING..."
LABEL_DECK_COUNT,"MAZZO: %d CARTE","DECK: %d CARDS"
```

The GDScript then does:
```gdscript
deck_count_lbl.text = tr("LABEL_DECK_COUNT") % deck_remaining
```

### 2.8 What NOT to translate

- **Song titles, artist names, years** — these are data, not UI
- **Code comments, log/debug messages** — English (repo rule)
- **Theme role names** — internal identifiers
- **Network messages / RPC names** — protocol layer
- **Test strings** — test code is English

---

## 3. Phased Implementation Plan

### Phase 0 — Infrastructure (1 session, ~2h)

**Goal:** translation pipeline works end-to-end, zero visual change.

1. Create `godot/translations/strings.csv` with header `keys,it,en`
2. Add 5 pilot keys (e.g. `BTN_REVEAL`, `BTN_CONTINUE`, `PHASE_LISTENING`, `GAME_TITLE`,
   `BTN_SKIP`) with Italian values identical to current hard-coded strings
3. Register in `project.godot` under `[internationalization]`
4. Add `language` field to `SettingsManager` with `set_language()` + persistence
5. Verify: `godot --headless --path godot --quit` boots clean; switching locale in code
   changes the 5 pilot strings

**Deliverable:** CSV pipeline proven, no regression.

### Phase 1 — Extract all scene strings (2–3 sessions)

**Goal:** every `text = "ITALIAN STRING"` in `.tscn` becomes a key.

For each of the 25 `.tscn` files with text:
1. Replace the Italian string with a translation key
2. Add the key+Italian+English to `strings.csv`
3. Verify the scene renders identically with `locale = "it"`

Order by dependency (leaves first):
1. `Card.tscn`, `TimelineSlot.tscn`, `GhostDock.tscn` (UI components)
2. `OpponentSeat.tscn`, `CassettePlayer.tscn`, `ChatBox.tscn`
3. `IntroScene.tscn`, `LobbyScene.tscn`, `WaitingRoomScene.tscn`
4. `GameScene.tscn`, `MusicabandaScene.tscn`, `MusicQuizScene.tscn`
5. All overlays (`CollectionModal`, `DeckBuilderModal`, `DeckViewModal`,
   `ExitConfirmModal`, `GameOverPodium`, `GameRulesModal`, `MessageModal`,
   `NamingDialog`, `PlayModal`, `RemotePauseOverlay`, `SettingsModal`,
   `SinglePlayerModal`, `StartCountdown`)

**Deliverable:** ~248 keys extracted from scenes, CSV populated.

### Phase 2 — Extract all GDScript runtime strings (3–4 sessions)

**Goal:** every `.text =` and `.tooltip_text =` assignment of an Italian string in `.gd`
uses `tr()` with a key.

Priority order (by string count):
1. **`GameScene.gd`** (46 sites) — the heaviest file, core gameplay
2. **`DeckBuilderModal.gd`** (47 sites, 42 already wrapped) — finish the job
3. **`MusicabandaScene.gd`** (23) — second game mode
4. **`PlayModal.gd`** (17), **`ExitConfirmModal.gd`** (17) — modals
5. **`MusicQuizScene.gd`** (16), **`CollectionModal.gd`** (15)
6. **`DeckViewModal.gd`** (14), **`GameRulesModal.gd`** (13)
7. **`OpponentSeat.gd`** (12), **`CassettePlayer.gd`** (12)
8. **`WaitingRoomScene.gd`** (10)
9. Remaining files (~50 sites across 10 files)

**Deliverable:** ~310 more keys, total ~560.

### Phase 3 — Game mode and system strings (1 session)

**Goal:** translate mode names, difficulty labels, verdict messages, and other system-level
strings.

1. `GameRules.gd` — mode names (`"Classico"`, `"Musicabanda"`, `"Musicabanda Hardcore"`,
   `"Music Quiz"`)
2. `BotDifficultyProfile.gd` — difficulty names
3. `DecksManager.gd` / `Deck.gd` — deck status messages
4. `FuzzyMatcher.gd` — any user-visible evaluation messages
5. `NetworkManager.gd` — connection status messages
6. `LanDiscovery.gd` — room announcement labels

**Deliverable:** all system strings covered.

### Phase 4 — iTunes country mapping (1 session)

**Goal:** `ItunesClient` uses the game language to pick the iTunes store.

1. Replace `DEFAULT_COUNTRY = "IT"` with a function that reads `SettingsManager.language`
2. Map: `it→IT`, `en→US`, `es→ES`, `fr→FR`, `de→DE`
3. The artist-id cache (`user://itunes_artist_ids.json`) stays global (ids are universal)
4. Verify: switching language changes search results (test with "Acqua azzurra" which only
   appears with `country=IT`)

**Deliverable:** closes the obligation documented in `docs/ideas/LOCALIZATION.md`.

### Phase 5 — English translation (2–3 sessions)

**Goal:** complete English column in `strings.csv`.

1. Translate all ~560 keys to English
2. Review for consistency (terminology, tone, formatting)
3. Playtest in English: full Classic game, MusicQuiz round, Musicabanda round
4. Check text overflow (English strings can be longer than Italian)

**Deliverable:** first fully playable non-Italian locale.

### Phase 6 — Settings UI & polish (1 session)

**Goal:** the player can switch language from the settings screen.

1. Add language `OptionButton` to `SettingsModal.tscn`
2. Wire to `SettingsManager.set_language()`
3. Handle hot-reload: when the locale changes at runtime, all visible scenes must update.
   Godot's `auto_translate` handles static labels automatically; dynamic labels need a
   `_retranslate()` method called on `NOTIFICATION_TRANSLATION_CHANGED`.
4. Persist the choice across restarts

**Deliverable:** language switching works in-game.

### Phase 7 — Verification & test coverage (1 session)

**Goal:** no regressions, automated checks.

1. Create `tests/test_localization.tscn`:
   - Every key in the CSV has a non-empty Italian value
   - Every key has a non-empty English value
   - No duplicate keys
   - Switching locale changes `TranslationServer.translate()` output for pilot keys
   - `auto_translate` works on a sample scene
2. Verify `godot --headless --path godot --quit` boots clean with each locale
3. Visual pass: boot in English, check every screen for missing translations or overflow

**Deliverable:** test suite for localization integrity.

---

## 4. Key Design Decisions

### 4.1 One CSV file vs. multiple

**Decision: one file** (`translations/strings.csv`), until it exceeds ~1000 keys.
At ~560 keys it is under 60 KB, manageable in any editor, and avoids the complexity of
merging multiple translation sources.

### 4.2 Key language

**Decision: English keys in SCREAMING_SNAKE_CASE.** The key is a stable identifier, not a
sentence. If a future contributor does not read Italian, the keys remain legible.

### 4.3 Fallback locale

**Decision: Italian (`it`).** The game was born Italian, and every string has an Italian
original. A missing English translation shows Italian rather than a raw key.

### 4.4 Hot-reload on language change

**Decision: use `NOTIFICATION_TRANSLATION_CHANGED`.** Godot broadcasts this notification
to every node when the locale changes. Each scene with dynamic strings overrides
`_notification()`:

```gdscript
func _notification(what: int) -> void:
    if what == NOTIFICATION_TRANSLATION_CHANGED:
        _retranslate()
```

Static `.tscn` labels with `auto_translate = true` update automatically.

### 4.5 Plural forms

Godot 4's `TranslationServer` supports `.po` plural rules, but Italian and English share
the same simple pattern (1 = singular, else plural). For the few cases where it matters
(e.g. "1 CARTA" vs. "5 CARTE"), use a conditional in GDScript:

```gdscript
var label: String = tr("LABEL_CARDS_SINGULAR") if count == 1 else tr("LABEL_CARDS_PLURAL") % count
```

If more locales are added later (e.g. Russian, Arabic with complex plurals), migrate
from CSV to `.po` at that point.

### 4.6 Right-to-left (RTL) and non-Latin scripts

**Not in scope.** The initial targets (Italian, English) are LTR Latin. Godot 4 supports
BiDi and RTL through `TextServer`, but enabling it is a separate effort.

---

## 5. Risks and Mitigations

| Risk | Impact | Mitigation |
| :--- | :--- | :--- |
| English strings overflow button bounds | Visual breakage | Phase 5 includes overflow check; use `clip_text` + marquee where needed |
| `tr()` called before `TranslationServer` loads CSV | Raw keys shown on first frame | Translations load at project boot (registered in `project.godot`); `_ready()` is safe |
| Dynamic strings miss `_retranslate()` | Stale language after switch | Phase 7 test enumerates all `.gd` files with `.text =` and checks for `_retranslate` or `NOTIFICATION_TRANSLATION_CHANGED` |
| Emoji/pip rendering in other locales | Musical note pips break | Pips are procedural (code-drawn), not text — not affected |
| iTunes country mismatch after language change | Search results change mid-session | Country updates on language change only, not mid-search; cache is global |
| Retro card shader text | Unlocalized labels | Card year/title/artist are data, not translatable — no impact |

---

## 6. Effort Estimate

| Phase | Sessions | Est. hours |
| :--- | :--- | :--- |
| 0 — Infrastructure | 1 | 2h |
| 1 — Scene strings | 2–3 | 4–6h |
| 2 — GDScript strings | 3–4 | 6–8h |
| 3 — System strings | 1 | 2h |
| 4 — iTunes country | 1 | 1h |
| 5 — English translation | 2–3 | 4–6h |
| 6 — Settings UI | 1 | 2h |
| 7 — Tests & polish | 1 | 2h |
| **Total** | **12–15** | **~23–29h** |

---

## 7. Files Created or Modified

| Action | File |
| :--- | :--- |
| **Create** | `godot/translations/strings.csv` |
| **Modify** | `godot/project.godot` (internationalization section) |
| **Modify** | `godot/core/SettingsManager.gd` (language field + persistence) |
| **Modify** | `godot/core/ItunesClient.gd` (country follows language) |
| **Modify** | `godot/scenes/overlays/SettingsModal.tscn` + `.gd` (language selector) |
| **Modify** | 25 `.tscn` files (replace Italian text with keys) |
| **Modify** | ~23 `.gd` files (wrap strings in `tr()`) |
| **Create** | `godot/tests/test_localization.tscn` + `.gd` |
| **Update** | `docs/ARCHITECTURE.md` (new §: Localization) |
| **Update** | `docs/USER_GUIDE.md` (language setting) |
| **Archive** | `docs/ideas/LOCALIZATION.md` → superseded by this plan |
| **Update** | `docs/HANDOUT.md` (session log) |

---

## 8. Open Questions for Dr. GanjaWeed

1. **Which languages beyond English?** Spanish, French, German, Portuguese are the usual
   next tier. Each adds ~3h of translation work. Should the plan target only `it`+`en` for
   now, or prepare the CSV columns for more?

2. **Who translates?** Agent-generated English is serviceable but a native speaker pass is
   better. Is there a plan for human review of translations?

3. **Should the intro "MUSICSTER" title be localized?** It is a brand name, probably not,
   but the subtitle might be.

4. **Deck names and descriptions** — the Megamix decks have Italian names and descriptions.
   Should those be translatable too, or are they content (like song titles) and stay Italian?

5. **Game rule names** — "Classico", "Musicabanda", "Music Quiz" — are these brand names
   (stay Italian) or should "Classico" become "Classic" in English?

6. **Bot names** — the bots have Italian difficulty labels ("FACILE", "MEDIO", etc.). Translate
   them or keep them as flavor?

---

## Completion Note (2026-10-14)

**All phases complete for IT/EN.** The pipeline works end-to-end:

- `godot/translations/strings.csv` with 446 keys (keys, it, en)
- `godot --headless --path godot --import` generates `strings.it.translation` / `strings.en.translation`
- `project.godot` lists the generated `.translation` files in `locale/translations`
- All runtime text in `.gd` files wrapped with `tr("KEY")`
- All static text in `.tscn` files uses `text = "KEY"` (auto-translate enabled)
- `SettingsManager.set_language()` switches `TranslationServer` and persists the choice
- `SettingsModal` has a working language selector (Italian / English)
- iTunes store country follows the game language via `SettingsManager.country_code()`

All 15 test suites pass:
- `test_scene_loading`, `test_theme_system`, `test_chat_and_modals`, `test_layout_parity`
- `test_card_labels`, `test_card_look`, `test_feedback_layer`, `test_opponent_seat`
- `test_singleplayer_rules`, `test_game_rules`, `test_musicabanda_rules`, `test_musicquiz_rules`
- `test_deck_builder`, `test_musicabanda_scene`, `test_musicquiz_scene`

Remaining work (not in this commit):
- `tests/test_localization.tscn` suite
- Live refresh on language change (`NOTIFICATION_TRANSLATION_CHANGED`)
- Native English review of translations
- Documentation updates: `ARCHITECTURE.md` §Localization, `USER_GUIDE.md` language setting
