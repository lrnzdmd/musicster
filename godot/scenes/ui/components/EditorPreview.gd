class_name EditorPreview
extends RefCounted

## Shared rules for the `@tool` UI components that can preview themselves in the editor
## (docs/REFACTOR_PLAN.md, Phase 2).
##
## A previewable component exports `preview_enabled` (off by default) plus a few
## `preview_*` values and `@export_tool_button`s, grouped under "Editor Preview". The
## contract every such component keeps:
##
##  1. **Inert in the editor until asked.** With `preview_enabled` off, `_ready`,
##     `_process`, `_draw`, notifications and inspector setters do nothing in the editor,
##     so opening `GameScene.tscn` never runs game code or dirties the scene.
##  2. **The game never sets a `preview_*` value.** Previews drive the component only
##     through its public API (`set_tokens`, `show_phase`, …), exactly as a game scene would,
##     so what the artist sees is what the game does.
##  3. **No autoload in a preview path.** Autoloads do not exist in the editor; anything a
##     preview needs (a player colour, a sound) is a `preview_*` value instead.
##
## `tools/juice_showcase.tscn` holds one previewing instance of every component.
##
## Wiring, in a component:
##
##     @export var preview_enabled: bool = false:
##         set(value):
##             preview_enabled = value
##             _preview.sync(value)
##     @export var preview_tokens: int = 2          # plain exports, no setter needed
##     var _preview := EditorPreview.Driver.new(self, _preview_values, _apply_preview)
##
##     func _ready() -> void:
##         if EditorPreview.is_inert(preview_enabled):
##             return
##         _build()
##         _preview.sync(preview_enabled)
##
## `_preview_values()` returns the preview fields as an Array; `_apply_preview()` builds the
## component if needed and pushes those values through the public API. A tool button
## starts with `if not _preview.allows_action(): return`, changes a `preview_*` value and
## calls `_preview.refresh()`.
##
## A component with a `juice` export is also re-applied when a number of its JuiceProfile
## changes in the inspector (the node's own override, or `data/juice/default.tres`). A loop
## that captured its numbers when it started (a breath, a pulse) passes a fourth Callable,
## `replay`, that restarts it, so the artist sees the new numbers without a button.


## Applies a component's preview and keeps it in step with the inspector.
##
## In the editor it compares the preview values and the juice numbers once per frame and
## re-applies the preview when one changed, so `preview_*` fields stay plain exports. In
## the game (the showcase run on its own, or a test) the preview is applied once and then
## only by `refresh()`.
class Driver:
	extends RefCounted

	var _node: Node
	var _values: Callable
	var _apply: Callable
	var _replay: Callable
	var _last_hash: int = 0
	var _last_juice: int = 0
	## The tree whose frames are being watched; null when not watching.
	var _tree: SceneTree = null
	var _enabled: bool = false

	func _init(node: Node, values: Callable, apply: Callable, replay: Callable = Callable()) -> void:
		_node = node
		_values = values
		_apply = apply
		_replay = replay

	## Starts (or stops) the preview. Called from `_ready` and from the `preview_enabled` setter.
	func sync(enabled: bool) -> void:
		_enabled = enabled
		if not enabled or not _node.is_node_ready():
			_stop_watching()
			return
		refresh()
		if Engine.is_editor_hint() and _tree == null:
			_tree = _node.get_tree()
			_tree.process_frame.connect(_on_frame)

	## Every tool button starts with `if not _preview.allows_action(): return`. A button
	## pressed on an inert instance (say a banner inside GameScene.tscn) would otherwise
	## change nodes the edited scene saves.
	func allows_action() -> bool:
		if _enabled and _node.is_node_ready():
			return true
		push_warning("%s: turn on preview_enabled to use the preview buttons." % _node.name)
		return false

	## Re-applies the current preview values now (tool buttons call this after a change).
	func refresh() -> void:
		if not _node.is_node_ready() or not _values.is_valid() or not _apply.is_valid():
			return
		_last_hash = _values.call().hash()
		_last_juice = _juice_signature()
		_apply.call()

	func _on_frame() -> void:
		if not is_instance_valid(_node) or not _node.is_inside_tree():
			_stop_watching()
			return
		# The node's script failed to (re)load in the editor, so its preview methods are gone:
		# stop watching instead of erroring every frame. Reopening the scene restarts it.
		if not _values.is_valid() or not _apply.is_valid():
			_stop_watching()
			return
		if _values.call().hash() != _last_hash:
			refresh()
			return
		var juice: int = _juice_signature()
		if juice != _last_juice:
			_last_juice = juice
			_apply.call()
			if _replay.is_valid():
				_replay.call()

	## The numbers of the profile this node animates with; 0 without a `juice` export.
	func _juice_signature() -> int:
		if not "juice" in _node:
			return 0
		return EditorPreview.signature(JuiceProfile.resolve(_node.get("juice") as JuiceProfile))

	func _stop_watching() -> void:
		if _tree != null and _tree.process_frame.is_connected(_on_frame):
			_tree.process_frame.disconnect(_on_frame)
		_tree = null


## Hash of every stored value of a resource and of the resources it holds, so an inspector
## edit anywhere inside a JuiceProfile changes it. Cached per frame: every previewing node of
## a showcase reads the same profile.
static var _signatures: Dictionary[int, int] = {}
static var _signatures_frame: int = -1


static func signature(res: Resource) -> int:
	if res == null:
		return 0
	var frame: int = Engine.get_process_frames()
	if frame != _signatures_frame:
		_signatures.clear()
		_signatures_frame = frame
	var id: int = res.get_instance_id()
	if not _signatures.has(id):
		var values: Array = []
		_collect(res, values, 0)
		_signatures[id] = values.hash()
	return _signatures[id]


## Depth-limited walk: the juice specs nest two or three levels, never more.
static func _collect(value: Variant, into: Array, depth: int) -> void:
	if depth > 6:
		return
	if value is Resource:
		for prop: Dictionary in (value as Resource).get_property_list():
			if int(prop["usage"]) & PROPERTY_USAGE_STORAGE == 0 or prop["name"] == "script":
				continue
			into.append(prop["name"])
			_collect((value as Resource).get(prop["name"]), into, depth + 1)
	elif value is Array:
		for item: Variant in value:
			_collect(item, into, depth + 1)
	else:
		into.append(value)


## True when a `@tool` component must stay inert: running in the editor with its preview off.
static func is_inert(preview_enabled: bool) -> bool:
	return Engine.is_editor_hint() and not preview_enabled


## `tr(key) % args`, safe where the project translations are not loaded (the editor can
## return the bare key, and formatting a key without placeholders raises an error).
static func tr_format(node: Object, key: StringName, args: Variant) -> String:
	var text: String = node.tr(key)
	return text % args if text.contains("%") else text
