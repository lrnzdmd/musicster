extends Control

## DEV TOOL — renders Card.tscn in a chosen card skin, under a chosen UI theme, to a PNG, for
## eyeballing a change. The skin decides the card; the theme only the labels' fonts.
##
## Run:
##   PREVIEW_SKIN=vintage PREVIEW_THEME=neo-light PREVIEW_OUT=/tmp/opencode/vintage.png \
##     godot --path godot res://tools/dev/card_preview.tscn
##
## Not part of the game or the test suite; it only exists to look at the card.
## Rendering goes through a SubViewport so the project's `canvas_items` stretch cannot
## rescale the result: one captured pixel is `CARD_SCALE` card pixels.

const SAMPLE_CARDS: Array[Dictionary] = [
	{"year": 1979, "artist": "Pink Floyd", "title": "Another Brick in the Wall, Pt. 2", "genre": "Rock", "revealed": true},
	{"year": 1969, "artist": "The Beatles", "title": "Come Together", "genre": "", "revealed": true},
	{"year": 1985, "artist": "a-ha", "title": "Take On Me", "genre": "synthpop", "revealed": true},
	{"year": 1991, "artist": "Nirvana", "title": "Smells Like Teen Spirit", "genre": "Grunge", "revealed": false},
]

const CARD_SCALE: int = 2
const CARD_W: int = 140
const CARD_H: int = 210
const GAP: int = 20
const MARGIN: int = 20


func _ready() -> void:
	var theme_name: String = OS.get_environment("PREVIEW_THEME")
	if theme_name.is_empty():
		theme_name = "neo-dark"
	get_node("/root/ThemeManager").set_theme_by_name(theme_name)
	var skin_name: String = OS.get_environment("PREVIEW_SKIN")
	get_node("/root/CardSkins").set_local(StringName(skin_name))

	var count: int = SAMPLE_CARDS.size()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(
		MARGIN * 2 + count * CARD_W * CARD_SCALE + (count - 1) * GAP,
		MARGIN * 2 + CARD_H * CARD_SCALE
	)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.transparent_bg = false
	add_child(viewport)

	var bg := ColorRect.new()
	bg.color = Color(0.11, 0.11, 0.13)
	bg.size = Vector2(viewport.size)
	viewport.add_child(bg)

	var scene: PackedScene = load("res://scenes/ui/Card.tscn")
	var x: int = MARGIN
	var cards: Array[CardUI] = []
	for sample: Dictionary in SAMPLE_CARDS:
		var card: CardUI = scene.instantiate()
		viewport.add_child(card)
		var data := Card.new()
		data.year = int(sample.year)
		data.artist = str(sample.artist)
		data.title = str(sample.title)
		data.genre = str(sample.genre)
		card.setup(data, bool(sample.revealed))
		card.scale = Vector2(CARD_SCALE, CARD_SCALE)
		card.pivot_offset = Vector2.ZERO
		card.position = Vector2(x, MARGIN)
		cards.append(card)
		x += CARD_W * CARD_SCALE + GAP

	await get_tree().process_frame
	await get_tree().process_frame

	# `CardUI._on_item_rect_changed` re-asserts `pivot_offset = size * 0.5` whenever the item
	# rect settles, which happens after the first layout pass and undoes the zero set above.
	# Left alone, the scale happens about the centre and every card lands half its size to
	# the top-left: the top of the sheet is cropped and the first card runs off the left edge.
	# The game wants the centred pivot (that is what the hover scale is built around); only
	# this zoomed capture wants it at zero.
	for card: CardUI in cards:
		card.pivot_offset = Vector2.ZERO

	await get_tree().process_frame
	await RenderingServer.frame_post_draw

	var out: String = OS.get_environment("PREVIEW_OUT")
	if out.is_empty():
		out = "/tmp/opencode/card_%s_%s.png" % [skin_name, theme_name]
	var image: Image = viewport.get_texture().get_image()
	image.save_png(out)
	print("saved ", out, " ", image.get_width(), "x", image.get_height())
	print("viewport size=", viewport.size, " texture=", viewport.get_texture().get_size())
	for child: Node in viewport.get_children():
		var c: Control = child as Control
		if c != null and c.name != "ColorRect":
			print("  ", c.name, " pos=", c.position, " size=", c.size,
				" scale=", c.scale, " pivot=", c.pivot_offset, " global=", c.get_global_rect())
	get_tree().quit()
