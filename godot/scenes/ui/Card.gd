@tool
class_name CardUI
extends Control

## Visual interactive representation of a Card in Godot (comic pop / fanzine look).
## Handles front/back display, starting anchor badges, juicy Balatro animations,
## procedural note pips, hover highlight, and 3D flip effects.
##
## Interaction model is CLICK ONLY: the mystery card is committed by clicking a
## timeline slot (GameScene slides it into position) and revealed by clicking the
## face-down card once it sits on the timeline.
## There is deliberately no idle bobbing and no drag-and-drop: both wrote `position`
## directly, which fought the container layout and left cards displaced from their
## slot after any interaction. Nothing in this script may assign `position`; only the
## parent container or an explicit GameScene tween may place a card.
## All juicing here is limited to `scale`, the hard shadow offset and colors.
##
## How a card looks is decided by its `CardLook` (data/card_looks/*.tres): layout rects plus
## the shader materials of each face. The look comes from this node's `card_look` (a timeline sets
## its owner's skin there), otherwise from the player's own card skin (`CardSkins.local_look`); the
## UI theme does not choose it. This script only places the labels and feeds each card's own
## uniforms; it holds no colour or wear value.

signal clicked(card_ui: CardUI)

## Per-card copies of the look's materials. The look (`CardLook`) owns the authored
## materials, edited by artists in the inspector; every card duplicates them so it owns its
## uniforms (`card_size`, `cover_rect`, `paper_seed`...) while all cards share one compiled
## program. The authored materials are never written to, so playing or previewing cannot dirty
## the `.tres`. Back and front of a card share one `paper_seed`: the same physical wear on both.
var _front_material: ShaderMaterial = null
var _back_material: ShaderMaterial = null
## Optional overlay pass drawn over the labels (retro wear). A canvas_item shader only touches
## its own node, never its children, so the wear sits on `RetroWear`, a transparent sibling.
var _wear_material: ShaderMaterial = null
## Per-label hot-stamped foil materials (Year, Title, Artist), active only when text_foil > 0.
var _text_foil_materials: Dictionary = {}
const TEXT_FOIL_SHADER: Shader = preload("res://assets/shaders/card_text_foil.gdshader")

## Marquee scrolling configuration
const MARQUEE_SPEED: float = 60.0  # pixels per second
const MARQUEE_DELAY: float = 1.0   # delay before starting scroll
const MARQUEE_PAUSE: float = 1.5   # pause at ends
## Extra width, in px, given to a label beyond its measured text.
const MARQUEE_SLACK: float = 4.0

## Per-label scrolling state. Each label that can overflow owns one of these, so the
## same code drives the title/artist of either front without a fixed pair of fields.
class Marquee:
	var clip: Control = null
	var full_text: String = ""
	var active: bool = false
	var pos: float = 0.0
	var dir: int = -1
	var travel: float = 0.0
	var pause: float = 0.0
	var rest_alignment: int = HORIZONTAL_ALIGNMENT_CENTER

@export var is_revealed: bool = false
@export var hover_scale_enabled: bool = true
## Organic tabletop tilt for timeline cards: subtle deterministic angle (±1.6 deg)
@export var micro_rotation_enabled: bool = false:
	set(value):
		micro_rotation_enabled = value
		_update_natural_rotation()

var natural_rotation: float = 0.0
var _rotation_tween: Tween = null
## The look actually in use: this node's own `card_look` override when set, otherwise the local
## card skin (`CardSkins.local_look`). Editor and game resolve it the same way.
var _look: CardLook = null
## Editor only: which face the scene view shows (front to style the layout, back to style the
## back). Has no effect in the game.
@export_group("Editor Preview")
@export var preview_front: bool = true:
	set(value):
		preview_front = value
		# A preview flip swaps the faces itself, halfway through the animation.
		if Engine.is_editor_hint() and is_node_ready() and not is_flipping:
			_refresh_front_visibility()
## Editor only: draw the layout guides (cover, banner, year, artist, title rectangles) over the card.
@export var show_layout_guides: bool = true:
	set(value):
		show_layout_guides = value
		queue_redraw()
## Plays the card's animations in the editor with the buttons below, and re-applies them when
## a number of the juice profile changes. The face shown is `preview_front`. Off in every game
## scene; the game never sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
## The credits printed on the previewed card (and on the sample card of the scene editor).
@export var preview_year: int = 1979
@export var preview_artist: String = "Pink Floyd"
@export var preview_title: String = "Another Brick in the Wall"
## The genre of the previewed card: its family's icon goes on the genre badge.
@export var preview_genre: String = "Rock"
## Optional preview cover art texture in the editor.
@export var preview_cover: Texture2D = null:
	set(value):
		preview_cover = value
		if is_node_ready():
			_update_art()
## In the editor: preview foil effects live on this card.
@export var preview_foil: bool = false:
	set(value):
		preview_foil = value
		if is_node_ready():
			_sync_foil_visibility()
@export var preview_foil_pattern: CardFoilProfile.Pattern = CardFoilProfile.Pattern.RAINBOW_SHEEN:
	set(value):
		preview_foil_pattern = value
		if is_node_ready():
			_sync_foil_params()
@export_tool_button("Flip", "Reload") var _preview_flip_button: Callable = _preview_flip
@export_tool_button("Hover in / out", "Play") var _preview_hover_button: Callable = _preview_toggle_hover
@export_tool_button("Verdict: correct", "StatusSuccess") var _preview_right_button: Callable = _preview_verdict_right
@export_tool_button("Verdict: wrong", "StatusError") var _preview_wrong_button: Callable = _preview_verdict_wrong
@export_tool_button("Lift / drop", "MoveUp") var _preview_lift_button: Callable = _preview_toggle_lift
@export_tool_button("Cycle Foil Pattern", "Loop") var _preview_cycle_foil_btn: Callable = _preview_cycle_foil
@export_group("")
@export_group("Foil (this card only)")
## Whether this card renders with an iridescent holographic foil overlay.
@export var foil_enabled: bool = false:
	set(value):
		foil_enabled = value
		if is_node_ready():
			_sync_foil_visibility()
## Holographic pattern (10 iconic styles from MTG, Pokémon, and Yu-Gi-Oh).
@export var foil_pattern: CardFoilProfile.Pattern = CardFoilProfile.Pattern.RAINBOW_SHEEN:
	set(value):
		foil_pattern = value
		if card_data != null and card_data.foil_pattern >= 0:
			card_data.foil_pattern = value
		if is_node_ready():
			_sync_foil_params()
## Mask mode: Full card, Art only (Holo Rare), Frame only (Reverse Holo), Exclude text.
@export var foil_mask_mode: CardFoilProfile.MaskMode = CardFoilProfile.MaskMode.FULL_CARD:
	set(value):
		foil_mask_mode = value
		if is_node_ready():
			_sync_foil_params()
## This card only: multiplies the preset's intensity (0 = off, 1 = as the preset, 2 = double).
@export_range(0.0, 2.0, 0.05) var foil_intensity: float = 1.0:
	set(value):
		foil_intensity = value
		if is_node_ready():
			_sync_foil_params()
## This card only: multiplies the preset's sparkle (1 = as the preset).
@export_range(0.0, 3.0, 0.05) var foil_sparkle: float = 1.0:
	set(value):
		foil_sparkle = value
		if is_node_ready():
			_sync_foil_params()
## This card only: a preset to wear instead of the look's (`data/card_foil/*.tres`). Empty = the
## look's preset for the pattern.
@export var foil_profile: CardFoilProfile = null:
	set(value):
		foil_profile = value
		if is_node_ready():
			_sync_foil_params()
## This card only: the foil clock instead of `foil_idle_shimmer_speed` in
## `data/juice/cards/card.tres` (-1 = use that). The preset's own `shimmer_speed` still applies.
@export_range(-1.0, 3.0, 0.05) var foil_shimmer_speed: float = -1.0:
	set(value):
		foil_shimmer_speed = value
		if is_node_ready():
			_sync_foil_params()
## This card only: speed of the light orbit instead of `foil_light_speed` in
## `data/juice/cards/card.tres` (-1 = use that).
@export_range(-1.0, 2.0, 0.05) var foil_light_speed: float = -1.0:
	set(value):
		foil_light_speed = value
		if is_node_ready():
			_sync_foil_params()
@export_group("Look override (this node only)")
## Optional per-instance look, over the player's skin: a timeline sets its owner's skin here, and
## a Card scene can preview a look with it.
@export var card_look: CardLook = null:
	set(value):
		if value == card_look:
			return
		if Engine.is_editor_hint():
			_watch_resource(card_look, false)
			_watch_resource(value, true)
		card_look = value
		if is_node_ready():
			_apply_theme_layout()
@export_group("Juice override (this node only)")
## Overrides the project juice profile for this card; empty uses `data/juice/default.tres`.
@export var juice: JuiceProfile
@export_group("")

var card_data: Card = null
var is_hovered: bool = false
var is_flipping: bool = false

var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview, _preview_replay)
## Preview only: the card is held up as by a drag (see `set_drag_lift`).
var _preview_lifted: bool = false

@onready var shadow_panel: Panel = %ShadowPanel
@onready var card_back: PanelContainer = %CardBack

# Default (comic) front.
@onready var card_surface: Control = %CardSurface
@onready var cover_frame_outer: Control = %CoverFrameOuter if has_node("%CoverFrameOuter") else null
## Positions the year label and pops with the verdict. The banner itself is painted by the
## neo front shader: this node draws nothing.
@onready var year_banner: Control = %YearBanner
@onready var year_lbl: Label = %YearLabel
@onready var title_lbl: Label = %TitleLabel
@onready var artist_lbl: Label = %ArtistLabel
@onready var title_clip: Control = %TitleClip
@onready var artist_clip: Control = %ArtistClip
## The icon of the genre badge; the disc under it is painted by the neo front shader.
@onready var genre_badge: TextureRect = %GenreBadge if has_node("%GenreBadge") else null
## The tick or cross of a verdict, so it does not rest on colour alone (`CardLook.verdict_mark_rect`).
@onready var verdict_mark: VerdictMark = %VerdictMark if has_node("%VerdictMark") else null

# Retro (vintage sleeve) front. Absent from scenes that predate it, hence the guards.

@onready var retro_cover: Control = %CoverFrame if has_node("%CoverFrame") else null
## Transparent overlay with the wear pass of the front shader. Absent in older scenes.
@onready var retro_wear: ColorRect = %RetroWear if has_node("%RetroWear") else null

## Motion tracking for reactive foil shaders
var _last_global_pos: Vector2 = Vector2.ZERO
var _foil_velocity: Vector2 = Vector2.ZERO
var _foil_motion_offset: Vector2 = Vector2.ZERO
var _foil_light_pos: Vector2 = Vector2(0.5, 0.38)
var _foil_time: float = 0.0
var _foil_light_time: float = 0.0
var _is_drag_lifted: bool = false

@onready var flip_lbl: Label = %FlipLabel if has_node("%FlipLabel") else null

var _shadow_offset: Vector2 = Vector2.ZERO
var _pop_tween: Tween = null
var _hover_glow_tween: Tween = null
var _verdict_blend_tween: Tween = null
var _art_request_url: String = ""
var _cover_hidden: bool = false

## True while the active theme uses the vintage sleeve front.
var _using_retro: bool = false

## Marquee state, keyed by the Label it drives. Each label lives inside a clipping
## Control (created at runtime) that fixes the visible width; the label itself is
## sized to its text and slid along `position.x`, so the text is never truncated by
## substring tricks.
var _marquees: Dictionary = {}

func _ready() -> void:
	# Ensure pivot is centered for juicy flips and scale pops
	pivot_offset = size * 0.5
	item_rect_changed.connect(_on_item_rect_changed)
	gui_input.connect(_on_gui_input)
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)

	if year_banner != null:
		year_banner.resized.connect(func() -> void:
			year_banner.pivot_offset = year_banner.size * 0.5
		)

	_set_shadow_offset(_fx().shadow_rest)
	_setup_marquees()

	# The wear overlay follows the retro front, and the shader needs the real pixel size of
	# the front and the cover rect, which containers only settle after their layout pass.
	if card_surface != null:
		card_surface.resized.connect(_sync_front_params)
	if card_back != null:
		card_back.resized.connect(_sync_back_card_size)
	if retro_cover != null:
		retro_cover.resized.connect(_sync_front_params)

	# The look is the player's skin and the labels' fonts come from the theme: both can change at
	# runtime (Settings), so react to them instead of reading them once.
	var theme_manager: Node = get_node_or_null("/root/ThemeManager")
	if theme_manager != null and theme_manager.has_signal("theme_changed"):
		theme_manager.theme_changed.connect(_on_look_changed)
	var skins: Node = get_node_or_null("/root/CardSkins")
	if skins != null and skins.has_signal("skin_changed"):
		skins.skin_changed.connect(_on_look_changed)
	_apply_theme_layout()

	# In the editor _process polls the look for edits (see _poll_look).
	set_process(Engine.is_editor_hint())
	_update_visuals()
	_preview.sync(preview_enabled)

func setup(p_card: Card, revealed: bool = false) -> void:
	card_data = p_card
	is_revealed = revealed
	if card_data != null and card_data.foil_pattern >= 0:
		foil_enabled = true
		foil_pattern = card_data.foil_pattern as CardFoilProfile.Pattern
	elif card_data != null and card_data.foil_pattern < 0:
		foil_enabled = false
	# Cards are reused (mystery card): start every setup from the neutral banner.
	_art_request_url = ""
	if is_inside_tree():
		_reset_banners()
		_sync_cover_texture(null)
	_update_natural_rotation()
	_update_visuals()

func set_natural_rotation(deg: float) -> void:
	if not JuiceProfile.resolve(juice).table.rotation_enabled:
		deg = 0.0
	natural_rotation = deg
	if not is_flipping:
		rotation_degrees = deg

func _update_natural_rotation() -> void:
	var max_v: float = JuiceProfile.resolve(juice).table.max_variation()
	if not micro_rotation_enabled or max_v <= 0.0:
		natural_rotation = 0.0
		rotation_degrees = 0.0
		return
	if natural_rotation != 0.0:
		if not is_flipping:
			rotation_degrees = natural_rotation
		return
	var seed_val: int = 0
	if card_data != null:
		seed_val = (card_data.year * 31) ^ card_data.title.hash() ^ card_data.artist.hash()
	else:
		seed_val = int(get_instance_id())
	var pseudo: float = sin(float(seed_val) * 12.9898)
	var sign_val: float = 1.0 if pseudo >= 0.0 else -1.0
	var min_v: float = max_v * 0.5
	natural_rotation = sign_val * (min_v + absf(pseudo) * (max_v - min_v))
	if not is_flipping:
		rotation_degrees = natural_rotation

func reveal(animated: bool = true) -> void:
	if is_revealed:
		return
	is_revealed = true
	if animated:
		_update_art()
		flip_to_front()
	else:
		_update_visuals()

func flip_to_front() -> void:
	is_revealed = true
	_flip(true)

func flip_to_back() -> void:
	is_revealed = false
	_flip(false)

## Optional: tint the year banner green/pink and give it an elastic pop.
## Call it right after reveal() once the verdict is known, e.g. in GameScene:
## mystery_card.show_verdict(is_valid)
## The "click to flip" tag is only true where a click really reveals the card, so the
## owner of the card decides when it shows.
func set_flip_hint_visible(show_hint: bool) -> void:
	var tag: Control = get_node_or_null("CardBack/BackMargin/BackVBox/FlipTag") as Control
	if tag:
		tag.visible = show_hint

func show_verdict(is_correct: bool) -> void:
	var fx: CardJuice = _fx()
	# The shape says what the colour says; it pops with the banner (`_set_banner_pop`).
	if verdict_mark != null:
		verdict_mark.visible = _look != null and _look.verdict_mark_rect.has_area()
		verdict_mark.show_mark(is_correct)
	if _using_retro:
		for mat: ShaderMaterial in [_front_material, _wear_material]:
			if mat != null:
				mat.set_shader_parameter(&"verdict_mode", 1 if is_correct else 2)
				mat.set_shader_parameter(&"verdict_blend", 0.0)
		_tween_retro_uniform(&"verdict_blend", 1.0, fx.verdict_blend.duration, fx.verdict_blend.transition, fx.verdict_blend.easing)
	if year_banner == null:
		return
	if _pop_tween and _pop_tween.is_valid():
		_pop_tween.kill()
	if _front_material != null:
		_front_material.set_shader_parameter(&"banner_verdict", 1 if is_correct else 2)
	year_banner.pivot_offset = year_banner.size * 0.5
	_set_banner_pop(fx.verdict_from_scale)
	_pop_tween = create_tween()
	if is_flipping and fx.verdict_flip_wait > 0.0:
		_pop_tween.tween_interval(fx.verdict_flip_wait) # wait for the face to open
	_pop_tween.tween_method(_set_banner_pop, fx.verdict_from_scale, 1.0, fx.verdict_pop.duration) \
		.set_trans(fx.verdict_pop.transition).set_ease(fx.verdict_pop.easing).set_delay(fx.verdict_pop.delay)

## The banner pops as one piece: the shader's block and the label that sits on it.
func _set_banner_pop(value: float) -> void:
	if _front_material != null:
		_front_material.set_shader_parameter(&"banner_scale", value)
	if year_banner != null:
		year_banner.scale = Vector2(value, value)
	if verdict_mark != null:
		verdict_mark.pivot_offset = verdict_mark.size * 0.5
		verdict_mark.scale = Vector2(value, value)

func _flip(to_front: bool) -> void:
	is_flipping = true
	var rest: Vector2 = _rest_scale()
	var fx: CardJuice = _fx()
	# Same channel as the hover scale: the flip replaces a running hover tween, and vice versa.
	var tween: Tween = Juice.begin(self, &"scale")
	# Step 1: Scale X to 0 (card looks like rotating away in 3D)
	fx.flip_squash.tween_property(tween, self, ^"scale:x", 0.0)
	tween.tween_callback(func() -> void:
		card_surface.visible = to_front
		card_back.visible = not to_front
		if retro_wear != null:
			retro_wear.visible = to_front and _using_retro
		_sync_foil_visibility()
		_play_card_sfx()
	)
	# Step 2: Flip face open with a Balatro scale pop, settling to rest scale
	fx.flip_open.tween_property(tween, self, ^"scale", rest * fx.flip_open_scale)
	fx.flip_settle.tween_property(tween, self, ^"scale", rest)
	tween.tween_callback(func() -> void:
		is_flipping = false
	)

func _play_card_sfx() -> void:
	if Engine.has_singleton("SoundManager"):
		var sm = Engine.get_singleton("SoundManager")
		if sm and sm.has_method("play_card_place"):
			sm.play_card_place()
	elif has_node("/root/SoundManager"):
		var sm = get_node("/root/SoundManager")
		if sm and sm.has_method("play_card_place"):
			sm.play_card_place()

func _update_visuals() -> void:
	if not is_inside_tree():
		return

	_refresh_front_visibility()
	_apply_wear_seed()
	_sync_foil_params()

	# Labels follow the data at all times, never the scene's placeholder text. The front
	# stays hidden until the flip, so a stale label showed for a moment at every reveal:
	# each card flashed the authored year before its own. Both fronts carry the data so
	# whichever one the theme shows is correct.
	# Sample credits in the scene editor, so the layout can be judged on real-looking text.
	var sample: bool = card_data == null and (Engine.is_editor_hint() or preview_enabled)
	var year_text: String = str(card_data.year) if card_data else (str(preview_year) if sample else "")
	var title_text: String = card_data.title if card_data else (preview_title if sample else "")
	var artist_text: String = card_data.artist if card_data else (preview_artist if sample else "")
	_set_label_text(year_lbl, year_text)
	_set_label_text(title_lbl, title_text)
	_set_label_text(artist_lbl, artist_text)
	_apply_genre_badge()

	# Reset the marquee whenever the underlying text changes.
	_stop_all_marquees()

	if card_data and is_revealed:
		_update_art()
	elif card_data == null and (Engine.is_editor_hint() or preview_enabled):
		_update_art()

## Loads the cover through the ArtCache autoload. The art is requested only once the
## card is revealed (anti-spoiler) and only if Card exposes an `art_url` property.
## Without a URL, or while loading, the default vinyl texture stays visible.
func _update_art() -> void:
	if _cover_hidden:
		return
	if card_data != null and is_revealed and ("art_url" in card_data):
		var url: String = str(card_data.art_url)
		if not url.is_empty():
			var art_cache: Node = get_node_or_null("/root/ArtCache")
			if art_cache != null:
				_art_request_url = url
				if art_cache.has_art(url):
					_sync_cover_texture(art_cache.get_cached_art(url))
					return
				art_cache.load_art_async(url, func(tex: Texture2D) -> void:
					# The card may have been reused for another track while the download ran.
					if is_instance_valid(self) and tex != null and _art_request_url == url:
						_sync_cover_texture(tex)
				)
				return
	if preview_cover != null and (Engine.is_editor_hint() or preview_enabled):
		_sync_cover_texture(preview_cover)
	else:
		_sync_cover_texture(null)

## Hides the album cover behind the default vinyl (the *Copertine al Buio* power) and brings
## it back.
func set_cover_hidden(hidden: bool) -> void:
	if hidden == _cover_hidden:
		return
	_cover_hidden = hidden
	if hidden:
		_art_request_url = ""
		_sync_cover_texture(null)
	else:
		_update_art()

## --- Front selection ------------------------------------------------------

## The theme or the local skin changed (a card with its own `card_look` keeps it).
func _on_look_changed(_name: Variant) -> void:
	_apply_theme_layout()
	_reset_banners()
	_update_visuals()

func _apply_theme_layout() -> void:
	_look = _resolve_look()
	# The look decides the layout: a look with a wear pass is the vintage sleeve, any other is
	# the comic front. The theme name is never consulted here, so a new theme only needs a look.
	_using_retro = _look != null and _look.wear_material != null
	_rebuild_materials()
	_refresh_front_visibility()
	_apply_back_look()
	_apply_front_look()
	if _look != null:
		if _using_retro:
			_apply_retro_geometry()
		else:
			_apply_neo_geometry()
	_apply_text_styles()
	_update_visuals()

## This node's own override, else the player's card skin. The autoloads do not exist in the
## editor, so there the catalogue is read straight from its file and its default skin is used: the
## editor card is the same card the game shows to a player who never chose a skin.
func _resolve_look() -> CardLook:
	if card_look != null:
		return card_look
	var skins: Node = get_node_or_null("/root/CardSkins")
	if skins != null and skins.has_method("local_look"):
		return skins.local_look()
	var catalog: CardSkinCatalog = load("res://data/card_skins/catalog.tres") as CardSkinCatalog
	var fallback: CardSkin = catalog.default_skin() if catalog != null else null
	if fallback != null and fallback.look != null:
		return fallback.look
	return load("res://data/card_looks/neo.tres") as CardLook

## Every card owns copies of the look's materials (see the `_front_material` comment). In the
## editor the look and its materials are watched, so tuning a colour in the inspector repaints
## the card on the spot: the copy is rebuilt from the edited original.
func _rebuild_materials() -> void:
	_front_material = _instance_material(_look.front_material) if _look != null else null
	_back_material = _instance_material(_look.back_material) if _look != null else null
	_wear_material = _instance_material(_look.wear_material) if _look != null else null
	if Engine.is_editor_hint():
		_rewatch_look_resources()

func _instance_material(source: ShaderMaterial) -> ShaderMaterial:
	return source.duplicate() as ShaderMaterial if source != null else null

var _watched: Array[Resource] = []
var _rebuild_queued: bool = false

func _watch_resource(res: Resource, connect_it: bool) -> void:
	if res == null:
		return
	if connect_it and not res.changed.is_connected(_on_look_resource_changed):
		res.changed.connect(_on_look_resource_changed)
	elif not connect_it and res.changed.is_connected(_on_look_resource_changed):
		res.changed.disconnect(_on_look_resource_changed)

func _rewatch_look_resources() -> void:
	for res: Resource in _watched:
		_watch_resource(res, false)
	_watched.clear()
	if _look != null:
		_watched = [_look, _look.front_material, _look.back_material, _look.wear_material]
		for fp: CardFoilProfile in _look.foil_presets:
			if fp != null:
				_watched.append(fp)
	if foil_profile != null:
		_watched.append(foil_profile)
	for res: Resource in _watched:
		_watch_resource(res, true)

## The editor saves whatever a @tool script sets on the scene's nodes. The materials are
## per-card runtime copies of the look's, so they must never be written into `Card.tscn`: drop
## them for the save and restore them right after.
func _notification(what: int) -> void:
	if not Engine.is_editor_hint():
		return
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		# A preview leaves hover, lift and pop on saved properties (scale, z_index): settle them.
		if preview_enabled:
			_preview_settle()
		for node: CanvasItem in [card_surface, card_back, retro_wear]:
			if node != null:
				node.material = null
		# The text style and text foil material are applied in code too: keep them out of the scene file.
		for label: Label in [year_lbl, title_lbl, artist_lbl]:
			if label != null:
				label.material = null
			_clear_text_style(label)
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		_apply_theme_layout.call_deferred()

## The inspector does not reliably emit `changed` when a plain property of the look is edited
## (only materials do), so the editor card also compares a signature of the look every frame.
var _look_signature: int = 0

func _property_values(res: Resource) -> Array:
	var values: Array = []
	for prop: Dictionary in res.get_property_list():
		if int(prop.usage) & PROPERTY_USAGE_STORAGE and prop.name != "script":
			values.append(res.get(prop.name))
	return values

func _poll_look() -> void:
	if not is_inside_tree():
		return
	if _look == null:
		_apply_theme_layout()
		return
	var values: Array = _property_values(_look)
	for style: CardTextStyle in [_look.year_style, _look.title_style, _look.artist_style]:
		if style != null:
			values.append_array(_property_values(style))
	for fp: CardFoilProfile in _look.foil_presets:
		if fp != null:
			values.append_array(_property_values(fp))
	if foil_profile != null:
		values.append_array(_property_values(foil_profile))
	var signature: int = hash(values)
	if signature != _look_signature:
		_look_signature = signature
		_on_look_resource_changed()

func _on_look_resource_changed() -> void:
	if _rebuild_queued or not Engine.is_editor_hint() or not is_inside_tree():
		return
	_rebuild_queued = true
	(func() -> void:
		_rebuild_queued = false
		_apply_theme_layout()
		queue_redraw()
	).call_deferred()

func _refresh_front_visibility() -> void:
	# A card in the scene editor has no data and is never revealed: show the face the artist
	# is working on (see `preview_front`) instead of always the back.
	var front: bool = is_revealed or ((Engine.is_editor_hint() or preview_enabled) and preview_front)
	card_surface.visible = front
	card_back.visible = not front
	if retro_wear != null:
		retro_wear.visible = front and _using_retro
	_sync_process_state()

## Both themes draw their own back: the shader replaces the `CardBack` stylebox entirely.
func _apply_back_look() -> void:
	if card_back == null:
		return
	card_back.material = _back_material
	_apply_wear_seed()
	_sync_back_card_size()

## The shader normalises on `card_size`, so it has to know the real pixel size of the node
## it draws. It comes from the card's own size because the card is scaled, not resized.
func _sync_back_card_size() -> void:
	if card_back == null:
		return
	var mat: ShaderMaterial = _back_material
	if mat == null:
		return
	var back_size: Vector2 = card_back.size if card_back.size.x > 0.0 and card_back.size.y > 0.0 else size
	mat.set_shader_parameter(&"card_size", back_size)
	# One silhouette for every face: the look's radius (design units) goes to all of them.
	if _look != null:
		mat.set_shader_parameter(&"corner_radius", _look.corner_radius)
		# The neo back wears the front's wedge colour: one object, turned over.
		if not _using_retro:
			mat.set_shader_parameter(&"wedge_color", _look.wedge_color)

## Pass 1 goes on the card surface, the optional pass 2 (wear) on `RetroWear`.
func _apply_front_look() -> void:
	if card_surface != null:
		card_surface.material = _front_material
	if retro_wear != null:
		retro_wear.material = _wear_material
	_apply_wear_seed()
	_sync_cover_texture(null)
	if _using_retro:
		for mat: ShaderMaterial in [_front_material, _wear_material]:
			if mat != null:
				mat.set_shader_parameter(&"hover_glow", 0.0)
				mat.set_shader_parameter(&"verdict_blend", 0.0)
				mat.set_shader_parameter(&"verdict_mode", 0)
		_sync_front_params()
	else:
		_apply_neo_geometry()
	if cover_frame_outer != null:
		cover_frame_outer.visible = _using_retro

func _apply_retro_geometry() -> void:
	if _look == null:
		return
	var u: float = size.x / 500.0 if size.x > 0.0 else 0.28
	_set_control_rect_from_design(year_banner, _look.year_text_rect, u)
	_set_control_rect_from_design(verdict_mark, _look.verdict_mark_rect, u)
	# Cover frames expand ~3 px (10.7 design units) around the art area.
	var cover_px: Rect2 = _look.to_pixel_rect(_look.cover_rect, size.x if size.x > 0.0 else 140.0)
	var frame_inset: float = _look.cover_frame_thickness * u
	var outer_rect := Rect2(cover_px.position - Vector2(frame_inset, frame_inset), cover_px.size + Vector2(frame_inset * 2.0, frame_inset * 2.0))
	_set_control_rect(cover_frame_outer, outer_rect)
	_set_control_rect_from_design(artist_clip, _look.artist_text_rect, u)
	_set_control_rect_from_design(title_clip, _look.title_text_rect, u)
	_apply_text_alignment()
	_sync_front_params.call_deferred()

func _set_control_rect_from_design(node: Control, design_rect: Rect2, u: float) -> void:
	if node == null:
		return
	_set_control_rect(node, Rect2(design_rect.position * u, design_rect.size * u))

func _set_control_rect(node: Control, rect: Rect2) -> void:
	if node == null:
		return
	node.offset_left = rect.position.x
	node.offset_top = rect.position.y
	node.offset_right = rect.position.x + rect.size.x
	node.offset_bottom = rect.position.y + rect.size.y

## Same seed on every card surface (the retro back, paper and wear passes, and the neo back):
## the card wears the same on both sides. It comes from the card data, so it differs per song
## but is identical on every peer, the same way the note pips are seeded. Without data (no
## card yet) it is constant. On the neo back it only drives the tiny hand-cut wobble of the
## wedges.
func _apply_wear_seed() -> void:
	var seed_val: int = 0
	if card_data:
		seed_val = absi(card_data.title.hash() ^ card_data.artist.hash() ^ card_data.year)
	var seed_f: float = float(seed_val % 1000) / 100.0
	for mat: ShaderMaterial in [_back_material, _front_material, _wear_material]:
		if mat != null:
			mat.set_shader_parameter(&"paper_seed", seed_f)

## The shader normalises on `card_size` (pixels of the front, not scaled) and needs the cover
## rect in the front's local space to go easy on the album art.
func _tween_retro_uniform(param: StringName, target_value: float, duration: float,
		transition: Tween.TransitionType = Tween.TRANS_LINEAR, easing: Tween.EaseType = Tween.EASE_IN_OUT) -> void:
	if _hover_glow_tween != null and param == &"hover_glow" and _hover_glow_tween.is_valid():
		_hover_glow_tween.kill()
	if _verdict_blend_tween != null and param == &"verdict_blend" and _verdict_blend_tween.is_valid():
		_verdict_blend_tween.kill()
	var materials: Array[ShaderMaterial] = [_front_material, _wear_material]
	# Determine start value.
	var start_value := 0.0
	if materials.size() > 0 and materials[0] != null:
		start_value = float(materials[0].get_shader_parameter(param))
	var tween := create_tween()
	if param == &"hover_glow":
		_hover_glow_tween = tween
	else:
		_verdict_blend_tween = tween
	tween.tween_method(func(v: float) -> void:
		for mat: ShaderMaterial in materials:
			if mat != null:
				mat.set_shader_parameter(param, v)
	, start_value, target_value, duration).set_trans(transition).set_ease(easing)

## The cover goes to every pass that samples it. Null clears it (a reused card must not show
## the previous track's art).
func _sync_cover_texture(tex: Texture2D) -> void:
	for mat: ShaderMaterial in [_front_material, _wear_material]:
		if mat != null:
			mat.set_shader_parameter(&"cover_texture", tex)
			mat.set_shader_parameter(&"has_cover", tex != null)

func _apply_neo_geometry() -> void:
	if _look == null or card_surface == null:
		return
	var u: float = size.x / 500.0 if size.x > 0.0 else 0.28
	_set_control_rect_from_design(year_banner, _look.year_text_rect, u)
	_set_control_rect_from_design(verdict_mark, _look.verdict_mark_rect, u)
	_set_control_rect_from_design(title_clip, _look.title_text_rect, u)
	_set_control_rect_from_design(artist_clip, _look.artist_text_rect, u)
	_apply_text_alignment()
	_sync_neo_params()

## Font, size, colour and outline come from the look's `CardTextStyle`s, applied to the labels
## as theme overrides in code (the scene carries none). A missing style leaves the theme role.
func _apply_text_styles() -> void:
	_apply_text_style(year_lbl, _look.year_style if _look != null else null)
	_apply_text_style(title_lbl, _look.title_style if _look != null else null)
	_apply_text_style(artist_lbl, _look.artist_style if _look != null else null)

func _apply_text_style(label: Label, style: CardTextStyle) -> void:
	if label == null:
		return
	if style == null:
		_clear_text_style(label)
		return
	var scale_ratio: float = (size.x / 140.0) if size.x > 0.0 else 1.0
	label.add_theme_font_size_override(&"font_size", maxi(4, roundi(float(style.font_size) * scale_ratio)))
	label.add_theme_color_override(&"font_color", style.font_color)
	label.add_theme_constant_override(&"outline_size", roundi(float(style.outline_size) * scale_ratio))
	label.add_theme_color_override(&"font_outline_color", style.outline_color)
	if style.font != null:
		label.add_theme_font_override(&"font", style.font)
	else:
		label.remove_theme_font_override(&"font")

func _clear_text_style(label: Label) -> void:
	if label == null:
		return
	label.remove_theme_font_size_override(&"font_size")
	label.remove_theme_color_override(&"font_color")
	label.remove_theme_constant_override(&"outline_size")
	label.remove_theme_color_override(&"font_outline_color")
	label.remove_theme_font_override(&"font")

func _apply_text_alignment() -> void:
	if _look == null:
		return
	_set_label_alignment(year_lbl, _look.year_h_align, _look.year_v_align)
	_set_label_alignment(title_lbl, _look.title_h_align, _look.title_v_align)
	_set_label_alignment(artist_lbl, _look.artist_h_align, _look.artist_v_align)

func _set_label_alignment(label: Label, h: HorizontalAlignment, v: VerticalAlignment) -> void:
	if label == null:
		return
	label.horizontal_alignment = h
	label.vertical_alignment = v
	if _marquees.has(label):
		(_marquees[label] as Marquee).rest_alignment = h

func _sync_neo_params() -> void:
	if _front_material == null or _look == null or card_surface == null:
		return
	var width: float = size.x if size.x > 0.0 else (card_surface.size.x if card_surface.size.x > 0.0 else 140.0)
	_front_material.set_shader_parameter(&"card_size", Vector2(width, width * 1.5))
	var cover_px: Rect2 = _look.to_pixel_rect(_look.cover_rect, width)
	_front_material.set_shader_parameter(&"cover_rect", Vector4(cover_px.position.x, cover_px.position.y, cover_px.size.x, cover_px.size.y))
	var banner_px: Rect2 = _look.to_pixel_rect(_look.year_banner_rect, width)
	_front_material.set_shader_parameter(&"banner_rect", Vector4(banner_px.position.x, banner_px.position.y, banner_px.size.x, banner_px.size.y))
	_front_material.set_shader_parameter(&"card_corner_radius", _look.corner_radius)
	_front_material.set_shader_parameter(&"cover_corner_radius", _look.cover_corner_radius)
	_front_material.set_shader_parameter(&"wedge_color", _look.wedge_color)
	_front_material.set_shader_parameter(&"banner_color", _look.banner_color)
	_front_material.set_shader_parameter(&"badge_color", _look.genre_badge_color)
	_apply_genre_badge()

## The badge of the card's genre family (`GenreCatalog.head`): the disc painted by the front
## shader (the neo one and the vintage one both take `badge_rect` / `badge_color`), the icon on it.
## None on a look without `genre_badge_rect`, or for a genre that names no family. Like the
## credits, it is on the front only, so it never shows before the reveal.
func _apply_genre_badge() -> void:
	if genre_badge == null:
		return
	var sample: bool = card_data == null and (Engine.is_editor_hint() or preview_enabled)
	var genre: String = card_data.genre if card_data else (preview_genre if sample else "")
	var icon: Texture2D = GenreCatalog.icon(GenreCatalog.head(genre))
	var shown: bool = icon != null and _look != null and _look.genre_badge_rect.has_area()
	genre_badge.visible = shown
	genre_badge.texture = icon if shown else null
	var width: float = size.x if size.x > 0.0 else 140.0
	var badge_px: Rect2 = _look.to_pixel_rect(_look.genre_badge_rect, width) if shown else Rect2()
	if shown:
		var side: float = minf(badge_px.size.x, badge_px.size.y)
		var inset: float = _look.genre_icon_inset * width / 500.0
		var disc := Rect2(badge_px.get_center() - Vector2(side, side) * 0.5, Vector2(side, side))
		_set_control_rect(genre_badge, disc.grow(-inset))
		genre_badge.modulate = _look.genre_icon_color
	if _front_material != null:
		_front_material.set_shader_parameter(&"badge_rect", Vector4(badge_px.position.x, badge_px.position.y, badge_px.size.x, badge_px.size.y))
		if _look != null:
			_front_material.set_shader_parameter(&"badge_color", _look.genre_badge_color)

## The vintage sleeve's geometry, all from the look: the cover frame is the look's `cover_rect`, the
## two concentric rings the shader draws sit on and just outside it (`cover_frame_thickness` apart),
## and the art fills what is left inside. No theme stylebox takes part, so the sleeve looks the
## same under every UI theme.
func _sync_front_params() -> void:
	if not _using_retro or card_surface == null or _look == null:
		return
	var width: float = card_surface.size.x if card_surface.size.x > 0.0 else 140.0
	var frame_px: Rect2 = _look.to_pixel_rect(_look.cover_rect, width)
	var art_px: Rect2 = frame_px.grow(-_look.cover_frame_thickness * width / 500.0)
	var note_px: Rect2 = _look.to_pixel_rect(_look.note_pip_rect, width)
	for mat: ShaderMaterial in [_front_material, _wear_material]:
		if mat == null:
			continue
		mat.set_shader_parameter(&"card_size", card_surface.size)
		mat.set_shader_parameter(&"cover_rect", Vector4(art_px.position.x, art_px.position.y, art_px.size.x, art_px.size.y))
		mat.set_shader_parameter(&"frame_rect", Vector4(frame_px.position.x, frame_px.position.y, frame_px.size.x, frame_px.size.y))
		mat.set_shader_parameter(&"frame_thickness", _look.cover_frame_thickness)
		mat.set_shader_parameter(&"note_pip_rect", Vector4(note_px.position.x, note_px.position.y, note_px.size.x, note_px.size.y))

## A reused card starts every setup from the neutral banner.
func _reset_banners() -> void:
	if _pop_tween and _pop_tween.is_valid():
		_pop_tween.kill()
	if _front_material != null:
		_front_material.set_shader_parameter(&"banner_verdict", 0)
	if verdict_mark != null:
		verdict_mark.clear()
	_set_banner_pop(1.0)

func _set_label_text(label: Label, text: String) -> void:
	if label == null:
		return
	label.text = text
	if _marquees.has(label):
		(_marquees[label] as Marquee).full_text = text

# Hover feedback uses scale, the hard shadow and the golden rim only: translating the
# card would override the position owned by the parent container and break its slot.

func _rest_scale() -> Vector2:
	return Vector2.ONE * _fx().hover.scale if is_hovered and hover_scale_enabled else Vector2.ONE

func _fx() -> CardJuice:
	return JuiceProfile.resolve(juice).card

func _set_shadow_offset(off: Vector2) -> void:
	_shadow_offset = off
	if shadow_panel == null:
		return
	shadow_panel.offset_left = off.x
	shadow_panel.offset_right = off.x
	shadow_panel.offset_top = off.y
	shadow_panel.offset_bottom = off.y

func _tween_shadow(target: Vector2, spec: TweenSpec) -> void:
	Juice.begin(self, &"shadow").tween_method(_set_shadow_offset, _shadow_offset, target, spec.duration) \
		.set_trans(spec.transition).set_ease(spec.easing).set_delay(spec.delay)

func _tween_rotation(target_deg: float, duration: float) -> void:
	if _rotation_tween and _rotation_tween.is_valid():
		_rotation_tween.kill()
	_rotation_tween = create_tween()
	_rotation_tween.tween_property(self, "rotation_degrees", target_deg, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _on_mouse_entered() -> void:
	is_hovered = true
	z_index = 10
	var fx: CardJuice = _fx()
	_tween_shadow(fx.hover.shadow_offset, fx.shadow_enter)
	if not is_flipping and hover_scale_enabled:
		Juice.hover_in(self, fx.hover)
	# Retro interactive rim is shader-driven.
	if _using_retro:
		_tween_retro_uniform(&"hover_glow", 1.0, fx.hover.enter.duration)

	# Scroll only the labels that are wider than the card's text area. Labels of the
	# hidden front report no width, so they stay still.
	for label: Label in _marquees:
		_start_marquee_if_needed(label)

func _on_mouse_exited() -> void:
	is_hovered = false
	z_index = 0
	var fx: CardJuice = _fx()
	_tween_shadow(fx.shadow_rest, fx.shadow_exit)
	if not is_flipping and hover_scale_enabled:
		Juice.hover_out(self, fx.hover)
	if _using_retro:
		_tween_retro_uniform(&"hover_glow", 0.0, fx.hover.exit.duration)

	# Snap both labels back to the resting layout.
	_stop_all_marquees()

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		_poll_look()
	if _is_foil_active() and (card_surface != null and card_surface.visible):
		_update_foil_reactivity(delta)
	# Enabled only while a label is actually marqueeing (see _start/_stop_marquee).
	for label: Label in _marquees:
		var marquee: Marquee = _marquees[label]
		if marquee.active and is_instance_valid(label):
			_update_marquee(label, marquee, delta)

func _update_marquee(label: Label, marquee: Marquee, delta: float) -> void:
	if label == null:
		marquee.active = false
		return

	# Pause at either end before reversing direction.
	if marquee.pause > 0.0:
		marquee.pause -= delta
		return

	marquee.pos += MARQUEE_SPEED * delta * float(marquee.dir)
	if marquee.pos <= marquee.travel:
		marquee.pos = marquee.travel
		marquee.dir = 1
		marquee.pause = MARQUEE_PAUSE
	elif marquee.pos >= 0.0:
		marquee.pos = 0.0
		marquee.dir = -1
		marquee.pause = MARQUEE_PAUSE
	label.position.x = marquee.pos
	if _text_foil_materials.has(label) and label.material != null:
		var parent_ctrl: Control = label.get_parent_control()
		var offset: Vector2 = (parent_ctrl.position if parent_ctrl != null else Vector2.ZERO) + label.position
		(label.material as ShaderMaterial).set_shader_parameter(&"label_offset", offset)

func _on_item_rect_changed() -> void:
	pivot_offset = size * 0.5
	_sync_back_card_size()
	if _using_retro and _look != null:
		_apply_retro_geometry()
	elif (not _using_retro) and _look != null:
		_apply_neo_geometry()
	_apply_text_styles()
	_sync_front_params()
	_sync_foil_params()
	for label: Label in _marquees:
		var marquee: Marquee = _marquees[label]
		if not marquee.active:
			_layout_marquee_label(label, marquee)

func _on_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return

	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
		return

	clicked.emit(self)


## --- Marquee ---------------------------------------------------------------
## Label has no horizontal scroll, so a long label is wrapped in a clipping Control
## and slid along `position.x` while the card is hovered. Short texts stay centred in
## the same clip; only texts wider than the card's text area scroll, ping-pong style.
## Both fronts register their labels, so whichever one the theme shows marquees too.

func _setup_marquees() -> void:
	for label: Label in [title_lbl, artist_lbl]:
		if label == null:
			continue
		var clip: Control = _marquee_clip_for(label)
		if clip == null:
			continue
		var marquee := Marquee.new()
		marquee.full_text = label.text
		# Remember how the scene wants a short label aligned: the comic front centres
		# its title/artist, the retro front keeps them flush left like a sleeve credit.
		marquee.rest_alignment = label.horizontal_alignment
		marquee.clip = clip
		_marquees[label] = marquee
		_layout_marquee_label(label, marquee)
		if marquee.clip != null:
			marquee.clip.resized.connect(_on_marquee_clip_resized)

func _marquee_clip_for(label: Label) -> Control:
	match label:
		title_lbl:
			return title_clip
		artist_lbl:
			return artist_clip
		_:
			return null

func _on_marquee_clip_resized() -> void:
	# Re-centre short labels after a layout pass, but never fight an active marquee.
	for label: Label in _marquees:
		var marquee: Marquee = _marquees[label]
		if not marquee.active:
			_layout_marquee_label(label, marquee)

func _start_marquee_if_needed(label: Label) -> void:
	var marquee: Marquee = _marquees.get(label)
	if marquee == null or marquee.clip == null:
		return

	# Always start from the resting look so a re-entry replays from the beginning.
	_stop_marquee(label, marquee)

	var text: String = marquee.full_text
	var font: Font = label.get_theme_font("font")
	if font == null or text.is_empty():
		return

	var font_size: int = label.get_theme_font_size("font_size")
	var text_width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var available: float = marquee.clip.size.x
	if available <= 0.0 or text_width <= available:
		return  # Nothing overflows: keep the centred resting text.

	# Scrolling shows the whole text: no ellipsis, and slack for the renderer (see MARQUEE_SLACK).
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	text_width += MARQUEE_SLACK
	label.size = Vector2(text_width, marquee.clip.size.y)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.position.x = 0.0

	marquee.active = true
	marquee.pos = 0.0
	marquee.dir = -1
	marquee.travel = available - text_width
	marquee.pause = MARQUEE_DELAY
	set_process(true)

func _stop_all_marquees() -> void:
	for label: Label in _marquees:
		_stop_marquee(label, _marquees[label])

func _stop_marquee(label: Label, marquee: Marquee) -> void:
	marquee.active = false
	_layout_marquee_label(label, marquee)
	for other: Label in _marquees:
		if (_marquees[other] as Marquee).active:
			return
	_sync_process_state()

func _layout_marquee_label(label: Label, marquee: Marquee) -> void:
	## Resting layout: the label is exactly as wide as its text and aligned the way its
	## role asks for (centre on the comic front, flush left on the retro front), or
	## pinned to the left edge when it overflows and the clip hides the excess.
	if label == null or marquee.clip == null:
		return

	label.text = marquee.full_text
	var font: Font = label.get_theme_font("font")
	if font == null:
		return

	var font_size: int = label.get_theme_font_size("font_size")
	# Keep the clip's height in step with the role: the two fronts use different fonts.
	marquee.clip.custom_minimum_size = Vector2(0.0, font.get_height(font_size))
	var text_width: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var available: float = marquee.clip.size.x

	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	if text_width > available:
		# Too long for the clip: at rest it ends in an ellipsis inside the clip's width, and
		# scrolls in full on hover.
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.size = Vector2(maxf(available, 1.0), marquee.clip.size.y)
		label.position.x = 0.0
		return
	# Fits: never trim. The label is a little wider than the measured text because the
	# renderer can lay glyphs out wider than `get_string_size` (scaled canvas, hinting), and a
	# label that is even one pixel short drops its last characters.
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	label.size = Vector2(text_width + MARQUEE_SLACK, marquee.clip.size.y)
	text_width += MARQUEE_SLACK
	if marquee.rest_alignment == HORIZONTAL_ALIGNMENT_LEFT:
		label.position.x = 0.0
	else:
		label.position.x = (available - text_width) * 0.5

func _draw() -> void:
	if not Engine.is_editor_hint() or not show_layout_guides or _look == null or size.x <= 0.0:
		return
	var _u: float = size.x / 500.0
	var col_cover := Color(0.0, 1.0, 1.0, 0.8)
	var col_year := Color(1.0, 1.0, 0.0, 0.8)
	var col_artist := Color(1.0, 0.0, 1.0, 0.8)
	var col_title := Color(0.0, 1.0, 0.0, 0.8)
	_draw_guide(_look.to_pixel_rect(_look.cover_rect, size.x), col_cover, "Cover")
	_draw_guide(_look.to_pixel_rect(_look.year_banner_rect, size.x), col_year * Color(1, 1, 1, 0.5), "Banner")
	_draw_guide(_look.to_pixel_rect(_look.year_text_rect, size.x), col_year, "Year")
	_draw_guide(_look.to_pixel_rect(_look.artist_text_rect, size.x), col_artist, "Artist")
	_draw_guide(_look.to_pixel_rect(_look.title_text_rect, size.x), col_title, "Title")
	if _look.genre_badge_rect.has_area():
		_draw_guide(_look.to_pixel_rect(_look.genre_badge_rect, size.x), col_cover * Color(1, 1, 1, 0.5), "Genre")
	if _look.verdict_mark_rect.has_area():
		_draw_guide(_look.to_pixel_rect(_look.verdict_mark_rect, size.x), col_year * Color(1, 1, 1, 0.5), "Verdict")

func _draw_guide(rect: Rect2, color: Color, text: String) -> void:
	draw_rect(rect, color, false, 1.0)
	draw_string(get_theme_font("font"), rect.position + Vector2(2, 10), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, color)

func set_drag_lift(lifted: bool) -> void:
	_is_drag_lifted = lifted
	var fx: CardJuice = _fx()
	_tween_shadow(fx.shadow_drag if lifted else (fx.hover.shadow_offset if is_hovered else fx.shadow_rest), fx.shadow_lift)


# --- Editor preview ---

func _preview_values() -> Array:
	return [preview_year, preview_artist, preview_title, preview_genre, preview_cover, preview_foil, preview_foil_pattern, foil_enabled, foil_pattern, foil_intensity, foil_sparkle, foil_mask_mode, foil_profile, foil_shimmer_speed, foil_light_speed]


## In the editor the sample credits are the preview values; in a run the card gets real data,
## exactly as a game scene sets it up.
func _apply_preview() -> void:
	if Engine.is_editor_hint():
		_update_visuals()
	else:
		var data := Card.new()
		data.year = preview_year
		data.artist = preview_artist
		data.title = preview_title
		data.genre = preview_genre
		if foil_enabled or preview_foil:
			data.foil_pattern = int(preview_foil_pattern if preview_foil else foil_pattern)
		setup(data, false)
	_preview_replay()


## The tilt and the resting shadow and scale were computed from the juice once; recompute them.
func _preview_replay() -> void:
	natural_rotation = 0.0
	_update_natural_rotation()
	var fx: CardJuice = _fx()
	_set_shadow_offset(fx.shadow_drag if _preview_lifted else (fx.hover.shadow_offset if is_hovered else fx.shadow_rest))
	if not is_flipping:
		Juice.stop(self, &"scale")
		scale = _rest_scale()


## Back to rest, without motion: no hover, no lift, no pop.
func _preview_settle() -> void:
	Juice.stop(self, &"scale")
	Juice.stop(self, &"shadow")
	is_hovered = false
	is_flipping = false
	_preview_lifted = false
	z_index = 0
	scale = Vector2.ONE
	_reset_banners()
	_set_shadow_offset(_fx().shadow_rest)
	_refresh_front_visibility()
	_sync_foil_visibility()


func _preview_flip() -> void:
	if not _preview.allows_action():
		return
	var to_front: bool = not preview_front
	if to_front:
		_reset_banners()
	_flip(to_front)
	preview_front = to_front


func _preview_toggle_hover() -> void:
	if not _preview.allows_action():
		return
	if is_hovered:
		_on_mouse_exited()
	else:
		_on_mouse_entered()


func _preview_verdict_right() -> void:
	_preview_verdict(true)


func _preview_verdict_wrong() -> void:
	_preview_verdict(false)


## A verdict lands on the open face, as in the game: a card still face down flips first.
func _preview_verdict(is_correct: bool) -> void:
	if not _preview.allows_action():
		return
	if not preview_front:
		_flip(true)
		preview_front = true
	show_verdict(is_correct)


func _preview_toggle_lift() -> void:
	if not _preview.allows_action():
		return
	_preview_lifted = not _preview_lifted
	set_drag_lift(_preview_lifted)


func _preview_cycle_foil() -> void:
	if not Engine.is_editor_hint() and not preview_enabled:
		return
	preview_foil = true
	preview_foil_pattern = ((int(preview_foil_pattern) + 1) % 10) as CardFoilProfile.Pattern
	_sync_foil_visibility()
	_sync_foil_params()


## --- Holographic Foil ------------------------------------------------------

func _is_foil_active() -> bool:
	var look_foil: bool = _look != null and _look.default_foil_enabled
	if Engine.is_editor_hint() or preview_enabled:
		return foil_enabled or preview_foil or look_foil
	return foil_enabled or (card_data != null and card_data.foil_pattern >= 0) or look_foil


func _sync_foil_visibility() -> void:
	_sync_process_state()
	_sync_foil_params()


func _resolve_default_look_foil_pattern() -> int:
	if _look != null and _look.default_foil_pattern >= 0:
		return clampi(_look.default_foil_pattern, 0, 9)
	if card_data != null:
		var h: int = absi((card_data.year * 31) ^ card_data.title.hash() ^ card_data.artist.hash())
		return h % 10
	var ph: int = absi((preview_year * 31) ^ preview_title.hash() ^ preview_artist.hash())
	return ph % 10


func _sync_foil_params() -> void:
	var active: bool = _is_foil_active()
	if _front_material != null:
		_front_material.set_shader_parameter(&"foil_active", active)
	if not active:
		for lbl: Label in [year_lbl, title_lbl, artist_lbl]:
			if lbl != null and lbl.material != null:
				lbl.material = null
		return
	if _look == null or _front_material == null:
		return

	var active_pattern: int = foil_pattern
	if not foil_enabled and (card_data == null or card_data.foil_pattern < 0) and _look.default_foil_enabled:
		active_pattern = _resolve_default_look_foil_pattern()
	if (Engine.is_editor_hint() or preview_enabled) and preview_foil:
		active_pattern = preview_foil_pattern

	var prof: CardFoilProfile = foil_profile
	if prof == null and _look != null:
		prof = _look.foil_preset_for(active_pattern)
	if prof == null:
		prof = CardFoilProfile.preset(active_pattern as CardFoilProfile.Pattern)

	var eff_mask: int = prof.mask_mode if foil_mask_mode == CardFoilProfile.MaskMode.FULL_CARD else foil_mask_mode
	var paper_w: float = prof.paper_foil
	var wedge_w: float = prof.wedge_foil
	var banner_w: float = prof.banner_foil
	var art_w: float = prof.art_foil
	var rim_w: float = prof.rim_foil
	var over_w: float = prof.over_glint
	var text_w: float = prof.text_foil

	if eff_mask == CardFoilProfile.MaskMode.ART_ONLY:
		paper_w = 0.0
		wedge_w = 0.0
		banner_w = 0.0
		art_w = maxf(prof.art_foil, 1.15)
		rim_w = 0.0
		over_w = 0.0
		text_w = 0.0
	elif eff_mask == CardFoilProfile.MaskMode.FRAME_ONLY:
		paper_w = maxf(prof.paper_foil, 0.95)
		wedge_w = maxf(prof.wedge_foil, 1.15)
		banner_w = maxf(prof.banner_foil, 0.85)
		art_w = 0.0
		over_w = 0.0
	elif eff_mask == CardFoilProfile.MaskMode.EXCLUDE_TEXT:
		paper_w = maxf(prof.paper_foil, 0.65)
		wedge_w = maxf(prof.wedge_foil, 1.0)
		banner_w = maxf(prof.banner_foil, 0.80)
		art_w = maxf(prof.art_foil, 1.0)
		rim_w = maxf(prof.rim_foil, 0.45)
		text_w = maxf(prof.text_foil, 1.15)

	# The pattern's own speed; the clock (`custom_time`) runs at the juice or per-card rate, so
	# the per-card override must not be applied here a second time.
	var eff_shimmer: float = prof.shimmer_speed

	_front_material.set_shader_parameter(&"foil_active", true)
	_front_material.set_shader_parameter(&"foil_pattern", active_pattern)
	_front_material.set_shader_parameter(&"foil_intensity", prof.intensity * foil_intensity)
	_front_material.set_shader_parameter(&"sparkle_intensity", prof.sparkle * foil_sparkle)
	_front_material.set_shader_parameter(&"pattern_scale", prof.pattern_scale)
	_front_material.set_shader_parameter(&"pattern_speed", prof.pattern_speed)
	_front_material.set_shader_parameter(&"shimmer_speed", eff_shimmer)
	_front_material.set_shader_parameter(&"foil_blend_mode", prof.blend_mode)
	_front_material.set_shader_parameter(&"foil_tint", prof.foil_tint)
	_front_material.set_shader_parameter(&"glint_color", prof.glint_color)
	_front_material.set_shader_parameter(&"rainbow_saturation", prof.rainbow_saturation)
	_front_material.set_shader_parameter(&"foil_contrast", prof.foil_contrast)
	_front_material.set_shader_parameter(&"foil_paper_weight", paper_w)
	_front_material.set_shader_parameter(&"foil_wedge_weight", wedge_w)
	_front_material.set_shader_parameter(&"foil_banner_weight", banner_w)
	_front_material.set_shader_parameter(&"foil_art_weight", art_w)
	_front_material.set_shader_parameter(&"foil_rim_weight", rim_w)
	_front_material.set_shader_parameter(&"foil_over_glint", over_w)

	var c_size: Vector2 = size if size.x > 0.0 else LayoutProfile.get_default().option_card_size()
	for lbl: Label in [year_lbl, title_lbl, artist_lbl]:
		if lbl == null:
			continue
		if text_w <= 0.001:
			lbl.material = null
			continue
		var t_mat: ShaderMaterial = _text_foil_materials.get(lbl) as ShaderMaterial
		if t_mat == null:
			t_mat = ShaderMaterial.new()
			t_mat.shader = TEXT_FOIL_SHADER
			_text_foil_materials[lbl] = t_mat
		lbl.material = t_mat
		var parent_ctrl: Control = lbl.get_parent_control()
		var offset: Vector2 = (parent_ctrl.position if parent_ctrl != null else Vector2.ZERO) + lbl.position
		t_mat.set_shader_parameter(&"label_offset", offset)
		t_mat.set_shader_parameter(&"card_size", c_size)
		t_mat.set_shader_parameter(&"foil_active", true)
		t_mat.set_shader_parameter(&"foil_text_weight", text_w)
		t_mat.set_shader_parameter(&"foil_pattern", active_pattern)
		t_mat.set_shader_parameter(&"foil_intensity", prof.intensity * foil_intensity)
		t_mat.set_shader_parameter(&"sparkle_intensity", prof.sparkle * foil_sparkle)
		t_mat.set_shader_parameter(&"pattern_scale", prof.pattern_scale)
		t_mat.set_shader_parameter(&"pattern_speed", prof.pattern_speed)
		t_mat.set_shader_parameter(&"shimmer_speed", eff_shimmer)
		t_mat.set_shader_parameter(&"foil_tint", prof.foil_tint)
		t_mat.set_shader_parameter(&"glint_color", prof.glint_color)
		t_mat.set_shader_parameter(&"rainbow_saturation", prof.rainbow_saturation)
		t_mat.set_shader_parameter(&"foil_contrast", prof.foil_contrast)


func _update_foil_reactivity(delta: float) -> void:
	var cur_pos: Vector2 = global_position
	var fx: CardJuice = _fx()
	var follow_spd: float = fx.foil_light_follow_speed
	var mot_react: float = fx.foil_motion_reactivity
	var drag_boost: float = fx.foil_drag_boost
	var tilt_react: float = fx.foil_tilt_reactivity

	var eff_shimmer: float = foil_shimmer_speed if foil_shimmer_speed >= 0.0 else fx.foil_idle_shimmer_speed
	var eff_light_spd: float = foil_light_speed if foil_light_speed >= 0.0 else fx.foil_light_speed

	# Velocity of the card in screen pixels/second
	if _last_global_pos != Vector2.ZERO and delta > 0.0001:
		var raw_vel: Vector2 = (cur_pos - _last_global_pos) / delta
		_foil_velocity = _foil_velocity.lerp(raw_vel, clampf(delta * 10.0, 0.0, 1.0))
	else:
		_foil_velocity = _foil_velocity.lerp(Vector2.ZERO, clampf(delta * 8.0, 0.0, 1.0))
	_last_global_pos = cur_pos

	var vel_len: float = _foil_velocity.length()
	var is_dragging_active: bool = _is_drag_lifted or _preview_lifted
	var motion_intensity: float = clampf(vel_len / 400.0, 0.0, 2.5)
	if is_dragging_active:
		motion_intensity = maxf(motion_intensity, 1.0)

	# When the card moves or is dragged, the light and shimmer advance more dynamically
	var motion_mult: float = 1.0 + motion_intensity * drag_boost
	_foil_light_time += delta * eff_light_spd * motion_mult
	_foil_time += delta * eff_shimmer * (1.0 + motion_intensity * (drag_boost * 0.6))

	# Motion offset deflects smoothly with card velocity and returns to zero when stopped
	var target_offset: Vector2 = clamp((_foil_velocity / 600.0) * mot_react, Vector2(-0.35, -0.35), Vector2(0.35, 0.35))
	_foil_motion_offset = _foil_motion_offset.lerp(target_offset, clampf(delta * 6.0, 0.0, 1.0))

	# Ambient slow Lissajous orbit of the light — NEVER tied to mouse position
	var t_l: float = _foil_light_time
	var base_light: Vector2 = Vector2(
		0.50 + sin(t_l) * 0.24,
		0.38 + cos(t_l * 0.72) * 0.18
	)

	# Velocity dynamically shifts the light position when card is moved or dragged
	var vel_shift: Vector2 = clamp((_foil_velocity / 1000.0) * mot_react, Vector2(-0.22, -0.22), Vector2(0.22, 0.22))
	var target_light: Vector2 = base_light + vel_shift
	target_light.x = clampf(target_light.x, 0.10, 0.90)
	target_light.y = clampf(target_light.y, 0.10, 0.90)

	_foil_light_pos = _foil_light_pos.lerp(target_light, clampf(delta * follow_spd, 0.0, 1.0))

	var tilt_rad: float = deg_to_rad(rotation_degrees) * tilt_react
	if _front_material != null:
		_front_material.set_shader_parameter(&"card_tilt", tilt_rad)
		_front_material.set_shader_parameter(&"motion_offset", _foil_motion_offset)
		_front_material.set_shader_parameter(&"light_pos", _foil_light_pos)
		_front_material.set_shader_parameter(&"custom_time", _foil_time)
	for lbl: Label in [year_lbl, title_lbl, artist_lbl]:
		if lbl != null and lbl.material is ShaderMaterial:
			var t_mat: ShaderMaterial = lbl.material as ShaderMaterial
			t_mat.set_shader_parameter(&"card_tilt", tilt_rad)
			t_mat.set_shader_parameter(&"motion_offset", _foil_motion_offset)
			t_mat.set_shader_parameter(&"light_pos", _foil_light_pos)
			t_mat.set_shader_parameter(&"custom_time", _foil_time)


func _sync_process_state() -> void:
	var needs_process: bool = Engine.is_editor_hint() or _has_active_marquee() or (_is_foil_active() and (card_surface != null and card_surface.visible))
	set_process(needs_process)


func _has_active_marquee() -> bool:
	for label: Label in _marquees:
		if (_marquees[label] as Marquee).active:
			return true
	return false
