extends Node

## The avatars (`AvatarCatalog`, `data/avatars/catalog.tres`): which character this player wears,
## and which one every other seat wears. The twin of `CardSkins`.
##
## - The **local** avatar is chosen in the lobby (`AvatarPickerModal`, saved as
##   `SettingsManager.avatar`).
## - A **player's** avatar travels in the roster (`NetworkManager.players[id].avatar`, checked by
##   the host on join). It is cosmetic only.
## - A **bot** has no roster entry for it: its name picks its favourite character among the ones the
##   local player has unlocked, so "Picceleo" plays as the same legend in every match.

## The local avatar changed: the lobby profile repaints.
signal avatar_changed(avatar_id: StringName)

var catalog: AvatarCatalog = null
var local_avatar: StringName = &""


func _ready() -> void:
	catalog = AvatarCatalog.get_default()
	var fallback: AvatarDef = catalog.default_avatar() if catalog != null else null
	local_avatar = fallback.id if fallback != null else &""


## Chooses this player's avatar; an unknown or empty id is the default. In a room it tells the
## others (`NetworkManager.share_avatar`), so the seat they see of this player changes too.
func set_local(avatar_id: StringName) -> void:
	var resolved: StringName = resolve(avatar_id)
	if resolved == local_avatar:
		return
	local_avatar = resolved
	avatar_changed.emit(resolved)
	NetworkManager.share_avatar(resolved)


## `avatar_id` if the catalog has it, otherwise the default's id (what the host stores for a peer).
func resolve(avatar_id: StringName) -> StringName:
	var found: AvatarDef = catalog.avatar(avatar_id) if catalog != null else null
	return found.id if found != null else &""


func local_def() -> AvatarDef:
	return def_of(local_avatar)


func def_of(avatar_id: StringName) -> AvatarDef:
	return catalog.avatar(avatar_id) if catalog != null else null


## The avatar of `peer_id`: theirs from the roster, a stable unlocked one for a bot, the local one
## for a peer the roster does not name (offline, a seat that left).
func def_for_peer(peer_id: int) -> AvatarDef:
	var entry: Variant = NetworkManager.players.get(peer_id)
	if entry is Dictionary:
		if entry.has("avatar"):
			return def_of(StringName(str(entry.avatar)))
		if bool(entry.get("is_bot", false)):
			return bot_def(str(entry.get("name", str(peer_id))))
	return local_def()


## A bot's favourite character: one the local player may pick, chosen by the bot's name, so the
## same bot always plays as the same legend.
func bot_def(bot_name: String) -> AvatarDef:
	var pool: Array[AvatarDef] = unlocked()
	if pool.is_empty():
		return local_def()
	return pool[absi(bot_name.strip_edges().to_lower().hash()) % pool.size()]


## The musician of the day: a character the player may pick, the same for the whole local day.
## Winning while wearing it counts `daily_avatar_wins` (an achievement).
func daily_def(date: String = "") -> AvatarDef:
	var pool: Array[AvatarDef] = unlocked()
	if pool.is_empty():
		return null
	var day: String = date if not date.is_empty() else Time.get_date_string_from_system()
	return pool[absi(("musicster-" + day).hash()) % pool.size()]


## The frame index a pose shows (`AvatarCatalog.Pose`).
func frame_of(pose: AvatarCatalog.Pose) -> int:
	return catalog.frame_of(pose) if catalog != null else 0


## Every avatar in catalogue order, for the picker.
func available() -> Array[AvatarDef]:
	var list: Array[AvatarDef] = []
	if catalog != null:
		for entry: AvatarDef in catalog.avatars:
			if entry != null:
				list.append(entry)
	return list


## The avatars the local player may pick now.
func unlocked() -> Array[AvatarDef]:
	var list: Array[AvatarDef] = []
	for entry: AvatarDef in available():
		if Progression.is_avatar_unlocked(entry.id):
			list.append(entry)
	return list
