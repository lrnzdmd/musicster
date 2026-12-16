class_name AnswerRoundMatch
extends RefCounted

## Authority-only state of an answer-round match (Bersaglio, Re della Decade, Prima o Dopo):
## rounds, the hidden answers of the round, scores, streaks and the tie-break distances.
## Independent of audio, UI and RPC transport; the scene runs the clock.

## Prima o Dopo only: the first track plays, answers are not taken yet.
const PLAY_FIRST: String = "PLAY_FIRST"
## Answers are taken (for Prima o Dopo: from the second track on).
const ANSWER: String = "ANSWER"
const REVEAL: String = "REVEAL"

var rules: AnswerRoundGameMode
var peers: Array = []
var scores: Dictionary = {}
## peer -> right answers in a row.
var streaks: Dictionary = {}
## peer -> total distance of the answers (Bersaglio's tie-break).
var distances: Dictionary = {}
var round_number: int = 0
var cards: Array[Card] = []
## peer -> answer of the current round. Never sent before the reveal.
var answers: Dictionary = {}
var phase: String = "IDLE"

func setup(mode: AnswerRoundGameMode, roster: Array) -> void:
	rules = mode
	peers = roster.duplicate()
	scores.clear()
	streaks.clear()
	distances.clear()
	for peer: int in peers:
		scores[peer] = 0
		streaks[peer] = 0
		distances[peer] = 0
	round_number = 0
	phase = "IDLE"

func start_round(dealt: Array[Card]) -> void:
	round_number += 1
	cards = dealt.duplicate()
	answers.clear()
	phase = PLAY_FIRST if rules.cards_per_round() > 1 else ANSWER

## Prima o Dopo: the second track starts and answers open.
func open_answers() -> void:
	if phase == PLAY_FIRST:
		phase = ANSWER

func submit(peer: int, answer: int, expected_round: int) -> bool:
	if phase != ANSWER or expected_round != round_number or not peers.has(peer) or answers.has(peer):
		return false
	if not rules.is_valid_answer(answer):
		return false
	answers[peer] = answer
	return true

func all_answered() -> bool:
	for peer: int in peers:
		if not answers.has(peer):
			return false
	return true

## Scores the round. A missing answer scores nothing, breaks the streak and adds a distance
## worse than every answer given this round: otherwise not answering would win the tie-break
## over a wrong answer.
func resolve() -> Dictionary:
	if phase != ANSWER:
		return {}
	phase = REVEAL
	var points: Dictionary = {}
	var right: Array[int] = []
	var farthest: int = 0
	for peer: int in answers:
		farthest = maxi(farthest, rules.distance_for(int(answers[peer]), cards))
	for peer: int in peers:
		if not answers.has(peer):
			streaks[peer] = 0
			if not answers.is_empty():
				distances[peer] += farthest + 1
			continue
		var answer: int = int(answers[peer])
		points[peer] = rules.points_for(answer, cards, int(streaks[peer]))
		scores[peer] += points[peer]
		distances[peer] += rules.distance_for(answer, cards)
		if rules.is_right(answer, cards):
			streaks[peer] += 1
			right.append(peer)
		else:
			streaks[peer] = 0
	var revealed: Array[Dictionary] = []
	for card: Card in cards:
		revealed.append(card.to_dict())
	return {
		"round": round_number,
		"cards": revealed,
		"answers": answers.duplicate(),
		"points": points,
		"right": right,
		"scores": scores.duplicate(),
		"streaks": streaks.duplicate(),
		"over": is_over(),
	}

func is_over() -> bool:
	return round_number >= rules.timeline_length

func remove_peer(peer: int) -> void:
	peers.erase(peer)
	answers.erase(peer)

## Best first: points, then (Bersaglio) the smaller total distance.
func ranking() -> Array[int]:
	var order: Array[int] = []
	order.assign(peers)
	order.sort_custom(func(a: int, b: int) -> bool:
		if scores[a] != scores[b]:
			return scores[a] > scores[b]
		return distances[a] < distances[b]
	)
	return order
