class_name ProgressionStore
extends RefCounted

## The player's lifetime profile on this install: stats, unlocked achievements (id -> unix time),
## the ones already seen in the menu, and the days-played run (docs/ACHIEVEMENTS_PLAN.md §3.6).
##
## Persisted in `user://progression.json` like `CardStats`; `shared()` neither reads nor writes the
## file while `SettingsManager.persistence_enabled` is off (`--isolated-settings`, every test).
## Ids not known to this build are kept, so a downgrade does not lose a newer build's unlocks.

const FILE_PATH: String = "user://progression.json"
const VERSION: int = 1

static var _shared: ProgressionStore = null

var snapshot: ProgressSnapshot = ProgressSnapshot.new()
## achievement id -> unix time of the unlock
var unlocked: Dictionary = {}
var seen: Array[String] = []
## {"last": "2026-10-26", "streak": 3}
var days: Dictionary = {}
var path: String = FILE_PATH
var persistent: bool = true
var _dirty: bool = false


static func shared() -> ProgressionStore:
	if _shared == null:
		_shared = ProgressionStore.open(FILE_PATH, SettingsManager.persistence_enabled)
	return _shared


## A store on `file_path`; `persist` false keeps it in memory only (tests).
static func open(file_path: String, persist: bool = true) -> ProgressionStore:
	var store := ProgressionStore.new()
	store.path = file_path
	store.persistent = persist
	if persist:
		store.load_file()
	return store


func load_file() -> void:
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return
	var data: Dictionary = parsed
	var stats: Variant = data.get("stats", {})
	if stats is Dictionary:
		for key: Variant in stats:
			var amount: int = maxi(int(stats[key]), 0)
			if str(key).begins_with("best_"):
				snapshot.best[StringName(str(key).trim_prefix("best_"))] = amount
			else:
				snapshot.lifetime[StringName(str(key))] = amount
	var stored: Variant = data.get("unlocked", {})
	if stored is Dictionary:
		for id: Variant in stored:
			unlocked[str(id)] = int(stored[id])
	for id: Variant in data.get("seen", []):
		seen.append(str(id))
	var stored_days: Variant = data.get("days", {})
	if stored_days is Dictionary:
		days = (stored_days as Dictionary).duplicate()


func flush() -> void:
	if not _dirty or not persistent:
		_dirty = false
		return
	var stats: Dictionary = {}
	for key: StringName in snapshot.lifetime:
		stats[str(key)] = snapshot.lifetime[key]
	for key: StringName in snapshot.best:
		stats["best_%s" % key] = snapshot.best[key]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({"version": VERSION, "stats": stats, "unlocked": unlocked, "seen": seen, "days": days}, "\t"))
	file.close()
	_dirty = false


func mark_dirty() -> void:
	_dirty = true


func is_unlocked(id: StringName) -> bool:
	return unlocked.has(str(id))


func unlock(id: StringName, when: int) -> void:
	unlocked[str(id)] = when
	_dirty = true


func is_seen(id: StringName) -> bool:
	return seen.has(str(id))


func mark_seen(id: StringName) -> void:
	if not seen.has(str(id)):
		seen.append(str(id))
		_dirty = true
