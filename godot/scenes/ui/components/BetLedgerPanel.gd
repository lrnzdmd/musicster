@tool
class_name BetLedgerPanel
extends PanelContainer

## "SCOMMESSE": the bets of the turn beside the Classic table, in the order they would steal (the
## first to bet is the first to steal), each with the bettor's small `BetToken`, where they bet and
## how the bet stands; under them, one quiet line about the other opponents (who passes, who has no
## tokens, who is still thinking). At the verdict every row says how its bet ended and the winning
## one lights up. It fills the empty left side of the table while the bets are open, mirroring the
## "ULTIMI BRANI" list on the right.
##
## It decides nothing: `HudPresenter.update_bet_ledger()` composes the rows (`BetLedgerRow.setup`)
## from the turn state every peer already has. Rows are kept by bettor, so a moved or confirmed bet
## updates in place and only a new one pops in. The look is the theme's (`BetLedger`,
## `BetLedgerCaption`, the rows' roles), the motion `JuiceProfile.bet_ledger`.
##
## Previewable in the editor ("Editor Preview" group, see EditorPreview). Preview rows are built at
## runtime like the game's, so they are never saved into the scene.

@export_group("Rows")
## How many bets get a row; the rest are counted in the line under them.
@export_range(1, 8) var max_rows: int = 5

@export_group("Juice override (this node only)")
## Local juice for this panel only; empty = the project default (`data/juice/default.tres`).
@export var juice: JuiceProfile

@export_group("Editor Preview")
## Brings the list to life in the editor so its rows can be tuned without a match. The game never
## sets any value of this group.
@export var preview_enabled: bool = false:
	set(value):
		preview_enabled = value
		_preview.sync(value)
@export var preview_names: PackedStringArray = ["Maya", "Frankie", "Dr. GanjaWeed", "Ciuccellona"]
@export var preview_colors: PackedColorArray = [Color(1.0, 0.165, 0.427), Color(1.0, 0.85, 0.1), Color(0.0, 0.85, 0.95), Color(0.6, 0.4, 1.0)]
@export_tool_button("Add bet", "Add") var _preview_add_button: Callable = _preview_add
@export_tool_button("Confirm all", "Lock") var _preview_confirm_button: Callable = _preview_confirm
@export_tool_button("Verdict: first one steals", "Favorites") var _preview_win_button: Callable = _preview_win
@export_tool_button("Clear", "Clear") var _preview_clear_button: Callable = _preview_clear

@onready var _hint: Label = %Hint
@onready var _rows: VBoxContainer = %Rows
@onready var _empty: Label = %Empty
@onready var _others: Label = %Others

## True from the first `show_bets` until `hide_ledger`.
var _open: bool = false
var _preview: EditorPreview.Driver = EditorPreview.Driver.new(self, _preview_values, _apply_preview)
## The bets the preview shows (the same dictionaries the game passes).
var _preview_entries: Array = []


func _ready() -> void:
	if EditorPreview.is_inert(preview_enabled):
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not preview_enabled:
		# Hidden until the bets open.
		visible = false
		modulate.a = 0.0
	_preview.sync(preview_enabled)


## Shows the bets: `entries` best priority first (the dictionaries of `BetLedgerRow.setup`),
## `others` the line about the opponents without a bet (may be empty), `hint` the rule line under
## the title, `empty_text` what an empty list says (empty keeps the scene's "no bets yet").
## Fades the panel in when it was hidden.
func show_bets(entries: Array, others: String, hint: String, empty_text: String = "") -> void:
	if not is_node_ready():
		return
	var existing: Dictionary = {}
	for row: Node in _rows.get_children():
		existing[(row as BetLedgerRow).peer] = row
	var kept: Dictionary = {}
	var shown: int = mini(entries.size(), max_rows)
	for index: int in shown:
		var entry: Dictionary = entries[index]
		var peer: int = int(entry.get("peer", 0))
		var row: BetLedgerRow = existing.get(peer) as BetLedgerRow
		var is_new: bool = row == null
		var had_won: bool = not is_new and row.state == BetLedgerRow.State.WON
		if is_new:
			row = BetLedgerRow.create()
			_rows.add_child(row)
		row.setup(entry)
		_rows.move_child(row, index)
		kept[peer] = true
		if is_inside_tree():
			if is_new:
				_pop(row)
			elif row.state == BetLedgerRow.State.WON and not had_won:
				_celebrate(row)
	for peer: Variant in existing:
		if not kept.has(peer):
			var gone: Node = existing[peer]
			_rows.remove_child(gone)
			gone.queue_free()
	var line: String = others
	if entries.size() > shown:
		var more: String = EditorPreview.tr_format(self, &"BET_LEDGER_MORE", entries.size() - shown)
		line = more if line.is_empty() else "%s  ·  %s" % [more, line]
	_others.text = line
	_others.visible = not line.is_empty()
	_empty.visible = entries.is_empty()
	if not empty_text.is_empty():
		_empty.text = empty_text
	_hint.text = hint
	_hint.visible = not hint.is_empty()
	if not _open:
		_open = true
		visible = true
		if is_inside_tree():
			Juice.tween_to(self, ^"modulate:a", 1.0, _fx().panel_in)
		else:
			modulate.a = 1.0


## Fades the panel out and forgets its rows (the next turn starts).
func hide_ledger() -> void:
	if not _open or not is_node_ready():
		return
	_open = false
	if not is_inside_tree():
		_clear_now()
		return
	Juice.tween_to(self, ^"modulate:a", 0.0, _fx().panel_out).finished.connect(func() -> void:
		if not _open:
			_clear_now()
	)


## True while the bets list is up.
func is_open() -> bool:
	return _open


## How many bets have a row.
func get_row_count() -> int:
	return _rows.get_child_count() if is_node_ready() else 0


func _clear_now() -> void:
	visible = false
	for row: Node in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()


func _pop(row: Control) -> void:
	row.resized.connect(func() -> void: row.pivot_offset = row.size * 0.5)
	Juice.pop(row, _fx().row_pop)


func _celebrate(row: Control) -> void:
	row.pivot_offset = row.size * 0.5
	Juice.punch(row, _fx().win_punch)
	Juice.flash(row, _fx().win_flash)


func _fx() -> BetLedgerJuice:
	return JuiceProfile.resolve(juice).bet_ledger


# --- Editor preview ---

## The list has no resting state to show: bets come and go through the tool buttons.
func _preview_values() -> Array:
	return []


func _apply_preview() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_show_preview()


func _show_preview() -> void:
	show_bets(_preview_entries, EditorPreview.tr_format(self, &"BET_OTHER_PASSED", "Pappo"), tr("BET_LEDGER_HINT_STEAL"))


func _preview_add() -> void:
	if not _preview.allows_action() or preview_names.is_empty():
		return
	var index: int = _preview_entries.size() % preview_names.size()
	var color: Color = preview_colors[index % preview_colors.size()] if not preview_colors.is_empty() else Color.WHITE
	_preview_entries.append({"peer": _preview_entries.size() + 2, "name": preview_names[index], "color": color,
		"seq": _preview_entries.size() + 1,
		"where": EditorPreview.tr_format(self, &"BET_WHERE_BETWEEN", [1970 + index * 5, 1975 + index * 5]),
		"status": tr("BET_STATE_DECIDING"), "state": BetLedgerRow.State.DECIDING})
	_show_preview()


func _preview_confirm() -> void:
	if not _preview.allows_action():
		return
	for entry: Dictionary in _preview_entries:
		entry["state"] = BetLedgerRow.State.CONFIRMED
		entry["status"] = tr("BET_STATE_CONFIRMED")
	_show_preview()


func _preview_win() -> void:
	if not _preview.allows_action():
		return
	for index: int in _preview_entries.size():
		var entry: Dictionary = _preview_entries[index]
		entry["state"] = BetLedgerRow.State.WON if index == 0 else BetLedgerRow.State.MISSED
		entry["status"] = tr("BET_STATE_STOLE") if index == 0 else tr("BET_STATE_MISSED")
	_show_preview()


## Clears only a previewing panel, never an inert one whose children belong to the edited scene.
func _preview_clear() -> void:
	if not _preview.allows_action():
		return
	_preview_entries.clear()
	_show_preview()
