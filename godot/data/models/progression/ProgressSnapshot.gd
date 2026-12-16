class_name ProgressSnapshot
extends RefCounted

## The numbers the achievements read: for every stat a lifetime total, the total of the running
## match, the current streak and the best streak ever (docs/ACHIEVEMENTS_PLAN.md §3.2). Pure data;
## `ProgressionStore` saves the lifetime part and the best streaks, the match and streak parts live
## and die with the match.

enum Scope { LIFETIME, MATCH, STREAK, BEST }

var lifetime: Dictionary = {}
var best: Dictionary = {}
var _match: Dictionary = {}
var _streak: Dictionary = {}


func value(stat: StringName, scope: Scope = Scope.LIFETIME) -> int:
	match scope:
		Scope.MATCH:
			return int(_match.get(stat, 0))
		Scope.STREAK:
			return int(_streak.get(stat, 0))
		Scope.BEST:
			return int(best.get(stat, 0))
	return int(lifetime.get(stat, 0))


## An event of `stat`: moves its three running numbers, and breaks the streaks it ends.
func add(stat: StringName, amount: int = 1) -> void:
	lifetime[stat] = int(lifetime.get(stat, 0)) + amount
	_match[stat] = int(_match.get(stat, 0)) + amount
	_streak[stat] = int(_streak.get(stat, 0)) + amount
	best[stat] = maxi(int(best.get(stat, 0)), int(_streak[stat]))
	for broken: Variant in ProgressStats.STREAK_BREAKERS.get(stat, []):
		_streak[broken] = 0


## A stat that is a level, not a count (the days-in-a-row run).
func set_lifetime(stat: StringName, amount: int) -> void:
	lifetime[stat] = amount
	best[stat] = maxi(int(best.get(stat, 0)), amount)


## A new match: the match totals and the streaks start from zero.
func begin_match() -> void:
	_match.clear()
	_streak.clear()
