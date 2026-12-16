@tool
class_name TutorialTip
extends PanelContainer

## Non-modal tutorial tip bubble shown during match events (docs/TUTORIAL_PLAN.md §2).
## Owned by Main (ToastLayer), never takes input, auto-dismisses after a short hold.

@export_group("Juice override (this node only)")
@export var juice: JuiceProfile

@onready var _avatar: AvatarSticker = %Avatar
@onready var _title: Label = %TitleLabel
@onready var _body: Label = %BodyLabel

var _busy: bool = false
var _queue: Array[Dictionary] = []


func _j() -> TutorialJuice:
	return JuiceProfile.resolve(juice).tutorial


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if Engine.is_editor_hint():
		return
	modulate.a = 0.0
	visible = false
	Tutorials.tip_requested.connect(_on_tip_requested)


func _on_tip_requested(tip_id: StringName, title_key: String, body_key: String, guide: StringName, pose: AvatarCatalog.Pose) -> void:
	_queue.append({
		"id": tip_id,
		"title": title_key,
		"body": body_key,
		"guide": guide,
		"pose": pose,
	})
	if not _busy:
		_show_next()


func _show_next() -> void:
	if _queue.is_empty():
		_busy = false
		return
	_busy = true
	var item: Dictionary = _queue.pop_front()
	_title.text = tr(item.title)
	_body.text = tr(item.body)
	if _avatar != null:
		var adef: AvatarDef = Avatars.def_of(item.guide)
		if adef != null:
			_avatar.show_avatar(adef, Avatars.frame_of(item.pose))
	visible = true
	modulate.a = 0.0
	var j: TutorialJuice = _j()
	var tween: Tween = create_tween()
	j.tip_in.tween_property(tween, self, ^"modulate:a", 1.0)
	tween.tween_interval(j.tip_hold)
	j.tip_out.tween_property(tween, self, ^"modulate:a", 0.0)
	tween.tween_callback(func() -> void:
		visible = false
		_show_next()
	)
