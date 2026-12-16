class_name GameOverPodium
extends BaseModal

## The end of a match, one look for every mode: who won (winner block, in the winner's colour),
## the top three on podium steps, the rest as rows, then GIOCA ANCORA / ESCI AL MENU.
##
## Only the authority can start a rematch, so everyone else sees a waiting chip instead of a
## button that would do nothing. The winner block pops once when the modal opens.
##
## Beside it, "Brani della partita": the songs the match revealed and who got them, one
## `RecapRow` each, and under the winner a line or two of awards. Both come from the scene's
## `MatchRecap`, which this modal finds and takes (a podium without a recap, a test say, shows
## neither and keeps its old size).

signal rematch_requested
signal waiting_room_requested
signal menu_requested

## Plinth heights by rank: 1st is the tallest. Ties share a rank, so they share a height.
const PLINTH_HEIGHTS: Dictionary = {1: 120.0, 2: 84.0, 3: 60.0}
const STEP_WIDTH: float = 200.0
const PODIUM_PLACES: int = 3
## Avatar slots (box size, sticker overflow) of the winner block, a podium step and a row. A player
## the podium cannot match to a peer keeps the initial disc of the same box size.
const WINNER_AVATAR: Vector2 = Vector2(88.0, 1.9)
const STEP_AVATAR: Vector2 = Vector2(76.0, 1.4)
const ROW_AVATAR: Vector2 = Vector2(36.0, 1.7)

@onready var header: ModalHeader = %Header
@onready var title_lbl: Label = header.title_label
@onready var winner_block: PanelContainer = %WinnerBlock
@onready var winner_row: HBoxContainer = %WinnerRow
@onready var winner_caption: Label = %WinnerCaption
@onready var winner_lbl: Label = %WinnerLabel
@onready var winner_score_lbl: Label = %WinnerScore
@onready var podium_steps: HBoxContainer = %PodiumSteps
@onready var rankings_list: VBoxContainer = %RankingsList
@onready var rematch_btn: Button = %RematchButton
@onready var waiting_room_btn: Button = %WaitingRoomButton
@onready var menu_btn: Button = %MenuButton
@onready var wait_chip: PanelContainer = %WaitChip
@onready var awards_list: VBoxContainer = %AwardsList
@onready var recap_column: VBoxContainer = %RecapColumn
@onready var recap_list: VBoxContainer = %RecapList

var _winner_avatar: Control = null
## The last of the ranking, whose character slumps (empty with one player, or when all tie).
var _last_entry: Dictionary = {}

func _ready() -> void:
	close_on_backdrop = false
	super._ready()
	rematch_btn.pressed.connect(func() -> void: rematch_requested.emit())
	if waiting_room_btn:
		waiting_room_btn.pressed.connect(func() -> void: waiting_room_requested.emit())
	menu_btn.pressed.connect(func() -> void: menu_requested.emit())
	_sync_rematch_state()
	SoundManager.play("podium")
	_pop_winner.call_deferred()

## `players_data` is a list of {name, score, tokens?, id?}; any order, it is sorted here.
## `winner_name` is what the caller decided (it may join several names on a tie).
func setup(players_data: Array, winner_name: String, target_cards: int = -1) -> void:
	var active_mode: BaseGameMode = GameRules.active_mode
	if target_cards <= 0:
		target_cards = active_mode.timeline_length if active_mode != null else 10
	if active_mode != null:
		header.kicker = active_mode.mode_name

	var ranking: Array = players_data.duplicate()
	ranking.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("score", 0)) > int(b.get("score", 0)))

	_clear(podium_steps)
	_clear(rankings_list)
	_last_entry = {}
	if ranking.size() >= 2 and int(ranking.back().get("score", 0)) < int(ranking[0].get("score", 0)):
		_last_entry = ranking.back()

	_build_winner(ranking, winner_name, target_cards)

	# 1st-3rd on the steps, the classic 2-1-3 arrangement; the rest as rows.
	var rank: int = 0
	var previous_score: int = -1
	var step_entries: Array = []
	for i: int in ranking.size():
		var entry: Dictionary = ranking[i]
		if int(entry.get("score", 0)) != previous_score:
			rank = i + 1
			previous_score = int(entry.get("score", 0))
		if i < PODIUM_PLACES:
			step_entries.append({"entry": entry, "rank": rank})
		else:
			rankings_list.add_child(_make_row(entry, rank, target_cards))
	for item: Dictionary in _arrange_steps(step_entries):
		podium_steps.add_child(_make_step(item["entry"], item["rank"], target_cards))
	podium_steps.visible = podium_steps.get_child_count() > 1
	rankings_list.visible = rankings_list.get_child_count() > 0
	# The tracker closes the match before the recap is taken: taking it starts the next match.
	var tracker: ProgressTracker = ProgressTracker.find(get_tree())
	var unlocked: Array[AchievementDef] = []
	if tracker != null:
		unlocked = tracker.finish(ranking, winner_name)
	var recap: MatchRecap = MatchRecap.find(get_tree())
	if recap != null:
		show_recap(recap.take())
	show_unlocked(unlocked)
	_sync_rematch_state()

## The songs of the match and the award lines, as `MatchRecap.take()` gives them.
func show_recap(recap: Dictionary) -> void:
	_clear(awards_list)
	_clear(recap_list)
	for line: Variant in recap.get("awards", []):
		var award: Label = Label.new()
		award.theme_type_variation = &"LabelHudYellowSmall"
		award.text = str(line)
		award.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		awards_list.add_child(award)
	for entry: Variant in recap.get("entries", []):
		var row: RecapRow = RecapRow.create()
		recap_list.add_child(row)
		row.setup(entry["card"], str(entry["outcome"]), bool(entry["got_it"]))
	awards_list.visible = awards_list.get_child_count() > 0
	recap_column.visible = recap_list.get_child_count() > 0

## "Trofei sbloccati: ..." under the awards, for the achievements this match unlocked.
func show_unlocked(unlocked: Array[AchievementDef]) -> void:
	if unlocked.is_empty():
		return
	var names: PackedStringArray = []
	for def: AchievementDef in unlocked:
		names.append(tr(def.name_key))
	var line: Label = Label.new()
	line.theme_type_variation = &"LabelHudYellowSmall"
	line.text = tr("GOP_TRACKS_UNLOCKED") % ", ".join(names)
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	awards_list.add_child(line)
	awards_list.visible = true

func _clear(list: Node) -> void:
	for child: Node in list.get_children():
		list.remove_child(child)
		child.queue_free()

func _build_winner(ranking: Array, winner_name: String, target_cards: int) -> void:
	var top: Dictionary = {}
	for entry: Dictionary in ranking:
		if str(entry.get("name", "")) == winner_name:
			top = entry
			break
	if top.is_empty() and not ranking.is_empty():
		top = ranking[0]
	winner_lbl.text = winner_name
	winner_caption.text = tr("GOP_CAPTION_TIE") if winner_name.contains(", ") else tr("GOP_CAPTION_WON")
	winner_score_lbl.text = _score_text(top, target_cards) if not top.is_empty() else ""
	if _winner_avatar != null:
		winner_row.remove_child(_winner_avatar)
		_winner_avatar.queue_free()
	var shown: String = str(top.get("name", winner_name))
	_winner_avatar = _avatar_of(top, shown, WINNER_AVATAR, AvatarCatalog.Pose.WIN)
	winner_row.add_child(_winner_avatar)
	winner_row.move_child(_winner_avatar, 0)

## 2nd, 1st, 3rd: the winner stands in the middle. With fewer players, whatever there is.
func _arrange_steps(step_entries: Array) -> Array:
	if step_entries.size() < PODIUM_PLACES:
		return step_entries
	return [step_entries[1], step_entries[0], step_entries[2]]

func _make_step(entry: Dictionary, rank: int, target_cards: int) -> Control:
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size = Vector2(STEP_WIDTH, 0)
	column.alignment = BoxContainer.ALIGNMENT_END
	column.add_theme_constant_override("separation", 4)

	var pose: AvatarCatalog.Pose = AvatarCatalog.Pose.WIN if rank == 1 else AvatarCatalog.Pose.CHEER
	var avatar: Control = _avatar_of(entry, str(entry.get("name", "?")), STEP_AVATAR, pose)
	avatar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(avatar)

	var name_lbl: Label = Label.new()
	name_lbl.theme_type_variation = &"LabelSubheading"
	name_lbl.text = _display_name(entry)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(name_lbl)

	var score_lbl: Label = Label.new()
	score_lbl.theme_type_variation = &"LabelSmall"
	score_lbl.text = _score_text(entry, target_cards)
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(score_lbl)

	var plinth: PanelContainer = PanelContainer.new()
	plinth.theme_type_variation = &"PodiumStepFirst" if rank == 1 else &"PodiumStep"
	plinth.custom_minimum_size = Vector2(0, float(PLINTH_HEIGHTS.get(rank, 60.0)))
	var number: Label = Label.new()
	number.theme_type_variation = &"PodiumStepNumber"
	number.text = str(rank)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	plinth.add_child(number)
	column.add_child(plinth)
	return column

func _make_row(entry: Dictionary, rank: int, target_cards: int) -> Control:
	var row_panel: PanelContainer = PanelContainer.new()
	row_panel.theme_type_variation = &"RankRow"
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row_panel.add_child(row)

	var rank_lbl: Label = Label.new()
	rank_lbl.theme_type_variation = &"RankNumber"
	rank_lbl.custom_minimum_size = Vector2(32, 0)
	rank_lbl.text = str(rank)
	row.add_child(rank_lbl)

	row.add_child(_avatar_of(entry, str(entry.get("name", "?")), ROW_AVATAR, AvatarCatalog.Pose.IDLE))

	var name_lbl: Label = Label.new()
	name_lbl.theme_type_variation = &"LabelSubheading"
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.text = _display_name(entry)
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(name_lbl)

	var score_lbl: Label = Label.new()
	score_lbl.theme_type_variation = &"LabelSmall"
	score_lbl.text = _score_text(entry, target_cards)
	row.add_child(score_lbl)
	return row_panel

## The player's avatar sticker in pose; the initial disc for a name the podium cannot match to a peer.
## `slot` is (box size, sticker overflow).
func _avatar_of(entry: Dictionary, shown_name: String, slot: Vector2, pose: AvatarCatalog.Pose) -> Control:
	var peer_id: int = _peer_of(entry)
	var def: AvatarDef = Avatars.def_for_peer(peer_id) if peer_id > 0 else null
	if def == null:
		return AvatarDisc.make(shown_name, _colour_of(entry), slot.x)
	# The last of the ranking slumps.
	if entry == _last_entry and not entry.is_empty():
		pose = AvatarCatalog.Pose.SAD
	var sticker: AvatarSticker = AvatarSticker.make(def, AvatarCatalog.get_default().frame_of(pose), slot.x, slot.y)
	sticker.set_sad(pose == AvatarCatalog.Pose.SAD)
	return sticker

## "Giulia (TU)" for the local player, as on the seats.
func _display_name(entry: Dictionary) -> String:
	var shown: String = str(entry.get("name", tr("SP_PLAYER_DEFAULT")))
	if _peer_of(entry) == _local_peer():
		shown += tr("GOP_YOU")
	return shown

func _score_text(entry: Dictionary, target_cards: int) -> String:
	if GameRules.active_mode == null:
		return str(entry.get("score", 0))
	return GameRules.active_mode.podium_score_text(entry, target_cards)

func _local_peer() -> int:
	return multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1

## The summary carries an id in Classic and MusicQuiz; Musicabanda only has names.
func _peer_of(entry: Dictionary) -> int:
	if entry.has("id"):
		return int(entry["id"])
	var wanted: String = str(entry.get("name", ""))
	for peer_id: int in NetworkManager.players:
		if str(NetworkManager.players[peer_id].get("name", "")) == wanted:
			return peer_id
	return -1

## The player's colour is data, not design: it tints a white theme disc.
func _colour_of(entry: Dictionary) -> Color:
	var peer_id: int = _peer_of(entry)
	return NetworkManager.player_color(peer_id) if peer_id > 0 else Color.WHITE

## A rematch is the authority's call; for everyone else the button is a chip that says so.
func _sync_rematch_state() -> void:
	var has_peer: bool = multiplayer.has_multiplayer_peer() and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer)
	var is_multiplayer: bool = (NetworkManager.peer != null or has_peer) and not GameSession.is_single_player
	var can_rematch: bool = not is_multiplayer or multiplayer.is_server()
	rematch_btn.visible = can_rematch
	if waiting_room_btn:
		waiting_room_btn.visible = is_multiplayer and multiplayer.is_server()
	wait_chip.visible = is_multiplayer and not multiplayer.is_server()

## The winner block pops once, a beat after the modal itself.
func _pop_winner() -> void:
	winner_block.pivot_offset = winner_block.size * 0.5
	Juice.pop(winner_block, _fx().podium_pop)

func on_esc() -> void:
	menu_requested.emit()
