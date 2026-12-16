@tool
class_name TableJuice
extends Resource

## Juice of the table: the small, organic tilt of the cards lying on a timeline, and the messy
## face-down deck under the mystery card in Classic (`StageDeckPile`).
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.
##
## The tilt is deterministic per card (same song, same lean), alternates sign slot by slot and
## stays between half of `max_rotation_variation` and the full value.

## Off = every card on the table lies perfectly straight.
@export var rotation_enabled: bool = true
## Largest tilt of a placed card, in degrees. The smallest is half of it.
@export_range(0.0, 10.0, 0.1, "or_greater", "suffix:°") var max_rotation_variation: float = 1.6

@export_group("Deck pile")
## How messy the pile is, as one knob: scales every offset, tilt and per-turn nudge below.
## 0 = a perfectly squared stack, 1 = the values as written, 2 = twice as scattered.
@export_range(0.0, 3.0, 0.05, "or_greater") var deck_messiness: float = 1.0
## Where each card of the deck lies, in pixels from the centre: first = bottom of the pile,
## last = the card right under the mystery card. One entry per card; the pile shows as many
## cards as this list (and `deck_angles`) has, and thins out when fewer are left in the deck.
@export var deck_offsets: Array[Vector2] = [
	Vector2(-22.0, -6.0),
	Vector2(21.0, 6.0),
	Vector2(-15.0, 4.5),
	Vector2(13.0, -3.5),
	Vector2(-8.0, 2.0),
]
## Tilt of each card of the deck, in degrees, in the same order as `deck_offsets`.
@export var deck_angles: Array[float] = [-11.5, 9.2, -6.8, 5.1, -3.4]
## On = the pile is mirrored every other turn, so it never looks the same twice in a row.
@export var deck_mirror_each_turn: bool = true
## Random-looking nudge each turn, in pixels (x, y). Same turn = same nudge.
@export var deck_jitter: Vector2 = Vector2(2.0, 1.0)
## Random-looking extra tilt each turn, in degrees.
@export_range(0.0, 10.0, 0.1, "or_greater", "suffix:°") var deck_jitter_rotation: float = 1.1
## Brightness of the bottom card (1 = no shade). Each card above is `deck_shade_step` brighter.
@export_range(0.0, 1.0, 0.01) var deck_shade_bottom: float = 0.78
## How much brighter each card is than the one under it.
@export_range(0.0, 0.2, 0.005) var deck_shade_step: float = 0.045


## The tilt limit to use: 0 when the rotation is off.
func max_variation() -> float:
	return max_rotation_variation if rotation_enabled else 0.0


## Cards in the pile: one per entry present in both lists.
func deck_layers() -> int:
	return mini(deck_offsets.size(), deck_angles.size())
