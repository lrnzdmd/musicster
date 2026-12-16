extends Node

## Contract of the tutorials (`Tutorials`, `TutorialCatalog`, `docs/TUTORIAL_PLAN.md`).
##
## 1. The shipped catalog loads; a missing id is null; every def it ships has a unique id, a guide
##    free from the first launch, and keys on every page.
## 2. Every mode names its tutorial as "mode_" + its progression id.
## 3. `should_show`: only with the switch on, a def with pages, not dismissed, and never silent.
## 3b. A tip is shown once until reset, and the in-match bubble wears its guide in its pose.
## 4. "Non mostrare più" survives a save and load of the settings; "Rivedi i tutorial" clears it.
##
## Run: godot --headless --path godot res://tests/test_tutorials.tscn

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	SettingsManager.persistence_enabled = false
	SettingsManager.reset_to_defaults()
	_check_catalog()
	_check_mode_ids()
	_check_should_show()
	_check_tips()
	_check_persistence()
	await _check_modal()
	print("TUTORIALS RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_catalog() -> void:
	print("\n[GROUP] the shipped catalog")
	var catalog: TutorialCatalog = TutorialCatalog.get_default()
	check(catalog != null and ResourceLoader.exists(TutorialCatalog.DEFAULT_PATH), "the catalog loads")
	check(catalog.tutorial(&"no_such_tutorial") == null, "a missing id is null")
	var base: Array[StringName] = ProgressionConfig.get_default().base_avatars
	var ids: Dictionary = {}
	for entry: TutorialDef in catalog.tutorials:
		check(entry != null and entry.id != &"" and not ids.has(entry.id), "unique id %s" % [entry.id if entry else &"null"])
		if entry == null:
			continue
		ids[entry.id] = true
		check(base.has(entry.guide), "%s: guide %s is free from the first launch" % [entry.id, entry.guide])
		for page: TutorialPage in entry.pages:
			check(page != null and not page.title_key.is_empty() and not page.body_key.is_empty(),
				"%s: every page has a title and a body key" % entry.id)
			if page != null:
				check(tr(page.title_key) != page.title_key and tr(page.body_key) != page.body_key,
					"%s: %s is translated" % [entry.id, page.title_key])


func _check_mode_ids() -> void:
	print("\n[GROUP] every mode names its tutorial")
	var catalog: TutorialCatalog = TutorialCatalog.get_default()
	for mode_type: Variant in GameRules.modes:
		var mode: BaseGameMode = GameRules.modes[mode_type]
		check(mode.tutorial_id() == StringName("mode_" + String(mode.mode_id())),
			"%s -> %s" % [mode.mode_id(), mode.tutorial_id()])
		check(catalog.has(mode.tutorial_id()), "%s: catalog has def for %s" % [mode.mode_id(), mode.tutorial_id()])

	var screens: Array[StringName] = [
		&"screen_welcome",
		&"screen_play",
		&"screen_waiting_room",
		&"screen_collection",
		&"screen_deck_builder",
		&"screen_deck_view",
		&"screen_achievements",
		&"screen_avatars",
		&"screen_settings",
	]
	for s: StringName in screens:
		check(catalog.has(s), "catalog has screen def for %s" % s)


func _check_should_show() -> void:
	print("\n[GROUP] should_show")
	var saved_catalog: TutorialCatalog = Tutorials.catalog
	Tutorials.catalog = _fake_catalog()
	check(Tutorials.silent, "a headless run is silent")
	check(not Tutorials.should_show(&"with_pages"), "silent shows nothing")
	Tutorials.silent = false
	check(Tutorials.should_show(&"with_pages"), "a def with pages shows")
	check(not Tutorials.should_show(&"empty"), "a def without pages does not")
	check(not Tutorials.should_show(&"missing"), "a missing def does not")
	SettingsManager.tutorials_enabled = false
	check(not Tutorials.should_show(&"with_pages"), "the switch off shows nothing")
	SettingsManager.tutorials_enabled = true
	var emitted: Array[int] = [0]
	Tutorials.dismissed_changed.connect(func() -> void: emitted[0] += 1)
	Tutorials.dismiss(&"with_pages")
	Tutorials.dismiss(&"with_pages")
	check(not Tutorials.should_show(&"with_pages") and Tutorials.is_dismissed(&"with_pages"), "dismissed does not show")
	check(SettingsManager.tutorials_dismissed.size() == 1 and emitted[0] == 1, "dismissing twice records it once")
	Tutorials.reset_all()
	check(Tutorials.should_show(&"with_pages") and emitted[0] == 2, "reset shows it again")
	Tutorials.silent = true
	Tutorials.catalog = saved_catalog


func _check_tips() -> void:
	print("\n[GROUP] tips")
	var received: Array[StringName] = []
	var cb = func(tip_id: StringName, _t: String, _b: String, _g: StringName, _p: AvatarCatalog.Pose) -> void:
		received.append(tip_id)
	Tutorials.tip_requested.connect(cb)
	check(Tutorials.silent, "silent ignores tips")
	Tutorials.show_tip(&"test_tip", "TUTORIAL_TIP_BET_TITLE", "TUTORIAL_TIP_BET_BODY")
	check(received.is_empty(), "silent emitted nothing")
	Tutorials.silent = false
	Tutorials.show_tip(&"test_tip", "TUTORIAL_TIP_BET_TITLE", "TUTORIAL_TIP_BET_BODY")
	check(received.size() == 1 and received[0] == &"test_tip", "non-silent emits tip")
	check(Tutorials.is_dismissed(&"test_tip"), "showing tip dismisses it")
	Tutorials.show_tip(&"test_tip", "TUTORIAL_TIP_BET_TITLE", "TUTORIAL_TIP_BET_BODY")
	check(received.size() == 1, "dismissed tip does not show again")
	Tutorials.reset_all()
	Tutorials.show_tip(&"test_tip", "TUTORIAL_TIP_BET_TITLE", "TUTORIAL_TIP_BET_BODY")
	check(received.size() == 2, "reset allows tip to show again")
	var tip: TutorialTip = (load("res://scenes/ui/components/TutorialTip.tscn") as PackedScene).instantiate() as TutorialTip
	add_child(tip)
	Tutorials.reset_all()
	Tutorials.show_tip(&"test_tip", "TUTORIAL_TIP_BET_TITLE", "TUTORIAL_TIP_BET_BODY", &"slash", AvatarCatalog.Pose.CHEER)
	var sticker: AvatarSticker = tip.get_node(^"%Avatar") as AvatarSticker
	var guide: AvatarDef = Avatars.def_of(&"slash")
	check(tip.visible and sticker.avatar() == guide and (sticker.get_node(^"%Sprite") as TextureRect).texture == guide.frame(Avatars.frame_of(AvatarCatalog.Pose.CHEER)), "the in-match tip shows its guide in its pose")
	tip.queue_free()
	Tutorials.tip_requested.disconnect(cb)
	Tutorials.reset_all()
	Tutorials.silent = true


func _check_persistence() -> void:
	print("\n[GROUP] persistence")
	SettingsManager.tutorials_enabled = false
	SettingsManager.tutorials_dismissed.assign(["mode_classic", "screen_collection"])
	SettingsManager.persistence_enabled = true
	var backup: String = ""
	if FileAccess.file_exists(SettingsManager.SETTINGS_FILE_PATH):
		backup = FileAccess.get_file_as_string(SettingsManager.SETTINGS_FILE_PATH)
	SettingsManager.save_settings()
	SettingsManager.reset_to_defaults()
	check(SettingsManager.tutorials_enabled and SettingsManager.tutorials_dismissed.is_empty(), "defaults: on, none dismissed")
	SettingsManager.load_settings()
	check(not SettingsManager.tutorials_enabled, "the switch survives a reload")
	var expected: Array[String] = ["mode_classic", "screen_collection"]
	check(SettingsManager.tutorials_dismissed == expected,
		"the dismissed ids survive a reload (%s)" % [SettingsManager.tutorials_dismissed])
	if backup.is_empty():
		DirAccess.remove_absolute(SettingsManager.SETTINGS_FILE_PATH)
	else:
		var file: FileAccess = FileAccess.open(SettingsManager.SETTINGS_FILE_PATH, FileAccess.WRITE)
		file.store_string(backup)
		file.close()
	SettingsManager.persistence_enabled = false
	SettingsManager.reset_to_defaults()


func _check_modal() -> void:
	print("\n[GROUP] the modal")
	var container := Control.new()
	add_child(container)
	OverlayManager.modal_container = container
	check(Tutorials.show_intro(&"screen_welcome") == null, "silent: no intro opens by itself")
	var modal: TutorialModal = Tutorials.show_intro(&"screen_welcome", true)
	check(modal != null and OverlayManager.is_any_modal_open(), "a forced replay opens the modal")
	if modal == null:
		return
	await get_tree().process_frame
	var def: TutorialDef = modal.tutorial()
	var guide: AvatarSticker = modal.get_node("%Guide") as AvatarSticker
	var bubble: TutorialBubble = modal.get_node("%Bubble") as TutorialBubble
	var next_btn: Button = modal.get_node("%NextButton") as Button
	var back_btn: Button = modal.get_node("%BackButton") as Button
	check(guide.avatar() != null and guide.avatar().id == def.guide, "the guide wears its character")
	check(modal.dont_show_again(), "'Non mostrare più' starts ticked")
	check(not back_btn.visible and next_btn.text == tr("TUTORIAL_NEXT"), "page 1: no INDIETRO, AVANTI")
	check(bubble.is_typing(), "the first line types in")
	next_btn.pressed.emit()
	check(modal.page() == 0 and not bubble.is_typing(), "a click while typing shows the line whole")
	next_btn.pressed.emit()
	check(modal.page() == 1 and back_btn.visible, "AVANTI turns the page, INDIETRO appears")
	back_btn.pressed.emit()
	check(modal.page() == 0, "INDIETRO turns back")
	for i: int in def.pages.size() - 1:
		bubble.finish_typing()
		next_btn.pressed.emit()
	check(modal.page() == def.pages.size() - 1 and next_btn.text == tr("TUTORIAL_GOT_IT"), "the last page says HO CAPITO!")
	var last_pose: int = Avatars.frame_of(def.pages[-1].pose)
	check(guide.avatar() != null and guide.avatar().frame(last_pose) == (guide.get_node("%Sprite") as TextureRect).texture,
		"the guide strikes the page's pose")
	bubble.finish_typing()
	next_btn.pressed.emit()
	await modal.closed
	await get_tree().process_frame
	check(Tutorials.is_dismissed(&"screen_welcome"), "closing with the check ticked dismisses it")
	check(not OverlayManager.is_any_modal_open(), "the modal is gone")
	Tutorials.reset_all()
	modal = Tutorials.show_intro(&"screen_welcome", true)
	await get_tree().process_frame
	(modal.get_node("%DontShow") as SettingRow).checked = false
	modal.on_esc()
	await modal.closed
	await get_tree().process_frame
	check(not Tutorials.is_dismissed(&"screen_welcome"), "ESC with the check off keeps it for next time")
	OverlayManager.modal_container = null
	container.queue_free()


func _fake_catalog() -> TutorialCatalog:
	var page := TutorialPage.new()
	page.title_key = "T"
	page.body_key = "B"
	var with_pages := TutorialDef.new()
	with_pages.id = &"with_pages"
	with_pages.pages.append(page)
	var empty := TutorialDef.new()
	empty.id = &"empty"
	var fake := TutorialCatalog.new()
	fake.tutorials.append(with_pages)
	fake.tutorials.append(empty)
	return fake
