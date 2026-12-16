@tool
class_name PowerFxJuice
extends Resource

## Juice of the powers: how strong and how fast each disturbance feels on the target's screen
## and speakers (`PowerAudio`, the option cards of Musicabanda and MusicQuiz).
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.
## Prices, durations and cooldowns are rules, not juice: they are in `PowerCatalog`.

@export_group("Audio")
## *Pitch*: how much higher the track sounds (1 = unchanged).
@export_range(0.5, 3.0, 0.05) var pitch_scale: float = 1.6
## *Rallentamento*: playback speed while it lasts (1 = normal).
@export_range(0.5, 1.0, 0.01) var slowdown_rate: float = 0.65
## *Vuvuzela*: how many dB the horn plays above the (ducked) music.
@export_range(0.0, 24.0, 0.5, "suffix:dB") var vuvuzela_gain_db: float = 9.0
## *Nastro Inceppato*: seconds between two jumps of the tape.
@export_range(0.05, 2.0, 0.05, "suffix:s") var tape_jam_interval: float = 0.35
## *Nastro Inceppato*: longest jump, back or forth, in seconds of track.
@export_range(0.1, 5.0, 0.1, "suffix:s") var tape_jam_jump: float = 1.2
## *Blackout*: one silence every this many seconds...
@export_range(0.2, 3.0, 0.05, "suffix:s") var blackout_period: float = 1.0
## ...lasting this long.
@export_range(0.05, 2.0, 0.05, "suffix:s") var blackout_gap: float = 0.5

@export_group("Cards")
## *Impazzite*: shortest half-pulse of a card, in seconds.
@export_range(0.05, 2.0, 0.01, "suffix:s") var crazy_half_period_min: float = 0.16
## *Impazzite*: longest half-pulse of a card, in seconds.
@export_range(0.05, 2.0, 0.01, "suffix:s") var crazy_half_period_max: float = 0.5
## *Mescolata*: seconds between two swaps of the option cards.
@export_range(0.2, 5.0, 0.1, "suffix:s") var shuffle_interval: float = 2.0
## *Mescolata*: the cards fading out and back in around a swap.
@export var shuffle_fade: TweenSpec = TweenSpec.make(0.15, Tween.TRANS_QUAD)
