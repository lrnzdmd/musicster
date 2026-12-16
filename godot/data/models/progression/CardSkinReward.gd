@tool
class_name CardSkinReward
extends UnlockReward

## A card look (`CardSkin.id` in `data/card_skins/catalog.tres`).

@export var skin_id: StringName = &""


func apply(unlocks: UnlockSet) -> void:
	if not unlocks.skins.has(skin_id):
		unlocks.skins.append(skin_id)


func describe() -> String:
	return TranslationServer.translate("REWARD_SKIN") % skin_id
