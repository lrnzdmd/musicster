class_name AudioTagReader
extends RefCounted

## Reads the tags of an MP3 file: ID3v2.2/2.3/2.4 at the head and ID3v1 at the tail
## (docs/LOCAL_MUSIC_PLAN.md, Phase 1). Pure: it takes bytes, never opens a file, so the
## folder scan runs it on a thread and the tests feed it synthetic tags.
##
## `read(head, tail)` returns every field, empty when the file does not carry it:
## {"title", "artist", "year", "original_year", "isrc", "cover", "cover_mime"}.
## ID3v1 only fills what ID3v2 left empty.

const ID3V1_SIZE: int = 128
const ID3V2_HEADER_SIZE: int = 10
## The APIC picture type of the front cover; any other picture is used only when there is none.
const PICTURE_FRONT_COVER: int = 3

## Text encodings of an ID3v2 text field (its first byte).
enum Encoding { LATIN1, UTF16_BOM, UTF16_BE, UTF8 }

## ID3v2.2 three-letter frame ids, as their ID3v2.3 names.
const V22_FRAMES: Dictionary = {
	"TT2": "TIT2", "TP1": "TPE1", "TYE": "TYER", "TOR": "TORY", "TRC": "TSRC", "PIC": "APIC",
}

static var _year_regex: RegEx = RegEx.create_from_string("(1[89]\\d\\d|20\\d\\d)")


static func read(head: PackedByteArray, tail: PackedByteArray = PackedByteArray()) -> Dictionary:
	var tags: Dictionary = {
		"title": "", "artist": "", "year": 0, "original_year": 0, "isrc": "",
		"cover": PackedByteArray(), "cover_mime": "",
	}
	_read_id3v2(head, tags)
	_read_id3v1(tail, tags)
	return tags


## Total bytes of the ID3v2 tag at `offset` (header, body and footer), or 0 when none starts there.
static func id3v2_size(bytes: PackedByteArray, offset: int = 0) -> int:
	if bytes.size() < offset + ID3V2_HEADER_SIZE:
		return 0
	if bytes[offset] != 0x49 or bytes[offset + 1] != 0x44 or bytes[offset + 2] != 0x33:
		return 0
	var footer: int = ID3V2_HEADER_SIZE if (bytes[offset + 5] & 0x10) != 0 else 0
	return ID3V2_HEADER_SIZE + synchsafe(bytes, offset + 6) + footer


## A 28-bit "synchsafe" integer: four bytes of seven bits each, big-endian.
static func synchsafe(bytes: PackedByteArray, at: int) -> int:
	return ((bytes[at] & 0x7F) << 21) | ((bytes[at + 1] & 0x7F) << 14) | ((bytes[at + 2] & 0x7F) << 7) | (bytes[at + 3] & 0x7F)


static func be32(bytes: PackedByteArray, at: int) -> int:
	return (bytes[at] << 24) | (bytes[at + 1] << 16) | (bytes[at + 2] << 8) | bytes[at + 3]


static func _be24(bytes: PackedByteArray, at: int) -> int:
	return (bytes[at] << 16) | (bytes[at + 1] << 8) | bytes[at + 2]


static func _read_id3v2(head: PackedByteArray, tags: Dictionary) -> void:
	var total: int = id3v2_size(head)
	if total == 0:
		return
	var major: int = head[3]
	var flags: int = head[5]
	if major < 2 or major > 4:
		return
	var body: PackedByteArray = head.slice(ID3V2_HEADER_SIZE, mini(total, head.size()))
	# Unsynchronisation of the whole tag (v2.2/2.3); v2.4 marks it per frame instead.
	if (flags & 0x80) != 0 and major < 4:
		body = _undo_unsync(body)
	var pos: int = 0
	if (flags & 0x40) != 0:
		if major == 2:
			return # v2.2 used this bit for compression, which nobody implements.
		if body.size() < 4:
			return
		pos = (be32(body, 0) + 4) if major == 3 else synchsafe(body, 0)

	var id_len: int = 3 if major == 2 else 4
	var header_len: int = 6 if major == 2 else 10
	while pos + header_len <= body.size():
		if body[pos] == 0:
			break # padding
		var id: String = body.slice(pos, pos + id_len).get_string_from_ascii()
		var size: int
		if major == 2:
			size = _be24(body, pos + 3)
		elif major == 3:
			size = be32(body, pos + 4)
		else:
			size = synchsafe(body, pos + 4)
		var start: int = pos + header_len
		if size <= 0 or start + size > body.size():
			break
		var data: PackedByteArray = body.slice(start, start + size)
		pos = start + size
		if major == 2:
			id = V22_FRAMES.get(id, "")
		else:
			data = _frame_payload(data, major, body[start - 1])
		if not id.is_empty() and not data.is_empty():
			_apply_frame(id, data, major, tags)


## The payload of a v2.3/2.4 frame after its format flags, or empty when it cannot be read
## (compressed or encrypted).
static func _frame_payload(data: PackedByteArray, major: int, format_flags: int) -> PackedByteArray:
	if major == 3:
		if (format_flags & 0xC0) != 0:
			return PackedByteArray()
		return data.slice(1) if (format_flags & 0x20) != 0 else data
	if (format_flags & 0x0C) != 0:
		return PackedByteArray()
	var out: PackedByteArray = data
	if (format_flags & 0x02) != 0:
		out = _undo_unsync(out)
	if (format_flags & 0x01) != 0:
		out = out.slice(4) # data length indicator
	return out


static func _apply_frame(id: String, data: PackedByteArray, major: int, tags: Dictionary) -> void:
	match id:
		"TIT2":
			tags.title = _text(data)
		"TPE1":
			tags.artist = _text(data)
		"TDRC", "TYER":
			if int(tags.year) == 0:
				tags.year = parse_year(_text(data))
		"TDOR", "TORY":
			tags.original_year = parse_year(_text(data))
		"TSRC":
			tags.isrc = _text(data).to_upper()
		"APIC":
			_apply_picture(data, major, tags)


## The first year (1800-2099) in a date tag ("1987", "1987-05-12", "05/1987"), or 0.
static func parse_year(text: String) -> int:
	var m: RegExMatch = _year_regex.search(text)
	return m.get_string().to_int() if m != null else 0


## APIC (v2.3/2.4): encoding, MIME type, picture type, description, image. PIC (v2.2) has a
## three-letter image format in place of the MIME type.
static func _apply_picture(data: PackedByteArray, major: int, tags: Dictionary) -> void:
	if data.size() < 4:
		return
	var encoding: int = data[0]
	var pos: int = 1
	var mime: String
	if major == 2:
		mime = "image/" + data.slice(1, 4).get_string_from_ascii().to_lower().replace("jpg", "jpeg")
		pos = 4
	else:
		var mime_end: int = data.find(0, 1)
		if mime_end < 0:
			return
		mime = data.slice(1, mime_end).get_string_from_ascii().to_lower()
		pos = mime_end + 1
	if pos >= data.size():
		return
	var picture_type: int = data[pos]
	var description_end: int = _terminator(data, pos + 1, encoding)
	var image_start: int = description_end + (2 if _is_utf16(encoding) else 1)
	if image_start >= data.size():
		return
	var has_cover: bool = not (tags.cover as PackedByteArray).is_empty()
	if has_cover and picture_type != PICTURE_FRONT_COVER:
		return
	tags.cover = data.slice(image_start)
	tags.cover_mime = mime


static func _read_id3v1(tail: PackedByteArray, tags: Dictionary) -> void:
	if tail.size() < ID3V1_SIZE:
		return
	var at: int = tail.size() - ID3V1_SIZE
	if tail[at] != 0x54 or tail[at + 1] != 0x41 or tail[at + 2] != 0x47:
		return
	if str(tags.title).is_empty():
		tags.title = _latin1(tail.slice(at + 3, at + 33)).strip_edges()
	if str(tags.artist).is_empty():
		tags.artist = _latin1(tail.slice(at + 33, at + 63)).strip_edges()
	if int(tags.year) == 0:
		tags.year = parse_year(_latin1(tail.slice(at + 93, at + 97)))


## The first value of a text frame: its encoding byte, then text up to the first terminator
## (ID3v2.4 separates several values with terminators).
static func _text(data: PackedByteArray) -> String:
	var encoding: int = data[0]
	var end: int = _terminator(data, 1, encoding)
	return decode(data.slice(1, end), encoding).strip_edges()


## Index of the string terminator from `start` (one zero byte, or an aligned zero pair in
## UTF-16), or the end of `data` when there is none.
static func _terminator(data: PackedByteArray, start: int, encoding: int) -> int:
	if not _is_utf16(encoding):
		var at: int = data.find(0, start)
		return at if at >= 0 else data.size()
	var i: int = start
	while i + 1 < data.size():
		if data[i] == 0 and data[i + 1] == 0:
			return i
		i += 2
	return data.size()


static func _is_utf16(encoding: int) -> bool:
	return encoding == Encoding.UTF16_BOM or encoding == Encoding.UTF16_BE


static func decode(bytes: PackedByteArray, encoding: int) -> String:
	match encoding:
		Encoding.UTF8:
			return bytes.get_string_from_utf8()
		Encoding.UTF16_BOM, Encoding.UTF16_BE:
			var big_endian: bool = encoding == Encoding.UTF16_BE
			var start: int = 0
			if bytes.size() >= 2 and bytes[0] == 0xFE and bytes[1] == 0xFF:
				big_endian = true
				start = 2
			elif bytes.size() >= 2 and bytes[0] == 0xFF and bytes[1] == 0xFE:
				big_endian = false
				start = 2
			var little: PackedByteArray = bytes.slice(start)
			if big_endian:
				for i in range(0, little.size() - 1, 2):
					var hi: int = little[i]
					little[i] = little[i + 1]
					little[i + 1] = hi
			return little.get_string_from_utf16()
		_:
			return _latin1(bytes)


## ISO-8859-1: every byte is the code point of the same number. Stops at the first zero.
static func _latin1(bytes: PackedByteArray) -> String:
	var out: String = ""
	for b: int in bytes:
		if b == 0:
			break
		out += String.chr(b)
	return out


## Reverses ID3 unsynchronisation: every 0xFF 0x00 pair becomes 0xFF.
static func _undo_unsync(bytes: PackedByteArray) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(bytes.size())
	var n: int = 0
	var i: int = 0
	while i < bytes.size():
		out[n] = bytes[i]
		n += 1
		if bytes[i] == 0xFF and i + 1 < bytes.size() and bytes[i + 1] == 0x00:
			i += 1
		i += 1
	out.resize(n)
	return out
