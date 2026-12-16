@tool
extends SceneTree

func _init() -> void:
	print("Building TutorialCatalog...")
	var catalog := TutorialCatalog.new()

	# --- SCREENS ---
	catalog.tutorials.append(_make_def(&"screen_welcome", &"hippie_singer", [
		_make_page("TUTORIAL_SCREEN_WELCOME_1_TITLE", "TUTORIAL_SCREEN_WELCOME_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_SCREEN_WELCOME_2_TITLE", "TUTORIAL_SCREEN_WELCOME_2_BODY", AvatarCatalog.Pose.TURN),
		_make_page("TUTORIAL_SCREEN_WELCOME_3_TITLE", "TUTORIAL_SCREEN_WELCOME_3_BODY", AvatarCatalog.Pose.TURN),
		_make_page("TUTORIAL_SCREEN_WELCOME_4_TITLE", "TUTORIAL_SCREEN_WELCOME_4_BODY", AvatarCatalog.Pose.CHEER),
	]))

	catalog.tutorials.append(_make_def(&"screen_play", &"hippie_singer", [
		_make_page("TUTORIAL_SCREEN_PLAY_1_TITLE", "TUTORIAL_SCREEN_PLAY_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_SCREEN_PLAY_2_TITLE", "TUTORIAL_SCREEN_PLAY_2_BODY", AvatarCatalog.Pose.TURN),
	]))

	catalog.tutorials.append(_make_def(&"screen_waiting_room", &"hippie_singer", [
		_make_page("TUTORIAL_SCREEN_WAITING_ROOM_1_TITLE", "TUTORIAL_SCREEN_WAITING_ROOM_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_SCREEN_WAITING_ROOM_2_TITLE", "TUTORIAL_SCREEN_WAITING_ROOM_2_BODY", AvatarCatalog.Pose.CHEER),
	]))

	catalog.tutorials.append(_make_def(&"screen_collection", &"john_lennon", [
		_make_page("TUTORIAL_SCREEN_COLLECTION_1_TITLE", "TUTORIAL_SCREEN_COLLECTION_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_SCREEN_COLLECTION_2_TITLE", "TUTORIAL_SCREEN_COLLECTION_2_BODY", AvatarCatalog.Pose.TURN),
		_make_page("TUTORIAL_SCREEN_COLLECTION_3_TITLE", "TUTORIAL_SCREEN_COLLECTION_3_BODY", AvatarCatalog.Pose.CHEER),
	]))

	catalog.tutorials.append(_make_def(&"screen_deck_builder", &"john_lennon", [
		_make_page("TUTORIAL_SCREEN_DECK_BUILDER_1_TITLE", "TUTORIAL_SCREEN_DECK_BUILDER_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_SCREEN_DECK_BUILDER_2_TITLE", "TUTORIAL_SCREEN_DECK_BUILDER_2_BODY", AvatarCatalog.Pose.TURN),
		_make_page("TUTORIAL_SCREEN_DECK_BUILDER_3_TITLE", "TUTORIAL_SCREEN_DECK_BUILDER_3_BODY", AvatarCatalog.Pose.CHEER),
	]))

	catalog.tutorials.append(_make_def(&"screen_deck_view", &"john_lennon", [
		_make_page("TUTORIAL_SCREEN_DECK_VIEW_1_TITLE", "TUTORIAL_SCREEN_DECK_VIEW_1_BODY", AvatarCatalog.Pose.IDLE),
	]))

	catalog.tutorials.append(_make_def(&"screen_achievements", &"john_lennon", [
		_make_page("TUTORIAL_SCREEN_ACHIEVEMENTS_1_TITLE", "TUTORIAL_SCREEN_ACHIEVEMENTS_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_SCREEN_ACHIEVEMENTS_2_TITLE", "TUTORIAL_SCREEN_ACHIEVEMENTS_2_BODY", AvatarCatalog.Pose.CHEER),
	]))

	catalog.tutorials.append(_make_def(&"screen_avatars", &"john_lennon", [
		_make_page("TUTORIAL_SCREEN_AVATARS_1_TITLE", "TUTORIAL_SCREEN_AVATARS_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_SCREEN_AVATARS_2_TITLE", "TUTORIAL_SCREEN_AVATARS_2_BODY", AvatarCatalog.Pose.CHEER),
	]))

	catalog.tutorials.append(_make_def(&"screen_settings", &"hippie_singer", [
		_make_page("TUTORIAL_SCREEN_SETTINGS_1_TITLE", "TUTORIAL_SCREEN_SETTINGS_1_BODY", AvatarCatalog.Pose.IDLE),
	]))

	# --- MODES ---
	catalog.tutorials.append(_make_def(&"mode_classic", &"elvis_presley", [
		_make_page("TUTORIAL_MODE_CLASSIC_1_TITLE", "TUTORIAL_MODE_CLASSIC_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_MODE_CLASSIC_2_TITLE", "TUTORIAL_MODE_CLASSIC_2_BODY", AvatarCatalog.Pose.TURN),
		_make_page("TUTORIAL_MODE_CLASSIC_3_TITLE", "TUTORIAL_MODE_CLASSIC_3_BODY", AvatarCatalog.Pose.TURN),
		_make_page("TUTORIAL_MODE_CLASSIC_4_TITLE", "TUTORIAL_MODE_CLASSIC_4_BODY", AvatarCatalog.Pose.CHEER),
	]))

	catalog.tutorials.append(_make_def(&"mode_pro", &"elvis_presley", [
		_make_page("TUTORIAL_MODE_PRO_1_TITLE", "TUTORIAL_MODE_PRO_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_MODE_PRO_2_TITLE", "TUTORIAL_MODE_PRO_2_BODY", AvatarCatalog.Pose.TURN),
	]))

	catalog.tutorials.append(_make_def(&"mode_expert", &"elvis_presley", [
		_make_page("TUTORIAL_MODE_EXPERT_1_TITLE", "TUTORIAL_MODE_EXPERT_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_MODE_EXPERT_2_TITLE", "TUTORIAL_MODE_EXPERT_2_BODY", AvatarCatalog.Pose.SAD),
	]))

	catalog.tutorials.append(_make_def(&"mode_musicquiz", &"freddie_mercury", [
		_make_page("TUTORIAL_MODE_MUSICQUIZ_1_TITLE", "TUTORIAL_MODE_MUSICQUIZ_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_MODE_MUSICQUIZ_2_TITLE", "TUTORIAL_MODE_MUSICQUIZ_2_BODY", AvatarCatalog.Pose.CHEER),
	]))

	catalog.tutorials.append(_make_def(&"mode_musicabanda", &"david_bowie", [
		_make_page("TUTORIAL_MODE_MUSICABANDA_1_TITLE", "TUTORIAL_MODE_MUSICABANDA_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_MODE_MUSICABANDA_2_TITLE", "TUTORIAL_MODE_MUSICABANDA_2_BODY", AvatarCatalog.Pose.TURN),
	]))

	catalog.tutorials.append(_make_def(&"mode_musicabandahardcore", &"david_bowie", [
		_make_page("TUTORIAL_MODE_MUSICABANDAHARDCORE_1_TITLE", "TUTORIAL_MODE_MUSICABANDAHARDCORE_1_BODY", AvatarCatalog.Pose.TURN),
	]))

	catalog.tutorials.append(_make_def(&"mode_bersaglio", &"michael_jackson", [
		_make_page("TUTORIAL_MODE_BERSAGLIO_1_TITLE", "TUTORIAL_MODE_BERSAGLIO_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_MODE_BERSAGLIO_2_TITLE", "TUTORIAL_MODE_BERSAGLIO_2_BODY", AvatarCatalog.Pose.CHEER),
	]))

	catalog.tutorials.append(_make_def(&"mode_decade", &"michael_jackson", [
		_make_page("TUTORIAL_MODE_DECADE_1_TITLE", "TUTORIAL_MODE_DECADE_1_BODY", AvatarCatalog.Pose.IDLE),
	]))

	catalog.tutorials.append(_make_def(&"mode_primaodopo", &"michael_jackson", [
		_make_page("TUTORIAL_MODE_PRIMAODOPO_1_TITLE", "TUTORIAL_MODE_PRIMAODOPO_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_MODE_PRIMAODOPO_2_TITLE", "TUTORIAL_MODE_PRIMAODOPO_2_BODY", AvatarCatalog.Pose.CHEER),
	]))

	catalog.tutorials.append(_make_def(&"mode_survival", &"elvis_presley", [
		_make_page("TUTORIAL_MODE_SURVIVAL_1_TITLE", "TUTORIAL_MODE_SURVIVAL_1_BODY", AvatarCatalog.Pose.SAD),
	]))

	catalog.tutorials.append(_make_def(&"mode_sharedtimeline", &"elvis_presley", [
		_make_page("TUTORIAL_MODE_SHAREDTIMELINE_1_TITLE", "TUTORIAL_MODE_SHAREDTIMELINE_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_MODE_SHAREDTIMELINE_2_TITLE", "TUTORIAL_MODE_SHAREDTIMELINE_2_BODY", AvatarCatalog.Pose.TURN),
	]))

	catalog.tutorials.append(_make_def(&"mode_timeattack", &"elvis_presley", [
		_make_page("TUTORIAL_MODE_TIMEATTACK_1_TITLE", "TUTORIAL_MODE_TIMEATTACK_1_BODY", AvatarCatalog.Pose.TURN),
	]))

	catalog.tutorials.append(_make_def(&"mode_enemychoice", &"elvis_presley", [
		_make_page("TUTORIAL_MODE_ENEMYCHOICE_1_TITLE", "TUTORIAL_MODE_ENEMYCHOICE_1_BODY", AvatarCatalog.Pose.TURN),
	]))

	catalog.tutorials.append(_make_def(&"mode_teams", &"elvis_presley", [
		_make_page("TUTORIAL_MODE_TEAMS_1_TITLE", "TUTORIAL_MODE_TEAMS_1_BODY", AvatarCatalog.Pose.CHEER),
	]))

	catalog.tutorials.append(_make_def(&"mode_handsort", &"elvis_presley", [
		_make_page("TUTORIAL_MODE_HANDSORT_1_TITLE", "TUTORIAL_MODE_HANDSORT_1_BODY", AvatarCatalog.Pose.TURN),
	]))

	catalog.tutorials.append(_make_def(&"mode_introflash", &"freddie_mercury", [
		_make_page("TUTORIAL_MODE_INTROFLASH_1_TITLE", "TUTORIAL_MODE_INTROFLASH_1_BODY", AvatarCatalog.Pose.IDLE),
		_make_page("TUTORIAL_MODE_INTROFLASH_2_TITLE", "TUTORIAL_MODE_INTROFLASH_2_BODY", AvatarCatalog.Pose.CHEER),
	]))

	var err: Error = ResourceSaver.save(catalog, TutorialCatalog.DEFAULT_PATH)
	if err == OK:
		print("Successfully saved TutorialCatalog to ", TutorialCatalog.DEFAULT_PATH)
	else:
		push_error("Failed to save TutorialCatalog: %d" % err)
	quit(0 if err == OK else 1)


func _make_page(title: String, body: String, pose: AvatarCatalog.Pose) -> TutorialPage:
	var page := TutorialPage.new()
	page.title_key = title
	page.body_key = body
	page.pose = pose
	return page


func _make_def(id: StringName, guide: StringName, pages: Array[TutorialPage]) -> TutorialDef:
	var def := TutorialDef.new()
	def.id = id
	def.guide = guide
	def.pages.assign(pages)
	return def
