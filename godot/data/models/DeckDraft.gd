class_name DeckDraft
extends RefCounted

## The deck being edited in the deck builder: its cards, the duplicate check, the decade/year
## statistics, undo/redo and whether it differs from what was last saved. Pure data: the
## builder modal renders it and calls these methods; nothing here touches a node.
##
## Every edit is one undo step, however many cards it touches (adding a whole search result,
## a random fill, a merge). A step is a snapshot of the card list: cards are never mutated in
## place (a year correction swaps in `Card.with_year()`), so a snapshot is just the array.

## The cards changed (any edit, undo or redo).
signal changed

## Undo steps kept; older ones are dropped.
const MAX_UNDO: int = 100

var cards: Array[Card] = []

var _keys: Dictionary = {}
var _undo: Array = []
var _redo: Array = []
var _saved: Array[Card] = []
var _stats: Dictionary = {}


## Loads `initial` as the saved state: no undo history, not dirty.
func reset(initial: Array[Card]) -> void:
	cards = initial.duplicate()
	_undo.clear()
	_redo.clear()
	_saved = cards.duplicate()
	_reindex()


func size() -> int:
	return cards.size()


func is_empty() -> bool:
	return cards.is_empty()


func has(card: Card) -> bool:
	return card != null and _keys.has(card.song_key)


## Adds one card (ignored when the song is already in): returns whether it was added.
func add(card: Card) -> bool:
	return add_many([card] as Array[Card]) == 1


## The deck's own card of `card`'s song, or null.
func find(card: Card) -> Card:
	var index: int = _index_of(card)
	return cards[index] if index >= 0 else null


## `card` is a song already in the deck that adding it would upgrade: the player's own file
## over the deck's iTunes preview (`Card.outranks`).
func upgrades(card: Card) -> bool:
	return card != null and card.outranks(find(card))


## Adds every card not already in, as one undo step; returns how many were added. A card whose
## song is in the deck as an iTunes preview and that comes from a local file takes its place
## (`upgrades`), in the same step, keeping the deck order and a hand-corrected year; it counts
## as added.
func add_many(new_cards: Array[Card]) -> int:
	var fresh: Array[Card] = []
	var swaps: Array[Card] = []
	var seen: Dictionary = {}
	for card in new_cards:
		if card == null or seen.has(card.song_key):
			continue
		if not has(card):
			seen[card.song_key] = true
			fresh.append(card)
		elif upgrades(card):
			seen[card.song_key] = true
			swaps.append(card)
	if fresh.is_empty() and swaps.is_empty():
		return 0
	var next: Array[Card] = cards.duplicate()
	_swap_in(next, swaps)
	next.append_array(fresh)
	_commit(next)
	return fresh.size() + swaps.size()


## Removes the song of `card`: returns whether it was in the deck.
func remove(card: Card) -> bool:
	if not has(card):
		return false
	var next: Array[Card] = []
	next.assign(cards.filter(func(c: Card) -> bool: return c.song_key != card.song_key))
	_commit(next)
	return true


func clear() -> void:
	if not cards.is_empty():
		_commit([] as Array[Card])


## Replaces the whole deck (a random fill): duplicates in `new_cards` are dropped.
func replace(new_cards: Array[Card]) -> void:
	var next: Array[Card] = []
	var seen: Dictionary = {}
	for card in new_cards:
		if card != null and not seen.has(card.song_key):
			seen[card.song_key] = true
			next.append(card)
	_commit(next)


## Swaps `card` for a copy with a hand-corrected year; returns the new card (null if absent).
func set_year(card: Card, year: int) -> Card:
	var index: int = _index_of(card)
	if index < 0 or (cards[index].year == year and cards[index].year_fixed):
		return null
	var fixed: Card = cards[index].with_year(year)
	var next: Array[Card] = cards.duplicate()
	next[index] = fixed
	_commit(next)
	return fixed


## Puts `fresh` in place of `old` (a file the player described: its title and artist, so its key,
## may differ), as one undo step. Refused (false) when another card of the deck already is
## `fresh`'s song, or `old` is not in the deck.
func replace_card(old: Card, fresh: Card) -> bool:
	var index: int = _index_of(old)
	if index < 0 or (fresh.song_key != old.song_key and has(fresh)):
		return false
	var next: Array[Card] = cards.duplicate()
	next[index] = fresh
	_commit(next)
	return true


## Swaps `card` for a copy whose match clip starts at `start_ms` (-1: automatic again); returns the
## new card (null if absent or unchanged).
func set_clip_start(card: Card, start_ms: int) -> Card:
	var index: int = _index_of(card)
	if index < 0 or cards[index].clip_start_ms == start_ms:
		return null
	var placed: Card = cards[index].with_clip_start(start_ms)
	var next: Array[Card] = cards.duplicate()
	next[index] = placed
	_commit(next)
	return placed


## Swaps the cards of the same songs for `fresh` ones (a new preview url or cover), as one undo
## step, keeping the deck order, any hand-corrected year, a known genre and a hand-placed clip.
## Returns how many were swapped.
func refresh_cards(fresh: Array[Card]) -> int:
	var next: Array[Card] = cards.duplicate()
	var swapped: int = _swap_in(next, fresh)
	if swapped > 0:
		_commit(next)
	return swapped


## Puts each of `fresh` in place of the card of the same song in `next` (an unsaved copy of
## the deck), keeping a hand-corrected year, a known genre, a fetched cover and a hand-placed clip.
## Returns how many were swapped.
func _swap_in(next: Array[Card], fresh: Array[Card]) -> int:
	var swapped: int = 0
	for card in fresh:
		var index: int = _index_of(card)
		if index < 0:
			continue
		var own: Card = next[index]
		var swapped_in: Card = card.with_year(own.year) if own.year_fixed else card.duplicate_full()
		if swapped_in.genre.is_empty():
			swapped_in.genre = own.genre
		swapped_in = CoverResolver.keep_cover(swapped_in, own)
		if own.clip_start_ms >= 0 and swapped_in.clip_start_ms < 0 and swapped_in.is_local():
			swapped_in.clip_start_ms = own.clip_start_ms
		next[index] = swapped_in
		swapped += 1
	return swapped


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> void:
	if _undo.is_empty():
		return
	_redo.append(cards)
	_apply(_undo.pop_back())


func redo() -> void:
	if _redo.is_empty():
		return
	_undo.append(cards)
	_apply(_redo.pop_back())


## The deck differs from what was last loaded or saved.
func is_dirty() -> bool:
	if cards.size() != _saved.size():
		return true
	for i in cards.size():
		if cards[i] != _saved[i]:
			return true
	return false


## The current cards are what is on disk now.
func mark_saved() -> void:
	_saved = cards.duplicate()


## {"years": {year: count}, "decades": {decade: count}, "genres": {family: count}, "total": n};
## cards without a year are counted in the total only, `genres` is `GenreCatalog.head_counts`.
## Cached until the next change.
func stats() -> Dictionary:
	if _stats.is_empty():
		var years: Dictionary = {}
		var decades: Dictionary = {}
		for card in cards:
			if card.year > 0:
				years[card.year] = int(years.get(card.year, 0)) + 1
				decades[card.decade] = int(decades.get(card.decade, 0)) + 1
		_stats = {"years": years, "decades": decades, "genres": GenreCatalog.head_counts(cards), "total": cards.size()}
	return _stats


func _commit(next: Array[Card]) -> void:
	_undo.append(cards)
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()
	_apply(next)


## Always a fresh array: the previous one may be an undo/redo snapshot and must stay intact.
func _apply(next: Array) -> void:
	var fresh: Array[Card] = []
	fresh.assign(next)
	cards = fresh
	_reindex()
	changed.emit()


func _reindex() -> void:
	_keys.clear()
	for card in cards:
		_keys[card.song_key] = true
	_stats = {}


func _index_of(card: Card) -> int:
	if card == null:
		return -1
	for i in cards.size():
		if cards[i].song_key == card.song_key:
			return i
	return -1
