extends Node

## In-Engine iTunes Search and Batch Resolution Client for Musicster.
## Uses native HTTPRequest to query the public iTunes Search API with clean
## query sanitization, automatic fallbacks, and rate-limited async batch processing.
## Includes resolver chain for artists missing from Search API (MusicBrainz + web engines).

signal search_completed(results: Array[Dictionary])
signal track_resolved(track_dict: Dictionary, current: int, total: int)
signal track_failed(raw_line: String, current: int, total: int)
signal batch_progress(current: int, total: int, current_item_name: String)
signal batch_completed(success_count: int, fail_count: int, failed_items: Array[String])
signal batch_cancelled

## Resolver chain signals
signal resolver_started(source: String)
signal resolver_progress(source: String, message: String)
signal resolver_candidate(candidate: Dictionary)
signal resolver_done(candidates: Array[Dictionary])
signal resolver_cancelled

const ITUNES_SEARCH_URL: String = "https://itunes.apple.com/search"
const DEFAULT_USER_AGENT: String = "iTunes/12.11.3"
const BATCH_INTERVAL_SECONDS: float = 0.35
## Script del resolver chain (preload: evita la dipendenza dall'indicizzazione
## globale dei class_name, che in headless non sempre è aggiornata).
const WebArtistResolverScript := preload("res://core/WebArtistResolver.gd")
const ITUNES_LOOKUP_URL: String = "https://itunes.apple.com/lookup"
## Cache of artist name -> Apple Music artist id (user://itunes_artist_ids.json).
## The Search API does not index some artists (e.g. Prophilax); once a
## pasted link resolves their id, the name works as a plain text query.
## Format: {"artist_name_lower": {"id": int, "canonical_name": "Artist Name", "ts": unix_time}}
const ARTIST_ID_CACHE_PATH := "user://itunes_artist_ids.json"
## Negative cache: queries that failed completely (user://itunes_artist_ids_neg.json).
## Format: {"query_norm": unix_timestamp}
const ARTIST_ID_NEG_CACHE_PATH := "user://itunes_artist_ids_neg.json"
const NEG_CACHE_TTL_SECONDS: int = 86400  # 24 ore
## Similarity threshold for validating candidate canonical name vs query.
const VALIDATION_SIMILARITY_THRESHOLD: float = 0.8

## Store front follows the game language (see SettingsManager.country_code).
func _country() -> String:
	return SettingsManager.country_code()

var is_batch_running: bool = false
var _cancel_requested: bool = false
var _artist_id_cache: Dictionary = {}
var _negative_cache: Dictionary = {}
var _web_resolver: Node

func _ready() -> void:
	_load_artist_id_cache()
	_load_negative_cache()
	# _web_resolver è creato lazy (al primo resolve_artist_via_chain): un nodo
	# figlio creato nel _ready() di un autoload non viene liberato all'exit.

## Crea il resolver al primo uso e collega i suoi segnali una sola volta.
func _ensure_web_resolver() -> void:
	if _web_resolver != null:
		return
	_web_resolver = WebArtistResolverScript.new()
	add_child(_web_resolver)
	# Inoltra segnali del resolver
	_web_resolver.resolver_started.connect(_on_resolver_started)
	_web_resolver.resolver_progress.connect(_on_resolver_progress)
	_web_resolver.resolver_candidate_found.connect(_on_resolver_candidate_found)
	_web_resolver.resolver_completed.connect(_on_resolver_completed)

func _on_resolver_started(source: String) -> void:
	emit_signal("resolver_started", source)

func _on_resolver_progress(source: String, message: String) -> void:
	emit_signal("resolver_progress", source, message)

func _on_resolver_candidate_found(candidate: Dictionary) -> void:
	emit_signal("resolver_candidate", candidate)

func _on_resolver_completed(candidates: Array[Dictionary]) -> void:
	emit_signal("resolver_done", candidates)

## Loads the persisted artist name -> id cache with migration support.
func _load_artist_id_cache() -> void:
	if not FileAccess.file_exists(ARTIST_ID_CACHE_PATH):
		return
	var file: FileAccess = FileAccess.open(ARTIST_ID_CACHE_PATH, FileAccess.READ)
	if file == null:
		return
	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		return
	var raw: Dictionary = json.data
	# Migrazione: vecchi entry erano solo id (int), nuovi sono {id, canonical_name, ts}
	var migrated: Dictionary = {}
	for k in raw:
		var v = raw[k]
		if v is int:
			migrated[k] = {"id": v, "canonical_name": "", "ts": Time.get_unix_time_from_system()}
		elif v is Dictionary and v.has("id"):
			if not v.has("canonical_name"):
				v.canonical_name = ""
			if not v.has("ts"):
				v.ts = Time.get_unix_time_from_system()
			migrated[k] = v
		else:
			migrated[k] = {"id": 0, "canonical_name": "", "ts": Time.get_unix_time_from_system()}
	_artist_id_cache = migrated
	_save_artist_id_cache()  # Salva formato migratato

## Loads negative cache and purges expired entries.
func _load_negative_cache() -> void:
	if not FileAccess.file_exists(ARTIST_ID_NEG_CACHE_PATH):
		return
	var file: FileAccess = FileAccess.open(ARTIST_ID_NEG_CACHE_PATH, FileAccess.READ)
	if file == null:
		return
	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
		var now: int = int(Time.get_unix_time_from_system())
		for k in json.data:
			var ts: int = int(json.data[k])
			if now - ts < NEG_CACHE_TTL_SECONDS:
				_negative_cache[k] = ts
		_save_negative_cache()

## Saves negative cache.
func _save_negative_cache() -> void:
	var file: FileAccess = FileAccess.open(ARTIST_ID_NEG_CACHE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(_negative_cache))

## Checks negative cache for a normalized query.
func _is_negative_cached(query: String) -> bool:
	var norm: String = _normalize_for_cache_key(query)
	var ts: int = _negative_cache.get(norm, 0)
	if ts == 0:
		return false
	var now: int = int(Time.get_unix_time_from_system())
	if now - ts >= NEG_CACHE_TTL_SECONDS:
		_negative_cache.erase(norm)
		_save_negative_cache()
		return false
	return true

## Marks a query as negative-cached.
func _mark_negative_cached(query: String) -> void:
	var norm: String = _normalize_for_cache_key(query)
	_negative_cache[norm] = int(Time.get_unix_time_from_system())
	_save_negative_cache()

## Normalizes query for cache key (lowercase, strip).
static func _normalize_for_cache_key(query: String) -> String:
	return query.to_lower().strip_edges()

## Persists the artist name -> id cache to disk.
func _save_artist_id_cache() -> void:
	var file: FileAccess = FileAccess.open(ARTIST_ID_CACHE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(_artist_id_cache))

## Remembers an artist name -> id pair with canonical name (keys are lowercased).
func _remember_artist_id(artist_name: String, artist_id: int, canonical_name: String = "") -> void:
	var key: String = artist_name.to_lower().strip_edges()
	if key.is_empty() or artist_id <= 0:
		return
	var entry: Dictionary = _artist_id_cache.get(key, {})
	if int(entry.get("id", 0)) == artist_id and entry.get("canonical_name", "") == canonical_name:
		return
	_artist_id_cache[key] = {
		"id": artist_id,
		"canonical_name": canonical_name if not canonical_name.is_empty() else artist_name,
		"ts": Time.get_unix_time_from_system()
	}
	_save_artist_id_cache()
	# Rimuovi da negative cache se c'era
	_negative_cache.erase(key)
	_save_negative_cache()

## Cached artist id for a query text, or 0 when unknown.
func cached_artist_id(query: String) -> int:
	var entry: Dictionary = _artist_id_cache.get(query.to_lower().strip_edges(), {})
	return int(entry.get("id", 0))

## Cached canonical name for a query text, or empty.
func cached_canonical_name(query: String) -> String:
	var entry: Dictionary = _artist_id_cache.get(query.to_lower().strip_edges(), {})
	return str(entry.get("canonical_name", ""))

## Cleans query strings by stripping parenthesized tags like '(Remastered)', '[Live]', 'feat.', etc.
static func clean_string(str_in: String) -> String:
	var s: String = str_in
	var regex_patterns: Array[String] = [
		"(?i)\\((?:feat|with|remaster|version)[^)]*\\)",
		"(?i)\\[[^\\]]*\\]",
		"(?i)\\s-\\sremaster.*",
		"(?i)feat\\..*"
	]
	for pattern in regex_patterns:
		var regex: RegEx = RegEx.new()
		if regex.compile(pattern) == OK:
			s = regex.sub(s, "", true)
	s = s.replace(",", " ")
	var ws_regex: RegEx = RegEx.new()
	if ws_regex.compile("\\s+") == OK:
		s = ws_regex.sub(s, " ", true)
	return s.strip_edges()

## Parses release year from iTunes releaseDate (ISO 8601 string, e.g. "1975-10-31T08:00:00Z").
static func parse_release_year(date_str: String, fallback_year: int = 2000) -> int:
	if date_str.length() >= 4:
		var y: int = date_str.substr(0, 4).to_int()
		if y > 1900 and y < 2100:
			return y
	return fallback_year

## Internal helper to execute an HTTP GET request asynchronously and parse JSON.
func _perform_http_get(url: String, timeout_sec: float = 8.0) -> Dictionary:
	var http: HTTPRequest = HTTPRequest.new()
	http.timeout = timeout_sec
	add_child(http)
	var headers: PackedStringArray = PackedStringArray(["User-Agent: " + DEFAULT_USER_AGENT])
	var err: Error = http.request(url, headers)
	if err != OK:
		http.queue_free()
		return {"result": -1, "status": 0, "json": null}

	var res: Array = await http.request_completed
	var result_code: int = res[0]
	var status_code: int = res[1]
	var body_bytes: PackedByteArray = res[3]
	http.queue_free()

	if result_code != HTTPRequest.RESULT_SUCCESS or status_code != 200:
		return {"result": result_code, "status": status_code, "json": null}

	var json_str: String = body_bytes.get_string_from_utf8()
	var json_data: Variant = JSON.parse_string(json_str)
	return {"result": result_code, "status": status_code, "json": json_data}

## Outcome of `check_preview`: the preview answers, is gone, or could not be asked (offline).
enum PreviewState { ALIVE, DEAD, UNKNOWN }

## Asks whether a preview URL still serves audio, with a HEAD request (nothing is downloaded).
## Apple preview links expire when a release is replaced; a 4xx answer means the card needs a
## fresh link. A network failure is UNKNOWN, never DEAD, so going offline flags nothing.
func check_preview(url: String, timeout_sec: float = 6.0) -> PreviewState:
	if url.is_empty():
		return PreviewState.DEAD
	var http: HTTPRequest = HTTPRequest.new()
	http.timeout = timeout_sec
	add_child(http)
	var headers: PackedStringArray = PackedStringArray(["User-Agent: " + DEFAULT_USER_AGENT])
	if http.request(url, headers, HTTPClient.METHOD_HEAD) != OK:
		http.queue_free()
		return PreviewState.UNKNOWN
	var res: Array = await http.request_completed
	http.queue_free()
	if int(res[0]) != HTTPRequest.RESULT_SUCCESS:
		return PreviewState.UNKNOWN
	var status: int = int(res[1])
	if status >= 200 and status < 400:
		return PreviewState.ALIVE
	return PreviewState.DEAD if status >= 400 and status < 500 else PreviewState.UNKNOWN

## Searches iTunes tracks for a single query string. Returns up to `limit` tracks with previews.
## The iTunes Search API caps `limit` at 200; the default is deliberately
## generous so rare tracks are not cut off by relevance ranking.
func search_tracks(query: String, limit: int = 25) -> Array[Dictionary]:
	var clean_q: String = clean_string(query)
	if clean_q.is_empty():
		return []

	var full_url: String = "%s?term=%s&entity=song&limit=%d&country=%s" % [
		ITUNES_SEARCH_URL,
		clean_q.uri_encode(),
		limit,
		_country()
	]

	var res: Dictionary = await _perform_http_get(full_url)
	var output: Array[Dictionary] = []
	if res.json is Dictionary and res.json.has("results"):
		var raw_list: Array = res.json["results"]
		output = map_results(raw_list)

	# Fallback for artists the Search API misses (e.g. Prophilax): when the
	# query matches a cached artist name, merge their full Lookup catalog.
	var cached_id: int = cached_artist_id(clean_q)
	if cached_id > 0:
		var extra: Array[Dictionary] = await lookup_artist_songs(cached_id, limit)
		for card in extra:
			if not _has_same_url(output, card):
				output.append(card)

	emit_signal("search_completed", output)
	return output


## Smart search: one query, two sources. When the query is exactly an artist name
## (or a cached one), that artist's full Lookup catalog comes first; the Search API
## track matches follow. Matching the artist by exact name is what stops a song
## title from pulling in the wrong artist: "snow" finds Snow, not every "Snow".
## Returns {"tracks": Array[Dictionary], "artist_names": Array[String]}.
func smart_search(query: String, limit: int = 50) -> Dictionary:
	# Typed even when empty: callers assign these straight into typed arrays.
	var output: Array[Dictionary] = []
	var artist_names: Array[String] = []
	var clean_q: String = clean_string(query)
	if clean_q.is_empty() or _is_negative_cached(clean_q):
		return {"tracks": output, "artist_names": artist_names}

	var artist_ids: Array[int] = []
	var cached_id: int = cached_artist_id(clean_q)
	if cached_id > 0:
		artist_ids.append(cached_id)
		artist_names.append(cached_canonical_name(clean_q))
	else:
		var artists: Array[Dictionary] = await search_artists(clean_q, 10)
		for entry in artists:
			var artist_name: String = str(entry.get("artistName", ""))
			if artist_name.to_lower() == clean_q.to_lower():
				artist_ids.append(int(entry.get("artistId", 0)))
				artist_names.append(artist_name)
				break

	var seen_urls: Dictionary = {}
	for artist_id in artist_ids:
		var catalog: Array[Dictionary] = await lookup_artist_songs(artist_id, 200)
		for card in catalog:
			_append_unique(output, seen_urls, card)

	var tracks: Array[Dictionary] = await search_tracks(clean_q, limit)
	for card in tracks:
		_append_unique(output, seen_urls, card)

	# Se zero risultati totali, marca in negative cache
	if output.is_empty() and tracks.is_empty() and artist_ids.is_empty():
		_mark_negative_cached(clean_q)

	return {"tracks": output, "artist_names": artist_names}


## Risolve un artista via catena risolutori (MusicBrainz + web engines) e valida via Lookup API.
## Restituisce il primo candidato validato o {} se nessuno.
## Emette segnali resolver_* per progresso UI.
func resolve_artist_via_chain(query: String) -> Dictionary:
	var clean_q: String = clean_string(query)
	if clean_q.is_empty():
		return {}

	_ensure_web_resolver()
	_cancel_requested = false
	
	# Esegui catena risolutori
	var candidates: Array[Dictionary] = await _web_resolver.resolve_artist_chain(clean_q)
	
	if _cancel_requested:
		emit_signal("resolver_cancelled")
		return {}

	if candidates.is_empty():
		_mark_negative_cached(clean_q)
		return {}

	# Valida ogni candidato via Lookup API
	for candidate in candidates:
		if _cancel_requested:
			emit_signal("resolver_cancelled")
			return {}
		
		var validated: Dictionary = await _validate_candidate_via_lookup(candidate, clean_q)
		if not validated.is_empty():
			# Salvato in cache da _validate_candidate_via_lookup
			return validated

	# Nessun candidato validato
	_mark_negative_cached(clean_q)
	return {}

## Annulla risoluzione in corso.
func cancel_resolver_chain() -> void:
	_cancel_requested = true
	if _web_resolver:
		_web_resolver.cancel()

## Valida un candidato via Lookup API con country IT + fallback US.
## Controlla similarità nome canonico vs query.
func _validate_candidate_via_lookup(candidate: Dictionary, original_query: String) -> Dictionary:
	var id: int = int(candidate.get("id", 0))
	var kind: String = candidate.get("kind", "artist")
	if id <= 0:
		return {}

	# Determina entity per Lookup
	var entity: String = "song"
	var limit: int = 1
	if kind == "artist":
		entity = "song"
		limit = 5  # Abbastanza per ottenere artistName
	elif kind == "album":
		entity = "song"
		limit = 1
	elif kind == "song":
		entity = "song"
		limit = 1

	# Prova country IT poi US
	for country in [_country(), "US"]:
		if _cancel_requested:
			return {}
		
		var full_url: String = "%s?id=%d&entity=%s&limit=%d&country=%s" % [
			ITUNES_LOOKUP_URL, id, entity, limit, country
		]
		var res: Dictionary = await _perform_http_get(full_url)
		
		if res.status != 200 or not (res.json is Dictionary) or not res.json.has("results"):
			continue
		
		var raw_list: Array = res.json["results"]
		if raw_list.is_empty():
			continue
		
		# Estrai nome canonico dal primo risultato
		var first: Dictionary = raw_list[0]
		var canonical_name: String = ""
		match kind:
			"artist":
				canonical_name = str(first.get("artistName", ""))
			"album":
				canonical_name = str(first.get("collectionName", ""))
			"song":
				canonical_name = str(first.get("trackName", ""))
		
		if canonical_name.is_empty():
			continue
		
		# Normalizza e confronta
		var norm_query: String = WebArtistResolverScript.normalize_for_comparison(original_query)
		var norm_canonical: String = WebArtistResolverScript.normalize_for_comparison(canonical_name)
		
		var is_match: bool = false
		if norm_canonical == norm_query:
			is_match = true
		elif norm_canonical.contains(norm_query) or norm_query.contains(norm_canonical):
			is_match = true
		else:
			var sim: float = WebArtistResolverScript.similarity(norm_canonical, norm_query)
			if sim >= VALIDATION_SIMILARITY_THRESHOLD:
				is_match = true
		
		if is_match:
			# Candidato validato! Salva in cache con nome canonico corretto
			_remember_artist_id(original_query, id, canonical_name)
			return {"id": id, "kind": kind, "canonical_name": canonical_name, "validated": true, "country": country}
	
	return {}

static func _append_unique(output: Array[Dictionary], seen_urls: Dictionary, card: Dictionary) -> void:
	var url: String = card.get("url", "")
	if url.is_empty() or seen_urls.has(url):
		return
	seen_urls[url] = true
	output.append(card)


## Maps raw iTunes API result dicts to Card dicts, skipping tracks
## without a 30s preview (the game can only play preview URLs).
## Deduplicates by artist and title (case-insensitive), keeping the earliest release year
## to avoid remixes, compilations, greatest hits published later.
static func map_results(raw_list: Array) -> Array[Dictionary]:
	var by_key: Dictionary = {}
	for raw in raw_list:
		if not (raw is Dictionary):
			continue
		var preview: String = raw.get("previewUrl", "")
		if preview.is_empty():
			continue
		var yr: int = parse_release_year(raw.get("releaseDate", ""), 2000)
		var title: String = raw.get("trackName", "").strip_edges().to_lower()
		var key: String = "%s|%s" % [str(raw.get("artistName", "")).strip_edges().to_lower(), title]
		if title.is_empty():
			continue
		var card: Dictionary = {
			"artist": raw.get("artistName", ""),
			"title": raw.get("trackName", ""),
			"year": yr,
			"url": preview,
			"artUrl": raw.get("artworkUrl100", ""),
			"genre": str(raw.get("primaryGenreName", "")),
			"artistId": int(raw.get("artistId", 0))
		}
		if not by_key.has(key) or yr < by_key[key].year:
			by_key[key] = card
	var output: Array[Dictionary] = []
	for card in by_key.values():
		output.append(card)
	return output


## True when a result with the same preview url is already in the list.
static func _has_same_url(cards: Array[Dictionary], card: Dictionary) -> bool:
	var url: String = card.get("url", "")
	if url.is_empty():
		return false
	for existing in cards:
		if existing.get("url", "") == url:
			return true
	return false


## Resolves artist names to Apple Music artist ids.
## The Search API has NO entity=artist (it rejects the
## parameter), so the name -> artistId resolution goes
## through song results, which carry the artistId of
## every track. Artists whose name contains the query
## rank first: the term also matches song titles, which
## would otherwise surface unrelated artists. The id
## unlocks the artist's full catalog through the Lookup
## API, and every match is remembered in the artist-id
## cache, so the name also works as a plain text query
## in search_tracks from then on.
func search_artists(query: String, limit: int = 10) -> Array[Dictionary]:
	var clean_q: String = clean_string(query)
	if clean_q.is_empty():
		return []

	var full_url: String = "%s?term=%s&entity=song&limit=%d&country=%s" % [
		ITUNES_SEARCH_URL,
		clean_q.uri_encode(),
		min(limit * 5, 200),
		_country()
	]

	var res: Dictionary = await _perform_http_get(full_url)
	if not (res.json is Dictionary) or not res.json.has("results"):
		return []
	var raw_list: Array = res.json["results"]
	var name_matches: Array[Dictionary] = []
	var other_matches: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	var needle: String = clean_q.to_lower()
	for raw in raw_list:
		if not (raw is Dictionary):
			continue
		var artist_id: int = int(raw.get("artistId", 0))
		var artist_name: String = str(raw.get("artistName", ""))
		if artist_id <= 0 or artist_name.is_empty() or seen_ids.has(artist_id):
			continue
		seen_ids[artist_id] = true
		# Remember name -> id: the artist catalog becomes
		# reachable as a plain text query after resolution.
		_remember_artist_id(artist_name, artist_id)
		var entry: Dictionary = {
			"artistId": artist_id,
			"artistName": artist_name,
			"primaryGenre": str(raw.get("primaryGenreName", "")),
			"artUrl": str(raw.get("artworkUrl100", ""))
		}
		if artist_name.to_lower().contains(needle):
			name_matches.append(entry)
		else:
			other_matches.append(entry)

	var output: Array[Dictionary] = []
	for entry in name_matches:
		output.append(entry)
		if output.size() >= limit:
			return output
	for entry in other_matches:
		output.append(entry)
		if output.size() >= limit:
			return output
	return output


## Extracts an Apple Music / iTunes item from a pasted URL (or a bare
## numeric artist id). Returns {"kind": "artist"|"album"|"song", "id": int}
## or {} when the text is not a link.
## Why this exists: some artists are on Apple Music but are NOT indexed
## by the Search API (e.g. Prophilax, artist id 1354580618: the Search
## API returns 0 results for them, the Lookup API returns all 85 songs).
## Pasting a link is the only way to import those tracks.
func parse_apple_music_link(text: String) -> Dictionary:
	var s: String = text.strip_edges()
	if s.is_empty():
		return {}

	# Album links often carry the track id as "?i=<trackId>".
	var qi: RegEx = RegEx.new()
	if qi.compile(r"(?i)[?&]i=(\d+)") == OK:
		var qm: RegExMatch = qi.search(s)
		if qm and ("/album/" in s or "/collection/" in s):
			return {"kind": "song", "id": int(qm.get_string(1))}

	var regex: RegEx = RegEx.new()
	if regex.compile(r"(?i)(?:music|itunes)\.apple\.com/(?:[^/]+/)?(artist|album|song)/[^/?#]*?/(\d+)") == OK:
		var m: RegExMatch = regex.search(s)
		if m:
			return {"kind": m.get_string(1).to_lower(), "id": int(m.get_string(2))}

	# A bare numeric id is treated as an artist id, but only when long
	# enough to not be a year or another plain number.
	if s.is_valid_int() and s.length() >= 6 and s.to_int() > 0:
		return {"kind": "artist", "id": s.to_int()}
	return {}


## Resolves a track using artist and title with multi-step fallback strategies and retries.
func resolve_single_track(artist: String, title: String, explicit_year: int = -1) -> Dictionary:
	var clean_a: String = clean_string(artist)
	var clean_t: String = clean_string(title)
	var first_word_a: String = clean_a.split(" ")[0] if not clean_a.is_empty() else ""

	var queries: Array[String] = [
		"%s %s" % [artist, title],
		"%s %s" % [clean_a, clean_t],
		"%s %s" % [clean_t, first_word_a]
	]

	for q in queries:
		var q_trimmed: String = q.strip_edges()
		if q_trimmed.is_empty():
			continue

		var full_url: String = "%s?term=%s&entity=song&limit=25&country=%s" % [
			ITUNES_SEARCH_URL,
			q_trimmed.uri_encode(),
			_country()
		]

		for attempt in range(3):
			var res: Dictionary = await _perform_http_get(full_url)
			if res.status == 429 or res.status == 403:
				var cooldown: float = float(attempt + 1) * 1.5
				await get_tree().create_timer(cooldown).timeout
				continue

			if res.status != 200:
				break

			if res.json is Dictionary and res.json.has("results"):
				var raw_list: Array = res.json["results"]
				for raw in raw_list:
					if not (raw is Dictionary):
						continue
					var preview: String = raw.get("previewUrl", "")
					if not preview.is_empty():
						var yr: int = explicit_year
						if yr <= 0:
							yr = parse_release_year(raw.get("releaseDate", ""), 2000)
						return {
							"artist": raw.get("artistName", artist),
							"title": raw.get("trackName", title),
							"year": yr,
							"url": preview,
							"artUrl": raw.get("artworkUrl100", ""),
							"genre": str(raw.get("primaryGenreName", ""))
						}
			break

		await get_tree().create_timer(0.25).timeout

	return {}


## Resolves a parsed Apple Music link to Card dicts via the Lookup API.
func lookup_link(link: Dictionary) -> Array[Dictionary]:
	var id: int = int(link.get("id", 0))
	if id <= 0:
		return []
	match link.get("kind", ""):
		"artist":
			return await lookup_artist_songs(id)
		"album":
			return await lookup_album_songs(id)
		"song":
			var single: Dictionary = await lookup_song(id)
			return [single] if not single.is_empty() else []
	return []


## Every song by an artist id (Lookup API). The Search API misses some
## artists entirely — the Lookup API is the fallback that finds them.
func lookup_artist_songs(artist_id: int, limit: int = 200) -> Array[Dictionary]:
	return await _lookup_items(artist_id, "song", limit)


## Every track of an album/collection id (Lookup API).
func lookup_album_songs(collection_id: int) -> Array[Dictionary]:
	return await _lookup_items(collection_id, "song", 200)


## A single track id (Lookup API).
func lookup_song(track_id: int) -> Dictionary:
	var items: Array[Dictionary] = await _lookup_items(track_id, "song", 1)
	return items[0] if not items.is_empty() else {}


## Shared Lookup API request: /lookup?id=<id>&entity=<entity>&limit=<n>&country=<cc>.
func _lookup_items(id: int, entity: String, limit: int) -> Array[Dictionary]:
	var full_url: String = "%s?id=%d&entity=%s&limit=%d&country=%s" % [
		ITUNES_LOOKUP_URL, id, entity, limit, _country()
	]
	var res: Dictionary = await _perform_http_get(full_url)
	if not (res.json is Dictionary) or not res.json.has("results"):
		return []
	var raw_list: Array = res.json["results"]
	# Remember artist names -> ids: a name only becomes searchable as a
	# text query after its id is known once (the Search API misses some
	# artists, so a pasted link is the discovery path).
	for raw in raw_list:
		if raw is Dictionary:
			_remember_artist_id(str(raw.get("artistName", "")), int(raw.get("artistId", 0)))
	return map_results(raw_list)


## Cancels an ongoing batch import.
func cancel_batch() -> void:
	if is_batch_running:
		_cancel_requested = true

## Batch resolves a multiline text containing lines in "Artist - Title" or "Artist - Title - Year" format.
func batch_resolve_text_list(raw_text: String) -> void:
	if is_batch_running:
		return

	is_batch_running = true
	_cancel_requested = false

	var raw_lines: PackedStringArray = raw_text.split("\n")
	var valid_lines: Array[String] = []
	for l in raw_lines:
		var trimmed: String = l.strip_edges()
		if not trimmed.is_empty() and not trimmed.begins_with("#"):
			valid_lines.append(trimmed)

	var total: int = valid_lines.size()
	var success_count: int = 0
	var fail_count: int = 0
	var failed_items: Array[String] = []

	for i in range(total):
		if _cancel_requested:
			is_batch_running = false
			_cancel_requested = false
			emit_signal("batch_cancelled")
			return

		var line: String = valid_lines[i]
		var parsed: Dictionary = TrackLineParser.parse(line)
		if parsed.is_empty():
			fail_count += 1
			failed_items.append(line)
			emit_signal("track_failed", line, i + 1, total)
			continue

		var artist: String = parsed.artist
		var title: String = parsed.title
		var explicit_year: int = parsed.year

		var display_label: String = "%s - %s" % [artist, title]
		emit_signal("batch_progress", i + 1, total, display_label)

		var match_dict: Dictionary = await resolve_single_track(artist, title, explicit_year)
		if not match_dict.is_empty():
			success_count += 1
			emit_signal("track_resolved", match_dict, i + 1, total)
		else:
			fail_count += 1
			failed_items.append(line)
			emit_signal("track_failed", line, i + 1, total)

		await get_tree().create_timer(BATCH_INTERVAL_SECONDS).timeout

	is_batch_running = false
	_cancel_requested = false
	emit_signal("batch_completed", success_count, fail_count, failed_items)


## Export cache as JSON string (for sharing between users).
func export_cache() -> String:
	var export: Dictionary = {
		"artist_cache": _artist_id_cache,
		"negative_cache": _negative_cache,
		"version": 1,
		"exported_at": Time.get_unix_time_from_system()
	}
	return JSON.stringify(export)

## Import cache from JSON string.
func import_cache(json_str: String) -> bool:
	var json: JSON = JSON.new()
	if json.parse(json_str) != OK or not json.data is Dictionary:
		return false
	var data: Dictionary = json.data
	if data.has("artist_cache") and data["artist_cache"] is Dictionary:
		for k in data["artist_cache"]:
			var v = data["artist_cache"][k]
			if v is Dictionary and v.has("id"):
				_artist_id_cache[k] = v
		_save_artist_id_cache()
	if data.has("negative_cache") and data["negative_cache"] is Dictionary:
		var now: int = int(Time.get_unix_time_from_system())
		for k in data["negative_cache"]:
			var ts: int = int(data["negative_cache"][k])
			if now - ts < NEG_CACHE_TTL_SECONDS:
				_negative_cache[k] = ts
		_save_negative_cache()
	return true
