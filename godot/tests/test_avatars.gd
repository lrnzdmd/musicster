extends Node

## Contract of the avatars (`Avatars`, `AvatarCatalog`, `AvatarSticker`, `AvatarPickerModal`).
##
## 1. The shipped catalog: every character has its name and four poses, the first is the default,
##    an unknown id resolves to it.
## 2. Whose avatar a seat wears: the roster's, a stable unlocked one for a bot, the local one for
##    a peer the roster does not name.
## 3. Unlocks: every avatar is open while the unlocks are not enforced; enforced, only the base
##    and the earned ones, and a locked one names its achievement.
## 4. The seat's sticker changes pose with the turn and the status.
## 5. The picker shows a locked character as a silhouette with a "?" that cannot be picked, and
##    picking an unlocked one saves it; a modal opened on top draws over its stickers.
## 6. The podium wears the stickers: the winner kneels, a name it cannot match keeps the disc.
## 7. The roster and bot rows show only the face, clipped to the disc.
## 8. Reactions: a seat shows a pose for a moment, sad slumps; the turn banner wears the character;
##    the waiting room's band jumps for a ready player; a chat line wears its sender's face.
## 9. Collection: the toast names the avatar an achievement gives, wins are counted per character,
##    the musician of the day is stable for a day and its win is counted.
## 10. The podium's last place slumps; the lobby cameo brings a character on and off.
##
## Run: godot --headless --path godot res://tests/test_avatars.tscn

const SCRATCH: String = "user://test_avatars_progression.json"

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
	_check_peers()
	var config: ProgressionConfig = _check_unlocks()
	await _check_seat()
	await _check_picker(config)
	await _check_podium()
	_check_face_disc()
	await _check_reactions()
	_check_collection()
	await _check_podium_last_and_cameo()
	DirAccess.remove_absolute(SCRATCH)
	print("AVATARS RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_catalog() -> void:
	print("\n[GROUP] the shipped catalog")
	var catalog: AvatarCatalog = AvatarCatalog.get_default()
	check(catalog.avatars.size() == 19, "nineteen characters (%d)" % catalog.avatars.size())
	var complete: bool = true
	var named: bool = true
	for def: AvatarDef in catalog.avatars:
		complete = complete and def.frames.size() == 4 and not def.frames.has(null)
		named = named and tr(def.name_key) != def.name_key
	check(complete, "every character has four poses")
	check(named, "every character has a translated name")
	check(Avatars.local_avatar == catalog.default_avatar().id, "a new player wears the first character")
	check(Avatars.resolve(&"nobody") == catalog.default_avatar().id, "an unknown id is the default")
	check(Avatars.resolve(&"slash") == &"slash", "a known id is kept")
	check(catalog.avatars[0].frame(9) == catalog.avatars[0].frames[0], "a missing pose falls back to the first")
	var poses: Array[int] = []
	for pose: int in AvatarCatalog.Pose.size():
		poses.append(catalog.frame_of(pose as AvatarCatalog.Pose))
	check(poses == [0, 2, 1, 3, 3], "idle stands, the turn points, a cheer jumps, the winner kneels, the sad one too")
	for id: StringName in ProgressionConfig.new().base_avatars:
		check(catalog.has(id), "the free avatar %s exists" % id)
	for def: AchievementDef in AchievementCatalog.get_default().enabled_defs():
		for reward: UnlockReward in def.rewards:
			if reward is AvatarReward:
				var id: StringName = (reward as AvatarReward).avatar_id
				check(catalog.has(id), "%s rewards an avatar that exists (%s)" % [def.id, id])
				check(reward.describe().contains(tr(catalog.avatar(id).name_key)), "and names it by its name")


func _check_peers() -> void:
	print("\n[GROUP] whose avatar a seat wears")
	var saved: Dictionary = NetworkManager.players
	NetworkManager.players = {7: {"name": "Guest", "avatar": "slash"}, 8: {"name": "Bot", "is_bot": true}, 9: {"name": "Old"}}
	check(Avatars.def_for_peer(7).id == &"slash", "a player wears the avatar of their roster entry")
	check(Avatars.def_for_peer(8) == Avatars.def_for_peer(8) and Avatars.def_for_peer(8) != null, "a bot wears a stable avatar")
	check(Avatars.unlocked().has(Avatars.def_for_peer(8)), "and one the player has unlocked")
	check(Avatars.def_for_peer(8) == Avatars.bot_def("Bot") and Avatars.bot_def("Picceleo") == Avatars.bot_def(" picceleo "), "a bot's character follows its name, the same in every match")
	check(Avatars.def_for_peer(9) == Avatars.local_def(), "an entry without an avatar wears the local one")
	check(Avatars.def_for_peer(42) == Avatars.local_def(), "so does a peer the roster does not name")
	NetworkManager.players = saved


func _check_unlocks() -> ProgressionConfig:
	print("\n[GROUP] unlocks")
	var config := ProgressionConfig.new()
	var store := ProgressionStore.open(SCRATCH, false)
	Progression.use_store(store, AchievementCatalog.get_default(), config)
	check(Progression.is_avatar_unlocked(&"slash"), "not enforced: every avatar is open")
	config.enforce_unlocks = true
	check(Progression.is_avatar_unlocked(&"elvis_presley"), "enforced: a free avatar is open")
	check(not Progression.is_avatar_unlocked(&"slash"), "enforced: an earned one is locked until its achievement")
	check(Progression.unlocker_of_avatar(&"slash") != null, "and the locked one names its achievement")
	check(Progression.unlocker_of_avatar(&"elvis_presley") == null, "a free one has no achievement")
	check(Avatars.unlocked().size() == config.base_avatars.size(), "the picker's open list is the free one")
	var unlocker: AchievementDef = Progression.unlocker_of_avatar(&"slash")
	store.unlock(unlocker.id, 1)
	check(Progression.is_avatar_unlocked(&"slash"), "unlocking the achievement opens the avatar")
	store.unlocked.erase(str(unlocker.id))
	return config


func _check_seat() -> void:
	print("\n[GROUP] the seat's sticker")
	var catalog: AvatarCatalog = AvatarCatalog.get_default()
	var seat: PlayerSeat = (load("res://scenes/ui/PlayerSeat.tscn") as PackedScene).instantiate() as PlayerSeat
	add_child(seat)
	await get_tree().process_frame
	var elvis: AvatarDef = catalog.avatar(&"elvis_presley")
	seat.set_avatar(elvis)
	seat.set_status(PlayerSeat.Status.IDLE, "")
	var sprite: TextureRect = seat.avatar.get_node(^"%Sprite") as TextureRect
	check(seat.avatar.avatar() == elvis and sprite.texture == elvis.frames[catalog.idle_frame], "a waiting player stands")
	seat.set_active(true)
	check(sprite.texture == elvis.frames[catalog.turn_frame], "the player on turn points")
	seat.set_active(false)
	seat.set_status(PlayerSeat.Status.BET_PLACED, "")
	check(sprite.texture == elvis.frames[catalog.cheer_frame], "a placed bet cheers")
	seat.set_status(PlayerSeat.Status.WON, "")
	check(sprite.texture == elvis.frames[catalog.win_frame], "the winner kneels")
	check(sprite.size.x > seat.avatar.size.x, "the sticker pokes out of its slot")
	check(not (seat.avatar.get_node(^"%Mystery") as Label).visible, "a seat never shows the locked mark")
	seat.queue_free()


func _check_picker(config: ProgressionConfig) -> void:
	print("\n[GROUP] the picker")
	config.enforce_unlocks = true
	var modal: AvatarPickerModal = (load("res://scenes/overlays/AvatarPickerModal.tscn") as PackedScene).instantiate() as AvatarPickerModal
	add_child(modal)
	await get_tree().process_frame
	var tiles: Array[AvatarTile] = []
	for child: Node in modal.find_child("Grid", true, false).get_children():
		tiles.append(child as AvatarTile)
	check(tiles.size() == Avatars.available().size(), "one tile per character")
	var locked: AvatarTile = null
	var free: AvatarTile = null
	for tile: AvatarTile in tiles:
		if tile.avatar_id == &"slash":
			locked = tile
		elif tile.avatar_id == &"freddie_mercury":
			free = tile
	var sticker: AvatarSticker = locked.get_node(^"%Sticker") as AvatarSticker
	check(locked.disabled and (sticker.get_node(^"%Mystery") as Label).visible, "a locked character cannot be picked and shows a ?")
	check((sticker.get_node(^"%Sprite") as TextureRect).self_modulate == sticker.get_theme_color(&"silhouette", AvatarSticker.THEME_TYPE), "it is a dark silhouette")
	check((locked.get_node(^"%NameLabel") as Label).text == "???" and not locked.tooltip_text.is_empty(), "its name is hidden and the tooltip says how to unlock it")
	check(not free.disabled and (free.get_node(^"%NameLabel") as Label).text == tr("AVATAR_FREDDIE_MERCURY"), "a free one shows its name")
	free.chosen.emit(free.avatar_id)
	check(SettingsManager.avatar == "freddie_mercury" and Avatars.local_avatar == &"freddie_mercury", "picking it saves it and wears it")
	var above := Control.new()
	OverlayManager.push_modal(modal)
	OverlayManager.push_modal(above)
	var sticker_z: int = modal.z_index + (sticker.get_node(^"%Mystery") as CanvasItem).z_index
	check(above.z_index > sticker_z, "a modal opened on the picker (its tutorial) draws over its stickers")
	OverlayManager.pop_modal(above)
	OverlayManager.pop_modal(modal)
	config.enforce_unlocks = false
	SettingsManager.avatar = ""
	SettingsManager.apply_avatar()
	await get_tree().process_frame


func _check_podium() -> void:
	print("\n[GROUP] the podium")
	var saved: Dictionary = NetworkManager.players
	NetworkManager.players = {1: {"name": "Io", "avatar": "slash"}, 2: {"name": "Bot", "is_bot": true}}
	var podium: GameOverPodium = (load("res://scenes/overlays/GameOverPodium.tscn") as PackedScene).instantiate() as GameOverPodium
	add_child(podium)
	await get_tree().process_frame
	podium.setup([{"id": 1, "name": "Io", "score": 10}, {"id": 2, "name": "Bot", "score": 4}, {"name": "Ignoto", "score": 1}], "Io", 10)
	var winner: AvatarSticker = podium.winner_row.get_child(0) as AvatarSticker
	var catalog: AvatarCatalog = AvatarCatalog.get_default()
	check(winner != null and winner.avatar().id == &"slash", "the winner block wears the winner's avatar")
	check(winner != null and (winner.get_node(^"%Sprite") as TextureRect).texture == catalog.avatar(&"slash").frames[catalog.win_frame], "and the winner kneels")
	var stickers: int = podium.podium_steps.find_children("*", "AvatarSticker", true, false).size()
	var discs: int = podium.podium_steps.find_children("*", "AvatarDisc", true, false).size()
	check(stickers == 2 and discs == 1, "steps: a sticker per known player, the disc for an unknown name (%d, %d)" % [stickers, discs])
	podium.queue_free()
	NetworkManager.players = saved

func _check_face_disc() -> void:
	print("\n[GROUP] the face in the disc")
	var catalog: AvatarCatalog = AvatarCatalog.get_default()
	var regions: bool = true
	for def: AvatarDef in catalog.avatars:
		var r: Rect2 = def.face_region
		regions = regions and r.has_area() and Rect2(Vector2.ZERO, def.frames[0].get_size()).encloses(r)
	check(regions, "every character has a face region inside its first frame")
	var elvis: AvatarDef = catalog.avatar(&"elvis_presley")
	var disc: AvatarDisc = AvatarDisc.make_face(elvis, "Elvis", Color.WHITE, 36.0)
	var face: TextureRect = disc.get_child(1) as TextureRect
	check(face.visible and (face.texture as AtlasTexture).region == elvis.face_region, "the disc shows the face region")
	check(not (disc.get_child(0) as Label).visible and disc.clip_children == CanvasItem.CLIP_CHILDREN_AND_DRAW, "clipped to the disc, with no letter")
	disc.apply_face(null)
	check(not face.visible and (disc.get_child(0) as Label).visible, "without a character the letter comes back")
	disc.free()

func _check_reactions() -> void:
	print("\n[GROUP] reactions, banner, band, chat")
	var catalog: AvatarCatalog = AvatarCatalog.get_default()
	var slash: AvatarDef = catalog.avatar(&"slash")
	var seat: PlayerSeat = (load("res://scenes/ui/PlayerSeat.tscn") as PackedScene).instantiate() as PlayerSeat
	add_child(seat)
	await get_tree().process_frame
	seat.set_avatar(slash)
	seat.set_status(PlayerSeat.Status.IDLE, "")
	var sprite: TextureRect = seat.avatar.get_node(^"%Sprite") as TextureRect
	seat.react(AvatarCatalog.Pose.CHEER)
	check(sprite.texture == slash.frames[catalog.cheer_frame], "a reaction shows its pose at once")
	seat.react(AvatarCatalog.Pose.SAD)
	check(seat.avatar.is_sad() and sprite.texture == slash.frames[catalog.sad_frame], "a sad reaction slumps the sticker")
	seat._end_reaction()
	check(not seat.avatar.is_sad() and sprite.texture == slash.frames[catalog.idle_frame], "then the seat's own pose comes back")
	var stinger: TurnStinger = (load("res://scenes/ui/TurnStinger.tscn") as PackedScene).instantiate() as TurnStinger
	add_child(stinger)
	await get_tree().process_frame
	stinger.play_turn(false, "Anna", "", seat)
	var banner_avatar: AvatarSticker = stinger.get_node(^"Center/PlateBox/Avatar") as AvatarSticker
	check(banner_avatar.visible and banner_avatar.avatar() == slash, "the turn banner wears the character of the seat")
	stinger.play_stinger("FURTO!")
	check(not banner_avatar.visible, "a phase banner without a character shows none")
	stinger.queue_free()
	seat.queue_free()
	var band: AvatarBand = (load("res://scenes/ui/components/AvatarBand.tscn") as PackedScene).instantiate() as AvatarBand
	add_child(band)
	await get_tree().process_frame
	band.show_players([{"avatar": slash, "ready": false}, {"avatar": catalog.avatar(&"elvis_presley"), "ready": true}])
	var first: TextureRect = band.sticker(0).get_node(^"%Sprite") as TextureRect
	var second: TextureRect = band.sticker(1).get_node(^"%Sprite") as TextureRect
	check(band.sticker_count() == 2 and first.texture == slash.frames[catalog.idle_frame], "the band has one sticker per player, waiting ones stand")
	check(second.texture == catalog.avatar(&"elvis_presley").frames[catalog.cheer_frame], "a ready player jumps")
	band.show_players([{"avatar": slash, "ready": true}])
	check(band.sticker_count() == 1 and first.texture == slash.frames[catalog.cheer_frame], "a player who leaves leaves the stage")
	band.queue_free()
	var line: ChatLine = ChatLine.create()
	add_child(line)
	line.setup("Anna", "Anna: ciao", &"ChatMessagePeer", slash, Color.WHITE)
	var face: TextureRect = line.get_node(^"%Face").get_child(1) as TextureRect
	check(face.visible and (face.texture as AtlasTexture).region == slash.face_region and line.text_label().text == "Anna: ciao", "a chat line wears its sender's face")
	line.queue_free()

func _check_collection() -> void:
	print("\n[GROUP] collection: toast, wins per character, musician of the day")
	var slash_def: AchievementDef = Progression.unlocker_of_avatar(&"slash")
	check(AchievementToast.rewarded_avatar(slash_def) == AvatarCatalog.get_default().avatar(&"slash"), "the toast knows which avatar an achievement gives")
	var plain := AchievementDef.new()
	check(AchievementToast.rewarded_avatar(plain) == null, "and none for an achievement without one")
	check(Avatars.daily_def("2026-10-27") == Avatars.daily_def("2026-10-27"), "the musician of the day is the same all day")
	var days: Dictionary = {}
	for day: int in 20:
		days[Avatars.daily_def("2026-11-%02d" % (day + 1))] = true
	check(days.size() > 1, "and changes from day to day (%d characters in 20 days)" % days.size())
	var store := ProgressionStore.open(SCRATCH, false)
	Progression.use_store(store, AchievementCatalog.get_default(), ProgressionConfig.new())
	var daily: AvatarDef = Avatars.daily_def()
	Avatars.set_local(daily.id)
	Progression.begin_match(&"classic")
	Progression.end_match({"won": true, "humans": 1})
	check(Progression.avatar_wins(daily.id) == 1, "a win is counted for the character worn")
	check(store.snapshot.value(ProgressStats.family(ProgressStats.AVATAR_MATCHES, daily.id)) == 1, "and so is the match")
	check(store.is_unlocked(&"musicista_del_giorno"), "a win with the musician of the day unlocks its achievement")
	Avatars.set_local(&"")

func _check_podium_last_and_cameo() -> void:
	print("\n[GROUP] podium last place, lobby cameo")
	var saved: Dictionary = NetworkManager.players
	NetworkManager.players = {1: {"name": "Io", "avatar": "slash"}, 2: {"name": "Tu", "avatar": "elvis_presley"}, 3: {"name": "Lui", "avatar": "freddie_mercury"}, 4: {"name": "Ultimo", "avatar": "david_bowie"}}
	var podium: GameOverPodium = (load("res://scenes/overlays/GameOverPodium.tscn") as PackedScene).instantiate() as GameOverPodium
	add_child(podium)
	await get_tree().process_frame
	podium.setup([{"id": 1, "name": "Io", "score": 10}, {"id": 2, "name": "Tu", "score": 6}, {"id": 3, "name": "Lui", "score": 4}, {"id": 4, "name": "Ultimo", "score": 1}], "Io", 10)
	var stickers: Array[Node] = podium.rankings_list.find_children("*", "AvatarSticker", true, false)
	check(stickers.size() == 1 and (stickers[0] as AvatarSticker).is_sad(), "the last of the ranking slumps")
	var steps: Array[Node] = podium.podium_steps.find_children("*", "AvatarSticker", true, false)
	var any_sad: bool = false
	for node: Node in steps:
		any_sad = any_sad or (node as AvatarSticker).is_sad()
	check(not any_sad, "nobody on the steps does")
	podium.queue_free()
	NetworkManager.players = saved
	var cameo: AvatarCameo = (load("res://scenes/ui/components/AvatarCameo.tscn") as PackedScene).instantiate() as AvatarCameo
	cameo.size = Vector2(1920, 1080)
	add_child(cameo)
	await get_tree().process_frame
	cameo.play()
	var walker: AvatarSticker = cameo.get_node(^"%Sticker") as AvatarSticker
	check(cameo.is_playing() and walker.visible and Avatars.unlocked().has(walker.avatar()), "a cameo brings an unlocked character on stage")
	cameo.queue_free()