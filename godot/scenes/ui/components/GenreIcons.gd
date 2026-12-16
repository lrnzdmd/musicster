@tool
class_name GenreIcons
extends HBoxContainer

## The icons of a song's genre families (`GenreCatalog`): one for a plain genre, two for a
## hybrid ("latin trap": the poop, then the maracas), the head first. Nothing when the genre
## names no family, and the node then takes no space. It decides nothing: a track row or a
## deck summary hands it a genre or a family.
##
## The icons are white silhouettes tinted with the `ink` colour of the `GenreIcons` theme type
## (`ink_accent` with `accent`), declared in both shipped themes. Their size is `icon_size`.
## Previewable in the editor ("Editor Preview" group, see EditorPreview); inert until then.

const THEME_TYPE: StringName = &"GenreIcons"
## Genres the preview steps through: one of each kind of answer the catalog gives.
const PREVIEW_GENRES: Array[String] = ["Rock", "latin trap", "Hip-Hop/Rap", "Natale: pop", "jazz rap", "Colonne sonore", "Fitness"]

## Side of each icon, in design pixels.
@export_range(8, 128, 1, "suffix:px") var icon_size: int = 20:
	set(value):
		icon_size = value
		if is_node_ready() and not EditorPreview.is_inert(preview_enabled):
			_apply_size()
## The louder `ink_accent` colour, for a summary rather than a list.
@export var accent: bool = false:
	set(value):
		accent = value
		if is_node_ready() and not EditorPreview.is_inert(preview_enabled):
			_apply_tint()

## An unknown genre leaves the slot empty instead of hiding it, so the titles of a list line up.
@export var keep_space: bool = false

@export_group("Editor Preview")
## Shows `preview_genre` in the editor so the size and the tint can be judged without a deck.
## The game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_genre: String = "latin trap"
@export_tool_button("Next genre", "Forward") var _preview_next_button: Callable = _preview_next

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)

@onready var _slots: Array[TextureRect] = [%Head, %Second]


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	show_families([])
	_preview.sync(preview_enabled)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready() and not EditorPreview.is_inert(preview_enabled):
		_apply_tint()


## Shows the families of `genre`; returns them, so the caller can name them.
func show_genre(genre: String) -> Array[StringName]:
	var found: Array[StringName] = GenreCatalog.families(genre)
	show_families(found)
	return found


## Shows one icon per family (at most two), the first family first. Empty hides the node
## (unless `keep_space`).
## It also sets the size and the tint, so an owner previewing in the editor gets them too.
func show_families(families: Array[StringName]) -> void:
	_apply_size()
	_apply_tint()
	var shown: int = 0
	for i: int in _slots.size():
		var tex: Texture2D = GenreCatalog.icon(families[i]) if i < families.size() else null
		_slots[i].texture = tex
		_slots[i].visible = tex != null
		shown += 1 if tex != null else 0
	visible = keep_space or shown > 0


func _apply_size() -> void:
	for slot: TextureRect in _slots:
		slot.custom_minimum_size = Vector2(icon_size, icon_size)


func _apply_tint() -> void:
	var tint: Color = get_theme_color(&"ink_accent" if accent else &"ink", THEME_TYPE)
	for slot: TextureRect in _slots:
		slot.modulate = tint


# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_genre, icon_size, accent]


## Drives the icons through `show_genre`, exactly as a track row does.
func _apply_preview() -> void:
	show_genre(preview_genre)
	# An unknown genre hides the node: keep it visible in the editor so it can be selected.
	visible = true


func _preview_next() -> void:
	if not _preview.allows_action():
		return
	preview_genre = PREVIEW_GENRES[(PREVIEW_GENRES.find(preview_genre) + 1) % PREVIEW_GENRES.size()]
	_preview.refresh()
