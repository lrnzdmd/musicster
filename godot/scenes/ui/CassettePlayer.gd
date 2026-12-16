class_name CassettePlayer
extends Control

## Interactive Vintage Hi-Fi Cassette Deck (1:1 with reference)
## Footprint 280x110 px: Chassis with 3px black border & 4px hard shadow,
## recessed tape well with spinning reels, status LED, status mode label,
## digital counter, and play/pause button.

signal time_expired

@export var is_playing: bool = false
@export var total_time: float = 30.0
@export var time_left: float = 30.0
@export var elapsed_seconds: float = 0.0
## When the countdown runs out the cassette stops the track (Classic: the listening time is over).
## A mode that plays one track in timed fragments (Intro Flash) turns this off: the track is only
## paused, so the next fragment can play it again. Its own fragment timer and this countdown start
## together and race, and a stop there threw the track away after the first second.
@export var stop_stream_on_timeout: bool = true
## Juice of the tape drop (`StingerJuice`); empty = the project default.
@export var juice: JuiceProfile

@onready var cassette_body: CassetteArt = get_node_or_null("%CassetteBody") as CassetteArt
@onready var vu_meter: VuMeter = get_node_or_null("%VuMeter") as VuMeter
@onready var left_reel: Control = %LeftReel
@onready var right_reel: Control = %RightReel
@onready var play_pause_btn: Button = %PlayPauseButton
@onready var status_led: ColorRect = %StatusLed
@onready var status_text: Label = %StatusText
@onready var counter_label: Label = %CounterLabel
@onready var timer_lbl: Label = %CounterLabel
@onready var status_lbl: Label = %StatusLabel
@onready var wallet: TokenWallet = get_node_or_null("%TokenWallet") as TokenWallet

var reel_rotation: float = 0.0
var tape_counter: float = 0.0
var _is_stopped: bool = true
var _reel_speed: float = 0.0
## Loaded and waiting for the `TapeDrop`: the counter shows the full time and does not run.
var _armed: bool = false
## A pause came in while armed: the drop leaves the tape paused.
var _armed_paused: bool = false
## The track was loaded paused for the drop, which resumes it.
var _owns_stream_pause: bool = false

const REEL_TARGET_SPEED: float = 180.0
const REEL_ACCEL: float = 720.0
const REEL_BRAKE: float = 400.0

func _ready() -> void:
	if play_pause_btn:
		play_pause_btn.pressed.connect(_on_toggle_play_pressed)
	_center_reels()
	_update_display()

## The reels spin around their own centre, so the pivot has to sit at the middle
## of the current size. It is computed here instead of being stored in the scene:
## an exported build silently drops the `pivot_offset` of these two nodes, which
## made the reels orbit their top-left corner instead of spinning in place.
func _center_reels() -> void:
	for reel: Control in [left_reel, right_reel]:
		if reel == null:
			continue
		reel.pivot_offset = reel.size * 0.5
		if not reel.resized.is_connected(_on_reel_resized):
			reel.resized.connect(_on_reel_resized)

## A late container layout pass can still resize the reels after _ready().
func _on_reel_resized() -> void:
	for reel: Control in [left_reel, right_reel]:
		if reel != null:
			reel.pivot_offset = reel.size * 0.5

func _process(delta: float) -> void:
	var target_speed: float = REEL_TARGET_SPEED if is_playing else 0.0
	var rate: float = REEL_ACCEL if is_playing else REEL_BRAKE
	_reel_speed = move_toward(_reel_speed, target_speed, delta * rate)

	if _reel_speed > 0.0:
		reel_rotation += delta * _reel_speed
		if left_reel:
			left_reel.rotation_degrees = reel_rotation
		if right_reel:
			right_reel.rotation_degrees = reel_rotation

	if is_playing:
		tape_counter += delta * 2.0
		elapsed_seconds += delta

		# Countdown listening timer
		if time_left > 0.0:
			time_left = max(0.0, time_left - delta)
			if time_left <= 10.0 and time_left > 9.0 and total_time >= 20.0:
				Tutorials.show_tip(&"tip_timer", "TUTORIAL_TIP_TIMER_TITLE", "TUTORIAL_TIP_TIMER_BODY", &"elvis_presley", AvatarCatalog.Pose.SAD)
			if time_left <= 0.0:
				if stop_stream_on_timeout:
					stop_playback(tr("GS_TIMEOUT"))
				else:
					pause_playback(tr("GS_TIMEOUT"))
				time_expired.emit()

	_update_display()

func _update_display() -> void:
	if cassette_body:
		if total_time > 0.0:
			cassette_body.progress = clampf(1.0 - (time_left / total_time), 0.0, 1.0)
		else:
			cassette_body.progress = 0.0

	if vu_meter:
		vu_meter.active = is_playing

	if is_playing:
		if status_led:
			status_led.color = Color(0.18, 0.8, 0.37, 1.0) # Green LED
		if status_text:
			status_text.text = tr("CP_PLAYING")
		if play_pause_btn:
			play_pause_btn.text = tr("CP_PAUSE_BTN")
			play_pause_btn.icon = UiIcons.PAUSE
	else:
		if status_led:
			if _is_stopped or time_left <= 0.0:
				status_led.color = Color(0.85, 0.2, 0.2, 1.0) # Red LED when expired/stopped
				if status_text:
					status_text.text = tr("CP_STOP")
			else:
				status_led.color = Color(1.0, 0.78, 0.0, 1.0) # Yellow LED when paused
				if status_text:
					status_text.text = tr("CP_READY") if _armed and not _armed_paused else tr("CP_PAUSED")
		if play_pause_btn:
			play_pause_btn.text = tr("CP_PLAY_BTN")
			play_pause_btn.icon = UiIcons.PLAY

	if counter_label:
		if total_time > 0.0 and time_left > 0.0:
			counter_label.text = "%03d" % int(ceil(time_left))
		elif total_time > 0.0 and time_left <= 0.0:
			counter_label.text = "000"
		else:
			counter_label.text = "%03d" % (int(tape_counter) % 999)

	# The line under the button carries context (a reason, "IN PAUSA" for a paused game); it must
	# never repeat what the LED line right above it already says.
	if status_lbl and status_text and status_lbl.text == status_text.text:
		status_lbl.text = ""

func _on_toggle_play_pressed() -> void:
	if _armed:
		return # the click itself asks the TapeDrop to start at once
	SoundManager.play_chip_clack()
	if is_playing:
		pause_playback("IN PAUSA")
	else:
		if time_left > 0.0:
			resume_playback(tr("CP_PLAYING"))

func start_playback(seconds: float = 30.0, stream_url: String = "") -> void:
	_clear_arm()
	total_time = seconds
	time_left = seconds
	elapsed_seconds = 0.0
	is_playing = true
	_is_stopped = false
	if status_lbl:
		status_lbl.text = tr("CP_PLAYING")
	if not stream_url.is_empty():
		AudioDirector.play_stream_url(stream_url)
	_update_display()

## Loads the tape without starting it: the counter shows `seconds` and waits, and a new track
## downloads paused. `drop_playback()` starts both at once. An empty `stream_url` leaves the
## track already playing alone (Classic keeps looping it into the bets).
func arm_playback(seconds: float, stream_url: String = "") -> void:
	var keeps_paused_track: bool = _owns_stream_pause and stream_url.is_empty()
	_clear_arm()
	total_time = seconds
	time_left = seconds
	elapsed_seconds = 0.0
	is_playing = false
	_is_stopped = false
	_armed = true
	_owns_stream_pause = keeps_paused_track
	if not stream_url.is_empty():
		AudioDirector.play_stream_url(stream_url)
		AudioDirector.pause_stream()
		_owns_stream_pause = true
	if status_lbl:
		status_lbl.text = ""
	_update_display()

## True while the tape is loaded and waiting for its drop.
func is_armed() -> bool:
	return _armed

## The tape drop: the countdown and the track start now, with a heavy clack and a bounce.
## A pause that arrived while armed keeps the tape paused; resuming starts it as usual.
func drop_playback() -> void:
	if not _armed:
		return
	_armed = false
	if _armed_paused:
		_armed_paused = false
		_update_display()
		return
	is_playing = true
	if _owns_stream_pause:
		_owns_stream_pause = false
		AudioDirector.resume_stream()
	if status_lbl:
		status_lbl.text = tr("CP_PLAYING")
	var fx: StingerJuice = JuiceProfile.resolve(juice).stinger
	if not Engine.is_editor_hint():
		SoundManager.play("chip_clack", fx.drop_clack_pitch, fx.drop_clack_db)
	pivot_offset = size * 0.5
	Juice.punch(self, fx.drop_punch)
	_update_display()

func _clear_arm() -> void:
	_armed = false
	_armed_paused = false
	_owns_stream_pause = false

func stop_playback(reason: String = "") -> void:
	_clear_arm()
	is_playing = false
	_is_stopped = true
	if status_lbl and not reason.is_empty():
		status_lbl.text = reason
	AudioDirector.stop_stream()
	_update_display()

func pause_playback(status_msg: String = "IN PAUSA") -> void:
	if _armed:
		_armed_paused = true
		if status_lbl:
			status_lbl.text = status_msg
		_update_display()
		return
	if not is_playing:
		return
	is_playing = false
	_is_stopped = false
	if status_lbl:
		status_lbl.text = status_msg
	AudioDirector.pause_stream()
	_update_display()

func resume_playback(status_msg: String = tr("CP_PLAYING")) -> void:
	if _armed:
		_armed_paused = false
		_update_display()
		return
	_owns_stream_pause = false
	if is_playing or time_left <= 0.0:
		return
	is_playing = true
	_is_stopped = false
	if status_lbl:
		status_lbl.text = status_msg
	AudioDirector.resume_stream()
	_update_display()

func play_insert_animation() -> void:
	pass

func play_eject_animation() -> void:
	pass
