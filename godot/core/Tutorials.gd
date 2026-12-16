extends Node

## The tutorials (`TutorialCatalog`, `data/tutorials/catalog.tres`): which one may show now, and the
## player's "Non mostrare più". The twin of `Avatars`; the plan is `docs/TUTORIAL_PLAN.md`.
##
## - A **mode** names its tutorial (`BaseGameMode.tutorial_id()`), a **screen** declares one.
## - A tutorial the player dismissed is saved by id in `SettingsManager.tutorials_dismissed`; the
##   switch "Mostra i tutorial" is `SettingsManager.tutorials_enabled`, "Rivedi i tutorial" is
##   `reset_all()`.
## - A headless run (the tests, a dedicated tool) never shows one: `silent`.

## The dismissed set changed (a tutorial dismissed, or all of them reset).
signal dismissed_changed
## A non-modal match tip was requested.
signal tip_requested(tip_id: StringName, title_key: String, body_key: String, guide: StringName, pose: AvatarCatalog.Pose)

var catalog: TutorialCatalog = null
## True in a headless run: `should_show` is always false, so no suite meets a modal.
var silent: bool = false


func _ready() -> void:
	catalog = TutorialCatalog.get_default()
	silent = DisplayServer.get_name() == "headless"


func def_of(id: StringName) -> TutorialDef:
	return catalog.tutorial(id) if catalog != null else null


## True when the tutorial `id` should open now: the switch is on, it exists with at least one page,
## and the player has not dismissed it.
func should_show(id: StringName) -> bool:
	if silent or not SettingsManager.tutorials_enabled:
		return false
	var found: TutorialDef = def_of(id)
	return found != null and not found.pages.is_empty() and not is_dismissed(id)


## Opens the tutorial `id` as a `TutorialModal` when `should_show` says so, or always with `force`
## (the replay buttons). Returns the modal, or null when nothing opened.
func show_intro(id: StringName, force: bool = false) -> TutorialModal:
	var found: TutorialDef = def_of(id)
	if found == null or found.pages.is_empty():
		return null
	if not force and not should_show(id):
		return null
	var modal: TutorialModal = TutorialModal.make(found)
	OverlayManager.push_modal(modal)
	return modal


## Shows a non-modal match tip if not dismissed yet. Never pauses or blocks input.
func show_tip(tip_id: StringName, title_key: String, body_key: String, guide: StringName = &"elvis_presley", pose: AvatarCatalog.Pose = AvatarCatalog.Pose.IDLE) -> void:
	if silent or not SettingsManager.tutorials_enabled or is_dismissed(tip_id):
		return
	dismiss(tip_id)
	tip_requested.emit(tip_id, title_key, body_key, guide, pose)


func is_dismissed(id: StringName) -> bool:
	return SettingsManager.tutorials_dismissed.has(String(id))


## "Non mostrare più": the tutorial `id` never opens again by itself (a replay still can).
func dismiss(id: StringName) -> void:
	if id == &"" or is_dismissed(id):
		return
	SettingsManager.tutorials_dismissed.append(String(id))
	SettingsManager.save_settings()
	dismissed_changed.emit()
	var progress = get_node_or_null("/root/Progression")
	if progress != null:
		progress.set_stat(ProgressStats.TUTORIALS_COMPLETED, SettingsManager.tutorials_dismissed.size())


## "Rivedi i tutorial": every tutorial opens again the next time its mode or screen does.
func reset_all() -> void:
	if SettingsManager.tutorials_dismissed.is_empty():
		return
	SettingsManager.tutorials_dismissed.clear()
	SettingsManager.save_settings()
	dismissed_changed.emit()
