class_name TrackLineParser
extends RefCounted

## The one rule that splits "Artist - Title" text: pasted batch lines and the file names of
## imported MP3s. Pure and free of `ItunesClient`, so the commercial build (which ships without
## the iTunes client, docs/LOCAL_MUSIC_PLAN.md Phase 5) keeps it.

## Track numbers at the start of a file name: "01 ", "1. ", "03 - ", "7_", "12)". A number
## without a leading zero needs a separator, so "50 Cent - In da Club" keeps its artist.
static var _track_number_regex: RegEx = RegEx.create_from_string("^(0\\d{1,2}\\s*[-._)]?|\\d{1,3}\\s*[-._)])\\s*")


## Splits one line, "Artist - Title" or "Artist - Title - Year", into
## {"artist", "title", "year"} (year -1 when absent), or {} when it is not a track line.
## The fields are separated by a spaced dash (or an en dash), so hyphenated names such as
## "Jay-Z" or "a-ha" stay whole; a bare "-" is the fallback for "Artist-Title" lines.
static func parse(line: String) -> Dictionary:
	var text: String = line.strip_edges().replace(" – ", " - ").replace(" — ", " - ")
	var parts: PackedStringArray = text.split(" - ", false)
	if parts.size() < 2:
		parts = text.split("-", false)
	if parts.size() < 2:
		return {}
	var year: int = -1
	var last: String = parts[parts.size() - 1].strip_edges()
	if parts.size() >= 3 and last.is_valid_int() and last.to_int() > 1900 and last.to_int() < 2100:
		year = last.to_int()
		parts.remove_at(parts.size() - 1)
	var artist: String = parts[0].strip_edges()
	# Anything after the artist is the title, dashes included ("Song - Live Version").
	parts.remove_at(0)
	var title: String = " - ".join(parts).strip_edges()
	if artist.is_empty() or title.is_empty():
		return {}
	return {"artist": artist, "title": title, "year": year}


## Artist and title guessed from a file path, for an MP3 without tags:
## "Music/Queen/01 - Bohemian Rhapsody.mp3" -> {"artist": "Queen", "title": "Bohemian Rhapsody"}.
## The name is split like a batch line; a name with no dash keeps the whole name as the title
## and takes the artist from the folder it sits in. Year is -1 unless the name carries one.
static func from_file_name(path: String) -> Dictionary:
	var stem: String = path.get_file().get_basename().replace("_", " ").strip_edges()
	stem = _track_number_regex.sub(stem, "").strip_edges()
	var parsed: Dictionary = parse(stem)
	if not parsed.is_empty():
		return parsed
	var folder: String = path.get_base_dir().get_file().replace("_", " ").strip_edges()
	return {"artist": folder, "title": stem, "year": -1}
