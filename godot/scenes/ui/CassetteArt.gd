@tool
class_name CassetteArt
extends Control

## Theme-driven vector cassette shell, sticker label, sheen, center racetrack,
## dynamic tape window, and bottom head bridge.
## Proportions follow the Golden Ratio (phi ≈ 1.618) and optical centering.

@export_range(0.0, 1.0, 0.01) var progress: float = 0.0:
	set(value):
		var clamped: float = clampf(value, 0.0, 1.0)
		if not is_equal_approx(progress, clamped):
			progress = clamped
			queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if theme_type_variation == &"":
		theme_type_variation = &"CassetteArt"
	resized.connect(queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()


func _draw() -> void:
	if size.x < 60.0 or size.y < 40.0:
		return

	var ink: Color = get_theme_color(&"ink", &"CassetteArt")
	var shell: Color = get_theme_color(&"shell", &"CassetteArt")
	var shell_hi: Color = get_theme_color(&"shell_hi", &"CassetteArt")
	var sticker: Color = get_theme_color(&"sticker", &"CassetteArt")
	var sticker_hi: Color = get_theme_color(&"sticker_hi", &"CassetteArt")
	var badge: Color = get_theme_color(&"badge", &"CassetteArt")
	var band: Color = get_theme_color(&"band", &"CassetteArt")
	var band_hi: Color = get_theme_color(&"band_hi", &"CassetteArt")
	var reel_col: Color = get_theme_color(&"reel", &"CassetteArt")

	# Mathematical optical centering of shell + 3px shadow
	var shadow_x: float = 3.0
	var shadow_y: float = 2.5
	var w: float = size.x - 8.0 - shadow_x
	var h: float = size.y - 6.0 - shadow_y
	var ox: float = (size.x - (w + shadow_x)) * 0.5
	var oy: float = (size.y - (h + shadow_y)) * 0.5
	var shell_rect := Rect2(ox, oy, w, h)

	# 1. Hard offset shadow
	var shadow_sb := StyleBoxFlat.new()
	shadow_sb.bg_color = ink
	shadow_sb.set_corner_radius_all(9)
	draw_style_box(shadow_sb, Rect2(ox + shadow_x, oy + shadow_y, w, h))

	# 2. Outer cassette shell
	var shell_sb := StyleBoxFlat.new()
	shell_sb.bg_color = shell
	shell_sb.border_color = ink
	shell_sb.set_border_width_all(2)
	shell_sb.set_corner_radius_all(9)
	draw_style_box(shell_sb, shell_rect)

	# 3. Right vertical highlight pill on the shell
	var hi_sb := StyleBoxFlat.new()
	hi_sb.bg_color = shell_hi
	hi_sb.set_corner_radius_all(2)
	draw_style_box(hi_sb, Rect2(ox + w - 7.0, oy + 11.0, 3.0, h - 22.0))

	# 4. Four corner screws on the cassette shell
	for pt: Vector2 in [
		Vector2(ox + 6.5, oy + 7.0),
		Vector2(ox + w - 6.5, oy + 7.0),
		Vector2(ox + 6.5, oy + h - 7.0),
		Vector2(ox + w - 6.5, oy + h - 7.0),
	]:
		draw_circle(pt, 1.8, ink)

	# 5. Inner sticker label
	var st_rect := Rect2(ox + 9.0, oy + 6.5, w - 18.0, h - 19.0)
	var st_sb := StyleBoxFlat.new()
	st_sb.bg_color = sticker
	st_sb.border_color = ink
	st_sb.set_border_width_all(2)
	st_sb.set_corner_radius_all(7)
	draw_style_box(st_sb, st_rect)

	# Right-half diagonal sheen inside the sticker
	var sx0: float = st_rect.position.x + st_rect.size.x * 0.42
	var sx1: float = st_rect.position.x + st_rect.size.x * 0.58
	var sy0: float = st_rect.position.y + 2.0
	var sy1: float = st_rect.end.y - 2.0
	var sx_end: float = st_rect.end.x - 2.0
	var sheen_pts := PackedVector2Array([
		Vector2(sx0, sy0),
		Vector2(sx_end - 5.0, sy0),
		Vector2(sx_end, sy0 + 5.0),
		Vector2(sx_end, sy1 - 5.0),
		Vector2(sx_end - 5.0, sy1),
		Vector2(sx1, sy1),
	])
	draw_colored_polygon(sheen_pts, sticker_hi)
	draw_line(Vector2(sx0, sy0), Vector2(sx1, sy1), badge * Color(1.0, 1.0, 1.0, 0.45), 1.0, true)

	var st_border_sb := StyleBoxFlat.new()
	st_border_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	st_border_sb.border_color = ink
	st_border_sb.set_border_width_all(2)
	st_border_sb.set_corner_radius_all(7)
	draw_style_box(st_border_sb, st_rect)

	# 6. Top-right pill badge on sticker
	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = badge
	badge_sb.set_corner_radius_all(3)
	draw_style_box(badge_sb, Rect2(st_rect.end.x - 29.0, st_rect.position.y + 4.0, 22.0, 6.0))

	# 7. Center stadium pill (racetrack around reels)
	var cx: float = size.x * 0.5
	var cy: float = size.y * 0.5
	var band_w: float = 80.0
	var band_h: float = 27.0
	var band_rect := Rect2(cx - band_w * 0.5, cy - band_h * 0.5, band_w, band_h)
	var band_sb := StyleBoxFlat.new()
	band_sb.bg_color = band
	band_sb.border_color = ink
	band_sb.set_border_width_all(2)
	band_sb.set_corner_radius_all(14)
	draw_style_box(band_sb, band_rect)

	var bx0: float = band_rect.position.x + band_rect.size.x * 0.40
	var bx1: float = band_rect.position.x + band_rect.size.x * 0.52
	draw_line(Vector2(bx0, band_rect.position.y + 2.0), Vector2(bx1, band_rect.end.y - 2.0), band_hi, 1.2, true)

	# 8. Center tape window between the two reels
	var win_w: float = 24.0
	var win_h: float = 12.0
	var win_rect := Rect2(cx - win_w * 0.5, cy - win_h * 0.5, win_w, win_h)
	var win_sb := StyleBoxFlat.new()
	win_sb.bg_color = shell
	win_sb.border_color = ink
	win_sb.set_border_width_all(1.5)
	win_sb.set_corner_radius_all(3)
	draw_style_box(win_sb, win_rect)

	var left_spool_w: float = lerpf(8.0, 3.0, progress)
	var right_spool_w: float = lerpf(3.0, 8.0, progress)
	var pane_x0: float = win_rect.position.x + left_spool_w
	var pane_x1: float = win_rect.end.x - right_spool_w
	if pane_x1 > pane_x0:
		draw_rect(Rect2(pane_x0, win_rect.position.y + 1.2, pane_x1 - pane_x0, win_rect.size.y - 2.4), reel_col)
		draw_line(Vector2(pane_x0, win_rect.position.y + 1.2), Vector2(pane_x0, win_rect.end.y - 1.2), ink, 1.2)
		draw_line(Vector2(pane_x1, win_rect.position.y + 1.2), Vector2(pane_x1, win_rect.end.y - 1.2), ink, 1.2)

	# 9. Bottom trapezoid head bridge
	var trap_y0: float = oy + h - 11.0
	var trap_y1: float = oy + h - 1.2
	var trap_pts := PackedVector2Array([
		Vector2(ox + 20.0, trap_y0),
		Vector2(ox + w - 20.0, trap_y0),
		Vector2(ox + w - 14.0, trap_y1),
		Vector2(ox + 14.0, trap_y1),
	])
	draw_colored_polygon(trap_pts, sticker)
	draw_polyline(PackedVector2Array([
		Vector2(ox + 14.0, trap_y1),
		Vector2(ox + 20.0, trap_y0),
		Vector2(ox + w - 20.0, trap_y0),
		Vector2(ox + w - 14.0, trap_y1),
	]), ink, 1.8, true)

	var dot_y: float = (trap_y0 + trap_y1) * 0.5 + 0.5
	for dx: float in [ox + 26.0, ox + 31.5, ox + w - 31.5, ox + w - 26.0]:
		draw_circle(Vector2(dx, dot_y), 1.6, ink)
