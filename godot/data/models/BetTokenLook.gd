@tool
class_name BetTokenLook
extends Resource

## The look of the bet token (`BetToken`, drawn by `assets/shaders/bet_token.gdshader`): which
## music object marks a bet on a timeline slot, its outline, its sheen and the plate the text sits
## on. `data/look/bet_token.tres` is the shipped one (`LookProfile` -> Cards, a button of the
## Musicster Tuning dock); `BetTokenLook.get_default()` returns it. Like the layout it is a plain
## resource, so the `@tool` token reads it in the editor too. A token can take another one in its
## "Look override (this node only)" group.

const DEFAULT_PATH: String = "res://data/look/bet_token.tres"

enum Shape { VINYL, PICK, CD, SPEAKER, DRUM, TAMBOURINE }

## Which music object is drawn: vinyl record, guitar pick, compact disc, speaker cone, snare drum,
## tambourine.
@export var shape: Shape = Shape.VINYL
## The dark outline of the token, as a share of its half-side.
@export_range(0.0, 0.2, 0.005) var border_width: float = 0.05
## The diagonal sheen across the face; 0 is matte.
@export_range(0.0, 1.0, 0.01) var shine_intensity: float = 0.35
## The plate in the middle where the name and the order are written, as a share of the half-side
## (each object trims it a little to show itself around it: `BetToken.PLATE_FIT`).
@export_range(0.3, 0.8, 0.01) var plate_radius: float = 0.56

static var _default: BetTokenLook = null


## The project-wide look, loaded once. Falls back to script defaults if the file is missing.
static func get_default() -> BetTokenLook:
	if _default == null:
		if ResourceLoader.exists(DEFAULT_PATH):
			_default = load(DEFAULT_PATH) as BetTokenLook
		if _default == null:
			_default = BetTokenLook.new()
	return _default
