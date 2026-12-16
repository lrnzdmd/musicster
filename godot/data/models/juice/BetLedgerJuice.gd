@tool
class_name BetLedgerJuice
extends Resource

## Juice of BetLedgerPanel, the bets list beside the Classic table: the panel fading in when the
## bets open and out with the next turn, a bet's row popping in, and the bet that wins the card.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.

## The panel fades in when the bets open ...
@export var panel_in: TweenSpec = TweenSpec.make(0.25, Tween.TRANS_QUAD)
## ... and out when the next turn starts.
@export var panel_out: TweenSpec = TweenSpec.make(0.3, Tween.TRANS_QUAD, Tween.EASE_IN)
## A new bet's row grows in from this scale.
@export var row_pop: PopSpec = PopSpec.make(Vector2(0.85, 0.85), TweenSpec.make(0.3, Tween.TRANS_BACK))
## The bet that wins the card (or the point) punches ...
@export var win_punch: PunchSpec = PunchSpec.make(1.08, TweenSpec.make(0.35, Tween.TRANS_ELASTIC))
## ... and flashes.
@export var win_flash: FlashSpec = FlashSpec.make(Color(1.7, 1.7, 1.7, 1.0), TweenSpec.make(0.5, Tween.TRANS_QUAD))
