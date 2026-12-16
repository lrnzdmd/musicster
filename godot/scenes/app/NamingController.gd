class_name NamingController
extends Node

## The active player's claim of the song on the Classic screen (docs/GAME_AUDIT.md §2.2-2.3): the
## naming dialog, the pause it puts on the turn, the cap on that pause, the claim and its check at
## the verdict.
##
## A part of `GameScene`, handed the scene in `setup()` (docs/ARCHITECTURE.md §4 "Parts of the
## Classic screen"). The RPC declarations `_server_set_naming_pause`, `_client_naming_pause` and
## `_server_claim_naming` stay on the scene as one-line delegates to the methods below, so the wire
## protocol keeps its names and `multiplayer.get_remote_sender_id()` still works. The state the
## HUD and the variants read (`is_naming_paused`, `current_naming_claim`) stays on the scene.
##
## The pause is capped: typing a guess freezes the clock and the track for everyone, but for at
## most `cap_seconds()` per turn. When the host's budget runs out the field closes on the active
## player's screen and what they typed so far becomes the claim.

const NAMING_DIALOG_SCENE: PackedScene = preload("res://scenes/overlays/NamingDialog.tscn")
## The most characters of each typed part that the verdict sends to the table.
const TYPED_MAX_CHARS: int = 48

var scene: GameScene
## Seconds of naming pause the active player has left this turn. The host's value is the truth;
## every peer counts it down while the pause lasts and realigns on each pause message.
var seconds_left: float = 0.0
var _dialog: NamingDialog = null


func setup(p_scene: GameScene) -> void:
	scene = p_scene
	seconds_left = cap_seconds()


## One turn's naming pause lasts at most Musicabanda Hardcore's answer window (20 s).
static func cap_seconds() -> float:
	return MusicabandaMatch.NAMING_SECONDS


## Every peer, when a turn starts: no claim, no pause, a full budget.
func reset_turn() -> void:
	scene.is_naming_paused = false
	scene.current_naming_claim.clear()
	seconds_left = cap_seconds()
	_close_dialog()


func _process(delta: float) -> void:
	if scene == null or not scene.is_naming_paused or scene.pause_sync.is_paused():
		return
	seconds_left = maxf(0.0, seconds_left - delta)
	# Host: the budget is spent, so the field closes and the turn goes on for everyone.
	if seconds_left <= 0.0 and scene._is_server_authority():
		_broadcast_pause(false)


# --- The dialog, on the active player's screen -------------------------------------------------

## True when the local player may open the dialog now (the guess button's enabled state).
func can_open() -> bool:
	return scene._local_peer_id() == scene.active_peer_id and not scene.is_challenging_phase \
		and not scene.is_turn_transitioning and not scene.is_naming_paused and seconds_left > 0.0


func open_dialog() -> void:
	if not can_open():
		return
	SoundManager.play_chip_clack()
	_dialog = NAMING_DIALOG_SCENE.instantiate() as NamingDialog
	_dialog.naming_submitted.connect(func(title: String, artist: String, year: int) -> void:
		submit(title, artist, year)
		_close_and_resume()
	)
	_dialog.cancelled.connect(_close_and_resume)
	OverlayManager.push_modal(_dialog)
	_dialog.open(scene.variant.naming_asks_year(), scene.variant.naming_required(), int(cap_seconds()))
	request_pause(true)


func _close_and_resume() -> void:
	_close_dialog()
	request_pause(false)


## NamingDialog dismisses itself with an animation; it is popped at once so it never keeps
## swallowing ESC after the claim.
func _close_dialog() -> void:
	if is_instance_valid(_dialog):
		OverlayManager.pop_modal(_dialog)
	_dialog = null


## The local player's claim: kept on this peer too, sent to the host. Safe to mirror: it is the
## player's own text, never the live card. A short stinger at the player's seat confirms it went
## in; what it was worth is told by the verdict (`HudPresenter.claim_outcome`), not by a badge
## that would sit on the screen saying nothing until the next turn.
func submit(title: String, artist: String, year: int) -> void:
	scene.current_naming_claim = _claim(title, artist, year)
	var stinger: TurnStinger = scene.get_node_or_null("%TurnStinger") as TurnStinger
	if is_instance_valid(stinger):
		stinger.play_stinger(tr("GS_CLAIM_SENT"), tr("GS_CLAIM_SENT_SUB"), TurnStinger.Accent.GOLD, "chip_clack", "♪", TurnStinger.Tier.SPECTATOR, scene.seats_row.seat_for(scene._local_peer_id()))
	if scene._is_remote_client():
		scene.rpc_id(1, "_server_claim_naming", scene._local_peer_id(), title, artist, year)
	else:
		server_claim(scene._local_peer_id(), title, artist, year)


static func _claim(title: String, artist: String, year: int) -> Dictionary:
	return {"title": title, "artist": artist, "year": year}


# --- The pause ---------------------------------------------------------------------------------

func request_pause(paused: bool) -> void:
	if scene._is_remote_client():
		scene.rpc_id(1, "_server_set_naming_pause", paused)
	else:
		server_set_pause(paused)


## Host: only the active player pauses, never during the bets or with the budget spent.
func server_set_pause(paused: bool) -> void:
	if scene._is_remote_client() or not scene._sent_by(scene.active_peer_id):
		return
	if paused == scene.is_naming_paused:
		return
	if paused and (scene.is_challenging_phase or scene.is_turn_transitioning or seconds_left <= 0.0):
		return
	_broadcast_pause(paused)


## Host: the host's cassette is the clock, so its time left travels with the pause and every peer
## realigns to it, together with the naming budget.
func _broadcast_pause(paused: bool) -> void:
	var time_left: float = scene.cassette_player.time_left
	if multiplayer.has_multiplayer_peer():
		scene.rpc("_client_naming_pause", paused, time_left, seconds_left)
	else:
		client_pause(paused, time_left, seconds_left)


func client_pause(paused: bool, time_left: float, naming_left: float) -> void:
	scene.is_naming_paused = paused
	scene.cassette_player.time_left = time_left
	seconds_left = naming_left
	# The cassette's own play button would restart the local clock.
	scene.cassette_player.play_pause_btn.disabled = paused
	if paused:
		scene.cassette_player.pause_playback(tr("CP_PAUSED"))
	else:
		scene.cassette_player.resume_playback(tr("GS_IN_PLAYBACK"))
	if not paused and is_instance_valid(_dialog):
		# The host closed the field (the budget ran out): what was typed so far is the claim.
		var typed: Array = _dialog.typed()
		_close_dialog()
		if not (str(typed[0]).is_empty() and str(typed[1]).is_empty() and int(typed[2]) <= 0):
			submit(typed[0], typed[1], typed[2])
	scene.hud.update_action_bar()


# --- The claim ---------------------------------------------------------------------------------

## Host: records the active player's claim. The caller is the sender of the RPC (0 = the host
## itself or a bot), never just the id it names: a guest cannot claim for someone else (audit §2.3).
func server_claim(peer_id: int, title: String, artist: String, year: int = 0) -> void:
	if scene._is_remote_client() or not scene._sent_by(peer_id):
		return
	if peer_id != scene.active_peer_id or scene.is_challenging_phase or scene.is_turn_transitioning:
		return
	scene.current_naming_claim = _claim(title, artist, year)


## Host, at the verdict: whether there was a claim, which parts of it are right (`title`, `artist`, `year`),
## the text that was typed (`typed_title`, `typed_artist`, `typed_year`: the card is revealed in the
## same message, so the table may read what the player wrote), and
## `rewarded` when naming title and artist earned the naming tokens, which are paid here.
func server_judge(card: Card) -> Dictionary:
	var claim: Dictionary = scene.current_naming_claim
	var tolerance: float = GameRules.active_mode.fuzzy_tolerance
	var result: Dictionary = {
		"claimed": not (str(claim.get("title", "")).strip_edges().is_empty() and str(claim.get("artist", "")).strip_edges().is_empty()),
		"title": not claim.is_empty() and FuzzyMatcher.is_match(str(claim.get("title", "")), card.title, tolerance),
		"artist": not claim.is_empty() and FuzzyMatcher.is_match(str(claim.get("artist", "")), card.artist, tolerance),
		"year": card.year > 0 and int(claim.get("year", 0)) == card.year,
		"typed_title": str(claim.get("title", "")).strip_edges().left(TYPED_MAX_CHARS),
		"typed_artist": str(claim.get("artist", "")).strip_edges().left(TYPED_MAX_CHARS),
		"typed_year": int(claim.get("year", 0)),
		"rewarded": false,
	}
	var reward: int = GameRules.active_mode.naming_reward_tokens
	if result["title"] and result["artist"] and reward > 0:
		var active: int = scene.active_peer_id
		var tokens: int = int(scene.peer_tokens.get(active, GameRules.active_mode.starting_tokens))
		scene.peer_tokens[active] = mini(GameRules.active_mode.max_tokens, tokens + reward)
		result["rewarded"] = true
	return result
