extends Node

## The genre families of a card (`GenreCatalog`): the iTunes and MusicBrainz names the decks
## carry, the head-first order of a hybrid, the families that always lead, the dominant
## family of a deck, and an icon and a name for every family.
##
## Run: godot --headless --path godot res://tests/test_genre_catalog.tscn

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	_test_store_names()
	_test_musicbrainz_names()
	_test_order()
	_test_unknown()
	_test_dominant()
	_test_filter()
	_test_icons()
	print("GENRE CATALOG RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _is(genre: String, expected: Array[StringName]) -> void:
	var got: Array[StringName] = GenreCatalog.families(genre)
	check(got == expected, "\"%s\" is %s (got %s)" % [genre, expected, got])


func _test_store_names() -> void:
	print("\n[GROUP] iTunes genre names (Italian store)")
	_is("Pop", [&"pop"])
	_is("Hip-Hop/Rap", [&"hiphop"])
	_is("Dance", [&"electronic"])
	_is("Colonne sonore", [&"soundtrack"])
	_is("Cantautori", [&"folk"])
	_is("Musica classica", [&"classical"])
	_is("Classica Crossover", [&"classical"])
	_is("Alternativa", [&"rock"])
	_is("R&B/Soul", [&"soul"])
	_is("Urban latino-americana", [&"modern", &"latin"])
	_is("Pop/Rock", [&"rock", &"pop"])
	_is("Natale: pop", [&"holiday", &"pop"])
	_is("Crooner", [&"jazz"])
	_is("Worldwide", [&"world"])
	_is("Pop arabo", [&"world", &"pop"])
	_is("Hard rock", [&"rock"])
	_is("Children's Music", [&"children"])
	_is("Singer/Songwriter", [&"folk"])
	_is("Christian & Gospel", [&"soul"])


func _test_musicbrainz_names() -> void:
	print("\n[GROUP] MusicBrainz genre names")
	_is("progressive rock", [&"rock"])
	_is("indie pop", [&"pop"])
	_is("drum and bass", [&"electronic"])
	_is("trip hop", [&"electronic"])
	_is("synthpop", [&"pop", &"electronic"])
	_is("bossa nova", [&"latin", &"jazz"])
	_is("emo", [&"punk"])
	_is("emo rap", [&"modern"])
	_is("happy hardcore", [&"electronic"])
	_is("rhythm and blues", [&"soul"])
	_is("música mexicana", [&"latin"])


func _test_order() -> void:
	print("\n[GROUP] a hybrid shows its head first, the occasion families lead")
	_is("jazz rap", [&"hiphop", &"jazz"])
	_is("rap rock", [&"rock", &"hiphop"])
	_is("latin trap", [&"modern", &"latin"])
	_is("trap", [&"modern"])
	_is("christmas jazz", [&"holiday", &"jazz"])
	_is("pop punk metal", [&"metal", &"punk"])
	check(GenreCatalog.head("Pop/Rock") == &"rock", "the head is the first family")
	check(GenreCatalog.families("  POP/ROCK ") == GenreCatalog.families("pop/rock"), "case and spaces do not matter")


func _test_unknown() -> void:
	print("\n[GROUP] no family, no icon")
	_is("", [])
	_is("Fitness & Workout", [])
	check(GenreCatalog.head("") == &"", "an unknown genre has no head")


func _cards(genres: Array[String]) -> Array[Card]:
	var cards: Array[Card] = []
	for g: String in genres:
		var c: Card = Card.new()
		c.genre = g
		cards.append(c)
	return cards


func _test_dominant() -> void:
	print("\n[GROUP] the dominant family of a deck")
	var counts: Dictionary = GenreCatalog.head_counts(_cards(["Pop", "Rock", "Pop/Rock", "Pop", "", "Fitness"]))
	check(counts == {&"pop": 2, &"rock": 2}, "every card counts once, for its head (got %s)" % counts)
	check(GenreCatalog.dominant(counts) == &"pop", "on a tie, the family met first")
	check(GenreCatalog.dominant(GenreCatalog.head_counts(_cards(["Rock", "trap", "drill"]))) == &"modern", "the most frequent wins")
	check(GenreCatalog.dominant(GenreCatalog.head_counts(_cards(["", "?"]))) == &"", "no known genre, no dominant")
	check(GenreCatalog.dominant({}) == &"", "an empty deck has none")


func _test_filter() -> void:
	print("\n[GROUP] the genre filter of the deck builder")
	var cards: Array[Card] = _cards(["Pop", "jazz rap", "Jazz", "", "Fitness"])
	var counts: Dictionary = GenreCatalog.family_counts(cards)
	check(counts == {&"pop": 1, &"hiphop": 1, &"jazz": 2}, "a hybrid counts for both of its families (got %s)" % counts)
	check(GenreCatalog.has_family("jazz rap", &"jazz") and GenreCatalog.has_family("jazz rap", &"hiphop"), "a hybrid is found under either family")
	check(not GenreCatalog.has_family("", &"pop"), "an unknown genre is under no family")
	var card: Card = Card.new()
	card.artist = "Nirvana"
	card.genre = "Grunge"
	check(card.search_text.contains("grunge"), "the text filter finds a song by its genre")

	var picker: GenrePicker = (load("res://scenes/ui/components/GenrePicker.tscn") as PackedScene).instantiate()
	add_child(picker)
	check(picker.item_count == 1 and picker.selected_family() == &"" and picker.disabled, "no genre known: only 'all genres', disabled")
	picker.set_counts(counts)
	check(picker.item_count == 4 and not picker.disabled, "one entry per family with songs, after 'all genres'")
	check(picker.get_item_text(1).begins_with(tr(GenreCatalog.name_key(&"pop"))) and picker.get_item_text(1).ends_with("1"), "entries follow the family order and carry the count")
	check(picker.get_item_icon(1) == GenreCatalog.icon(&"pop"), "each entry shows its family's icon")
	picker.select(3)
	picker.set_counts({&"jazz": 5, &"rock": 1})
	check(picker.selected_family() == &"jazz", "a picked family that still has songs stays picked")
	picker.set_counts({&"rock": 1})
	check(picker.selected_family() == &"", "a picked family with no song left falls back to all genres")
	picker.free()


func _test_icons() -> void:
	print("\n[GROUP] every family has an icon and a name")
	var missing: Array[StringName] = []
	var unnamed: Array[StringName] = []
	for family: StringName in GenreCatalog.FAMILIES:
		if GenreCatalog.icon(family) == null:
			missing.append(family)
		if tr(GenreCatalog.name_key(family)) == String(GenreCatalog.name_key(family)):
			unnamed.append(family)
	check(missing.is_empty(), "the icon set covers every family %s" % [missing])
	check(unnamed.is_empty(), "strings.csv names every family %s" % [unnamed])
	for family: StringName in GenreCatalog.FAMILY_WORDS:
		check(GenreCatalog.FAMILIES.has(family), "%s is a listed family" % family)
	check(GenreCatalog.PRIORITY.all(func(f: StringName) -> bool: return GenreCatalog.FAMILIES.has(f)), "the leading families are listed")
	check(GenreCatalog.icon(&"nope") == null, "an unknown family has no icon")
