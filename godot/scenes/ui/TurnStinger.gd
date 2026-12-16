@tool
class_name TurnStinger
extends Control

## The turn handoff announcement: who plays, what to do, and the count-in to the tape drop.
##
## Two tiers, because the two audiences need different things:
##   - ACTOR, the player the phase belongs to: the table dims, the banner pops, leaves time to
##     read, counts in on note pips and whooshes out on the drop. A hint says a click starts at
##     once, so waiting is never a punishment.
##   - SPECTATOR, the players who only watch: a compact banner above the table, no dimming. On
##     the drop it flies into the seat of the player whose turn it is, so "who" lands where the
##     seat keeps showing it for the whole turn.
##
## The timing is not its own: it follows the scene's `TapeDrop` (beats, waiting, drop), which
## the host decides. A banner with no tape behind it leaves after `hold_seconds`.
## A turn banner also wears the character of the player whose turn it is, pointing, stuck on its
## left edge (read from the seat it was given).
## Non-blocking: nothing here takes the mouse. Juice: `StingerJuice` (`JuiceProfile.stinger`).

enum Accent { CYAN, GOLD, PURPLE, KO, OK }
enum Tier { ACTOR, SPECTATOR }

const PANEL_ROLES: Array[StringName] = [
	&"BannerCyan", &"BannerGold", &"BannerPurple", &"BannerKo", &"BannerOk",
]
const PLATE_ROLES: Array[StringName] = [
	&"PhasePlateCyan", &"PhasePlate", &"PhasePlatePurple", &"PhasePlateKo", &"PhasePlateOk",
]
const TITLE_ROLES: Array[StringName] = [
	&"PhaseTitle", &"PhaseTitle", &"PhaseTitleLight", &"PhaseTitleLight", &"PhaseTitle",
]
const MARKS_ROLES: Array[StringName] = [
	&"CornerMarks", &"CornerMarksMoment", &"CornerMarksPause", &"CornerMarksAlert", &"CornerMarksOk",
]
## Juice channel of the plate's scale (entrance pop, beat throb, exit).
const CH_PLATE: StringName = &"scale"
## Juice channel of a pip lighting up.
const CH_PIP: StringName = &"stinger_pip"
## Juice channel of the breath while waiting for a track.
const CH_WAIT: StringName = &"stinger_wait"
## The count-in pips: the banner's big countdown look, light with a dark outline, readable on
## every banner colour.
const PIP_ROLE: StringName = &"PhaseCountdown"

## The scene's tape: the banner counts in on its beats and leaves on its drop.
@export var tape_drop: TapeDrop

@export_group("Juice override (this node only)")
## Profile to read from; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

@export_group("Editor Preview")
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_title: String = "TOCCA A TE!"
@export var preview_subtitle: String = "Ascolta il brano e piazza la carta"
@export var preview_accent: Accent = Accent.CYAN
@export var preview_glyph: String = "♪"
@export var preview_tier: Tier = Tier.ACTOR
## Plays the count-in and the drop as a TURN tape would, so the whole handoff can be timed.
@export var preview_count_in: bool = true
@export_tool_button("Play Stinger", "Play") var _preview_play_button: Callable = _preview_play

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)
var _is_built: bool = false
var _pips: Array[Label] = []
var _tier: Tier = Tier.ACTOR
## The seat the spectator banner flies into; null = it whooshes out in place.
var _seat: Control = null
## The banner waits for the tape's drop instead of its own `hold_seconds`.
var _follows_tape: bool = false
var _leaving: bool = false
var _tilt_dir: float = 1.0
var _active_tween: Tween = null
var _preview_tween: Tween = null

@onready var _backdrop: ColorRect = $Backdrop
@onready var _center: CenterContainer = $Center
@onready var _plate_box: Control = $Center/PlateBox
@onready var _panel: PanelContainer = $Center/PlateBox/Panel
@onready var _marks: CornerMarks = $Center/PlateBox/Panel/Marks
@onready var _title_plate: PanelContainer = $Center/PlateBox/Panel/Pad/VBox/TitleRow/TitlePlate
@onready var _title: Label = $Center/PlateBox/Panel/Pad/VBox/TitleRow/TitlePlate/Title
@onready var _subtitle: Label = $Center/PlateBox/Panel/Pad/VBox/Subtitle
@onready var _left_pip: Label = $Center/PlateBox/Panel/Pad/VBox/TitleRow/LeftPip
@onready var _right_pip: Label = $Center/PlateBox/Panel/Pad/VBox/TitleRow/RightPip
@onready var _count_in_row: HBoxContainer = $Center/PlateBox/Panel/Pad/VBox/CountIn
@onready var _hint: Label = $Center/PlateBox/Panel/Pad/VBox/Hint
@onready var _avatar: AvatarSticker = $Center/PlateBox/Avatar


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if EditorPreview.is_inert(preview_enabled):
		visible = false
		return
	_build()
	_preview.sync(preview_enabled)
	if not Engine.is_editor_hint():
		visible = false


func _build() -> void:
	if _is_built:
		return
	_is_built = true
	_plate_box.resized.connect(_update_pivot)
	_panel.minimum_size_changed.connect(_fit_plate)
	_fit_plate()
	_update_pivot()
	if tape_drop != null and not Engine.is_editor_hint():
		tape_drop.hold_started.connect(_on_hold_started)
		tape_drop.beat.connect(_on_beat)
		tape_drop.waiting_for_tape.connect(_on_waiting)
		tape_drop.dropped.connect(_on_dropped)


func _update_pivot() -> void:
	_plate_box.pivot_offset = _plate_box.size / 2.0


## The plate is as tall as what it shows (a subtitle, the count-in, the hint come and go), so
## the banner never carries an empty band and its pivot stays on its real centre.
func _fit_plate() -> void:
	_plate_box.custom_minimum_size.y = _panel.get_combined_minimum_size().y


func _fx() -> StingerJuice:
	return JuiceProfile.resolve(juice).stinger


## A turn change: the full banner for the player whose turn it is, the compact one (flying into
## `seat`) for everybody else.
func play_turn(is_me: bool, player_name: String, custom_sub: String = "", seat: Control = null) -> void:
	var character: AvatarDef = (seat as PlayerSeat).avatar_def() if seat is PlayerSeat else null
	if is_me:
		var sub: String = custom_sub if not custom_sub.is_empty() else tr("PB_MY_TURN_SUB")
		trigger(tr("PB_MY_TURN"), sub, Accent.CYAN, "token_bling", "♪", Tier.ACTOR, null, character)
	else:
		var title: String = tr("STINGER_TURN_OF") % player_name.to_upper()
		var sub: String = custom_sub if not custom_sub.is_empty() else tr("STINGER_TURN_OF_SUB_CLASSIC")
		trigger(title, sub, Accent.PURPLE, "chip_clack", "♪", Tier.SPECTATOR, seat, character)


## A phase announcement with its own texts and look.
func play_stinger(title: String, subtitle: String = "", accent: Accent = Accent.GOLD, sound_cue: String = "", glyph: String = "♫", tier: Tier = Tier.ACTOR, seat: Control = null) -> void:
	trigger(title, subtitle, accent, sound_cue, glyph, tier, seat)


## Shows the banner; a banner already on screen restarts from the top. `character` is stuck on the
## banner's edge in its TURN pose; null shows none.
func trigger(title: String, subtitle: String = "", accent: Accent = Accent.CYAN, sound_cue: String = "", glyph: String = "♪", tier: Tier = Tier.ACTOR, seat: Control = null, character: AvatarDef = null) -> void:
	if not is_inside_tree():
		return
	_build()
	var fx: StingerJuice = _fx()
	var role: int = clampi(accent, 0, PANEL_ROLES.size() - 1)
	_panel.theme_type_variation = PANEL_ROLES[role]
	_marks.theme_type_variation = MARKS_ROLES[role]
	_title_plate.theme_type_variation = PLATE_ROLES[role]
	_title.theme_type_variation = TITLE_ROLES[role]
	_left_pip.theme_type_variation = TITLE_ROLES[role]
	_right_pip.theme_type_variation = TITLE_ROLES[role]
	_title.text = title.to_upper()
	_subtitle.text = subtitle
	_subtitle.visible = not subtitle.is_empty()
	_left_pip.text = glyph
	_right_pip.text = glyph
	_avatar.visible = character != null
	if character != null:
		_avatar.show_avatar(character, AvatarCatalog.get_default().frame_of(AvatarCatalog.Pose.TURN))
	_tier = tier
	_seat = seat
	_leaving = false
	_build_pips(fx.count_in_beats, glyph, PIP_ROLE, fx.pip_dim_alpha)
	_update_pivot()

	if not Engine.is_editor_hint() and not sound_cue.is_empty():
		SoundManager.play(sound_cue)

	_kill_motion()
	_tilt_dir = -_tilt_dir
	visible = true
	var is_actor: bool = tier == Tier.ACTOR
	_center.position = Vector2.ZERO if is_actor else fx.spectator_offset
	_backdrop.modulate.a = 0.0
	_plate_box.modulate.a = 0.0
	_plate_box.rotation_degrees = fx.tilt_degrees * _tilt_dir
	Juice.pop(_plate_box, fx.pop, _rest_scale(), CH_PLATE)
	var tw: Tween = create_tween().set_parallel(true)
	_active_tween = tw
	fx.backdrop_fade_in.tween_property(tw, _backdrop, ^"modulate:a", fx.backdrop_alpha if is_actor else fx.spectator_backdrop_alpha)
	fx.fade_in.tween_property(tw, _plate_box, ^"modulate:a", 1.0)
	fx.pop.tween.tween_property(tw, _plate_box, ^"rotation_degrees", 0.0)

	_follows_tape = false
	_hint.visible = false
	if tape_drop != null and tape_drop.is_holding():
		_follow_tape()
	else:
		_count_in_row.visible = false
		_schedule_auto_exit()


## Hides the banner at once (the match is over, the scene is leaving).
func dismiss() -> void:
	_kill_motion()
	_follows_tape = false
	_leaving = false
	visible = false
	_center.position = Vector2.ZERO


func is_showing() -> bool:
	return visible and not _leaving


func _rest_scale() -> Vector2:
	return Vector2.ONE * (_fx().spectator_scale if _tier == Tier.SPECTATOR else 1.0)


## The banner now waits for the tape: pips for the count-in, and the "click to start" hint for
## the player who may start at once.
func _follow_tape() -> void:
	_follows_tape = true
	if _auto_tween_running():
		_active_tween.kill()
		_active_tween = null
	var counts_in: bool = tape_drop.lead_seconds() > 0.0 and not _pips.is_empty()
	_count_in_row.visible = counts_in
	_hint.text = tr("STINGER_SKIP_HINT")
	_hint.visible = _tier == Tier.ACTOR and tape_drop.can_skip_locally()


func _auto_tween_running() -> bool:
	return _active_tween != null and _active_tween.is_valid() and _active_tween.has_meta(&"auto_exit")


func _schedule_auto_exit() -> void:
	var tw: Tween = create_tween()
	tw.set_meta(&"auto_exit", true)
	tw.tween_interval(_fx().hold_seconds)
	tw.tween_callback(_leave)
	_active_tween = tw


func _on_hold_started(_kind: TapeDrop.Kind, _actor: int) -> void:
	if is_showing():
		_follow_tape()


## One beat of the count-in: its pip lights up, the banner throbs, a drumstick ticks higher.
func _on_beat(index: int, _count: int) -> void:
	if not is_showing() or not _follows_tape or index >= _pips.size():
		return
	var fx: StingerJuice = _fx()
	var pip: Label = _pips[index]
	pip.modulate.a = 1.0
	pip.pivot_offset = pip.size / 2.0
	Juice.punch(pip, fx.pip_punch, Vector2.ONE, CH_PIP)
	Juice.punch(_plate_box, fx.beat_bump, _rest_scale(), CH_PLATE)
	if not Engine.is_editor_hint():
		SoundManager.play("chip_clack", fx.tick_pitch + fx.tick_pitch_step * index)


## The count-in is over but a track is still loading: the banner breathes and says so.
func _on_waiting() -> void:
	if not is_showing() or not _follows_tape:
		return
	_hint.text = tr("STINGER_LOADING_TAPE")
	_hint.visible = true
	Juice.pulse(_plate_box, _fx().waiting_pulse, _rest_scale(), CH_WAIT)


func _on_dropped() -> void:
	if is_showing() and _follows_tape:
		_leave()


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	_follows_tape = false
	if _tier == Tier.SPECTATOR and is_instance_valid(_seat) and _seat.is_visible_in_tree():
		_fly_to_seat()
	else:
		_whoosh()


## The player's own banner: grows and fades out while the table lights up again.
func _whoosh() -> void:
	var fx: StingerJuice = _fx()
	_kill_motion()
	Juice.tween_to(_plate_box, ^"scale", _rest_scale() * fx.exit_scale, fx.exit_tween, CH_PLATE)
	var tw: Tween = create_tween().set_parallel(true)
	_active_tween = tw
	fx.exit_tween.tween_property(tw, _plate_box, ^"modulate:a", 0.0)
	fx.backdrop_fade_out.tween_property(tw, _backdrop, ^"modulate:a", 0.0)
	tw.chain().tween_callback(_finish.bind(tw))


## The spectator banner shrinks into the seat of the player whose turn it is: the name lands
## where the seat keeps it lit for the rest of the turn.
func _fly_to_seat() -> void:
	var fx: StingerJuice = _fx()
	_kill_motion()
	var from: Vector2 = _plate_box.get_global_transform_with_canvas() * (_plate_box.size / 2.0)
	var to: Vector2 = _seat.get_global_transform_with_canvas() * (_seat.size / 2.0)
	var tw: Tween = create_tween().set_parallel(true)
	_active_tween = tw
	fx.flight.tween_property(tw, _center, ^"position", _center.position + (to - from))
	fx.flight.tween_property(tw, _plate_box, ^"scale", Vector2.ONE * fx.flight_end_scale)
	fx.backdrop_fade_out.tween_property(tw, _backdrop, ^"modulate:a", 0.0)
	tw.chain().tween_callback(func() -> void:
		if not Engine.is_editor_hint():
			SoundManager.play("chip_clack", fx.land_pitch)
	)
	fx.fade_in.tween_property(tw.chain(), _plate_box, ^"modulate:a", 0.0)
	tw.chain().tween_callback(_finish.bind(tw))


func _finish(tw: Tween) -> void:
	if _active_tween != tw:
		return
	_active_tween = null
	_leaving = false
	visible = false
	_center.position = Vector2.ZERO


func _kill_motion() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null
	Juice.stop(_plate_box, CH_PLATE)
	Juice.stop(_plate_box, CH_WAIT)


## Brings the count-in row to `count` pips, all dimmed. The pips are generated here (like
## `PulsePips`), because their number is a juice value.
func _build_pips(count: int, glyph: String, role: StringName, dim_alpha: float) -> void:
	while _pips.size() > count:
		var extra: Label = _pips.pop_back()
		_count_in_row.remove_child(extra)
		extra.queue_free()
	while _pips.size() < count:
		var pip: Label = Label.new()
		pip.name = "Pip%d" % (_pips.size() + 1)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_count_in_row.add_child(pip)
		_pips.append(pip)
	for pip: Label in _pips:
		Juice.stop(pip, CH_PIP)
		pip.text = glyph
		pip.theme_type_variation = role
		pip.scale = Vector2.ONE
		pip.modulate.a = dim_alpha


func _preview_values() -> Array:
	return [preview_title, preview_subtitle, preview_accent, preview_glyph, preview_tier, preview_count_in]


func _apply_preview() -> void:
	_build()
	trigger(preview_title, preview_subtitle, preview_accent, "", preview_glyph, preview_tier)
	if not preview_count_in:
		return
	# The editor has no TapeDrop: replay a TURN tape's beats and drop on a tween.
	var fx: StingerJuice = _fx()
	_follows_tape = true
	if _auto_tween_running():
		_active_tween.kill()
		_active_tween = null
	_count_in_row.visible = fx.count_in_beats > 0
	_hint.text = tr("STINGER_SKIP_HINT")
	_hint.visible = preview_tier == Tier.ACTOR
	if _preview_tween != null and _preview_tween.is_valid():
		_preview_tween.kill()
	_preview_tween = create_tween()
	_preview_tween.tween_interval(fx.turn_read_seconds)
	for index: int in range(fx.count_in_beats):
		_preview_tween.tween_callback(_on_beat.bind(index, fx.count_in_beats))
		_preview_tween.tween_interval(fx.beat_seconds)
	_preview_tween.tween_callback(_on_dropped)


func _preview_play() -> void:
	if not _preview.allows_action():
		return
	_apply_preview()
