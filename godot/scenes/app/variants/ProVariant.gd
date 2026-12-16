class_name ProVariant
extends ClassicVariant

## *Musicster PRO* on the Classic table (Hitster's PRO rules, docs/GAME_AUDIT.md §4.2): a right
## placement is kept only when the active player also named title and artist, through the naming
## dialog before the reveal (`NamingController`). Bets work as in Classic: they steal only a wrong
## placement, so a right card left unnamed is simply discarded. Naming earns no tokens
## (`ProGameMode`).


func naming_required() -> bool:
	return true


func keeps_card(placed_right: bool, named: Dictionary) -> bool:
	return placed_right and named_enough(named)


## What the claim must get right to keep the card: title and artist.
func named_enough(named: Dictionary) -> bool:
	return bool(named.get("title", false)) and bool(named.get("artist", false))


## A right card left unnamed says so on every peer: at the verdict they all know the year and the
## slot, so each can tell a discarded right card from a wrong one.
func decorate_verdict(banner: Array, card: Dictionary) -> Array:
	if scene.verdict_is_valid or scene.submitted_placement_slot < 0:
		return banner
	var board: Array = scene.peer_timelines.get(scene.active_peer_id, [])
	if not GameRules.is_placement_valid(board, int(card.get("year", 0)), scene.submitted_placement_slot):
		return banner
	var mine: bool = scene.active_peer_id == scene._local_peer_id()
	var title: String = scene.tr("PB_UNNAMED_ME") if mine else scene.tr("PB_UNNAMED") % scene.last_turn_name.to_upper()
	return [title, str(banner[1]) + scene.tr(unnamed_note_key())]


## The verdict's note for a discarded right card.
func unnamed_note_key() -> String:
	return "PB_UNNAMED_SUB"
