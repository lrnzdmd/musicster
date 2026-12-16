@tool
class_name BackgroundPerf
extends Resource

## How much GPU the animated background (`background_neo.gdshader`) may use. The shader fills
## the whole screen every frame, so it is the heaviest thing the game draws; the pattern is soft
## and stylised, so drawing it smaller and less often is hard to see.
##
## Shipped as `data/look/background_perf.tres`; `MusicBackground` reads it in the game. The
## editor preview keeps drawing the background at full size on every frame.

const DEFAULT_PATH: String = "res://data/look/background_perf.tres"

## 1 = the background is drawn at the full resolution of the window, 2 = at half of it (a quarter
## of the pixels), 3 = a third. The picture is stretched back up with a smooth filter, so the
## black outlines and thin lines go soft: keep 1 unless the GPU needs the relief.
@export_range(1, 4, 1) var render_shrink: int = 1
## 1 = the background is redrawn on every frame, 2 = on every second frame (half the work), and
## so on. The music is still read on every frame; the picture just updates less often.
@export_range(1, 4, 1) var redraw_every_frames: int = 2
