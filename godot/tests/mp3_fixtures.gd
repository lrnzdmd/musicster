extends RefCounted

## Synthetic MP3s for the local music suites (test_local_import, test_mp3_clip, test_track_relay):
## silent Layer III frames and hand-built ID3v2 / ID3v1 tags, so no suite needs an audio fixture
## or a licence. Godot's `AudioStreamMP3` accepts them. Use it through a preload:
##   const Mp3Fixtures := preload("res://tests/mp3_fixtures.gd")

## MPEG-1 Layer III, 44.1 kHz: bitrate index 9 = 128 kbit/s (417-byte frames), 11 = 192 kbit/s.
const BR_128: int = 9
const BR_192: int = 11
const SPF: int = 1152
const RATE: int = 44100


## One silent frame: a header and a zeroed body, which decodes to silence.
static func frame(bitrate_index: int = BR_128, mono: bool = false) -> PackedByteArray:
	var bytes: PackedByteArray = PackedByteArray([0xFF, 0xFB, bitrate_index << 4, 0xC0 if mono else 0x00])
	var header: Dictionary = Mp3File.frame_header(bytes, 0)
	bytes.resize(int(header.length))
	return bytes


static func frames(count: int, bitrate_index: int = BR_128) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	for i in count:
		out.append_array(frame(bitrate_index))
	return out


## The Xing frame LAME writes first: a frame with no audio that counts the frames after it.
static func xing_frame(frame_count: int) -> PackedByteArray:
	var bytes: PackedByteArray = frame(BR_128)
	var at: int = 4 + 32 # after the header and the MPEG-1 stereo side info
	for i in 4:
		bytes[at + i] = "Xing".unicode_at(i)
	put_be32(bytes, at + 4, 1)
	put_be32(bytes, at + 8, frame_count)
	return bytes


static func put_be32(bytes: PackedByteArray, at: int, value: int) -> void:
	bytes[at] = (value >> 24) & 0xFF
	bytes[at + 1] = (value >> 16) & 0xFF
	bytes[at + 2] = (value >> 8) & 0xFF
	bytes[at + 3] = value & 0xFF


static func synchsafe(value: int) -> PackedByteArray:
	return PackedByteArray([(value >> 21) & 0x7F, (value >> 14) & 0x7F, (value >> 7) & 0x7F, value & 0x7F])


## An ID3v2 tag of `major` version (3 or 4) holding `tag_frames` ([id, payload] pairs).
static func id3v2(major: int, tag_frames: Array) -> PackedByteArray:
	var body: PackedByteArray = PackedByteArray()
	for tag_frame: Array in tag_frames:
		var payload: PackedByteArray = tag_frame[1]
		body.append_array((tag_frame[0] as String).to_ascii_buffer())
		if major == 4:
			body.append_array(synchsafe(payload.size()))
		else:
			var size: PackedByteArray = PackedByteArray([0, 0, 0, 0])
			put_be32(size, 0, payload.size())
			body.append_array(size)
		body.append_array(PackedByteArray([0, 0]))
		body.append_array(payload)
	body.resize(body.size() + 64) # padding, as taggers leave it
	var tag: PackedByteArray = PackedByteArray([0x49, 0x44, 0x33, major, 0, 0])
	tag.append_array(synchsafe(body.size()))
	tag.append_array(body)
	return tag


static func latin1(text: String) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray([AudioTagReader.Encoding.LATIN1])
	for i in text.length():
		out.append(text.unicode_at(i))
	return out


static func utf16_bom(text: String) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray([AudioTagReader.Encoding.UTF16_BOM, 0xFF, 0xFE])
	out.append_array(text.to_utf16_buffer())
	return out


static func utf8(text: String) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray([AudioTagReader.Encoding.UTF8])
	out.append_array(text.to_utf8_buffer())
	return out


static func picture(image: PackedByteArray, picture_type: int) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray([AudioTagReader.Encoding.LATIN1])
	out.append_array("image/png".to_ascii_buffer())
	out.append_array(PackedByteArray([0, picture_type]))
	out.append_array("cover".to_ascii_buffer())
	out.append(0)
	out.append_array(image)
	return out


static func id3v1(title: String, artist: String, year: String) -> PackedByteArray:
	var out: PackedByteArray = "TAG".to_ascii_buffer()
	for field: Array in [[title, 30], [artist, 30], ["", 30], [year, 4], ["", 30]]:
		var bytes: PackedByteArray = (field[0] as String).to_ascii_buffer()
		bytes.resize(int(field[1]))
		out.append_array(bytes)
	out.append(255)
	return out


## An APEv2 tag (footer only) holding one Title item: the trailer some taggers add after the audio.
static func ape_tag(title: String) -> PackedByteArray:
	var value: PackedByteArray = title.to_utf8_buffer()
	var item: PackedByteArray = PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
	item.encode_u32(0, value.size())
	item.append_array("Title".to_ascii_buffer())
	item.append(0)
	item.append_array(value)
	var footer: PackedByteArray = "APETAGEX".to_ascii_buffer()
	footer.resize(32)
	footer.encode_u32(8, 2000)
	footer.encode_u32(12, item.size() + 32)
	footer.encode_u32(16, 1)
	var out: PackedByteArray = item
	out.append_array(footer)
	return out


static func png() -> PackedByteArray:
	var img: Image = Image.create(2, 2, false, Image.FORMAT_RGB8)
	img.fill(Color.MAGENTA)
	return img.save_png_to_buffer()


## A whole tagged song: ID3v2 tag with a cover, a Xing frame, `frame_count` silent frames, an APE
## tag and an ID3v1 tag, every tag carrying `title` and `artist`.
static func tagged_song(title: String, artist: String, frame_count: int) -> PackedByteArray:
	var bytes: PackedByteArray = id3v2(3, [["TIT2", utf8(title)], ["TPE1", utf8(artist)], ["TYER", latin1("1984")], ["APIC", picture(png(), AudioTagReader.PICTURE_FRONT_COVER)]])
	bytes.append_array(xing_frame(frame_count))
	bytes.append_array(frames(frame_count))
	bytes.append_array(ape_tag(title))
	bytes.append_array(id3v1(title, artist, "1984"))
	return bytes


static func write(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
