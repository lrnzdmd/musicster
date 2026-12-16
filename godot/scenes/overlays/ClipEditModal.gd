class_name ClipEditModal
extends BaseModal

## Chooses the moment of one of the player's own MP3s that a match plays (docs/LOCAL_MUSIC_PLAN.md,
## Phase 4). The song is a `ClipTimeline`: the player drags the clip window, listens from its
## start, or sets it back to automatic (around the middle, a little different each draw).
## `clip_chosen` carries the start in milliseconds, -1 for automatic (the builder swaps the card
## for a copy, one undo step).
##   ClipEditModal.edit(card, _on_clip_chosen)

signal clip_chosen(card: Card, start_ms: int)

const CLIP_PROFILE: LocalClipProfile = preload("res://data/local_music/default_clip.tres")

@onready var header: ModalHeader = %Header
@onready var _song_lbl: Label = %SongLabel
@onready var _hint_lbl: Label = %HintLabel
@onready var _timeline: ClipTimeline = %ClipTimeline
@onready var _range_lbl: Label = %RangeLabel
@onready var _listen_btn: Button = %ListenButton
@onready var _auto_btn: Button = %AutoButton
@onready var _cancel_btn: Button = %CancelButton
@onready var _confirm_btn: Button = %ConfirmButton
@onready var _preview: PreviewPlayer = %PreviewPlayer

var _card: Card = null
var _duration_ms: int = 0
## The start being edited: -1 while automatic.
var _start_ms: int = -1


func _ready() -> void:
	super._ready()
	header.close_pressed.connect(close)
	_cancel_btn.pressed.connect(close)
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	_auto_btn.pressed.connect(_on_auto_pressed)
	_listen_btn.pressed.connect(_on_listen_pressed)
	_timeline.window_moved.connect(_on_window_moved)
	_preview.playing_changed.connect(func(_c: Card, _playing: bool) -> void: _refresh())
	_apply()


## Pushes the modal for the local `card`; `on_chosen(card, start_ms)` runs when the player confirms.
static func edit(card: Card, on_chosen: Callable) -> ClipEditModal:
	var modal: ClipEditModal = preload("res://scenes/overlays/ClipEditModal.tscn").instantiate() as ClipEditModal
	modal.setup(card)
	modal.clip_chosen.connect(on_chosen)
	OverlayManager.push_modal(modal)
	return modal


func setup(card: Card) -> void:
	_card = card
	_start_ms = card.clip_start_ms
	_duration_ms = song_length_ms(card)
	if is_node_ready():
		_apply()


## The song's length: exact from the file when it is there (the scan only estimated it), the
## card's otherwise.
static func song_length_ms(card: Card) -> int:
	if not card.is_missing_file():
		var stream: AudioStreamMP3 = AudioStreamMP3.new()
		stream.data = FileAccess.get_file_as_bytes(card.local_path)
		if stream.get_length() > 0.0:
			return roundi(stream.get_length() * 1000.0)
	return card.duration_ms


func _apply() -> void:
	if _card == null:
		return
	_song_lbl.text = "%s — %s" % [_card.title, _card.artist]
	var shown: int = _start_ms if _start_ms >= 0 else ClipPicker.automatic_start(_duration_ms, CLIP_PROFILE)
	_timeline.setup(_duration_ms, shown, ClipPicker.clip_length_ms(CLIP_PROFILE), ClipPicker.reach_ms(_start_ms, CLIP_PROFILE))
	_refresh()


func _refresh() -> void:
	var start: int = _timeline.get_window_start()
	var length: int = ClipPicker.clip_length_ms(CLIP_PROFILE)
	if _card.is_missing_file():
		_hint_lbl.text = tr("DB_CLIP_MISSING")
	elif _start_ms < 0:
		_hint_lbl.text = tr("DB_CLIP_HINT_AUTO") % roundi(CLIP_PROFILE.jitter_seconds)
	else:
		_hint_lbl.text = tr("DB_CLIP_HINT_MANUAL")
	_range_lbl.text = tr("DB_CLIP_RANGE") % [TrackRow.format_time(start), TrackRow.format_time(mini(start + length, _duration_ms)), roundi(mini(length, _duration_ms) / 1000.0)]
	_listen_btn.disabled = _card.is_missing_file()
	_listen_btn.text = tr("DB_CLIP_STOP") if _preview.current_card != null else tr("DB_CLIP_LISTEN")
	_auto_btn.disabled = _start_ms < 0


func _process(_delta: float) -> void:
	# The playhead follows the audition; it hides when nothing plays.
	if _timeline == null:
		return
	var listening: bool = _preview.current_card != null and AudioDirector.has_stream()
	_timeline.set_playhead(roundi(AudioDirector.get_playback_position() * 1000.0) if listening else -1)


func _on_window_moved(start_ms: int) -> void:
	_start_ms = start_ms
	_timeline.setup(_duration_ms, start_ms, ClipPicker.clip_length_ms(CLIP_PROFILE), ClipPicker.reach_ms(_start_ms, CLIP_PROFILE))
	if _preview.current_card != null:
		AudioDirector.seek(start_ms / 1000.0)
	_refresh()


func _on_auto_pressed() -> void:
	SoundManager.play_chip_clack()
	_start_ms = -1
	_apply()
	if _preview.current_card != null:
		AudioDirector.seek(_timeline.get_window_start() / 1000.0)


## Listens from the window start (the file plays in RAM, at preview volume), or stops.
func _on_listen_pressed() -> void:
	if _preview.current_card != null:
		_preview.stop()
		return
	_preview.play(_card)
	AudioDirector.seek(_timeline.get_window_start() / 1000.0)


func _on_confirm_pressed() -> void:
	SoundManager.play_card_place()
	clip_chosen.emit(_card, _start_ms)
	close()
