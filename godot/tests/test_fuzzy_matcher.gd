extends Node

## `FuzzyMatcher` (docs/GAME_AUDIT.md §2.1): a typed title or artist matches when it is the
## target, a typo of it or a meaningful part of it. The audit's probe rows (`e` naming *Queen*,
## a list of artists naming *ABBA*) must fail; accents fold, so Italian titles keep working, and
## a non-Latin title never cleans to nothing.
##
## Run: godot --headless --path godot res://tests/test_fuzzy_matcher.tscn

const TOLERANCE: float = 0.70

## [guess, target] pairs that must NOT match.
const NEGATIVES: Array = [
	["e", "Queen"],
	["a", "Bohemian Rhapsody"],
	["o", "Don't Stop Me Now"],
	["re", "Respect"],
	["queen abba beatles madonna", "ABBA"],
	["queen abba beatles madonna", "Queen"],
	["now", "Don't Stop Me Now"],
	["stop", "Don't Stop Me Now"],
	["love", "Crazy Little Thing Called Love"],
	["the", "The Beatles"],
	["", "Queen"],
	["xyz", "Queen"],
	["Madonna", "Metallica"],
]

## [guess, target] pairs that must match: exact, typos, missing article, feat., versions, accents.
const POSITIVES: Array = [
	["queen", "Queen"],
	["Bohemian Rapsody", "Bohemian Rhapsody"],
	["bohemian rhapsdy", "Bohemian Rhapsody"],
	["beatles", "The Beatles"],
	["the beatles", "Beatles"],
	["bohemian rhapsody", "Bohemian Rhapsody - Remastered 2011"],
	["bohemian rhapsody", "Bohemian Rhapsody (Remastered 2011)"],
	["Despacito", "Despacito (feat. Daddy Yankee)"],
	["despacito", "Despacito - Remix"],
	["luis fonsi", "Luis Fonsi & Daddy Yankee"],
	["springsteen", "Bruce Springsteen"],
	["teen spirit", "Smells Like Teen Spirit"],
	["dont stop me now", "Don't Stop Me Now"],
	["AC DC", "AC/DC"],
	["perche", "Perché"],
	["perché", "Perche"],
	["beyonce", "Beyoncé"],
	["maneskin", "Måneskin"],
	["zitti e buoni", "ZITTI E BUONI"],
	["emozione non ha voce", "L'emozione non ha voce"],
	["simon and garfunkel", "Simon & Garfunkel"],
	["カブトムシ", "カブトムシ"],
	["!!!", "!!!"],
]

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	_test_cleaning()
	_test_negatives()
	_test_positives()
	print("FUZZY MATCHER RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _test_cleaning() -> void:
	print("\n[GROUP] clean_string")
	check(FuzzyMatcher.clean_string("Perché") == "perche", "accents fold instead of being dropped (got '%s')" % FuzzyMatcher.clean_string("Perché"))
	check(FuzzyMatcher.clean_string("Radio Ga Ga (Remastered 2011) feat. Someone") == "radio ga ga", "versions and feat. are stripped")
	check(FuzzyMatcher.clean_string("Don't Stop Me Now - Remastered 2011") == "dont stop me now", "an iTunes version suffix is stripped")
	check(not FuzzyMatcher.clean_string("カブトムシ").is_empty(), "a non-Latin title keeps its letters")
	check(not FuzzyMatcher.clean_string("!!!").is_empty() and not FuzzyMatcher.clean_string("(Untitled)").is_empty(), "a name made only of symbols or noise never cleans to nothing")
	check(FuzzyMatcher.clean_string("   ").is_empty(), "a blank answer stays blank")


func _test_negatives() -> void:
	print("\n[GROUP] answers that must not count")
	for row: Array in NEGATIVES:
		check(not FuzzyMatcher.is_match(row[0], row[1], TOLERANCE), "'%s' does not name '%s'" % [row[0], row[1]])


func _test_positives() -> void:
	print("\n[GROUP] answers that must count")
	for row: Array in POSITIVES:
		check(FuzzyMatcher.is_match(row[0], row[1], TOLERANCE), "'%s' names '%s'" % [row[0], row[1]])
