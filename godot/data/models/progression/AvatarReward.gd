@tool
class_name AvatarReward
extends UnlockReward

## A music avatar (`AvatarDef.id` in `data/avatars/catalog.tres`).

@export var avatar_id: StringName = &""


func apply(unlocks: UnlockSet) -> void:
	if not unlocks.avatars.has(avatar_id):
		unlocks.avatars.append(avatar_id)


func describe() -> String:
	var catalog: AvatarCatalog = AvatarCatalog.get_default()
	var shown: String = TranslationServer.translate(catalog.avatar(avatar_id).name_key) if catalog.has(avatar_id) else String(avatar_id)
	return TranslationServer.translate("REWARD_AVATAR") % shown
