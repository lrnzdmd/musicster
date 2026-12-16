extends Node

## The achievements service (docs/ACHIEVEMENTS_PLAN.md §3.7): events move stats, stats
## unlock achievements, unlocks derive the `UnlockSet`. Everything is personal and local: each peer
## counts what it has already been shown, nothing travels and a bot never earns.
##
## The mode scenes feed it through `ProgressTracker` (a match component); the parts that own a fact
## (`BettingController`, `NetworkManager`...) call `emit()` themselves. The store opens lazily, so
## a test can hand in its own with `use_store()` before anything is counted.

## An achievement was unlocked just now. The toast listens.
signal achievement_unlocked(def: AchievementDef)

var _store: ProgressionStore = null
var _catalog: AchievementCatalog = null
var _config: ProgressionConfig = null
var _match_mode: StringName = &""
var _unlocked_in_match: Array[AchievementDef] = []


func _ready() -> void:
	if SettingsManager.persistence_enabled:
		recheck.call_deferred()


func _exit_tree() -> void:
	flush()


## Tests and tools hand in their own data; null keeps what is already in use.
func use_store(store: ProgressionStore, catalog: AchievementCatalog = null, config: ProgressionConfig = null) -> void:
	_store = store
	if catalog != null:
		_catalog = catalog
	if config != null:
		_config = config


func store() -> ProgressionStore:
	if _store == null:
		_store = ProgressionStore.shared()
	return _store


func catalog() -> AchievementCatalog:
	if _catalog == null:
		_catalog = AchievementCatalog.get_default()
	return _catalog


func config() -> ProgressionConfig:
	if _config == null:
		_config = ProgressionConfig.get_default()
	return _config


func flush() -> void:
	if _store != null:
		_store.flush()


# --- Events ------------------------------------------------------------------------------------

## Something happened to the local player: moves `stat` by `amount` and unlocks what that completes.
## `payload` is the context the conditions may filter on (`mode_id`, `year`, `seconds`, `won`...).
func emit(stat: StringName, amount: int = 1, payload: Dictionary = {}) -> void:
	store().snapshot.add(stat, amount)
	store().mark_dirty()
	_evaluate(stat, payload.merged({"stat": stat, "amount": amount}))


## A level rather than a count (the days-in-a-row run).
func set_stat(stat: StringName, amount: int, payload: Dictionary = {}) -> void:
	store().snapshot.set_lifetime(stat, amount)
	store().mark_dirty()
	_evaluate(stat, payload.merged({"stat": stat, "amount": amount}))


func begin_match(mode_id: StringName) -> void:
	_match_mode = mode_id
	_unlocked_in_match.clear()
	store().snapshot.begin_match()


## The match is over for the local player. `result`: {"won": bool, "humans": int}. Returns the
## achievements this match unlocked, for the podium.
func end_match(result: Dictionary) -> Array[AchievementDef]:
	var payload: Dictionary = result.merged({"mode_id": _match_mode, "hour": int(Time.get_datetime_dict_from_system()["hour"])})
	if bool(result.get("won", false)):
		emit(ProgressStats.family(ProgressStats.MATCHES_WON, _match_mode), 1, payload)
		emit(ProgressStats.MATCHES_WON, 1, payload)
	_count_avatar(bool(result.get("won", false)), payload)
	_touch_day()
	emit(ProgressStats.MATCHES_PLAYED, 1, payload)
	flush()
	var unlocked: Array[AchievementDef] = _unlocked_in_match.duplicate()
	_unlocked_in_match.clear()
	return unlocked


## Re-reads every locked achievement against the stats: one added in a later build unlocks for a
## player who already qualifies (docs/ACHIEVEMENTS_PLAN.md §5 Q4).
func recheck() -> void:
	for def: AchievementDef in catalog().enabled_defs():
		if not store().is_unlocked(def.id):
			_try_unlock(def, {})
	flush()


## The character the player wore: its matches and wins, and a win with the musician of the day.
func _count_avatar(won: bool, payload: Dictionary) -> void:
	var worn: StringName = Avatars.local_avatar
	if worn.is_empty():
		return
	emit(ProgressStats.family(ProgressStats.AVATAR_MATCHES, worn), 1, payload)
	if not won:
		return
	emit(ProgressStats.family(ProgressStats.AVATAR_WINS, worn), 1, payload)
	var daily: AvatarDef = Avatars.daily_def()
	if daily != null and daily.id == worn:
		emit(ProgressStats.DAILY_AVATAR_WINS, 1, payload)


## Matches won wearing `avatar_id` (the picker's "Vittorie: n").
func avatar_wins(avatar_id: StringName) -> int:
	return store().snapshot.value(ProgressStats.family(ProgressStats.AVATAR_WINS, avatar_id))


func _touch_day() -> void:
	var today: String = Time.get_date_string_from_system()
	var days: Dictionary = store().days
	var last: String = str(days.get("last", ""))
	if last == today:
		return
	var run: int = 1
	if not last.is_empty() and _day_number(today) - _day_number(last) == 1.0:
		run = int(days.get("streak", 0)) + 1
	days["last"] = today
	days["streak"] = run
	set_stat(ProgressStats.DAYS_PLAYED_STREAK, run)


func _day_number(date: String) -> float:
	return floorf(Time.get_unix_time_from_datetime_string(date + "T00:00:00") / 86400.0)


func _evaluate(stat: StringName, event: Dictionary) -> void:
	for def: AchievementDef in catalog().index().get(stat, []):
		if not store().is_unlocked(def.id):
			_try_unlock(def, event)


func _try_unlock(def: AchievementDef, event: Dictionary) -> void:
	if def.condition == null or not def.condition.is_met(store().snapshot, event):
		return
	store().unlock(def.id, int(Time.get_unix_time_from_system()))
	_unlocked_in_match.append(def)
	achievement_unlocked.emit(def)


# --- Reading -----------------------------------------------------------------------------------

func is_unlocked(id: StringName) -> bool:
	return store().is_unlocked(id)


func unlocked_count() -> int:
	var count: int = 0
	for def: AchievementDef in catalog().enabled_defs():
		if store().is_unlocked(def.id):
			count += 1
	return count


## (current, target) of an achievement's progress bar; (0, 0) when it has none.
func progress_of(def: AchievementDef) -> Vector2i:
	if def.condition == null:
		return Vector2i.ZERO
	return def.condition.progress(store().snapshot)


## Unlocked and not yet looked at in the Achievements modal: drives the "nuova" dot.
func unseen_count() -> int:
	var count: int = 0
	for def: AchievementDef in catalog().enabled_defs():
		if store().is_unlocked(def.id) and not store().is_seen(def.id):
			count += 1
	return count


func mark_all_seen() -> void:
	for def: AchievementDef in catalog().enabled_defs():
		if store().is_unlocked(def.id):
			store().mark_seen(def.id)
	flush()


# --- Unlocks -----------------------------------------------------------------------------------

## What the player has earned: the base data plus the rewards of every unlocked achievement.
func unlock_set() -> UnlockSet:
	var unlocks := UnlockSet.new()
	var base: ProgressionConfig = config()
	unlocks.extra_foil_slots = base.base_foil_slots
	unlocks.patterns.assign(base.base_patterns)
	unlocks.skins.assign(base.base_skins)
	unlocks.themes.assign(base.base_themes)
	unlocks.avatars.assign(base.base_avatars)
	for def: AchievementDef in catalog().enabled_defs():
		if store().is_unlocked(def.id):
			for reward: UnlockReward in def.rewards:
				if reward != null:
					reward.apply(unlocks)
	return unlocks


## True when the player may pick this card look (always, while the unlocks are not enforced).
func is_skin_unlocked(skin_id: StringName) -> bool:
	return not config().enforce_unlocks or unlock_set().skins.has(skin_id)


## True when the player may pick this UI theme (always, while the unlocks are not enforced).
func is_theme_unlocked(theme_name: String) -> bool:
	return not config().enforce_unlocks or unlock_set().themes.has(theme_name)


## True when the player may pick this avatar (always, while the unlocks are not enforced). A locked
## one shows in the picker as a dark silhouette.
func is_avatar_unlocked(avatar_id: StringName) -> bool:
	return not config().enforce_unlocks or unlock_set().avatars.has(avatar_id)


## The achievement whose rewards include `skin_id`, for "sblocca con ...", or null.
func unlocker_of_skin(skin_id: StringName) -> AchievementDef:
	for def: AchievementDef in catalog().enabled_defs():
		for reward: UnlockReward in def.rewards:
			if reward is CardSkinReward and (reward as CardSkinReward).skin_id == skin_id:
				return def
	return null


func unlocker_of_theme(theme_name: String) -> AchievementDef:
	for def: AchievementDef in catalog().enabled_defs():
		for reward: UnlockReward in def.rewards:
			if reward is ThemeReward and (reward as ThemeReward).theme_name == theme_name:
				return def
	return null


func unlocker_of_avatar(avatar_id: StringName) -> AchievementDef:
	for def: AchievementDef in catalog().enabled_defs():
		for reward: UnlockReward in def.rewards:
			if reward is AvatarReward and (reward as AvatarReward).avatar_id == avatar_id:
				return def
	return null


## The one door to the foil rules (`DeckViewModal`, `GameSession`): the shipped `FoilUnlocks` while
## the unlocks are not enforced, the earned ones after.
func foil_rules() -> FoilUnlocks:
	if not config().enforce_unlocks:
		return FoilUnlocks.get_default()
	var earned: UnlockSet = unlock_set()
	var rules := FoilUnlocks.new()
	rules.max_foils_per_deck = earned.extra_foil_slots
	rules.unlocked_patterns.assign(earned.patterns)
	return rules
