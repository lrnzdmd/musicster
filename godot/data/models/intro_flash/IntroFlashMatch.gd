class_name IntroFlashMatch
extends RefCounted

## Authority-only state of *Intro Flash*: the track, how far it has played, who booked, who is
## locked out, the scores, who has the track loaded and the bookings of the race. Independent of
## audio, UI and RPC transport; the scene runs the clock.
##
## The track plays once, straight through. Booking pauses it (`BOOKED`) and a wrong answer lets it
## go on from the same spot (`resume`), so what a right answer is worth depends on the second of
## the track the answer was booked at (`booked_at`).
##
## The booking race (GAME_AUDIT §2.5) is decided by the bookers' own clocks, not by who reaches the
## host first (which the host, at zero round-trip, would always win): every booking carries the
## seconds its sender has played of the track, the host collects them for `BOOKING_WINDOW_SECONDS`
## after the first one and the smallest time wins. A claimed time is clamped to what the host can
## believe (`clamp_booking_time`), so lying about it gains at most a round trip.

## The track is playing (bookings are taken).
const PLAYING: String = "PLAYING"
## Somebody booked: they are typing, the track is paused and everybody waits.
const BOOKED: String = "BOOKED"
const REVEAL: String = "REVEAL"
## Seconds the host keeps collecting bookings after the first one arrives. A network allowance,
## not the feel of an animation.
const BOOKING_WINDOW_SECONDS: float = 0.15
## How far a booker's own clock may be off either way (frame time, jitter).
const BOOKING_SLACK_SECONDS: float = 0.05

var rules: IntroFlashGameMode
var peers: Array = []
var scores: Dictionary = {}
var track_number: int = 0
var card: Card = null
## Seconds of the track played so far (the host's clock; it stands still while somebody answers).
var position: float = 0.0
## Counts the times the track started or went on: a booking made before a pause is stale.
var run: int = 0
var booker: int = 0
## The second of the track the booker booked at: it sets what their answer is worth.
var booked_at: float = 0.0
## peer -> the points the wrong answer cost, for the players it locked out of this track.
var locked_out: Dictionary = {}
var phase: String = "IDLE"
## peer -> the booking time the host believes, while the booking window is open.
var pending_bookings: Dictionary = {}
## Seconds left in the booking window; negative when it is closed.
var booking_window_left: float = -1.0

func setup(mode: IntroFlashGameMode, roster: Array) -> void:
	rules = mode
	peers = roster.duplicate()
	scores.clear()
	for peer: int in peers:
		scores[peer] = 0
	track_number = 0
	phase = "IDLE"

func start_track(next: Card) -> void:
	track_number += 1
	card = next
	position = 0.0
	run = 0
	booker = 0
	booked_at = 0.0
	locked_out.clear()
	_close_window()
	phase = PLAYING

## The track has played `delta` more seconds.
func advance(delta: float) -> void:
	if phase == PLAYING:
		position = minf(position + delta, rules.track_seconds)

## The whole track has played.
func is_time_up() -> bool:
	return position >= rules.track_seconds

## The track goes on from where it stopped (after a wrong answer, or a booker who left).
func resume() -> void:
	run += 1
	_close_window()
	phase = PLAYING

# --- Booking -------------------------------------------------------------------------------------

func can_book(peer: int) -> bool:
	return phase == PLAYING and peers.has(peer) and not locked_out.has(peer)

func book(peer: int, expected_track: int) -> bool:
	if expected_track != track_number or not can_book(peer):
		return false
	_close_window()
	booker = peer
	booked_at = position
	phase = BOOKED
	return true

## A booking in run `expected_run`: `claimed` is the seconds the sender has played of the track,
## `host_elapsed` the host's own `position`, `rtt` the sender's round trip.
## The first one opens the booking window. False when refused.
func offer_booking(peer: int, expected_track: int, expected_run: int, claimed: float, host_elapsed: float, rtt: float) -> bool:
	if expected_track != track_number or expected_run != run or not can_book(peer) or pending_bookings.has(peer):
		return false
	pending_bookings[peer] = clamp_booking_time(claimed, host_elapsed, rtt)
	if booking_window_left < 0.0:
		booking_window_left = BOOKING_WINDOW_SECONDS
	return true

## The booking time the host believes. An honest client claims about `host_elapsed - rtt` (its
## track went on half a round trip late, its booking arrives half a round trip late): a claim
## cannot be earlier than that minus the slack, nor later than what the host has seen, nor negative.
static func clamp_booking_time(claimed: float, host_elapsed: float, rtt: float) -> float:
	var earliest: float = maxf(0.0, host_elapsed - maxf(rtt, 0.0) - BOOKING_SLACK_SECONDS)
	return clampf(claimed, earliest, maxf(earliest, host_elapsed + BOOKING_SLACK_SECONDS))

func booking_window_open() -> bool:
	return booking_window_left >= 0.0

## True when everybody who could book has booked: the window has nobody left to wait for.
func all_bookable_offered() -> bool:
	for peer: int in peers:
		if can_book(peer) and not pending_bookings.has(peer):
			return false
	return true

## Runs the window down; when it closes, books its winner and returns them (0 while it is still
## open, or when nobody valid is left).
func tick_booking_window(delta: float) -> int:
	if not booking_window_open():
		return 0
	booking_window_left -= delta
	if booking_window_left > 0.0:
		return 0
	return close_booking_window()

## The smallest believed time wins; a tie goes to the booking that arrived first. The answer is
## worth what the winner's own time says, never more than the host has played.
func close_booking_window() -> int:
	var winner: int = 0
	var best: float = INF
	for peer: int in pending_bookings:
		if can_book(peer) and float(pending_bookings[peer]) < best:
			best = float(pending_bookings[peer])
			winner = peer
	_close_window()
	if winner != 0 and book(winner, track_number):
		booked_at = minf(best, position)
		return winner
	return 0

func _close_window() -> void:
	pending_bookings.clear()
	booking_window_left = -1.0

# --- Answer --------------------------------------------------------------------------------------

## The booker's answer (an empty text is a timeout). Returns {"right", "points", "penalty",
## "peer"}, or {} when refused. A wrong answer locks the booker out and, in the first tiers,
## costs `rules.penalty_at(booked_at)` points (scores may go below zero); the track then goes on
## (`resume`), the caller tells the clients.
func answer(peer: int, text: String, expected_track: int) -> Dictionary:
	if phase != BOOKED or peer != booker or expected_track != track_number or text.length() > 128:
		return {}
	booker = 0
	var right: bool = not text.strip_edges().is_empty() and rules.is_right(text, card)
	var points: int = rules.points_at(booked_at) if right else 0
	var penalty: int = 0 if right else rules.penalty_at(booked_at)
	if right:
		scores[peer] += points
		phase = REVEAL
	else:
		scores[peer] -= penalty
		locked_out[peer] = penalty
		resume()
	return {"right": right, "points": points, "penalty": penalty, "peer": peer}

## Everybody who could answer is locked out: nothing left to play for.
func all_locked_out() -> bool:
	for peer: int in peers:
		if not locked_out.has(peer):
			return false
	return true

func reveal() -> void:
	_close_window()
	phase = REVEAL

func is_over() -> bool:
	if track_number >= rules.tracks_per_match:
		return true
	for peer: int in peers:
		if int(scores[peer]) >= rules.timeline_length:
			return true
	return false

## Drops `peer`. True when they were the booker: the track went on and the caller tells the clients.
func remove_peer(peer: int) -> bool:
	peers.erase(peer)
	locked_out.erase(peer)
	pending_bookings.erase(peer)
	if booker == peer:
		booker = 0
		resume()
		return true
	return false
