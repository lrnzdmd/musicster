class_name Mp3File
extends RefCounted

## The audio frames of an MP3 (MPEG-1/2/2.5 Layer III): where they start and end, how long the
## song lasts and, after a full `parse`, where every frame begins so Phase 3 can cut a clip on
## frame boundaries without re-encoding (docs/LOCAL_MUSIC_PLAN.md). Pure: bytes in, numbers out.
##
## Two entry points:
## - `probe(head, file_size, tail)`: what the folder scan can afford, only the start and the end
##   of the file. The duration is exact when the file has a Xing/Info or VBRI header and a
##   constant-bitrate estimate otherwise.
## - `parse(bytes)`: the whole file. Walks every frame, so the duration is exact and
##   `frame_offsets` is filled.

const APE_FOOTER_SIZE: int = 32
## Bytes searched for the first frame after the ID3v2 tag before the file is declared not an MP3.
const MAX_SYNC_SEARCH: int = 64 * 1024

## Layer III bitrates in kbit/s by bitrate index: MPEG-1, then MPEG-2 and 2.5.
const BITRATES_V1: Array[int] = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]
const BITRATES_V2: Array[int] = [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160]
const SAMPLE_RATES_V1: Array[int] = [44100, 48000, 32000]

## The file has a readable MPEG audio stream.
var valid: bool = false
## Byte of the first audio frame (after any ID3v2 tag and the Xing/Info frame).
var audio_start: int = 0
## One past the last audio byte (before ID3v1 and APE tags).
var audio_end: int = 0
var sample_rate: int = 0
var channels: int = 0
var samples_per_frame: int = 0
var duration_ms: int = 0
## Byte of the Xing/Info/VBRI frame, or -1. It carries no audio and the encoder's name, so a
## clip never includes it.
var info_frame_offset: int = -1
## Start of every audio frame, after `parse` only (empty after `probe`).
var frame_offsets: PackedInt64Array = PackedInt64Array()


## Reads the file's layout from its first bytes (`head`), its size and its last bytes (`tail`).
static func probe(head: PackedByteArray, file_size: int, tail: PackedByteArray = PackedByteArray()) -> Mp3File:
	var mp3: Mp3File = Mp3File.new()
	mp3.audio_end = file_size - trailer_size(tail)
	var first: int = _first_frame(head)
	if first < 0:
		return mp3
	var header: Dictionary = frame_header(head, first)
	mp3.sample_rate = header.sample_rate
	mp3.channels = header.channels
	mp3.samples_per_frame = header.samples_per_frame
	mp3.audio_start = first
	var vbr_frames: int = _vbr_frame_count(head, first, header)
	if vbr_frames >= 0:
		mp3.info_frame_offset = first
		mp3.audio_start = first + int(header.length)
	if vbr_frames > 0:
		mp3.duration_ms = vbr_frames * mp3.samples_per_frame * 1000 / mp3.sample_rate
	else:
		# bits / (kbit/s) = milliseconds
		mp3.duration_ms = maxi(0, mp3.audio_end - mp3.audio_start) * 8 / int(header.bitrate)
	mp3.valid = mp3.audio_end > mp3.audio_start
	return mp3


## Reads the whole file: every frame is walked and indexed.
static func parse(bytes: PackedByteArray) -> Mp3File:
	var mp3: Mp3File = probe(bytes, bytes.size(), bytes.slice(maxi(0, bytes.size() - 64 * 1024)))
	if not mp3.valid:
		return mp3
	var offsets: PackedInt64Array = PackedInt64Array()
	var pos: int = mp3.audio_start
	while pos + 4 <= mp3.audio_end:
		var header: Dictionary = frame_header(bytes, pos)
		if header.is_empty() or pos + int(header.length) > mp3.audio_end:
			# A damaged stretch: look for the next frame that is followed by another one.
			var next: int = _resync(bytes, pos + 1, mp3.audio_end)
			if next < 0:
				break
			pos = next
			continue
		offsets.append(pos)
		pos += int(header.length)
	mp3.frame_offsets = offsets
	mp3.valid = not offsets.is_empty()
	if mp3.valid:
		mp3.duration_ms = offsets.size() * mp3.samples_per_frame * 1000 / mp3.sample_rate
	return mp3


## The audio of `start_ms`..`start_ms + length_ms` of a parsed file (`parse(bytes)` gave `mp3`),
## cut on frame boundaries without re-encoding: the frames only, copied one by one, so no tag,
## no Xing/Info frame and no junk between frames is in it. Empty when nothing is left.
static func cut(bytes: PackedByteArray, mp3: Mp3File, start_ms: int, length_ms: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	var count: int = mp3.frame_offsets.size()
	if count == 0 or mp3.sample_rate <= 0 or mp3.samples_per_frame <= 0:
		return out
	var frame_ms: float = float(mp3.samples_per_frame) * 1000.0 / float(mp3.sample_rate)
	var first: int = clampi(floori(float(start_ms) / frame_ms), 0, count)
	var last: int = clampi(first + ceili(float(length_ms) / frame_ms), first, count)
	for i in range(first, last):
		var at: int = mp3.frame_offsets[i]
		out.append_array(bytes.slice(at, at + int(frame_header(bytes, at).length)))
	return out


## The fields of the Layer III frame header at `at`, or {} when there is none:
## {"length", "bitrate", "sample_rate", "channels", "samples_per_frame", "mpeg1"}.
static func frame_header(bytes: PackedByteArray, at: int) -> Dictionary:
	if at < 0 or at + 4 > bytes.size():
		return {}
	var b1: int = bytes[at + 1]
	var b2: int = bytes[at + 2]
	if bytes[at] != 0xFF or (b1 & 0xE0) != 0xE0:
		return {}
	var version: int = (b1 >> 3) & 0x03 # 0 = MPEG-2.5, 1 = reserved, 2 = MPEG-2, 3 = MPEG-1
	var layer: int = (b1 >> 1) & 0x03 # 1 = Layer III
	var bitrate_index: int = (b2 >> 4) & 0x0F
	var rate_index: int = (b2 >> 2) & 0x03
	if version == 1 or layer != 1 or bitrate_index == 0 or bitrate_index == 15 or rate_index == 3:
		return {}
	var mpeg1: bool = version == 3
	var bitrate: int = (BITRATES_V1 if mpeg1 else BITRATES_V2)[bitrate_index]
	var sample_rate: int = SAMPLE_RATES_V1[rate_index] >> (0 if mpeg1 else (1 if version == 2 else 2))
	var padding: int = (b2 >> 1) & 0x01
	var length: int = (144000 if mpeg1 else 72000) * bitrate / sample_rate + padding
	return {
		"length": length, "bitrate": bitrate, "sample_rate": sample_rate,
		"channels": 1 if ((bytes[at + 3] >> 6) & 0x03) == 3 else 2,
		"samples_per_frame": 1152 if mpeg1 else 576, "mpeg1": mpeg1,
	}


## Bytes of tags at the end of the file: ID3v1 (128 bytes) and an APEv2 tag before it.
static func trailer_size(tail: PackedByteArray) -> int:
	var size: int = 0
	var n: int = tail.size()
	if n >= AudioTagReader.ID3V1_SIZE and tail.slice(n - AudioTagReader.ID3V1_SIZE, n - AudioTagReader.ID3V1_SIZE + 3).get_string_from_ascii() == "TAG":
		size = AudioTagReader.ID3V1_SIZE
	var footer: int = n - size - APE_FOOTER_SIZE
	if footer >= 0 and tail.slice(footer, footer + 8).get_string_from_ascii() == "APETAGEX":
		var ape_size: int = tail.decode_u32(footer + 12)
		var has_header: bool = (tail.decode_u32(footer + 20) & 0x80000000) != 0
		size += ape_size + (APE_FOOTER_SIZE if has_header else 0)
	return size


## Byte of the first frame: after every ID3v2 tag (some files stack two), the first sync that is
## followed by a second valid frame. -1 when there is none.
static func _first_frame(bytes: PackedByteArray) -> int:
	var pos: int = 0
	var tag: int = AudioTagReader.id3v2_size(bytes, pos)
	while tag > 0:
		pos += tag
		tag = AudioTagReader.id3v2_size(bytes, pos)
	return _resync(bytes, pos, mini(bytes.size(), pos + MAX_SYNC_SEARCH))


## The first frame from `from` (before `limit`) whose next frame is valid too, or that ends
## exactly at the end of the data. A lone 0xFFE pattern inside junk is not enough.
static func _resync(bytes: PackedByteArray, from: int, limit: int) -> int:
	var pos: int = bytes.find(0xFF, from)
	while pos >= 0 and pos + 4 <= limit:
		var header: Dictionary = frame_header(bytes, pos)
		if not header.is_empty():
			var next: int = pos + int(header.length)
			if next + 4 > bytes.size() or not frame_header(bytes, next).is_empty():
				return pos
		pos = bytes.find(0xFF, pos + 1)
	return -1


## Frame count of the Xing/Info or VBRI header in the frame at `at`: 0 when the header has no
## count, -1 when the frame is plain audio.
static func _vbr_frame_count(bytes: PackedByteArray, at: int, header: Dictionary) -> int:
	var mono: bool = int(header.channels) == 1
	var side_info: int = (17 if mono else 32) if bool(header.mpeg1) else (9 if mono else 17)
	var xing: int = at + 4 + side_info
	if xing + 12 <= bytes.size():
		var tag: String = bytes.slice(xing, xing + 4).get_string_from_ascii()
		if tag == "Xing" or tag == "Info":
			var flags: int = AudioTagReader.be32(bytes, xing + 4)
			return AudioTagReader.be32(bytes, xing + 8) if (flags & 0x01) != 0 else 0
	var vbri: int = at + 4 + 32
	if vbri + 18 <= bytes.size() and bytes.slice(vbri, vbri + 4).get_string_from_ascii() == "VBRI":
		return AudioTagReader.be32(bytes, vbri + 14)
	return -1
