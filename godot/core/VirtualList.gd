class_name VirtualList
extends RefCounted

## Virtualized list: reuses a small pool of fixed-height rows instead of
## creating/destroying thousands of Controls. One instance per scrollable list.
##
## Usage:
##   var vl := VirtualList.new(scroll_container, 40.0,
##       func(): return _make_row(), func(r, i): _bind_row(r, data[i]))
##   vl.set_count(data.size())
##   vl.rebind()  # call when data changes

var _scroll: ScrollContainer
var _content: Control
var _row_h: float
var _row_gap: float = 0.0
var _make: Callable   # () -> Control
var _bind: Callable   # (row: Control, index: int) -> void
var _pool: Array[Control] = []
var _count: int = 0
var _first: int = -1

func _init(scroll: ScrollContainer, row_height: float, make_row: Callable, bind_row: Callable, row_gap: float = 0.0) -> void:
	_scroll = scroll
	_row_h = row_height
	_row_gap = row_gap
	_make = make_row
	_bind = bind_row
	for c in scroll.get_children():
		scroll.remove_child(c)
		c.queue_free()
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_content)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.get_v_scroll_bar().value_changed.connect(func(_v: float) -> void: _update(false))
	scroll.resized.connect(func() -> void: _update(true))

func set_count(n: int, reset_scroll: bool = false) -> void:
	_count = n
	_content.custom_minimum_size.y = n * _row_h
	if reset_scroll:
		_scroll.scroll_vertical = 0
	_update(true)

## Ri-applica i dati alle righe visibili (costa ~20 righe, non N).
func rebind() -> void:
	_update(true)

func get_pool() -> Array[Control]:
	return _pool

func _update(force: bool) -> void:
	var view_h: float = _scroll.size.y if _scroll.size.y > 0.0 else (_scroll.custom_minimum_size.y if _scroll.custom_minimum_size.y > 0.0 else 600.0)
	var needed: int = int(ceil(view_h / _row_h)) + 2
	var first: int = clampi(int(_scroll.scroll_vertical / _row_h), 0, maxi(_count - 1, 0))
	if not force and first == _first and _pool.size() >= needed:
		return
	_first = first

	# Expand pool if needed
	while _pool.size() < needed:
		var r: Control = _make.call()
		_content.add_child(r)
		r.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		_pool.append(r)

	# Bind or hide each pooled row
	var half_gap: float = _row_gap * 0.5
	for i in _pool.size():
		var idx: int = first + i
		var r: Control = _pool[i]
		if idx < _count:
			r.visible = true
			r.offset_top = idx * _row_h + half_gap
			r.offset_bottom = (idx + 1) * _row_h - half_gap
			if _row_gap > 0.0:
				r.offset_left = half_gap
				r.offset_right = -half_gap
			_bind.call(r, idx)
		else:
			r.visible = false