class_name YearResolver
extends RefCounted

## The year of a local card (docs/LOCAL_MUSIC_PLAN.md, Phase 2), in order: a year corrected by
## hand -> MusicBrainz on a confident match -> the original-release tag (TDOR/TORY) -> the year
## tag. Pure: it reads tags and MusicBrainz answers already fetched; `MusicBrainzClient` asks.
##
## MusicBrainz lists every version of a song (a hit has hundreds: live takes, remasters,
## compilations) and its search ranks them all alike, so the original is not the first answer.
## The year is the **earliest** first release among the answers that are this song: same title
## and artist, not another performance, about the same length.

const SOURCE_TAG_ORIGINAL: String = "tag_original"
const SOURCE_TAG: String = "tag"
const SOURCE_MUSICBRAINZ: String = "musicbrainz"
## Title, artist and year written by the player for a file MusicBrainz did not know (`Card.with_info`).
const SOURCE_USER: String = "user"

## How sure each tag is: the original-release tag is meant for this; the year tag is often the
## year of the reissue or compilation the file was ripped from.
const TAG_ORIGINAL_CONFIDENCE: float = 0.7
const TAG_CONFIDENCE: float = 0.4
## A MusicBrainz match below this is not trusted over the tags.
const CONFIDENT: float = 0.85
## Cleaned titles and artists must be at least this similar (`FuzzyMatcher.similarity_ratio`).
const TITLE_SIMILARITY: float = 0.9
const ARTIST_SIMILARITY: float = 0.8
## A recording whose length differs from the file by more than this share is another edit (a
## radio edit, an extended mix); an unknown length is accepted.
const LENGTH_TOLERANCE: float = 0.15
## The release-group types that can be a song's own first release, and the secondary types that
## make a release group something else (a best-of, a concert).
const SONG_RELEASE_TYPES: PackedStringArray = ["Single", "EP"]
const OTHER_RELEASE_TYPES: PackedStringArray = ["Compilation", "Live", "Remix", "DJ-mix", "Mixtape/Street", "Demo", "Interview", "Karaoke"]

## A recording whose disambiguation says this is another performance of the song.
static var _other_version_regex: RegEx = RegEx.create_from_string(
	"(?i)\\b(live|demo|remix|instrumental|karaoke|rehearsal|acoustic)\\b")
## What a search should not carry: bracketed notes and " - 2011 Remaster" style suffixes.
static var _title_noise_regex: RegEx = RegEx.create_from_string(
	"(?i)\\([^)]*\\)|\\[[^\\]]*\\]|\\s+-\\s+.*\\b(remaster(ed)?|version|edit|mix|live|mono|stereo)\\b.*$")
static var _featuring_regex: RegEx = RegEx.create_from_string("(?i)\\s+(feat\\.?|ft\\.|featuring)\\s.*$")


## The year the file's tags give: {"year", "source", "confidence"}; year 0 and an empty source
## when neither tag has one.
static func from_tags(original_year: int, year: int) -> Dictionary:
	if original_year > 0:
		return {"year": original_year, "source": SOURCE_TAG_ORIGINAL, "confidence": TAG_ORIGINAL_CONFIDENCE}
	if year > 0:
		return {"year": year, "source": SOURCE_TAG, "confidence": TAG_CONFIDENCE}
	return {"year": 0, "source": "", "confidence": 0.0}


## The earliest confident first release among the recordings of a MusicBrainz answer: a
## recording search (each weighed by its search score) or an ISRC lookup (`exact`: the ISRC
## names the recording). {"year", "confidence", "recording"} (the MusicBrainz id of that recording,
## whose genres `GenreResolver` reads), or {} when none is this song.
static func from_recordings(answer: Variant, artist: String, title: String, duration_ms: int, exact: bool) -> Dictionary:
	var found: Dictionary = {}
	if not answer is Dictionary:
		return found
	for recording: Variant in _array(answer.get("recordings")):
		if not recording is Dictionary:
			continue
		if _other_version_regex.search(str(recording.get("disambiguation", ""))) != null:
			continue
		var length: int = _int(recording.get("length"))
		if length > 0 and duration_ms > 0 and absf(float(length - duration_ms)) > LENGTH_TOLERANCE * float(duration_ms):
			continue
		var weight: float = 1.0 if exact else _int(recording.get("score")) / 100.0
		var dated: Dictionary = _dated(recording, weight * _match(recording, artist, title))
		if not dated.is_empty():
			dated["recording"] = str(recording.get("id", ""))
		found = _earlier(found, dated)
	return found


## The earliest confident single or EP of a release-group search answer that carries the song's
## title: for a hit, the single is usually its first release. {"year", "confidence", "group"} (the
## MusicBrainz id of that release group, whose front `CoverResolver` can show) or {}.
static func from_release_groups(answer: Variant, artist: String, title: String) -> Dictionary:
	var found: Dictionary = {}
	if not answer is Dictionary:
		return found
	for group: Variant in _array(answer.get("release-groups")):
		if not group is Dictionary or not SONG_RELEASE_TYPES.has(str(group.get("primary-type", ""))):
			continue
		var other: bool = false
		for secondary: Variant in _array(group.get("secondary-types")):
			other = other or OTHER_RELEASE_TYPES.has(str(secondary))
		if other:
			continue
		var weight: float = _int(group.get("score")) / 100.0
		var dated: Dictionary = _dated(group, weight * _match(group, artist, title))
		if not dated.is_empty():
			dated["group"] = str(group.get("id", ""))
		found = _earlier(found, dated)
	return found


## The earliest of several answers ({} entries are skipped).
static func earliest(answers: Array[Dictionary]) -> Dictionary:
	var found: Dictionary = {}
	for answer in answers:
		found = _earlier(found, answer)
	return found


## A copy of `card` with the year MusicBrainz `found` ({"year", "confidence"}, or {}), or null
## when the card keeps its own: a hand-corrected year wins, and so do the tags over an unsure or
## missing match.
static func apply(card: Card, found: Dictionary) -> Card:
	if card.year_fixed or found.is_empty() or float(found.get("confidence", 0.0)) < CONFIDENT:
		return null
	var year: int = int(found.year)
	if year <= 0 or (year == card.year and card.year_source == SOURCE_MUSICBRAINZ):
		return null
	var c: Card = card.duplicate_full()
	c.year = year
	c.year_source = SOURCE_MUSICBRAINZ
	c.year_confidence = float(found.confidence)
	return c



## The title as a search should carry it: without "(Remastered 2011)", "[Live]", " - Radio Edit".
static func search_title(title: String) -> String:
	var clean: String = _title_noise_regex.sub(title, "", true).strip_edges()
	return clean if not clean.is_empty() else title.strip_edges()


## The artist as a search should carry it: without "feat. ...".
static func search_artist(artist: String) -> String:
	var clean: String = _featuring_regex.sub(artist, "", true).strip_edges()
	return clean if not clean.is_empty() else artist.strip_edges()


## How well an answer entity is this song (0..1): its title and its credited artists against the
## file's; 0 below either threshold.
static func _match(entity: Dictionary, artist: String, title: String) -> float:
	var title_score: float = FuzzyMatcher.similarity_ratio(
		FuzzyMatcher.clean_string(str(entity.get("title", ""))), FuzzyMatcher.clean_string(search_title(title)))
	if title_score < TITLE_SIMILARITY:
		return 0.0
	var wanted: String = FuzzyMatcher.clean_string(search_artist(artist))
	var names: Array[String] = []
	var artist_score: float = 0.0
	for credit: Variant in _array(entity.get("artist-credit")):
		if credit is Dictionary:
			var name: String = str(credit.get("name", ""))
			names.append(name)
			artist_score = maxf(artist_score, FuzzyMatcher.similarity_ratio(FuzzyMatcher.clean_string(name), wanted))
	# "Queen & David Bowie" is credited as two artists: the joined credit is the file's artist.
	artist_score = maxf(artist_score, FuzzyMatcher.similarity_ratio(FuzzyMatcher.clean_string(" ".join(names)), wanted))
	if artist_score < ARTIST_SIMILARITY:
		return 0.0
	return minf(title_score, artist_score)


## {"year", "confidence"} of an entity's "first-release-date", or {} when it has none or the match
## is not confident.
static func _dated(entity: Dictionary, confidence: float) -> Dictionary:
	var date: String = str(entity.get("first-release-date", ""))
	var year: int = date.substr(0, 4).to_int() if date.length() >= 4 else 0
	if year <= 0 or confidence < CONFIDENT:
		return {}
	return {"year": year, "confidence": confidence}


## The earlier of two answers; on the same year, the surer one.
static func _earlier(a: Dictionary, b: Dictionary) -> Dictionary:
	if a.is_empty():
		return b
	if b.is_empty():
		return a
	if int(b.year) != int(a.year):
		return b if int(b.year) < int(a.year) else a
	return b if float(b.confidence) > float(a.confidence) else a


## JSON numbers arrive as floats and absent ones as null.
static func _int(value: Variant) -> int:
	return int(value) if value is float or value is int else 0


static func _array(value: Variant) -> Array:
	return value if value is Array else []
