@tool
class_name FoilUnlocks
extends Resource

## What a player may do with foil cards: how many cards of one deck may be foil, and which foil
## patterns (`CardFoilProfile.Pattern`) they may choose. It is the one gate the deck view and the
## collection ask, so the progression can unlock patterns (or raise the limit) later by changing
## this data only.
##
## Shipped as `data/progression/foil_unlocks.tres`: every pattern unlocked, ten foils per deck.

const DEFAULT_PATH: String = "res://data/progression/foil_unlocks.tres"

## How many cards of one deck may be foil at once.
@export_range(0, 50) var max_foils_per_deck: int = 10
## The patterns a player may choose, by `CardFoilProfile.Pattern` index. A pattern that is not
## listed shows in the picker, locked.
@export var unlocked_patterns: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]

static var _default: FoilUnlocks = null


## The shipped rules, loaded once. Falls back to the script defaults if the file is missing.
static func get_default() -> FoilUnlocks:
	if _default == null:
		_default = load(DEFAULT_PATH) as FoilUnlocks if ResourceLoader.exists(DEFAULT_PATH) else null
		if _default == null:
			_default = FoilUnlocks.new()
	return _default


func is_unlocked(pattern: int) -> bool:
	return unlocked_patterns.has(pattern)
