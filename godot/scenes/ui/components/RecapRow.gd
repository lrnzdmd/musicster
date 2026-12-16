@tool
class_name RecapRow
extends PanelContainer

## One song of the podium's "Brani della partita": cover, year, title, artist, and who got it
## (a short outcome text plus the `VerdictMark` tick or cross, so it does not rest on colour).
## The node tree lives in `RecapRow.tscn`; this script only fills it. It decides nothing.
## Inert in the editor: the scene is authored empty (no card), so nothing here touches it there;
## a row an Editor Preview fills (`RecentSongsPanel`) shows its texts, without the tooltip and the
## cover, which need autoloads.

const SCENE_PATH: String = "res://scenes/ui/components/RecapRow.tscn"

var card: Card = null

@onready var _cover: TextureRect = %Cover
@onready var _cover_pip: Label = %CoverPip
@onready var _year_text: Label = %YearText
@onready var _title_label: Label = %TitleLabel
@onready var _artist_label: Label = %ArtistLabel
@onready var _mark: VerdictMark = %Mark
@onready var _outcome_label: Label = %OutcomeLabel

var _outcome: String = ""
var _got_it: bool = false


## Instances a row. Loaded by path: a `preload` of the scene that references this script is a cycle.
static func create() -> RecapRow:
	return (load(SCENE_PATH) as PackedScene).instantiate() as RecapRow


## Shows `new_card` and who got it (`got_it`: somebody did).
func setup(new_card: Card, outcome: String, got_it: bool) -> void:
	card = new_card
	_outcome = outcome
	_got_it = got_it
	if is_node_ready():
		_refresh()


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	if card == null:
		return
	_year_text.text = str(card.year) if card.year > 0 else "?"
	_title_label.text = card.title
	_artist_label.text = card.artist
	_outcome_label.text = _outcome
	var outcome_look: StringName = &"LabelSuccess" if _got_it else &"LabelMutedCaption"
	if _outcome_label.theme_type_variation != outcome_look:
		_outcome_label.theme_type_variation = outcome_look
	_mark.show_mark(_got_it)
	if Engine.is_editor_hint():
		return
	tooltip_text =ThemeManager.tip(["%s — %s (%d)" % [card.artist, card.title, card.year], _outcome])
	_cover.texture = null
	_cover_pip.visible = true
	if not card.art_url.is_empty():
		var wanted: String = card.art_url
		ArtCache.load_art_async(wanted, func(tex: Texture2D) -> void:
			if is_instance_valid(self) and card != null and card.art_url == wanted and tex != null:
				_cover.texture = tex
				_cover_pip.visible = false
		)
