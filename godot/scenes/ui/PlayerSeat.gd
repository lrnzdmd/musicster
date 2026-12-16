@tool
class_name PlayerSeat
extends VBoxContainer

## Large player badge for the Classic game screen: avatar sticker, name, tokens, timeline
## progress pips and a status chip. Every look comes from theme variations; this
## script only picks WHICH variation a node uses (what it is) and animates
## transforms and tints, so the art stays editable in the theme.
##
## Setters are idempotent: the integrator refreshes all seats often, so repeating
## a value must never replay an animation. Calls made before the node is in the
## tree only record state; _ready() then applies it without animating.
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview).

signal seat_pressed(peer_id: int)

enum Status { IDLE, LISTENING, PLACED, GUESSING, FINAL, CAN_BET, BET_PLACED, NO_TOKENS, WON, LOST }

const SIZE_NORMAL: Vector2 = Vector2(300, 74)
const SIZE_ACTIVE: Vector2 = Vector2(320, 80)
## Compact sizes for a full table: eight compact seats fit in 1920 px, eight normal ones do not.
const SIZE_NORMAL_COMPACT: Vector2 = Vector2(204, 74)
const SIZE_ACTIVE_COMPACT: Vector2 = Vector2(216, 80)
## The pips share whatever width the badge has left instead of asking for their own: the
## target can go up to 20 cards (rules slider), and fixed-size pips made the badge grow
## until a full table of eight ran off the screen. Only the height is fixed.
const PIP_HEIGHT: float = 11.0
## Narrowest a pip may get. Low enough that any target fits a compact badge.
const PIP_MIN_WIDTH: float = 2.0
## Widest a pip may get, so a short target (5 cards) does not turn into five bricks.
const PIP_MAX_WIDTH: float = 16.0
## Long names would stretch the whole row of seats, so the display is clipped.
const MAX_NAME_CHARS: int = 10
const NOTE_ICON: String = "♪"

const VARIATION_PANEL: StringName = &"PlayerSeat"
const VARIATION_PANEL_ACTIVE: StringName = &"PlayerSeatActive"
const VARIATION_PIP_FILLED: StringName = &"SeatPip"
const VARIATION_PIP_EMPTY: StringName = &"SeatPipEmpty"
const VARIATION_TEXT_DARK: StringName = &"SeatStatusText"
const VARIATION_TEXT_LIGHT: StringName = &"SeatStatusTextLight"
const VARIATION_SCORE_POINTS: StringName = &"PlayerSeatPoints"

## Juice channels (see `Juice`) of the plate: the turn change and the idle breath both
## animate its scale, so each needs a name of its own.
const CH_ACTIVE: StringName = &"seat_active"
const CH_BREATH: StringName = &"seat_breath"

const CHIP_VARIATION: Dictionary = {
	Status.IDLE: &"SeatStatus",
	Status.NO_TOKENS: &"SeatStatus",
	Status.LISTENING: &"SeatStatusListen",
	Status.PLACED: &"SeatStatusListen",
	Status.GUESSING: &"SeatStatusGuessing",
	Status.FINAL: &"SeatStatusAction",
	Status.CAN_BET: &"SeatStatusAction",
	Status.BET_PLACED: &"SeatStatusGood",
	Status.WON: &"SeatStatusGood",
	Status.LOST: &"SeatStatusBad",
}

@export_group("Juice override (this node only)")
## Local juice for this seat only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Brings the seat to life in the editor so its states and animations can be tuned without
## a match. The game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_name: String = "Dr. GanjaWeed"
## Stands in for `NetworkManager.player_color()`, which does not exist in the editor.
@export var preview_color: Color = Color(0.0, 0.843, 0.922)
@export var preview_is_me: bool = true
## Stands in for the roster's avatar (`Avatars`), which does not exist in the editor.
@export var preview_avatar: AvatarDef = null
@export var preview_active: bool = true
@export var preview_compact: bool = false
@export var preview_status: Status = Status.LISTENING
@export var preview_status_text: String = "IN ASCOLTO"
@export_range(0, 20) var preview_cards: int = 4
@export_range(1, 20) var preview_target: int = 10
@export_range(0, 5) var preview_tokens: int = 2
## Open-ended score (Musicabanda). A seat never leaves points mode: reopen the scene to
## see the pips again.
@export var preview_points_mode: bool = false
@export_range(0, 99) var preview_points: int = 0
@export_tool_button("Card +1", "Add") var _preview_card_button: Callable = _preview_add_card
@export_tool_button("Token +1", "Add") var _preview_token_gain_button: Callable = _preview_gain_token
@export_tool_button("Token -1", "Remove") var _preview_token_loss_button: Callable = _preview_lose_token
@export_tool_button("Toggle turn", "Play") var _preview_turn_button: Callable = _preview_toggle_turn
@export_tool_button("Next status", "Play") var _preview_status_button: Callable = _preview_next_status
@export_tool_button("Point +1", "Add") var _preview_point_button: Callable = _preview_add_point

var peer_id: int = 0

var _display_name: String = ""
var _is_me: bool = false
var _color: Color = Color.WHITE
var _cards: int = -1
var _target: int = 10
var _shown_filled: int = 0
var _tokens: int = -1
var _active: bool = false
var _status: Status = Status.IDLE
var _status_text: String = ""
var _status_known: bool = false
var _is_built: bool = false
var _pips: Array[Panel] = []
## Open-ended score (Musicabanda) instead of the pips; see set_points().
var _points_mode: bool = false
var _points: int = -1
## What the points count ("%d …" key); empty = SEAT_POINTS. See set_points().
var _points_key: StringName = &""
var _tokens_visible: bool = true

var _compact: bool = false
var _avatar_def: AvatarDef = null
## A pose shown for a moment over the seat's own (`react`); -1 = none.
var _reaction: int = -1
var _reaction_tween: Tween = null
var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview, _preview_replay)
@onready var turn_tag: Label = %TurnTag
@onready var panel: PanelContainer = %Panel
## The player's character, stuck over the plate; its pose follows the turn and the status.
@onready var avatar: AvatarSticker = %Avatar
@onready var name_label: Label = %NameLabel
@onready var you_tag: PanelContainer = %YouTag
## A short tag next to the name, for modes that group players (the team letter of *A Squadre*).
@onready var team_tag: PanelContainer = %TeamTag
@onready var team_text: Label = %TeamText
## The token counter: the flat coin and the number. The box is what punches and hides.
@onready var tokens_box: HBoxContainer = %TokensBox
@onready var tokens_label: Label = %TokensLabel
## The card's corner wedges in the player's colour, shown on the active seat only.
@onready var marks: Control = %Marks
@onready var pips_box: HBoxContainer = %Pips
@onready var score_label: Label = %ScoreLabel
@onready var status_chip: PanelContainer = %StatusChip
@onready var status_label: Label = %StatusLabel


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	_build()
	_preview.sync(preview_enabled)


func _build() -> void:
	if _is_built:
		return
	panel.gui_input.connect(_on_panel_gui_input)
	for resizable: Control in [panel, tokens_box, status_chip, turn_tag, score_label]:
		resizable.resized.connect(_update_pivots)
	_update_pivots()
	_is_built = true
	_refresh_identity()
	_refresh_avatar()
	_rebuild_pips()
	_refresh_pips(false)
	_apply_points_mode()
	_refresh_tokens(false)
	tokens_box.visible = _tokens_visible
	tokens_label.visible = _tokens_visible
	_refresh_status(false)
	_apply_active_instantly()
	_apply_compact()
	# The room left for the pips changes with the active and compact sizes.
	(pips_box.get_parent() as Control).resized.connect(_cap_pips_width)


## Compact layout for a crowded table: no avatar and no "♪ n/10" text (the pips still show
## the progress), and name and status are cut with an ellipsis instead of widening the seat.
func set_compact(compact: bool) -> void:
	if compact == _compact:
		return
	_compact = compact
	if _is_built:
		_apply_compact()

func _apply_compact() -> void:
	avatar.visible = not _compact
	_apply_score_visibility()
	var overrun: TextServer.OverrunBehavior = TextServer.OVERRUN_TRIM_ELLIPSIS if _compact else TextServer.OVERRUN_NO_TRIMMING
	for label: Label in [name_label, status_label]:
		label.clip_text = _compact
		label.text_overrun_behavior = overrun
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL if _compact else Control.SIZE_FILL
	# The spacer would take half of the narrow row away from the name.
	var spacer: Control = name_label.get_parent().get_node_or_null("Spacer") as Control
	if spacer:
		spacer.visible = not _compact
	status_chip.size_flags_horizontal = Control.SIZE_FILL if _compact else Control.SIZE_SHRINK_BEGIN
	Juice.stop(panel, CH_ACTIVE)
	panel.custom_minimum_size = _active_size() if _active else _normal_size()

func _normal_size() -> Vector2:
	return SIZE_NORMAL_COMPACT if _compact else SIZE_NORMAL

func _active_size() -> Vector2:
	return SIZE_ACTIVE_COMPACT if _compact else SIZE_ACTIVE

## First configuration; safe to call before or after entering the tree. The colour and the avatar
## come from the roster.
func setup(p_peer_id: int, display_name: String, is_me: bool) -> void:
	setup_colored(p_peer_id, display_name, is_me, NetworkManager.player_color(p_peer_id))
	set_avatar(Avatars.def_for_peer(p_peer_id))


## The character on the sticker; null leaves the sticker empty.
func set_avatar(def: AvatarDef) -> void:
	if def == _avatar_def:
		return
	_avatar_def = def
	if _is_built:
		_refresh_avatar()


## Same as `setup`, with the player's colour given instead of read from NetworkManager.
func setup_colored(p_peer_id: int, display_name: String, is_me: bool, color: Color) -> void:
	if p_peer_id == peer_id and display_name == _display_name and is_me == _is_me and color == _color:
		return
	peer_id = p_peer_id
	_display_name = display_name
	_is_me = is_me
	_color = color
	if not _is_built:
		return
	_refresh_identity()
	_refresh_pips(false)
	if _active:
		_apply_active_instantly()


## Cards on the timeline out of the target (10). Animate pips that become filled.
func set_cards(count: int, target: int) -> void:
	var shown: int = clampi(count, 0, maxi(target, 0))
	if shown == _cards and target == _target:
		return
	var is_first_call: bool = _cards < 0
	var gained: bool = shown > _cards
	_cards = shown
	_target = target
	if not _is_built:
		return
	if _pips.size() != target:
		_rebuild_pips()
	_refresh_pips(gained and not is_first_call)


## Tokens. When the value changes after the first call, punch the label.
func set_tokens(count: int) -> void:
	if count == _tokens:
		return
	var previous: int = _tokens
	_tokens = count
	if not _is_built:
		return
	_refresh_tokens(false)
	if previous >= 0:
		_punch_tokens(count > previous)


## Open-ended score for modes without a card target (Musicabanda): the pips give
## way to "N POINTS" in the score label, in a stronger role, and the label punches
## whenever the points go up. A seat stays in this mode once it has entered it.
## `key` names what is counted when it is not points (a "%d …" translation key, the lives of
## *Sopravvivenza*).
func set_points(points: int, key: StringName = &"") -> void:
	var shown: int = maxi(points, 0)
	if _points_mode and shown == _points and key == _points_key:
		return
	var previous: int = _points
	var was_points_mode: bool = _points_mode
	_points = shown
	_points_key = key
	_points_mode = true
	if not _is_built:
		return
	_apply_points_mode()
	if was_points_mode and shown > previous:
		_punch_points()


## Shows or hides the token counter, for modes that have no tokens (MusicQuiz).
func set_tokens_visible(visible_tokens: bool) -> void:
	if visible_tokens == _tokens_visible:
		return
	_tokens_visible = visible_tokens
	if _is_built:
		tokens_box.visible = visible_tokens
		tokens_label.visible = visible_tokens


## The tag next to the name; empty hides it.
func set_tag(text: String) -> void:
	if team_text == null or team_text.text == text:
		return
	team_text.text = text
	team_tag.visible = not text.is_empty()


## Active turn on/off. Juicy transition.
func set_active(active: bool) -> void:
	if active == _active:
		return
	_active = active
	if not _is_built:
		return
	_refresh_avatar()
	if active:
		_animate_activate()
	else:
		_animate_deactivate()


## Status chip: role chosen from status, text given by caller (already translated).
func set_status(status: Status, text: String) -> void:
	if _status_known and status == _status and text == _status_text:
		return
	var is_new_status: bool = not _status_known or status != _status
	var is_first_call: bool = not _status_known
	_status = status
	_status_text = text
	_status_known = true
	if not _is_built:
		return
	if not is_new_status:
		# Same role, new wording: a pop here would be noise.
		status_label.text = text.to_upper()
		return
	_refresh_avatar()
	_refresh_status(not is_first_call)


func _fx() -> SeatJuice:
	return JuiceProfile.resolve(juice).seat


func _on_panel_gui_input(event: InputEvent) -> void:
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if mouse_event == null or not mouse_event.pressed:
		return
	if mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	seat_pressed.emit(peer_id)


## Scaling must grow from the middle or the badge appears to slide.
func _update_pivots() -> void:
	panel.pivot_offset = panel.size * 0.5
	tokens_box.pivot_offset = tokens_box.size * 0.5
	status_chip.pivot_offset = status_chip.size * 0.5
	# The tag drops in towards the panel, so it grows from its bottom edge.
	turn_tag.pivot_offset = Vector2(turn_tag.size.x * 0.5, turn_tag.size.y)


func _refresh_identity() -> void:
	var shown_name: String = _display_name.to_upper()
	if shown_name.length() > MAX_NAME_CHARS:
		shown_name = shown_name.substr(0, MAX_NAME_CHARS - 1) + "…"
	name_label.text = shown_name
	name_label.tooltip_text = _display_name
	you_tag.visible = _is_me


## The character shown on this seat (null when it has none).
func avatar_def() -> AvatarDef:
	return _avatar_def


## The character reacts for `SeatJuice.sticker_react_hold` seconds (a right card cheers, a wrong or
## stolen one is SAD, a power points), then goes back to the seat's own pose. A new reaction
## replaces the one on screen.
func react(pose: AvatarCatalog.Pose) -> void:
	if _reaction_tween != null and _reaction_tween.is_valid():
		_reaction_tween.kill()
	_reaction = pose
	if not _is_built or not is_inside_tree():
		return
	_refresh_avatar()
	_reaction_tween = create_tween()
	_reaction_tween.tween_interval(_fx().sticker_react_hold)
	_reaction_tween.tween_callback(_end_reaction)


func _end_reaction() -> void:
	_reaction = -1
	_refresh_avatar()


## The pose says what the seat says: a reaction first, then the winner kneels, the player on turn
## points, a placed bet cheers, a player out of the game is sad, everybody else stands
## (`AvatarCatalog` chooses the frames).
func _refresh_avatar() -> void:
	avatar.sprite_offset = _fx().sticker_offset
	var pose: AvatarCatalog.Pose = AvatarCatalog.Pose.IDLE
	if _reaction >= 0:
		pose = _reaction as AvatarCatalog.Pose
	elif _status_known and _status == Status.WON:
		pose = AvatarCatalog.Pose.WIN
	elif _active:
		pose = AvatarCatalog.Pose.TURN
	elif _status_known and _status == Status.BET_PLACED:
		pose = AvatarCatalog.Pose.CHEER
	elif _status_known and _status == Status.LOST:
		pose = AvatarCatalog.Pose.SAD
	avatar.show_avatar(_avatar_def, AvatarCatalog.get_default().frame_of(pose))
	avatar.set_sad(pose == AvatarCatalog.Pose.SAD)


func _rebuild_pips() -> void:
	_stop_pips()
	for old_pip: Panel in _pips:
		pips_box.remove_child(old_pip)
		old_pip.queue_free()
	_pips.clear()
	# Fewer, wider gaps for a short target; hairline gaps when the row is crowded.
	var gap: int = 3 if _target <= 10 else (2 if _target <= 15 else 1)
	pips_box.add_theme_constant_override("separation", gap)
	for index: int in maxi(_target, 0):
		var pip: Panel = Panel.new()
		pip.custom_minimum_size = Vector2(PIP_MIN_WIDTH, PIP_HEIGHT)
		pip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pips_box.add_child(pip)
		_pips.append(pip)
	_shown_filled = mini(_shown_filled, _pips.size())
	_cap_pips_width.call_deferred()

## Caps the row so a short target keeps pip-sized pips instead of stretching them.
func _cap_pips_width() -> void:
	if not is_instance_valid(pips_box) or _pips.is_empty():
		return
	var gap: int = pips_box.get_theme_constant("separation")
	var widest: float = PIP_MAX_WIDTH * _pips.size() + gap * (_pips.size() - 1)
	var free_width: float = pips_box.get_parent_control().size.x - (score_label.size.x + 8.0 if score_label.visible else 0.0)
	pips_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL if free_width < widest else Control.SIZE_FILL
	pips_box.custom_minimum_size.x = 0.0 if free_width < widest else widest


## Shows `_cards` filled pips. When `animate` is set, only the pips beyond the
## previously shown count pop in; earlier ones are settled instantly, so a
## rapid second call can never leave a pip stuck mid-animation.
func _refresh_pips(animate: bool) -> void:
	_stop_pips()
	var filled_now: int = maxi(_cards, 0)
	var first_new: int = mini(_shown_filled, filled_now) if animate else filled_now
	for index: int in _pips.size():
		_style_pip(_pips[index], index < first_new)
	if not _points_mode:
		score_label.text = "%s %d/%d" % [NOTE_ICON, filled_now, _target]
	_shown_filled = filled_now
	if not animate or filled_now <= first_new:
		return
	var fx: SeatJuice = _fx()
	for index: int in range(first_new, mini(filled_now, _pips.size())):
		var pip: Panel = _pips[index]
		# Pips are sized by the row now, so the centre is known only at animation time.
		pip.pivot_offset = pip.size * 0.5
		var tween: Tween = Juice.begin(pip, &"scale")
		var delay: float = (index - first_new) * fx.pip_stagger
		if delay > 0.0:
			tween.tween_interval(delay)
		tween.tween_callback(_fill_pip_hidden.bind(pip))
		var spec: PopSpec = fx.pip_pop
		if spec.overshoot > 1.0:
			spec.tween.tween_property(tween, pip, ^"scale", Vector2.ONE * spec.overshoot)
			spec.settle.tween_property(tween, pip, ^"scale", Vector2.ONE)
		else:
			spec.tween.tween_property(tween, pip, ^"scale", Vector2.ONE)


## Settles every pip animation at once, so a rapid second change never leaves one mid-pop.
func _stop_pips() -> void:
	for pip: Panel in _pips:
		Juice.stop(pip, &"scale")


func _style_pip(pip: Panel, is_filled: bool) -> void:
	pip.scale = Vector2.ONE
	pip.theme_type_variation = VARIATION_PIP_FILLED if is_filled else VARIATION_PIP_EMPTY
	pip.self_modulate = _color if is_filled else Color.WHITE


## The pip keeps its empty look during its stagger delay and only then turns
## into a filled one, otherwise the whole row would blink out at once.
func _fill_pip_hidden(pip: Panel) -> void:
	_style_pip(pip, true)
	pip.scale = _fx().pip_pop.from_scale


func _refresh_tokens(_animate: bool) -> void:
	tokens_label.text = str(maxi(_tokens, 0))


func _punch_tokens(gained: bool) -> void:
	var fx: SeatJuice = _fx()
	Juice.stop(tokens_box, &"rotation")
	tokens_box.rotation = 0.0
	if gained:
		Juice.punch(tokens_box, fx.token_gain_punch)
		Juice.flash(tokens_box, fx.token_gain_flash)
		return
	# Losing tokens should feel like a hit, not a reward: smaller punch,
	# red flash and a quick wobble.
	Juice.punch(tokens_box, fx.token_loss_punch)
	Juice.flash(tokens_box, fx.token_loss_flash)
	Juice.begin(tokens_box, &"rotation").tween_method(_wobble_tokens, 0.0, 1.0, fx.token_loss_wobble_time)


## Rotation instead of x-offset: containers own a child's position and would
## overwrite a position shake on the next re-sort. Ends at exactly zero.
func _wobble_tokens(progress: float) -> void:
	var fx: SeatJuice = _fx()
	tokens_box.rotation = sin(progress * TAU * fx.token_loss_wobble_cycles) * fx.token_loss_wobble_angle * (1.0 - progress)


## Pushes the points mode into the nodes: no pips, the points in the score label.
func _apply_points_mode() -> void:
	if not _points_mode:
		return
	pips_box.visible = false
	score_label.theme_type_variation = VARIATION_SCORE_POINTS
	if not _points_key.is_empty():
		score_label.text = EditorPreview.tr_format(self, _points_key, maxi(_points, 0))
	else:
		score_label.text = tr("SEAT_POINTS_ONE") if _points == 1 else EditorPreview.tr_format(self, &"SEAT_POINTS", maxi(_points, 0))
	_apply_score_visibility()


## The compact layout drops the "♪ n/10" text because the pips already say it; in
## points mode the label is the only place that shows the score, so it stays.
func _apply_score_visibility() -> void:
	score_label.visible = _points_mode or not _compact


func _punch_points() -> void:
	var fx: SeatJuice = _fx()
	Juice.punch(score_label, fx.points_punch)
	Juice.flash(score_label, fx.points_flash)


func _refresh_status(animate: bool) -> void:
	Juice.stop(status_chip, &"scale")
	Juice.stop(status_chip, &"pulse")
	status_chip.scale = Vector2.ONE
	status_chip.modulate = Color.WHITE
	status_chip.theme_type_variation = CHIP_VARIATION[_status]
	var is_neutral: bool = _status == Status.IDLE or _status == Status.NO_TOKENS
	status_label.theme_type_variation = VARIATION_TEXT_LIGHT if is_neutral else VARIATION_TEXT_DARK
	status_label.text = _status_text.to_upper()
	if not animate:
		_start_chip_pulse()
		return
	Juice.pop(status_chip, _fx().chip_pop).tween_callback(_start_chip_pulse)


## GUESSING means "someone is thinking right now", so the chip keeps breathing.
func _start_chip_pulse() -> void:
	Juice.stop(status_chip, &"pulse")
	if _status != Status.GUESSING:
		return
	Juice.pulse(status_chip, _fx().chip_pulse)


func _set_tag_color(alpha: float) -> void:
	turn_tag.self_modulate = Color(_color, 1.0)
	turn_tag.modulate = Color(1.0, 1.0, 1.0, alpha)


## Final state without motion, used on first build and when the colour changes.
func _apply_active_instantly() -> void:
	_stop_turn_tweens()
	panel.theme_type_variation = VARIATION_PANEL_ACTIVE if _active else VARIATION_PANEL
	panel.custom_minimum_size = _active_size() if _active else _normal_size()
	panel.self_modulate = Color.WHITE
	# The player's colour lives in the corner wedges of the active seat, not in the plate.
	marks.visible = _active
	marks.self_modulate = _color
	panel.scale = Vector2.ONE
	turn_tag.scale = Vector2.ONE
	# The tag's space stays reserved when inactive so the row never jumps.
	_set_tag_color(1.0 if _active else 0.0)
	if _active:
		_start_breathing()


func _animate_activate() -> void:
	var fx: SeatJuice = _fx()
	_stop_turn_tweens()
	panel.theme_type_variation = VARIATION_PANEL_ACTIVE
	panel.self_modulate = Color.WHITE
	marks.visible = true
	marks.self_modulate = _color
	var grow: Tween = Juice.begin(panel, CH_ACTIVE).set_parallel(true)
	fx.activate_grow.tween_property(grow, panel, ^"custom_minimum_size", _active_size())
	fx.activate_bump.tween_property(grow, panel, ^"scale", Vector2.ONE * fx.activate_bump_scale)
	fx.activate_settle.tween_property(grow, panel, ^"scale", Vector2.ONE) \
		.set_delay(fx.activate_bump.delay + fx.activate_bump.duration + fx.activate_settle.delay)
	grow.chain().tween_callback(_start_breathing)

	_set_tag_color(0.0)
	turn_tag.scale = Vector2.ONE * fx.tag_drop_scale
	var tag: Tween = Juice.begin(turn_tag, &"tag").set_parallel(true)
	fx.tag_fade_in.tween_property(tag, turn_tag, ^"modulate:a", 1.0)
	fx.tag_drop.tween_property(tag, turn_tag, ^"scale", Vector2.ONE)


func _animate_deactivate() -> void:
	var fx: SeatJuice = _fx()
	_stop_turn_tweens()
	panel.theme_type_variation = VARIATION_PANEL
	marks.visible = false
	var shrink: Tween = Juice.begin(panel, CH_ACTIVE).set_parallel(true)
	fx.deactivate_shrink.tween_property(shrink, panel, ^"custom_minimum_size", _normal_size())
	fx.deactivate_settle.tween_property(shrink, panel, ^"scale", Vector2.ONE)
	var tag: Tween = Juice.begin(turn_tag, &"tag").set_parallel(true)
	fx.tag_fade_out.tween_property(tag, turn_tag, ^"modulate:a", 0.0)
	fx.tag_fade_out.tween_property(tag, turn_tag, ^"scale", Vector2.ONE)


func _stop_turn_tweens() -> void:
	Juice.stop(panel, CH_ACTIVE)
	Juice.stop(panel, CH_BREATH)
	Juice.stop(turn_tag, &"tag")


## Gentle idle loop (about 1.2 s) so the active seat feels alive, not static.
## The wedges brighten with the plate, so this is built here rather than with `Juice.pulse`.
func _start_breathing() -> void:
	Juice.stop(panel, CH_BREATH)
	if not _active:
		return
	var spec: PulseSpec = _fx().breath
	var lighten: float = _fx().breath_marks_lighten
	var tween: Tween = Juice.begin(panel, CH_BREATH).set_loops()
	tween.set_trans(spec.transition).set_ease(spec.easing)
	tween.tween_property(panel, ^"scale", Vector2.ONE * spec.scale, spec.half_period)
	tween.parallel().tween_property(marks, ^"self_modulate", _color.lightened(lighten), spec.half_period)
	tween.tween_property(panel, ^"scale", Vector2.ONE, spec.half_period)
	tween.parallel().tween_property(marks, ^"self_modulate", _color, spec.half_period)


# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_name, preview_color, preview_is_me, preview_avatar, preview_active, preview_compact,
		preview_status, preview_status_text, preview_cards, preview_target, preview_tokens,
		preview_points_mode, preview_points]


## Drives the seat through its public API, exactly as a game scene does.
func _apply_preview() -> void:
	_build()
	setup_colored(1, preview_name, preview_is_me, preview_color)
	set_avatar(preview_avatar)
	set_compact(preview_compact)
	set_cards(preview_cards, preview_target)
	set_tokens(preview_tokens)
	if preview_points_mode:
		set_points(preview_points)
	set_status(preview_status, preview_status_text)
	set_active(preview_active)


## The breath and the chip pulse loop on the numbers they started with; a juice edit restarts them.
func _preview_replay() -> void:
	_start_chip_pulse()
	if _active:
		_start_breathing()


func _preview_add_card() -> void:
	if not _preview.allows_action():
		return
	preview_cards = 0 if preview_cards >= preview_target else preview_cards + 1
	_preview.refresh()


func _preview_gain_token() -> void:
	if not _preview.allows_action():
		return
	preview_tokens = mini(preview_tokens + 1, 5)
	_preview.refresh()


func _preview_lose_token() -> void:
	if not _preview.allows_action():
		return
	preview_tokens = maxi(preview_tokens - 1, 0)
	_preview.refresh()


func _preview_toggle_turn() -> void:
	if not _preview.allows_action():
		return
	preview_active = not preview_active
	_preview.refresh()


func _preview_next_status() -> void:
	if not _preview.allows_action():
		return
	preview_status = ((int(preview_status) + 1) % Status.size()) as Status
	preview_status_text = Status.keys()[preview_status]
	_preview.refresh()


func _preview_add_point() -> void:
	if not _preview.allows_action():
		return
	preview_points_mode = true
	preview_points += 1
	_preview.refresh()
