# Game design proposals — new modes and powers

Written 2026-10-17 · Status: **all ten modes and ten powers implemented** on branch
`agents/new-modes-and-powers` (2026-10-17); architecture in `docs/ARCHITECTURE.md` §11-15.

### How the open questions (§3) were settled for the first implementation

The defaults this document proposed were taken; each is a rule or a constant easy to change.

1. MusicQuiz economy: 4 tokens to start, cap 8, +1 right guess, +2 only right guess, +1 to the
   chooser when nobody guesses (all rules in the rules modal).
2. *Intro Flash*: typed answer (title **or** artist, fuzzy-matched).
3. *A Squadre*: two teams on alternate seats, any even count from 4 to 8.
4. *Scelta del Nemico*: the chooser sees the three candidates face up, and the active player's
   timeline on the board behind the picker.
5. All modes were implemented, in the suggested order.

Further decisions taken while implementing:

- MusicQuiz disturbances hit **every guesser still answering** except the firer (no target
  picker); helps land on the firer, who must be answering.
- In Musicabanda the opponents get the disturbances and the player on turn gets the helps;
  the power bar shows six cards at a time and pages.
- The answer-round modes (Bersaglio, Re della Decade, Prima o Dopo), *Ordina la Mano* and
  *Intro Flash* have no powers: they are meant to be fast and accessible.
- *Sopravvivenza*: a player out of lives can still bet (the optional rule, on).
- *Prima o Dopo*: answers open with track B and close 5 s after it; the optional shrinking gap
  and the sudden-death variant are not implemented.

This document collects ten new game modes and ten new powers for Musicabanda and MusicQuiz. It
is a design document, not a plan: every number below is a starting point to tune by playing.
Names in *italics* are UI strings and stay Italian in the game.

Rejected during review and replaced: the "Bugiardo" bluff mode, the "Asta" auction mode and the
"Specchio" power (turns are not simultaneous, so there is no live attack to send back).

---

## 0. What every proposal must respect

These come from `AGENTS.md` and `docs/ARCHITECTURE.md` and are not negotiable:

- **The host decides.** Legality, timers, scoring and power effects are decided in `_server_*`
  methods; clients only render. A power is *requested* by a client and *applied* by the host.
- **No spoilers.** Title, artist and year never reach a client before the reveal, unless a rule
  explicitly hands them to one player (see *Scelta del Nemico*, *Indizio del Decennio*).
- **Turns are not simultaneous** in Classic, Musicabanda and MusicQuiz: one player is active, the
  others watch, bet or disturb. Modes that make everyone play at once say so and explain how.
- **The look comes from the theme, the timings from `JuiceProfile`**, rows from widget scenes,
  match plumbing from the shared components (`PauseSync`, `MatchLifecycle`, `SeatsRowView`,
  `MatchClock`, `AdaptiveCardRow`). A new mode is a rules script (`*GameMode` + `*Match`) plus a
  scene that picks these parts.
- Every mode works in single player with bots, or says why it cannot.

Effort estimates: **S** a few days on top of existing parts, **M** one new system, **L** several
new systems or a new interaction model.

---

## 1. Ten new game modes

### 1.1 *Bersaglio* — guess the exact year

- **Idea.** No timeline. A track plays; everyone picks a year on a slider at the same time. The
  closer you are, the more points you get.
- **Round.** 20 s of listening and answering at once (answers are hidden until the reveal), then
  the reveal shows every guess on a year ruler with the right answer.
- **Scoring.** Exact year 5 points, within 1 year 3, within 3 years 2, within 5 years 1. A rule
  knob scales the bands for decks that are dense in one decade.
- **End.** After N tracks (default 10); ties broken by the total distance of all guesses.
- **Reuse.** MusicQuiz's simultaneous-guess flow (guess, lock, reveal), `MatchClock`,
  `SeatsRowView` for the "answered" status. **New:** the year slider and the ruler reveal.
- **Anti-spoiler.** Guesses are sent to the host only; the host broadcasts all of them with the
  answer at the reveal.
- **Effort.** S.

### 1.2 *Intro Flash* — name it from the first notes

- **Idea.** The track is revealed in steps: 1 s of audio, then 2 s, then 4 s, then 8 s. A player
  can book an answer at any step; the earlier the booking, the more it is worth.
- **Round.** At each step everyone hears the fragment. Booking freezes the round for 10 s while
  the booker types title or artist (fuzzy-matched, as Musicabanda already does).
- **Scoring.** Right at step 1 = 4 points, step 2 = 3, step 3 = 2, step 4 = 1. A wrong answer
  locks the player out of that track and gives everyone else one more step.
- **End.** First to a target score (default 12) or after N tracks.
- **Reuse.** `FuzzyMatcher`, Musicabanda's naming input, `AudioDirector` playback.
  **New:** the fragment scheduler (the host tells every peer to play `[0, n]` seconds of the
  same preview) and the booking race, decided by the host by arrival order.
- **Anti-spoiler.** Only the audio URL is sent, as today.
- **Risk.** Network latency decides close bookings; the host should accept bookings in a short
  window (100 ms) and pick by timestamp on the host clock, not on arrival.
- **Effort.** M.

### 1.3 *Prima o Dopo* — which one is older (replaces *Il Bugiardo*)

- **Idea.** Two tracks play one after the other. Everyone says which of the two came out first.
  Fast, accessible, and a good warm-up for people who do not know exact years.
- **Round.** Track A for 10 s, track B for 10 s, then 5 s to choose A or B. Same-year pairs are
  never dealt (the host draws again).
- **Scoring.** One point per right answer; a streak of right answers multiplies (x2 from 3 in a
  row, x3 from 6). Optional rule: the gap between the two years shrinks as the match goes on, so
  it gets harder.
- **End.** After N pairs, or "sudden death" (first wrong answer eliminates) as a variant.
- **Reuse.** MusicQuiz's guessing flow and option cards (two options instead of five),
  `AdaptiveCardRow`. **New:** the two-track sequence and the streak multiplier.
- **Anti-spoiler.** The years are revealed only after everyone answered.
- **Effort.** S.

### 1.4 *A Squadre* — two against two

- **Idea.** Classic in teams: each team shares one timeline, and the team decides together where
  the card goes.
- **Round.** The active team listens; one member (rotating) places the card after discussing in
  a private team chat. Betting is done by the other team, as a team.
- **Scoring.** As Classic, per team: first team to the target timeline length wins.
- **Reuse.** The whole Classic table (`GameScene` and its parts, `BettingController`).
  **New:** teams in the waiting room, a team chat channel in `ChatBox`, seats grouped by team.
- **Anti-spoiler.** Unchanged from Classic; the team chat must never carry server data.
- **Risk.** Needs four players (bots can fill seats, but a bot teammate does not chat; it places
  by its difficulty profile).
- **Effort.** M.

### 1.5 *Sopravvivenza* — three lives, last one standing

- **Idea.** Classic with lives instead of a target: a wrong placement costs a life, the timeline
  keeps growing so it gets harder, the last player alive wins.
- **Round.** As a Classic turn. Betting stays (a stolen card does not cost the active player a
  life, the wrong placement does).
- **Scoring.** Three lives; a player out of lives becomes a spectator who can still bet
  (optional rule) so nobody is bored.
- **End.** One player left, or the deck runs out (most lives, then longest timeline).
- **Reuse.** Classic entirely; `SeatsRowView` shows lives instead of tokens (a new `SeatModel`
  field). **New:** the lives rule and the spectator state.
- **Effort.** S.

### 1.6 *Ordina la Mano* — five cards, ninety seconds

- **Idea.** Everyone plays at once: each player gets five face-down cards, can listen to each
  of them, and has 90 s to put them in chronological order.
- **Round.** All players work at the same time on their own hand (the only simultaneous mode
  besides *Bersaglio*); the host reveals all hands together.
- **Scoring.** One point per card in its right place, plus two for a perfect hand.
- **End.** After N hands (default 3).
- **Reuse.** `TimelineView` as a private, local row; `PreviewPlayer` to listen; drag from
  `CardDragController` (it would need to work outside `GameScene`, which is a good reason to
  make it a true reusable part). **New:** per-player hands dealt privately by the host.
- **Anti-spoiler.** Each client receives only the audio URLs of its own hand.
- **Effort.** M.

### 1.7 *Scelta del Nemico* — an opponent picks your card (replaces *Asta*)

- **Idea.** A Classic turn where the card you must place is chosen by an opponent. The host
  deals three candidate cards to the player on your left, who sees their title and year and
  picks the one they think you will get wrong.
- **Round.** The chooser has 15 s to pick (they see the three cards and your timeline); then
  your turn plays as in Classic, betting included. The chooser cannot bet on your card.
- **Scoring.** As Classic. Optional: the chooser earns a token when you place wrong.
- **Reuse.** Classic table, MusicQuiz's private-preview flow (the chooser already sees options
  only they can see in MusicQuiz). **New:** the "chooser" role in the Classic turn.
- **Anti-spoiler.** The three candidates are sent to the chooser only; the active player and the
  other opponents receive only the chosen card's audio URL. This is a deliberate, documented
  exception: one player knows the answer, and that is the game.
- **Effort.** S.

### 1.8 *Timeline Condivisa* — one timeline for everyone

- **Idea.** A single shared timeline. Each player in turn adds a card; a mistake "breaks the
  chain" and gives everyone else a point.
- **Round.** As a Classic turn without betting (everyone's interest is on the same board).
- **Scoring.** Right placement 1 point to the active player; wrong placement 1 point to each other
  player and the card is discarded.
- **End.** When the shared timeline reaches a length (default 15) or the deck runs out.
- **Reuse.** Classic table with one timeline instead of one per player. **New:** little; the
  host simply always targets the same board.
- **Effort.** S.

### 1.9 *Re della Decade* — decades only, fast

- **Idea.** Guess only the decade (60s, 70s, 80s, …) of each track, in quick rounds, with a
  streak multiplier. For people who do not know exact years, and as a warm-up.
- **Round.** 8 s of listening, then the decade buttons; answers are simultaneous and hidden
  until the reveal.
- **Scoring.** One point per right decade, x2 from three right in a row.
- **End.** After N tracks (default 15).
- **Reuse.** *Bersaglio*'s flow with buttons instead of the slider; `DecadeBar` already draws
  decades. **New:** almost nothing.
- **Effort.** S (after *Bersaglio*).

### 1.10 *Contro il Tempo* — single player, three minutes

- **Idea.** As many right placements as possible in three minutes; a mistake costs ten seconds.
  A personal best per deck gives the solo game something to chase.
- **Round.** Classic placement without betting; the next card comes as soon as the verdict shows.
- **Scoring.** Right placements; the record is kept per deck in the settings (or the decks
  folder) and shown on the podium.
- **Reuse.** Classic table in solo, `MatchClock` counting down the whole session.
  **New:** the session timer and the per-deck record.
- **Effort.** S.

### Suggested order

1. The cheap ones that reuse the most: *Sopravvivenza*, *Timeline Condivisa*, *Contro il Tempo*,
   *Scelta del Nemico* (Classic table), *Bersaglio* then *Re della Decade* and *Prima o Dopo*
   (MusicQuiz flow).
2. Then the ones with a new system: *Ordina la Mano* (private hands, reusable drag),
   *A Squadre* (teams and team chat), *Intro Flash* (fragments and the booking race).

---

## 2. Powers

### 2.1 How powers work today, and what changes

- **Musicabanda** has six powers, all disturbances: *pitch* (cost 2), *rallentamento* (4),
  *vuvuzela* (5), *titoli nascosti* (2), *artisti nascosti* (2), *impazzite* (3). Each has a
  duration and a cooldown (`MusicabandaGameMode.EFFECT_SECONDS` / `COOLDOWN_SECONDS`); players
  start with 10 tokens (cap 10). Opponents fire them during the active player's turn.
- **MusicQuiz has no powers and no tokens.** To use the powers below it first needs an economy.
  Proposal: every player starts with 4 tokens (cap 8) and earns 1 token for each right guess and
  2 for a unique right guess; the chooser earns 1 when nobody guesses. Powers are fired during
  the guessing phase, against guessers.
- **A power is a request** from a client that the host validates (tokens, cooldown, target, phase)
  and applies, exactly like `activate_effect` today. Help powers target the player who fires them.
- **Costs and cooldowns are rules** (`*GameMode` exports, editable in the rules modal, part of
  `to_dict()` / `from_dict()`), durations and feel are `JuiceProfile` / rules as today.
- **Balance rule of thumb:** a help power costs more, or recharges more slowly, than a disturbance
  of the same strength; otherwise it becomes the obvious buy every turn.

### 2.2 Five disturbances (against opponents)

| Power | Effect | Where | Cost | Lasts | Cooldown |
| :--- | :--- | :--- | :--- | :--- | :--- |
| *Furto di Tempo* | Takes 5 s off the target's timer (never below 3 s) | Banda, Quiz | 3 | instant | 10 s |
| *Nastro Inceppato* | The target's playback jumps back and forth in short skips | Banda, Quiz | 3 | 3 s | 8 s |
| *Mescolata* | The option cards swap places every 2 s on the target's screen | Banda, Quiz | 2 | 6 s | 8 s |
| *Blackout* | The target's audio cuts out half a second every second | Banda, Quiz | 4 | 4 s | 10 s |
| *Copertine al Buio* | Hides the album covers on the target's options | Banda, Quiz | 2 | 6 s | 6 s |

Notes:

- *Furto di Tempo* is decided entirely on the host (it owns the deadline), so it cannot be faked.
- *Nastro Inceppato* and *Blackout* are client-side effects on the target's playback, like
  *pitch* and *vuvuzela*; the host only says "this effect, this long". They differ from the
  existing ones: *pitch* and *rallentamento* change the sound, *vuvuzela* covers it, these two
  take pieces of it away.
- *Mescolata* changes positions only, never which card is which; a click lands on the card under
  the mouse at that moment (the host maps the click to the card id, not to a position).
- *Copertine al Buio* completes *titoli nascosti* and *artisti nascosti*; in hardcore, where
  those two are disabled, it should be disabled too.

### 2.3 Five helps (for yourself)

| Power | Effect | Where | Cost | Lasts | Cooldown |
| :--- | :--- | :--- | :--- | :--- | :--- |
| *Paraorecchie* | Audio disturbances (*pitch*, *rallentamento*, *vuvuzela*, *Nastro Inceppato*, *Blackout*) do not reach you | Banda, Quiz | 4 | 8 s | 15 s |
| *Cinquanta e Cinquanta* | Removes half of the wrong options (rounded down) | Banda, Quiz | 5 | until answered | once per match (Quiz), 20 s (Banda) |
| *Indizio del Decennio* | Shows you, and only you, the decade of the right answer | Banda, Quiz | 4 | until answered | 20 s |
| *Bis* | Restarts the track from the beginning and adds 5 s to your timer | Banda, Quiz | 3 | instant | 15 s |
| *Raddoppio* | Your next right answer is worth double; a wrong one costs you its points | Banda, Quiz | 3 | next answer | once per round |

Notes:

- *Paraorecchie* replaces the rejected *Specchio*. It works without simultaneous turns because it
  is armed **before** the disturbances arrive: fired at the start of your turn (or while you
  guess, in Quiz), it shields you for its duration. The host simply does not forward audio
  effects to a shielded player, and the attacker is told the shot hit a shield (so tokens are
  spent knowingly: the shield should be visible on the seat).
- *Cinquanta e Cinquanta* and *Indizio del Decennio* send the player information the others do
  not have. The host computes it and sends it **only** to that player, and never the title or
  the year itself (the decade, or which options to drop, is all that leaves the host).
- *Bis* is the natural answer to *Nastro Inceppato* and *Blackout*; it should not reset an active
  disturbance, only the playback position and the timer.
- *Raddoppio* is a visible bet: the seat shows it, so opponents know who to disturb. In
  Musicabanda the "points" are the question's points; in Quiz the award of the guess.

### 2.4 Interactions to decide

- *Paraorecchie* vs *Furto di Tempo*: time is not audio, so the shield does not stop it
  (recommended, keeps the shield focused).
- *Bis* while *rallentamento* is active: the replay plays slowed down for the rest of the effect.
- *Cinquanta e Cinquanta* + *Mescolata*: the removed options stay removed; only the remaining ones
  move.
- Two disturbances of the same kind on one target: the newer one refreshes the duration, it does
  not stack (as today).
- Bots: they should buy helps with a simple rule (*Bis* when disturbed, *Cinquanta e Cinquanta*
  when unsure by their difficulty profile) and fire disturbances at the leader.

---

## 3. Open questions for the owner

1. MusicQuiz token economy: are 4 starting tokens and the earning rules above the right size?
2. *Intro Flash*: is a typed answer fine, or should it offer multiple choice for casual play?
3. *A Squadre*: 2 v 2 only, or also 3 v 3 with eight players?
4. *Scelta del Nemico*: should the chooser also be able to see the active player's timeline before
   picking (more strategic) or not (faster)?
5. Which three modes first?

---

## 4. *Carriera* — a retro top-down JRPG career (proposal, 2026-10-18)

Status: **idea, not planned**. The owner proposed it. This section checks that it holds up and
gives it a shape. It grows the career items of `docs/PROGRESSION_PROPOSALS.md` (D. 43-52 and
O. 150-159: *Busker → Stadio*, fans as XP, the *Tour d'Italia*, the bot ladder) into one mode
with a map, a story and a loadout.

**Verdict: not crazy, and feasible.** Every mode already plays against bots (§0), so the career
is mostly a *launcher* around existing matches. It adds a map to walk, a story to follow and an
equipment screen. Three things are genuinely new and decide the effort:

- **A match started by code.** Today a mode starts from a lobby. The career has to start any mode
  with a given deck, given bots and patched rules, and get the result back.
- **Per-seat rule modifiers.** Equipment changes the rules for the player only.
- **The art.** A top-down world needs tiles, sprites and portraits.

Effort: **XL**, in phases (§4.7).

### 4.1 The music constraint comes first

In the commercial version **the player brings all the music**. So the career cannot assume
songs: it has to adapt to the library the player has.

**The "10 songs per genre" rule does not work as stated, and the reason is in the numbers:**

- Today every mode asks `Deck.CARDS_PER_PLAYER = 25` cards per seat, so a 4-seat match needs a
  deck of 100. A Rock chapter at 4 seats would need 100 rock songs, not 10.
- Asking 10 songs for each of the 20 families (`GenreCatalog.FAMILIES`) is 200 songs. They would
  also have to be spread across genres a given player may simply not listen to.
- A genre is known only once the card has one: from iTunes, from MusicBrainz for local files, or
  from `tools/genre_backfill.gd`. Many local MP3s have no genre and no reliable year.

**Proposal: the library *is* the map.**

- **Career matches are shorter.** They have their own target (5 cards to win instead of 10),
  and each match computes its own deck need: seats × (target + a margin), for example
  4 × 8 = 32. This rule belongs to the career, so Classic keeps its 25 per seat.
- **Entry rule:** a library of about **60 songs with a year**, any genre. That is enough for the
  tutorial and the first chapters.
- **Every genre family the player owns becomes a district of the map**: the *Quartiere Rock*,
  the *Jazz Club*, the *Discoteca*… A district opens at **12 songs** of its family, enough for
  a 1 v 1 or a short 4-seat match. Only the families the player actually has show up.
- **A missing district is a locked door with a sign**, for example *"Porta 12 brani jazz per
  aprire il Jazz Club"*. Importing music becomes progression instead of a wall. The player is
  told this before starting: the career warns, it never blocks the tutorial.
- **Story chapters do not depend on genre.** They use the whole library. Districts are side
  content (rivals, gear, fans), so a player who only listens to rock can still finish the story.
- **Never more than 4 seats.** That covers player + 3 NPCs, or 2 v 2 in *A Squadre* (which
  already allows 4). It caps what the library must hold.

**Starter decks with CC0 music.** They are possible but limited, and should be offered as a
*demo tape*, not as the way to play:

- CC0 songs are almost all recent (2000s-2020s), so a timeline would have no year spread.
- Old public-domain recordings have an ambiguous year: is it the composition or the recording?
- So a CC0 starter fits the **tutorial and the title/artist modes** (*Intro Flash*,
  *Musicabanda*). It does not fit the timeline modes.
- Sources and licences must be verified track by track before anything ships.

### 4.2 Story and structure

A deliberately simple story: a kid with a crate of records wants to become the best "orecchio"
in town.

- A **mentor** teaches the game (the tutorial).
- A **rival DJ** shows up at every step.
- The **final** is a gauntlet that uses every mode.

Each chapter is one area of the map and introduces one or two modes, always alone or with/against
NPCs:

| Chapter | Place | Teaches | Seats |
| :--- | :--- | :--- | :--- |
| 1 | *La Strada* (busker) | Classic basics: anchor, placement, same-year rule, the 30 s timer | 1 v mentor |
| 2 | *Il Garage* | Tokens: skip, bet, theft; *Prima o Dopo* | 1 v 1, 1 v 2 |
| 3 | *Il Locale* | *Musicabanda* and the first **power loadout** | up to 4 |
| 4 | *La Radio* | *MusicQuiz*, *Intro Flash* | up to 4 |
| 5 | *Il Tour* (cities, PROGRESSION 150) | *Bersaglio*, *Re della Decade*, *Scelta del Nemico* | up to 4 |
| 6 | *Il Palasport* | *A Squadre* with an NPC ally, *Timeline Condivisa* | 2 v 2 |
| 7 | *Lo Stadio* | *Sopravvivenza*, *Ordina la Mano* | up to 4 |
| Final | *Hall of Fame* | Gauntlet: one round of every mode against the rival | up to 4 |

*Contro il Tempo* is the solo challenge of every district: a record to beat, with gear as the
reward. Talking to an NPC can start a match (a duel). Walking into a venue starts the chapter's
fixed match.

### 4.3 RPG system: level, slots, equipment

The player levels up with **fans** (XP, PROGRESSION 44). A level does not raise stats; it opens
**slots**. Every bonus therefore comes from a choice, and the grind stays short.

- **Power slots.** Level 1: 2 powers; then 3 at level 4, 4 at level 8, 5 at level 12.
  - Before a match of a mode that uses powers (*Musicabanda*, *MusicQuiz*), the player
    **equips** the ones they want from those unlocked.
  - In the match, only those appear in the power bar. `PowerCatalog` stays the catalogue; the
    loadout is a filter on it.
- **Gear slots** with musical names: *Cuffie*, *Strumento*, *Giacca*, *Portafortuna*, *Cassetta*.
- **Each item is a set of modifiers, often with a cost (bonus and malus).** Examples:
  - *Cuffie da studio*: +5 s on the listening timer. Malus: −1 starting token.
  - *Giacca di pelle*: +1 starting token. Malus: the NPCs bet against you first.
  - *Plettro portafortuna*: the first theft of a match costs nothing.
  - *Cassetta smagnetizzata*: +2 tokens per right guess in *MusicQuiz*. Malus: the track plays
    slightly detuned (the *pitch* effect on yourself, for good).
- **Legendary items change a rule**, not just a number:
  - *Vinile graffiato*: in Classic, once per match, move a card you already placed.
  - *Metronomo*: placing a card in the exact year (not only the right slot) earns a token.
  - *Orecchio assoluto*: in *Intro Flash* the first fragment lasts 1 s longer.
  - *Diapason*: the same-year rule widens to ±1 year for you. Malus: your timer is 20 s.
- **Every item declares the modes it acts on.** In the loadout screen, an item with no effect on
  the next match is shown greyed out. This is the only way 13 modes and dozens of items stay
  balanceable.
- **NPCs have loadouts too.** The rival changes gear between chapters, and the player sees it
  before the match (a shown matchup, not a hidden one).
- **Respec is free between matches.** The fun is in trying combinations, not in having to get
  them right on the first go.

### 4.4 How it fits the architecture

The proposal reuses the patterns already in place; the new parts are named.

- **A match by code.** A `MatchRequest` (mode, seats with their `BotDifficultyProfile`, deck in
  memory, rule patch, per-seat modifiers) goes through `SceneRouter`, and a `MatchResult`
  (winner, score, stats) comes back to the career. This is the biggest refactor, and it also
  helps quick play and testing.
- **Rule patches.** The rules of every mode are already `*GameMode` exports with
  `to_dict()` / `from_dict()`, the same ones the rules modal edits. An item that changes a global
  rule is a patch over that dictionary.
- **Per-seat modifiers are new.** Examples: "+5 s for you only", "your skip costs 0". They need a
  `SeatModifiers` read by the host in the `_server_*` methods.
  - The host stays the sole authority.
  - The career is local and offline, so there are no spoilers on the wire. The hidden-card rules
    still hold, because the same match code runs.
  - The bots must read the modifiers too, so a modified rule does not fool them.
- **Deck of a match.** It is built in memory from the library: filtered by chapter (genre family,
  decade), with the need computed per match (§4.1). It still goes through
  `GameSession.load_match_deck()`, as every match deck does.
- **Save.** A `user://career.json` like `settings.json`: chapter, fans, unlocked items, loadout,
  NPCs met.
- **Overworld.**
  - New scenes in `scenes/career/`: `TileMapLayer`, a 4-direction `CharacterBody2D`, NPCs with a
    dialogue.
  - The pixel look runs in a low-resolution `SubViewport` with nearest filtering, shown inside the
    1920 × 1080 canvas. This respects the one scaling architecture: no screen math outside it.
  - Walking speed and camera go in a resource such as `JuiceProfile`, never in constants.
- **Dialogues.** A resource per scene with lines as translation keys (`strings.csv`, Italian in
  the UI), no plugin.
- **Prototype art.** Kenney's top-down packs are CC0 and enough for a greybox. The final style is
  an art direction choice.

### 4.5 Risks

- **Art scope.** It is the real cost of the mode. Start with a single area and placeholder tiles.
- **The player's library.** A small or genre-less library means a small career. The district
  rule makes it visible and gives a reason to import, but it has to be explained clearly.
- **Balance.** Items across 13 modes multiply the cases. "Every item declares its modes" and
  "per-seat modifiers only on the host" keep it under control.
- **Bots and modified rules.** Every bot rule that reads a timer or a cost must read the modified
  value.
- **Missing metadata.** Cards without a year are excluded from timeline matches. Cards without a
  genre count for no district (but they do count for the story).

### 4.6 What it does **not** do

- No online multiplayer inside the career. The career stays single player with NPCs, and the
  normal modes stay the multiplayer.
- No more than 4 seats.
- No music bundled with the game except the optional CC0 demo tape.

### 4.7 Phases

1. **P0, the foundations:** `MatchRequest` / `MatchResult`, a career-only deck need, and the
   save file. No world yet: a list of matches is enough to test the loop.
2. **P1, chapter 1 greybox:** one street, the mentor, the tutorial on Classic.
3. **P2, the loadout:** power slots (*Musicabanda*) and the first five items, including two that
   change a rule, plus `SeatModifiers` on the host and the bots.
4. **P3, districts:** generated from the library's genre families, with locked doors that point
   to the deck builder.
5. **P4, the story:** chapters 2-7 and the final, the rival with gear, dialogues and final art.

### 4.8 Open questions for the owner

1. District threshold: are 12 songs per family right, or should it be 15 for 4-seat matches?
2. Career matches at 5 cards to win: does that keep enough tension?
3. Should the CC0 demo tape exist, or does the tutorial only ask the player to build a first
   deck?
4. Art direction: 16 × 16 pixel tiles (the classic JRPG look) or something closer to the game's
   Neo Punk style?
5. Should items have rarities and random drops, or does every item come from a fixed place
   (a rival, a shop, a district record)?
