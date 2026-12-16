@tool
class_name EventMatches
extends AchievementCondition

## One event of a stat whose payload passes the filters: a right card older than 1960, a right
## card in a given mode. A filter left at its off value is ignored. Needs the event, so it never
## unlocks retroactively at boot.

const OFF: int = -1

@export var stat: StringName = &""
## Payload `year` bounds, inclusive.
@export var year_min: int = OFF
@export var year_max: int = OFF
## Payload `seconds` (how long the player needed) at most this.
@export var seconds_max: float = -1.0
## Payload `mode_id` must be one of these; empty = any mode.
@export var mode_ids: Array[StringName] = []
## Payload `humans` (people at the table) at least this; 0 = any.
@export var humans_min: int = 0
## Payload `won` must be true.
@export var must_win: bool = false
## Payload `hour` (0-23 on this machine's clock) between these, inclusive; with from > to the range
## wraps midnight (22 -> 5).
@export var hour_from: int = OFF
@export var hour_to: int = OFF


func stat_keys() -> Array[StringName]:
	return [stat]


func is_met(_stats: ProgressSnapshot, event: Dictionary) -> bool:
	if event.get("stat", &"") != stat:
		return false
	return passes_filters(event)


func passes_filters(event: Dictionary) -> bool:
	if year_min != OFF or year_max != OFF:
		if not event.has("year"):
			return false
		var year: int = int(event["year"])
		if (year_min != OFF and year < year_min) or (year_max != OFF and year > year_max):
			return false
	if seconds_max >= 0.0 and (not event.has("seconds") or float(event["seconds"]) < 0.0 or float(event["seconds"]) > seconds_max):
		return false
	if not mode_ids.is_empty() and not mode_ids.has(StringName(str(event.get("mode_id", "")))):
		return false
	if int(event.get("humans", 0)) < humans_min:
		return false
	if must_win and not bool(event.get("won", false)):
		return false
	if hour_from != OFF and hour_to != OFF:
		if not event.has("hour"):
			return false
		var hour: int = int(event["hour"])
		var inside: bool = hour >= hour_from and hour <= hour_to if hour_from <= hour_to else hour >= hour_from or hour <= hour_to
		if not inside:
			return false
	return true
