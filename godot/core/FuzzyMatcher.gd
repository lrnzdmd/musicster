class_name FuzzyMatcher
extends RefCounted

## Utility class for forgiving, intelligent string matching.
## Cleans metadata noise (remastered, live, feat., punctuation), folds accents and evaluates
## similarity via Levenshtein distance. A typed answer matches when it is the target, a typo of
## it, or a meaningful part of it: a lone letter or a list of every artist never is
## (docs/GAME_AUDIT.md §2.1, `tests/test_fuzzy_matcher.tscn`).

## The shorter side of a containment must be at least this long (cleaned characters): `e` or
## `re` never name *Queen* or *Respect*.
const MIN_PART_CHARS: int = 3
## A guess inside the target (or the target inside a guess) counts when the shorter side is at
## least this share of the longer one, so "queen abba beatles madonna" does not name *ABBA*.
const MIN_PART_SHARE: float = 0.5
## A guess made of whole words of the target ("springsteen", "teen spirit") counts from this
## share of the target, if it has at least `MIN_WORDS_CHARS` characters.
const MIN_WORDS_SHARE: float = 0.33
const MIN_WORDS_CHARS: int = 4

## Accented and special Latin letters folded to their plain form before anything is stripped,
## so "perche" names *Perché* and "beyonce" names *Beyoncé*.
const FOLDS: Dictionary = {
	"à": "a", "á": "a", "â": "a", "ã": "a", "ä": "a", "å": "a", "ā": "a", "ă": "a", "ą": "a",
	"æ": "ae", "ç": "c", "ć": "c", "č": "c", "ď": "d", "đ": "d",
	"è": "e", "é": "e", "ê": "e", "ë": "e", "ē": "e", "ė": "e", "ę": "e", "ě": "e",
	"ğ": "g", "ì": "i", "í": "i", "î": "i", "ï": "i", "ī": "i", "į": "i", "ı": "i",
	"ł": "l", "ľ": "l", "ñ": "n", "ń": "n", "ň": "n",
	"ò": "o", "ó": "o", "ô": "o", "õ": "o", "ö": "o", "ø": "o", "ō": "o", "ő": "o", "œ": "oe",
	"ř": "r", "ś": "s", "š": "s", "ş": "s", "ß": "ss", "ť": "t", "ţ": "t",
	"ù": "u", "ú": "u", "û": "u", "ü": "u", "ū": "u", "ů": "u", "ű": "u",
	"ý": "y", "ÿ": "y", "ź": "z", "ż": "z", "ž": "z",
	"’": "'", "‘": "'", "`": "'",
}

static var _parens: RegEx = null
static var _suffix: RegEx = null
static var _feat: RegEx = null
static var _article: RegEx = null
static var _symbols: RegEx = null
static var _spaces: RegEx = null


static func _compile() -> void:
	if _parens != null:
		return
	_parens = RegEx.create_from_string("\\([^)]*\\)|\\[[^\\]]*\\]")
	# " - Remastered 2011", " - Live at Wembley", " - Radio Edit": the iTunes way of tagging a version.
	_suffix = RegEx.create_from_string("\\s+-\\s+.*\\b(remaster|remastered|live|version|edit|mix|remix|mono|stereo|demo|bonus|single|acoustic)\\b.*$")
	_feat = RegEx.create_from_string("\\b(feat|ft|featuring)\\b.*")
	_article = RegEx.create_from_string("^(?:(?:the|a|an|il|lo|la|i|gli|le|un|uno|una)\\s+|l'|un')")
	# Every Unicode letter and digit stays: a Japanese title must not clean to nothing.
	_symbols = RegEx.create_from_string("[^\\p{L}\\p{N}\\s]")
	_spaces = RegEx.create_from_string("\\s+")


## Lower case with the accents folded (`FOLDS`).
static func fold(s: String) -> String:
	var folded: String = ""
	for ch: String in s.to_lower():
		folded += str(FOLDS.get(ch, ch))
	return folded


static func clean_string(s: String) -> String:
	_compile()
	var raw: String = fold(s).strip_edges()
	var result: String = raw.replace("&", " and ")

	# 1. Strip common noise: "(Remastered 2011)", "[Radio Edit]", " - Live", "feat. Someone"
	result = _parens.sub(result, "", true)
	result = _suffix.sub(result, "", true)
	result = _feat.sub(result, "", true)

	# 2. Strip a leading article: "the ", "a ", "il ", "la ", "l'"...
	result = _article.sub(result.strip_edges(), "", true)

	# 3. Remove punctuation and symbols, keeping letters (any script), digits and single spaces
	result = _symbols.sub(result, "", true)
	result = _spaces.sub(result, " ", true).strip_edges()

	# A name made only of noise or symbols ("(Untitled)", "!!!") is still a name: compare it whole.
	if result.is_empty() and not raw.is_empty():
		return _spaces.sub(raw, " ", true)
	return result

static func levenshtein_distance(s1: String, s2: String) -> int:
	var len1: int = s1.length()
	var len2: int = s2.length()

	if len1 == 0:
		return len2
	if len2 == 0:
		return len1

	var d: Array = []
	d.resize((len1 + 1) * (len2 + 1))

	for i in range(len1 + 1):
		d[i * (len2 + 1) + 0] = i
	for j in range(len2 + 1):
		d[0 * (len2 + 1) + j] = j

	for i in range(1, len1 + 1):
		var c1: String = s1[i - 1]
		for j in range(1, len2 + 1):
			var c2: String = s2[j - 1]
			var cost: int = 0 if (c1 == c2) else 1
			var del_cost: int = d[(i - 1) * (len2 + 1) + j] + 1
			var ins_cost: int = d[i * (len2 + 1) + (j - 1)] + 1
			var sub_cost: int = d[(i - 1) * (len2 + 1) + (j - 1)] + cost
			d[i * (len2 + 1) + j] = min(del_cost, min(ins_cost, sub_cost))

	return d[len1 * (len2 + 1) + len2]

static func similarity_ratio(s1: String, s2: String) -> float:
	var max_len: int = max(s1.length(), s2.length())
	if max_len == 0:
		return 1.0
	var dist: int = levenshtein_distance(s1, s2)
	return 1.0 - (float(dist) / float(max_len))

## True when one cleaned string holds the other and the part is big enough to mean something
## (`MIN_PART_CHARS`, `MIN_PART_SHARE`), or the guess is whole words of the target
## (`MIN_WORDS_CHARS`, `MIN_WORDS_SHARE`).
static func is_meaningful_part(c_guess: String, c_target: String) -> bool:
	var guess_is_shorter: bool = c_guess.length() <= c_target.length()
	var shorter: String = c_guess if guess_is_shorter else c_target
	var longer: String = c_target if guess_is_shorter else c_guess
	if shorter.length() < MIN_PART_CHARS or not longer.contains(shorter):
		return false
	var share: float = float(shorter.length()) / float(longer.length())
	if share >= MIN_PART_SHARE:
		return true
	var whole_words: bool = guess_is_shorter and (" %s " % c_target).contains(" %s " % c_guess)
	return whole_words and c_guess.length() >= MIN_WORDS_CHARS and share >= MIN_WORDS_SHARE

## Evaluates whether the guessed string matches target string within a forgiving tolerance.
## - tolerance_ratio: minimum similarity required (default 0.70 = 70%)
## - a part of the target counts only when it is meaningful (`is_meaningful_part`)
static func is_match(guess: String, target: String, tolerance_ratio: float = 0.70) -> bool:
	var c_guess: String = clean_string(guess)
	var c_target: String = clean_string(target)

	if c_guess.is_empty() or c_target.is_empty():
		return false

	if c_target == c_guess or is_meaningful_part(c_guess, c_target):
		return true

	# Similarity ratio via Levenshtein
	var ratio: float = similarity_ratio(c_guess, c_target)
	return ratio >= tolerance_ratio
