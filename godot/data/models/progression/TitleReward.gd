@tool
class_name TitleReward
extends UnlockReward

## A title worn on the seat (cosmetic; not shown on the wire yet).

@export var title_key: String = ""


func apply(unlocks: UnlockSet) -> void:
	if not unlocks.titles.has(title_key):
		unlocks.titles.append(title_key)


func describe() -> String:
	return TranslationServer.translate("REWARD_TITLE") % TranslationServer.translate(title_key)
