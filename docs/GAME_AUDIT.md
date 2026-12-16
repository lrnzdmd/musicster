# Game audit — modes, balance, bugs and features (2026-10-19)

An audit of every game mode as it is on `main` at `7659179d`, compared with the games Musicster
borrows from (Hitster, Timeline, Heardle, Kahoot, Jackbox, Dixit). Nothing here is implemented:
it is a list of findings and proposals for the owner to pick from.

**Method.**
- Read the rules of every mode in `data/models/` (and the Classic variants in `scenes/app/variants/`),
  the power catalogue, the bot profiles, the fuzzy matcher and the parts of the scenes that run the
  clocks.
- Ran two probes: a headless script against `FuzzyMatcher`, and a scan of `decks/library.json` and
  the four megamix decks.
- Ran `run_all.gd`: 58/58 pass, so none of the bugs below is covered by a test.
- Looked up the rules and known problems of comparable games (sources at the end).

**Verdicts.**
- **Verified**: reproduced, or read in the code with no doubt left.
- **Plausible**: follows from the code but was not measured in a real match.

---

## 1. Summary — the ten things worth doing first

| # | What | Kind | Effort |
| :-- | :--- | :--- | :--- |
| 1 | `FuzzyMatcher` accepts any substring: typing `e` names *Queen* (§2.1) | bug, critical | S |
| 2 | Classic "Indovina il brano" freezes the turn clock for as long as one likes (§2.2) | bug / balance | S |
| 3 | Cards with no year (`year = 0`) count as playable and enter matches (§2.4) | bug | S |
| 4 | Ordina la Mano scores absolute positions: one card out of place can cost the whole hand (§3.8) | balance | S |
| 5 | Intro Flash: a wrong booking costs nothing, so booking at once is always right (§3.9) | balance | S |
| 6 | Timed modes start their clocks without waiting for the audio (§2.5) | fairness | M |
| 7 | MusicQuiz pays the chooser most when nobody guesses: it rewards obscure picks (§3.2) | balance | S |
| 8 | Hitster's **PRO** and **EXPERT** variants, as Classic variants (§4.2) | feature | S–M |
| 9 | Prima o Dopo is close to a coin flip, and its streak multipliers amplify luck (§3.7) | balance | S |
| 10 | End-of-match "brani della partita" recap, plus per-card difficulty stats (§4.3) | feature | M |

---

## 2. Bugs

### 2.1 `FuzzyMatcher.is_match` accepts any substring — critical, verified

`core/FuzzyMatcher.gd:84`:

```gdscript
if c_target == c_guess or c_target.contains(c_guess) or c_guess.contains(c_target):
	return true
```

Output of the probe (tolerance 0.70, the default):

| Guess | Target | Result |
| :--- | :--- | :--- |
| `e` | Queen | **match** |
| `a` | Bohemian Rhapsody | **match** |
| `o` | Don't Stop Me Now | **match** |
| `re` | Respect | **match** |
| `queen abba beatles madonna` | ABBA | **match** (the guess contains the target) |

What a player can do with it:
- **Intro Flash** (title *or* artist): book in the 1 s fragment, type `e`, score 4 points almost every track.
- **Musicabanda Hardcore**: `e` / `e` is "both right", worth 3 points per track.
- **Classic**: `e` / `e` earns the naming token every turn. With tokens always topped up, SKIP and SCAMBIA become free (Contro il Tempo included).

**Fix proposal.**
- Containment only counts when the guess is a meaningful part of the target, for example:
  - at least 3 characters, and
  - at least 50% of the cleaned target's length, or a whole word of it.
- Drop `c_guess.contains(c_target)` for guesses much longer than the target. This kills the "list of every artist" trick.
- Add the probe's rows to a test, as negative cases.

**Related.** `clean_string` deletes every character outside `a-z0-9`:
- Non-Latin titles clean to an empty string and can never be named (verified: `カブトムシ` → `''`).
- Accented letters are dropped, not folded (`Perché` → `perch`). Today it still passes only thanks to the substring rule.
- Fold diacritics (`é` → `e`) before tightening the rule. Otherwise the fix breaks Italian titles.

### 2.2 The Classic naming pause has no limit — high, verified

`GameScene._server_set_naming_pause` (`scenes/app/GameScene.gd:1368`) stops the music and the clock for everyone until the active player closes the field. USER_GUIDE §4 states this as intended ("hai tutto il tempo che vuoi"). In practice:
- The 120 s listening timer is optional: open the field, think about the placement for as long as you like, close it.
- One player can hold the whole table indefinitely (griefing).
- In **Contro il Tempo** the session clock is held as well (`TimeAttackVariant.process`), so the 3-minute challenge can be stretched at will.

**Fix proposal.** Reuse Musicabanda Hardcore's model, `MusicabandaMatch.NAMING_SECONDS` (20 s): after it the field closes, what was typed is the claim, and the clock resumes. In Contro il Tempo, consider not pausing the session clock at all.

### 2.3 `_server_claim_naming` trusts the caller's id — medium, verified in code

`GameScene.gd:1412` checks the `peer_id` *argument* against `active_peer_id`. It never compares it with `multiplayer.get_remote_sender_id()`.

Any client can therefore send the RPC with the active player's id and overwrite their claim, for example to deny them the token. `_server_set_naming_pause` right above does check the sender. The claim should do the same.

### 2.4 Cards with no year are playable — medium, verified

- `decks/library.json` holds 27 songs with `year = 0`, local MP3s that MusicBrainz did not recognise.
- `Deck.count_playable` (`data/models/Deck.gd:19`) only excludes missing files.
- `GameSession.load_match_deck` filters nothing. The deck builder shows a `!` but lets them in.

In a match such a card:
- is always "the oldest" in Classic and in Prima o Dopo;
- can never score in Bersaglio (`is_valid_answer` needs 1000–2999);
- has no decade button in Re della Decade.

**Fix proposal.** `count_playable` skips `year <= 0`, and the match deck drops them, so playability and the match agree.

### 2.5 Timed rounds do not wait for the audio — fairness, plausible

- **Musicabanda.** The turn clock ticks in `_process` (`MusicabandaScene.gd:690`) from the moment a question exists. Every new question downloads and decodes a fresh preview (`AudioDirector` has no prefetch), so each question costs the active player the download time out of their 30 s. On a slow line, a turn of 6 questions can lose several seconds.
- **Intro Flash.**
  - It waits a fixed `PREPARE_SECONDS = 3.0` (`IntroFlashScene.gd:14`), not until every peer has the track. A client that is still loading hears a silent 1 s fragment worth 4 points.
  - Bookings are "first to reach the server", so the host books with zero round-trip and wins every close race. Online buzzer tools report exactly this as their main fairness complaint (BuzzIn.Live notes that clients see different orders).

**Fix proposal.**
- Prefetch the next question's stream while the current one plays.
- Intro Flash starts a fragment only after every peer has acknowledged "stream ready" (with a timeout).
- Bookings carry the client's time since the fragment started. The host collects them for a short window (about 150 ms) and picks the earliest local time.

### 2.6 Smaller ones

- **`ClassicGameMode.reset_to_defaults` does not call `super`** (`data/models/ClassicGameMode.gd`). So `verdict_cooldown_seconds`, `rank_income_*` and `power_costs` are never reset for the six Classic-table modes. The field default of `verdict_cooldown_seconds` (2.0) also differs from the base reset (4.0).
- **Scelta del Nemico bots pick at random** (`EnemyChoiceVariant.gd:47`). A bot chooser should pick the candidate that is hardest for the target's timeline (the year closest to cards already there). That rule is the mode's whole point.
- **Docs drift.**
  - `AGENTS.md` says the Classic listening phase is 30 s; the code and `test_game_rules` say 120 s.
  - `USER_GUIDE.md` §2 says the listening timer is editable (15–60 s); `GameRulesModal` has no such row.

---

## 3. Mode by mode

Each mode below lists its phases, then what works and what to change.

### 3.1 Classic — matches Hitster

- **Phases:** listen and place (120 s) → reveal → bets (10 s, ends early) → verdict and theft → CONTINUA.
- **Against the official Hitster rules:**
  - 2 starting tokens, cap 5, a token for naming title *and* artist even after a wrong placement, skip 1, trade 3, 10 cards to win.
  - The first challenger has priority, two bets never share a slot, and a same-year card is right on either side.
  - All of this matches Hitster's published rules, including the case where a bet on the other valid same-year slot loses (the active player keeps the card).
- **Done better than Hitster:**
  - Bet withdrawal and moving a bet.
  - The phase closes early.
  - Automatic chronological insertion of stolen cards.
  - No spoiler: Hitster's web player shows the title, which forced their "flip your phone" mode (Q42 case study).
- **To change:**
  - §2.1 (free tokens).
  - §2.2 (the unlimited pause).
  - 120 s is generous for a 30 s preview that loops four times. Consider 60 s by default, and expose the row the guide already promises.

### 3.2 MusicQuiz

- **Phases:** the chooser previews 5 cards → picks one → the others name it among the 5 (30 s) → reveal.
- **Problem: the rewards favour the most obscure pick.** Nobody guesses = 3 points to the chooser, more than a lone right guesser's 2 (`MusicQuizGameMode.gd:14-16`).
  - With two players, the chooser makes 3 when the guesser misses, and the guesser makes 2 when right. Choosing pays more than guessing.
  - The best pick is the song least likely to be known, which turns a deck of half-known songs into a guessing lottery. Hitster's own reviewers name unknown songs as their main dislike ("Guilty Pleasures").
- **Proposal: Dixit's storyteller rule.** If *everybody* or *nobody* guesses, the chooser gets 0 and the guessers 2. Otherwise the chooser and every right guesser get 3. The chooser then wants a song *some* will know: the interesting choice.
- **Also:**
  - No speed reward. Kahoot's linear scaling (full points when instant, half at the buzzer) is a cheap way to tell apart players who know the song.
  - A disturbance hits *every* guesser still answering. Its value grows with the table (7 targets at 8 players for the same price). Consider scaling the price with the targets, or limiting it to one target picked by the firer.

### 3.3 Musicabanda and Hardcore

- **Phases:** each seat plays a 30 s turn of back-to-back questions → opponents fire disturbances, the active player fires helps → 3 rounds.
- **Works well:**
  - −1 for a wrong click makes blind guessing lose on average (−0.67 with 6 options), so the score rewards knowledge, not speed alone.
  - *Paraorecchie* gives the target real counterplay ("PARATO", and the firer still pays).
  - A per-round budget refilled each round (use it or lose it) keeps the powers flowing.
- **Watch: the new income by place stacks two rubber bands.** The last player refills to 10, the leader to 2, and every disturbance lands on the active player. So on the leader's turn, up to seven opponents, each with up to five times the leader's budget, all aim at them.
  - Design critiques of catch-up mechanics warn about exactly this ("simply hits the leader … makes good play meaningless").
  - Trailing players who cannot win any more also decide whom to bury (kingmaking).
  - The owner chose this after a playtest, so it is a point to measure, not to revert. Two knobs:
    - a narrower default (8 → 4);
    - a cap of one disturbance per opponent per turn.
- **Downtime.** At 8 players a player waits 3.5 minutes between their turns. Firing disturbances keeps them busy, but a "shadow answer" (the waiting players also click the answer, for a small side score) would keep them listening.
- **Hardcore.** Its scale (3 / 1 / −1) and the 20 s window are sound once §2.1 is fixed.

### 3.4 Bersaglio

- **Phases:** everyone sets a year on the slider (20 s) → reveal on a ruler → 10 rounds.
- **The points rest on the exact year,** and the data does not support that precision:
  - 105 of the 884 library songs (12%) carry "Remaster / Live / Version / Edit / Mix" in the title, which is where iTunes years go wrong.
  - Hitster's reviews report wrong years on cards too.
  - An exact hit is 5 points, against 3 for one year off.
- **Proposal.**
  - Flatten the top: 4 for exact, 3 for ±1. Or score by a continuous distance, `max(0, 5 − distance)`, which is easier to read on the ruler.
  - Leave cards with an uncorrected "!" year out of this mode.

### 3.5 Re della Decade

- **Phases:** 8 s per round to pick a decade, 15 rounds, double points from the third right answer in a row.
- **Balance.** Fine. The decks are well spread (in every megamix the 70s, 80s, 90s and 00s are 15–19% each), so no blind decade pays.
- **Edge.** Years on a decade boundary (1979/1980) are coin flips, and the same reissue-year noise as §3.4 applies. Suggestion: "within 2 years of the boundary" counts for either side.

### 3.6 Sopravvivenza, Timeline Condivisa, A Squadre

- **Sopravvivenza.** Clean.
  - Its difficulty climbs by itself, since each right card makes the line harder, as in Timeline, the game this mechanic comes from.
  - Out players still bet, so nobody is a spectator.
  - Losing a life on a stolen card is harsh but clear.
- **Timeline Condivisa.**
  - Right is +1 for the player, wrong is +1 for each of the others: the same relative swing at any table size. Good.
  - Without bets, though, the others do nothing on someone else's turn. Let the next player bet for free (no token, it only scores a point) to bring back the tension of Classic.
- **A Squadre.** Fine. It needs a full even table; offering a bot to fill the odd seat would help.

### 3.7 Prima o Dopo

- **Phases:** track A 10 s → track B → answer until 5 s after B.
- **Problem: chance.** It is a binary choice (50% blind), with x2 from three right in a row and x3 from six, so a lucky streak outweighs knowledge. And difficulty is random: a pair 1 year apart is a coin flip, a pair 30 years apart is free.
- **Proposal.**
  - Deal pairs inside a band of years apart (e.g. 3–15), narrowing round after round, so difficulty ramps up instead of jumping around.
  - Lower the multipliers to x1.5 / x2.
  - Let a player replay A once. Heardle lets every snippet be replayed.

### 3.8 Ordina la Mano

- **Phases:** 5 private cards, 90 s to sort them by listening, then reveal, 3 hands.
- **Problem: scoring by absolute position** (`HandSortGameMode.points_for`).
  - The order `B C D E A` (four cards in the right relative order, one card out of place) scores **0 of 5**.
  - The education tools that score ordering questions this way say so explicitly ("no credit for correct relative sequence"). The usual alternatives are adjacent pairs and Kendall's tau.
- **Proposal: score the longest run in order.** Points = the length of the longest increasing subsequence of the player's order (equal years count as in order). It reads naturally as "the cards you got in order": `B C D E A` scores 4. Keep the perfect-hand bonus.
- **The notes added today are a good fix.** Hitster players do the same with pen marks.

### 3.9 Intro Flash

- **Phases:** fragments of 1, 2, 4 and 8 s from the start of the preview, a booking window after each, 10 s to type, points 4 / 3 / 2 / 1.
- **Problem: booking at once is always right.** A wrong answer only locks the booker out of that track, with no points lost. The expected value of booking in the 1 s fragment with any plausible artist is positive, even more so with §2.1.
- **Proposal.** −1 for a wrong answer (in the first two fragments at least), the classic buzzer rule, so a booking means "I know it".
- **The "intro" is not the intro.**
  - Apple previews start mid-song, often on a fade-in, so the 1 s fragment can be close to silent.
  - Heardle, which this mode echoes (1, 2, 4, 7, 11, 16 s, six tries), plays the real song start.
  - Skip leading silence (an RMS check on the decoded buffer). For local MP3s, start the fragment at 0:00 of the file rather than at the 30 s clip.
- **Fairness** of the booking race: §2.5.

### 3.10 Contro il Tempo and Scelta del Nemico

- **Contro il Tempo.** A good solo loop, with a per-deck record.
  - Exploits: §2.2 (session clock held) and §2.1 (free skips).
  - Once fixed, a "daily deck" with a fixed seed would make records comparable between friends (PROGRESSION_PROPOSALS §F has daily loops).
- **Scelta del Nemico.** The best mind game among the Classic variants.
  - Fix the random bot chooser (§2.6).
  - Reveal at the verdict which other two cards were offered: the table enjoys seeing the cruelty.

---

## 4. Features

### 4.1 Where Musicster is already ahead

| Area | Hitster / others | Musicster |
| :--- | :--- | :--- |
| Music source | Needs Spotify. On Free, 20 s and one DJ; some cards fail by region or on explicit tracks. | Apple previews **plus the players' own MP3s**, relayed tag-free |
| Wrong years | Reported on physical cards, no fix possible | Year correction in the builder, MusicBrainz first-release check |
| Spoilers | Web player shows the title (flip-your-phone mode) | The server never sends hidden data before the reveal |
| Modes | Original + PRO + EXPERT + Bingo | 14 modes, powers, bots at 4 levels |
| Offline | Needs internet | LAN with discovery, bots, local MP3s |

### 4.2 Gaps worth closing

- **Hitster PRO / EXPERT as Classic variants.**
  - PRO: name title and artist to keep the card; 5 tokens; no token earning.
  - EXPERT: the exact year as well; 3 tokens.
  - Both are a `ClassicVariant` plus a rules row, and give expert groups a reason to replay Classic. They depend on §2.1.
- **Playing beyond the LAN.** Today it needs UPnP or a manual port forward, and fails on CGNAT and double NAT. Jackbox's success rests on "no install, a room code, a phone". Options, cheapest first:
  - a relay server for ENet;
  - Steam networking, if the game ships on Steam;
  - a phone web client for the answer-only modes (Bersaglio, Decade, MusicQuiz).
- **Loudness.** Previews and MP3s come at very different levels. Normalising them (a gain from the decoded RMS) helps every mode, Musicabanda's audio powers most of all.
- **Accessibility.**
  - The verdict is a green or red glow; add a shape or icon for colour-blind players.
  - Keyboard play for the answer modes (1–6 for options, arrows for the year slider).

### 4.3 Cheap delights

- **End-of-match recap of the songs played** (title, artist, year, who got it). Players discover songs, and it is the moment they talk about.
- **Per-card stats.** How often each card is placed or named right, kept locally. They feed:
  - a "difficulty" column in the deck builder;
  - a bot that misses what humans miss;
  - a "too obscure" warning, the complaint Hitster's own expansions get.
- **Rematch with the same seats and rules**, if not already one click away, and a per-match MVP line ("più furti", "più veloce").

---

## 5. Suggested order

1. **One small "rules hardening" branch:** §2.1 (with diacritic folding), §2.2, §2.3, §2.4, §2.6. All small, all testable headless.
2. **Scoring tweaks**, each behind its existing rules modal row where possible: Ordina la Mano LIS, Intro Flash −1, MusicQuiz storyteller rule, Prima o Dopo pair bands. Then playtest.
3. **Audio fairness (§2.5):** prefetch, then ready acks for Intro Flash, then booking timestamps.
4. **Features:** PRO/EXPERT, recap and stats, loudness, then networking beyond the LAN.

---

## 6. Second pass (2026-10-20/21, branch `agents/game-audit-fixes`)

Two read-only agents re-audited every mode after the Steam work: the Classic table and its variants,
and the other screens. Most of §2–§3 was already fixed (§2.1, §2.2 for Classic, §2.3 for naming,
§2.4, §2.5, §2.6, §3.1, §3.2 except the duel, §3.4, §3.5, §3.7, §3.8, §3.9). What the second pass
found, and what the branch did about it:

**Fixed (with tests).**
- *Security:* most Classic `_server_*` RPCs trusted the `peer_id` argument; in a public Steam room a
  guest could bet, withdraw, reveal, skip, trade or CONTINUA in another player's name. All now ask
  `GameScene._sent_by`; SALTA checks the tokens on the host. `test_classic_network` forges a CONTINUA.
- *Network:* 31 of GameScene's RPCs were unreliable (every other mode is reliable): a lost verdict
  froze the table. All reliable.
- *Classic:* a turn voided by a leaver refunds its bets; a bet that spent the last token no longer
  closes the window at once; a deck-exhaustion tie names everybody on top.
- *Variants:* Sopravvivenza seats show lives (were "3/99" pips) and a steal gives a life back
  (`steal_lives`, so the eliminated have a stake); A Squadre alternates after a leaver and ends when a
  team is empty; Scelta del Nemico shows the years passed over (§3.10), SALTA re-runs the pick, a
  leaving chooser/target redeals; Contro il Tempo's clock waits for the tape and no longer freezes
  while naming (the rest of §2.2); no SCAMBIA where it buys a point or a dearer SALTA.
- *Answer rounds:* a moved, unlocked year goes in at the deadline (1 s host grace); a missing answer
  no longer wins Bersaglio's tie-break; bots answer within a second once every human has (also
  Ordina la Mano and MusicQuiz).
- *Ordina la Mano:* the hand is prefetched and kept in the cache; the order is sent once.
- *Musicabanda:* a turn that runs out reveals its question (TEMPO SCADUTO); a skip costs 3 s
  (`skip_seconds`); Time Steal recharges in 15 s.
- *MusicQuiz:* the chooser rotation survives a leaver; no answer before the track plays.
- *Podiums* rank only the players still at the table (MusicQuiz, Musicabanda).
- *UI:* "ULTIMI BRANI" (`RecentSongsPanel`) fills the empty right side of Classic, the answer rounds
  and Intro Flash with the last songs revealed.

**Open, for the owner.**
- *MusicQuiz duel:* the chooser still profits from the most obscure pick. Any duel scoring that pays
  the chooser for a miss keeps that incentive; the roles alternate, so it is symmetric. A design call.
- *Pause budget:* any player can pause without limit (and look a song up). A cap needs a UX decision:
  what the player sees when it is spent, and whether the host is exempt.
- *Match length:* Classic to 10 cards with 4+ players is about 45 minutes (8 cards, or a 30–40 s
  timer, would help); PRO/EXPERT likely end on an exhausted deck at ~4 cards (6–7 as a default, ±1
  year in EXPERT). Rule defaults; measure first.
- *Generic one-word names* ("love") still match in `FuzzyMatcher` (the `MIN_WORDS_SHARE` branch);
  in PRO/EXPERT that decides who keeps the card.
- *Intro Flash:* the track may end in silence when the preview minus its lead-in is under
  `track_seconds` (plausible); the points target is not on the HUD; 3 first-tier wins end a match.
- *More screen space to use* (design proposals): ~~the Classic left flank during betting (a bet ledger
  in priority order, who passed, who is broke)~~ done 2026-10-21 (`BetLedgerPanel`), a big countdown ring in the empty stage while bets
  are open, a race strip toward the target; Intro Flash's 170 px mystery card in a 1840 px stage and a
  big "X sta rispondendo" while booked; Prima o Dopo's cards at 160×240; MusicQuiz lock markers per
  guesser; Musicabanda's turn tally and disturbance ticker during the 4 s verdicts; one-line reasons
  when the betting window closes early or a timed-out card becomes final; "board N/15" in Timeline
  Condivisa.

---

## Sources

- Hitster official rules, PRO/EXPERT: [hitstergame.com (UK)](https://hitstergame.com/en-gb/?p=5312), [(AU)](https://hitstergame.com/en-au/?p=5917), [(AU, Expert)](https://hitstergame.com/en-au/?p=156678), [(NZ)](https://hitstergame.com/en-nz/?p=156619), [Nordics how to play](https://nordics.hitstergame.com/sv-en/how-to-play/)
- Hitster rulebooks (same-year bets, challenge order): [rulespal Hitster 100 NL](https://rulespal.com/hitster-100-nl/rulebook), [Magyar](https://rulespal.com/hitster-magyar-kiadas/rulebook), [All American](https://rulespal.com/hitster-all-american/rulebook)
- Hitster problems: [Hitster FAQ](https://hitstergame.com/en-us/faq/), [Trustpilot reviews](https://www.trustpilot.com/review/hitstergame.com?page=2), [bol.com Guilty Pleasures reviews](https://www.bol.com/nl/nl/p/jumbo-hitster-guilty-pleasures-partyspel-actiespel/9300000150893944/), [Q42 Hitster app case study](https://www.q42.nl/en/work/hitster-app), [Spotify community](https://community.spotify.com/t5/Android/How-can-I-connect-Hitster-to-spotify-Premium/td-p/6594489)
- Timeline: [Dice Tower — Timeline: Events](https://dicetower.com/board-game/113401), [boardgaming.com](https://boardgaming.com/?p=25050)
- Heardle snippet schedule: [Time Out](https://www.timeout.com/news/calling-all-music-nerds-theres-a-new-version-of-wordle-that-tests-your-song-knowledge-031422), [Wikipedia](https://en.wikipedia.org/wiki/Heardle)
- Kahoot speed scoring: [Kahoot support — How points work](https://support.kahoot.com/hc/articles/115002303908)
- Buzzer latency: [NAQT online tournament guide](https://www.naqt.com/online/buzzin.jsp)
- Catch-up mechanics: [Law of Game Design — Rubber Bands](https://lawofgamedesign.com/2014/08/25/theory-rubber-bands/), [Jason Shen on Jackbox](https://www.jasonshen.com/the-product-genius-behind-jackbox-games/), [Built In on Jackbox](https://builtin.com/media-gaming/jackbox-games-design-party-pack)
- Ordering-question scoring: [ExamSoft](https://support.examsoft.com/hc/en-us/articles/11147542175501), [IntechOpen chapter on reordering tests and Kendall's tau](https://intechopen.com/chapters/81608)
- Dixit's storyteller scoring is from the published rulebook (not looked up for this audit).
