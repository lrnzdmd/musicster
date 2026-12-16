class_name HandSortMatch
extends RefCounted

## Authority-only state of *Ordina la Mano*: the private hands, the orders handed in and the
## scores. Independent of audio, UI and RPC transport; the scene runs the clock.

const SORTING: String = "SORTING"
const REVEAL: String = "REVEAL"

var rules: HandSortGameMode
var peers: Array = []
var scores: Dictionary = {}
var hand_number: int = 0
## peer -> Array[Card], dealt by the host. Everybody is dealt the same hand (so the reveal can
## compare how each player ordered it); a client only ever receives its URLs, never a tag.
var hands: Dictionary = {}
## peer -> the order handed in (hand indices, oldest first).
var orders: Dictionary = {}
var phase: String = "IDLE"

func setup(mode: HandSortGameMode, roster: Array) -> void:
	rules = mode
	peers = roster.duplicate()
	scores.clear()
	for peer: int in peers:
		scores[peer] = 0
	hand_number = 0
	phase = "IDLE"

## A new hand, the same for everybody, drawn from `draw` (which must hold hand_size cards).
func deal(draw: Callable) -> void:
	hand_number += 1
	hands.clear()
	orders.clear()
	var hand: Array[Card] = []
	for index: int in rules.hand_size:
		hand.append(draw.call() as Card)
	for peer: int in peers:
		hands[peer] = hand
	phase = SORTING

## The URLs of `peer`'s hand, in hand order: all a client may know before the reveal.
func hand_urls(peer: int) -> Array[String]:
	var urls: Array[String] = []
	for card: Card in hands.get(peer, []):
		urls.append(card.url)
	return urls

func submit(peer: int, order: Array, expected_hand: int) -> bool:
	if phase != SORTING or expected_hand != hand_number or not peers.has(peer) or orders.has(peer):
		return false
	if not rules.is_valid_order(order):
		return false
	orders[peer] = order.duplicate()
	return true

func all_submitted() -> bool:
	for peer: int in peers:
		if not orders.has(peer):
			return false
	return true

## Scores every hand. A player who handed nothing in scores their hand as dealt.
func resolve() -> Dictionary:
	if phase != SORTING:
		return {}
	phase = REVEAL
	var results: Dictionary = {}
	for peer: int in peers:
		var hand: Array[Card] = hands[peer]
		var order: Array = orders.get(peer, range(hand.size()))
		var scored: Dictionary = rules.points_for(order, hand)
		scores[peer] += int(scored["points"])
		var cards: Array[Dictionary] = []
		for index: Variant in order:
			cards.append(hand[int(index)].to_dict())
		scored["cards"] = cards
		scored["order"] = order.duplicate()
		results[peer] = scored
	return {"hand": hand_number, "results": results, "scores": scores.duplicate(), "over": is_over()}

func is_over() -> bool:
	return hand_number >= rules.timeline_length

func remove_peer(peer: int) -> void:
	peers.erase(peer)
	orders.erase(peer)
