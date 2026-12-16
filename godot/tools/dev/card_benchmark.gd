extends Control

## DEV TOOL — measures GPU/CPU frame times with multiple cards on screen.
##
## Run:
##   BENCHMARK_THEME=neo-dark  /Applications/Godot.app/Contents/MacOS/Godot --path godot res://tools/dev/card_benchmark.tscn
##   BENCHMARK_THEME=neo-light /Applications/Godot.app/Contents/MacOS/Godot --path godot res://tools/dev/card_benchmark.tscn

const CARD_COUNT: int = 8
const WARMUP_FRAMES: int = 60
const BENCHMARK_FRAMES: int = 240

var _frame_times: Array[float] = []
var _current_frame: int = 0
var _last_tick: int = 0

func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

	var theme_name: String = OS.get_environment("BENCHMARK_THEME")
	if theme_name.is_empty():
		theme_name = "neo-dark"
	get_node("/root/ThemeManager").set_theme_by_name(theme_name)

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 24)
	grid.position = Vector2(40, 40)
	add_child(grid)

	var scene: PackedScene = load("res://scenes/ui/Card.tscn")
	for i in range(CARD_COUNT):
		var card: CardUI = scene.instantiate()
		grid.add_child(card)
		var data := Card.new()
		data.year = 1970 + i * 3
		data.artist = "Artist Sample %d" % (i + 1)
		data.title = "Track Title Track Name %d" % (i + 1)
		var is_revealed: bool = (i < 6)
		card.setup(data, is_revealed)

func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	if _last_tick > 0:
		var frame_usec: int = now - _last_tick
		_current_frame += 1
		if _current_frame > WARMUP_FRAMES and _current_frame <= WARMUP_FRAMES + BENCHMARK_FRAMES:
			_frame_times.append(float(frame_usec) / 1000.0)
		elif _current_frame > WARMUP_FRAMES + BENCHMARK_FRAMES:
			_print_results()
			get_tree().quit()
	_last_tick = now

func _print_results() -> void:
	var theme_name: String = OS.get_environment("BENCHMARK_THEME")
	if theme_name.is_empty():
		theme_name = "neo-dark"

	var count: int = _frame_times.size()
	if count == 0:
		print("No benchmark samples collected.")
		return

	var sorted_times: Array[float] = _frame_times.duplicate()
	sorted_times.sort()

	var sum: float = 0.0
	for t: float in _frame_times:
		sum += t
	var mean: float = sum / float(count)
	var median: float = sorted_times[count / 2]
	var p95: float = sorted_times[int(float(count) * 0.95)]
	var min_t: float = sorted_times[0]
	var max_t: float = sorted_times[count - 1]

	var variance_sum: float = 0.0
	for t: float in _frame_times:
		variance_sum += (t - mean) * (t - mean)
	var std_dev: float = sqrt(variance_sum / float(count))

	print("\n=======================================================")
	print("CARD BENCHMARK RESULTS (VSYNC OFF) — Theme: %s" % theme_name.to_upper())
	print("Cards on screen: %d (6 fronts, 2 backs)" % CARD_COUNT)
	print("Samples measured: %d frames (after %d warmup frames)" % [count, WARMUP_FRAMES])
	print("-------------------------------------------------------")
	print("Mean Frame Time:   %6.3f ms  (~%5.1f FPS)" % [mean, 1000.0 / mean if mean > 0.0 else 0.0])
	print("Median Frame Time: %6.3f ms" % median)
	print("95th Percentile:   %6.3f ms" % p95)
	print("Min / Max:         %6.3f ms / %6.3f ms" % [min_t, max_t])
	print("Std Dev:           %6.3f ms" % std_dev)
	print("=======================================================\n")
