@tool
class_name FoilPatternReward
extends UnlockReward

## A foil pattern a player may choose in the deck view.

@export var pattern: CardFoilProfile.Pattern = CardFoilProfile.Pattern.RAINBOW_SHEEN


func apply(unlocks: UnlockSet) -> void:
	if not unlocks.patterns.has(int(pattern)):
		unlocks.patterns.append(int(pattern))


func describe() -> String:
	return TranslationServer.translate("REWARD_FOIL_PATTERN") % CardFoilProfile.Pattern.find_key(pattern)
