@tool
class_name AvatarCameo
extends Control

## A character walking onto the main menu now and then: one of the player's unlocked avatars
## slides in from the right edge, jumps, and slides back out. The waits and the motion are
## `ScreenJuice` ("Lobby cameo"); the sticker's size is the `Sticker` node of the scene.
## Takes no input. Inert in the editor.

@export_group("Juice override (this node only)")
## Local juice for this node only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

var _timer: SceneTreeTimer = null
var _running: bool = false

@onready var _sticker: AvatarSticker = %Sticker


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sticker.visible = false
	if Engine.is_editor_hint():
		return
	_schedule()


func _fx() -> ScreenJuice:
	return JuiceProfile.resolve(juice).screens


func _schedule() -> void:
	var fx: ScreenJuice = _fx()
	_timer = get_tree().create_timer(randf_range(fx.cameo_wait_min, maxf(fx.cameo_wait_min, fx.cameo_wait_max)))
	_timer.timeout.connect(play)


## One visit now: a random unlocked character comes in, poses and leaves; the next is scheduled.
func play() -> void:
	if not is_inside_tree() or _running:
		return
	var pool: Array[AvatarDef] = Avatars.unlocked()
	if pool.is_empty():
		_schedule()
		return
	_running = true
	var catalog: AvatarCatalog = AvatarCatalog.get_default()
	var character: AvatarDef = pool[randi() % pool.size()]
	_sticker.show_avatar(character, catalog.frame_of(AvatarCatalog.Pose.IDLE))
	var rest_x: float = size.x - _sticker.size.x
	var out_x: float = size.x + _sticker.size.x
	_sticker.position.x = out_x
	_sticker.visible = true
	var fx: ScreenJuice = _fx()
	var tween: Tween = create_tween()
	fx.cameo_in.tween_property(tween, _sticker, ^"position:x", rest_x)
	tween.tween_callback(func() -> void: _sticker.set_frame(catalog.frame_of(AvatarCatalog.Pose.CHEER)))
	tween.tween_interval(fx.cameo_hold)
	fx.cameo_out.tween_property(tween, _sticker, ^"position:x", out_x)
	tween.tween_callback(_done)


func _done() -> void:
	_sticker.visible = false
	_running = false
	_schedule()


func is_playing() -> bool:
	return _running