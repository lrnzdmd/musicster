@tool
extends ColorRect
## Reads the spectrum of the music bus and feeds game_background.gdshader.
##
## Lives in MusicBackground.tscn (ColorRect, Full Rect, ShaderMaterial with the wedges shader).
## Instance that scene as the FIRST child of a Control scene (lobby, game table...): it is drawn
## behind its siblings, so no CanvasLayer is needed.
## The music must play through an AudioStreamPlayer on `bus_name`. If that bus has no
## AudioEffectSpectrumAnalyzer one is added at runtime (or add it by hand in the Audio tab:
## bus > Add Effect > SpectrumAnalyzer). If the bus does not exist, Master is read instead.
##
## The theme decides the look (type `TableBackground`): `colors/base` is the fill and
## `constants/light_material` picks the light (1) or dark (0) colours. The script never
## asks which theme is active; it re-reads both on NOTIFICATION_THEME_CHANGED.
##
## In the game the shader is not drawn on this node but on a smaller SubViewport stretched back
## to full size, redrawn every few frames (`data/look/background_perf.tres`, `BackgroundPerf`):
## the shader fills the whole screen, so that is where the GPU time goes. The editor and its
## preview draw it on the node itself, at full size.
##
## The material is built from two files: the shared shapes and motion (`MAT_PATH`) and the
## theme's colours (`BackgroundColors.DARK_PATH` / `LIGHT_PATH`), so the two themes can never
## drift apart on anything but their colours.

const SHADER_PATH: String = "res://assets/shaders/background_neo.gdshader"
const MAT_PATH: String = "res://assets/materials/bg_mat.tres"
const THEME_TYPE: StringName = &"TableBackground"

const BAND_COUNT: int = 16   # must match N in the shader
const MIN_DB: float = 60.0   # level below -60 dB reads as silence

@export var bus_name: StringName = &"Music"
@export var min_hz: float = 40.0
@export var max_hz: float = 12000.0
## How fast a band rises / falls (higher = snappier). Fast attack and slow release looks like
## an equalizer; equal values look jittery.
@export_range(1.0, 40.0) var attack: float = 18.0
@export_range(0.5, 20.0) var release: float = 5.0
## How fast the yellow peak caps fall back, in bar heights per second.
@export_range(0.1, 3.0) var peak_fall: float = 0.7
## Highs carry far less energy than bass; this lifts them so the right side of the bars moves too.
@export_range(0.0, 2.0) var tilt: float = 0.9

@export_group("Editor Preview")
## Shows, in the editor, the background the active theme uses in the game (dark or light)
## instead of the material saved in the scene. An edit to `bg_mat.tres` or to
## `data/look/background_dark.tres` / `background_light.tres` in the inspector shows here at
## once. The scene still saves its own material.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
		if not value:
			_end_preview()

var _preview := EditorPreview.Driver.new(self, _preview_values, _sync_preview)

var _analyzer: AudioEffectSpectrumAnalyzerInstance = null
var _bands: PackedFloat32Array = PackedFloat32Array()
var _peaks: PackedFloat32Array = PackedFloat32Array()
var _edges: PackedFloat32Array = PackedFloat32Array()   # BAND_COUNT + 1 frequencies, log-spaced
var _mat: ShaderMaterial = null
## The node that wears the shader material: this one, or the ColorRect inside the SubViewport.
var _shader_target: ColorRect = self
var _viewport: SubViewport = null
var _perf: BackgroundPerf = null
var _frames_since_draw: int = 0
var _current_is_light: Variant = null
## What the scene saved, while the editor preview shows the theme's material instead.
var _saved_material: Material = null
var _saved_color: Color = Color.WHITE
var _previewing: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bands.resize(BAND_COUNT)
	_peaks.resize(BAND_COUNT)
	for i in BAND_COUNT + 1:
		_edges.append(min_hz * pow(max_hz / min_hz, float(i) / float(BAND_COUNT)))

	_mat = material as ShaderMaterial
	if _mat == null:
		_mat = _build_material(_wants_light_material())
		material = _mat

	if not Engine.is_editor_hint():
		_setup_analyzer()
		_build_render_target()
		_apply_theme_background()
	_shader_target.resized.connect(_on_resized)
	_on_resized()
	_preview.sync(preview_enabled)


func _notification(what: int) -> void:
	# The editor keeps the saved colour and material: re-applying there would dirty every
	# scene that instances this one.
	if what == NOTIFICATION_THEME_CHANGED and is_node_ready() and not Engine.is_editor_hint():
		_apply_theme_background()
	# A previewing instance puts the saved look back for the save, then shows the theme again.
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		_end_preview()
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		_preview.refresh()
	elif what == NOTIFICATION_EXIT_TREE:
		_end_preview()


## Editor only: with the preview on, show the theme's background and base colour. The driver
## calls it again whenever the shared material or the theme's colours change in the inspector.
func _sync_preview() -> void:
	if not Engine.is_editor_hint():
		return
	if not preview_enabled or not is_inside_tree():
		_end_preview()
		return
	if not _previewing:
		_saved_material = material
		_saved_color = color
		_previewing = true
	material = _build_material(_wants_light_material())
	color = get_theme_color(&"base", THEME_TYPE)


## What the preview follows: the theme's choice and every value of the two source files.
func _preview_values() -> Array:
	var is_light: bool = _wants_light_material()
	return [is_light, EditorPreview.signature(_load_or_null(MAT_PATH)), EditorPreview.signature(_load_or_null(_colors_path(is_light)))]


## A private copy of the shared material wearing the theme's colours.
func _build_material(is_light: bool) -> ShaderMaterial:
	var base: ShaderMaterial = _load_or_null(MAT_PATH) as ShaderMaterial
	var mat: ShaderMaterial = base.duplicate() as ShaderMaterial if base != null else ShaderMaterial.new()
	if mat.shader == null and ResourceLoader.exists(SHADER_PATH):
		mat.shader = load(SHADER_PATH) as Shader
	var colors: BackgroundColors = _load_or_null(_colors_path(is_light)) as BackgroundColors
	if colors != null:
		colors.apply_to(mat)
	return mat


func _colors_path(is_light: bool) -> String:
	return BackgroundColors.LIGHT_PATH if is_light else BackgroundColors.DARK_PATH


func _load_or_null(path: String) -> Resource:
	return load(path) if ResourceLoader.exists(path) else null


func _end_preview() -> void:
	if not _previewing:
		return
	_previewing = false
	material = _saved_material
	color = _saved_color


func _wants_light_material() -> bool:
	return get_theme_constant(&"light_material", THEME_TYPE) != 0


func _apply_theme_background() -> void:
	color = get_theme_color(&"base", THEME_TYPE)
	var is_light: bool = _wants_light_material()
	if _current_is_light != is_light:
		_current_is_light = is_light
		_mat = _build_material(is_light)
		_shader_target.material = _mat
		_on_resized()


func _setup_analyzer() -> void:
	var bus: int = AudioServer.get_bus_index(bus_name)
	if bus == -1:
		bus = 0
	var fx_index: int = -1
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectSpectrumAnalyzer:
			fx_index = i
			break
	if fx_index == -1:
		var fx := AudioEffectSpectrumAnalyzer.new()
		fx.buffer_length = 0.2
		AudioServer.add_bus_effect(bus, fx)
		fx_index = AudioServer.get_bus_effect_count(bus) - 1
	_analyzer = AudioServer.get_bus_effect_instance(bus, fx_index) as AudioEffectSpectrumAnalyzerInstance


## Game only: moves the shader onto a SubViewport that is `render_shrink` times smaller than the
## node and redrawn every `redraw_every_frames` frames. Does nothing when both are 1.
func _build_render_target() -> void:
	_perf = _load_or_null(BackgroundPerf.DEFAULT_PATH) as BackgroundPerf
	if _perf == null or (_perf.render_shrink <= 1 and _perf.redraw_every_frames <= 1):
		return
	var container := SubViewportContainer.new()
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.stretch = true
	container.stretch_shrink = _perf.render_shrink
	container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_viewport = SubViewport.new()
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var inner := ColorRect.new()
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.material = _mat
	_viewport.add_child(inner)
	container.add_child(_viewport)
	add_child(container, false, Node.INTERNAL_MODE_FRONT)
	material = null
	_shader_target = inner


## Draws the background on the next frame, whatever the redraw interval says.
func _request_redraw() -> void:
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		_frames_since_draw = 0


func _on_resized() -> void:
	if _mat != null and _shader_target.size.x > 0.0 and _shader_target.size.y > 0.0:
		_mat.set_shader_parameter(&"rect_size", _shader_target.size)
		_request_redraw()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if _mat == null:
		return
	for i in BAND_COUNT:
		var target: float = 0.0
		if _analyzer != null:
			var mag: float = _analyzer.get_magnitude_for_frequency_range(_edges[i], _edges[i + 1]).length()
			target = clampf((MIN_DB + linear_to_db(mag)) / MIN_DB, 0.0, 1.0)
			target = clampf(target * (1.0 + tilt * float(i) / float(BAND_COUNT)), 0.0, 1.0)
		var rate: float = attack if target > _bands[i] else release
		_bands[i] = lerpf(_bands[i], target, 1.0 - exp(-rate * delta))
		_peaks[i] = maxf(_peaks[i] - peak_fall * delta, _bands[i])
	_mat.set_shader_parameter(&"bands", _bands)
	_mat.set_shader_parameter(&"peaks", _peaks)
	# Hidden (a menu covers it, the scene is in the background): the viewport keeps its last frame.
	if _viewport != null and is_visible_in_tree():
		_frames_since_draw += 1
		if _frames_since_draw >= _perf.redraw_every_frames:
			_request_redraw()
