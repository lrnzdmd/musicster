class_name RankIncome
extends RefCounted

## The catch-up income of a round (playtest 2026-10-19): the further behind a player is, the more
## tokens the round gives them. The last player gets `most`, the leader `least`, the places in
## between a straight line between the two. With four players, `most` 10 and `least` 2 that is
## 10 / 7 / 5 / 2. Players with the same score share the same place (the average of the places
## they span), so a tie is never a lottery. Pure: the modes decide when a round ends and what the
## amount means (`BaseGameMode.round_income`).


## Tokens per peer of `peers`, from their `scores` (a missing score counts as 0).
static func amounts(scores: Dictionary, peers: Array, most: int, least: int) -> Dictionary:
	var result: Dictionary = {}
	var count: int = peers.size()
	if count == 0:
		return result
	var order: Array = peers.duplicate()
	order.sort_custom(func(a: Variant, b: Variant) -> bool: return _score(scores, a) > _score(scores, b))
	var first: int = 0
	while first < count:
		var last: int = first
		while last + 1 < count and _score(scores, order[last + 1]) == _score(scores, order[first]):
			last += 1
		# Place 0 is the leader; tied players share the middle of the places they take.
		var place: float = (first + last) * 0.5
		var share: float = place / float(count - 1) if count > 1 else 0.5
		var amount: int = roundi(lerpf(float(least), float(most), share))
		for index: int in range(first, last + 1):
			result[order[index]] = amount
		first = last + 1
	return result


static func _score(scores: Dictionary, peer: Variant) -> int:
	return int(scores.get(peer, 0))
