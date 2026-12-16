class_name PowerCatalog
extends RefCounted

## Every power of the game, in one place: the six Musicabanda disturbances and the ten of
## `docs/GAME_DESIGN_PROPOSALS.md` §2. Numbers are the defaults of the design doc; costs are
## rules a mode can change, durations and cooldowns belong to the power.
##
## Texts: `MB_FX_<ID>` is the title, `MB_FX_<ID>_DESC` the description (it may hold one `%d`,
## filled with the duration or the amount).

# Disturbances that were already in Musicabanda.
const PITCH: String = "pitch"
const SLOWDOWN: String = "slowdown"
const VUVUZELA: String = "vuvuzela"
const HIDE_TITLES: String = "hide_titles"
const HIDE_ARTISTS: String = "hide_artists"
const CRAZY: String = "crazy"
# New disturbances.
const TIME_STEAL: String = "time_steal"
const TAPE_JAM: String = "tape_jam"
const SHUFFLE: String = "shuffle"
const BLACKOUT: String = "blackout"
const DARK_COVERS: String = "dark_covers"
# Helps.
const EARMUFFS: String = "earmuffs"
const FIFTY_FIFTY: String = "fifty_fifty"
const DECADE_HINT: String = "decade_hint"
const ENCORE: String = "encore"
const DOUBLE_DOWN: String = "double_down"

## The Musicabanda disturbances, in the order of the power bar.
const CLASSIC_DISTURBANCES: Array[String] = [PITCH, SLOWDOWN, VUVUZELA, HIDE_TITLES, HIDE_ARTISTS, CRAZY]
const NEW_DISTURBANCES: Array[String] = [TIME_STEAL, TAPE_JAM, SHUFFLE, BLACKOUT, DARK_COVERS]
const HELPS: Array[String] = [EARMUFFS, FIFTY_FIFTY, DECADE_HINT, ENCORE, DOUBLE_DOWN]

## `time_steal` never takes a clock below this many seconds.
const TIME_STEAL_FLOOR: float = 3.0

static var _specs: Dictionary = {}


## The spec of `id`, or null for an unknown id. Shared: call `copy()` before changing it.
static func get_spec(id: String) -> PowerSpec:
	if _specs.is_empty():
		_build()
	return _specs.get(id) as PowerSpec


static func has(id: String) -> bool:
	return get_spec(id) != null


static func all_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.append_array(CLASSIC_DISTURBANCES)
	ids.append_array(NEW_DISTURBANCES)
	ids.append_array(HELPS)
	return ids


static func title(id: String) -> String:
	return TranslationServer.translate("MB_FX_%s" % id.to_upper())


## The description, with the duration (or the amount, for an instant power) filled in.
static func description(id: String, spec: PowerSpec = null) -> String:
	if spec == null:
		spec = get_spec(id)
	var text: String = TranslationServer.translate("MB_FX_%s_DESC" % id.to_upper())
	if spec == null or not text.contains("%d"):
		return text
	return text % int(spec.seconds if spec.seconds > 0.0 else spec.amount)


static func _build() -> void:
	var D: PowerSpec.Kind = PowerSpec.Kind.DISTURB
	var H: PowerSpec.Kind = PowerSpec.Kind.HELP
	_add(PowerSpec.make(PITCH, D, 2, 2.0, 3.0), true)
	_add(PowerSpec.make(SLOWDOWN, D, 4, 2.0, 5.0), true)
	_add(PowerSpec.make(VUVUZELA, D, 5, 5.0, 8.0), true)
	_add(PowerSpec.make(HIDE_TITLES, D, 2, 2.0, 4.0), false, true)
	_add(PowerSpec.make(HIDE_ARTISTS, D, 2, 2.0, 4.0), false, true)
	_add(PowerSpec.make(CRAZY, D, 3, 5.0, 10.0), false, true)
	# Takes 5 s off the target's clock, never below 3 s. The 15 s recharge is shared by every
	# opponent, so a 30 s turn loses at most 10 s to it however many opponents stack up.
	var steal: PowerSpec = PowerSpec.make(TIME_STEAL, D, 3, 0.0, 15.0)
	steal.amount = 5.0
	_add(steal)
	_add(PowerSpec.make(TAPE_JAM, D, 3, 3.0, 8.0), true)
	_add(PowerSpec.make(SHUFFLE, D, 2, 6.0, 8.0), false, true)
	_add(PowerSpec.make(BLACKOUT, D, 4, 4.0, 10.0), true)
	_add(PowerSpec.make(DARK_COVERS, D, 2, 6.0, 6.0), false, true)
	_add(PowerSpec.make(EARMUFFS, H, 4, 8.0, 15.0))
	_add(PowerSpec.make(FIFTY_FIFTY, H, 5, 0.0, 20.0), false, true)
	_add(PowerSpec.make(DECADE_HINT, H, 4, 0.0, 20.0))
	# Restarts the track and gives 5 s back.
	var encore: PowerSpec = PowerSpec.make(ENCORE, H, 3, 0.0, 15.0)
	encore.amount = 5.0
	_add(encore)
	var double: PowerSpec = PowerSpec.make(DOUBLE_DOWN, H, 3, 0.0, 0.0)
	double.limit = PowerSpec.Limit.ONCE_PER_TURN
	double.armed = true
	_add(double)


static func _add(spec: PowerSpec, audio: bool = false, needs_options: bool = false) -> void:
	spec.audio = audio
	spec.needs_options = needs_options
	_specs[spec.id] = spec
