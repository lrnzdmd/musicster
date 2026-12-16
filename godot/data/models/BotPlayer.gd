class_name BotPlayer
extends RefCounted

## Represents a virtual bot player, its difficulty profile, decision bags, and AI logic.

const DEFAULT_NAMES: Array[String] = [
	"Lucas",
	"Mostaccianos Man",
	"Frankie",
	"Gerri",
	"Palomo Omo Donna Over 60",
	"Synthwave",
	"Dr. Ganjaweed",
	"Ciuccellona",
	"Picceleo",
	"Pappo De Capodannis",
	"Soshito Nakakata",
	"Gennaro",
	"Maya",
	"Lancillotto",
	"Turbo"
]

var peer_id: int = 2
var name: String = "Bot"
var difficulty: BotDifficultyProfile.DifficultyLevel = BotDifficultyProfile.DifficultyLevel.MEDIO
var profile: BotDifficultyProfile = null
var placement_bag: Array[bool] = []
var challenge_bag: Array[bool] = []
var naming_bag: Array[bool] = []
var musicquiz_bag: Array[bool] = []

## Proposal strategy stays random; guessing uses a separate balanced knowledge bag.
func decide_musicquiz_proposal(proposed_count: int) -> int:
	return randi_range(0, proposed_count - 1) if proposed_count > 0 else -1

## This is a server-side simulation of recognition, never sent to bot clients.
func decide_musicquiz_guess(chosen_index: int, proposed_count: int) -> int:
	if proposed_count < 2 or chosen_index < 0 or chosen_index >= proposed_count:
		return -1
	if musicquiz_bag.is_empty():
		_refill_bag(musicquiz_bag, profile.placement_accuracy, profile.decision_bag_size)
	if musicquiz_bag.pop_front():
		return chosen_index
	var wrong_index: int = randi_range(0, proposed_count - 2)
	return wrong_index + 1 if wrong_index >= chosen_index else wrong_index

## Picks a random bot name not present in excluded_names.
static func get_random_name(excluded_names: Array = []) -> String:
	var available: Array[String] = []
	for n in DEFAULT_NAMES:
		if not excluded_names.has(n):
			available.append(n)
	if available.is_empty():
		return DEFAULT_NAMES.pick_random() if not DEFAULT_NAMES.is_empty() else "Bot"
	return available.pick_random()

## Initializes the bot player properties and refills its decision bags.
func setup(p_id: int, p_name: String, p_difficulty: BotDifficultyProfile.DifficultyLevel) -> void:
	peer_id = p_id
	name = p_name
	difficulty = p_difficulty
	profile = BotDifficultyProfile.create_profile(p_difficulty)
	_refill_all_bags()

## Refills a decision bag with round(size * true_ratio) trues and the rest falses, then shuffles.
func _refill_bag(bag: Array[bool], true_ratio: float, size: int) -> void:
	bag.clear()
	var true_count: int = clampi(roundi(float(size) * true_ratio), 0, size)
	for _i in range(true_count):
		bag.append(true)
	for _i in range(size - true_count):
		bag.append(false)
	bag.shuffle()

## Refills all decision bags according to current profile settings.
func _refill_all_bags() -> void:
	if profile == null:
		profile = BotDifficultyProfile.create_profile(difficulty)
	var bag_size: int = profile.decision_bag_size
	_refill_bag(placement_bag, profile.placement_accuracy, bag_size)
	_refill_bag(challenge_bag, profile.challenge_aggressiveness, bag_size)
	_refill_bag(naming_bag, profile.naming_knowledge, bag_size)

## Draws the next placement decision from the bag (refilling when depleted).
func pull_placement_decision() -> bool:
	if placement_bag.is_empty():
		if profile == null:
			profile = BotDifficultyProfile.create_profile(difficulty)
		_refill_bag(placement_bag, profile.placement_accuracy, profile.decision_bag_size)
	if placement_bag.is_empty():
		return true
	return placement_bag.pop_front()

## Draws the next challenge decision from the bag (refilling when depleted).
func pull_challenge_decision() -> bool:
	if challenge_bag.is_empty():
		if profile == null:
			profile = BotDifficultyProfile.create_profile(difficulty)
		_refill_bag(challenge_bag, profile.challenge_aggressiveness, profile.decision_bag_size)
	if challenge_bag.is_empty():
		return false
	return challenge_bag.pop_front()

## Draws the next naming bonus decision from the bag (refilling when depleted).
func pull_naming_decision() -> bool:
	if naming_bag.is_empty():
		if profile == null:
			profile = BotDifficultyProfile.create_profile(difficulty)
		_refill_bag(naming_bag, profile.naming_knowledge, profile.decision_bag_size)
	if naming_bag.is_empty():
		return false
	return naming_bag.pop_front()

## Calculates target insertion slot index on the timeline, simulating human-like proximity error.
func calculate_placement_slot(timeline: Array, card_year: int) -> int:
	var valid_idx: int = timeline.size()
	for i in range(timeline.size() + 1):
		if GameRules.is_placement_valid(timeline, card_year, i):
			valid_idx = i
			break

	if pull_placement_decision():
		return valid_idx

	if profile == null:
		profile = BotDifficultyProfile.create_profile(difficulty)

	var max_err: int = profile.max_slot_error
	var offset: int = randi_range(-max_err, max_err)
	if offset == 0:
		if valid_idx >= timeline.size():
			offset = -1
		else:
			offset = 1

	var candidate: int = clampi(valid_idx + offset, 0, timeline.size())
	if GameRules.is_placement_valid(timeline, card_year, candidate):
		var shift_dir: int = 1 if offset >= 0 else -1
		if candidate + shift_dir >= 0 and candidate + shift_dir <= timeline.size():
			candidate += shift_dir
		elif candidate - shift_dir >= 0 and candidate - shift_dir <= timeline.size():
			candidate -= shift_dir

	return candidate

## Evaluates whether to challenge an active turn placement and returns the challenge bet payload or empty dict.
func decide_challenge(timeline: Array, card_year: int, tokens: int) -> Dictionary:
	if profile == null:
		profile = BotDifficultyProfile.create_profile(difficulty)
	if tokens <= profile.token_safety_reserve:
		return {}
	if not pull_challenge_decision():
		return {}

	var v_idx: int = timeline.size()
	for i in range(timeline.size() + 1):
		if GameRules.is_placement_valid(timeline, card_year, i):
			v_idx = i
			break

	var candidate: int = v_idx
	if randf() > profile.placement_accuracy:
		var delta: int = 1 if randf() > 0.5 else -1
		if v_idx == 0 and delta == -1 and timeline.size() > 0:
			delta = 1
		elif v_idx == timeline.size() and delta == 1 and timeline.size() > 0:
			delta = -1
		candidate = clampi(v_idx + delta, 0, timeline.size())

	return {
		"peer_id": peer_id,
		"bet_index": candidate,
	}

## Seconds a bot may still take to answer once every human at the table has answered.
const HURRY_SECONDS: Vector2 = Vector2(0.4, 1.2)

## Host, in the modes where everybody answers at once: once every human in `peers` is in
## `answered` (peer -> anything), the bots' pending timers (`pending`: bot peer -> seconds left)
## shrink to `HURRY_SECONDS`. A bot's think time is a show for the humans; with all of them done
## nobody should wait half a minute on it. A timer already shorter stays as it is.
static func hurry_when_humans_done(pending: Dictionary, peers: Array, answered: Dictionary, bots: Dictionary) -> void:
	if pending.is_empty():
		return
	for peer: int in peers:
		if not bots.has(peer) and not answered.has(peer):
			return
	for peer: int in pending.keys():
		pending[peer] = minf(float(pending[peer]), randf_range(HURRY_SECONDS.x, HURRY_SECONDS.y))

## Returns simulated human-like thinking delay before placing a card or action.
func get_think_time() -> float:
	if profile == null:
		profile = BotDifficultyProfile.create_profile(difficulty)
	return randf_range(profile.think_time_min, profile.think_time_max)

## Serializes bot player state into a Dictionary.
func to_dict() -> Dictionary:
	return {
		"peer_id": peer_id,
		"name": name,
		"difficulty": int(difficulty),
		"profile": profile.to_dict() if profile != null else {},
		"placement_bag": placement_bag.duplicate(),
		"challenge_bag": challenge_bag.duplicate(),
		"naming_bag": naming_bag.duplicate(),
	}

## Restores bot player state from a Dictionary.
func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	peer_id = int(d.get("peer_id", peer_id))
	name = str(d.get("name", name))
	difficulty = d.get("difficulty", difficulty) as BotDifficultyProfile.DifficultyLevel
	if d.has("profile") and d["profile"] is Dictionary and not (d["profile"] as Dictionary).is_empty():
		if profile == null:
			profile = BotDifficultyProfile.new()
		profile.from_dict(d["profile"])
	else:
		profile = BotDifficultyProfile.create_profile(difficulty)

	if d.has("placement_bag") and d["placement_bag"] is Array:
		placement_bag.clear()
		for val in d["placement_bag"]:
			placement_bag.append(bool(val))
	if d.has("challenge_bag") and d["challenge_bag"] is Array:
		challenge_bag.clear()
		for val in d["challenge_bag"]:
			challenge_bag.append(bool(val))
	if d.has("naming_bag") and d["naming_bag"] is Array:
		naming_bag.clear()
		for val in d["naming_bag"]:
			naming_bag.append(bool(val))

	if placement_bag.is_empty() and challenge_bag.is_empty() and naming_bag.is_empty():
		_refill_all_bags()
