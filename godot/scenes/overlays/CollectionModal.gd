class_name CollectionModal
extends BaseModal

## Modal allowing players to browse available decks as tiles (cover mosaic, name, size, decades),
## read the inspected deck's detail, and select, view, edit, duplicate, export or delete it. Also
## creates new decks and imports a deck another player exported (JSON on the clipboard).
## Deck names have one spelling: the list's title is used in the tile and in the detail.

const DECK_TILE: PackedScene = preload("res://scenes/ui/components/DeckTile.tscn")
const DECK_VIEW: PackedScene = preload("res://scenes/overlays/DeckViewModal.tscn")
const DECK_BUILDER: PackedScene = preload("res://scenes/overlays/DeckBuilderModal.tscn")
## How many album covers make a mosaic (2x2). With fewer covers a single one is shown.
const MOSAIC_COVERS: int = 4
## Sample tracks listed in the detail pane, spread across the deck.
const SAMPLE_TRACKS: int = 6

@onready var header: ModalHeader = %Header
@onready var _empty_state: VBoxContainer = %EmptyState
@onready var _detail_box: VBoxContainer = %DetailBox
@onready var _detail_mosaic: GridContainer = %DetailMosaic
@onready var _detail_decades: DecadeBar = %DetailDecades
@onready var _sample_tracks_box: VBoxContainer = %SampleTracksBox
@onready var _active_badge: PanelContainer = %ActiveBadge
@onready var _cards_chip_text: Label = %CardsChipText
@onready var _players_chip_text: Label = %PlayersChipText
@onready var deck_list_box: VBoxContainer = %DeckListBox
@onready var deck_title_lbl: Label = %DeckTitleLabel
@onready var deck_desc_lbl: Label = %DeckDescLabel
@onready var card_count_lbl: Label = %CardCountLabel
@onready var select_btn: Button = %SelectDeckButton
@onready var view_cards_btn: Button = %ViewCardsButton
@onready var new_deck_btn: Button = %NewDeckButton
@onready var import_deck_btn: Button = %ImportDeckButton
@onready var edit_deck_btn: Button = %EditDeckButton
@onready var delete_deck_btn: Button = %DeleteDeckButton
@onready var duplicate_deck_btn: Button = %DuplicateDeckButton
@onready var export_deck_btn: Button = %ExportDeckButton
@onready var actions_box: HBoxContainer = %DeckActionsBox

var available_decks: Dictionary = {}
var inspected_deck_path: String = ""

# Async deck loading state
var _deck_load_index: int = 0
var _deck_names_ordered: Array = []
## path -> its DeckTile
var _tiles: Dictionary = {}
## path -> {"deck": Deck, "count": int, "wip": bool, "max_players": int, "decades": Dictionary}
var _deck_info: Dictionary = {}
## path -> display title, the one spelling used by tile and detail.
var _titles: Dictionary = {}

func _ready() -> void:
	super._ready()
	header.close_pressed.connect(_on_close_pressed)
	select_btn.pressed.connect(_on_select_pressed)
	view_cards_btn.pressed.connect(_on_view_cards_pressed)
	new_deck_btn.pressed.connect(_open_builder.bind(""))
	import_deck_btn.pressed.connect(_on_import_pressed)
	edit_deck_btn.pressed.connect(func() -> void:
		if not inspected_deck_path.is_empty():
			_open_builder(inspected_deck_path)
	)
	delete_deck_btn.pressed.connect(_on_delete_deck_pressed)
	duplicate_deck_btn.pressed.connect(_on_duplicate_pressed)
	export_deck_btn.pressed.connect(_on_export_pressed)
	_populate_decks()
	Tutorials.show_intro(&"screen_collection")

func _populate_decks() -> void:
	for child in deck_list_box.get_children():
		child.queue_free()
	_tiles.clear()
	_deck_info.clear()
	_titles.clear()

	available_decks = DecksManager.get_available_deck_paths_fast()

	if available_decks.is_empty():
		_show_empty_state()
		return

	_empty_state.visible = false
	_detail_box.visible = true
	actions_box.visible = true

	if not available_decks.values().has(inspected_deck_path):
		if available_decks.values().has(GameSession.selected_deck_path):
			inspected_deck_path = GameSession.selected_deck_path
		else:
			inspected_deck_path = available_decks.values()[0]

	# Phase 1: create the tiles IMMEDIATELY with just names (no JSON parsing)
	_deck_load_index = 0
	_deck_names_ordered = available_decks.keys()
	for deck_name in _deck_names_ordered:
		var path: String = available_decks[deck_name]
		_titles[path] = String(deck_name).to_upper()
		var tile: DeckTile = DECK_TILE.instantiate() as DeckTile
		deck_list_box.add_child(tile)
		tile.setup(path, _titles[path])
		tile.set_selected(path == inspected_deck_path)
		tile.set_active(path == GameSession.selected_deck_path)
		tile.pressed.connect(_on_tile_pressed)
		_tiles[path] = tile

	# Phase 2: start async metadata loading (card counts, covers, decades)
	call_deferred("_load_next_deck_metadata")

	# Phase 3: defer initial inspection so modal paints first
	call_deferred("_do_initial_inspect")

func _do_initial_inspect() -> void:
	_inspect_deck(inspected_deck_path)

func _on_tile_pressed(path: String) -> void:
	SoundManager.play_chip_clack()
	_inspect_deck(path)

func _show_empty_state() -> void:
	_empty_state.visible = true
	_detail_box.visible = false
	actions_box.visible = false
	inspected_deck_path = ""

func _load_next_deck_metadata() -> void:
	# Load one deck's metadata per frame to keep UI responsive
	if _deck_load_index >= _deck_names_ordered.size():
		return

	var deck_name: String = _deck_names_ordered[_deck_load_index]
	var path: String = available_decks[deck_name]
	var info: Dictionary = _get_deck_info(path)
	var tile: DeckTile = _tiles.get(path) as DeckTile
	if tile != null:
		var sub: String = tr("COL_TILE_WIP") % info["count"] if info["wip"] else tr("COL_TILE_PLAYABLE") % [info["count"], info["max_players"]]
		tile.set_info(sub, info["decades"])
		_fill_mosaic(tile.get_mosaic(), info["deck"] as Deck)

	_deck_load_index += 1

	# Schedule next if more to load
	if _deck_load_index < _deck_names_ordered.size():
		call_deferred("_load_next_deck_metadata")

## Loads (once) a deck and the numbers the tiles and the detail pane need.
func _get_deck_info(path: String) -> Dictionary:
	if _deck_info.has(path):
		return _deck_info[path]
	var deck: Deck = Deck.load_json(path)
	var decades: Dictionary = {}
	for c: Card in deck.cards:
		if c.year > 0:
			decades[c.decade] = int(decades.get(c.decade, 0)) + 1
	var info: Dictionary = {
		"deck": deck,
		"count": deck.cards.size(),
		"wip": deck.is_under_construction(),
		"max_players": deck.get_max_players_supported(),
		"decades": decades,
	}
	_deck_info[path] = info
	return info

## Fills a cover frame's grid with up to four album covers of the deck (a 2x2 mosaic), or one
## cover, or a vinyl when the deck has no artwork. Covers arrive asynchronously through ArtCache;
## a cold cache or no network simply leaves the ink frame empty.
func _fill_mosaic(grid: GridContainer, deck: Deck) -> void:
	for child: Node in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	var urls: Array[String] = _cover_urls(deck, MOSAIC_COVERS)
	if urls.is_empty():
		grid.columns = 1
		var vinyl: VinylMark = VinylMark.new()
		vinyl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vinyl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(vinyl)
		return
	var shown: int = MOSAIC_COVERS if urls.size() >= MOSAIC_COVERS else 1
	grid.columns = 2 if shown > 1 else 1
	for i: int in shown:
		var cell: TextureRect = TextureRect.new()
		cell.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cell.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grid.add_child(cell)
		ArtCache.load_art_async(urls[i], func(tex: Texture2D) -> void:
			if tex != null and is_instance_valid(cell):
				cell.texture = tex
		)

## Distinct cover URLs spread across the deck, so the mosaic shows different eras.
func _cover_urls(deck: Deck, wanted: int) -> Array[String]:
	var urls: Array[String] = []
	var total: int = deck.cards.size()
	if total == 0:
		return urls
	# Evenly spread picks first, then every card in order as a fallback for decks with gaps.
	var order: Array[int] = []
	for k: int in wanted:
		order.append(int(float(k) * float(total) / float(wanted)))
	for i: int in total:
		order.append(i)
	var seen: Dictionary = {}
	for index: int in order:
		var url: String = deck.cards[index].art_url
		if url.is_empty() or seen.has(url):
			continue
		seen[url] = true
		urls.append(url)
		if urls.size() >= wanted:
			break
	return urls

func _inspect_deck(path: String) -> void:
	inspected_deck_path = path
	if path.is_empty() or not available_decks.values().has(path):
		return
	var info: Dictionary = _get_deck_info(path)
	var deck: Deck = info["deck"] as Deck
	var is_active: bool = (path == GameSession.selected_deck_path)

	# Tiles: selection is yellow, the active deck wears the ATTIVO badge.
	for tile_path: String in _tiles:
		var tile: DeckTile = _tiles[tile_path]
		tile.set_selected(tile_path == path)
		tile.set_active(tile_path == GameSession.selected_deck_path)

	deck_title_lbl.text = _titles.get(path, deck.name.to_upper())
	_cards_chip_text.text = tr("COL_CHIP_CARDS") % info["count"]
	_players_chip_text.get_parent().visible = not info["wip"]
	_players_chip_text.text = tr("COL_CHIP_PLAYERS") % info["max_players"]
	_active_badge.visible = is_active

	card_count_lbl.visible = info["wip"]
	card_count_lbl.text = tr("COL_WIP_HINT") % Deck.MIN_PLAYABLE_CARDS
	deck_desc_lbl.visible = not deck.description.is_empty()
	deck_desc_lbl.text = deck.description

	_detail_decades.set_data(info["decades"])
	_fill_mosaic(_detail_mosaic, deck)
	_fill_sample_tracks(deck)

	if info["wip"]:
		select_btn.visible = true
		select_btn.text = tr("COL_IN_PROGRESS")
		select_btn.icon = null
		select_btn.disabled = true
	else:
		# The active deck is shown as a badge, not as a dead button.
		select_btn.visible = not is_active
		select_btn.text = tr("COL_SELECT")
		select_btn.icon = UiIcons.GO
		select_btn.disabled = false
	# Hidden in the scene until a deck is inspected (the empty collection has nothing to edit).
	edit_deck_btn.visible = true
	delete_deck_btn.visible = true
	export_deck_btn.disabled = deck.cards.is_empty()

func _fill_sample_tracks(deck: Deck) -> void:
	for child: Node in _sample_tracks_box.get_children():
		_sample_tracks_box.remove_child(child)
		child.queue_free()
	var total: int = deck.cards.size()
	if total == 0:
		var none: Label = Label.new()
		none.text = tr("COL_NO_TRACKS")
		none.theme_type_variation = &"LabelMuted"
		_sample_tracks_box.add_child(none)
		return
	var shown: int = mini(SAMPLE_TRACKS, total)
	for i: int in shown:
		var c: Card = deck.cards[int(float(i) * float(total) / float(shown))]
		var row: TrackRow = TrackRow.create(TrackRow.Mode.VIEW)
		row.setup(c)
		_sample_tracks_box.add_child(row)

func _on_select_pressed() -> void:
	if inspected_deck_path.is_empty():
		return
	SoundManager.play("token_bling")
	GameSession.selected_deck_path = inspected_deck_path
	_inspect_deck(inspected_deck_path)

func _on_view_cards_pressed() -> void:
	if inspected_deck_path.is_empty():
		return
	SoundManager.play_card_place()
	var modal: DeckViewModal = DECK_VIEW.instantiate() as DeckViewModal
	modal.set_deck(inspected_deck_path, _titles.get(inspected_deck_path, ""))
	OverlayManager.push_modal(modal)

## Opens the builder on a new deck (empty path) or on an existing one; the saved deck is listed
## and inspected.
func _open_builder(deck_path: String) -> void:
	SoundManager.play_chip_clack()
	var builder: DeckBuilderModal = DECK_BUILDER.instantiate() as DeckBuilderModal
	if not deck_path.is_empty():
		# The deck loads on the builder's first frame, so the modal appears immediately.
		builder.setup_edit_deck(deck_path)
	builder.deck_saved.connect(_show_saved_deck)
	OverlayManager.push_modal(builder)

func _show_saved_deck(saved_path: String) -> void:
	inspected_deck_path = saved_path
	_populate_decks()

func _on_delete_deck_pressed() -> void:
	if inspected_deck_path.is_empty():
		return
	SoundManager.play_chip_clack()
	var path: String = inspected_deck_path
	var title: String = _titles.get(path, path.get_file())
	ConfirmModal.ask(tr("COL_DELETE_TITLE"), tr("COL_DELETE_BODY") % title, tr("COL_DELETE_CONFIRM"), _delete_deck.bind(path))

func _delete_deck(path: String) -> void:
	if DecksManager.delete_deck(path) != OK:
		SoundManager.play_failure()
		return
	SoundManager.play("token_bling")
	available_decks = DecksManager.get_available_deck_paths()
	if GameSession.selected_deck_path == path:
		GameSession.selected_deck_path = available_decks.values()[0] if not available_decks.is_empty() else ""
	inspected_deck_path = GameSession.selected_deck_path
	_populate_decks()

func _on_duplicate_pressed() -> void:
	if inspected_deck_path.is_empty():
		return
	var copy_path: String = DecksManager.duplicate_deck(inspected_deck_path)
	if copy_path.is_empty():
		SoundManager.play_failure()
		return
	SoundManager.play_card_place()
	_show_saved_deck(copy_path)

## Copies the inspected deck as JSON to the clipboard: another player pastes it with IMPORT.
func _on_export_pressed() -> void:
	if inspected_deck_path.is_empty():
		return
	var deck: Deck = _get_deck_info(inspected_deck_path)["deck"] as Deck
	DisplayServer.clipboard_set(JSON.stringify(deck.to_dict()))
	SoundManager.play("token_bling")
	MessageModal.show_message(tr("COL_EXPORT_TITLE"), tr("COL_EXPORT_BODY") % [deck.name, deck.cards.size()], MessageModal.Kind.INFO)

## Saves the deck JSON on the clipboard as a new deck.
func _on_import_pressed() -> void:
	SoundManager.play_chip_clack()
	var path: String = DecksManager.import_deck_text(DisplayServer.clipboard_get())
	if path.is_empty():
		SoundManager.play_failure()
		MessageModal.show_message(tr("COL_IMPORT_FAIL_TITLE"), tr("COL_IMPORT_FAIL_BODY"), MessageModal.Kind.WARNING)
		return
	SoundManager.play("token_bling")
	_show_saved_deck(path)

func _on_close_pressed() -> void:
	SoundManager.play_chip_clack()
	close()
