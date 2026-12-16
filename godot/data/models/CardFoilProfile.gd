@tool
class_name CardFoilProfile
extends Resource

## Configuration and presets for holographic foil effects on Cards.
## Models 10 legendary foil styles inspired by high-value TCG cards (MTG, Pokémon, Yu-Gi-Oh).

## The 10 shipped presets, one file per pattern (`preset()`).
const PRESET_DIR: String = "res://data/card_foil"

enum Pattern {
	RAINBOW_SHEEN = 0,        ## MTG Traditional Foil / Pokémon Base Set Holo
	COSMOS_GALAXY = 1,        ## Pokémon Wizards of the Coast / Team Rocket / Neo Holo
	SECRET_PRISMATIC = 2,     ## Yu-Gi-Oh 1st Edition Secret Rare
	STARLIGHT_CROSSHATCH = 3, ## Yu-Gi-Oh Starlight / Quarter Century Secret Rare
	ETCHED_RELIEF = 4,        ## MTG Modern Horizons 2 / Commander Legends Retro Etched
	REVERSE_PILLAR = 5,       ## Pokémon EX Series Reverse Holo
	GHOST_ETHEREAL = 6,       ## Yu-Gi-Oh Ghost Rare / Platinum Secret
	MOSAIC_DUEL = 7,          ## Yu-Gi-Oh Starfoil / Mosaic Rare / Duel Terminal
	GOLD_STAR_GLITTER = 8,    ## Pokémon Gold Star / Sun & Moon Rainbow Hyper Rare
	OIL_SLICK_RAISED = 9,     ## MTG Phyrexia: All Will Be One Oil Slick Raised Foil
}

enum MaskMode {
	FULL_CARD = 0,    ## Uses the pattern's authentic multi-layer TCG architecture (paper, wedges, banner, art, rims, text)
	ART_ONLY = 1,     ## Classic Holo Rare: foils only the cover art & vinyl box underneath the frame
	FRAME_ONLY = 2,   ## Reverse Holo: foils the paper, wedges & banner underneath the cover's drop shadow
	EXCLUDE_TEXT = 3, ## Full card + hot-stamped foil typography (Year, Title, Artist)
}

enum BlendMode {
	SCREEN = 0,       ## Luminous specular screen blend
	LINEAR_DODGE = 1, ## Additive high-intensity prismatic glint
	OVERLAY = 2,      ## High-contrast metallic anodization
	SOFT_LIGHT = 3,   ## Pearlescent satin shimmer
}

@export_group("Pattern")
## Which of the 10 foil styles this preset tunes.
@export var pattern: Pattern = Pattern.RAINBOW_SHEEN:
	set(value):
		pattern = value
		resource_name = "%d - %s" % [int(pattern), get_pattern_name(pattern)]
		emit_changed()

## Overall strength of the foil (0 = off, 1 = standard). A card's `foil_intensity` multiplies it.
@export_range(0.0, 2.0, 0.05) var intensity: float = 1.0:
	set(value):
		intensity = value
		emit_changed()

## Strength of the micro-crystal sparkle. A card's `foil_sparkle` multiplies it.
@export_range(0.0, 3.0, 0.05) var sparkle: float = 1.0:
	set(value):
		sparkle = value
		emit_changed()

## Size of the pattern on the card (bigger = coarser stripes, stars and shards).
@export_range(0.1, 5.0, 0.05) var pattern_scale: float = 1.0:
	set(value):
		pattern_scale = value
		emit_changed()

## How fast this pattern drifts, relative to the others. The global clock is
## `data/juice/cards/card.tres` → `foil_idle_shimmer_speed`.
@export_range(0.0, 5.0, 0.05) var pattern_speed: float = 0.5:
	set(value):
		pattern_speed = value
		emit_changed()

## Speed of this pattern's iridescent shimmer, glints and diffraction waves, relative to the
## others. The global clock is `data/juice/cards/card.tres` → `foil_idle_shimmer_speed`.
@export_range(0.0, 3.0, 0.05) var shimmer_speed: float = 0.5:
	set(value):
		shimmer_speed = value
		emit_changed()

@export_group("Card Layers (Under & Over)")
## Foil intensity on the cream paper background (underneath wedges, shadows, and outlines).
@export_range(0.0, 2.0, 0.05) var paper_foil: float = 0.25:
	set(value):
		paper_foil = value
		emit_changed()

## Foil intensity on the geometric wedges (Neo) or corner stripes (Vintage), underneath drop shadows.
@export_range(0.0, 2.0, 0.05) var wedge_foil: float = 0.85:
	set(value):
		wedge_foil = value
		emit_changed()

## Foil intensity inside the Year banner fill (underneath its black border and text).
@export_range(0.0, 2.0, 0.05) var banner_foil: float = 0.55:
	set(value):
		banner_foil = value
		emit_changed()

## Foil intensity inside the Cover Art & Vinyl Record (underneath the black frame and genre badge).
@export_range(0.0, 2.0, 0.05) var art_foil: float = 1.0:
	set(value):
		art_foil = value
		emit_changed()

## Metallic / gilded bevel intensity on the black ink borders and frames.
@export_range(0.0, 2.0, 0.05) var rim_foil: float = 0.0:
	set(value):
		rim_foil = value
		emit_changed()

## Hot-stamped foil intensity on the Year, Title, and Artist typography (inside their black outlines).
@export_range(0.0, 2.0, 0.05) var text_foil: float = 0.0:
	set(value):
		text_foil = value
		emit_changed()

## Top-layer specular star glints that can sparkle across the card interior.
@export_range(0.0, 2.0, 0.05) var over_glint: float = 0.25:
	set(value):
		over_glint = value
		emit_changed()

@export_group("Colors & Blending")
## How the foil mixes with the card underneath (Screen = luminous, Linear Dodge = hot glints,
## Overlay = metallic contrast, Soft Light = pearl satin).
@export var blend_mode: BlendMode = BlendMode.SCREEN:
	set(value):
		blend_mode = value
		emit_changed()

## Colour the whole foil is tinted with (white = no tint; gold for Gold Star).
@export var foil_tint: Color = Color.WHITE:
	set(value):
		foil_tint = value
		emit_changed()

## Colour of the star glints.
@export var glint_color: Color = Color(1.0, 0.96, 0.82, 1.0):
	set(value):
		glint_color = value
		emit_changed()

## How colourful the rainbow is (0 = silver chrome, 1 = standard, 2 = vivid).
@export_range(0.0, 2.0, 0.05) var rainbow_saturation: float = 1.0:
	set(value):
		rainbow_saturation = value
		emit_changed()

## Contrast between the bright and dark bands of the foil.
@export_range(0.5, 3.0, 0.05) var foil_contrast: float = 1.2:
	set(value):
		foil_contrast = value
		emit_changed()

@export_group("Masking")
## Which parts of the card get foil: the pattern's own layers, the art only, the frame only, or
## everything including the hot-stamped text. A card's `foil_mask_mode` other than Full Card wins.
@export var mask_mode: MaskMode = MaskMode.FULL_CARD:
	set(value):
		mask_mode = value
		emit_changed()


static func get_pattern_name(p: Pattern) -> String:
	match p:
		Pattern.RAINBOW_SHEEN:
			return "Rainbow Sheen"
		Pattern.COSMOS_GALAXY:
			return "Cosmos Galaxy"
		Pattern.SECRET_PRISMATIC:
			return "Secret Prismatic"
		Pattern.STARLIGHT_CROSSHATCH:
			return "Starlight Crosshatch"
		Pattern.ETCHED_RELIEF:
			return "Etched Relief"
		Pattern.REVERSE_PILLAR:
			return "Reverse Pillar"
		Pattern.GHOST_ETHEREAL:
			return "Ghost Ethereal"
		Pattern.MOSAIC_DUEL:
			return "Mosaic Duel"
		Pattern.GOLD_STAR_GLITTER:
			return "Gold Star Glitter"
		Pattern.OIL_SLICK_RAISED:
			return "Oil Slick Raised"
		_:
			return "Unknown"


static func get_pattern_inspiration(p: Pattern) -> String:
	match p:
		Pattern.RAINBOW_SHEEN:
			return "MTG Traditional Foil / Pokémon Base Set Holo"
		Pattern.COSMOS_GALAXY:
			return "Pokémon WotC / Team Rocket / Neo Genesis Holo"
		Pattern.SECRET_PRISMATIC:
			return "Yu-Gi-Oh 1st Edition Secret Rare"
		Pattern.STARLIGHT_CROSSHATCH:
			return "Yu-Gi-Oh Starlight / Quarter Century Secret Rare"
		Pattern.ETCHED_RELIEF:
			return "MTG Modern Horizons 2 / Commander Legends Retro Etched"
		Pattern.REVERSE_PILLAR:
			return "Pokémon EX Series Reverse Holo"
		Pattern.GHOST_ETHEREAL:
			return "Yu-Gi-Oh Ghost Rare / Platinum Secret"
		Pattern.MOSAIC_DUEL:
			return "Yu-Gi-Oh Shatterfoil / Starfoil / Prismatic Collector"
		Pattern.GOLD_STAR_GLITTER:
			return "Pokémon Gold Star / Hyper Rare Gold"
		Pattern.OIL_SLICK_RAISED:
			return "MTG Phyrexia: All Will Be One Oil Slick Raised Foil"
		_:
			return ""


## The shipped preset of a pattern: `data/card_foil/<index>_<name>.tres`, one file per pattern.
## Returns the shared resource (read it, do not change it in code); an artist tunes the file.
## A missing file falls back to the script defaults so a card never loses its foil.
static func preset(p: Pattern) -> CardFoilProfile:
	var idx: int = clampi(int(p), 0, Pattern.size() - 1)
	var path: String = preset_path(idx as Pattern)
	var prof: CardFoilProfile = load(path) as CardFoilProfile if ResourceLoader.exists(path) else null
	if prof == null:
		prof = CardFoilProfile.new()
		prof.pattern = idx as Pattern
	return prof


## Where the shipped preset of a pattern lives.
static func preset_path(p: Pattern) -> String:
	return "%s/%d_%s.tres" % [PRESET_DIR, int(p), get_pattern_name(p).to_snake_case()]
