@tool
class_name LookProfile
extends Resource

## The front door to every look and feel file of the game, in ONE inspector
## (docs/LOOK_TUNING_PLAN.md, Phase 1).
##
## Open `data/look/default.tres` and unfold a group: each field is the very file the game loads,
## so an edit made from here is an edit of the game. Nothing is copied — this resource only points
## at the files, and `tests/test_look_profile.tscn` fails if a field stops pointing at the path
## the runtime reads.
##
## The game never loads this resource (it would pull both themes into memory); it exists for the
## editor. A new tunable file joins as a new field here, in the group an artist would look in.

const DEFAULT_PATH: String = "res://data/look/default.tres"

@export_group("Feel")
## Every animation number: durations, curves, pops, punches, flashes, shakes. Split by domain
## (`data/juice/hud/`, `data/juice/cards/`, `buttons.tres`, `modals.tres`, …).
@export var juice: JuiceProfile

@export_group("Cards")
## The card skins players pick in the settings; each entry points at its look
## (`data/card_looks/*.tres`: materials, colours, layout, foil presets).
@export var card_skins: CardSkinCatalog
## The genre icons drawn on the cards and in the pickers.
@export var genre_icons: GenreIconSet
## The token that marks a bet on a timeline slot: which music object, its outline, sheen and plate.
@export var bet_token: BetTokenLook

@export_group("Colours")
## Named colours of the dark theme. After an edit run `tools/theme_build.gd -- --apply`.
@export var palette_dark: ThemePalette
## Named colours of the light theme. After an edit run `tools/theme_build.gd -- --apply`.
@export var palette_light: ThemePalette
## The players' identity colours (seat ring, avatar, chat name), the same in both themes.
@export var player_colors: PlayerColorSet

@export_group("Sizes")
## Sizes of cards, timeline slots and modal panels.
@export var layout: LayoutProfile

@export_group("Shapes & Styles")
## Buttons, panels, fonts and every `theme_type_variation` of the dark theme (the default).
@export var theme_dark: Theme
## The same for the light theme.
@export var theme_light: Theme

@export_group("Background")
## The animated background: wedge shapes, motion, pattern and music response, shared by both
## themes.
@export var background: ShaderMaterial
## The background's colours and shading in the dark theme.
@export var background_dark: BackgroundColors
## The background's colours and shading in the light theme.
@export var background_light: BackgroundColors
## How big and how often the background is drawn: the knob that trades looks for GPU time.
@export var background_perf: BackgroundPerf
## The green felt swirl behind the waiting room and the match tables.
@export var table_felt: ShaderMaterial

@export_group("Sound")
## Every sound effect: file, volume, how often, and an on/off switch per effect.
@export var sfx: SfxCatalog

@export_group("Local music")
## Which part of a player's own MP3 plays in a match.
@export var local_clip: LocalClipProfile
