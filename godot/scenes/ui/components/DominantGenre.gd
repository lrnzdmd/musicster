@tool
class_name DominantGenre
extends HBoxContainer

## The dominant genre of a deck: the icon of the family heading the most cards, and its name
## (`GenreCatalog.head_counts` / `dominant`; on a tie the family met first). The deck view
## writes it as a statistics line, the deck builder's header as a compact tag whose tooltip
## says the rest. Hidden while no card has a known genre. It decides nothing: the owner hands
## it the counts.
##
## The icon is a `GenreIcons` with `accent`, so it takes that type's theme colours.
## Previewable in the editor ("Editor Preview" group, see EditorPreview); inert until then.

## Only the family's name, with the full sentence as tooltip (a header has no room for it).
@export var compact: bool = false:
	set(value):
		compact = value
		if is_node_ready() and not EditorPreview.is_inert(preview_enabled):
			show_counts(_counts)

@export_group("Editor Preview")
## Shows a deck of `preview_cards` cards headed by `preview_genre` in the editor. The game never
## sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_genre: String = "Rock"
@export_range(1, 200, 1) var preview_cards: int = 12
@export_tool_button("Next genre", "Forward") var _preview_next_button: Callable = _preview_next

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)
var _counts: Dictionary = {}

@onready var _icons: GenreIcons = %Icons
@onready var _label: Label = %Label


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	show_counts({})
	_preview.sync(preview_enabled)


## Shows the dominant family of `counts` (family -> cards it heads, from `head_counts`).
## Returns it, or &"" when there is none and the node is hidden.
func show_counts(counts: Dictionary) -> StringName:
	_counts = counts
	var family: StringName = GenreCatalog.dominant(counts)
	visible = family != &""
	if family == &"":
		tooltip_text = ""
		return family
	_icons.show_families([family] as Array[StringName])
	var family_name: String = tr(GenreCatalog.name_key(family))
	var sentence: String = EditorPreview.tr_format(self, &"DECK_GENRE_DOMINANT", [family_name, int(counts[family])])
	_label.text = family_name if compact else sentence
	# The sentence wraps in the width it is given; the bare name is as wide as itself.
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF if compact else TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_horizontal = Control.SIZE_FILL if compact else Control.SIZE_EXPAND_FILL
	# No autoload in the editor: a preview shows no tooltip.
	tooltip_text = sentence if compact and not Engine.is_editor_hint() and ThemeManager.TOOLTIPS_ENABLED else ""
	return family


# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_genre, preview_cards, compact]


## Drives the summary through `show_counts`, exactly as a deck modal does.
func _apply_preview() -> void:
	var family: StringName = GenreCatalog.head(preview_genre)
	show_counts({family: preview_cards} if family != &"" else {})


func _preview_next() -> void:
	if not _preview.allows_action():
		return
	# Each family's first word ("trap" for modern) is a genre that names it.
	var families: Array[StringName] = GenreCatalog.FAMILIES
	var next: StringName = families[(families.find(GenreCatalog.head(preview_genre)) + 1) % families.size()]
	preview_genre = GenreCatalog.FAMILY_WORDS[next][0]
	_preview.refresh()
