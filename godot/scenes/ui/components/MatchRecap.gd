class_name MatchRecap
extends Node

## The songs of a match, for the podium's "Brani della partita" (docs/GAME_AUDIT.md §4.3), and
## the few fun lines under the winner ("più furti", "serie più lunga"...).
##
## A match component like `PauseSync` or `MatchLifecycle`: one node in each mode scene. The mode
## calls `record()` on every peer at the moment a card is revealed there, with the card and who
## got it, so it only ever holds what the peer has already been shown: nothing travels for it and
## nothing is ahead of the reveal. `GameOverPodium` finds it (`find()`), `take()`s what it holds and
## shows it; taking empties it, so a rematch starts a fresh recap.
##
## A mode describes itself through what it records: Classic records thefts and named songs, the
## answer modes who answered and who was right, Intro Flash how much the booker heard. The award
## lines come from those results, so a mode that records no theft simply gets no "più furti".
##
## Every reveal also counts in the per-card stats of this machine (`CardStats`), bots excluded.
## `recorded` tells the table's "ULTIMI BRANI" list (`RecentSongsPanel`) about each reveal as it
## happens, with the same outcome text the podium will show.

## A card was revealed on this peer: who got it, as the podium row will say it.
signal recorded(card: Card, outcome: String, got_it: bool)
## The same reveal with every peer's result (`result()` entries, named): for `ProgressTracker`.
signal revealed(card: Card, results: Array)
## The podium took the recap: the next match starts with no songs.
signal emptied

enum Kind { RIGHT, WRONG, STOLE, NAMED }

const GROUP: StringName = &"match_recap"
## At most this many award lines on the podium.
const MAX_AWARDS: int = 2
## The shortest run of right answers worth an award.
const STREAK_MIN: int = 3
## The fewest named songs worth an award.
const NAMED_MIN: int = 2
## The fewest timed right answers that make an average speed.
const FASTEST_MIN: int = 2
## Names written out in an outcome before "+N".
const NAMES_SHOWN: int = 2

## Reveals in order: {"card": Card, "results": Array[{"peer", "name", "kind", "seconds"}]}.
var entries: Array[Dictionary] = []


func _enter_tree() -> void:
	add_to_group(GROUP)


func _exit_tree() -> void:
	# A match left halfway still played its cards.
	CardStats.shared().flush()


## The recap of the running match, if its scene has one.
static func find(tree: SceneTree) -> MatchRecap:
	if tree == null:
		return null
	return tree.get_first_node_in_group(GROUP) as MatchRecap


## How `peer` did with a card; `seconds` is how long they needed (negative: unknown).
static func result(peer: int, kind: Kind, seconds: float = -1.0) -> Dictionary:
	return {"peer": peer, "kind": kind, "seconds": seconds}


## A revealed card and who got it (`result()` entries; a peer may appear twice, say WRONG and NAMED).
func record(card: Card, results: Array) -> void:
	if card == null:
		return
	var stamped: Array[Dictionary] = []
	for item: Variant in results:
		if not item is Dictionary:
			continue
		var stamp: Dictionary = (item as Dictionary).duplicate()
		stamp["name"] = _name_of(int(stamp.get("peer", 0)))
		stamped.append(stamp)
	entries.append({"card": card, "results": stamped})
	_count(card, stamped)
	recorded.emit(card, outcome_text(stamped), got_it(stamped))
	revealed.emit(card, stamped)


## The usual shape of an answer round: who answered, and who of them was right.
func record_answers(card: Card, answered: Array, right: Array) -> void:
	var results: Array = []
	for peer: Variant in answered:
		results.append(result(int(peer), Kind.RIGHT if right.has(peer) else Kind.WRONG))
	record(card, results)


## A buzzer round: `winner` (0 = nobody) got it after hearing `seconds`, the `wrong` peers missed.
func record_buzzer(card: Card, winner: int, seconds: float, wrong: Array) -> void:
	var results: Array = [result(winner, Kind.RIGHT, seconds)] if winner != 0 else []
	for peer: Variant in wrong:
		results.append(result(int(peer), Kind.WRONG))
	record(card, results)


## Cards only `peer` played (a private hand): `cards` are card dictionaries, `right[i]` whether
## card `i` was right. A missing flag counts as wrong.
func record_own(peer: int, cards: Array, right: Array) -> void:
	for index: int in cards.size():
		var flag: bool = bool(right[index]) if index < right.size() else false
		record(Card.from_dict(cards[index]), [result(peer, Kind.RIGHT if flag else Kind.WRONG)])


## Hands the recap to the podium and starts afresh: {"entries": [{"card", "outcome", "got_it"}],
## "awards": [lines]}.
func take() -> Dictionary:
	var rows: Array[Dictionary] = []
	for entry: Dictionary in entries:
		rows.append({"card": entry["card"], "outcome": outcome_text(entry["results"]), "got_it": got_it(entry["results"])})
	var lines: Array[String] = awards()
	entries.clear()
	CardStats.shared().flush()
	emptied.emit()
	return {"entries": rows, "awards": lines}


## True when somebody got the card (right, or stolen).
static func got_it(results: Array) -> bool:
	for item: Dictionary in results:
		if item["kind"] == Kind.RIGHT or item["kind"] == Kind.STOLE:
			return true
	return false


## "Giulia, Marco +2", "Rubata da Marco", "Nessuno", with " · nominata da Giulia" when named.
func outcome_text(results: Array) -> String:
	var right: Array[String] = _names_with(results, Kind.RIGHT)
	var stole: Array[String] = _names_with(results, Kind.STOLE)
	var named: Array[String] = _names_with(results, Kind.NAMED)
	var text: String
	if not stole.is_empty():
		text = tr("RECAP_STOLEN_BY") % _join_names(stole)
	elif not right.is_empty():
		text = _join_names(right)
	else:
		text = tr("RECAP_NOBODY")
	if not named.is_empty():
		text += " · " + tr("RECAP_NAMED_BY") % _join_names(named)
	return text


## The award lines, best first, from what the mode recorded.
func awards() -> Array[String]:
	var steals: Dictionary = {}
	var named: Dictionary = {}
	var streak: Dictionary = {}
	var best_streak: Dictionary = {}
	var timed: Dictionary = {}
	var names: Dictionary = {}
	for entry: Dictionary in entries:
		for item: Dictionary in entry["results"]:
			var peer: int = int(item["peer"])
			names[peer] = _shown_name(peer, str(item["name"]))
			match item["kind"]:
				Kind.STOLE:
					steals[peer] = int(steals.get(peer, 0)) + 1
				Kind.NAMED:
					named[peer] = int(named.get(peer, 0)) + 1
			if item["kind"] == Kind.RIGHT or item["kind"] == Kind.STOLE:
				streak[peer] = int(streak.get(peer, 0)) + 1
				best_streak[peer] = maxi(int(best_streak.get(peer, 0)), int(streak[peer]))
				if float(item.get("seconds", -1.0)) >= 0.0:
					var sum: Array = timed.get(peer, [0.0, 0])
					timed[peer] = [float(sum[0]) + float(item["seconds"]), int(sum[1]) + 1]
			elif item["kind"] == Kind.WRONG:
				streak[peer] = 0
	var lines: Array[String] = []
	_add_most(lines, steals, 1, names, "RECAP_AWARD_STEALS")
	_add_most(lines, best_streak, STREAK_MIN, names, "RECAP_AWARD_STREAK")
	_add_most(lines, named, NAMED_MIN, names, "RECAP_AWARD_NAMED")
	_add_fastest(lines, timed, names)
	return lines.slice(0, MAX_AWARDS)


func _add_most(lines: Array[String], counts: Dictionary, minimum: int, names: Dictionary, key: String) -> void:
	var best: int = 0
	for peer: int in counts:
		best = maxi(best, int(counts[peer]))
	if best < minimum:
		return
	var top: Array[String] = []
	for peer: int in counts:
		if int(counts[peer]) == best:
			top.append(str(names.get(peer, "?")))
	lines.append(tr(key) % [", ".join(top), best])


func _add_fastest(lines: Array[String], timed: Dictionary, names: Dictionary) -> void:
	var best_peer: int = -1
	var best_average: float = INF
	for peer: int in timed:
		var sum: Array = timed[peer]
		if int(sum[1]) < FASTEST_MIN:
			continue
		var average: float = float(sum[0]) / float(sum[1])
		if average < best_average:
			best_average = average
			best_peer = peer
	if best_peer >= 0:
		lines.append(tr("RECAP_AWARD_FASTEST") % [str(names.get(best_peer, "?")), best_average])


## One reveal in the per-card stats: every human answer is a try, a right or stolen one a hit.
func _count(card: Card, results: Array[Dictionary]) -> void:
	var tries: int = 0
	var right: int = 0
	for item: Dictionary in results:
		if item["kind"] == Kind.NAMED or _is_bot(int(item["peer"])):
			continue
		tries += 1
		if item["kind"] != Kind.WRONG:
			right += 1
	CardStats.shared().record(card.song_key, tries, right)


func _names_with(results: Array, kind: Kind) -> Array[String]:
	var found: Array[String] = []
	for item: Dictionary in results:
		var shown: String = _shown_name(int(item["peer"]), str(item["name"]))
		if item["kind"] == kind and not found.has(shown):
			found.append(shown)
	return found


func _join_names(names: Array[String]) -> String:
	var shown: String = ", ".join(names.slice(0, NAMES_SHOWN))
	if names.size() > NAMES_SHOWN:
		shown += " " + tr("RECAP_MORE") % (names.size() - NAMES_SHOWN)
	return shown


## The local player reads "Giulia (TU)", as on the podium rows.
func _shown_name(peer: int, recorded: String) -> String:
	return recorded + tr("GOP_YOU") if peer == _local_peer() else recorded


func _local_peer() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1


func _name_of(peer: int) -> String:
	return str((NetworkManager.players.get(peer, {}) as Dictionary).get("name", tr("SP_PLAYER_DEFAULT")))


func _is_bot(peer: int) -> bool:
	return bool((NetworkManager.players.get(peer, {}) as Dictionary).get("is_bot", false))
