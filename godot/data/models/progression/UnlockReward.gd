@tool
class_name UnlockReward
extends Resource

## A thing an achievement gives (docs/ACHIEVEMENTS_PLAN.md §3.5). A subclass per kind of
## unlockable; `apply()` writes it into the `UnlockSet`, `describe()` is the "Sblocca: ..." line.
## Rewards are cosmetic in multiplayer: none changes a rule, a token or a power.


func apply(_unlocks: UnlockSet) -> void:
	pass


## The reward as the player reads it, already translated.
func describe() -> String:
	return ""
