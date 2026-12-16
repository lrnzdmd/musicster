extends Node

## Asynchronous texture cache for card album artwork with persistent disk caching.
## Supports in-memory Texture2D cache, disk caching in user://art_cache/,
## and graceful offline fallback.

const CACHE_DIR: String = "user://art_cache"
## Covers read from the tags of the player's own MP3s, or fetched for them from the Cover Art Archive
## (`LocalMusicLibrary.with_fetched_cover`): "localart://<md5 of the image>". They live only in the
## disk cache, so a cleared cache drops them until the folder is scanned (or its years checked) again.
const LOCAL_ART_SCHEME: String = "localart://"

var _memory_cache: Dictionary = {} # url -> Texture2D
var _pending_callbacks: Dictionary = {} # url -> Array[Callable]
var _active_requests: Dictionary = {} # url -> HTTPRequest

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _ensure_cache_dir()

func _ensure_cache_dir() -> void:
    if not DirAccess.dir_exists_absolute(CACHE_DIR):
        DirAccess.make_dir_recursive_absolute(CACHE_DIR)

func _upgrade_art_url(url: String) -> String:
    if url.contains("mzstatic.com/") and url.contains("/100x100bb."):
        return url.replace("/100x100bb.", "/300x300bb.")
    return url

func _url_to_path(url: String) -> String:
    var hash_str = _upgrade_art_url(url).md5_text()
    return CACHE_DIR.path_join(hash_str + ".dat")

## Checks if the artwork is already loaded into memory.
func has_art(url: String) -> bool:
    return _memory_cache.has(_upgrade_art_url(url))

## Returns the cached Texture2D if available in memory, otherwise null.
func get_cached_art(url: String) -> Texture2D:
    return _memory_cache.get(_upgrade_art_url(url), null)

## Checks if the artwork file exists on disk cache.
func is_cached_on_disk(url: String) -> bool:
    if url.is_empty():
        return false
    return FileAccess.file_exists(_url_to_path(url))

## Keeps the image bytes of a cover read from a file's tags in the disk cache and returns the
## url that loads it. "" when the bytes are not an image the cache can read.
func store_local_art(bytes: PackedByteArray) -> String:
    if _bytes_to_texture(bytes) == null:
        return ""
    var hashing: HashingContext = HashingContext.new()
    hashing.start(HashingContext.HASH_MD5)
    hashing.update(bytes)
    var url: String = LOCAL_ART_SCHEME + hashing.finish().hex_encode()
    var disk_path: String = _url_to_path(url)
    if not FileAccess.file_exists(disk_path):
        _ensure_cache_dir()
        var f: FileAccess = FileAccess.open(disk_path, FileAccess.WRITE)
        if f == null:
            return ""
        f.store_buffer(bytes)
        f.close()
    return url

## The image bytes of a cover kept by `store_local_art`, for `TrackRelay` to send to the peers
## of a match; empty when it is not on disk.
func local_art_bytes(url: String) -> PackedByteArray:
    if not url.begins_with(LOCAL_ART_SCHEME):
        return PackedByteArray()
    return FileAccess.get_file_as_bytes(_url_to_path(url))

## Drops the in-memory textures whose url starts with `prefix` (the relayed covers of a match
## that ended: their tokens never come back).
func forget_prefix(prefix: String) -> void:
    for url: String in _memory_cache.keys():
        if url.begins_with(prefix):
            _memory_cache.erase(url)

## Asynchronously loads artwork for a given URL.
## Calls callback(texture: Texture2D) when done (or null on failure/offline).
func load_art_async(url: String, callback: Callable) -> void:
    url = _upgrade_art_url(url)
    if url.is_empty():
        if callback.is_valid():
            callback.call(null)
        return

    # 1. In-memory cache hit
    if _memory_cache.has(url):
        if callback.is_valid():
            callback.call(_memory_cache[url])
        return

    # 2. Local resource (res:// or user://)
    if url.begins_with("res://") or url.begins_with("user://"):
        if ResourceLoader.exists(url):
            var tex = load(url) as Texture2D
            if tex:
                _memory_cache[url] = tex
                if callback.is_valid():
                    callback.call(tex)
                return
        if callback.is_valid():
            callback.call(null)
        return

    # 3. A cover relayed by the match host (docs/LOCAL_MUSIC_PLAN.md, Phase 3). Memory only: its
    # token is valid for one match, so a copy on disk could never be found again.
    if TrackRelay.is_relay_url(url):
        _load_relayed(url, callback)
        return

    # 4. Disk cache hit
    var disk_path = _url_to_path(url)
    if FileAccess.file_exists(disk_path):
        var bytes = FileAccess.get_file_as_bytes(disk_path)
        if bytes.size() > 0:
            var tex = _bytes_to_texture(bytes)
            if tex:
                _memory_cache[url] = tex
                if callback.is_valid():
                    callback.call(tex)
                return

    # 5. In headless mode (automated tests), skip real network requests; a local cover that is
    # not on disk has nowhere else to come from.
    if DisplayServer.get_name() == "headless" or url.begins_with(LOCAL_ART_SCHEME):
        if callback.is_valid():
            callback.call(null)
        return

    # 6. Remote network download
    if not _pending_callbacks.has(url):
        _pending_callbacks[url] = []
    _pending_callbacks[url].append(callback)

    if _active_requests.has(url):
        # Already fetching this URL, callback is queued
        return

    _start_download(url, disk_path)

## A relayed cover: asked once however many cards show it, then shared like a download.
func _load_relayed(url: String, callback: Callable) -> void:
    if not _pending_callbacks.has(url):
        _pending_callbacks[url] = []
    _pending_callbacks[url].append(callback)
    if _pending_callbacks[url].size() > 1:
        return
    var tex: Texture2D = _bytes_to_texture(await TrackRelay.fetch(url))
    if tex:
        _memory_cache[url] = tex
    _dispatch_callbacks(url, tex)

func _start_download(url: String, disk_path: String) -> void:
    var http = HTTPRequest.new()
    http.timeout = 8.0
    add_child(http)
    _active_requests[url] = http

    http.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray):
        _on_request_completed(url, disk_path, http, result, response_code, body)
    )

    var err = http.request(url)
    if err != OK:
        _dispatch_callbacks(url, null)
        _cleanup_http(url, http)

func _on_request_completed(url: String, disk_path: String, http: HTTPRequest, result: int, response_code: int, body: PackedByteArray) -> void:
    var final_tex: Texture2D = null

    if result == HTTPRequest.RESULT_SUCCESS and response_code == 200 and body.size() > 0:
        final_tex = _bytes_to_texture(body)
        if final_tex:
            _memory_cache[url] = final_tex
            # Save to persistent disk cache
            var f = FileAccess.open(disk_path, FileAccess.WRITE)
            if f:
                f.store_buffer(body)
                f.close()

    _dispatch_callbacks(url, final_tex)
    _cleanup_http(url, http)

func _bytes_to_texture(bytes: PackedByteArray) -> Texture2D:
    if bytes.size() < 4:
        return null
    var img = Image.new()
    var err = FAILED
    if bytes[0] == 0xFF and bytes[1] == 0xD8:
        err = img.load_jpg_from_buffer(bytes)
    elif bytes[0] == 0x89 and bytes[1] == 0x50 and bytes[2] == 0x4E and bytes[3] == 0x47:
        err = img.load_png_from_buffer(bytes)
    elif bytes.size() >= 12 and bytes[0] == 0x52 and bytes[1] == 0x49 and bytes[2] == 0x46 and bytes[3] == 0x46:
        err = img.load_webp_from_buffer(bytes)
    else:
        err = img.load_jpg_from_buffer(bytes)
        if err != OK:
            err = img.load_png_from_buffer(bytes)

    if err == OK and not img.is_empty():
        return ImageTexture.create_from_image(img)
    return null

func _dispatch_callbacks(url: String, tex: Texture2D) -> void:
    if _pending_callbacks.has(url):
        var cbs = _pending_callbacks[url]
        _pending_callbacks.erase(url)
        for cb in cbs:
            if cb.is_valid():
                cb.call(tex)

func _cleanup_http(url: String, http: HTTPRequest) -> void:
    _active_requests.erase(url)
    if is_instance_valid(http):
        http.queue_free()

## Clears in-memory textures.
func clear_memory_cache() -> void:
    _memory_cache.clear()

## Clears persistent cache files on disk.
func clear_disk_cache() -> void:
    clear_memory_cache()
    if DirAccess.dir_exists_absolute(CACHE_DIR):
        var dir = DirAccess.open(CACHE_DIR)
        if dir:
            dir.list_dir_begin()
            var file_name = dir.get_next()
            while file_name != "":
                if not dir.current_is_dir():
                    dir.remove(file_name)
                file_name = dir.get_next()
