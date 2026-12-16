@tool
class_name VuMeter
extends Control

## The cassette deck's peak meter: a full-width row of bars over recessed ink slots.
## Animates while `active` is true; how fast and how high it bounces is
## `JuiceProfile.vu_meter` (`data/juice/default.tres`).

const BAR_COUNT: int = 12
## Bars from `FIRST_MID_BAR` are `bar_mid`, bars from `FIRST_PEAK_BAR` are `bar_peak`.
const FIRST_MID_BAR: int = 7
const FIRST_PEAK_BAR: int = 10
const BAR_GAP: float = 3.0

@export var active: bool = false:
	set(value):
		if active != value:
			active = value
			set_process(active)
			queue_redraw()

@export_group("Juice override (this node only)")
## Local juice for this meter only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

var _anim_time: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	custom_minimum_size = Vector2(110, 16)
	set_process(active)


func _process(delta: float) -> void:
	_anim_time += delta * _fx().speed
	queue_redraw()


func _fx() -> VuMeterJuice:
	return JuiceProfile.resolve(juice).vu_meter


func _draw() -> void:
	var fx: VuMeterJuice = _fx()
	var avail_w: float = maxf(size.x - 2.0, 60.0)
	var bar_w: float = maxf(floorf((avail_w - BAR_GAP * float(BAR_COUNT - 1)) / float(BAR_COUNT)), 4.0)
	var max_h: float = maxf(size.y - 2.0, 8.0)
	var ink: Color = get_theme_color(&"ink", &"CassetteArt")
	var base_y: float = size.y - 1.0

	var low: Color = get_theme_color(&"bar_low", &"VuMeter")
	var mid: Color = get_theme_color(&"bar_mid", &"VuMeter")
	var peak: Color = get_theme_color(&"bar_peak", &"VuMeter")

	for i: int in BAR_COUNT:
		var bx: float = float(i) * (bar_w + BAR_GAP) + 1.0
		var bh: float = fx.idle_height
		if active:
			var wave: float = sin(_anim_time + float(i) * 0.85) * 0.5 + 0.5
			var wave2: float = cos(_anim_time * 0.7 + float(i) * 1.45) * 0.35 + 0.35
			var envelope: float = 1.0 - absf(float(i) - fx.loudest_bar) * fx.edge_falloff
			bh = clampf((wave * 0.65 + wave2 * 0.5) * envelope * fx.loudness * max_h, fx.min_height, max_h)

		var bar_color: Color = low
		if i >= FIRST_PEAK_BAR:
			bar_color = peak
		elif i >= FIRST_MID_BAR:
			bar_color = mid

		draw_rect(Rect2(bx - 0.5, base_y - max_h - 0.5, bar_w + 1.0, max_h + 1.0), ink)
		draw_rect(Rect2(bx, base_y - bh, bar_w, bh), bar_color)
