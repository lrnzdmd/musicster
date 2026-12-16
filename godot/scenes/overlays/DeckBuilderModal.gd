class_name DeckBuilderModal
extends BaseModal

## In-Game Deck Builder and Library Browser for Musicster.
## Composes a deck from the global song library, the player's own MP3s, Apple Music search and
## pasted track lists.
##
## The deck being edited is a `DeckDraft` (data/models/DeckDraft.gd): it owns the cards, the
## duplicate check, the statistics and undo/redo. This modal renders it in three virtual lists
## (library, search results, deck) and turns clicks into draft edits; it keeps no card state of
## its own beyond what the lists show.
##
## Losing work always asks first: emptying the deck, removing a song from the library and
## closing with unsaved changes go through `ConfirmModal`; every deck edit can be undone.

signal deck_saved(deck_file_path: String)

enum Tab { LIBRARY, LOCAL, SEARCH, BATCH }
## Orders of the deck list. ADDED is the deck's own order (the one saved).
enum Sort { ADDED, YEAR, ARTIST, TITLE }

const LIST_ROW: PackedScene = preload("res://scenes/ui/components/ListRow.tscn")
const ROW_H: float = 46.0
const ROW_GAP: float = 4.0
## Below this many Search API results the artist is probably not indexed: the status says so.
const RESOLVER_FEW_RESULTS: int = 5

# Advisory balance-warning thresholds. Warnings never block adding a card:
# they only badge the track and summarize the deck's decade distribution.
const WARN_SAME_YEAR_CARDS: int = 3   # warn when the deck already holds this many cards of one year
const WARN_DECADE_SHARE: float = 0.4  # warn when a single decade reaches this share of the deck
const WARN_MIN_DECK_CARDS: int = 10   # decade-share warnings only apply above this deck size
const WARN_HARD_MIN_PLAYS: int = 5    # a card played this often in matches here...
const WARN_HARD_RATE: float = 0.2     # ...and got right less often than this is "too hard" (CardStats)

# --- UI References ---
@onready var header: ModalHeader = %Header
@onready var deck_name_edit: LineEdit = %DeckNameEdit
@onready var deck_desc_edit: TextEdit = %DeckDescEdit

# Left tabs
@onready var tab_lib_btn: Button = %TabLibBtn
@onready var tab_local_btn: Button = %TabLocalBtn
@onready var tab_search_btn: Button = %TabSearchBtn
@onready var tab_batch_btn: Button = %TabBatchBtn

# Library tab
@onready var library_view: VBoxContainer = %LibraryView
@onready var lib_search_edit: SearchField = %LibSearchEdit
@onready var lib_clear_btn: Button = %LibSearchClearBtn
@onready var lib_genre: GenrePicker = %LibGenre
@onready var lib_decades: DecadeChips = %LibDecades
@onready var lib_count_label: Label = %LibCountLabel
@onready var lib_add_all_btn: Button = %LibAddAllBtn
@onready var lib_scroll: ScrollContainer = %LibScroll

# My files tab (the player's own MP3s)
@onready var local_view: VBoxContainer = %LocalView
@onready var local_pick_btn: Button = %LocalPickBtn
@onready var local_cancel_btn: Button = %LocalCancelBtn
@onready var local_progress_bar: ProgressBar = %LocalProgressBar
@onready var local_status_label: Label = %LocalStatusLabel
@onready var local_add_all_btn: Button = %LocalAddAllBtn
@onready var local_scroll: ScrollContainer = %LocalScroll
@onready var local_folder_dialog: FileDialog = %LocalFolderDialog

# Search tab
@onready var search_view: VBoxContainer = %SearchView
@onready var search_edit: LineEdit = %SearchEdit
@onready var search_btn: Button = %SearchBtn
@onready var search_status_label: Label = %SearchStatusLabel
@onready var search_add_all_btn: Button = %SearchAddAllBtn
@onready var search_scroll: ScrollContainer = %SearchScroll
@onready var search_spinner: VinylMark = %SearchSpinner
@onready var _resolve_more_btn: Button = %ResolveMoreBtn
@onready var _resolve_status_label: Label = %ResolveStatusLabel
@onready var _resolve_actions: HBoxContainer = %ResolveActions
@onready var _resolve_cancel_btn: Button = %ResolveCancelBtn
@onready var _resolve_retry_btn: Button = %ResolveRetryBtn

# Batch tab
@onready var batch_view: VBoxContainer = %BatchView
@onready var batch_text_edit: TextEdit = %BatchTextEdit
@onready var batch_progress_bar: ProgressBar = %BatchProgressBar
@onready var batch_status_label: Label = %BatchStatusLabel
@onready var batch_start_btn: Button = %BatchStartBtn
@onready var batch_cancel_btn: Button = %BatchCancelBtn
@onready var batch_failed_box: VBoxContainer = %BatchFailedBox
@onready var batch_failed_list: VBoxContainer = %BatchFailedList

# Right panel (the deck)
@onready var deck_count_label: Label = %DeckCountLabel
@onready var deck_genre: DominantGenre = %DeckGenre
@onready var undo_btn: Button = %UndoBtn
@onready var redo_btn: Button = %RedoBtn
@onready var play_bar: ProgressBar = %PlayBar
@onready var play_label: Label = %PlayLabel
@onready var deck_decades: DecadeBar = %DeckDecades
@onready var decade_warning_label: Label = %DecadeWarningLabel
@onready var deck_filter_edit: SearchField = %DeckFilterEdit
@onready var deck_sort_option: OptionButton = %DeckSortOption
## Feedback of the last deck action ("12 cards added", the preview check), under the deck tools.
@onready var deck_status_label: Label = %DeckStatusLabel
@onready var deck_scroll: ScrollContainer = %DeckScroll
@onready var deck_empty_state: VBoxContainer = %EmptyState
@onready var random_btn: Button = %RandomBtn
@onready var from_deck_btn: MenuButton = %FromDeckBtn
@onready var check_audio_btn: Button = %CheckAudioBtn
@onready var clear_deck_btn: Button = %ClearDeckBtn

# Audio preview shared by every row of the three lists
@onready var _preview: PreviewPlayer = %PreviewPlayer

# Footer
@onready var cancel_btn: Button = %CancelBtn
@onready var footer_info_label: Label = %FooterInfoLabel
@onready var save_deck_btn: Button = %SaveDeckBtn

# --- State ---
## The deck being edited.
var draft: DeckDraft = DeckDraft.new()

var lib_list: VirtualList
var local_list: VirtualList
var deck_list: VirtualList
var search_list: VirtualList

var _lib_cards: Array[Card] = []
## The files found by the last folder scan.
var _local_cards: Array[Card] = []
## What the last scan found, kept in the status line while the years are checked.
var _local_scan_status: String = ""
var _search_cards: Array[Card] = []
## The deck as the list shows it: filtered by the deck search and sorted.
var _deck_view: Array[Card] = []

var _editing_path: String = ""
var _pending_edit_path: String = ""
## Name and description as last loaded or saved, for the unsaved-changes check.
var _saved_name: String = ""
var _saved_desc: String = ""

var _lib_dirty: bool = false
var _deck_ui_queued: bool = false
var _resolving_chain: bool = false
var _last_query: String = ""
## Song keys whose preview the audio check found gone and could not replace.
var _dead_keys: Dictionary = {}
var _checking_audio: bool = false
var _check_cancelled: bool = false
## Paths of the decks listed in the "from a deck" menu, by item id.
var _from_deck_paths: Array[String] = []

func _ready() -> void:
	super._ready()
	# A stray click beside the panel must not throw away a deck in progress.
	close_on_backdrop = false

	header.close_pressed.connect(_request_close)
	cancel_btn.pressed.connect(_request_close)
	save_deck_btn.pressed.connect(_on_save_pressed)

	tab_lib_btn.pressed.connect(_switch_tab.bind(Tab.LIBRARY))
	tab_local_btn.pressed.connect(_switch_tab.bind(Tab.LOCAL))
	tab_search_btn.pressed.connect(_switch_tab.bind(Tab.SEARCH))
	tab_batch_btn.pressed.connect(_switch_tab.bind(Tab.BATCH))

	# Library rows add to the deck (and can leave the library); search rows also add the song to
	# the library; deck rows remove and correct the year.
	lib_list = VirtualList.new(lib_scroll, ROW_H, _make_track_row.bind(TrackRow.Mode.LIBRARY, false, true),
		func(r: Control, i: int) -> void: _bind_track_row(r as TrackRow, _lib_cards[i], i), ROW_GAP)
	# Scanned files are already in the library, so their rows only add to the deck.
	local_list = VirtualList.new(local_scroll, ROW_H, _make_track_row.bind(TrackRow.Mode.LIBRARY, false, false),
		func(r: Control, i: int) -> void: _bind_track_row(r as TrackRow, _local_cards[i], i), ROW_GAP)
	search_list = VirtualList.new(search_scroll, ROW_H, _make_track_row.bind(TrackRow.Mode.LIBRARY, true, false),
		func(r: Control, i: int) -> void: _bind_track_row(r as TrackRow, _search_cards[i], i), ROW_GAP)
	deck_list = VirtualList.new(deck_scroll, ROW_H, _make_track_row.bind(TrackRow.Mode.DECK, false, false),
		func(r: Control, i: int) -> void: _bind_track_row(r as TrackRow, _deck_view[i], i), ROW_GAP)

	_preview.playing_changed.connect(func(_card: Card, _playing: bool) -> void: _rebind_all())
	draft.changed.connect(_on_deck_changed)

	# Library: the field debounces typing itself.
	lib_search_edit.search_changed.connect(func(_text: String) -> void: _refresh_library_list())
	lib_clear_btn.pressed.connect(lib_search_edit.clear_search)
	lib_decades.decade_selected.connect(func(_decade: int) -> void: _refresh_library_list())
	lib_genre.family_selected.connect(func(_family: StringName) -> void: _refresh_library_list())
	lib_add_all_btn.pressed.connect(func() -> void: _add_all(_lib_cards, false))
	DecksManager.library_updated.connect(_on_library_saved)

	# My files: a folder scan on a thread, driven like the batch import.
	local_pick_btn.pressed.connect(_on_local_pick_pressed)
	local_cancel_btn.pressed.connect(_on_local_cancel_pressed)
	local_add_all_btn.pressed.connect(func() -> void: _add_all(_local_cards, false))
	local_folder_dialog.dir_selected.connect(_on_local_folder_selected)
	LocalMusicLibrary.scan_progress.connect(_on_local_scan_progress)
	LocalMusicLibrary.scan_completed.connect(_on_local_scan_completed)
	LocalMusicLibrary.scan_cancelled.connect(_on_local_scan_cancelled)
	LocalMusicLibrary.year_progress.connect(_on_local_year_progress)
	LocalMusicLibrary.years_checked.connect(_on_local_years_checked)

	# Search (track + artist), with the web resolver for artists the Search API misses.
	search_btn.pressed.connect(_on_smart_search_pressed)
	search_edit.text_submitted.connect(func(_txt: String) -> void: _on_smart_search_pressed())
	search_add_all_btn.pressed.connect(func() -> void: _add_all(_search_cards, true))
	_resolve_more_btn.pressed.connect(_on_resolve_more_pressed)
	_resolve_retry_btn.pressed.connect(_on_resolve_more_pressed)
	_resolve_cancel_btn.pressed.connect(_on_resolve_cancel_pressed)
	ItunesClient.resolver_started.connect(_on_resolver_started)
	ItunesClient.resolver_progress.connect(_on_resolver_progress)
	ItunesClient.resolver_candidate.connect(_on_resolver_candidate)

	# Batch text import
	batch_start_btn.pressed.connect(_on_batch_start_pressed)
	batch_cancel_btn.pressed.connect(_on_batch_cancel_pressed)
	ItunesClient.batch_progress.connect(_on_batch_progress)
	ItunesClient.track_resolved.connect(_on_batch_track_resolved)
	ItunesClient.batch_completed.connect(_on_batch_completed)
	ItunesClient.batch_cancelled.connect(_on_batch_cancelled)

	# Deck tools
	undo_btn.pressed.connect(draft.undo)
	redo_btn.pressed.connect(draft.redo)
	deck_filter_edit.search_changed.connect(func(_text: String) -> void: _queue_deck_ui())
	for sort_id: int in Sort.values():
		deck_sort_option.add_item(tr(["DB_SORT_ADDED", "DB_SORT_YEAR", "DB_SORT_ARTIST", "DB_SORT_TITLE"][sort_id]), sort_id)
	deck_sort_option.item_selected.connect(func(_i: int) -> void: _queue_deck_ui())
	random_btn.pressed.connect(_on_random_pressed)
	from_deck_btn.about_to_popup.connect(_fill_from_deck_menu)
	from_deck_btn.get_popup().id_pressed.connect(_on_from_deck_selected)
	check_audio_btn.pressed.connect(_on_check_audio_pressed)
	clear_deck_btn.pressed.connect(_on_clear_deck_pressed)

	if not _pending_edit_path.is_empty():
		call_deferred("_apply_edit_deck_deferred")
	else:
		if deck_name_edit.text.is_empty():
			deck_name_edit.text = tr("DB_NEW_DECK_NAME")
		_remember_saved_metadata()
		_on_deck_changed()
		call_deferred("_refresh_library_list")

	Tutorials.show_intro(&"screen_deck_builder")

## Configures the modal to edit an existing deck (before or after it enters the tree).
func setup_edit_deck(deck_path: String) -> void:
	_pending_edit_path = deck_path
	if is_node_ready():
		_apply_edit_deck_deferred()

## Ctrl+Z / Ctrl+Y undo and redo deck edits when no text field owns the keys and no modal is above.
func _unhandled_key_input(event: InputEvent) -> void:
	if not OverlayManager.modal_stack.is_empty() and OverlayManager.modal_stack.back() != self:
		return
	if event.is_action_pressed(&"ui_redo"):
		draft.redo()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_undo"):
		draft.undo()
		get_viewport().set_input_as_handled()

func on_esc() -> void:
	_request_close()

# --- Rows ---

func _make_track_row(mode: TrackRow.Mode, adds_to_library: bool, removable: bool) -> TrackRow:
	var row: TrackRow = TrackRow.create(mode)
	row.removable = removable
	row.play_pressed.connect(_preview.toggle)
	row.add_pressed.connect(_on_row_add_pressed.bind(adds_to_library))
	row.year_pressed.connect(_on_year_pressed)
	if mode == TrackRow.Mode.DECK:
		row.remove_pressed.connect(func(c: Card, _index: int) -> void: _remove_from_deck(c))
		row.clip_pressed.connect(_on_clip_pressed)
	else:
		row.remove_pressed.connect(func(c: Card, _index: int) -> void: _on_forget_pressed(c))
	return row

func _bind_track_row(row: TrackRow, c: Card, index: int) -> void:
	if row.mode == TrackRow.Mode.DECK:
		row.setup(c, index, _preview.is_playing(c), false, _deck_row_warning(c))
		return
	var in_deck: bool = not _can_add(c)
	var reason: String = "" if in_deck else _get_track_warning_text(c, draft.stats())
	row.setup(c, index, _preview.is_playing(c), in_deck, reason)

## A listed song the deck does not hold yet, or holds only as an iTunes preview while this is
## the player's own file (the owner's duplicate rule: the local one replaces it).
func _can_add(c: Card) -> bool:
	return not draft.has(c) or draft.upgrades(c)

func _on_row_add_pressed(c: Card, adds_to_library: bool) -> void:
	if not _can_add(c):
		return
	if adds_to_library:
		SongLibrary.add_card(c)
	SoundManager.play_card_place()
	draft.add(c)

func _remove_from_deck(c: Card) -> void:
	SoundManager.play_chip_clack()
	draft.remove(c)

## Adds every listed song not in the deck yet, as one undo step.
func _add_all(cards: Array[Card], adds_to_library: bool) -> void:
	if adds_to_library:
		SongLibrary.add_cards(cards)
	var added: int = draft.add_many(cards)
	if added > 0:
		SoundManager.play_card_place()
	_set_deck_status(tr("DB_ADDED_N") % added)

func _set_deck_status(text: String) -> void:
	deck_status_label.text = text
	deck_status_label.visible = not text.is_empty()

## The year chip: a file MusicBrainz did not recognise is described by the player (title, artist,
## year); any other card but a recognised file gets its year corrected.
func _on_year_pressed(c: Card) -> void:
	SoundManager.play_chip_clack()
	if c.info_editable():
		TrackInfoModal.edit(c, _describe_song)
	elif c.year_editable():
		YearEditModal.edit(c, func(card: Card, year: int) -> void: draft.set_year(card, year))

## The player described a file: the new song replaces the old one in the open deck (one undo
## step), the library (where a rescan finds it again by its path) and the files list. Refused
## when the deck already holds a song with that title and artist.
func _describe_song(card: Card, artist: String, title: String, year: int) -> void:
	var fresh: Card = card.with_info(artist, title, year)
	if draft.has(card) and not draft.replace_card(card, fresh):
		SoundManager.play_failure()
		_set_deck_status(tr("DB_INFO_DUPLICATE"))
		return
	SongLibrary.replace_card(card, fresh)
	for i in _local_cards.size():
		if _local_cards[i].song_key == card.song_key:
			_local_cards[i] = fresh
	local_list.rebind()
	_refresh_library_list()

## The moment of a local song a match plays: the clip modal auditions it, so the row preview stops.
func _on_clip_pressed(c: Card) -> void:
	SoundManager.play_chip_clack()
	_preview.stop()
	ClipEditModal.edit(c, func(card: Card, start_ms: int) -> void: draft.set_clip_start(card, start_ms))

## Removing a song from the library asks first: decks keep their copy, but the library loses it.
func _on_forget_pressed(c: Card) -> void:
	SoundManager.play_chip_clack()
	ConfirmModal.ask(tr("DB_FORGET_TITLE"), tr("DB_FORGET_BODY") % [c.title, c.artist], tr("DB_FORGET_CONFIRM"),
		func() -> void:
			SongLibrary.remove_card(c)
			_refresh_library_list()
	)

func _rebind_all() -> void:
	if lib_list:
		lib_list.rebind()
	if local_list:
		local_list.rebind()
	if search_list:
		search_list.rebind()
	if deck_list:
		deck_list.rebind()

# --- Tabs ---

func _switch_tab(tab: Tab) -> void:
	SoundManager.play_chip_clack()
	# The tabs are a ButtonGroup of toggles: the pressed one is drawn as the open tab by the theme.
	library_view.visible = tab == Tab.LIBRARY
	local_view.visible = tab == Tab.LOCAL
	search_view.visible = tab == Tab.SEARCH
	batch_view.visible = tab == Tab.BATCH
	if tab == Tab.LIBRARY and _lib_dirty:
		_refresh_library_list()

# --- Library tab ---

## The library file changed (a search result was added, a song removed): the library tab is
## refreshed the next time it shows.
func _on_library_saved(_total: int) -> void:
	_lib_dirty = true

func _refresh_library_list() -> void:
	_lib_dirty = false
	# The picker offers the genres of the whole library (it only rebuilds when they change).
	lib_genre.set_counts(GenreCatalog.family_counts(SongLibrary.get_all_cards()))
	_lib_cards = SongLibrary.search_cards(lib_search_edit.text.strip_edges(), lib_decades.selected(), lib_genre.selected_family())
	lib_list.set_count(_lib_cards.size(), true)
	lib_count_label.text = tr("DB_LIB_COUNT") % [_lib_cards.size(), SongLibrary.get_total_count()]
	_update_add_all_buttons()

## "ADD ALL (n)" counts the listed songs that are not in the deck yet.
func _update_add_all_buttons() -> void:
	var lib_missing: int = _lib_cards.filter(_can_add).size()
	lib_add_all_btn.text = tr("DB_ADD_ALL") % lib_missing
	lib_add_all_btn.disabled = lib_missing == 0
	var local_missing: int = _local_cards.filter(_can_add).size()
	local_add_all_btn.text = tr("DB_ADD_ALL") % local_missing
	local_add_all_btn.visible = not _local_cards.is_empty()
	local_add_all_btn.disabled = local_missing == 0
	var search_missing: int = _search_cards.filter(_can_add).size()
	search_add_all_btn.text = tr("DB_ADD_ALL") % search_missing
	search_add_all_btn.visible = not _search_cards.is_empty()
	search_add_all_btn.disabled = search_missing == 0

# --- My files tab ---

func _on_local_pick_pressed() -> void:
	SoundManager.play_chip_clack()
	local_folder_dialog.popup_centered()

func _on_local_folder_selected(folder: String) -> void:
	var busy: bool = LocalMusicLibrary.is_scanning or LocalMusicLibrary.is_checking_years
	if busy or not LocalMusicLibrary.scan_folder(folder):
		local_status_label.text = tr("DB_LOCAL_BUSY") if busy else tr("DB_LOCAL_NO_FOLDER")
		return
	_begin_local_work()
	local_status_label.text = tr("DB_LOCAL_SCANNING")

func _on_local_cancel_pressed() -> void:
	SoundManager.play_chip_clack()
	LocalMusicLibrary.cancel_scan()
	LocalMusicLibrary.cancel_year_check()
	local_status_label.text = tr("DB_BATCH_STOPPING")

func _on_local_scan_progress(current: int, total: int, file_name: String) -> void:
	local_progress_bar.max_value = total
	local_progress_bar.value = current
	local_status_label.text = tr("DB_LOCAL_PROGRESS") % [current, total, file_name]

## The scanned files join the library (where a local file beats an iTunes preview of the same
## song) and are listed. In the open deck, the iTunes copies of those songs and the local cards
## whose file had moved become the files just found, as one undo step: scanning the new folder
## of a moved collection is how it is relinked.
func _on_local_scan_completed(cards: Array[Card], failed: Array[String]) -> void:
	_end_local_work()
	SongLibrary.add_cards(cards)
	_local_cards = cards
	local_list.set_count(_local_cards.size(), true)
	var relink: Array[Card] = []
	relink.assign(cards.filter(func(c: Card) -> bool:
		var own: Card = draft.find(c)
		return own != null and (c.outranks(own) or own.is_missing_file())))
	var relinked: int = draft.refresh_cards(relink)
	_local_scan_status = tr("DB_LOCAL_DONE") % [cards.size(), failed.size()]
	if relinked > 0:
		_local_scan_status += " " + tr("DB_LOCAL_RELINKED") % relinked
	local_status_label.text = _local_scan_status
	if cards.is_empty():
		SoundManager.play_failure()
		_update_add_all_buttons()
		return
	SoundManager.play("token_bling")
	_update_add_all_buttons()
	# Second stage: MusicBrainz checks the years, one song a second; the cards are usable meanwhile.
	_begin_local_work()
	LocalMusicLibrary.check_years(cards)

func _on_local_scan_cancelled() -> void:
	_end_local_work()
	local_status_label.text = tr("DB_BATCH_CANCELLED")

func _on_local_year_progress(current: int, total: int, song: String) -> void:
	local_progress_bar.max_value = total
	local_progress_bar.value = current
	local_status_label.text = tr("DB_LOCAL_YEARS_PROGRESS") % [current, total, song]

## MusicBrainz's years reach the library, the listed files and the open deck (one undo step, a
## hand-corrected year kept). The status says how many songs MusicBrainz recognised (locked from
## now on) and how many the player can describe by clicking the year.
func _on_local_years_checked(updated: Array[Card], unreachable: bool, cancelled: bool) -> void:
	_end_local_work()
	SongLibrary.add_cards(updated)
	var by_key: Dictionary = {}
	for c: Card in updated:
		by_key[c.song_key] = c
	for i in _local_cards.size():
		_local_cards[i] = by_key.get(_local_cards[i].song_key, _local_cards[i])
	var own_files: Array[Card] = []
	own_files.assign(updated.filter(func(c: Card) -> bool:
		var own: Card = draft.find(c)
		return own != null and own.is_local()))
	draft.refresh_cards(own_files)
	local_list.rebind()
	var editable: int = _local_cards.filter(func(c: Card) -> bool: return c.info_editable()).size()
	var status: String = _local_scan_status + " " + tr("DB_LOCAL_YEARS_DONE") % [_local_cards.size() - editable, editable]
	if unreachable:
		status += " " + tr("DB_LOCAL_YEARS_OFFLINE")
	elif cancelled:
		status += " " + tr("DB_BATCH_CANCELLED")
	local_status_label.text = status

## The scan or the year check is running: the cancel button replaces the folder button.
func _begin_local_work() -> void:
	local_pick_btn.visible = false
	local_cancel_btn.visible = true
	local_progress_bar.visible = true
	local_progress_bar.value = 0.0

func _end_local_work() -> void:
	local_pick_btn.visible = true
	local_cancel_btn.visible = false
	local_progress_bar.visible = false

# --- Search tab ---

## A search or a web resolution is running: the button is off and a small record spins next to
## the status line (the vinyl motif means "something is loading").
func _set_search_busy(busy: bool) -> void:
	search_btn.disabled = busy
	search_spinner.visible = busy
	search_spinner.spinning = busy

func _on_smart_search_pressed() -> void:
	if search_btn.disabled:
		return
	var q: String = search_edit.text.strip_edges()
	if q.is_empty():
		return

	SoundManager.play_chip_clack()
	_set_search_busy(true)
	_last_query = q
	_reset_resolver_ui()

	var link: Dictionary = ItunesClient.parse_apple_music_link(q)
	var found: Dictionary = {}
	if link.is_empty():
		search_status_label.text = tr("DB_SEARCHING") % q
		found = await ItunesClient.smart_search(q, 50)
	else:
		search_status_label.text = tr("DB_SEARCH_LINK") % q
		found = {"tracks": await ItunesClient.lookup_link(link)}
	_set_search_busy(false)
	_show_search_results(found, q)

	# The web resolver is always offered after a text search, not only on zero results: it also
	# covers wrong results (namesakes, a minor hit of an indexed artist). It is not destructive —
	# the Lookup catalog of the new id merges with the Search API results. Not after a link: the
	# player already named the exact id.
	if link.is_empty():
		_show_resolve_more_button()

## Fills the search list from a `smart_search`-shaped result ({"tracks", "artist_names"}) and
## words the status line. `canonical` (a name the web resolver validated) wins over the artist
## name the search matched.
func _show_search_results(found: Dictionary, query: String, canonical: String = "") -> void:
	var results: Array[Dictionary] = []
	results.assign(found.get("tracks", []))
	var artist_names: Array[String] = []
	artist_names.assign(found.get("artist_names", []))
	_search_cards.clear()
	for res in results:
		_search_cards.append(Card.from_dict(res))
	search_list.set_count(_search_cards.size(), true)
	_update_add_all_buttons()

	var artist: String = canonical if not canonical.is_empty() else (artist_names[0] if not artist_names.is_empty() else "")
	if _search_cards.is_empty():
		search_status_label.text = tr("DB_SEARCH_NONE") % query
	elif not artist.is_empty():
		search_status_label.text = tr("DB_SEARCH_CATALOG") % [artist, _search_cards.size()]
	elif _search_cards.size() <= RESOLVER_FEW_RESULTS:
		search_status_label.text = tr("DB_SEARCH_FEW") % _search_cards.size()
	else:
		search_status_label.text = tr("DB_SEARCH_FOUND") % _search_cards.size()

# --- Search tab: web resolver ---

func _show_resolve_more_button() -> void:
	if _resolving_chain:
		return
	# Quiet: the button carries the message itself; the status line only shows while resolving
	# or when the resolution failed.
	_resolve_more_btn.visible = true
	_resolve_retry_btn.visible = false
	_resolve_status_label.visible = false
	_resolve_actions.visible = false

func _reset_resolver_ui() -> void:
	_resolving_chain = false
	_resolve_more_btn.visible = false
	_resolve_status_label.visible = false
	_resolve_actions.visible = false
	_resolve_retry_btn.visible = false

func _on_resolve_more_pressed() -> void:
	if _resolving_chain:
		return
	var q: String = _last_query if not _last_query.is_empty() else search_edit.text.strip_edges()
	if q.is_empty():
		search_status_label.text = tr("DB_RESOLVE_NEED_QUERY")
		return
	_last_query = q
	_resolving_chain = true
	SoundManager.play_chip_clack()
	_resolve_more_btn.visible = false
	_resolve_retry_btn.visible = false
	_resolve_status_label.text = tr("DB_RESOLVE_WEB")
	_resolve_status_label.visible = true
	_resolve_actions.visible = true
	_resolve_cancel_btn.visible = true
	_set_search_busy(true)
	var validated: Dictionary = await ItunesClient.resolve_artist_via_chain(q)
	if _resolving_chain:
		_finish_resolution(validated)

func _on_resolve_cancel_pressed() -> void:
	SoundManager.play_chip_clack()
	ItunesClient.cancel_resolver_chain()
	_resolving_chain = false
	_set_search_busy(false)
	_resolve_cancel_btn.visible = false
	_resolve_retry_btn.visible = true
	_resolve_status_label.text = tr("DB_RESOLVE_CANCELLED")

func _finish_resolution(validated: Dictionary) -> void:
	_resolving_chain = false
	_set_search_busy(false)
	_resolve_cancel_btn.visible = false
	if validated.is_empty():
		_resolve_retry_btn.visible = true
		_resolve_status_label.text = tr("DB_RESOLVE_NOTHING")
		return
	# The id is resolved and cached: the original search now finds the catalog.
	var found: Dictionary = await ItunesClient.smart_search(_last_query, 50)
	_show_search_results(found, _last_query, str(validated.get("canonical_name", "")))
	if not _search_cards.is_empty():
		_resolve_status_label.visible = false
		_resolve_actions.visible = false
		SoundManager.play("token_bling")
	else:
		_resolve_retry_btn.visible = true
		_resolve_status_label.text = tr("DB_RESOLVE_NO_PREVIEWS")

func _on_resolver_started(source: String) -> void:
	if _resolving_chain:
		_resolve_status_label.text = tr("DB_RESOLVE_SOURCE") % source

func _on_resolver_progress(source: String, message: String) -> void:
	if _resolving_chain:
		_resolve_status_label.text = "%s: %s" % [source, message]

func _on_resolver_candidate(candidate: Dictionary) -> void:
	var canon: String = candidate.get("canonical_name", "")
	if _resolving_chain and not canon.is_empty():
		_resolve_status_label.text = tr("DB_RESOLVE_CANDIDATE") % canon

# --- Batch tab ---

func _on_batch_start_pressed() -> void:
	var text: String = batch_text_edit.text.strip_edges()
	if text.is_empty():
		batch_status_label.text = tr("DB_BATCH_EMPTY")
		return
	SoundManager.play_chip_clack()
	batch_start_btn.visible = false
	batch_cancel_btn.visible = true
	batch_progress_bar.visible = true
	batch_progress_bar.value = 0.0
	batch_failed_box.visible = false
	batch_status_label.text = tr("DB_BATCH_STARTING")
	ItunesClient.batch_resolve_text_list(text)

func _on_batch_cancel_pressed() -> void:
	SoundManager.play_chip_clack()
	ItunesClient.cancel_batch()
	batch_status_label.text = tr("DB_BATCH_STOPPING")

func _on_batch_progress(current: int, total: int, item_name: String) -> void:
	batch_progress_bar.max_value = total
	batch_progress_bar.value = current
	batch_status_label.text = tr("DB_BATCH_PROGRESS") % [current, total, item_name]

## A resolved track joins the library (saved once at the end) and the deck. Each track is its own
## undo step, so a long import can be walked back from its last track.
func _on_batch_track_resolved(track_dict: Dictionary, _current: int, _total: int) -> void:
	var c: Card = Card.from_dict(track_dict)
	SongLibrary.add_card(c, false)
	draft.add(c)

func _on_batch_completed(success_count: int, fail_count: int, failed_items: Array[String]) -> void:
	_end_batch()
	SoundManager.play("token_bling")
	batch_status_label.text = tr("DB_BATCH_DONE") % [success_count, fail_count]
	# The failed lines stay in the box (START retries them) and are listed with a search shortcut.
	batch_text_edit.text = "\n".join(failed_items)
	_show_failed_lines(failed_items)

func _on_batch_cancelled() -> void:
	_end_batch()
	batch_status_label.text = tr("DB_BATCH_CANCELLED")

func _end_batch() -> void:
	SongLibrary.save_library()
	SongLibrary.refresh_indices()
	batch_start_btn.visible = true
	batch_cancel_btn.visible = false
	batch_progress_bar.visible = false
	_lib_dirty = true
	if library_view.visible:
		_refresh_library_list()

## One row per line the import could not match, each with a button that searches it by hand.
func _show_failed_lines(lines: Array[String]) -> void:
	for child: Node in batch_failed_list.get_children():
		child.queue_free()
	batch_failed_box.visible = not lines.is_empty()
	for line: String in lines:
		var row: ListRow = LIST_ROW.instantiate() as ListRow
		row.theme_type_variation = &"TrackRow"
		row.title = line
		row.title_variation = &"LabelBody"
		var search: Button = Button.new()
		search.text = tr("DB_BATCH_SEARCH_LINE")
		search.theme_type_variation = &"ActionDenseSecondary"
		search.pressed.connect(_search_failed_line.bind(line))
		row.add_trailing(search)
		batch_failed_list.add_child(row)

func _search_failed_line(line: String) -> void:
	var parsed: Dictionary = TrackLineParser.parse(line)
	search_edit.text = "%s %s" % [parsed.artist, parsed.title] if not parsed.is_empty() else line
	tab_search_btn.button_pressed = true
	_switch_tab(Tab.SEARCH)
	_on_smart_search_pressed()

# --- Deck panel ---

func _on_deck_changed() -> void:
	_queue_deck_ui()

## Coalesces the deck panel refresh: a burst of edits (a batch import) repaints once per frame.
func _queue_deck_ui() -> void:
	if _deck_ui_queued:
		return
	_deck_ui_queued = true
	call_deferred("_flush_deck_ui")

func _flush_deck_ui() -> void:
	_deck_ui_queued = false
	_update_deck_header()
	_rebuild_deck_view()
	# An empty deck shows what to do instead of a blank well.
	deck_scroll.visible = not draft.is_empty()
	deck_empty_state.visible = draft.is_empty()
	undo_btn.disabled = not draft.can_undo()
	redo_btn.disabled = not draft.can_redo()
	clear_deck_btn.disabled = draft.is_empty()
	check_audio_btn.disabled = draft.is_empty() and not _checking_audio
	_update_add_all_buttons()
	_rebind_all()

## The deck list: the deck search filters it, the sort orders it (the deck keeps its own order).
func _rebuild_deck_view() -> void:
	var query: String = deck_filter_edit.text.strip_edges().to_lower()
	_deck_view.assign(draft.cards if query.is_empty() else draft.cards.filter(func(c: Card) -> bool: return c.search_text.contains(query)))
	match deck_sort_option.get_selected_id():
		Sort.YEAR:
			_deck_view.sort_custom(func(a: Card, b: Card) -> bool: return a.year < b.year)
		Sort.ARTIST:
			_deck_view.sort_custom(func(a: Card, b: Card) -> bool: return a.artist.naturalnocasecmp_to(b.artist) < 0)
		Sort.TITLE:
			_deck_view.sort_custom(func(a: Card, b: Card) -> bool: return a.title.naturalnocasecmp_to(b.title) < 0)
	deck_list.set_count(_deck_view.size())

func _update_deck_header() -> void:
	# A local card whose file is gone is in the deck but cannot be played: it does not count.
	var count: int = Deck.count_playable(draft.cards)
	deck_count_label.text = tr("DB_CARDS_IN_DECK") % count
	# The playability bar fills up to the 25 cards a solo game needs, then names who can play.
	play_bar.max_value = Deck.MIN_PLAYABLE_CARDS
	play_bar.value = mini(count, Deck.MIN_PLAYABLE_CARDS)
	if count < Deck.MIN_PLAYABLE_CARDS:
		play_label.text = tr("DB_PLAY_NEEDS") % [count, Deck.MIN_PLAYABLE_CARDS]
		footer_info_label.text = tr("DECKBUILDER_FOOTER_INFO")
	else:
		var max_p: int = mini(Deck.MAX_PLAYERS_CAP, floori(float(count) / Deck.CARDS_PER_PLAYER))
		play_label.text = tr("DB_PLAY_READY") % max_p
		if max_p >= Deck.MAX_PLAYERS_CAP:
			footer_info_label.text = tr("DB_FOOTER_FULL") % Deck.MAX_PLAYERS_CAP
		else:
			var needed_next: int = (max_p + 1) * Deck.CARDS_PER_PLAYER - count
			footer_info_label.text = tr("DB_FOOTER_NEXT") % [max_p, needed_next, max_p + 1]

	var stats: Dictionary = draft.stats()
	deck_decades.set_data(stats.decades)
	deck_genre.show_counts(stats.genres)
	var warning_text: String = _get_deck_warning_text(stats)
	decade_warning_label.visible = not warning_text.is_empty()
	decade_warning_label.text = warning_text

func _on_random_pressed() -> void:
	SoundManager.play_chip_clack()
	var keys: Dictionary = {}
	for c: Card in draft.cards:
		keys[c.song_key] = true
	RandomDeckModal.open(keys, func(cards: Array[Card], replace: bool) -> void:
		if replace:
			draft.replace(cards)
		else:
			draft.add_many(cards)
	)

## Lists every other deck; picking one adds its songs (one undo step).
func _fill_from_deck_menu() -> void:
	var popup: PopupMenu = from_deck_btn.get_popup()
	popup.clear()
	_from_deck_paths.clear()
	var decks: Dictionary = DecksManager.get_available_deck_paths()
	for title: String in decks:
		var path: String = decks[title]
		if path == _editing_path:
			continue
		popup.add_item(title, _from_deck_paths.size())
		_from_deck_paths.append(path)
	if _from_deck_paths.is_empty():
		popup.add_item(tr("DB_FROM_DECK_NONE"), -1)
		popup.set_item_disabled(0, true)

func _on_from_deck_selected(id: int) -> void:
	if id < 0 or id >= _from_deck_paths.size():
		return
	var other: Deck = DecksManager.load_deck(_from_deck_paths[id])
	var added: int = draft.add_many(other.cards)
	SoundManager.play_card_place()
	_set_deck_status(tr("DB_FROM_DECK_DONE") % [added, other.name])

func _on_clear_deck_pressed() -> void:
	if draft.is_empty():
		return
	SoundManager.play_chip_clack()
	ConfirmModal.ask(tr("DB_CLEAR_TITLE"), tr("DB_CLEAR_BODY") % draft.size(), tr("DB_CLEAR_CONFIRM"), draft.clear)

# --- Preview health check ---

## Checks every preview of the deck. A gone preview is looked up again on iTunes; the found
## versions replace their cards in one undo step, the rest are badged in the deck list. A second
## press stops the check.
func _on_check_audio_pressed() -> void:
	if _checking_audio:
		_check_cancelled = true
		return
	SoundManager.play_chip_clack()
	_checking_audio = true
	_check_cancelled = false
	_dead_keys.clear()
	check_audio_btn.text = tr("DB_CHECK_STOP")
	# Local cards have no preview to lose; a missing file is badged without asking the network.
	var to_check: Array[Card] = []
	to_check.assign(draft.cards.filter(func(c: Card) -> bool: return not c.is_local()))
	var fresh: Array[Card] = []
	var unknown: int = 0
	for i: int in to_check.size():
		if _check_cancelled or not is_inside_tree():
			break
		var c: Card = to_check[i]
		_set_deck_status(tr("DB_CHECK_PROGRESS") % [i + 1, to_check.size()])
		var state: int = await ItunesClient.check_preview(c.url)
		if state == ItunesClient.PreviewState.UNKNOWN:
			unknown += 1
		elif state == ItunesClient.PreviewState.DEAD:
			var found: Dictionary = await ItunesClient.resolve_single_track(c.artist, c.title, c.year)
			var url: String = str(found.get("url", ""))
			if not url.is_empty() and url != c.url:
				fresh.append(Card.from_dict(found))
			else:
				_dead_keys[c.song_key] = true
	if not is_inside_tree():
		return
	var refreshed: int = draft.refresh_cards(fresh)
	_checking_audio = false
	check_audio_btn.text = tr("DB_CHECK_AUDIO")
	_set_deck_status(tr("DB_CHECK_DONE") % [refreshed, _dead_keys.size(), unknown])
	if _dead_keys.is_empty():
		SoundManager.play("token_bling")
	else:
		SoundManager.play_failure()
	_queue_deck_ui()

# --- Warnings ---

func _get_track_warning_text(c: Card, stats: Dictionary = {}) -> String:
	if c == null:
		return ""
	if stats.is_empty():
		stats = draft.stats()
	var reasons: Array[String] = _card_warnings(c)
	var year_count: int = int(stats.years.get(c.year, 0))
	if c.year > 0 and year_count >= WARN_SAME_YEAR_CARDS:
		reasons.append(tr("DB_WARN_SAME_YEAR") % [year_count, c.year])
	var decade_count: int = int(stats.decades.get(c.decade, 0))
	var total: int = int(stats.total)
	if total >= WARN_MIN_DECK_CARDS and decade_count > 0 and float(decade_count) / float(total) >= WARN_DECADE_SHARE:
		reasons.append(tr("DB_WARN_DECADE_SHARE") % [decade_count, DecadeChips.decade_label(c.decade), roundi(100.0 * float(decade_count) / float(total))])
	var tag: String = c.doubtful_year_tag()
	if not tag.is_empty():
		reasons.append(tr("DB_WARN_VERSION") % tag)
	return "\n".join(reasons)

## What is wrong with a card itself, on any list: its file is gone, no tag and no file name gave it
## a year (clicking the year chip describes the song), or the matches played here say almost
## nobody gets it (`CardStats`).
func _card_warnings(c: Card) -> Array[String]:
	var reasons: Array[String] = []
	if c.is_missing_file():
		reasons.append(tr("DB_WARN_MISSING_FILE"))
	if c.is_local() and c.year <= 0:
		reasons.append(tr("DB_WARN_NO_YEAR"))
	var played: CardStats = CardStats.shared()
	if played.is_too_hard(c.song_key, WARN_HARD_MIN_PLAYS, WARN_HARD_RATE):
		reasons.append(tr("DB_WARN_TOO_HARD") % [played.right_of(c.song_key), played.tries_of(c.song_key), played.plays_of(c.song_key)])
	return reasons

## A deck row warns about a missing file, a reissue whose year was not checked, a preview that is
## gone and a card that is too hard.
func _deck_row_warning(c: Card) -> String:
	var reasons: Array[String] = _card_warnings(c)
	if _dead_keys.has(c.song_key):
		reasons.append(tr("DB_WARN_DEAD_PREVIEW"))
	var tag: String = c.doubtful_year_tag()
	if not tag.is_empty():
		reasons.append(tr("DB_WARN_VERSION_DECK") % tag)
	return "\n".join(reasons)

func _get_deck_warning_text(stats: Dictionary = {}) -> String:
	if stats.is_empty():
		stats = draft.stats()
	var total: int = int(stats.total)
	if total < WARN_MIN_DECK_CARDS:
		return ""
	var over_decades: Array[int] = []
	for d: int in stats.decades.keys():
		if float(int(stats.decades[d])) / float(total) >= WARN_DECADE_SHARE:
			over_decades.append(d)
	if over_decades.is_empty():
		return ""
	over_decades.sort()
	var segments: Array[String] = []
	for d: int in over_decades:
		var count: int = int(stats.decades[d])
		segments.append(tr("DB_DECK_WARNING_ITEM") % [DecadeChips.decade_label(d), count, roundi(100.0 * float(count) / float(total))])
	var list_str: String = segments[0]
	for i: int in range(1, segments.size()):
		list_str += (", " if i < segments.size() - 1 else tr("DB_LIST_AND")) + segments[i]
	return tr("DB_DECK_WARNING") + list_str

# --- Save / close / edit ---

func _on_save_pressed() -> void:
	if draft.is_empty():
		footer_info_label.text = tr("DB_SAVE_EMPTY")
		SoundManager.play_failure()
		return
	var name_clean: String = deck_name_edit.text.strip_edges()
	if name_clean.is_empty():
		name_clean = tr("DB_CUSTOM_DECK_NAME")
	var new_deck: Deck = Deck.new()
	new_deck.name = name_clean
	new_deck.description = deck_desc_edit.text.strip_edges()
	new_deck.cards = draft.cards.duplicate()
	var target_dest: String = _editing_path if not _editing_path.is_empty() else DecksManager.new_deck_file_name(name_clean)
	var save_err: Error = DecksManager.save_deck(new_deck, target_dest)
	if save_err != OK:
		footer_info_label.text = tr("DB_SAVE_ERROR") % error_string(save_err)
		return
	# Hand-corrected years also fix the library, so the next deck starts from the right year.
	var fixed: Array[Card] = []
	fixed.assign(draft.cards.filter(func(c: Card) -> bool: return c.year_fixed))
	if not fixed.is_empty():
		SongLibrary.add_cards(fixed)
	# So do the clips placed by hand on the player's own files (or set back to automatic).
	var own_files: Array[Card] = []
	own_files.assign(draft.cards.filter(func(c: Card) -> bool: return c.is_local()))
	SongLibrary.set_clip_starts(own_files)
	draft.mark_saved()
	_remember_saved_metadata()
	SoundManager.play("token_bling")
	var full_path: String = target_dest if target_dest.is_absolute_path() else DecksManager.get_decks_root().path_join(target_dest)
	deck_saved.emit(full_path)
	_close_now()

## Closing with unsaved changes asks first; otherwise the modal closes right away.
func _request_close() -> void:
	SoundManager.play_chip_clack()
	if not _has_unsaved_changes():
		_close_now()
		return
	ConfirmModal.ask(tr("DB_DISCARD_TITLE"), tr("DB_DISCARD_BODY"), tr("DB_DISCARD_CONFIRM"), _close_now)

func _has_unsaved_changes() -> bool:
	return draft.is_dirty() or deck_name_edit.text != _saved_name or deck_desc_edit.text != _saved_desc

func _remember_saved_metadata() -> void:
	_saved_name = deck_name_edit.text
	_saved_desc = deck_desc_edit.text

func _close_now() -> void:
	_preview.stop()
	close()

func _apply_edit_deck_deferred() -> void:
	if _pending_edit_path.is_empty():
		return
	var path: String = _pending_edit_path
	_pending_edit_path = ""
	_editing_path = path
	header.title = tr("DECKBUILDER_TITLE_EDIT")
	var loaded: Deck = DecksManager.load_deck(path)
	deck_name_edit.text = loaded.name
	deck_desc_edit.text = loaded.description
	_remember_saved_metadata()
	draft.reset(loaded.cards)
	_on_deck_changed()
	call_deferred("_refresh_library_list")

func _exit_tree() -> void:
	# The PreviewPlayer child stops its own preview when the modal leaves the tree.
	_check_cancelled = true
	if ItunesClient.is_batch_running:
		ItunesClient.cancel_batch()
	LocalMusicLibrary.cancel_scan()
	# The years already answered are cached: the next scan applies them without the network.
	LocalMusicLibrary.cancel_year_check()
	if _resolving_chain:
		ItunesClient.cancel_resolver_chain()
