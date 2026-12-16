@tool
class_name CardLook
extends Resource

## Everything an artist edits to restyle the card of one theme, in ONE inspector.
##
## Two kinds of values live here and nothing else:
##  - LAYOUT: where the cover, the year banner, the genre badge and the credits sit. Authored in design
##    units (card width = 500), so a rect means the same thing at any card size.
##  - COLOURS: the two accent colours of the neo card (wedges, year banner). Colour pickers
##    here; `Card.gd` writes them into both materials, so front and back always match.
##  - MATERIALS: the shader materials that paint each face. Wear and every other shader knob
##    are edited on the material itself (click it in the inspector), never in code and never
##    as a copy of the same value here.
##
## `Card.gd` duplicates the materials per card (each card owns its uniforms) and writes only
## the uniforms that depend on the card (size, cover rect, cover texture, seed, hover and
## verdict). Those are grouped under "Driven by Card.gd" in every shader: editing them in the
## inspector has no lasting effect.

# =============================================================================
# 1. MATERIALS
# =============================================================================
@export_group("Materials")
## Paints the card front (paper + frames + bands for retro, comic front for neo).
@export var front_material: ShaderMaterial = null
## Paints the card back.
@export var back_material: ShaderMaterial = null
## Optional second pass drawn over the front's labels (retro wear over the ink). Leave empty
## for a look that needs no overlay; a look with a wear material also uses the retro layout
## (framed cover, note pip, year banner top-left).
@export var wear_material: ShaderMaterial = null

# =============================================================================
# 1b. COLOURS
# =============================================================================
@export_group("Colours")
## Corner wedges of both faces and the record label of the back (neo).
@export var wedge_color: Color = Color(0.0, 0.843, 0.922, 1.0)
## Fill of the year banner (neo). The year text colour is `year_style.font_color`.
@export var banner_color: Color = Color(0.549, 0.275, 0.949, 1.0)

# =============================================================================
# 2. SILHOUETTE & COVER
# =============================================================================
@export_group("Silhouette & Cover")
## Outer corner radius of the card, design units, shared by every face that reads it.
@export var corner_radius: float = 16.0
## Bounding box of the album art, design units.
@export var cover_rect: Rect2 = Rect2(67.86, 183.93, 364.29, 364.29)
## Corner radius of the album art cutout, design units.
@export var cover_corner_radius: float = 4.0
## Thickness of the frame drawn around the cover (retro), design units.
@export var cover_frame_thickness: float = 10.71

# =============================================================================
# 3. HEADER & TEXT LAYOUT
# =============================================================================
@export_group("Header & Text Layout")
## The musical note mark (retro), design units.
@export var note_pip_rect: Rect2 = Rect2(410.71, 53.57, 53.57, 67.86)
## The year banner and its label, design units.
@export var year_banner_rect: Rect2 = Rect2(35.71, 21.43, 367.86, 132.14)
## Where the year label sits. Independent from the banner it is drawn on.
@export var year_text_rect: Rect2 = Rect2(35.71, 21.43, 367.86, 132.14)
@export var year_h_align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
@export var year_v_align: VerticalAlignment = VERTICAL_ALIGNMENT_CENTER

@export var artist_text_rect: Rect2 = Rect2(35.71, 578.57, 428.57, 82.14)
@export var artist_h_align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
@export var artist_v_align: VerticalAlignment = VERTICAL_ALIGNMENT_CENTER

@export var title_text_rect: Rect2 = Rect2(35.71, 667.86, 428.57, 67.86)
@export var title_h_align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
@export var title_v_align: VerticalAlignment = VERTICAL_ALIGNMENT_CENTER

# =============================================================================
# 3b. GENRE BADGE
# =============================================================================
@export_group("Genre Badge")
## The round token with the icon of the song's genre (`GenreCatalog.head`), design units; the
## disc fits the shorter side. Zero size: this look has no badge. Painted by the neo front
## shader (outline and shadow like the year banner); a card without a known genre shows none.
@export var genre_badge_rect: Rect2 = Rect2()
## Fill of the disc.
@export var genre_badge_color: Color = Color(0.957, 0.922, 0.839, 1.0)
## Tint of the icon (the icons are white silhouettes).
@export var genre_icon_color: Color = Color(0.067, 0.067, 0.075, 1.0)
## Room between the disc's edge and the icon, design units.
@export var genre_icon_inset: float = 11.0

# =============================================================================
# 3c. VERDICT MARK
# =============================================================================
@export_group("Verdict Mark")
## Where the tick or the cross of a verdict goes (`VerdictMark`), design units; the disc fits the
## shorter side. It tells right from wrong by its shape, next to the banner's colour, for players
## who cannot tell green from pink. Zero size: this look shows none.
@export var verdict_mark_rect: Rect2 = Rect2(320, 30, 76, 76)


# =============================================================================
# 4. TEXT STYLE
# =============================================================================
@export_group("Text Style")
## Font, size, colour and outline of each line. Sizes are screen pixels, like the theme roles they replace.
@export var year_style: CardTextStyle = null
@export var title_style: CardTextStyle = null
@export var artist_style: CardTextStyle = null

# =============================================================================
# 5. DEFAULT FOIL & PER-PATTERN TUNING
# =============================================================================
@export_group("Default Foil")
## When true, every card wearing this look gets holographic foil by default in-game and in preview.
@export var default_foil_enabled: bool = false
## Default foil pattern (`0..9` from `CardFoilProfile.Pattern`), or `-1` to pick deterministically per song.
@export_range(-1, 9, 1) var default_foil_pattern: int = -1
## Per-pattern feel and layer weights (`0 - Rainbow Sheen` .. `9 - Oil Slick Raised`). Each entry
## is the shared preset file in `data/card_foil/`, so tuning one there retunes every look that
## uses it. For a look-only variant, right-click the entry → Make Unique (or save it as a new file).
@export var foil_presets: Array[CardFoilProfile] = []
## Points every entry back at the shared preset files of `data/card_foil/`.
@export_tool_button("Reset Foil Presets (0..9)") var _reset_foil_presets_button: Callable = _populate_default_foil_presets

func _init() -> void:
	foil_presets = _shared_presets()

func _populate_default_foil_presets() -> void:
	foil_presets = _shared_presets()
	notify_property_list_changed()
	emit_changed()

func _shared_presets() -> Array[CardFoilProfile]:
	var list: Array[CardFoilProfile] = []
	for i: int in CardFoilProfile.Pattern.size():
		list.append(CardFoilProfile.preset(i as CardFoilProfile.Pattern))
	return list

## Uniforms `CardUI` sets on its own copy of the front and back materials, every time: sizes and
## rectangles, the look's colours, the foil preset and the foil motion. A value of these saved in
## the look's materials is never seen, and a colour there is a stale copy of the look's own
## (`tests/test_card_look.tscn`). The editor can still write them when a look is opened and
## saved; the "Musicster Tuning" plugin strips them before every save (`strip_code_driven()`).
## Only values set on *every* look's path belong here: the neo-only ones (`banner_rect`, the
## corner radii) are authored values on the vintage sleeve.
const CODE_DRIVEN_PARAMS: Array[StringName] = [
	&"card_size", &"cover_rect", &"badge_rect", &"has_cover",
	&"wedge_color", &"banner_color", &"badge_color",
	&"foil_active", &"foil_pattern", &"foil_intensity", &"sparkle_intensity", &"pattern_scale",
	&"pattern_speed", &"shimmer_speed", &"foil_blend_mode", &"foil_tint", &"glint_color",
	&"rainbow_saturation", &"foil_contrast", &"foil_paper_weight", &"foil_wedge_weight",
	&"foil_banner_weight", &"foil_art_weight", &"foil_rim_weight", &"foil_over_glint",
	&"card_tilt", &"motion_offset", &"light_pos", &"custom_time",
]

## Removes every `CODE_DRIVEN_PARAMS` value saved in the front and back materials; returns how
## many it removed (0 = the look was already clean).
func strip_code_driven() -> int:
	var removed: int = 0
	for mat: ShaderMaterial in [front_material, back_material]:
		if mat == null:
			continue
		for param: StringName in CODE_DRIVEN_PARAMS:
			if mat.get_shader_parameter(param) != null:
				mat.set_shader_parameter(param, null)
				removed += 1
	return removed

func foil_preset_for(pattern_idx: int) -> CardFoilProfile:
	var idx: int = clampi(pattern_idx, 0, CardFoilProfile.Pattern.size() - 1)
	if idx < foil_presets.size() and foil_presets[idx] != null:
		return foil_presets[idx]
	for p: CardFoilProfile in foil_presets:
		if p != null and int(p.pattern) == idx:
			return p
	return CardFoilProfile.preset(idx as CardFoilProfile.Pattern)

## Converts a design-space rectangle (500 units wide) to local pixel coordinates
## given the actual pixel width of the card.
func to_pixel_rect(design_rect: Rect2, card_width: float) -> Rect2:
	var u: float = card_width / 500.0
	return Rect2(design_rect.position * u, design_rect.size * u)

