# Musicabanda — implementation record

Completed: 2026-10-14. Development branch: `agents/musicabanda-mode`.

## Confirmed rules (Dr. GanjaWeed, 2026-10-14)

- Three complete rounds: every seat gets a 30-second listening turn per round.
- Ten tokens per player at the start of each round, cap ten. Balances carry between
  seats within that round. No stealing, bets or timeline placement.
- Normal Musicabanda presents six face-up alternatives. Correct recognition earns
  +1 and draws another song after the short verdict beat. Incorrect recognition earns -1 and also
  discards the song. There is no retry of a discarded question.
- The listening deadline is shared by all songs within that turn; new songs and
  skips do not reset it. Skip costs one token, available only to the active player.
- Highest final score wins, including ties and negative scores.
- Musicabanda Hardcore replaces cards with artist/title inputs, initially hidden.
  INDOVINA pauses audio and the listening clock, reveals the fields and opens a
  separate twenty-second response window. Submission or expiry evaluates the answer,
  draws a new song and resumes the listening clock with its saved remaining time.
- Hardcore: one correct field earns +1, both correct earns +3, neither earns -1.
  Matching is exactly Classic's `FuzzyMatcher.is_match`, with configurable tolerance.
  At expiry the authority evaluates the latest received draft, including an empty
  draft as an incorrect answer. Fields and drafts are private to the active player.
- An accepted answer preserves the selected card/fields for a 0.6-second verdict
  beat before drawing the next song. Listening/effect clocks freeze during this
  beat, and duplicate answers or new powers cannot be accepted in VERDICT.
- Opponents can only disturb the active player. Pitch costs 2 tokens for 2 seconds,
  slowdown costs 4 for 2 seconds, vuvuzela costs 5 for 5 seconds.
- Normal mode also offers hide titles and hide artists: each costs 2 tokens and
  lasts 2 seconds, with independent 4-second cooldowns. Both can stack. They hide
  the requested labels on every peer and suppress tooltips until restored.
- Normal mode also offers crazy: 3 tokens for 5 seconds. Every option card pulses
  between full size and its configured factor (default 0.65), each card on its own
  random, uncoordinated rhythm, so the row shudders instead of pumping as one block.
- Disturbs cannot be activated during the Hardcore response window. Effect and
  cooldown clocks freeze along with the music. Active effects clear on the next
  song; cooldowns persist until expiry or the next seat's turn.
- Global cooldown per effect: pitch 3 seconds, slowdown 5, vuvuzela 8. These values
  resolve the unspecified cooldown durations in the original plan.

## Implementation

`MusicabandaGameMode` and `MusicabandaHardcoreGameMode` are separate registry
entries. Both route to `MusicabandaScene`, with `MusicabandaMatch` as authority-only
state. Existing Classic and MusicQuiz orchestrators keep their own turn loops.

Normal projections contain title/artist/year/artwork for the six candidates,
without URL associations or correct index. Hardcore projections contain no
candidate metadata, only the current stream URL, turn/question IDs and public
scores/tokens. The host alone keeps the answer and evaluates guesses.

RPC actions derive identity from the sender, validate role, phase, turn/question,
bounds and available tokens. Accepted answers invalidate their question before
callbacks. Hardcore drafts are limited to 128 characters per field; only the
active peer can update them or submit. Naming expiry belongs to the host, not a
client timer. No speculative client scoring or token deduction.

`MusicabandaAudio` owns a temporary audio bus. Pitch uses AudioEffectPitchShift;
slowdown changes playback rate to 0.65; vuvuzela uses a bundled real recording on
an independent SFX bus, looping until the five-second authority deadline. The horn
adds 9 dB relative to the SFX setting with a -1 dB peak limiter, and ducks the music
bus by 3 dB. Expiry/new song/exit restore its gain. Every peer hears all audio
effects and sees both normal-only masks. SFX mute is respected.
Asset sources/licenses are in `godot/audio/CREDITS.txt`, included in exports.
`fart_debug.wav` is a five-second CC0 excerpt for owner debugging only. The host
simulates bot recognition, with reduced success while disturbed. Effects, bus
routing and normal playback rate are restored on song changes/exit.

Presentation reuses Classic's Chassis, Banner and OpponentSeat controls plus
MusicQuiz's centered neon timer and cassette/chat/modal infrastructure.
MusicabandaPower is an Action-family variation with the pink spending tone.
MusicabandaFeedback adds expanding green/red outline rings around the chosen card
and animated +1!/-1!/+3! labels anchored to that control. Hardcore outlines artist
and title fields independently, including mixed green/red for a partial answer.
Remote Hardcore spectators use their status panel because private fields are hidden.
Theme roles derived from Panel/LabelDisplay own the border/glow/text appearance;
existing success/failure sounds accompany the verdict. No screen-wide flash.
The same component drives MusicQuiz at its official reveal, without early verdicts.
Cards enter with a staggered pop; accepted powers/skips pulse the result panel,
and power buttons pulse with token sound feedback. A turn change clears old points.
Hardcore's input panel sits at the center and replaces its listening prompt.
Transport controls are disabled during the response window so audio stays paused.

Host overlays pause the match and both deadlines. Guest overlays and local
transport pauses do not extend the authoritative deadline. The host waits for
human scene readiness acknowledgements. Leaving seats are removed from subsequent
rounds; an active seat leaving ends its turn. Only the host can initiate rematches.
All candidates are discarded after each question; exhausted decks reshuffle.

## Settings

Defaults: rounds 3, listening time 30 s, tokens 10/cap 10, skip 1,
pitch/slowdown/vuvuzela costs 2/4/5, normal mask costs 2/2, crazy 3/0.65 and Hardcore
tolerance 70%. Settings expose rounds (1–10), listening time (5–120 s), tokens/cap
(0–30/1–30), costs (1–10), the crazy shrink factor (10–100%), Hardcore tolerance (50–100%),
and a candidate count per question (2–10), and the twenty-second response window;
effect durations and cooldowns remain fixed.

## Verification

Godot 4.7.2 with `--headless --path godot`:

- `tests/test_musicabanda_rules.tscn`: economy, rounds, invalid/stale inputs,
  discarded answers, fixed listening clock, cooldowns, Hardcore scoring and tolerance.
- `tests/test_musicabanda_scene.tscn`: both variants, private input window,
  effects on actual audio nodes, pause, expiry, settings, podium and rematch.
- `tests/test_musicabanda_network.tscn`: two instances with user arguments
  `-- --banda-host` and `-- --banda-client` (loopback UDP 17780); add
  `--banda-hardcore` to both for private drafts and authoritative naming expiry.
  The harness-only answer RPC supplies known test input, outside production transport.
- For export QA, temporarily set the scene integration test as main, export to a
  scratch path, restore project.godot and run the executable with
  `-- --banda-screenshots=<absolute directory>`. Fixtures are isolated by process ID.

Regression checks cover boot, Classic rules, MusicQuiz, theme and scene loading.
Outcomes and remaining manual playtest limits are recorded in HANDOUT.
