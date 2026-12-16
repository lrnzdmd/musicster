@tool
class_name AchievementToast
extends PanelContainer

## The notification that announces an unlocked achievement (docs/ACHIEVEMENTS_PLAN.md §3.9): a
## non-blocking card in the top-right corner, owned by `Main`, that slides in, holds and fades.
## Toasts queue, so two unlocks in one reveal are announced one after the other; it never takes
## input. A ghost track shows its real name only now, because the player has just earned it. An
## achievement that gives an avatar shows the character too: its dark silhouette first, then the
## character itself with a flash, and "NUOVO AVATAR: <name>".
##
## It listens to `Progression.achievement_unlocked`; the look is the theme's (`AchievementToast`),
## the slide, hold and fade are `JuiceProfile.progression`, the sound is the `achievement_unlocked`
## entry of the SFX catalog.
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview): the preview shows the
## toast with the preview texts and "Show" plays it, no autoload involved.

@export_group("Juice override (this node only)")
## Local juice for this toast only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Brings the toast to life in the editor so its slide and look can be tuned without playing. The
## game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_name: String = "Orecchio Assoluto"
@export var preview_note: String = "♬"
@export_tool_button("Show", "Play") var _preview_show_button: Callable = _preview_show

@onready var _note: Label = %Note
@onready var _kicker: Label = %Kicker
@onready var _name: Label = %NameLabel
@onready var _avatar: AvatarSticker = %Avatar
@onready var _new_avatar: Label = %NewAvatar

var _queue: Array[AchievementDef] = []
var _busy: bool = false
var _rest_y: float = 0.0
var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview.sync(preview_enabled)
	if Engine.is_editor_hint():
		return
	modulate.a = 0.0
	visible = false
	Progression.achievement_unlocked.connect(announce)


## Queues the toast of `def`; it plays when the ones before it are done.
func announce(def: AchievementDef) -> void:
	_queue.append(def)
	if not _busy:
		_next()


func _next() -> void:
	if _queue.is_empty():
		_busy = false
		return
	_busy = true
	var def: AchievementDef = _queue.pop_front()
	var category_note: String = AchievementRow.CATEGORY_NOTES.get(def.category, "♪")
	await _play(tr(def.name_key), category_note, rewarded_avatar(def))
	await get_tree().create_timer(_fx().toast_gap_seconds).timeout
	_next()


## The avatar an achievement gives (its first `AvatarReward`), or null.
static func rewarded_avatar(def: AchievementDef) -> AvatarDef:
	for reward: UnlockReward in def.rewards:
		if reward is AvatarReward:
			var catalog: AvatarCatalog = AvatarCatalog.get_default()
			var id: StringName = (reward as AvatarReward).avatar_id
			return catalog.avatar(id) if catalog.has(id) else null
	return null


## Shows one toast and returns when it has faded. `character` is an avatar the achievement gives.
func _play(title: String, note: String, character: AvatarDef = null) -> void:
	_note.text = note
	_note.visible = character == null
	_avatar.visible = character != null
	_new_avatar.visible = character != null
	if character != null:
		_avatar.show_avatar(character, AvatarCatalog.get_default().frame_of(AvatarCatalog.Pose.CHEER), true)
		_new_avatar.text = tr("AVATAR_NEW") % tr(character.name_key)
	_kicker.text = tr("ACHIEVEMENTS_TOAST_KICKER")
	_name.text = title
	visible = true
	modulate = Color.WHITE
	await get_tree().process_frame
	pivot_offset = size * 0.5
	if _rest_y == 0.0:
		_rest_y = position.y
	var fx: ProgressionJuice = _fx()
	if not Engine.is_editor_hint():
		SoundManager.play("achievement_unlocked")
	Juice.tween_from(self, ^"position:y", _rest_y - fx.toast_slide_distance, _rest_y, fx.toast_in)
	Juice.pop(self, fx.toast_pop)
	Juice.flash(self, fx.toast_flash)
	if character != null:
		await get_tree().create_timer(fx.toast_avatar_reveal_delay).timeout
		if not is_inside_tree():
			return
		_avatar.show_avatar(character, AvatarCatalog.get_default().frame_of(AvatarCatalog.Pose.CHEER), false)
		_avatar.pivot_offset = _avatar.size * 0.5
		Juice.pop(_avatar, JuiceProfile.resolve(juice).seat.sticker_pose_pop)
		Juice.flash(_avatar, fx.toast_avatar_flash)
	await get_tree().create_timer(fx.toast_hold_seconds).timeout
	if not is_inside_tree():
		return
	var fade: Tween = Juice.tween_to(self, ^"modulate:a", 0.0, fx.toast_out)
	await fade.finished
	visible = false


func _fx() -> ProgressionJuice:
	return JuiceProfile.resolve(juice).progression


func _preview_values() -> Array:
	return [preview_name, preview_note]


func _apply_preview() -> void:
	if not is_node_ready():
		return
	_note.text = preview_note
	_note.visible = true
	_avatar.visible = false
	_new_avatar.visible = false
	_kicker.text = EditorPreview.tr_format(self, &"ACHIEVEMENTS_TOAST_KICKER", [])
	_name.text = preview_name
	visible = true
	modulate = Color.WHITE


func _preview_show() -> void:
	if not _preview.allows_action():
		return
	_play(preview_name, preview_note)
