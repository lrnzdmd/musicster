@tool
class_name ThemeReward
extends UnlockReward

## A UI theme (`ThemeManager.THEMES` name, say `neo-light`).

@export var theme_name: String = ""


func apply(unlocks: UnlockSet) -> void:
	if not unlocks.themes.has(theme_name):
		unlocks.themes.append(theme_name)


func describe() -> String:
	return TranslationServer.translate("REWARD_THEME") % theme_name
