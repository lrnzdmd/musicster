@tool
class_name LocalClipProfile
extends Resource

## Which part of a player's own MP3 a match plays (docs/LOCAL_MUSIC_PLAN.md, Phase 3), in ONE
## inspector. `ClipPicker` reads it each time a card is drawn; `TrackRelay` cuts the window it
## picks. The shipped values are in `data/local_music/default_clip.tres`.

# =============================================================================
@export_group("Clip")
## How long the clip plays. A song shorter than this plays whole.
@export_range(30.0, 45.0, 1.0, "suffix:s") var clip_seconds: float = 30.0

# =============================================================================
@export_group("Automatic window")
## The automatic clip is centred on the middle of the song, moved by a random offset of up to
## this much either way, drawn again every time the card is drawn.
@export_range(15.0, 30.0, 1.0, "suffix:s") var jitter_seconds: float = 20.0

# =============================================================================
@export_group("Hand-placed window")
## A clip placed by hand in the deck builder starts where it was placed, moved by a random
## offset of up to this much either way (0: always the same moment).
@export_range(0.0, 15.0, 1.0, "suffix:s") var manual_jitter_seconds: float = 0.0
