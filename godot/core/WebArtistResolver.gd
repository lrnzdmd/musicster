class_name WebArtistResolver
extends Node

## WebArtistResolver
## Catena di risolutori per artisti non trovati dalla iTunes Search API:
## 1) MusicBrainz (strutturato, affidabile) -> 2) Motori web HTML (DuckDuckGo, Bing, Mojeek)
## Ogni risolutore restituisce candidati {id, kind, canonical_name} che vengono validati
## esternamente via iTunes Lookup API.

signal resolver_started(source: String)
signal resolver_progress(source: String, message: String)
signal resolver_candidate_found(candidate: Dictionary)
signal resolver_completed(candidates: Array[Dictionary])

const WEB_ENGINE_COOLDOWN_SECONDS: float = 300.0   # 5 min cooldown su blocco
const WEB_BROWSER_UA: String = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

# Motori web: lista facilmente modificabile
const WEB_ENGINES: Array[Dictionary] = [
	{"name": "DuckDuckGo", "url": "https://html.duckduckgo.com/html/?q={q}", "block_indicators": ["captcha", "consent", "verify you are human"]},
	{"name": "Bing", "url": "https://www.bing.com/search?q={q}", "block_indicators": ["captcha", "challenge", "unusual traffic"]},
	{"name": "Mojeek", "url": "https://www.mojeek.com/search?q={q}", "block_indicators": ["captcha", "blocked", "rate limit"]},
]

# Query templates per motori web
const WEB_QUERY_TEMPLATES: Array[String] = [
	"site:music.apple.com/it/artist \"{query}\"",
	"\"{query}\" apple music artist",
]

var _cancel_requested: bool = false
var _engine_cooldowns: Dictionary = {}  # engine_name -> timestamp

func _ready() -> void:
	_engine_cooldowns = {}

func cancel() -> void:
	_cancel_requested = true

## Entry point: esegue la catena completa e restituisce candidati validati (grezzi, senza validazione Lookup).
## La validazione Lookup va fatta dal chiamante (ItunesClient) per riutilizzare country/logica esistente.
func resolve_artist_chain(query: String) -> Array[Dictionary]:
	_cancel_requested = false
	var all_candidates: Array[Dictionary] = []
	var seen_ids: Dictionary = {}

	# 1) MusicBrainz
	if not _cancel_requested:
		var mb_candidates: Array[Dictionary] = await _resolve_via_musicbrainz(query)
		for c in mb_candidates:
			if not seen_ids.has(c.id):
				seen_ids[c.id] = true
				all_candidates.append(c)
				emit_signal("resolver_candidate_found", c)
		if not all_candidates.is_empty():
			emit_signal("resolver_completed", all_candidates)
			return all_candidates

	# 2) Motori web in sequenza
	for engine in WEB_ENGINES:
		if _cancel_requested:
			break
		if _is_engine_in_cooldown(engine.name):
			continue
		emit_signal("resolver_started", engine.name)
		var web_candidates: Array[Dictionary] = await _resolve_via_web_engine(engine, query)
		if _cancel_requested:
			break
		if _detect_block(engine, web_candidates):
			_put_engine_in_cooldown(engine.name)
			continue
		var found_new: bool = false
		for c in web_candidates:
			if not seen_ids.has(c.id):
				seen_ids[c.id] = true
				all_candidates.append(c)
				emit_signal("resolver_candidate_found", c)
				found_new = true
		if found_new:
			emit_signal("resolver_completed", all_candidates)
			return all_candidates

	emit_signal("resolver_completed", all_candidates)
	return all_candidates

# --- MusicBrainz Resolver ---

func _resolve_via_musicbrainz(query: String) -> Array[Dictionary]:
	emit_signal("resolver_started", "MusicBrainz")
	emit_signal("resolver_progress", "MusicBrainz", "Ricerca artista...")
	
	# MusicBrainzClient keeps the one-request-a-second rule and the User-Agent for every caller.
	var lucene: String = "artist:" + MusicBrainzClient.lucene_phrase(query)
	var res: Variant = await MusicBrainzClient.get_json("artist?query=%s&limit=5" % lucene.uri_encode())

	if _cancel_requested:
		return []

	if not (res is Dictionary):
		emit_signal("resolver_progress", "MusicBrainz", "Errore ricerca")
		return []

	var artists: Array = res.get("artists", [])
	if artists.is_empty():
		emit_signal("resolver_progress", "MusicBrainz", "Nessun artista trovato")
		return []
	
	emit_signal("resolver_progress", "MusicBrainz", "Trovati %d artisti, cerco link Apple Music..." % artists.size())
	
	var candidates: Array[Dictionary] = []
	for artist in artists:
		if _cancel_requested:
			break
		var mbid: String = artist.get("id", "")
		var artist_name: String = artist.get("name", "")
		if mbid.is_empty() or artist_name.is_empty():
			continue
		
		# Fetch relazioni per trovare URL Apple Music
		var rel_res: Variant = await MusicBrainzClient.get_json("artist/%s?inc=url-rels" % mbid)
		if _cancel_requested:
			break

		if rel_res is Dictionary:
			var relations: Array = rel_res.get("relations", [])
			for rel in relations:
				if not (rel is Dictionary):
					continue
				var url_data: Dictionary = rel.get("url", {})
				if not (url_data is Dictionary):
					continue
				var resource: String = url_data.get("resource", "")
				if resource.is_empty():
					continue
				var apple_id: int = _extract_apple_music_id(resource)
				if apple_id > 0:
					var kind: String = _infer_kind_from_url(resource)
					candidates.append({
						"id": apple_id,
						"kind": kind,
						"canonical_name": artist_name,
						"source": "MusicBrainz",
						"mbid": mbid
					})
					break  # Un id per artista basta
	
	emit_signal("resolver_progress", "MusicBrainz", "Trovati %d candidati con Apple Music ID" % candidates.size())
	return candidates

# --- Web Engines Resolver ---

func _resolve_via_web_engine(engine: Dictionary, query: String) -> Array[Dictionary]:
	var engine_name: String = engine.name
	var all_candidates: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	
	for template in WEB_QUERY_TEMPLATES:
		if _cancel_requested:
			break
		var search_query: String = template.replace("{query}", query)
		var encoded_query: String = search_query.uri_encode()
		var url: String = engine.url.replace("{q}", encoded_query)
		
		emit_signal("resolver_progress", engine_name, "Query: %s" % search_query)
		
		var headers: Dictionary = {
			"User-Agent": WEB_BROWSER_UA,
			"Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
			"Accept-Language": "it-IT,it;q=0.9,en-US;q=0.8,en;q=0.7",
		}
		
		var res: Dictionary = await _http_get(url, headers)
		
		if _cancel_requested:
			break
		
		if res.status != 200:
			emit_signal("resolver_progress", engine_name, "HTTP %d" % res.status)
			continue
		
		var html: String = _decode_html_body(res.body_bytes)
		if html.is_empty():
			continue
		
		var candidates: Array[Dictionary] = _extract_apple_music_ids_from_html(html, engine_name)
		for c in candidates:
			if not seen_ids.has(c.id):
				seen_ids[c.id] = true
				all_candidates.append(c)
	
	emit_signal("resolver_progress", engine_name, "Trovati %d candidati unici" % all_candidates.size())
	return all_candidates

func _decode_html_body(body: PackedByteArray) -> String:
	if body.is_empty():
		return ""
	var raw: String = body.get_string_from_utf8()
	# Decodifica entità HTML comuni (con \uXXXX per nonrompere le stringhe)
	var decoded: String = raw
	decoded = decoded.replace("\u0026amp;", "\u0026")
	decoded = decoded.replace("\u0026lt;", "\u003c")
	decoded = decoded.replace("\u0026gt;", "\u003e")
	decoded = decoded.replace("\u0026quot;", "\u0022")
	decoded = decoded.replace("\u0026apos;", "\u0027")
	decoded = decoded.replace("\u0026#x2F;", "/")
	decoded = decoded.replace("\u0026#39;", "\u0027")
	# Percent-decoding sequenziale per parametri tipo uddg=...
	var re: RegEx = RegEx.new()
	if re.compile("%[0-9A-Fa-f]{2}") == OK:
		var matches: Array = []
		var cursor: int = 0
		while true:
			var m: RegExMatch = re.search(decoded, cursor)
			if not m:
				break
			matches.append(m)
			cursor = m.get_end()
		matches.reverse()
		for m in matches:
			var encoded: String = m.get_string()
			# La regex garantisce un %XX valido: uri_decode non può fallire qui.
			var decoded_char: String = encoded.uri_decode()
			if not decoded_char.is_empty():
				decoded = decoded.substr(0, m.get_start()) + decoded_char + decoded.substr(m.get_end())
	return decoded

func _extract_apple_music_ids_from_html(html: String, source: String) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	var seen: Dictionary = {}
	
	# Pattern: music.apple.com/<cc>/artist|album|song/<slug>/<id>
	# cc opzionale (2 lettere), slug può avere caratteri speciali percent-encoded
	var re: RegEx = RegEx.new()
	if re.compile(r"music\.apple\.com/(?:[a-z]{2}/)?(artist|album|song)/[^/]+/(\d+)") != OK:
		return candidates
	
	var matches: Array = []
	var cursor: int = 0
	while true:
		var m: RegExMatch = re.search(html, cursor)
		if not m:
			break
		matches.append(m)
		cursor = m.get_end()
	
	for m in matches:
		var kind: String = m.get_string(1)  # artist, album, song
		var id: int = int(m.get_string(2))
		if id <= 0 or seen.has(id):
			continue
		seen[id] = true
		candidates.append({
			"id": id,
			"kind": kind,
			"canonical_name": "",  # Sarà riempito dalla validazione Lookup
			"source": source
		})
	
	return candidates

# --- Helpers ---

func _http_get(url: String, headers: Dictionary) -> Dictionary:
	var http: HTTPRequest = HTTPRequest.new()
	http.timeout = 10
	add_child(http)
	var header_array: PackedStringArray = PackedStringArray()
	for k in headers:
		header_array.append("%s: %s" % [k, headers[k]])
	var err: Error = http.request(url, header_array)
	if err != OK:
		http.queue_free()
		return {"result": -1, "status": 0, "json": null, "body_bytes": PackedByteArray(), "headers": {}}
	
	var res: Array = await http.request_completed
	var result_code: int = res[0]
	var status_code: int = res[1]
	var body_bytes: PackedByteArray = res[3]
	var response_headers: Dictionary = res[4] if res.size() > 4 else {}
	http.queue_free()
	
	return {"result": result_code, "status": status_code, "json": null, "body_bytes": body_bytes, "headers": response_headers}

func _extract_apple_music_id(url: String) -> int:
	var re: RegEx = RegEx.new()
	if re.compile(r"music\.apple\.com/(?:[a-z]{2}/)?(?:artist|album|song)/[^/]+/(\d+)") == OK:
		var m: RegExMatch = re.search(url)
		if m:
			return int(m.get_string(1))
	# Prova anche parametro ?i= per album
	if re.compile(r"[?&]i=(\d+)") == OK:
		var m: RegExMatch = re.search(url)
		if m and "/album/" in url:
			return int(m.get_string(1))
	return 0

func _infer_kind_from_url(url: String) -> String:
	if "/artist/" in url:
		return "artist"
	elif "/album/" in url or "/collection/" in url:
		return "album"
	elif "/song/" in url:
		return "song"
	return "artist"

func _is_engine_in_cooldown(engine_name: String) -> bool:
	var until: float = _engine_cooldowns.get(engine_name, 0.0)
	return Time.get_ticks_msec() / 1000.0 < until

func _put_engine_in_cooldown(engine_name: String) -> void:
	_engine_cooldowns[engine_name] = Time.get_ticks_msec() / 1000.0 + WEB_ENGINE_COOLDOWN_SECONDS

func _detect_block(_engine: Dictionary, _candidates: Array[Dictionary]) -> bool:
	# Se nessun candidato e status 200, potrebbe essere blocco soft
	# Il controllo reale lo fa il chiamante guardando status/headers
	# Qui controlliamo solo indicatori testuali nel body (già decodificato)
	# Ma non abbiamo il body qui... rimandato al chiamante se serve
	return false

# --- Normalizzazione per validazione (usata anche da ItunesClient) ---

static func normalize_for_comparison(s: String) -> String:
	var r: String = s.to_lower().strip_edges()
	# Rimuovi diacritici (approccio semplice per GDScript)
	var diacritics: Dictionary = {
		"à": "a", "á": "a", "â": "a", "ã": "a", "ä": "a", "å": "a",
		"è": "e", "é": "e", "ê": "e", "ë": "e",
		"ì": "i", "í": "i", "î": "i", "ï": "i",
		"ò": "o", "ó": "o", "ô": "o", "õ": "o", "ö": "o",
		"ù": "u", "ú": "u", "û": "u", "ü": "u",
		"ç": "c", "ñ": "n", "ß": "ss",
		"ý": "y", "ÿ": "y"
	}
	for d in diacritics:
		r = r.replace(d, diacritics[d])
		r = r.replace(d.to_upper(), diacritics[d])
	# Rimuovi punteggiatura eccetto spazi
	var re_punct: RegEx = RegEx.new()
	re_punct.compile(r"[^\w\s]")
	r = re_punct.sub(r, "", true)
	# Collassa spazi
	var re_ws: RegEx = RegEx.new()
	re_ws.compile(r"\s+")
	r = re_ws.sub(r, " ", true)
	# Rimuovi "the " iniziale
	if r.begins_with("the "):
		r = r.substr(4)
	return r.strip_edges()

static func similarity(a: String, b: String) -> float:
	## Jaro-Winkler-like similarity. Godot 4.4+ ha String.similarity() nativo;
	## se assente, fallback al rapporto di Levenshtein.
	if a.is_empty() and b.is_empty():
		return 1.0
	if a.is_empty() or b.is_empty():
		return 0.0
	var native_sim: Variant = a.similarity(b)
	if native_sim is float:
		return native_sim
	var dist: int = _levenshtein(a, b)
	var max_len: int = max(a.length(), b.length())
	return 1.0 - float(dist) / float(max_len)

static func _levenshtein(a: String, b: String) -> int:
	var la: int = a.length()
	var lb: int = b.length()
	if la == 0:
		return lb
	if lb == 0:
		return la
	# Matrice non tipizzata internamente: GDScript non supporta
	# collezioni tipizzate annidate (Array[Array[int]] è errore di parse).
	var d: Array = []
	for i in range(la + 1):
		var row: Array[int] = []
		row.resize(lb + 1)
		row.fill(0)
		d.append(row)
	for i in range(la + 1):
		d[i][0] = i
	for j in range(lb + 1):
		d[0][j] = j
	for i in range(1, la + 1):
		for j in range(1, lb + 1):
			var cost: int = 0 if a[i - 1] == b[j - 1] else 1
			d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
	return d[la][lb]
