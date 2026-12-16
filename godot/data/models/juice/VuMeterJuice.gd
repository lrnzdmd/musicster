@tool
class_name VuMeterJuice
extends Resource

## Juice of VuMeter: how fast and how high the cassette's peak meter dances while the music plays.
## One field of `JuiceProfile`; every value has a doc comment and the shipped default.

## How fast the bars move. Higher = more nervous.
@export_range(0.0, 40.0, 0.5, "or_greater") var speed: float = 14.0
## Overall height of the bounce: 1 = the waves fill the meter, lower = quieter music.
@export_range(0.0, 2.0, 0.05, "or_greater") var loudness: float = 1.0
## The bar that jumps highest (0 = leftmost, 11 = rightmost); the others shrink away from it.
@export_range(0.0, 11.0, 0.5) var loudest_bar: float = 4.5
## How much each bar loses per step away from `loudest_bar` (0 = all bars equal).
@export_range(0.0, 0.2, 0.005) var edge_falloff: float = 0.06
## Lowest a bar goes while the music plays, in pixels.
@export_range(0.0, 16.0, 0.5) var min_height: float = 3.5
## Height of every bar while the music is stopped, in pixels.
@export_range(0.0, 16.0, 0.5) var idle_height: float = 3.0
