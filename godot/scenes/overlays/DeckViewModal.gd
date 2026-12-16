class_name DeckViewModal
extends BaseModal

## Modal allowing card-by-card inspection of any deck.
## Features search by title/artist/year, decade filter chips (with each decade's count), a
## virtual list of compact track rows (the selected one is yellow, each with a play button), a
## real card preview with its text underneath, the deck's statistics headed by its dominant
## genre (`DominantGenre`), and audio preview
## playback. Keyboard: Up/Down move the selection, Space/Enter play or stop it.
##
## Foil: a deck opened by its path lets the player make up to `FoilUnlocks.max_foils_per_deck` of
## its cards foil, each with an unlocked pattern (`FoilPicker` under the preview, Left/Right on the
## keyboard). The choice is the player's `FoilCollection`, saved at once; the preview card wears it
## immediately and the list marks foil cards.

const ROW_H: float = 44.0
const ROW_GAP: float = 6.0
## The most frequent artist is named only when they hold at least this many cards.
const TOP_ARTIST_MIN_CARDS: int = 2

@onready var header: ModalHeader = %Header
@onready var search_line_edit: SearchField = %SearchLineEdit
@onready var clear_search_btn: Button = %ClearSearchButton
@onready var _decades: DecadeChips = %Decades
@onready var _cards_scroll: ScrollContainer = %CardsScroll
@onready var _empty_state: VBoxContainer = %EmptyState
@onready var preview_card: CardUI = %PreviewCard
@onready var _preview_title: Label = %PreviewTitle
@onready var _preview_artist: Label = %PreviewArtist
@onready var listen_btn: Button = %ListenButton
@onready var audio_status_lbl: Label = %AudioStatusLabel
@onready var _stats_label: Label = %StatsLabel
@onready var _dominant_genre: DominantGenre = %DominantGenre
@onready var _preview: PreviewPlayer = %PreviewPlayer
@onready var _foil_picker: FoilPicker = %FoilPicker

## The deck's key in the player's `FoilCollection`; empty for a deck handed over without a path
## (then there is no foil choice).
var _foil_deck: String = ""

var current_deck: Deck = null
var all_cards: Array[Card] = []
var filtered_cards: Array[Card] = []
var inspected_card_idx: int = -1
## The preview state lives in the PreviewPlayer; these read it for the callers that ask the modal.
var is_preview_playing: bool:
	get:
		return _preview != null and _preview.current_card != null
var _playing_card: Card:
	get:
		return _preview.current_card if _preview != null else null

var _list: VirtualList
var _custom_title: String = ""
var _query: String = ""

func _ready() -> void:
	super._ready()
	_list = VirtualList.new(_cards_scroll, ROW_H, _make_row, _bind_row, ROW_GAP)
	preview_card.hover_scale_enabled = false
	header.close_pressed.connect(_on_close_pressed)
	clear_search_btn.pressed.connect(search_line_edit.clear_search)
	search_line_edit.search_changed.connect(_on_search_changed)
	listen_btn.pressed.connect(_on_listen_pressed)
	_decades.decade_selected.connect(_on_decade_pressed)
	_preview.playing_changed.connect(_on_preview_changed)
	_foil_picker.pattern_chosen.connect(_on_foil_chosen)
	_apply_deck()
	Tutorials.show_intro(&"screen_deck_view")

func set_deck(deck_or_path: Variant, custom_title: String = "") -> void:
	_stop_audio_playback()
	_foil_deck = ""
	if deck_or_path is Deck:
		current_deck = deck_or_path
	elif deck_or_path is String:
		current_deck = Deck.load_json(deck_or_path)
		_foil_deck = FoilCollection.deck_key(deck_or_path)
	all_cards.clear()
	if current_deck:
		all_cards.assign(current_deck.cards)
		if not _foil_deck.is_empty():
			FoilCollection.shared().apply(_foil_deck, all_cards, Progression.foil_rules())
	_custom_title = custom_title
	if is_node_ready():
		_apply_deck()

## Shows the loaded deck: title, decade counts, statistics and the (unfiltered) list. Before
## the node is ready only the state is kept.
func _apply_deck() -> void:
	if not current_deck or current_deck.name.is_empty():
		header.title = _custom_title if not _custom_title.is_empty() else tr("DV_TITLE")
	else:
		header.title = _custom_title if not _custom_title.is_empty() else current_deck.name
	var decades: Dictionary = {}
	for card: Card in all_cards:
		if card.year > 0:
			decades[card.decade] = int(decades.get(card.decade, 0)) + 1
	# The chips carry the songs per decade; the statistics line adds what they cannot show.
	_decades.set_counts(decades)
	_stats_label.text = _stats_text()
	_dominant_genre.show_counts(GenreCatalog.head_counts(all_cards))
	_apply_filters()

## Year span, artist count, the most frequent artist and the cards without audio.
func _stats_text() -> String:
	if all_cards.is_empty():
		return ""
	var first: int = 9999
	var last: int = 0
	var artists: Dictionary = {}
	var silent: int = 0
	for card: Card in all_cards:
		if card.year > 0:
			first = mini(first, card.year)
			last = maxi(last, card.year)
		artists[card.artist] = int(artists.get(card.artist, 0)) + 1
		if not card.can_play():
			silent += 1
	var top: String = ""
	var top_count: int = 0
	for artist: String in artists:
		if int(artists[artist]) > top_count:
			top = artist
			top_count = int(artists[artist])
	var lines: Array[String] = [tr("DV_STATS_SPAN") % [first, last, artists.size()]]
	if top_count >= TOP_ARTIST_MIN_CARDS:
		lines.append(tr("DV_STATS_TOP") % [top, top_count])
	if silent > 0:
		lines.append(tr("DV_STATS_SILENT") % silent)
	return "\n".join(lines)

func _on_decade_pressed(_decade: int) -> void:
	SoundManager.play_chip_clack()
	_apply_filters()

func _on_search_changed(query: String) -> void:
	_query = query.to_lower().strip_edges()
	_apply_filters()

func _apply_filters() -> void:
	var decade: int = _decades.selected()
	filtered_cards.clear()
	for card: Card in all_cards:
		if decade >= 0 and card.decade != decade:
			continue
		if not _query.is_empty() and not card.search_text.contains(_query):
			continue
		filtered_cards.append(card)
	inspected_card_idx = 0 if not filtered_cards.is_empty() else -1
	header.kicker = tr("DV_TOTAL") % [str(filtered_cards.size()), str(all_cards.size())]
	_empty_state.visible = filtered_cards.is_empty()
	_cards_scroll.visible = not filtered_cards.is_empty()
	_list.set_count(filtered_cards.size(), true)
	_update_preview()

# --- Rows ---

func _make_row() -> TrackRow:
	var row: TrackRow = TrackRow.create(TrackRow.Mode.VIEW, true)
	row.playable = true
	row.selected.connect(func(_card: Card, index: int) -> void: _select_card(index))
	row.play_pressed.connect(func(card: Card) -> void:
		_select_card(filtered_cards.find(card))
		_preview.toggle(card)
	)
	return row

func _bind_row(row: Control, index: int) -> void:
	var card: Card = filtered_cards[index]
	(row as TrackRow).setup(card, index, _preview.is_playing(card), false, "", index == inspected_card_idx)

func _select_card(idx: int) -> void:
	if idx < 0 or idx >= filtered_cards.size():
		return
	inspected_card_idx = idx
	_scroll_to(idx)
	_list.rebind()
	_update_preview()

## Keeps the selected row inside the visible part of the list.
func _scroll_to(idx: int) -> void:
	var top: float = idx * ROW_H
	if top < _cards_scroll.scroll_vertical:
		_cards_scroll.scroll_vertical = int(top)
	elif top + ROW_H > _cards_scroll.scroll_vertical + _cards_scroll.size.y:
		_cards_scroll.scroll_vertical = int(top + ROW_H - _cards_scroll.size.y)

func _input(event: InputEvent) -> void:
	if not event.is_pressed() or (not OverlayManager.modal_stack.is_empty() and OverlayManager.modal_stack.back() != self):
		return
	if event.is_action_pressed(&"ui_down"):
		_select_card(mini(inspected_card_idx + 1, filtered_cards.size() - 1))
	elif event.is_action_pressed(&"ui_up"):
		_select_card(maxi(inspected_card_idx - 1, 0))
	elif (event.is_action_pressed(&"ui_left") or event.is_action_pressed(&"ui_right")) and _foil_picker.visible and not search_line_edit.has_focus():
		_foil_picker.step(-1 if event.is_action_pressed(&"ui_left") else 1)
	elif event.is_action_pressed(&"ui_accept") and not search_line_edit.has_focus():
		_on_listen_pressed()
	else:
		return
	get_viewport().set_input_as_handled()

# --- Preview ---

func _is_inspected_card_playing() -> bool:
	if inspected_card_idx < 0 or inspected_card_idx >= filtered_cards.size():
		return false
	return _preview.is_playing(filtered_cards[inspected_card_idx])

func _update_preview() -> void:
	if inspected_card_idx < 0 or inspected_card_idx >= filtered_cards.size():
		preview_card.visible = false
		_preview_title.text = ""
		_preview_artist.text = ""
		listen_btn.disabled = true
		listen_btn.text = tr("DV_LISTEN")
		audio_status_lbl.text = tr("DV_NONE_SELECTED")
		_foil_picker.visible = false
		return

	var card: Card = filtered_cards[inspected_card_idx]
	preview_card.visible = true
	preview_card.setup(card, true)
	preview_card.reveal(false)
	# The card shows year, title and artist, but small and stylised: say them in plain text too.
	_preview_title.text = card.title
	_preview_artist.text = "%d • %s" % [card.year, card.artist]
	_refresh_foil_ui(card)
	_refresh_audio_ui()

## The foil choice of the inspected card (hidden for a deck without a path).
func _refresh_foil_ui(card: Card) -> void:
	_foil_picker.visible = not _foil_deck.is_empty()
	if _foil_deck.is_empty():
		return
	var rules: FoilUnlocks = Progression.foil_rules()
	var collection: FoilCollection = FoilCollection.shared()
	_foil_picker.show_choice(card.foil_pattern, rules.unlocked_patterns, collection.can_foil(_foil_deck, card.song_key, rules),
		collection.count(_foil_deck), rules.max_foils_per_deck)

## The player stepped the inspected card to `pattern` (-1 = plain): saved, worn by the preview at
## once, marked in the list.
func _on_foil_chosen(pattern: int) -> void:
	if _foil_deck.is_empty() or inspected_card_idx < 0 or inspected_card_idx >= filtered_cards.size():
		return
	var card: Card = filtered_cards[inspected_card_idx]
	if not FoilCollection.shared().set_pattern(_foil_deck, card.song_key, pattern, Progression.foil_rules()):
		return
	card.foil_pattern = pattern
	if pattern >= 0:
		Progression.emit(ProgressStats.FOILS_SET)
		SoundManager.play_token_bling()
	else:
		SoundManager.play_chip_clack()
	preview_card.setup(card, true)
	preview_card.reveal(false)
	_refresh_foil_ui(card)
	_list.rebind()

## The listen button and the status line for the inspected card.
func _refresh_audio_ui() -> void:
	var card: Card = filtered_cards[inspected_card_idx]
	var is_this_playing: bool = _is_inspected_card_playing()
	listen_btn.disabled = not card.can_play()
	listen_btn.text = tr("DV_STOP") if is_this_playing else tr("DV_LISTEN")
	if not card.can_play():
		audio_status_lbl.text = tr("DV_NO_AUDIO")
	elif is_this_playing:
		audio_status_lbl.text = tr("DV_PLAYING")
	else:
		audio_status_lbl.text = tr("DV_READY")

func _on_listen_pressed() -> void:
	if inspected_card_idx < 0 or inspected_card_idx >= filtered_cards.size():
		return
	var card: Card = filtered_cards[inspected_card_idx]
	if card.can_play():
		_preview.toggle(card)

func _on_preview_changed(_card: Card, _playing: bool) -> void:
	_list.rebind()
	if inspected_card_idx >= 0 and inspected_card_idx < filtered_cards.size():
		_refresh_audio_ui()
		return
	listen_btn.text = tr("DV_LISTEN")
	audio_status_lbl.text = tr("DV_CLICK_TO_LISTEN")

func _stop_audio_playback() -> void:
	# set_deck() can run before the modal is ready, when there is no player yet.
	if _preview != null:
		_preview.stop()

func _on_close_pressed() -> void:
	_stop_audio_playback()
	close()
