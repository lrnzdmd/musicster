extends Node

## The achievements, docs/ACHIEVEMENTS_PLAN.md.
##
## 1. The shipped catalog: unique ids, every key in strings.csv, every stat known, a progress bar
##    that reaches its target.
## 2. Conditions: StatAtLeast/AtMost scopes, EventMatches filters, MatchEnd, CountDistinct, AllOf/AnyOf.
## 3. `Progression`: streak break, match reset, idempotent unlock, retroactive unlock, the days run.
## 4. Persistence: a round trip, unknown ids kept, nothing written when not persistent.
## 5. Unlocks: the `UnlockSet` derived from rewards, `enforce_unlocks` off = today's foil rules.
## 6. `ProgressTracker` turns a `MatchRecap` reveal into events for the local human only.
## 7. The screens: `AchievementRow` states, the Achievements modal, the toast queue, the lobby button, and
##    the theme roles both themes must declare.
##
## Run: godot --headless --path godot res://tests/test_achievements.tscn

const SCRATCH: String = "user://test_progression_scratch.json"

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
	_check_conditions()
	_check_progression()
	_check_persistence()
	_check_unlocks()
	await _check_tracker()
	await _check_screens()
	print("ACHIEVEMENTS RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _fresh(catalog: AchievementCatalog = null, config: ProgressionConfig = null) -> ProgressionStore:
	var store := ProgressionStore.open(SCRATCH, false)
	Progression.use_store(store, catalog if catalog != null else AchievementCatalog.get_default(), config if config != null else ProgressionConfig.new())
	return store


func _def(id: StringName, condition: AchievementCondition, rewards: Array[UnlockReward] = []) -> AchievementDef:
	var def := AchievementDef.new()
	def.id = id
	def.condition = condition
	def.rewards = rewards
	return def


func _catalog_of(defs: Array[AchievementDef]) -> AchievementCatalog:
	var catalog := AchievementCatalog.new()
	catalog.achievements = defs
	return catalog


func _at_least(stat: StringName, scope: ProgressSnapshot.Scope, value: int) -> StatAtLeast:
	var condition := StatAtLeast.new()
	condition.stat = stat
	condition.scope = scope
	condition.value = value
	return condition


func _csv_keys() -> Dictionary:
	var keys: Dictionary = {}
	var file: FileAccess = FileAccess.open("res://translations/strings.csv", FileAccess.READ)
	file.get_csv_line()
	while not file.eof_reached():
		var row: PackedStringArray = file.get_csv_line()
		if row.size() > 1:
			keys[row[0]] = true
	return keys


func _check_catalog() -> void:
	print("\n[GROUP] the shipped catalog")
	var catalog: AchievementCatalog = AchievementCatalog.get_default()
	check(catalog.achievements.size() >= 20, "the catalog holds the first twenty or so (%d)" % catalog.achievements.size())
	var keys: Dictionary = _csv_keys()
	var ids: Dictionary = {}
	var all_ok: bool = true
	var keys_ok: bool = true
	var stats_ok: bool = true
	var bars_ok: bool = true
	for def: AchievementDef in catalog.achievements:
		if def.id == &"" or ids.has(def.id) or def.condition == null:
			all_ok = false
		ids[def.id] = true
		if not keys.has(def.name_key) or not keys.has(def.desc_key):
			keys_ok = false
			print("       missing key for ", def.id)
		for stat: StringName in def.condition.stat_keys():
			if not ProgressStats.is_valid(stat):
				stats_ok = false
				print("       unknown stat ", stat, " in ", def.id)
		var snap := ProgressSnapshot.new()
		var bar: Vector2i = def.condition.progress(snap)
		if bar != Vector2i.ZERO and (bar.x != 0 or bar.y <= 0):
			bars_ok = false
		for reward: UnlockReward in def.rewards:
			if reward.describe().is_empty():
				all_ok = false
	check(all_ok, "ids are unique and non-empty, every achievement has a condition, rewards describe themselves")
	check(keys_ok, "every name and description key is in strings.csv")
	check(stats_ok, "every condition reads a stat ProgressStats knows")
	check(bars_ok, "a progress bar starts at zero with a positive target")
	var secrets: int = 0
	for def: AchievementDef in catalog.achievements:
		secrets += 1 if def.secret else 0
	check(secrets >= 2, "there are ghost tracks (%d)" % secrets)
	for category: int in AchievementDef.Category.size():
		check(keys.has("ACHIEVEMENTS_CAT_%d" % category), "category %d has a name" % category)
	check(ProgressStats.is_valid(&"matches_won@classic") and not ProgressStats.is_valid(&"nonsense"), "a family key is valid by its base")


func _check_conditions() -> void:
	print("\n[GROUP] conditions")
	var snap := ProgressSnapshot.new()
	for i: int in 3:
		snap.add(&"cards_right")
	var atleast: StatAtLeast = _at_least(&"cards_right", ProgressSnapshot.Scope.LIFETIME, 3)
	check(atleast.is_met(snap, {}) and atleast.progress(snap) == Vector2i(3, 3), "StatAtLeast reaches its value, bar 3/3")
	atleast.value = 5
	check(not atleast.is_met(snap, {}) and atleast.progress(snap) == Vector2i(3, 5), "below the value it is not met, bar 3/5")
	var most := StatAtMost.new()
	most.stat = &"tokens_spent"
	most.scope = ProgressSnapshot.Scope.MATCH
	most.value = 0
	check(most.is_met(snap, {}), "StatAtMost 0 holds on a stat never moved")
	snap.add(&"tokens_spent")
	check(not most.is_met(snap, {}) and most.progress(snap) == Vector2i.ZERO, "StatAtMost fails after one, and has no bar")

	var events := EventMatches.new()
	events.stat = &"cards_right"
	events.year_max = 1959
	events.humans_min = 2
	check(events.is_met(snap, {"stat": &"cards_right", "year": 1955, "humans": 2}), "EventMatches: an old card at a table of two")
	check(not events.is_met(snap, {"stat": &"cards_right", "year": 1960, "humans": 2}), "EventMatches: year_max is inclusive and 1960 is out")
	check(not events.is_met(snap, {"stat": &"cards_right", "year": 1955, "humans": 1}), "EventMatches: humans_min")
	check(not events.is_met(snap, {"stat": &"cards_wrong", "year": 1955, "humans": 2}), "EventMatches: another stat's event never matches")
	check(not events.is_met(snap, {}), "EventMatches needs the event (no retroactive unlock)")
	var quick := EventMatches.new()
	quick.stat = &"cards_right"
	quick.seconds_max = 3.0
	check(quick.is_met(snap, {"stat": &"cards_right", "seconds": 2.0}) and not quick.is_met(snap, {"stat": &"cards_right", "seconds": -1.0}), "EventMatches: seconds_max ignores an untimed answer")
	var modes := EventMatches.new()
	modes.stat = &"cards_right"
	modes.mode_ids = [&"survival"]
	check(modes.is_met(snap, {"stat": &"cards_right", "mode_id": &"survival"}) and not modes.is_met(snap, {"stat": &"cards_right", "mode_id": &"classic"}), "EventMatches: mode_ids")
	var night := EventMatches.new()
	night.stat = &"matches_played"
	night.hour_from = 22
	night.hour_to = 5
	check(night.passes_filters({"hour": 23}) and night.passes_filters({"hour": 3}) and not night.passes_filters({"hour": 12}), "hour range wraps midnight")

	var end := MatchEnd.new()
	end.must_win = true
	end.checks.append(most)
	var clean := ProgressSnapshot.new()
	check(end.is_met(clean, {"stat": &"matches_played", "won": true}), "MatchEnd: a win with the check holding")
	check(not end.is_met(clean, {"stat": &"matches_played", "won": false}), "MatchEnd: must_win")
	check(not end.is_met(snap, {"stat": &"matches_played", "won": true}), "MatchEnd: a failing check")

	var distinct := CountDistinct.new()
	distinct.base = &"matches_won"
	distinct.of = [&"classic", &"survival"]
	distinct.value = 2
	var wins := ProgressSnapshot.new()
	wins.add(&"matches_won@classic")
	wins.add(&"matches_won@classic")
	check(not distinct.is_met(wins, {}) and distinct.progress(wins) == Vector2i(1, 2), "CountDistinct counts modes, not wins")
	wins.add(&"matches_won@survival")
	check(distinct.is_met(wins, {}) and distinct.stat_keys().has(&"matches_won@survival"), "CountDistinct met with both modes")

	var both := AllOf.new()
	both.conditions = [atleast, most]
	var either := AnyOf.new()
	either.conditions = [atleast, most]
	check(not both.is_met(snap, {}) and either.is_met(clean, {}), "AllOf needs every one, AnyOf any one")
	check(both.stat_keys().size() == 2, "AllOf joins the stat keys of its parts")


func _check_progression() -> void:
	print("\n[GROUP] Progression")
	var streak: AchievementDef = _def(&"run3", _at_least(&"cards_right", ProgressSnapshot.Scope.STREAK, 3))
	var total: AchievementDef = _def(&"total2", _at_least(&"cards_wrong", ProgressSnapshot.Scope.LIFETIME, 2))
	var catalog: AchievementCatalog = _catalog_of([streak, total])
	var store: ProgressionStore = _fresh(catalog)
	var unlocked: Array[StringName] = []
	var listener: Callable = func(def: AchievementDef) -> void: unlocked.append(def.id)
	Progression.achievement_unlocked.connect(listener)

	Progression.begin_match(&"classic")
	Progression.emit(&"cards_right")
	Progression.emit(&"cards_right")
	Progression.emit(&"cards_wrong")
	Progression.emit(&"cards_right")
	check(not store.is_unlocked(&"run3"), "a wrong card breaks the streak")
	check(store.snapshot.value(&"cards_right", ProgressSnapshot.Scope.BEST) == 2, "the best run is kept")
	Progression.emit(&"cards_right")
	Progression.emit(&"cards_right")
	check(store.is_unlocked(&"run3") and unlocked == [&"run3"], "three in a row unlocks, announced once")
	Progression.emit(&"cards_right")
	check(unlocked.size() == 1, "unlocking is idempotent")
	Progression.begin_match(&"classic")
	check(store.snapshot.value(&"cards_right", ProgressSnapshot.Scope.MATCH) == 0 and store.snapshot.value(&"cards_right") == 6, "a new match resets the match numbers, not the lifetime ones")
	Progression.emit(&"cards_wrong")
	check(store.is_unlocked(&"total2"), "a lifetime count survives the match reset")

	var late: AchievementDef = _def(&"late", _at_least(&"cards_right", ProgressSnapshot.Scope.LIFETIME, 4))
	var later: AchievementCatalog = _catalog_of([late])
	Progression.use_store(store, later)
	Progression.recheck()
	check(store.is_unlocked(&"late"), "an achievement added later unlocks at the next check")

	var parked: AchievementDef = _def(&"parked", _at_least(&"cards_right", ProgressSnapshot.Scope.LIFETIME, 1))
	parked.enabled = false
	Progression.use_store(_fresh(_catalog_of([parked])), _catalog_of([parked]))
	Progression.emit(&"cards_right")
	check(not Progression.is_unlocked(&"parked"), "a parked achievement never unlocks")

	# end_match: wins, the mode family, the played count and the days run.
	var win: AchievementDef = _def(&"win_survival", _at_least(&"matches_won@survival", ProgressSnapshot.Scope.LIFETIME, 1))
	var days: AchievementDef = _def(&"day1", _at_least(&"days_played_streak", ProgressSnapshot.Scope.LIFETIME, 1))
	var played_catalog: AchievementCatalog = _catalog_of([win, days])
	var played: ProgressionStore = _fresh(played_catalog)
	Progression.begin_match(&"survival")
	var news: Array[AchievementDef] = Progression.end_match({"won": true, "humans": 1})
	check(played.is_unlocked(&"win_survival") and played.is_unlocked(&"day1"), "end_match counts the win in its mode and the day")
	check(news.size() == 2, "end_match returns what the match unlocked")
	check(played.snapshot.value(&"matches_played") == 1 and played.snapshot.value(&"matches_won") == 1, "played and won totals")
	Progression.begin_match(&"survival")
	Progression.end_match({"won": false, "humans": 1})
	check(int(played.days.get("streak", 0)) == 1, "a second match the same day keeps the run at one")
	Progression.achievement_unlocked.disconnect(listener)

	var counted: AchievementDef = _def(&"two_unlocked", _at_least(&"cards_right", ProgressSnapshot.Scope.LIFETIME, 1))
	_fresh(_catalog_of([counted]))
	check(Progression.unseen_count() == 0 and Progression.unlocked_count() == 0, "nothing unlocked, nothing unseen")
	Progression.emit(&"cards_right")
	check(Progression.unseen_count() == 1 and Progression.unlocked_count() == 1, "an unlock is unseen until the modal marks it")
	Progression.mark_all_seen()
	check(Progression.unseen_count() == 0, "marking seen clears the dot")


func _check_persistence() -> void:
	print("\n[GROUP] ProgressionStore")
	DirAccess.remove_absolute(SCRATCH)
	var store := ProgressionStore.open(SCRATCH, true)
	store.snapshot.add(&"cards_right")
	store.snapshot.add(&"cards_right")
	store.unlock(&"prima_puntina", 1234)
	store.unlock(&"from_a_newer_build", 99)
	store.mark_seen(&"prima_puntina")
	store.days = {"last": "2026-10-26", "streak": 2}
	store.flush()
	var again := ProgressionStore.open(SCRATCH, true)
	check(again.snapshot.value(&"cards_right") == 2 and again.snapshot.value(&"cards_right", ProgressSnapshot.Scope.BEST) == 2, "stats and best streaks round-trip")
	check(again.is_unlocked(&"prima_puntina") and again.is_unlocked(&"from_a_newer_build"), "unlocked ids round-trip, unknown ones kept")
	check(again.is_seen(&"prima_puntina") and int(again.days.get("streak", 0)) == 2, "seen and the days run round-trip")
	check(again.snapshot.value(&"cards_right", ProgressSnapshot.Scope.MATCH) == 0, "match numbers are not saved")
	DirAccess.remove_absolute(SCRATCH)
	var silent := ProgressionStore.open(SCRATCH, false)
	silent.unlock(&"x", 1)
	silent.flush()
	check(not FileAccess.file_exists(SCRATCH), "a non-persistent store writes nothing")


func _check_unlocks() -> void:
	print("\n[GROUP] unlocks")
	var skin := CardSkinReward.new()
	skin.skin_id = &"vintage"
	var slots := FoilSlotsReward.new()
	slots.extra_slots = 3
	var pattern := FoilPatternReward.new()
	pattern.pattern = CardFoilProfile.Pattern.COSMOS_GALAXY
	var theme := ThemeReward.new()
	theme.theme_name = "neo-light"
	var gift: AchievementDef = _def(&"gift", _at_least(&"cards_right", ProgressSnapshot.Scope.LIFETIME, 1), [skin, slots, pattern, theme])
	var config := ProgressionConfig.new()
	config.base_skins = [&"neo"]
	config.base_themes = ["neo-dark"]
	var store: ProgressionStore = _fresh(_catalog_of([gift]), config)
	var before: UnlockSet = Progression.unlock_set()
	check(before.skins == [&"neo"] and before.themes == ["neo-dark"] and before.extra_foil_slots == 0 and before.patterns.is_empty(), "before any unlock only the base is free")
	Progression.emit(&"cards_right")
	var after: UnlockSet = Progression.unlock_set()
	check(after.skins.has(&"vintage") and after.themes.has("neo-light") and after.extra_foil_slots == 3 and after.patterns == [int(CardFoilProfile.Pattern.COSMOS_GALAXY)], "the set is derived from the rewards of what is unlocked")
	check(Progression.unlock_set().skins.size() == 2, "deriving twice does not stack rewards")
	check(store.unlocked.size() == 1 and not store.unlocked.has("vintage"), "nothing derived is stored")
	check(Progression.foil_rules() == FoilUnlocks.get_default(), "unlocks not enforced: the shipped foil rules, as before")
	config.enforce_unlocks = true
	var rules: FoilUnlocks = Progression.foil_rules()
	check(rules.max_foils_per_deck == 3 and rules.is_unlocked(int(CardFoilProfile.Pattern.COSMOS_GALAXY)) and not rules.is_unlocked(0), "enforced: the earned slots and patterns")
	config.enforce_unlocks = false
	check(Progression.is_skin_unlocked(&"nothing") and Progression.is_theme_unlocked("nothing"), "not enforced: every skin and theme is open")
	config.enforce_unlocks = true
	check(Progression.is_skin_unlocked(&"vintage") and not Progression.is_skin_unlocked(&"other") and Progression.is_theme_unlocked("neo-light") and not Progression.is_theme_unlocked("x"), "enforced: only the base and the earned")
	check(Progression.unlocker_of_skin(&"vintage") == gift and Progression.unlocker_of_theme("neo-light") == gift and Progression.unlocker_of_skin(&"zzz") == null, "a locked look names the achievement that gives it")
	check(skin.describe().contains("vintage") and slots.describe().contains("3"), "rewards say what they give")


func _check_tracker() -> void:
	print("\n[GROUP] ProgressTracker")
	var one: AchievementDef = _def(&"old", _event_old())
	var store: ProgressionStore = _fresh(_catalog_of([one, _def(&"stolen", _at_least(&"steals", ProgressSnapshot.Scope.LIFETIME, 1))]))
	var host := Node.new()
	var recap := MatchRecap.new()
	recap.name = "MatchRecap"
	recap.unique_name_in_owner = true
	var tracker := ProgressTracker.new()
	tracker.name = "ProgressTracker"
	host.add_child(recap)
	host.add_child(tracker)
	recap.owner = host
	tracker.owner = host
	add_child(host)
	await get_tree().process_frame
	var me: int = 1
	NetworkManager.players = {1: {"name": "Io"}, 2: {"name": "Bot", "is_bot": true}, 3: {"name": "Amico"}}
	var old_card: Card = Card.from_dict({"title": "Respect", "artist": "Aretha", "year": 1955})
	recap.record(old_card, [MatchRecap.result(3, MatchRecap.Kind.RIGHT), MatchRecap.result(2, MatchRecap.Kind.STOLE)])
	check(store.snapshot.value(&"cards_right") == 0 and store.snapshot.value(&"steals") == 0, "another peer's or a bot's result never counts")
	recap.record(old_card, [MatchRecap.result(me, MatchRecap.Kind.RIGHT)])
	check(store.snapshot.value(&"cards_right") == 1 and store.is_unlocked(&"old"), "the local human's right card counts, with the card's year")
	recap.record(old_card, [MatchRecap.result(me, MatchRecap.Kind.STOLE)])
	check(store.is_unlocked(&"stolen") and store.snapshot.value(&"cards_right") == 2, "a steal is a steal and a right card")
	recap.record(old_card, [MatchRecap.result(me, MatchRecap.Kind.WRONG), MatchRecap.result(me, MatchRecap.Kind.NAMED)])
	check(store.snapshot.value(&"cards_wrong") == 1 and store.snapshot.value(&"songs_named") == 1, "wrong and named")
	check(ProgressTracker.find(get_tree()) == tracker, "the podium finds the tracker of the scene")
	var done: Array[AchievementDef] = tracker.finish([{"name": "Io", "score": 3}, {"name": "Amico", "score": 1}], "Io")
	check(store.snapshot.value(&"matches_won") == 1 and store.snapshot.value(&"matches_played") == 1, "finish closes the match as a win for the local player")
	check(done is Array, "finish returns the unlocks")
	recap.take()
	check(store.snapshot.value(&"cards_right", ProgressSnapshot.Scope.MATCH) == 0, "taking the recap starts the next match")
	tracker.finish([{"name": "Io", "score": 1}, {"name": "Amico", "score": 3}], "Amico")
	check(store.snapshot.value(&"matches_won") == 1 and store.snapshot.value(&"matches_played") == 2, "a lost match plays but does not win")
	NetworkManager.players = {}
	host.queue_free()
	await get_tree().process_frame


func _event_old() -> EventMatches:
	var condition := EventMatches.new()
	condition.stat = &"cards_right"
	condition.year_max = 1959
	return condition


func _check_screens() -> void:
	print("\n[GROUP] screens")
	var secret: AchievementDef = _def(&"ghost", _at_least(&"cards_right", ProgressSnapshot.Scope.LIFETIME, 3))
	secret.name_key = "ACHIEVEMENT_NOTTURNO"
	secret.desc_key = "ACHIEVEMENT_NOTTURNO_DESC"
	secret.secret = true
	var plain: AchievementDef = _def(&"plain", _at_least(&"cards_right", ProgressSnapshot.Scope.LIFETIME, 3))
	plain.name_key = "ACHIEVEMENT_PRIMA_PUNTINA"
	plain.desc_key = "ACHIEVEMENT_PRIMA_PUNTINA_DESC"
	var pattern := FoilPatternReward.new()
	plain.rewards = [pattern]

	var row: AchievementRow = AchievementRow.create()
	add_child(row)
	row.setup(secret, 0, Vector2i(1, 3))
	check(row.get_node("%NameLabel").text == tr("GHOST_TRACK") and not row.get_node("%Bar").visible, "a locked ghost track hides its name and has no bar")
	check(not row.get_node("%RewardLabel").visible, "a locked ghost track hides its reward")
	row.setup(secret, 1000, Vector2i(3, 3), true)
	check(row.get_node("%NameLabel").text == tr("ACHIEVEMENT_NOTTURNO") and row.get_node("%NewDot").visible, "unlocked, the ghost track shows its real name and the new badge")
	check(row.theme_type_variation == &"AchievementRowDone", "an unlocked row wears the done role")
	row.setup(plain, 0, Vector2i(1, 3))
	check(row.get_node("%Bar").visible and row.get_node("%Bar").value == 1 and row.get_node("%Bar").max_value == 3, "a locked row shows its progress")
	check(row.get_node("%RewardLabel").visible and row.get_node("%DateLabel").text == "1 / 3", "a locked row shows its reward line and the count")
	check(row.theme_type_variation == &"AchievementRow", "a locked row wears the plain role")
	row.queue_free()

	var store: ProgressionStore = _fresh(_catalog_of([plain, secret]))
	Progression.emit(&"cards_right", 3)
	check(Progression.unseen_count() == 2, "two unlocks wait to be seen")
	var modal: AchievementsModal = (load("res://scenes/overlays/AchievementsModal.tscn") as PackedScene).instantiate() as AchievementsModal
	add_child(modal)
	await get_tree().process_frame
	var rows: int = 0
	for child: Node in modal.get_node("%List").get_children():
		rows += 1 if child is AchievementRow else 0
	check(rows == 2, "the modal lists every enabled achievement (%d)" % rows)
	check(modal.header.kicker == tr("ACHIEVEMENTS_COUNTER") % [2, 2], "the header counts unlocked / total")
	check(Progression.unseen_count() == 0 and store.is_seen(&"plain"), "opening the modal marks everything seen")
	modal.queue_free()

	var toast: AchievementToast = (load("res://scenes/ui/components/AchievementToast.tscn") as PackedScene).instantiate() as AchievementToast
	var quick: JuiceProfile = JuiceProfile.new()
	quick.progression = ProgressionJuice.new()
	quick.progression.toast_hold_seconds = 0.5
	toast.juice = quick
	add_child(toast)
	await get_tree().process_frame
	check(not toast.visible and toast.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the toast starts hidden and never takes input")
	Progression.emit(&"cards_right", 0)
	toast.announce(plain)
	toast.announce(secret)
	await get_tree().create_timer(0.3).timeout
	check(toast.visible and toast.get_node("%NameLabel").text == tr("ACHIEVEMENT_PRIMA_PUNTINA"), "the first toast shows")
	check(toast._queue.size() == 1, "the second waits in the queue")
	toast.queue_free()

	check(ResourceLoader.exists("res://scenes/overlays/AchievementsModal.tscn"), "the Achievements modal scene exists")
	for theme_path: String in ["res://themes/neo-dark.tres", "res://themes/neo-light.tres"]:
		var theme: Theme = load(theme_path) as Theme
		for role: StringName in [&"AchievementRow", &"AchievementRowDone", &"AchievementToast"]:
			check(role in theme.get_type_list(), "%s declares %s" % [theme_path.get_file(), role])
	var lobby: Node = (load("res://scenes/app/LobbyScene.tscn") as PackedScene).instantiate()
	add_child(lobby)
	await get_tree().process_frame
	var button: Button = lobby.get_node("FooterButtons/AchievementsButton") as Button
	check(button != null and button.text == tr("ACHIEVEMENTS_BUTTON"), "the lobby has the ACHIEVEMENTS button with nothing new")
	Progression.use_store(_fresh(_catalog_of([plain])), _catalog_of([plain]))
	Progression.emit(&"cards_right", 3)
	check(button.text == tr("ACHIEVEMENTS_BUTTON_NEW") % 1, "an unlock puts the new count on the button")
	lobby.queue_free()
	await get_tree().process_frame
