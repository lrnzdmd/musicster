class_name MusicabandaMatch
extends RefCounted

const NAMING_SECONDS: float = 20.0
## Seconds a new track has to start playing for the player on turn before it is dropped and
## another one is dealt: the turn clock waits for the audio (GAME_AUDIT §2.5), but a broken url must
## not freeze the match. A network allowance, not the feel of an animation.
const AUDIO_WAIT_SECONDS: float = 10.0
## After this many dropped tracks in one turn the clock stops waiting (no network at all).
const AUDIO_MISSES_PER_TURN: int = 2

## What a report of the active player's audio did (`report_audio`).
enum AudioReport { IGNORED, STARTED, LOST }

## Authority-only timed state. Sequence + question identifiers invalidate late RPCs.
var rules: MusicabandaGameMode
var peers: Array = []
var scores: Dictionary = {}
var tokens: Dictionary = {}
var turn: int = 0
var round_number: int = 0
var seat_index: int = -1
var active_peer: int = 0
var seconds_left: float = 0.0
var question: int = 0
var options: Array[Card] = []
var correct_index: int = -1
## Who can fire what, what is running and what is recharging (see PowerState).
var powers: PowerState
var finished: bool = false
var phase: String = "LISTENING"
var naming_seconds_left: float = 0.0
var draft_artist: String = ""
var draft_title: String = ""
## False while the current question waits for its audio to play for the player on turn: the
## clock, the answers and the powers hold.
var audio_ready: bool = true
var audio_wait_left: float = 0.0
## Tracks of this turn that never started.
var audio_misses: int = 0

## The effects running on the active player: every power in this mode lands on them.
var effects: Dictionary:
	get:
		return powers.effects_on(active_peer)
## Cooldown key -> seconds left (see `PowerState.key_for`).
var cooldowns: Dictionary:
	get:
		return powers.cooldowns

func setup(mode: MusicabandaGameMode, roster: Array) -> void:
	rules = mode
	peers = roster.duplicate()
	scores.clear()
	tokens.clear()
	powers = PowerState.new(mode, tokens)
	for peer: int in peers:
		scores[peer] = 0
	turn = 0
	round_number = 0
	seat_index = -1
	question = 0
	finished = false

func next_turn() -> bool:
	powers.reset_turn()
	seat_index += 1
	if round_number == 0 or seat_index >= peers.size():
		round_number += 1
		seat_index = 0
		# The round's budget: the same for all at first, then by place (the last one most).
		var income: Dictionary = rules.round_income(scores, peers) if round_number > 1 else {}
		for peer: int in peers:
			tokens[peer] = mini(int(income.get(peer, rules.starting_tokens)), rules.max_tokens)
	if peers.is_empty() or round_number > rules.rounds_per_match:
		finished = true
		return false
	turn += 1
	active_peer = peers[seat_index]
	seconds_left = rules.listening_timeout_seconds
	options.clear()
	correct_index = -1
	audio_misses = 0
	return true

## `wait_for_audio`: the clock holds until the player on turn reports the track playing
## (`report_audio`). The scene asks it for a human on turn with a real url (`wants_audio_wait`).
func new_question(cards: Array[Card], chosen_index: int, wait_for_audio: bool = false) -> void:
	question += 1
	options = cards.duplicate()
	correct_index = chosen_index
	phase = "LISTENING"
	naming_seconds_left = 0.0
	draft_artist = ""
	draft_title = ""
	audio_ready = not wait_for_audio
	audio_wait_left = AUDIO_WAIT_SECONDS if wait_for_audio else 0.0
	powers.clear_effects()

## True while a new track of this turn should hold the clock for its audio.
func wants_audio_wait() -> bool:
	return audio_misses < AUDIO_MISSES_PER_TURN

## The player on turn says whether the current track plays for them (`ok`) or failed to load.
## STARTED starts the clock, LOST drops the track; anything late or from someone else is IGNORED.
func report_audio(peer: int, expected_turn: int, expected_question: int, ok: bool) -> AudioReport:
	if audio_ready or finished or peer != active_peer or expected_turn != turn or expected_question != question:
		return AudioReport.IGNORED
	if ok:
		audio_ready = true
		return AudioReport.STARTED
	audio_misses += 1
	return AudioReport.LOST

## True once when the audio did not start within `AUDIO_WAIT_SECONDS`: the track is lost and the
## caller deals another one.
func audio_timed_out() -> bool:
	if audio_ready or audio_wait_left > 0.0:
		return false
	audio_misses += 1
	audio_ready = true
	return true

func accepts(peer: int, expected_turn: int, expected_question: int) -> bool:
	return not finished and audio_ready and seconds_left > 0.0 and peer == active_peer and peers.has(peer) and expected_turn == turn and expected_question == question

## 0 = rejected input, otherwise the points scored (negative for a wrong answer).
func guess(peer: int, index: int, expected_turn: int, expected_question: int) -> int:
	if rules.is_hardcore or phase != "LISTENING" or not accepts(peer, expected_turn, expected_question) or index < 0 or index >= options.size():
		return 0
	var points: int = _with_double_down(peer, 1 if index == correct_index else -1)
	scores[peer] += points
	# Immediately invalidate this question before presentation/network callbacks.
	question += 1
	return points

func skip(peer: int, expected_turn: int, expected_question: int) -> bool:
	if phase != "LISTENING" or not accepts(peer, expected_turn, expected_question) or tokens.get(peer, 0) < rules.skip_cost:
		return false
	tokens[peer] -= rules.skip_cost
	seconds_left = maxf(0.0, seconds_left - rules.skip_seconds)
	question += 1
	return true

func guess_text(peer: int, artist: String, title: String, expected_turn: int, expected_question: int) -> Dictionary:
	if not rules.is_hardcore or phase != "NAMING" or not accepts(peer, expected_turn, expected_question) or artist.length() > 128 or title.length() > 128:
		return {}
	var card: Card = options[correct_index]
	var artist_ok: bool = FuzzyMatcher.is_match(artist, card.artist, rules.fuzzy_tolerance)
	var title_ok: bool = FuzzyMatcher.is_match(title, card.title, rules.fuzzy_tolerance)
	var points: int = _with_double_down(peer, 3 if artist_ok and title_ok else (1 if artist_ok or title_ok else -1))
	scores[peer] += points
	question += 1
	phase = "LISTENING"
	return {"points": points, "artist_ok": artist_ok, "title_ok": title_ok}

## `double_down` doubles the outcome of the next answer, a loss as much as a win.
func _with_double_down(peer: int, points: int) -> int:
	return points * 2 if powers.consume_armed(peer, PowerCatalog.DOUBLE_DOWN) else points

## True when `peer` could fire `id` now: the phase and who-at-whom rules of this mode, then
## the price, the recharge and the limits (PowerState).
func can_fire(peer: int, id: String, expected_turn: int, expected_question: int) -> bool:
	if phase != "LISTENING" or finished or not audio_ready or seconds_left <= 0.0 or not peers.has(peer) or expected_turn != turn or expected_question != question:
		return false
	var spec: PowerSpec = rules.power_spec(id)
	if spec == null:
		return false
	# Opponents disturb the player whose turn it is; that player helps themselves.
	if spec.is_help() != (peer == active_peer):
		return false
	return powers.can_fire(peer, id)

## Fires a power. Returns {} when refused, otherwise what happened: "power", "peer",
## "targets", "blocked" (PowerState.fire) plus what an instant power did ("seconds_left",
## "restart") and what only the firer may learn ("secret": dropped options or the decade).
func fire_power(peer: int, id: String, expected_turn: int, expected_question: int) -> Dictionary:
	if not can_fire(peer, id, expected_turn, expected_question):
		return {}
	var result: Dictionary = powers.fire(peer, id, [active_peer])
	result.merge({"power": id, "peer": peer, "secret": {}})
	if (result["targets"] as Array).is_empty():
		return result
	var spec: PowerSpec = rules.power_spec(id)
	match id:
		PowerCatalog.TIME_STEAL:
			if seconds_left > PowerCatalog.TIME_STEAL_FLOOR:
				seconds_left = maxf(PowerCatalog.TIME_STEAL_FLOOR, seconds_left - spec.amount)
		PowerCatalog.ENCORE:
			seconds_left += spec.amount
			result["restart"] = true
		PowerCatalog.FIFTY_FIFTY:
			result["secret"] = {"dropped": PowerState.fifty_fifty_drop(options.size(), correct_index)}
		PowerCatalog.DECADE_HINT:
			result["secret"] = {"decade": PowerState.decade_of(options[correct_index].year)}
	result["seconds_left"] = seconds_left
	return result

## The older yes/no form of `fire_power`.
func activate_effect(peer: int, effect_name: String, expected_turn: int, expected_question: int) -> bool:
	return not fire_power(peer, effect_name, expected_turn, expected_question).is_empty()

func tick(delta: float) -> Array[String]:
	if phase == "VERDICT":
		return []
	if not audio_ready:
		audio_wait_left = maxf(0.0, audio_wait_left - delta)
		return []
	if phase == "NAMING":
		naming_seconds_left = maxf(0.0, naming_seconds_left - delta)
		return []
	seconds_left = maxf(0.0, seconds_left - delta)
	var expired: Array[String] = []
	for entry: Dictionary in powers.tick(delta):
		expired.append(entry["power"])
	return expired

func public_options() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if rules.is_hardcore:
		return result
	for card: Card in options:
		result.append({"title": card.title, "artist": card.artist, "year": card.year, "artUrl": card.art_url})
	return result

func begin_naming(peer: int, expected_turn: int, expected_question: int) -> bool:
	if not rules.is_hardcore or phase != "LISTENING" or not accepts(peer, expected_turn, expected_question):
		return false
	phase = "NAMING"
	naming_seconds_left = NAMING_SECONDS
	draft_artist = ""
	draft_title = ""
	return true

func update_draft(peer: int, artist: String, title: String, expected_turn: int, expected_question: int) -> bool:
	if phase != "NAMING" or naming_seconds_left <= 0.0 or not accepts(peer, expected_turn, expected_question) or artist.length() > 128 or title.length() > 128:
		return false
	draft_artist = artist
	draft_title = title
	return true
