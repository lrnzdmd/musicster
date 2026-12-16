@tool
class_name FoilSlotsReward
extends UnlockReward

## More foil cards per deck.

@export_range(1, 20) var extra_slots: int = 1


func apply(unlocks: UnlockSet) -> void:
	unlocks.extra_foil_slots += extra_slots


func describe() -> String:
	return TranslationServer.translate("REWARD_FOIL_SLOTS") % extra_slots
