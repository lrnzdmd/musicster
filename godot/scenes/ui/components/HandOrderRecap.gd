@tool
class_name HandOrderRecap
extends VBoxContainer

## The *Ordina la Mano* reveal table: the right order of the hand on top, then how every player
## ordered it, each card marked with the `VerdictMark` tick or cross. Everybody is dealt the same
## hand, so a letter is the same song on every line and a glance shows who got what wrong. The
## node tree lives in `HandOrderRecap.tscn`; this script only fills it from the host's result.
## Inert in the editor.

## Up to this many cards a line is short enough for two columns.
const TWO_COLUMN_MAX_CARDS: int = 5

@onready var _solution: HandOrderRow = %SolutionRow
@onready var _grid: GridContainer = %Grid


## `result` is `HandSortMatch.resolve()`'s: `results` (peer -> `{order, cards, right, points,
## perfect}`). `names` maps a peer to its name; the local player's line comes first.
func show_orders(result: Dictionary, names: Dictionary, local_peer: int) -> void:
	if Engine.is_editor_hint():
		return
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	var results: Dictionary = result.get("results", {})
	if results.is_empty():
		visible = false
		return
	var peers: Array = results.keys()
	peers.sort_custom(func(a: Variant, b: Variant) -> bool: return int(a) == local_peer and int(b) != local_peer)
	var hand_size: int = (results[peers[0]]["cards"] as Array).size()
	_grid.columns = 2 if hand_size <= TWO_COLUMN_MAX_CARDS else 1
	_solution.setup(tr("HS_RECAP_SOLUTION"), solution_entries(results[peers[0]]), "", false)
	for peer: Variant in peers:
		var line: Dictionary = results[peer]
		var row: HandOrderRow = HandOrderRow.create()
		_grid.add_child(row)
		var points: String = tr("HS_SEAT_PERFECT") % int(line["points"]) if line["perfect"] else "+%d" % int(line["points"])
		row.setup(str(names.get(peer, peer)), order_entries(line), points, int(peer) == local_peer)
	visible = true


## The cards of one player's line, in the order they handed in, each marked right or wrong.
static func order_entries(line: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var order: Array = line["order"]
	var cards: Array = line["cards"]
	var right: Array = line["right"]
	for place: int in cards.size():
		var kind: VerdictMark.Kind = VerdictMark.Kind.RIGHT if place < right.size() and right[place] else VerdictMark.Kind.WRONG
		entries.append({"index": int(order[place]), "card": Card.from_dict(cards[place]), "kind": kind})
	return entries


## The same cards in the right order (oldest first, equal years by their place in the hand), unmarked.
static func solution_entries(line: Dictionary) -> Array[Dictionary]:
	var entries: Array[Dictionary] = order_entries(line)
	for entry: Dictionary in entries:
		entry["kind"] = VerdictMark.Kind.NONE
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var year_a: int = (a["card"] as Card).year
		var year_b: int = (b["card"] as Card).year
		return int(a["index"]) < int(b["index"]) if year_a == year_b else year_a < year_b
	)
	return entries
