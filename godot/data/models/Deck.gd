class_name Deck
extends Resource

## Data model for a full Deck containing metadata and cards.

@export var name: String = "Nuovo Mazzo"
@export var description: String = ""
@export var cards: Array[Card] = []

const CARDS_PER_PLAYER: int = 25
const MIN_PLAYABLE_CARDS: int = 25
const MAX_PLAYERS_CAP: int = 8

var card_count: int:
	get:
		return cards.size()

## A card a match can deal: it has a year (a card without one would be "the oldest" on every
## timeline and could never score in Bersaglio) and, if local, its file is still there. The match
## deck (`GameSession.load_match_deck`) keeps exactly these, so playability and the match agree.
static func is_playable_card(c: Card) -> bool:
	return c != null and c.year > 0 and not c.is_missing_file()

## Cards that can be played (`is_playable_card`).
static func count_playable(list: Array[Card]) -> int:
	var count: int = 0
	for c in list:
		if is_playable_card(c):
			count += 1
	return count

func playable_count() -> int:
	return count_playable(cards)

## Returns the maximum number of players this deck can support (0 if under construction, up to 8).
func get_max_players_supported() -> int:
	return mini(MAX_PLAYERS_CAP, floori(float(playable_count()) / CARDS_PER_PLAYER))

## Returns true if the deck has fewer than 25 playable cards and is considered under construction.
func is_under_construction() -> bool:
	return playable_count() < MIN_PLAYABLE_CARDS

## Checks whether the deck has enough playable cards to support the given number of players.
func is_playable_for_players(player_count: int) -> bool:
	var needed: int = maxi(1, player_count) * CARDS_PER_PLAYER
	return playable_count() >= needed

func shuffle() -> void:
	cards.shuffle()

func to_dict() -> Dictionary:
	var card_dicts: Array = []
	for c in cards:
		if c != null:
			card_dicts.append(c.to_dict())
	return {
		"name": name,
		"description": description,
		"cards": card_dicts
	}

## Reads a deck from a JSON file (see `from_json_text` for the accepted shapes). A missing or broken
## file gives an empty deck (with a warning) so a caller never has to check for null.
static func load_json(file_path: String) -> Deck:
	if not FileAccess.file_exists(file_path):
		push_warning("Deck file does not exist: " + file_path)
		return Deck.new()
	var deck: Deck = from_json_text(FileAccess.get_file_as_string(file_path), file_path.get_file().get_basename())
	if deck == null:
		push_error("JSON parse error in " + file_path)
		return Deck.new()
	return deck

## Parses a deck from JSON text: the structured format ({name, description, cards}), its
## Italian-key variant ({nomemazzo, descmazzo, mazzo}) or a plain array of cards. `fallback_name`
## names a deck whose JSON has none. Returns null when the text is not JSON of a deck shape (a deck
## shared through the clipboard can be anything the player pasted); callers that need cards check them.
static func from_json_text(text: String, fallback_name: String = "") -> Deck:
	var data: Variant = JSON.parse_string(text)
	var deck: Deck = Deck.new()
	var card_list: Array = []
	if data is Dictionary:
		deck.name = str(data.get("name", data.get("listname", data.get("nomemazzo", fallback_name))))
		deck.description = str(data.get("description", data.get("descmazzo", "")))
		var raw_cards: Variant = data.get("cards", data.get("mazzo", []))
		if raw_cards is Array:
			card_list = raw_cards
	elif data is Array:
		# Legacy format: plain array of cards [ {card}, {card} ]
		deck.name = fallback_name
		deck.description = "Mazzo importato"
		card_list = data
	else:
		return null

	for item in card_list:
		if item is Dictionary:
			deck.cards.append(Card.from_dict(item))
	return deck
