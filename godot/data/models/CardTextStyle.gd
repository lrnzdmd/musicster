@tool
class_name CardTextStyle
extends Resource

## How one line of text on the card (year, title or artist) is typeset. Lives inside a
## `CardLook`, so a theme's card is restyled from one inspector. `Card.gd` applies it to the
## label as theme overrides in code; nothing is stored in the scene.

## Leave empty to use the font of the label's theme role (`CardYear`, `CardTitle`, `CardArtist`).
@export var font: Font = null
@export_range(4, 200, 1, "suffix:px") var font_size: int = 16
@export var font_color: Color = Color(0.0627451, 0.0627451, 0.0627451, 1.0)
## Outline around the glyphs; 0 = none.
@export_range(0, 24, 1, "suffix:px") var outline_size: int = 0
@export var outline_color: Color = Color(0.0, 0.0, 0.0, 1.0)
