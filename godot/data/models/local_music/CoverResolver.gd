class_name CoverResolver
extends RefCounted

## The cover of a local card whose file has none: the front of a MusicBrainz release group, served
## by the Cover Art Archive (coverartarchive.org, MusicBrainz and the Internet Archive). Pure: it
## reads a recording lookup already fetched with `inc=releases+release-groups` (the same request
## that carries the genres) and names the group to show; `MusicBrainzClient` downloads it and
## `ArtCache.store_local_art` keeps it as a `localart://` cover, exactly like an embedded one.
##
## A hit is on dozens of releases (the album, the single, every best-of): the cover people know is
## the original album, so an album beats a single or an EP, an earlier one beats a later one, and a
## compilation or a live record is never picked while anything else is there.

const COVER_ART_URL: String = "https://coverartarchive.org/release-group/%s/front-%d"
## The thumbnail the archive serves (250, 500 or 1200 px): a card's cover is drawn at most ~360 px.
const COVER_SIZE: int = 250
## Preferred release-group types, best first; a group of another type ranks after them.
const TYPE_ORDER: PackedStringArray = ["Album", "Single", "EP"]


## The release group whose front to show for a recording lookup, or "" when it lists none.
static func group_of_recording(answer: Variant) -> String:
	if not answer is Dictionary:
		return ""
	var best_id: String = ""
	var best_rank: Array = []
	for release: Variant in _array(answer.get("releases")):
		if not release is Dictionary or not release.get("release-group") is Dictionary:
			continue
		var group: Dictionary = release["release-group"]
		var id: String = str(group.get("id", ""))
		if id.is_empty():
			continue
		var rank: Array = _rank(group, str(release.get("status", "")))
		if best_id.is_empty() or _better(rank, best_rank):
			best_id = id
			best_rank = rank
	return best_id


## The release group an answer of `MusicBrainzClient.find_year` dated the song with (the single of a
## release-group search, `YearResolver.from_release_groups`), or "": the cover when the recording
## lookup lists no release.
static func group_of_answers(answers: Array[Dictionary]) -> String:
	for answer in answers:
		var id: String = str(answer.get("group", ""))
		if not id.is_empty():
			return id
	return ""


## The address of a release group's front cover.
static func cover_url(group_id: String, size: int = COVER_SIZE) -> String:
	return COVER_ART_URL % [group_id, size]


## A copy of `card` with the fetched cover `art_url`, or null: a card that has a cover keeps it (the
## one embedded in the file is the file's own), and an empty `art_url` changes nothing.
static func apply(card: Card, art_url: String) -> Card:
	if art_url.is_empty() or not card.art_url.is_empty():
		return null
	var c: Card = card.duplicate_full()
	c.art_url = art_url
	return c


## `card`, or a copy with the local cover of `other` (the same song) when `card` has none: a
## rescanned file without a cover must not lose the one a year check fetched. Only a
## `localart://` cover is carried; an iTunes art url on a local card would not reach the peers.
static func keep_cover(card: Card, other: Card) -> Card:
	if not card.art_url.is_empty() or not other.art_url.begins_with(ArtCache.LOCAL_ART_SCHEME):
		return card
	var c: Card = card.duplicate_full()
	c.art_url = other.art_url
	return c


## Sort key of a group, lower is better: [another kind of record, not official, type, date].
static func _rank(group: Dictionary, status: String) -> Array:
	var other: int = 0
	for secondary: Variant in _array(group.get("secondary-types")):
		other = 1 if YearResolver.OTHER_RELEASE_TYPES.has(str(secondary)) else other
	var type_index: int = TYPE_ORDER.find(str(group.get("primary-type", "")))
	var date: String = str(group.get("first-release-date", ""))
	return [other, 0 if status == "Official" else 1, type_index if type_index >= 0 else TYPE_ORDER.size(), date if not date.is_empty() else "9999"]


static func _better(a: Array, b: Array) -> bool:
	for i in a.size():
		if a[i] != b[i]:
			return a[i] < b[i]
	return false


static func _array(value: Variant) -> Array:
	return value if value is Array else []
