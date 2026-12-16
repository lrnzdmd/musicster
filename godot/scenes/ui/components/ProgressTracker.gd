class_name ProgressTracker
extends Node

## Feeds the achievements from a match (docs/ACHIEVEMENTS_PLAN.md §3.7): a match component, one node
## in each mode scene, next to `MatchRecap`. It turns what `MatchRecap` records at each reveal into
## `Progression.emit()` events for the **local human** only (other peers and bots never count), and
## closes the match when the podium opens. A mode never re-implements this.
##
## Everything it sees is already public: a reveal happens after the verdict, the podium after the
## last one, so no event runs ahead of what this peer was shown.

const GROUP: StringName = &"progress_tracker"

var _recap: MatchRecap = null


func _enter_tree() -> void:
	add_to_group(GROUP)


func _ready() -> void:
	_begin_match()
	_recap = (owner.get_node_or_null("%MatchRecap") if owner != null else null) as MatchRecap
	if _recap == null:
		return
	_recap.revealed.connect(_on_revealed)
	# The podium took the recap: a rematch starts here, in the same scene.
	_recap.emptied.connect(_begin_match)


## The tracker of the running match, if its scene has one.
static func find(tree: SceneTree) -> ProgressTracker:
	if tree == null:
		return null
	return tree.get_first_node_in_group(GROUP) as ProgressTracker


## The podium opened: closes the match for the local player. `ranking` is the podium's list of
## {name, score}, `winner_name` what the mode decided (a tie joins names with ", "). Returns the
## achievements this match unlocked.
func finish(ranking: Array, winner_name: String) -> Array[AchievementDef]:
	var me: String = _local_name()
	var winners: PackedStringArray = winner_name.split(", ", false)
	var result: Dictionary = {"won": winners.has(me), "humans": _humans(ranking)}
	return Progression.end_match(result)


## The Classic verdict, for the facts only it knows about the local player: their time ran out with
## nothing placed (`timed_out`, they were the `active_peer`), and their tokens are at the cap.
func note_verdict(timed_out: bool, active_peer: int, tokens: Dictionary) -> void:
	var me: int = _local_peer()
	if timed_out and active_peer == me:
		Progression.emit(ProgressStats.TIMEOUTS)
	if GameRules.active_mode != null and int(tokens.get(me, 0)) >= GameRules.active_mode.max_tokens:
		Progression.emit(ProgressStats.TOKEN_CAP_REACHED)


## The wallets changed: fewer local tokens than before is a skip or a trade (bets are counted where
## they are placed).
func note_tokens(before: Dictionary, after: Dictionary) -> void:
	var me: int = _local_peer()
	var spent: int = int(before.get(me, 0)) - int(after.get(me, 0))
	if spent > 0:
		Progression.emit(ProgressStats.TOKENS_SPENT, spent)


func _begin_match() -> void:
	var mode: BaseGameMode = GameRules.active_mode
	Progression.begin_match(mode.mode_id() if mode != null else &"")


func _on_revealed(card: Card, results: Array) -> void:
	var me: int = _local_peer()
	if _is_bot(me):
		return
	var payload: Dictionary = {"year": card.year, "humans": _humans([]), "mode_id": _mode_id()}
	for item: Dictionary in results:
		if int(item.get("peer", 0)) != me:
			continue
		var seconds: float = float(item.get("seconds", -1.0))
		var timed: Dictionary = payload.merged({"seconds": seconds})
		match item["kind"]:
			MatchRecap.Kind.RIGHT:
				Progression.emit(ProgressStats.CARDS_RIGHT, 1, timed)
			MatchRecap.Kind.WRONG:
				Progression.emit(ProgressStats.CARDS_WRONG, 1, timed)
			MatchRecap.Kind.STOLE:
				Progression.emit(ProgressStats.STEALS, 1, timed)
				Progression.emit(ProgressStats.CARDS_RIGHT, 1, timed)
			MatchRecap.Kind.NAMED:
				Progression.emit(ProgressStats.SONGS_NAMED, 1, timed)


func _mode_id() -> StringName:
	return GameRules.active_mode.mode_id() if GameRules.active_mode != null else &""


func _local_peer() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1


func _is_bot(peer: int) -> bool:
	return bool((NetworkManager.players.get(peer, {}) as Dictionary).get("is_bot", false))


func _local_name() -> String:
	return str((NetworkManager.players.get(_local_peer(), {}) as Dictionary).get("name", ""))


## People at the table: the roster's humans (or the podium's rows when the roster is empty).
func _humans(ranking: Array) -> int:
	var humans: int = 0
	for peer: Variant in NetworkManager.players:
		if not bool((NetworkManager.players[peer] as Dictionary).get("is_bot", false)):
			humans += 1
	return humans if humans > 0 else maxi(ranking.size(), 1)
