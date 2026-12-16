class_name MusicQuizMatch
extends RefCounted

## Authority-only turn state, independent of audio, UI and RPC transport.
##
## The guessing clock is the scene's (`shared` below, the seconds left for everybody); powers
## move a single guesser's clock with `time_bonus` (negative after a *Furto di Tempo*, positive
## after a *Bis*), so a guesser is out once `shared + time_bonus` runs out.
const PROPOSING: String = "PROPOSING"
const GUESSING: String = "GUESSING"
const REVEAL: String = "REVEAL_MUSICQUIZ"

var rules: MusicQuizGameMode
var peers: Array = []
var scores: Dictionary = {}
var tokens: Dictionary = {}
var phase: String = "IDLE"
var active_peer: int = 0
var turn: int = 0
## The chooser's seat in `peers`. Kept, not derived from `turn`: after a leaver the turn number
## would skip a seat or give one two turns in a row (`remove_peer` moves it back instead).
var seat_index: int = -1
var options: Array[Card] = []
var chosen_index: int = -1
var guesses: Dictionary = {}
var winners: Array[int] = []
## Who can fire what, what is running on whom and what is recharging (see PowerState).
var powers: PowerState
## peer -> seconds added to that guesser's clock this turn.
var time_bonus: Dictionary = {}
## Guessers who answered inside the first half of the guessing time, by the host's own clock
## (`MusicQuizGameMode.is_fast_answer`): never a client's word.
var fast_peers: Array[int] = []

func setup(mode: MusicQuizGameMode, roster: Array) -> void:
	rules = mode
	peers = roster.duplicate()
	scores.clear()
	tokens.clear()
	powers = PowerState.new(mode, tokens)
	for peer: int in peers:
		scores[peer] = 0
		tokens[peer] = mode.starting_tokens
	phase = "IDLE"
	turn = 0
	seat_index = -1
	winners.clear()

func start_turn(cards: Array[Card]) -> void:
	turn += 1
	seat_index = (seat_index + 1) % peers.size()
	active_peer = peers[seat_index]
	options = cards.duplicate()
	chosen_index = -1
	guesses.clear()
	time_bonus.clear()
	fast_peers.clear()
	powers.reset_turn()
	phase = PROPOSING

func choose(peer: int, index: int, expected_turn: int) -> bool:
	if phase != PROPOSING or expected_turn != turn or peer != active_peer:
		return false
	if index < 0 or index >= options.size():
		return false
	chosen_index = index
	phase = GUESSING
	return true

## Seconds `peer` still has to answer, given the seconds left for everybody.
func time_left(peer: int, shared: float) -> float:
	return shared + float(time_bonus.get(peer, 0.0))

## True while `peer` can still answer this turn.
func is_guessing(peer: int, shared: float = INF) -> bool:
	return phase == GUESSING and peer != active_peer and peers.has(peer) and not guesses.has(peer) and time_left(peer, shared) > 0.0

func submit_guess(peer: int, index: int, expected_turn: int, shared: float = INF) -> bool:
	if expected_turn != turn or not is_guessing(peer, shared):
		return false
	if index < 0 or index >= options.size():
		return false
	guesses[peer] = index
	if rules.is_fast_answer(shared):
		fast_peers.append(peer)
	return true

## Every guesser answered, or ran out of their own time.
func all_answered(shared: float = INF) -> bool:
	for peer: int in peers:
		if is_guessing(peer, shared):
			return false
	return true

## Who `id` would land on if `peer` fired it now: a disturbance hits every other guesser still
## answering, a help the firer, who must still be answering.
func power_targets(peer: int, id: String, shared: float) -> Array[int]:
	var targets: Array[int] = []
	var spec: PowerSpec = rules.power_spec(id)
	if spec == null:
		return targets
	if spec.is_help():
		if is_guessing(peer, shared):
			targets.append(peer)
		return targets
	for other: int in peers:
		if other != peer and is_guessing(other, shared):
			targets.append(other)
	return targets

func can_fire(peer: int, id: String, expected_turn: int, shared: float) -> bool:
	if phase != GUESSING or expected_turn != turn or not peers.has(peer):
		return false
	var targets: Array[int] = power_targets(peer, id, shared)
	return not targets.is_empty() and powers.can_fire(peer, id, rules.power_price(id, targets.size()))

## Fires a power. Returns {} when refused, otherwise "power", "peer", "targets", "blocked",
## "price" (PowerState.fire), "time_bonus" (every guesser's clock change so far), "restart" for
## *Bis* and "secret" for what only the firer may learn (dropped options, the decade).
func fire_power(peer: int, id: String, expected_turn: int, shared: float) -> Dictionary:
	if not can_fire(peer, id, expected_turn, shared):
		return {}
	var targets: Array[int] = power_targets(peer, id, shared)
	var result: Dictionary = powers.fire(peer, id, targets, rules.power_price(id, targets.size()))
	result.merge({"power": id, "peer": peer, "secret": {}})
	var spec: PowerSpec = rules.power_spec(id)
	match id:
		PowerCatalog.TIME_STEAL:
			for target: int in result["targets"]:
				var personal: float = time_left(target, shared)
				if personal > PowerCatalog.TIME_STEAL_FLOOR:
					time_bonus[target] = float(time_bonus.get(target, 0.0)) - minf(spec.amount, personal - PowerCatalog.TIME_STEAL_FLOOR)
		PowerCatalog.ENCORE:
			time_bonus[peer] = float(time_bonus.get(peer, 0.0)) + spec.amount
			result["restart"] = true
		PowerCatalog.FIFTY_FIFTY:
			result["secret"] = {"dropped": PowerState.fifty_fifty_drop(options.size(), chosen_index)}
		PowerCatalog.DECADE_HINT:
			result["secret"] = {"decade": PowerState.decade_of(options[chosen_index].year)}
	result["time_bonus"] = time_bonus.duplicate()
	return result

## Runs the effects down; returns the ones that ran out ([{"target", "power"}]).
func tick(delta: float) -> Array[Dictionary]:
	if phase != GUESSING:
		return []
	return powers.tick(delta)

func resolve() -> Dictionary:
	if phase != GUESSING:
		return {}
	phase = REVEAL
	var result: Dictionary = rules.resolve_musicquiz_guesses(active_peer, chosen_index, options.size(), guesses, peers, fast_peers)
	var awarded: Dictionary = result["points_awarded"]
	var right: Array = result["correct_guessers"]
	# *Raddoppio*: a right answer counts double, anything else (a wrong answer paid by the
	# all-or-none rule included) costs what a right one is worth this turn.
	var doubled: Array[int] = []
	for peer: int in peers:
		if not powers.consume_armed(peer, PowerCatalog.DOUBLE_DOWN):
			continue
		doubled.append(peer)
		awarded[peer] = int(awarded.get(peer, 0)) * 2 if right.has(peer) else -rules.right_answer_points(peers.size() - 1)
	for peer: int in awarded:
		scores[peer] += awarded[peer]
	var earned: Dictionary = rules.tokens_earned(active_peer, result)
	for peer: int in earned:
		tokens[peer] = mini(int(tokens.get(peer, 0)) + int(earned[peer]), rules.max_tokens)
	# Every player has chosen once: the round income, by place after this turn's points.
	var round_income: Dictionary = rules.round_income(scores, peers) if not peers.is_empty() and seat_index == peers.size() - 1 else {}
	for peer: int in round_income:
		tokens[peer] = mini(int(tokens.get(peer, 0)) + int(round_income[peer]), rules.max_tokens)
	winners.clear()
	for peer: int in peers:
		if scores[peer] >= rules.timeline_length:
			winners.append(peer)
	result.merge({
		"chosen_card": options[chosen_index].to_dict(),
		"guesses": guesses.duplicate(),
		"scores": scores.duplicate(),
		"tokens": tokens.duplicate(),
		"tokens_earned": earned,
		"round_income": round_income,
		"doubled": doubled,
		"active_peer": active_peer,
		"turn": turn,
		"winners": winners.duplicate(),
	})
	return result

## A player left: out of the rotation, their guess dropped. A seat before (or at) the chooser's
## moves the chooser's seat back one, so the next turn goes to the seat after the leaver's.
func remove_peer(peer: int) -> void:
	var index: int = peers.find(peer)
	if index < 0:
		return
	peers.erase(peer)
	guesses.erase(peer)
	if index <= seat_index:
		seat_index -= 1

## Candidate metadata is public by design. URLs remain unassociated with options
## until reveal, and neither the chosen index nor guesses are projected here.
func public_options() -> Array[Dictionary]:
	var projected: Array[Dictionary] = []
	for card: Card in options:
		projected.append({"title": card.title, "artist": card.artist, "year": card.year, "artUrl": card.art_url})
	return projected
