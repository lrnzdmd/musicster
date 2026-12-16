@tool
class_name LayoutProfile
extends Resource

## The sizes of the game's building blocks, in design-canvas pixels (1920×1080): cards, timeline
## slots and modal panels (docs/LOOK_TUNING_PLAN.md, Phase 2b).
##
## `data/look/layout.tres` is the shipped profile; `LayoutProfile.get_default()` returns it. Like
## the juice it is a plain resource, not an autoload, so `@tool` components read it in the editor
## too. Cards are always 2:3: an artist sets the width and the height follows, because the card
## art (cover, year banner, text) is laid out for that shape.
##
## The sizes are the *base* the screens start from: a timeline or a row of answer cards still
## shrinks its cards to fit the screen (`AdaptiveCardRow`, the Classic board zoom).

const DEFAULT_PATH: String = "res://data/look/layout.tres"
## Height of a card for each pixel of width.
const CARD_RATIO: float = 1.5

## Width classes of a modal panel (`BaseModal.size_class`). Custom keeps the scene's own size.
enum ModalSize { CUSTOM, COMPACT, SMALL, MEDIUM, LARGE, WIDE }

@export_group("Cards")
## Width of a card on the Classic table: the timeline, the mystery card and the deck under it.
## Also the size of an open timeline slot.
@export_range(80.0, 300.0, 1.0, "suffix:px") var table_card_width: float = 148.0
## Width of an answer card in MusicQuiz and Musicabanda, before the row fits it to the screen.
@export_range(80.0, 300.0, 1.0, "suffix:px") var option_card_width: float = 140.0

@export_group("Bets")
## Side of the square that marks a bet on a timeline slot (`BetToken`). It sits in the middle of the
## open slot, so it should stay under `table_card_width`.
@export_range(64.0, 200.0, 1.0, "suffix:px") var bet_token_size: float = 128.0
## Side of the small copy of that token in each row of the bets list beside the table
## (`BetLedgerPanel`, a `BetToken` with `compact` on): only the order number fits on its plate.
@export_range(28.0, 96.0, 1.0, "suffix:px") var bet_ledger_token_size: float = 44.0

@export_group("Modals")
## The pause menu.
@export_range(300.0, 1800.0, 10.0, "suffix:px") var modal_compact_width: float = 460.0
## Confirmations, messages, naming a song, the remote pause.
@export_range(300.0, 1800.0, 10.0, "suffix:px") var modal_small_width: float = 600.0
## Settings and the game-over podium.
@export_range(300.0, 1800.0, 10.0, "suffix:px") var modal_medium_width: float = 760.0
## Room rules and choosing an opponent.
@export_range(300.0, 1800.0, 10.0, "suffix:px") var modal_large_width: float = 840.0
## Starting a game: play, single player, random deck.
@export_range(300.0, 1800.0, 10.0, "suffix:px") var modal_wide_width: float = 920.0

static var _default: LayoutProfile = null


## The project-wide profile, loaded once. Falls back to script defaults if the file is missing.
static func get_default() -> LayoutProfile:
	if _default == null:
		if ResourceLoader.exists(DEFAULT_PATH):
			_default = load(DEFAULT_PATH) as LayoutProfile
		if _default == null:
			_default = LayoutProfile.new()
	return _default


func table_card_size() -> Vector2:
	return Vector2(table_card_width, table_card_width * CARD_RATIO)


func option_card_size() -> Vector2:
	return Vector2(option_card_width, option_card_width * CARD_RATIO)


## Minimum width of a modal panel of this class; 0 for Custom.
func modal_width(size_class: ModalSize) -> float:
	match size_class:
		ModalSize.COMPACT:
			return modal_compact_width
		ModalSize.SMALL:
			return modal_small_width
		ModalSize.MEDIUM:
			return modal_medium_width
		ModalSize.LARGE:
			return modal_large_width
		ModalSize.WIDE:
			return modal_wide_width
	return 0.0
