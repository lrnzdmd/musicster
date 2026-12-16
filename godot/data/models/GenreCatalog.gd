@tool
class_name GenreCatalog
extends RefCounted

## The genre families a card's free-form `genre` belongs to, and the icon of each. A genre
## comes from iTunes ("Hip-Hop/Rap", "Colonne sonore", "Natale: pop") or MusicBrainz
## ("progressive rock", "latin trap"): dozens of names, in two languages. The screens show a
## handful of families instead, each with one icon (`data/genres/default.tres`).
##
## A subgenre names its family ("hard rock" -> rock). A hybrid names two, so it shows two
## icons, the head first: in English the last word is the head ("pop rock" is rock with pop,
## "jazz rap" is rap with jazz). The occasion families (modern, holiday, children,
## soundtrack, comedy) say more about a song than its style, so they always lead: a latin
## trap song is first of all trap. Everything the kids listen to now (trap, drill, hyperpop,
## phonk...) is the "modern" family.
##
## Pure: every function reads only its arguments and the tables below.

## Every family, in display order. Its icon is `icons[family]` of the icon set, its name
## the translation key `GENRE_<FAMILY>`.
const FAMILIES: Array[StringName] = [
	&"rock", &"metal", &"punk", &"pop", &"hiphop", &"electronic", &"disco", &"jazz", &"soul",
	&"classical", &"country", &"folk", &"reggae", &"latin", &"world", &"soundtrack",
	&"children", &"holiday", &"comedy", &"modern",
]
## The families that lead whatever their position in the name, in this order.
const PRIORITY: Array[StringName] = [&"modern", &"holiday", &"children", &"soundtrack", &"comedy"]
## A row or a card never shows more icons than this.
const MAX_FAMILIES: int = 2
const ICON_SET_PATH: String = "res://data/genres/default.tres"

## The words and phrases of each family, lowercase, punctuation as spaces ("r&b" is "r b").
const FAMILY_WORDS: Dictionary = {
	&"rock": ["rock", "grunge", "britpop", "shoegaze", "surf", "garage rock", "rockabilly",
		"rock and roll", "rock n roll"],
	&"metal": ["metal", "metalcore", "deathcore", "grindcore", "djent", "thrash"],
	&"punk": ["punk", "hardcore", "emo", "screamo", "riot grrrl"],
	&"pop": ["pop", "kpop", "jpop", "cantopop", "mandopop", "europop", "schlager",
		"musica leggera", "easy listening", "adult contemporary"],
	&"hiphop": ["hiphop", "hip hop", "rap", "boom bap", "grime", "g funk", "crunk", "turntablism"],
	&"electronic": ["electronic", "electronica", "elettronica", "electro", "techno", "house",
		"trance", "edm", "dubstep", "dnb", "drum and bass", "drum n bass", "drum bass", "jungle",
		"breakbeat", "idm", "ambient", "downtempo", "trip hop", "synthwave", "dance", "eurodance",
		"hardstyle", "gabber", "uk garage", "big beat", "synth", "chillout", "new age",
		"happy hardcore"],
	&"disco": ["disco", "funk", "funky", "boogie", "italo disco", "nu disco"],
	&"jazz": ["jazz", "blues", "swing", "bebop", "big band", "crooner", "ragtime", "dixieland",
		"lounge"],
	&"soul": ["soul", "rnb", "r b", "r n b", "rhythm and blues", "gospel", "motown", "neo soul",
		"doo wop", "new jack swing"],
	&"classical": ["classical", "classica", "musica classica", "opera", "baroque", "barocca",
		"orchestral", "symphony", "symphonic", "choral", "corale", "neoclassical", "minimalism"],
	&"country": ["country", "bluegrass", "americana", "honky tonk", "western"],
	&"folk": ["folk", "singer songwriter", "cantautori", "cantautore", "cantautorato", "acoustic",
		"acustica", "d autore", "chanson", "celtic", "polka"],
	&"reggae": ["reggae", "ska", "dub", "dancehall", "rocksteady", "ragga"],
	&"latin": ["latin", "latina", "latino", "salsa", "bachata", "merengue", "cumbia", "tango",
		"flamenco", "samba", "mpb", "brazilian", "brasiliana", "mariachi", "ranchera", "mambo",
		"tejano", "spagnola", "mexicana", "regional mexicano"],
	&"world": ["world", "worldwide", "mondo", "afrobeat", "african", "africana", "indian",
		"bollywood", "arabo", "arabic", "klezmer", "balkan", "fado", "enka"],
	&"soundtrack": ["soundtrack", "soundtracks", "score", "colonne sonore", "colonna sonora",
		"film", "movie", "tv", "musical", "musicals", "anime", "video game", "videogame",
		"videogiochi", "broadway", "teatro", "cinema"],
	&"children": ["children", "bambini", "kids", "nursery", "lullaby", "ninna nanna"],
	&"holiday": ["holiday", "christmas", "natale", "natalizia", "xmas", "halloween"],
	&"comedy": ["comedy", "spoken word", "cabaret", "parody", "parodia", "novelty"],
	&"modern": ["trap", "drill", "hyperpop", "phonk", "cloud rap", "emo rap", "mumble rap", "plugg",
		"pluggnb", "rage", "glitchcore", "digicore", "drain", "jersey club", "lofi", "lo fi",
		"vaporwave", "nightcore", "amapiano", "afroswing", "tiktok"],
}
## Phrases that are two families at once, the head first.
const HYBRIDS: Dictionary = {
	"synthpop": [&"pop", &"electronic"],
	"electropop": [&"pop", &"electronic"],
	"bedroom pop": [&"modern", &"pop"],
	"bossa nova": [&"latin", &"jazz"],
	"reggaeton": [&"modern", &"latin"],
	"urbano latino": [&"modern", &"latin"],
	"urban latino americana": [&"modern", &"latin"],
	"afrobeats": [&"modern", &"world"],
	"baile funk": [&"modern", &"latin"],
	"funk carioca": [&"modern", &"latin"],
}
## Words too vague to name a family next to another one ("indie pop" is pop), read only when
## nothing else matched ("Alternativa" alone is rock).
const WEAK_WORDS: Dictionary = {
	"indie": &"rock", "alternative": &"rock", "alternativa": &"rock", "alt": &"rock",
	"progressive": &"rock", "psychedelic": &"rock", "vocal": &"pop", "christian": &"soul",
	"fusion": &"jazz",
}

## Phrase -> its families (head first), built once from the tables above.
static var _phrases: Dictionary = {}
static var _longest_phrase: int = 1
## Genre text -> its families: a deck repeats a few genres hundreds of times.
static var _cache: Dictionary = {}
static var _icon_set: GenreIconSet = null


## The families of `genre`, the head first, at most `MAX_FAMILIES`; empty when no word of it
## names a family (an empty or unknown genre shows no icon).
static func families(genre: String) -> Array[StringName]:
	var key: String = genre.strip_edges().to_lower()
	if _cache.has(key):
		return _cache[key]
	var found: Array[StringName] = _match(_tokens(key))
	_cache[key] = found
	return found


## The family a card stands for (the head of its genre), or &"" for none.
static func head(genre: String) -> StringName:
	var found: Array[StringName] = families(genre)
	return found[0] if not found.is_empty() else &""


## How many cards each family heads, in the order the families first appear in `cards`.
## Cards with no known family are not counted.
static func head_counts(cards: Array) -> Dictionary:
	var counts: Dictionary = {}
	for card: Variant in cards:
		if not card is Card:
			continue
		var family: StringName = head((card as Card).genre)
		if family != &"":
			counts[family] = int(counts.get(family, 0)) + 1
	return counts


## How many cards each family appears in, head or not ("jazz rap" counts for hip hop and for
## jazz): what a genre filter offers. Cards with no known family are not counted.
static func family_counts(cards: Array) -> Dictionary:
	var counts: Dictionary = {}
	for card: Variant in cards:
		if card is Card:
			for family: StringName in families((card as Card).genre):
				counts[family] = int(counts.get(family, 0)) + 1
	return counts


## A genre filter's test: `genre` names `family`, as its head or its second family.
static func has_family(genre: String, family: StringName) -> bool:
	return families(genre).has(family)


## The family heading the most cards of `counts` (from `head_counts`); on a tie the one met
## first. &"" when no card has a known genre.
static func dominant(counts: Dictionary) -> StringName:
	var best: StringName = &""
	var best_count: int = 0
	for family: Variant in counts:
		if int(counts[family]) > best_count:
			best = family
			best_count = int(counts[family])
	return best


## The icon of `family`, or null when the icon set has none.
static func icon(family: StringName) -> Texture2D:
	if _icon_set == null:
		_icon_set = load(ICON_SET_PATH) as GenreIconSet
	return _icon_set.icon(family) if _icon_set != null else null


## The translation key of the family's name ("GENRE_HIPHOP").
static func name_key(family: StringName) -> StringName:
	return StringName("GENRE_" + String(family).to_upper())


static func _tokens(text: String) -> PackedStringArray:
	var spaced: String = ""
	for i: int in text.length():
		var c: String = text[i]
		spaced += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c.unicode_at(0) > 127 else " "
	return spaced.split(" ", false)


## Reads the words left to right, the longest phrase first, then orders what it found.
static func _match(tokens: PackedStringArray) -> Array[StringName]:
	_build_phrases()
	var by_position: Array = []
	var weak: Array[StringName] = []
	var i: int = 0
	while i < tokens.size():
		var taken: int = 0
		for n: int in range(mini(_longest_phrase, tokens.size() - i), 0, -1):
			var phrase: String = " ".join(tokens.slice(i, i + n))
			if _phrases.has(phrase):
				by_position.append(_phrases[phrase])
				taken = n
				break
		if taken == 0:
			if WEAK_WORDS.has(tokens[i]):
				weak.append(WEAK_WORDS[tokens[i]])
			taken = 1
		i += taken
	if by_position.is_empty():
		by_position.append(weak)
	var ordered: Array[StringName] = []
	for family: StringName in PRIORITY:
		for found: Array in by_position:
			if found.has(family) and not ordered.has(family):
				ordered.append(family)
	for p: int in range(by_position.size() - 1, -1, -1):
		for family: StringName in by_position[p]:
			if not ordered.has(family):
				ordered.append(family)
	return ordered.slice(0, MAX_FAMILIES)


static func _build_phrases() -> void:
	if not _phrases.is_empty():
		return
	for family: StringName in FAMILY_WORDS:
		for phrase: String in FAMILY_WORDS[family]:
			_add_phrase(phrase, [family])
	for phrase: String in HYBRIDS:
		_add_phrase(phrase, HYBRIDS[phrase])


static func _add_phrase(phrase: String, found: Array) -> void:
	_phrases[phrase] = found
	_longest_phrase = maxi(_longest_phrase, phrase.split(" ").size())
