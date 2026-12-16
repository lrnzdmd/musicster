extends Node

## Regression: a card must never show the scene's placeholder text before its own data.
## The year used to flash the authored "1984" at every reveal.
##
## Run: godot --headless --path godot res://tests/test_card_labels.tscn

var failures: int = 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)

func _run() -> void:
	var card: CardUI = load("res://scenes/ui/Card.tscn").instantiate() as CardUI
	add_child(card)
	await get_tree().process_frame

	var data: Card = Card.from_dict({"title": "Canzone", "artist": "Autore", "year": 1971})
	card.setup(data, false)
	check(card.year_lbl.text == "1971", "year follows the data before the reveal")
	check(card.title_lbl.text == "Canzone", "title follows the data before the reveal")
	check(card.artist_lbl.text == "Autore", "artist follows the data before the reveal")

	card.setup(null, false)
	check(card.year_lbl.text == "", "without data the year label is empty, not a placeholder")
	check(card.title_lbl.text == "", "without data the title label is empty")

	# Deck shuffling verification
	var deck: Deck = Deck.load_json("res://data/decks/megamix-1.json")
	check(deck != null and deck.cards.size() > 10, "deck loads cards successfully")
	var original_urls: Array = []
	for c in deck.cards:
		original_urls.append(c.url)
	deck.shuffle()
	check(deck.cards.size() == original_urls.size(), "deck size unchanged after shuffle")
	var shuffled_urls: Array = []
	for c in deck.cards:
		shuffled_urls.append(c.url)
	check(shuffled_urls != original_urls, "deck cards are shuffled out of original order")

	print("CARD LABELS RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)

func _ready() -> void:
	_run()
