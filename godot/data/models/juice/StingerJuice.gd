@tool
class_name StingerJuice
extends Resource

## Juice numbers of the turn handoff: the `TurnStinger` announcement and the `TapeDrop` that
## follows it (the instant the clock and the music start together).
##
## The lead-in of a cue (reading time plus the count-in) is also the time the host holds the
## mode's clock, so a slower count-in is a longer pause before every turn: tune it by feel.
## One field of JuiceProfile; every value has a doc comment and the shipped default.

@export_group("Entrance")
## Stinger pop-in: starts from `from_scale`, overshoots to `overshoot`, and settles.
@export var pop: PopSpec = PopSpec.make(Vector2(0.78, 0.78), TweenSpec.make(0.2, Tween.TRANS_BACK, Tween.EASE_OUT), 1.06, TweenSpec.make(0.14, Tween.TRANS_SINE, Tween.EASE_OUT))
## Initial tilt in degrees before settling to rest. Alternates sides.
@export_range(0.0, 10.0, 0.1, "or_greater") var tilt_degrees: float = 2.5
## Fade-in of the stinger plate, alongside the pop.
@export var fade_in: TweenSpec = TweenSpec.make(0.12, Tween.TRANS_LINEAR)

@export_group("Reading")
## A new turn: seconds to read the banner before the count-in starts.
@export_range(0.0, 3.0, 0.05, "or_greater", "suffix:s") var turn_read_seconds: float = 1.6
## A new phase of the same turn (bets open, guessing starts): reading time before the count-in.
@export_range(0.0, 3.0, 0.05, "or_greater", "suffix:s") var phase_read_seconds: float = 0.8
## A banner with no tape behind it stays this long before it leaves.
@export_range(0.2, 4.0, 0.05, "or_greater", "suffix:s") var hold_seconds: float = 1.6

## A click can start the phase early only after the banner has been on screen this long, so a
## stray click right after the turn changes never skips the reading.
@export_range(0.0, 3.0, 0.05, "or_greater", "suffix:s") var skip_min_seconds: float = 0.8

@export_group("Count-in")
## Beats of the count-in; the tape drops on the beat after the last one.
@export_range(0, 8) var count_in_beats: int = 3
## Seconds per beat (0.4 s is 150 BPM).
@export_range(0.1, 1.0, 0.01, "or_greater", "suffix:s") var beat_seconds: float = 0.4
## Opacity of a pip whose beat has not come yet.
@export_range(0.0, 1.0, 0.01) var pip_dim_alpha: float = 0.22
## Punch of a pip when its beat lights it.
@export var pip_punch: PunchSpec = PunchSpec.make(1.55, TweenSpec.make(0.26, Tween.TRANS_BACK, Tween.EASE_OUT))
## Throb of the whole banner on every beat, like a speaker cone.
@export var beat_bump: PunchSpec = PunchSpec.make(1.035, TweenSpec.make(0.2, Tween.TRANS_SINE, Tween.EASE_OUT))
## Pitch of the first count-in tick (a drumstick clack); every next beat adds `tick_pitch_step`.
@export_range(0.5, 2.0, 0.01) var tick_pitch: float = 0.9
## Pitch added on every beat, so the count-in climbs towards the drop.
@export_range(0.0, 0.5, 0.01) var tick_pitch_step: float = 0.12

@export_group("Waiting for the tape")
## The count-in is over but a player's track is still loading: the banner breathes like this.
@export var waiting_pulse: PulseSpec = PulseSpec.make(1.02, 0.85, 0.4)
## Seconds of waiting before the banner says the tape is loading (shorter waits stay silent).
@export_range(0.0, 2.0, 0.05, "or_greater", "suffix:s") var waiting_hint_delay: float = 0.5
## Longest wait for every player's track after the lead-in; then the tape drops anyway.
@export_range(0.0, 10.0, 0.1, "or_greater", "suffix:s") var audio_wait_max_seconds: float = 4.0

@export_group("Exit")
## Scale the player's own banner grows to while whooshing out on the drop.
@export_range(1.0, 2.0, 0.01) var exit_scale: float = 1.16
## Exit tween: grows and fades out simultaneously.
@export var exit_tween: TweenSpec = TweenSpec.make(0.2, Tween.TRANS_CUBIC, Tween.EASE_IN)

@export_group("Spectator")
## Size of the banner shown to the players who are only watching the turn.
@export_range(0.3, 1.0, 0.01) var spectator_scale: float = 0.8
## Where that banner sits, from the centre of the screen (negative y = higher), so the table
## stays readable.
@export var spectator_offset: Vector2 = Vector2(0.0, -190.0)
## Backdrop opacity behind a spectator banner (0 = the table is not dimmed at all).
@export_range(0.0, 1.0, 0.01) var spectator_backdrop_alpha: float = 0.0
## Flight of the spectator banner into the seat of the player whose turn it is.
@export var flight: TweenSpec = TweenSpec.make(0.42, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
## Banner scale when it lands on the seat.
@export_range(0.02, 1.0, 0.01) var flight_end_scale: float = 0.16
## Pitch of the soft click when the banner lands on the seat.
@export_range(0.5, 2.0, 0.01) var land_pitch: float = 1.25

@export_group("Tape drop")
## Punch of the cassette deck when the tape drops (the clock and the music start).
@export var drop_punch: PunchSpec = PunchSpec.make(1.1, TweenSpec.make(0.34, Tween.TRANS_ELASTIC, Tween.EASE_OUT))
## Pitch of the heavy clack of the tape drop (below 1 = deeper than a normal chip).
@export_range(0.3, 1.5, 0.01) var drop_clack_pitch: float = 0.62
## Extra gain of the drop clack, in dB.
@export_range(-12.0, 12.0, 0.5) var drop_clack_db: float = 4.0

@export_group("Backdrop")
## Maximum opacity of the dark vignette backdrop behind the player's own banner.
@export_range(0.0, 1.0, 0.01) var backdrop_alpha: float = 0.6
## Fade-in of the backdrop.
@export var backdrop_fade_in: TweenSpec = TweenSpec.make(0.12, Tween.TRANS_LINEAR)
## Fade-out of the backdrop alongside the exit.
@export var backdrop_fade_out: TweenSpec = TweenSpec.make(0.22, Tween.TRANS_LINEAR)


## Seconds of reading before the count-in of a cue of `kind` (`TapeDrop.Kind`).
func read_seconds(kind: int) -> float:
	match kind:
		TapeDrop.Kind.TURN:
			return turn_read_seconds
		TapeDrop.Kind.PHASE:
			return phase_read_seconds
	return 0.0


## Seconds from the cue to the drop when every track is already loaded: the time the host holds
## the mode's clock. A bare track change (`Kind.TRACK`) has no count-in: it only waits for audio.
func lead_in_seconds(kind: int) -> float:
	if kind == TapeDrop.Kind.TURN or kind == TapeDrop.Kind.PHASE:
		return read_seconds(kind) + count_in_beats * beat_seconds
	return 0.0
