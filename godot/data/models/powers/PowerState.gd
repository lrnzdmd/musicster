class_name PowerState
extends RefCounted

## Authority-only bookkeeping of powers: who can fire what, the effects running on each player,
## the cooldowns and the helps waiting for an answer. Shared by every mode with powers; the match
## owns one and decides the phase and the targets, this class decides the rest.
##
## Cooldowns are keyed by power for a disturbance (every opponent shares it, so two players
## cannot stack the same one) and by "<peer>:<power>" for a help (it is personal).
## An effect on a shielded player (`earmuffs`) is refused when it is an audio one: the shot is
## reported as blocked, the tokens are still spent.

var rules: BaseGameMode
## peer -> tokens. The match's own dictionary: charging here charges the match.
var tokens: Dictionary
## Cooldown key -> seconds left.
var cooldowns: Dictionary = {}
## Target peer -> {power id: seconds left}.
var effects: Dictionary = {}
## "<peer>:<power>" -> true for powers spent under a once-per-turn / once-per-match limit.
var spent: Dictionary = {}
## Peer -> {power id: true}: helps fired and waiting for the player's next answer.
var armed: Dictionary = {}


func _init(mode: BaseGameMode, match_tokens: Dictionary) -> void:
	rules = mode
	tokens = match_tokens


func spec(id: String) -> PowerSpec:
	return rules.power_spec(id)


func cooldown_key(peer: int, id: String) -> String:
	return PowerState.key_for(rules, peer, id)


## The cooldown key, for clients too: they get the cooldown dictionary and look themselves up.
static func key_for(mode: BaseGameMode, peer: int, id: String) -> String:
	var power: PowerSpec = mode.power_spec(id)
	return "%d:%s" % [peer, id] if power != null and power.is_help() else id


func cooldown_left(peer: int, id: String) -> float:
	return float(cooldowns.get(cooldown_key(peer, id), 0.0))


## Everything the power itself decides: offered by the mode, affordable, recharged, not spent.
## The match checks the phase and who may fire at whom. `price` is what firing costs right now
## when the match prices it (MusicQuiz scales a disturbance with its targets), -1 for the
## mode's plain cost.
func can_fire(peer: int, id: String, price: int = -1) -> bool:
	var power: PowerSpec = spec(id)
	if power == null:
		return false
	if int(tokens.get(peer, 0)) < _price(id, price):
		return false
	if cooldown_left(peer, id) > 0.0:
		return false
	return not spent.has("%d:%s" % [peer, id])


## Charges `peer` (`price`, as in `can_fire`) and applies `id` to each of `targets`. Returns {}
## when refused, otherwise {"targets": hit peers, "blocked": shielded peers, "price": tokens
## spent}. Instant powers (no duration) leave no effect behind; the match applies what they do.
func fire(peer: int, id: String, targets: Array, price: int = -1) -> Dictionary:
	if not can_fire(peer, id, price):
		return {}
	var power: PowerSpec = spec(id)
	var spent_tokens: int = _price(id, price)
	tokens[peer] = int(tokens.get(peer, 0)) - spent_tokens
	if power.cooldown > 0.0:
		cooldowns[cooldown_key(peer, id)] = power.cooldown
	if power.limit != PowerSpec.Limit.NONE:
		spent["%d:%s" % [peer, id]] = power.limit
	if power.armed:
		arm(peer, id)
	var hit: Array[int] = []
	var blocked: Array[int] = []
	for target: int in targets:
		if power.audio and is_shielded(target):
			blocked.append(target)
			continue
		hit.append(target)
		if power.seconds > 0.0:
			effects_on(target)[id] = power.seconds
	return {"targets": hit, "blocked": blocked, "price": spent_tokens}


## The price the match gave, or the mode's plain cost of `id`.
func _price(id: String, price: int) -> int:
	return price if price >= 0 else rules.power_cost(id)


## The effects running on `target`, created on first use.
func effects_on(target: int) -> Dictionary:
	if not effects.has(target):
		effects[target] = {}
	return effects[target]


func has_effect(target: int, id: String) -> bool:
	return effects.has(target) and (effects[target] as Dictionary).has(id)


func is_shielded(target: int) -> bool:
	return has_effect(target, PowerCatalog.EARMUFFS)


func arm(peer: int, id: String) -> void:
	if not armed.has(peer):
		armed[peer] = {}
	armed[peer][id] = true


func is_armed(peer: int, id: String) -> bool:
	return armed.has(peer) and (armed[peer] as Dictionary).has(id)


## True (and forgets it) when `peer` had `id` armed: called when the answer arrives.
func consume_armed(peer: int, id: String) -> bool:
	if not is_armed(peer, id):
		return false
	(armed[peer] as Dictionary).erase(id)
	return true


## Advances effects and cooldowns. Returns the effects that ran out, as
## [{"target": peer, "power": id}].
func tick(delta: float) -> Array[Dictionary]:
	var expired: Array[Dictionary] = []
	for target: int in effects.keys():
		var running: Dictionary = effects[target]
		for id: String in running.keys():
			running[id] = float(running[id]) - delta
			if running[id] <= 0.0:
				running.erase(id)
				expired.append({"target": target, "power": id})
	for key: String in cooldowns.keys():
		cooldowns[key] = maxf(0.0, float(cooldowns[key]) - delta)
	return expired


## A new question on the same turn: the disturbances stop (they were about the old track);
## helps a player bought for themselves (a shield) keep running, and so does the rest.
func clear_effects() -> void:
	for target: int in effects:
		var running: Dictionary = effects[target]
		for id: String in running.keys():
			if not spec(id).is_help():
				running.erase(id)


## A new turn: effects, cooldowns, armed helps and per-turn limits start over.
func reset_turn() -> void:
	effects.clear()
	cooldowns.clear()
	armed.clear()
	for key: String in spent.keys():
		if spent[key] == PowerSpec.Limit.ONCE_PER_TURN:
			spent.erase(key)


## A new match.
func reset_match() -> void:
	reset_turn()
	spent.clear()


## Cooldowns as the power bar of `peer` reads them: power id -> seconds left.
func cooldowns_for(peer: int) -> Dictionary:
	var result: Dictionary = {}
	for id: String in rules.available_powers():
		var left: float = cooldown_left(peer, id)
		if left > 0.0:
			result[id] = left
	return result


## The wrong options `fifty_fifty` takes away: half of them, rounded down, picked at random.
static func fifty_fifty_drop(option_count: int, correct: int) -> Array[int]:
	var wrong: Array[int] = []
	for index: int in option_count:
		if index != correct:
			wrong.append(index)
	wrong.shuffle()
	var dropped: Array[int] = []
	dropped.assign(wrong.slice(0, wrong.size() / 2))
	dropped.sort()
	return dropped


## The decade `decade_hint` tells: 1987 -> 1980.
static func decade_of(year: int) -> int:
	return (year / 10) * 10


## Powers `peer` has already spent under a limit (the bar shows them used up).
func spent_for(peer: int) -> Array[String]:
	var result: Array[String] = []
	for id: String in rules.available_powers():
		if spent.has("%d:%s" % [peer, id]):
			result.append(id)
	return result
