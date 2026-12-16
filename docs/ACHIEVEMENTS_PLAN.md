# Achievements Plan

Phased plan for the achievements system. Written 2026-10-26 · Status: **Phases 1-4 built (2026-10-26), 5-6 not.**
What was built and where it differs from the text below: `docs/ARCHITECTURE.md` §13c and the Phase notes.

The goal is a system that is **data first**: adding an achievement is an entry in a resource plus
two translation keys, not code. Some achievements will later **unlock things** (card skins, more
foil slots per deck, foil patterns, themes, titles…). The unlocks are **not enforced** by this
plan, but their shape is designed now so that turning them on later is a data change plus one
gate per unlockable, not a rewrite.

Companion documents: `docs/PROGRESSION_PROPOSALS.md` (the brainstorm the achievements come from,
§A and §L, and its §0 constraints), `docs/ARCHITECTURE.md` §4 (match components) and §13b (foil
collection), `docs/ARTIST_GUIDE.md` (where artists will find the catalog and the toast juice).

---

## 1. Where we are

The game already has every piece this system needs, in its own small form:

| Piece | Where | What it gives the achievements |
| :--- | :--- | :--- |
| `MatchRecap` | `scenes/ui/components/MatchRecap.gd`, one node per mode scene | Every reveal, on every peer, **after the verdict**, with who got it (RIGHT / WRONG / STOLE / NAMED, seconds). Bots already told apart. |
| `GameOverPodium.setup()` | three call sites (GameScene, AnswerRoundScene, HandSortScene) | The one funnel every mode passes through when a match ends: final standings and winner. |
| `CardStats` / `FoilCollection` | `data/models/` | The persistence pattern: `shared()`, `open(path, persist)`, `user://*.json`, silent under `--isolated-settings`. |
| `FoilUnlocks` | `data/models/FoilUnlocks.gd`, `data/progression/foil_unlocks.tres` | Already *the one gate* for foil patterns and foils per deck; its doc comment says the progression will change it. `FoilPicker` already shows only unlocked patterns. |
| `CardSkinCatalog` / `SfxCatalog` | `data/card_skins/catalog.tres`, `data/sfx/default.tres` | The catalog pattern: a resource with an array of entries an artist edits in the inspector, stable ids, first entry as default. |
| `NetTransport` | `core/net/` | The adapter pattern: one interface, several backends (ENet, EOS). Reused for platform mirrors (§3.8). |

What does **not** exist yet: a lifetime player profile (stats across matches), a non-blocking
notification (toast) layer — `OverlayManager` is a modal stack that blocks input — and any
"locked" look in the pickers.

---

## 2. Rules the plan keeps

From `AGENTS.md`, `docs/ARCHITECTURE.md` and `docs/PROGRESSION_PROPOSALS.md` §0:

- **Personal, after the verdict.** Each peer counts its own achievements from what it has
  already been shown. No new RPC, no hidden information on the wire, nothing evaluated before a
  reveal. The host's authority over the match is untouched.
- **Unlocks are cosmetic in multiplayer.** No reward changes rules, tokens or powers in a match.
- **Bots do not earn.** A bot's result never counts for the local player's stats (as in `CardStats`).
- **Data, not code.** Definitions are `.tres` resources in `data/progression/`; icons are textures;
  names and descriptions are keys in `translations/strings.csv` (Italian UI); animation numbers in
  `JuiceProfile`; looks as `theme_type_variation` in both themes; rows are scenes in
  `scenes/ui/components/`; sounds are `SfxCatalog` entries.
- **Ids are forever.** An achievement id, a stat key and a reward id are saved on disk: never rename
  a shipped one (same rule as `CardSkin.id`).
- **Tests never touch the player's profile** (`SettingsManager.persistence_enabled`).

---

## 3. Design

### 3.1 The pipeline

```
 mode scene / part that owns the fact        Progression (autoload)                 UI
 ───────────────────────────────────         ─────────────────────────              ──────────────
 MatchRecap.recorded ─┐                      ┌─ stats (lifetime, match, streak)
 podium setup ────────┼─► ProgressTracker ──►│  index: stat key -> achievements ─► achievement_unlocked
 BettingController ───┤   (match component)  │  evaluate only those                    │
 deck builder, host…  ┘   Progression.emit() └─ ProgressionStore (user://progression.json)
                                                                                       ├► AchievementToast
                                                                                       ├► podium "Trofei sbloccati"
                                                                                       └► Achievements modal (lobby)
```

Three layers, each replaceable on its own:

1. **Events** — "something happened to me": a `StringName` key plus a small payload.
2. **Stats** — counters the events move. Achievements read stats, never events.
3. **Achievements** — definitions whose conditions are thresholds on stats; rewards attached.

Reading stats instead of events is what makes the system cheap to extend: most new achievements
reuse an existing stat with a different threshold or filter, and a lifetime achievement added in
a later version unlocks **retroactively** at the next boot for a player who already qualifies.

### 3.2 Events and stats vocabulary — `ProgressStats`

`data/models/progression/ProgressStats.gd`: one script of `StringName` constants, the only list of
valid stat keys (a test fails on a condition that names an unknown key). Examples:

| Key | Moved by | Scope kept |
| :--- | :--- | :--- |
| `cards_right`, `cards_wrong` | `MatchRecap.recorded` (local peer) | lifetime, match, streak |
| `steals` | `MatchRecap` STOLE for local peer | lifetime, match |
| `songs_named` | `MatchRecap` NAMED | lifetime, match |
| `timeouts` | the Classic verdict *TEMPO SCADUTO* | match |
| `tokens_spent`, `tokens_cap_reached`, `bets_won` | `BettingController` (the part that owns tokens) | lifetime, match |
| `matches_played`, `matches_won` | podium funnel | lifetime, per mode (`matches_won@<mode_id>`) |
| `rooms_hosted` | `NetworkManager` host path | lifetime |
| `decks_built`, `foils_set` | deck builder, `FoilCollection.set_pattern` | lifetime |
| `days_played_streak` | `Progression` at match end (date) | lifetime |

Three scopes per stat, decided by the stat, not by the caller:

- **lifetime** — persisted;
- **match** — reset by `ProgressTracker` when the match starts, folded into lifetime as it goes;
- **streak** — consecutive count, reset by a paired "breaking" event (`cards_wrong` breaks the
  `cards_right` streak). The best streak ever is persisted as `best_<key>`.

Context arrives with the event as payload (`mode_id`, `year`, `seconds`, `won`, `humans`), so a
condition can filter ("a right card older than 1960", "in Sopravvivenza") without a new stat.

### 3.3 Definitions — `AchievementDef` and `AchievementCatalog`

`data/models/progression/AchievementDef.gd` (`@tool`, `Resource`):

| Field | Type | Notes |
| :--- | :--- | :--- |
| `id` | `StringName` | Stable, saved. `&"prima_puntina"`. |
| `name_key`, `desc_key` | `String` | `ACHIEVEMENT_PRIMA_PUNTINA`, `ACHIEVEMENT_PRIMA_PUNTINA_DESC`. |
| `icon` | `Texture2D` | Musical-pip style, no emoji. Null -> category icon. |
| `category` | enum | `FIRST_STEPS`, `MASTERY`, `THEFT`, `ECONOMY`, `MODES`, `SOCIAL`, `COLLECTION`. Groups the modal. |
| `secret` | `bool` | *Ghost Track*: name and description hidden until unlocked. |
| `condition` | `AchievementCondition` | §3.4. |
| `rewards` | `Array[UnlockReward]` | §3.5; empty for most. |
| `order` | `int` | Position in its category. |
| `enabled` | `bool` | Lets a designer park one without deleting it (like `SfxEntry.enabled`). |

`data/models/progression/AchievementCatalog.gd` + `data/progression/achievements.tres`: an array of
`AchievementDef`, edited in the inspector like `CardSkinCatalog`, reachable from `LookProfile` /
the tuning dock. At load it builds the **index** `stat key -> [defs]`, so an event only evaluates
the few achievements that read that stat.

### 3.4 Conditions — small composable resources

`AchievementCondition` (base `Resource`) with one method:
`func is_met(stats: ProgressSnapshot, event: Dictionary) -> bool` and
`func progress(stats) -> Vector2i` (current / target, for the progress bar; `(0, 0)` = no bar),
plus `func stat_keys() -> Array[StringName]` for the index.

Built-in subclasses cover the proposals in `PROGRESSION_PROPOSALS.md` §A/§L:

| Condition | Fields | Example |
| :--- | :--- | :--- |
| `StatAtLeast` | `stat`, `scope` (lifetime/match/streak/best), `value` | *DJ di Casa*: `rooms_hosted` lifetime ≥ 25 · *Orecchio Assoluto*: `cards_right` streak ≥ 10 |
| `EventMatches` | `stat`, `payload filters` (`year_max`, `year_min`, `seconds_max`, `mode_ids`, `must_win`, `humans_min`) | *Archeologo*: a `cards_right` with `year_max` 1959 · *Sincope*: placement with `seconds_left_max` 1 |
| `MatchEnd` | `must_win`, `mode_ids`, inner `checks: Array[StatAtLeast/StatAtMost]` on match scope | *Tutto in Nero*: win with `tokens_spent` match ≤ 0 · *Rapina Perfetta*: `steals` match ≥ 3 |
| `CountDistinct` | `stat` with a key suffix family, `of` list | *Giro del Mondo*: `matches_won@*` across every mode id |
| `AllOf` / `AnyOf` | `conditions` | Combinations without code |

A really new idea is a new subclass (one script, one test) — still no change to the evaluator or
the UI. This is the strategy pattern the codebase already uses for `ClassicVariant`.

### 3.5 Rewards — designed now, enforced later

`UnlockReward` (base `Resource`): `id`, `func describe() -> String` (the "Sblocca: …" line), and
`func apply(unlocks: UnlockSet) -> void`. Subclasses, one per kind of unlockable:

| Reward | Field | Gate it will feed |
| :--- | :--- | :--- |
| `CardSkinReward` | `skin_id` | `CardSkins.available()` |
| `FoilPatternReward` | `pattern` (`CardFoilProfile.Pattern`) | `FoilUnlocks.unlocked_patterns` |
| `FoilSlotsReward` | `extra_slots` | `FoilUnlocks.max_foils_per_deck` |
| `ThemeReward` | `theme_name` | `ThemeManager.THEMES` offered in Settings |
| `TitleReward` | `title_key` | a title on the seat (later, cosmetic, sent with the roster) |
| *(2026-10-27)* | | Collection achievements read the per-character stats: `camaleonte`, `riff_infinito`, `musicista_del_giorno` |
| `AvatarReward` | `avatar_id` | a music avatar (`data/avatars/catalog.tres`). Six are free (`ProgressionConfig.base_avatars`); since 2026-10-27 `habitue`, `vincitore`, `ladro_seriale`, `sold_out` and `notturno` each give one (`docs/ARCHITECTURE.md` §5 "Avatars") |

**`UnlockSet` is derived, never stored.** At boot (and on each unlock) `Progression` starts from the
base data (`foil_unlocks.tres`, the catalog's `unlocked_by_default` flags) and applies the rewards
of every unlocked achievement. Consequences: rebalancing a reward in a patch fixes every profile;
removing an achievement cannot leave an orphan unlock; nothing to migrate.

The game keeps reading its gates through one door each — `Progression.foil_rules()` returns the
`FoilUnlocks` the deck view and `GameSession` pass today (`FoilUnlocks.get_default()` becomes the
*base*). Until the owner turns them on, a single switch
`ProgressionConfig.enforce_unlocks = false` (`data/progression/config.tres`) makes every gate
return "everything unlocked", exactly today's behaviour.

### 3.6 Persistence — `ProgressionStore`

`data/models/progression/ProgressionStore.gd`, same shape as `CardStats` / `FoilCollection`:
`shared()`, `open(path, persist)`, `user://progression.json`, nothing read or written under
`--isolated-settings`. One profile **per install** (see §5, Q1).

```json
{
  "version": 1,
  "stats":    { "cards_right": 412, "best_cards_right": 11, "matches_won@classic": 9 },
  "unlocked": { "prima_puntina": 1793001234, "dj_di_casa": 1793555000 },
  "seen":     [ "prima_puntina" ],
  "days":     { "last": "2026-10-26", "streak": 3 }
}
```

`seen` drives the "nuova" dot in the menu. Unknown ids in `unlocked` are kept (a newer build's
achievements survive a downgrade). Writes are batched: dirty flag, flushed at match end and on
exit, like `CardStats.flush()`.

### 3.7 Plumbing — `ProgressTracker` match component, `Progression` autoload

- **`core/Progression.gd` (autoload)** — owns the store, the catalog index, the `UnlockSet`.
  API: `emit(stat, amount := 1, payload := {})`, `begin_match(mode_id)`, `end_match(result)`,
  `is_unlocked(id)`, `progress_of(id)`, `foil_rules()`, signal `achievement_unlocked(def)`.
  Unlocks found during a match are queued and announced by the toast as they happen; the podium
  lists them again.
- **`scenes/ui/components/ProgressTracker.gd` (match component)** — one node in each of the six
  mode scenes, next to `MatchRecap`, added to the shared list that
  `tests/test_match_components.tscn` checks. It connects to `MatchRecap.recorded` (generic for every
  mode), calls `begin_match` on enter and `end_match` when the podium opens, and ignores bots and
  other peers. No mode re-implements this.
- **Facts only the owning part knows** call `Progression.emit()` from that part: tokens and bets in
  `BettingController`, timeouts and trades in the Classic verdict path / `ClassicVariant`, hosting in
  `NetworkManager`, foils in `FoilCollection`, decks in the deck builder. Always on the local peer,
  always after the host's decision has reached it.
- **The podium funnel** — the three `GameOverPodium.setup()` call sites already pass standings; the
  tracker reads them from the podium (`GameOverPodium` emits a `shown(result)` signal) rather than
  adding a fourth copy of the logic in each scene.

### 3.8 Platform mirrors (later, optional)

`AchievementSink` interface (`unlock(id)`, `set_progress(id, cur, max)`) with a `NullSink` today
and, if the game ever ships on a store with achievements (EOS Achievements, Steam), one adapter
per platform — the `NetTransport` pattern. The local store stays the source of truth.

### 3.9 UI

- **`AchievementToast`** — a non-blocking `CanvasLayer` notification (top-right), owned by `Main`,
  queued, never during a modal's open animation; juice in a new `JuiceProfile` domain
  (`data/juice/progression/`), look as `AchievementToast*` variations in both themes, sound
  `achievement_unlocked` in `SfxCatalog`. Secret achievements show their real name only now.
- **Achievements modal** — opened from the lobby (and Settings later): categories as tabs, one
  `AchievementRow` scene each (`scenes/ui/components/`): icon, name, description or *"Ghost Track"*,
  progress bar (`ProgressPips` / bar), date, and the "Sblocca: …" line from the rewards. Counter
  "23 / 40" on top.
- **Podium** — one line "Trofei sbloccati: …" under the awards.
- **Pickers (Phase 5)** — `FoilPicker`, skin and theme pickers show locked items greyed with the
  name of the achievement that unlocks them (already planned by the foil handout).

---

## 4. Phases

### Phase 0 — Owner decisions (done 2026-10-26)
Every proposal of §5 accepted, and the first-launch set decided (§5 Q5). Still open: the final
list of the first ~20 achievements (proposal in Phase 4).

### Phase 1 — The model, no UI, no game wiring
`ProgressStats`, `AchievementDef`, `AchievementCatalog`, the conditions of §3.4, `UnlockReward` and
its subclasses (data only, `apply()` writes into an `UnlockSet`), `ProgressionStore`,
`ProgressionConfig`, the `Progression` autoload with `emit` / evaluate / unlock / retroactive check
at boot. New suite `tests/test_achievements.tscn`:
unique ids, every key in `strings.csv`, every condition's stat in `ProgressStats`, each condition
type, streak break, match reset, idempotent unlock, retroactive unlock, secret hidden, isolated
persistence, version/unknown-id round trip, `UnlockSet` derived from rewards, `enforce_unlocks`
off = everything unlocked.
**Exit:** boot clean, `run_all.gd` green, nothing visible changes.

### Phase 2 — Events from the game
`ProgressTracker` in the six mode scenes (+ `test_match_components` entry), `GameOverPodium.shown`,
the `emit()` calls in `BettingController`, the Classic verdict path, `NetworkManager`,
`FoilCollection`, the deck builder. Tests drive a fake match through `MatchRecap` and assert stats.
**Exit:** after a real match `user://progression.json` holds the right numbers (checked by hand).

### Phase 3 — Seeing it
`AchievementToast`, Achievements modal + `AchievementRow`, podium line, menu "nuova" dot. Juice domain,
theme variations in both themes, palette tokens, SFX entry, strings. `docs/ARTIST_GUIDE.md`
section "Achievements" (catalog, icons, toast juice), `docs/USER_GUIDE.md` short section.
**Exit:** seen in a real export, dark and light theme.

### Phase 4 — The first catalog
About 20 entries drawn from `PROGRESSION_PROPOSALS.md` §A/§L that need only Phase 2 stats, e.g.
*Prima Puntina*, *Gemelli*, *Archeologo*, *Nativo Digitale*, *Orecchio Assoluto*, *Sold Out*,
*Tutto in Nero*, *Spendaccione*, *Rapina Perfetta*, *Il Profeta*, *Pacifista*, *Sincope*,
*Giro del Mondo*, *DJ di Casa*, *Maratona*, ghost tracks *Fuori Tempo Massimo* and *Notturno*.
Rewards may already be attached (shown as "Sblocca: …") while `enforce_unlocks` stays off.

> **Built, with these differences from the text:** the Achievements modal lists the categories as headings in
> one scroll (no tabs); the toast layer lives in `Main` (`ToastLayer`, `%AchievementToast`); the first
> catalog has 22 entries; *Maratona*, *Sincope*, *Gemelli*, *Il Profeta* and *Tre Gemelli* wait for stats
> that no part emits yet (play time, seconds left, same-year placements, correct bets that did not steal);
> *Nativo Digitale* is one right card after 2015, not five in a match; `mode_id()` on `BaseGameMode` names
> the family `matches_won@<id>`; the only translations written are Italian and English (the other
> columns carry the English text until someone translates them).

### Phase 5 — Unlocks (later, not in this round)
Base data marks what is free, as decided in §5 Q5: `unlocked_by_default` only on the `neo` skin,
the base `FoilUnlocks` with `max_foils_per_deck = 0` and no `unlocked_patterns`, only the
`neo-dark` theme free (`neo-light` is a `ThemeReward`), no avatar. Decks are never locked. Every foil slot and every pattern is therefore a reward; an achievement
that gives the first `FoilSlotsReward` must come together with one that gives a first pattern, or
the slot is useless. Each gate reads `Progression`: `CardSkins.available()`,
`Progression.foil_rules()` in `DeckViewModal` / `GameSession`, the theme picker. Locked looks in the
pickers. Owner flips `enforce_unlocks`. Multiplayer check: a peer always *renders* another player's
skin/foil even if it has not unlocked it (the catalog ships every look).

### Phase 6 — Optional
Platform mirror adapter, titles on the seat, daily loops reading the same stats.

---

## 5. Owner decisions (2026-10-26)

Every proposal below was accepted by the owner.

1. **Profile per install** (one `progression.json`); the player name is only a display string and
   changes freely.
2. **Each peer evaluates itself** — no RPC, no trust needed for cosmetics.
3. **Solo matches against bots count** for most achievements; a condition may require
   `humans_min` ≥ 2 for the social ones.
4. **Retroactive unlocks** for lifetime stats when a new achievement ships.
5. **Free at first launch (once Phase 5 is on):** the `neo` card look, the `neo-dark` theme, **zero**
   foil cards per deck, **no** foil pattern, **no** avatar. Everything else is earned (other card
   looks such as `vintage`, `neo-light`, every foil slot and pattern). **Decks are never unlocked:**
   every deck is always playable. Music
   avatars (sprites of music legends) are a later feature; only their reward kind is reserved.
   Until Phase 5 flips `enforce_unlocks`, today's behaviour (everything unlocked) is kept.
6. **No points / levels** for now; the stats layer makes them a later addition.
