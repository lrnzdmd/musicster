@tool
class_name Card
extends Resource

## Data model for a playable music card.

@export var year: int = 0
@export var artist: String = ""
@export var title: String = ""
@export var url: String = ""
@export var art_url: String = ""
## The year was corrected by hand (iTunes often reports a reissue or compilation year): a fresher
## iTunes match must not overwrite it.
@export var year_fixed: bool = false
## The song's genre as its source names it: iTunes' `primaryGenreName` for a preview ("Rock",
## "Hip-Hop/Rap"), the most voted MusicBrainz genre for a local file ("progressive rock",
## `GenreResolver`). Empty when unknown. Song data, not file data: it travels with `public_copy`.
@export var genre: String = ""
## Holographic foil pattern index (-1 = non-foil, 0..9 for CardFoilProfile.Pattern).
@export var foil_pattern: int = -1

## Where the audio comes from: an iTunes preview (`url`) or one of the player's own MP3s
## (`local_path`, docs/LOCAL_MUSIC_PLAN.md).
const SOURCE_ITUNES: String = "itunes"
const SOURCE_LOCAL: String = "local"

@export var source: String = SOURCE_ITUNES
## Absolute path of the MP3 on the host's disk. Host-only: it is never part of an RPC.
@export var local_path: String = ""
## Length of the local file, 0 when unknown.
@export var duration_ms: int = 0
## Start of the clip chosen by hand, or -1 for the automatic one (Phase 3).
@export var clip_start_ms: int = -1
## Where the year came from ("tag", "tag_original", "musicbrainz": `YearResolver`) and how sure
## it is (0..1); empty and 0 for an iTunes card.
@export var year_source: String = ""
@export var year_confidence: float = 0.0
## The year the file's own tags give, kept after MusicBrainz replaces it; 0 when the tags have none.
@export var tag_year: int = 0
## The recording's ISRC from the tags, the exact key of a MusicBrainz lookup; empty when absent.
@export var isrc: String = ""

## The decade the card belongs to (1987 -> 1980).
var decade: int:
	get:
		return year - posmod(year, 10)

## Titles of a reissue rather than the original single: their iTunes year is often not the
## original release year. Matched as whole words, case-insensitive.
static var _version_regex: RegEx = RegEx.create_from_string(
	"(?i)\\b(live|remaster(ed)?|demo|acoustic|radio edit|single version|mono|stereo|re-?recorded|anniversary|deluxe)\\b")

## Cached song key ("artist___title" lowercased) for O(1) deduplication and index lookup
var song_key: String = "":
	get:
		if song_key.is_empty() and (not artist.is_empty() or not title.is_empty()):
			song_key = Card.make_key(artist, title)
		return song_key

## Cached search text for fast substring search without per-call lowercasing; the genre is in it,
## so typing "rock" in a filter finds the rock songs too.
var search_text: String = "":
	get:
		if search_text.is_empty():
			search_text = ("%s %s %d %s" % [artist, title, year, genre]).to_lower()
		return search_text

## Compatibility alias in case older callers reference spotify_url
var spotify_url: String:
	get:
		return url
	set(val):
		url = val

## The identity of a song: artist and title, lowercased and trimmed. Two cards with the same key are the same
## song (the library and the deck builder deduplicate on it).
static func make_key(artist: String, title: String) -> String:
	return "%s___%s" % [artist.to_lower().strip_edges(), title.to_lower().strip_edges()]

static func from_dict(dict: Dictionary) -> Card:
	var c: Card = Card.new()
	c.year = int(dict.get("year", 0))
	c.artist = str(dict.get("artist", ""))
	c.title = str(dict.get("title", ""))
	c.url = str(dict.get("url", dict.get("previewUrl", dict.get("spotifyUrl", dict.get("spotify_url", "")))))
	c.art_url = str(dict.get("artUrl", dict.get("art_url", "")))
	c.year_fixed = bool(dict.get("yearFixed", false))
	c.genre = str(dict.get("genre", ""))
	# A deck written before local files existed has none of these keys: the defaults are an iTunes card.
	c.source = str(dict.get("source", SOURCE_ITUNES))
	c.local_path = str(dict.get("localPath", ""))
	c.duration_ms = int(dict.get("durationMs", 0))
	c.clip_start_ms = int(dict.get("clipStartMs", -1))
	c.year_source = str(dict.get("yearSource", ""))
	c.year_confidence = float(dict.get("yearConfidence", 0.0))
	c.tag_year = int(dict.get("tagYear", 0))
	c.isrc = str(dict.get("isrc", ""))
	c.foil_pattern = int(dict.get("foilPattern", -1))
	return c

func to_dict() -> Dictionary:
	var dict: Dictionary = {
		"year": year,
		"artist": artist,
		"title": title,
		"url": url,
		"artUrl": art_url
	}
	if year_fixed:
		dict["yearFixed"] = true
	# A deck written before genres existed has none: it stays byte-identical until a genre is known.
	if not genre.is_empty():
		dict["genre"] = genre
	if foil_pattern >= 0:
		dict["foilPattern"] = foil_pattern
	# Only what differs from an iTunes card is written, so existing decks stay byte-identical.
	if is_local():
		dict["source"] = source
		dict["localPath"] = local_path
	if duration_ms > 0:
		dict["durationMs"] = duration_ms
	if clip_start_ms >= 0:
		dict["clipStartMs"] = clip_start_ms
	if not year_source.is_empty():
		dict["yearSource"] = year_source
	if year_confidence > 0.0:
		dict["yearConfidence"] = year_confidence
	if tag_year > 0:
		dict["tagYear"] = tag_year
	if not isrc.is_empty():
		dict["isrc"] = isrc
	return dict

## Creates a copy of this card with full metadata (for adding to deck).
func duplicate_full() -> Card:
	var c: Card = Card.new()
	c.year = year
	c.artist = artist
	c.title = title
	c.url = url
	c.art_url = art_url
	c.year_fixed = year_fixed
	c.genre = genre
	c.foil_pattern = foil_pattern
	c.source = source
	c.local_path = local_path
	c.duration_ms = duration_ms
	c.clip_start_ms = clip_start_ms
	c.year_source = year_source
	c.year_confidence = year_confidence
	c.tag_year = tag_year
	c.isrc = isrc
	return c

## The card as a match shows it to every peer: year, artist, title, genre, and the given audio and
## cover urls (`TrackRelay`'s `relay://` tokens for a local card). Nothing about the file: its path,
## tags, ISRC and length stay on the host. Its `to_dict()` is what the match RPCs carry.
func public_copy(audio_url: String, cover_url: String) -> Card:
	var c: Card = Card.new()
	c.year = year
	c.artist = artist
	c.title = title
	c.genre = genre
	c.foil_pattern = foil_pattern
	c.url = audio_url
	c.art_url = cover_url
	return c

## Whether this card has a holographic foil pattern.
func is_foil() -> bool:
	return foil_pattern >= 0

## Returns a copy with the given foil pattern applied (-1 for none).
func with_foil(p: int) -> Card:
	var c := duplicate_full()
	c.foil_pattern = p
	return c

## The card plays one of the player's own MP3s rather than an iTunes preview.
func is_local() -> bool:
	return source == SOURCE_LOCAL

## What identifies this card's audio on this machine: the file of a local card, the preview
## url otherwise. Empty when the card has no audio.
func audio_ref() -> String:
	return local_path if is_local() else url

## A local card whose file is no longer where it was imported from (moved, deleted, on an
## unplugged drive). Such a card does not count towards a deck's playability.
func is_missing_file() -> bool:
	return is_local() and (local_path.is_empty() or not FileAccess.file_exists(local_path))

## The card has audio that can be played on this machine right now.
func can_play() -> bool:
	return not audio_ref().is_empty() and not is_missing_file()

## The owner's duplicate rule: the same song from the player's own file beats an iTunes preview.
func outranks(other: Card) -> bool:
	return other != null and is_local() and not other.is_local()

## A copy of this card with a hand-corrected year (a new instance, so undo snapshots keep the old one).
func with_year(new_year: int) -> Card:
	var c: Card = duplicate_full()
	c.year = new_year
	c.year_fixed = true
	return c

## The player may write this song's title, artist and year: their own file that MusicBrainz did
## not recognise (or has not checked yet). A song MusicBrainz found is locked.
func info_editable() -> bool:
	return is_local() and year_source != YearResolver.SOURCE_MUSICBRAINZ

## The year may be corrected by hand: any card but a file MusicBrainz recognised.
func year_editable() -> bool:
	return not (is_local() and year_source == YearResolver.SOURCE_MUSICBRAINZ)

## A copy of this card described by the player (`info_editable`): their title, artist and year,
## which no scan and no MusicBrainz check overwrites (`year_fixed`, source `YearResolver.SOURCE_USER`).
func with_info(new_artist: String, new_title: String, new_year: int) -> Card:
	var c: Card = duplicate_full()
	c.artist = new_artist.strip_edges()
	c.title = new_title.strip_edges()
	c.year = new_year
	c.year_fixed = true
	c.year_source = YearResolver.SOURCE_USER
	c.year_confidence = 1.0
	return c

## A copy of this card with another genre (a new instance, so undo snapshots keep the old one).
func with_genre(new_genre: String) -> Card:
	var c: Card = duplicate_full()
	c.genre = new_genre.strip_edges()
	return c

## A copy of this card whose match clip starts at `start_ms`, or is automatic again with -1 (a new
## instance, so undo snapshots keep the old one).
func with_clip_start(start_ms: int) -> Card:
	var c: Card = duplicate_full()
	c.clip_start_ms = maxi(start_ms, -1)
	return c

## The reissue tag in the title ("Live", "Remastered"...), or "" for a plain title. A tagged card whose
## year was not corrected by hand is worth a second look.
func version_tag() -> String:
	var m: RegExMatch = _version_regex.search(title)
	return m.get_string() if m != null else ""

## The reissue tag of a card whose year nobody corrected (the deck builder's "!"), or "" when
## the year can be trusted: a plain title, or a year fixed by hand.
func doubtful_year_tag() -> String:
	return "" if year_fixed else version_tag()

## The year is probably a reissue's, not the original release's (`doubtful_year_tag`). Modes
## that score the exact year leave such a card out (`AnswerRoundGameMode.accepts_card`).
func has_doubtful_year() -> bool:
	return not doubtful_year_tag().is_empty()
