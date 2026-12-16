class_name UnlockSet
extends RefCounted

## What the player has earned, derived from the rewards of the unlocked achievements every time it
## is needed and never saved (docs/ACHIEVEMENTS_PLAN.md §3.5): rebalancing a reward in a patch fixes
## every profile, and removing an achievement leaves no orphan unlock.

var skins: Array[StringName] = []
var patterns: Array[int] = []
var extra_foil_slots: int = 0
var themes: Array[String] = []
var titles: Array[String] = []
var avatars: Array[StringName] = []
