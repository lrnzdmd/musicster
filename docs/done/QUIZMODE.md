# MusicQuiz — implementation record

Branch: `agents/musicquiz-mode`.

Presentation update (2026-10-14, `agents/musicabanda-mode`): shared recognition
juice adds staggered entrances, control/result pulses, score pops and expanding
green/red rings localized to the selected card. Submission stays neutral until
the official reveal; existing awards, including zero, remain unchanged. Theme
roles own border/glow/label appearance. Export QA covers correct and incorrect
result layouts as well as proposal, pause and podium.

## Confirmed design

Dr. GanjaWeed confirmed on 2026-10-13 that all five alternatives are face-up for
opponents. Random guesses are acceptable. This supersedes the original covered-card
proposal. Everyone sees title, artist, year and artwork; the chosen index and
submitted answers remain private until results. Opponents listen to the selected
preview and submit one immutable answer each.

The chooser can listen privately with ASCOLTA below each candidate; FERMA stops
the preview. Clicking the card commits the choice. Only that chooser receives
preview URLs after sender/phase/turn/index validation. Guessing opponents cannot
request candidate previews. Classic's Chassis/Banner panels and OpponentSeat
tiles are reused for HUD, instructions, results and scores. The centered timer
occupies at most half the canvas; its neon shader freezes on pause and disables
motion when CRT is off.

Default scoring: 1 per correct answer when several players are right; 2 total for
a unique correct answer; 3 to the chooser if nobody is right. Missing answers are
wrong. The victory target is 10 points by default. Simultaneous winners are retained.

## Implemented components

| Component | Responsibility |
| --- | --- |
| MusicQuizGameMode | Defaults, serialization, validated configuration, pure scoring |
| MusicQuizMatch | Authority phases, options, private guesses, scores, public projection |
| MusicQuizScene | Face-up choices, audio, deadlines, results, RPC transport, chat and podium |
| GameRules / SceneRouter | Mode registry and GAME routing |
| SinglePlayerModal / WaitingRoomScene | Selection, minimum two seats, mode/rules sync |
| GameRulesModal | Mode-specific configuration, defaults preview before confirmation |
| BotPlayer | Random proposals and independent balanced recognition bag |
| GameOverPodium | Point totals, configurable denominator, tied winners |

The original plan proposed extending GameScene.gd. The implementation uses a
separate MusicQuizScene orchestrator to keep Classic's placement/steal/recall
pipeline intact. Both reuse cards, cassette, chat, theme roles and the modal stack.
Separate proposal/guess/result scenes are unnecessary: face-up options stay visible
throughout. Text uses existing light HUD/banner roles; scoped MusicQuizChoice,
MusicQuizChoiceSelected and MusicQuizContinue variants add light outlined button
text and a visible selection while inheriting Action geometry. No design overrides.

## Configuration and policies

| Setting | Default | Range |
| --- | --- | --- |
| timeline_length (points to win) | 10 | 1–100 |
| cards_per_turn | 5 | 2–5 |
| guess_timeout_seconds | 30 | 5–120 |
| points_per_correct_guess | 1 | 1–10 |
| points_unique_correct_guess | 2 | 1–10 |
| points_if_no_one_guesses | 3 | 1–10 |

- At least two participants, including bots. Pure solo is refused.
- No anchors, token spending, chronological placement or bets.
- Chooser also has the configured deadline; expiry selects a random valid option.
- Opponents answer simultaneously; all answers or expiry trigger resolution.
- Host or chooser can continue; results advance after 60 seconds otherwise.
- Local audio pause does not extend the authority's deadline.
- Host overlays pause all peers; guest overlays do not pause the authority.
- All alternatives are discarded each turn; exhaustion reshuffles the full deck.
- Bot recognition uses difficulty, proposals are random. Powers remain out of scope.
- Only host can rematch. Fewer than two remaining peers ends the match.
- A chooser leaving before results cancels that turn and starts a new proposal.
- Existing launch capacity checks (25 cards per participant) remain.

Routine policy gaps (chooser timeout, deck recycling, ranges) use these documented
defaults and can be revised after playtesting. Bots simulate recognition; they do
not analyze audio.

## Networking

The host waits for human scene readiness acknowledgements before starting.
Actions carry a turn sequence; sender identity comes from the RPC, never its
arguments. Authority checks role, phase, roster, bounds and duplicate answers.
Repeated resolution cannot double-award points.

| Phase | Public payload | Private state |
| --- | --- | --- |
| PROPOSING | Candidate metadata, active seat, turn, scores | Candidate URLs |
| GUESSING | Selected stream URL, turn | Chosen index and guesses |
| REVEAL | Full chosen card, guesses, awards, scores, winners | None |

MusicQuiz intentionally sends candidate metadata before reveal, unlike Classic.
The option projection omits audio URLs to avoid directly mapping options to the
stream. This is a presentation boundary, not protection against inspecting the
preview provider or the listen server's memory.

## Verification

With Godot 4.7.2, use `--headless --path godot`:

- `res://tests/test_musicquiz_rules.tscn`: scoring, serialization, bounds and registry.
- `res://tests/test_musicquiz_flow.tscn`: phases, invalid/stale/duplicate submissions,
  public projection, idempotent resolution, simultaneous winners.
- `res://tests/test_musicquiz_scene.tscn`: scene with bot, pause, deadlines, results,
  podium, rematch, exhausted deck and rule controls.
- `res://tests/test_musicquiz_network.tscn`: two real ENet instances with user
  arguments `-- --quiz-host` and `-- --quiz-client` on loopback UDP 17779.

Regression checks: boot, Classic rules, singleplayer rules, theme and scene loading.
For visual QA temporarily set the scene integration test as the main scene, export
to a scratch path and restore project.godot (standard templates disable CLI scene
overrides). Run the exported executable
with user argument `--quiz-screenshots=<absolute directory>` to save proposal,
guessing, results and podium PNGs.
The scene integration harness creates/deletes a synthetic user:// deck for export QA.

Human audio playtesting and LAN on separate machines are distinct from automated
state/transport checks. Actual verification results are recorded in HANDOUT.
