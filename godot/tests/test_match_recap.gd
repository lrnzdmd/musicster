extends Node

## The end-of-match recap and the per-card stats (docs/GAME_AUDIT.md §4.3).
##
## 1. `CardStats`: counting, rates, the difficulty scale, the "too hard" rule, and a round trip
##    through a JSON file (a scratch file under user://, never the real store).
## 2. `MatchRecap`: outcome texts, awards from what was recorded, bots kept out of the stats,
##    `take()` empties it.
## 3. `GameOverPodium` finds the recap of the scene and shows one `RecapRow` per song.
## 4. Every mode scene records at its reveal (the source holds the call).
##
## Run: godot --headless --path godot res://tests/test_match_recap.tscn

const SCRATCH: String = "user://test_card_stats_scratch.json"
const MODE_SCRIPTS: Array[String] = [
	"res://scenes/app/variants/ClassicVariant.gd",
	"res://scenes/app/MusicQuizScene.gd",
	"res://scenes/app/MusicabandaScene.gd",
	"res://scenes/app/AnswerRoundScene.gd",
	"res://scenes/app/HandSortScene.gd",
	"res://scenes/app/IntroFlashScene.gd",
]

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
	_check_stats()
	_check_stats_file()
	await _check_recap()
	await _check_podium()
	_check_modes_record()
	print("MATCH RECAP RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _card(title: String, artist: String, year: int) -> Card:
	return Card.from_dict({"title": title, "artist": artist, "year": year})


func _check_stats() -> void:
	print("\n[GROUP] CardStats counts and rates")
	var stats := CardStats.open(SCRATCH, false)
	var key: String = _card("Respect", "Aretha Franklin", 1967).song_key
	check(stats.difficulty(key) == 0 and stats.right_rate(key) < 0.0, "an unknown card has no difficulty and no rate")
	stats.record(key, 2, 2)
	check(stats.plays_of(key) == 1 and stats.tries_of(key) == 2 and stats.right_of(key) == 2, "one reveal: one play, its tries and hits")
	check(stats.difficulty(key) == 0, "under MIN_TRIES_RATED answers the card is not rated")
	stats.record(key, 1, 1)
	check(stats.difficulty(key) == 1, "always right: easy (1 pip)")
	stats.record(key, 3, 0)
	check(is_equal_approx(stats.right_rate(key), 0.5) and stats.difficulty(key) == 2, "half right: medium (2 pips)")
	stats.record(key, 5, 0)
	check(stats.difficulty(key) == 3, "mostly wrong (3 of 11): hard (3 pips)")
	stats.record(key, 2, 5)
	check(stats.right_of(key) == 5, "hits never exceed the tries of a reveal")
	var hard: String = _card("Obscure", "Nobody", 1983).song_key
	for i: int in 4:
		stats.record(hard, 1, 0)
	check(not stats.is_too_hard(hard, 5, 0.2), "four plays are not enough for the advice")
	stats.record(hard, 1, 0)
	check(stats.is_too_hard(hard, 5, 0.2), "five plays and nobody right: too hard")
	stats.record(hard, 0, 0)
	check(stats.plays_of(hard) == 6, "a reveal with no human answer still counts as a play")
	stats.record("", 1, 1)
	check(not stats.cards.has(""), "a card with no key is not recorded")


func _check_stats_file() -> void:
	print("\n[GROUP] CardStats file round trip")
	if FileAccess.file_exists(SCRATCH):
		DirAccess.remove_absolute(SCRATCH)
	var stats := CardStats.open(SCRATCH, true)
	stats.record("a|b", 3, 1)
	stats.flush()
	check(FileAccess.file_exists(SCRATCH), "flush writes the file")
	var again := CardStats.open(SCRATCH, true)
	check(again.plays_of("a|b") == 1 and again.tries_of("a|b") == 3 and again.right_of("a|b") == 1, "the counts come back from the file")
	var memory := CardStats.open(SCRATCH, false)
	check(memory.cards.is_empty(), "a store that does not persist never reads the file")
	DirAccess.remove_absolute(SCRATCH)
	check(not CardStats.shared().persistent, "the shared store does not persist under --isolated-settings")


func _check_recap() -> void:
	print("\n[GROUP] MatchRecap outcomes, awards and stats")
	NetworkManager.players = {
		1: {"name": "Giulia", "is_bot": false},
		2: {"name": "Marco", "is_bot": false},
		100: {"name": "Bot", "is_bot": true},
	}
	var recap := MatchRecap.new()
	add_child(recap)
	check(MatchRecap.find(get_tree()) == recap, "find() returns the recap of the running scene")
	var a: Card = _card("Alpha", "One", 1970)
	var b: Card = _card("Beta", "Two", 1980)
	var c: Card = _card("Gamma", "Three", 1990)
	var d: Card = _card("Delta", "Four", 2000)
	var shared_before: int = CardStats.shared().plays_of(a.song_key)
	recap.record(a, [MatchRecap.result(2, MatchRecap.Kind.WRONG), MatchRecap.result(1, MatchRecap.Kind.STOLE)])
	recap.record(b, [MatchRecap.result(2, MatchRecap.Kind.RIGHT), MatchRecap.result(2, MatchRecap.Kind.NAMED)])
	recap.record_answers(c, [1, 2, 100], [2, 100])
	recap.record_buzzer(d, 0, 1.0, [100])
	check(recap.entries.size() == 4, "four reveals recorded")
	var me: String = "Giulia" + tr("GOP_YOU")
	check(recap.outcome_text(recap.entries[0]["results"]) == tr("RECAP_STOLEN_BY") % me, "a theft reads 'Rubata da' the thief (the local player marked TU)")
	check(recap.outcome_text(recap.entries[1]["results"]).contains(tr("RECAP_NAMED_BY") % "Marco"), "a named card says who named it")
	check(recap.outcome_text(recap.entries[2]["results"]) == "Marco, Bot", "an answer round lists who was right")
	check(recap.outcome_text(recap.entries[3]["results"]) == tr("RECAP_NOBODY"), "nobody right reads Nessuno")
	check(MatchRecap.got_it(recap.entries[0]["results"]) and not MatchRecap.got_it(recap.entries[3]["results"]), "got_it is true for a stolen card, false when nobody got it")
	var stats: CardStats = CardStats.shared()
	check(stats.plays_of(a.song_key) == shared_before + 1 and stats.tries_of(a.song_key) >= 2, "every reveal reaches the per-card stats")
	check(stats.tries_of(c.song_key) == 2 and stats.right_of(c.song_key) == 1, "a bot's answer is left out of the stats")
	check(stats.plays_of(d.song_key) == 1 and stats.tries_of(d.song_key) == 0, "a card only a bot answered still counts as played")
	var lines: Array[String] = recap.awards()
	check(not lines.is_empty() and lines[0] == tr("RECAP_AWARD_STEALS") % [me, 1], "a theft makes the first award line")
	check(lines.size() <= MatchRecap.MAX_AWARDS, "at most MAX_AWARDS lines")
	var streaky := MatchRecap.new()
	add_child(streaky)
	for i: int in 3:
		streaky.record_buzzer(_card("S%d" % i, "X", 1990 + i), 2, 2.0 + i, [])
	var streak_lines: Array[String] = streaky.awards()
	check(streak_lines.has(tr("RECAP_AWARD_STREAK") % ["Marco", 3]), "three right in a row make a streak award")
	check(streak_lines.size() == 2 and streak_lines[1] == tr("RECAP_AWARD_FASTEST") % ["Marco", 3.0], "timed right answers make a speed award")
	streaky.queue_free()
	var taken: Dictionary = recap.take()
	check((taken["entries"] as Array).size() == 4 and (taken["entries"][0] as Dictionary).has("outcome"), "take() hands every song with its outcome")
	check(recap.entries.is_empty(), "take() empties the recap: a rematch starts afresh")
	recap.queue_free()
	await _check_track_row(c)


## The deck builder's rows show the difficulty the recap recorded.
func _check_track_row(rated: Card) -> void:
	var row: TrackRow = TrackRow.create(TrackRow.Mode.DECK)
	add_child(row)
	var stats: CardStats = CardStats.shared()
	stats.record(rated.song_key, 1, 0)
	row.setup(rated)
	await get_tree().process_frame
	var label: Label = row.get_node("%DifficultyLabel") as Label
	check(label.text == TrackRow.GLYPH_DIFFICULTY_PIP.repeat(stats.difficulty(rated.song_key)) and not label.text.is_empty(), "a rated card shows its difficulty pips")
	row.setup(_card("Never", "Played", 1999))
	check(label.text.is_empty(), "a recycled row with an unplayed card shows no pips")
	row.queue_free()


func _check_podium() -> void:
	print("\n[GROUP] the podium shows the recap")
	var recap := MatchRecap.new()
	add_child(recap)
	recap.record_answers(_card("Alpha", "One", 1970), [1], [1])
	recap.record_answers(_card("Beta", "Two", 1980), [1, 2], [])
	var podium: GameOverPodium = (load("res://scenes/overlays/GameOverPodium.tscn") as PackedScene).instantiate() as GameOverPodium
	add_child(podium)
	await get_tree().process_frame
	podium.setup([{"id": 1, "name": "Giulia", "score": 3}, {"id": 2, "name": "Marco", "score": 1}], "Giulia")
	check(podium.recap_column.visible and podium.recap_list.get_child_count() == 2, "one row per revealed song")
	var row: RecapRow = podium.recap_list.get_child(0) as RecapRow
	await get_tree().process_frame
	check(row != null and row.card.title == "Alpha", "rows keep the order of the reveals")
	check(row != null and (row.get_node("%Mark") as VerdictMark).kind() == VerdictMark.Kind.RIGHT, "a song somebody got wears the tick")
	check(recap.entries.is_empty(), "the podium took the recap")
	podium.queue_free()
	recap.queue_free()
	var bare: GameOverPodium = (load("res://scenes/overlays/GameOverPodium.tscn") as PackedScene).instantiate() as GameOverPodium
	add_child(bare)
	await get_tree().process_frame
	bare.setup([{"name": "Alice", "score": 2}], "Alice")
	check(not bare.recap_column.visible and not bare.awards_list.visible, "without a recap the podium shows neither list")
	bare.queue_free()
	await get_tree().process_frame


func _check_modes_record() -> void:
	print("\n[GROUP] every mode records at its reveal")
	for path: String in MODE_SCRIPTS:
		var source: String = FileAccess.get_file_as_string(path)
		check(source.contains("recap.record(") or source.contains("%MatchRecap.record"), "%s records the revealed cards" % path.get_file())
	var classic: String = FileAccess.get_file_as_string("res://scenes/app/GameScene.gd")
	check(classic.contains("variant.record_reveal(%MatchRecap"), "GameScene hands the verdict to the variant's recap hook")
