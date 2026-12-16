class_name GenreResolver
extends RefCounted

## The genre of a local card: the most voted MusicBrainz genre of the recording the year check
## matched, or of its credited artists when nobody voted on the recording (most recordings have
## no votes; a known artist has dozens). Pure: it reads a recording lookup already fetched with
## `inc=genres+artist-credits` (one request carries both lists); `MusicBrainzClient` asks.
##
## MusicBrainz genres are its curated list, lowercase ("rock", "progressive rock"), each with the
## number of editors who voted it. Free-form tags ("seen live") are not read.


## The recording whose genres to read: the first answer of `MusicBrainzClient.find_year` that came
## from recordings (the ISRC lookup, then the search), or "" when only a release group matched.
static func recording_of(answers: Array[Dictionary]) -> String:
	for answer in answers:
		var id: String = str(answer.get("recording", ""))
		if not id.is_empty():
			return id
	return ""


## The most voted genre of a recording lookup, or "" when neither the recording nor its artists
## have one. The artists' votes are added up, so "Queen & David Bowie" weigh as one credit.
static func from_recording(answer: Variant) -> String:
	if not answer is Dictionary:
		return ""
	var own: String = most_voted(answer.get("genres"))
	if not own.is_empty():
		return own
	var votes: Dictionary = {}
	for credit: Variant in _array(answer.get("artist-credit")):
		if credit is Dictionary and credit.get("artist") is Dictionary:
			_count(votes, credit.artist.get("genres"))
	return _top(votes)


## The genre with the most votes of a MusicBrainz "genres" list; on a tie the first listed
## (MusicBrainz lists them by name, so the answer does not change between two lookups).
static func most_voted(genres: Variant) -> String:
	var votes: Dictionary = {}
	_count(votes, genres)
	return _top(votes)


## A copy of `card` with `genre`, or null when `genre` is empty or the card has it already.
static func apply(card: Card, genre: String) -> Card:
	var clean: String = genre.strip_edges()
	if clean.is_empty() or clean == card.genre:
		return null
	return card.with_genre(clean)


static func _count(votes: Dictionary, genres: Variant) -> void:
	for genre: Variant in _array(genres):
		if not genre is Dictionary:
			continue
		var name: String = str(genre.get("name", "")).strip_edges()
		if not name.is_empty():
			votes[name] = int(votes.get(name, 0)) + _int(genre.get("count"))


## Dictionaries keep their insertion order: a strictly greater count is needed to overtake.
static func _top(votes: Dictionary) -> String:
	var best: String = ""
	var best_count: int = 0
	for name: String in votes:
		if best.is_empty() or int(votes[name]) > best_count:
			best = name
			best_count = int(votes[name])
	return best


## JSON numbers arrive as floats and absent ones as null.
static func _int(value: Variant) -> int:
	return int(value) if value is float or value is int else 0


static func _array(value: Variant) -> Array:
	return value if value is Array else []
