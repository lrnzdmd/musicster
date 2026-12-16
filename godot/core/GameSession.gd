extends Node

## Manages local game session state, active player timeline, and selected deck.

var selected_deck_path: String = ""
var my_timeline: Array = []
var active_track_id: String = ""
var active_stream_url: String = ""
var active_player_id: int = 0
var current_turn_phase: String = "IDLE"
var is_single_player: bool = false
var bots_roster: Array[Dictionary] = []

func _ready() -> void:
	# Initialize default deck from DecksManager when ready
	if DecksManager.is_ready():
		_init_default_deck()
	else:
		DecksManager.decks_manager_ready.connect(_init_default_deck)

func _init_default_deck() -> void:
	if not selected_deck_path.is_empty():
		return
	var decks: Dictionary = DecksManager.get_available_deck_paths()
	if not decks.is_empty():
		selected_deck_path = decks.values()[0]
	else:
		selected_deck_path = ""

## The deck a match plays, loaded by the host when the match starts (every mode scene calls this,
## never `Deck.load_json` directly). The player's own MP3s get per-match `relay://` urls and lose
## everything about their file (`TrackRelay.begin_match`); a deck of iTunes previews is unchanged.
## Only playable cards are dealt (`Deck.is_playable_card`): a card with no year stays out.
func load_match_deck() -> Deck:
	var deck: Deck = Deck.load_json(selected_deck_path)
	deck.cards.assign(deck.cards.filter(Deck.is_playable_card))
	# The host's foils: a revealed card carries its pattern to every peer.
	FoilCollection.shared().apply(FoilCollection.deck_key(selected_deck_path), deck.cards, Progression.foil_rules())
	return TrackRelay.begin_match(deck)

func reset_session() -> void:
	my_timeline.clear()
	active_track_id = ""
	active_stream_url = ""
	active_player_id = 0
	current_turn_phase = "IDLE"
	is_single_player = false
	bots_roster.clear()
