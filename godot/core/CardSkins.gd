extends Node

## The card skins (`CardSkinCatalog`, `data/card_skins/catalog.tres`): which look this player's cards
## wear, and which look another player's cards wear. The UI theme does not choose it.
##
## - The **local** skin (Settings, `SettingsManager.card_skin`) paints every card that belongs to
##   nobody in particular: the face-down deck, the card being listened to, the options of a quiz,
##   the deck screens. `CardUI` asks `local_look()` when it has no `card_look` of its own.
## - A **player's** skin travels in the roster (`NetworkManager.players[id].card_skin`, checked by
##   the host on join): a timeline wears the skin of its owner (`look_for_peer`). It is cosmetic
##   only, so it carries nothing about the cards.

## The local skin changed: cards that wear it repaint.
signal skin_changed(skin_id: StringName)

const CATALOG_PATH: String = "res://data/card_skins/catalog.tres"

var catalog: CardSkinCatalog = null
var local_skin: StringName = &""


func _ready() -> void:
	catalog = load(CATALOG_PATH) as CardSkinCatalog
	var fallback: CardSkin = catalog.default_skin() if catalog != null else null
	local_skin = fallback.id if fallback != null else &""


## Chooses this player's skin; an unknown or empty id is the default. Repaints only on a change,
## at once, and in a room tells the others (`NetworkManager.share_card_skin`), so the timeline they
## see of this player changes too.
func set_local(skin_id: StringName) -> void:
	var resolved: StringName = resolve(skin_id)
	if resolved == local_skin:
		return
	local_skin = resolved
	skin_changed.emit(resolved)
	NetworkManager.share_card_skin(resolved)


## `skin_id` if the catalog has it, otherwise the default's id (what the host stores for a peer).
func resolve(skin_id: StringName) -> StringName:
	var found: CardSkin = catalog.skin(skin_id) if catalog != null else null
	return found.id if found != null else &""


func local_look() -> CardLook:
	return look_of(local_skin)


func look_of(skin_id: StringName) -> CardLook:
	var found: CardSkin = catalog.skin(skin_id) if catalog != null else null
	return found.look if found != null else null


## The look of `peer_id`'s cards: their skin from the roster, the local one for a peer the roster
## does not name (offline, a seat that left).
func look_for_peer(peer_id: int) -> CardLook:
	var entry: Variant = NetworkManager.players.get(peer_id)
	if entry is Dictionary and entry.has("card_skin"):
		return look_of(StringName(str(entry.card_skin)))
	return local_look()


## Every skin in catalogue order, for the Settings picker.
func available() -> Array[CardSkin]:
	var list: Array[CardSkin] = []
	if catalog != null:
		for entry: CardSkin in catalog.skins:
			if entry != null:
				list.append(entry)
	return list
