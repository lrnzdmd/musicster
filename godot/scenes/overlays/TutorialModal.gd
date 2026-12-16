class_name TutorialModal
extends BaseModal

## A tutorial told by a guide character (`TutorialDef`, `docs/TUTORIAL_PLAN.md`): the guide's
## sticker strikes each page's pose, its speech bubble says the page, the pips show where the player
## is. INDIETRO / AVANTI turn the pages, HO CAPITO! closes on the last one. Closing in any way (ESC
## too) with "Non mostrare più" ticked, the default, dismisses the tutorial (`Tutorials.dismiss`).
##
## Open it with `Tutorials.show_intro(id)`. The guide's walk-in and the page turns are
## `TutorialJuice`. Not `@tool` (no modal is): its parts preview in the editor on their own
## (`AvatarSticker`, `TutorialBubble`, `PagePips`), the whole modal in `tools/dev/ui_render.gd`.

const SCENE_PATH: String = "res://scenes/overlays/TutorialModal.tscn"

var _def: TutorialDef = null
var _page: int = 0

@onready var _guide: AvatarSticker = %Guide
@onready var _guide_name: Label = %GuideName
@onready var _bubble: TutorialBubble = %Bubble
@onready var _diorama_slot: Control = %DioramaSlot
@onready var _pips: PagePips = %Pips
@onready var _dont_show: SettingRow = %DontShow
@onready var _back_btn: Button = %BackButton
@onready var _next_btn: Button = %NextButton


## A modal for `def`, not yet pushed.
static func make(def: TutorialDef) -> TutorialModal:
	var modal: TutorialModal = (load(SCENE_PATH) as PackedScene).instantiate() as TutorialModal
	modal.setup(def)
	return modal


func _ready() -> void:
	super._ready()
	_back_btn.pressed.connect(_turn.bind(-1))
	_next_btn.pressed.connect(_on_next_pressed)
	closed.connect(_on_closed)
	var guide: AvatarDef = Avatars.def_of(_def.guide) if _def != null else null
	_guide_name.text = tr(guide.name_key) if guide != null else ""
	_show_page()
	_walk_in.call_deferred()
	_next_btn.grab_focus.call_deferred()


func setup(def: TutorialDef) -> void:
	_def = def
	_page = 0


func tutorial() -> TutorialDef:
	return _def


func page() -> int:
	return _page


## True while "Non mostrare più" is ticked.
func dont_show_again() -> bool:
	return _dont_show.checked


func _tutorial_fx() -> TutorialJuice:
	return JuiceProfile.resolve(juice).tutorial


func _page_count() -> int:
	return _def.pages.size() if _def != null else 0


## The guide's sticker walks in from the left of its place (after layout, so its place is known).
func _walk_in() -> void:
	var fx: TutorialJuice = _tutorial_fx()
	var rest_x: float = _guide.position.x
	_guide.position.x = rest_x - fx.guide_slide_distance
	Juice.tween_to(_guide, ^"position:x", rest_x, fx.guide_in)


func _turn(step: int) -> void:
	var target: int = clampi(_page + step, 0, maxi(_page_count() - 1, 0))
	if target == _page:
		return
	_page = target
	SoundManager.play("chip_clack")
	_show_page()


func _on_next_pressed() -> void:
	# A click while the line types shows it whole, like any dialogue box.
	if _bubble.is_typing():
		_bubble.finish_typing()
		return
	if _page >= _page_count() - 1:
		SoundManager.play("star_sparkle")
		close()
	else:
		_turn(1)


func _show_page() -> void:
	if _page_count() == 0:
		return
	var page_def: TutorialPage = _def.pages[_page]
	_guide.show_avatar(Avatars.def_of(_def.guide), Avatars.frame_of(page_def.pose))
	_guide.set_sad(page_def.pose == AvatarCatalog.Pose.SAD)
	_bubble.say(tr(page_def.title_key), tr(page_def.body_key))
	_pips.visible = _page_count() > 1
	_pips.show_page(_page, _page_count())
	_back_btn.visible = _page > 0
	var last: bool = _page >= _page_count() - 1
	_next_btn.text = tr("TUTORIAL_GOT_IT") if last else tr("TUTORIAL_NEXT")
	_show_diorama(page_def.diorama)


func _show_diorama(scene: PackedScene) -> void:
	for child: Node in _diorama_slot.get_children():
		child.queue_free()
	_diorama_slot.visible = scene != null
	if scene == null:
		return
	_diorama_slot.add_child(scene.instantiate())
	_diorama_slot.modulate.a = 0.0
	Juice.tween_to(_diorama_slot, ^"modulate:a", 1.0, _tutorial_fx().diorama_in)


func _on_closed() -> void:
	if _def != null and dont_show_again():
		Tutorials.dismiss(_def.id)
