extends Node

## Contract of the Tuning Lab (docs/LOOK_TUNING_PLAN.md, Phase 3; `tools/tuning_lab.tscn`).
##
## 1. The lab builds, with one tab per section, the two showcases among them.
## 2. Every note points at a file that exists, and says whether an edit there is global.
## 3. An autoplay in a hidden tab presses nothing; shown again, it presses.
## 4. The sizes section builds its cards at the sizes of `data/look/layout.tres`.
##
## Run: godot --headless --path godot res://tests/test_tuning_lab.tscn

const LAB: String = "res://tools/tuning_lab.tscn"
const SECTIONS: Array[String] = ["Inizia qui", "HUD", "Carte e foil", "Stinger", "Misure", "Sfondo"]

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	var lab: Control = (load(LAB) as PackedScene).instantiate() as Control
	add_child(lab)
	await _frames(5)
	var tabs: TabContainer = lab.get_node("%Sections") as TabContainer
	_check_sections(tabs)
	_check_notes(lab)
	await _check_hidden_autoplay(tabs)
	await _check_layout(tabs)
	lab.queue_free()
	await _frames(2)
	print("TUNING LAB RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _check_sections(tabs: TabContainer) -> void:
	print("\n[GROUP] one tab per section")
	check(tabs != null, "the lab has its Sections tabs")
	for i: int in SECTIONS.size():
		check(tabs.get_tab_title(i) == SECTIONS[i], "tab %d is \"%s\"" % [i, SECTIONS[i]])
	check(tabs.current_tab == 0, "the lab opens on \"Inizia qui\"")


func _check_notes(lab: Node) -> void:
	print("\n[GROUP] every note opens a file that exists")
	var notes: Array[Node] = lab.find_children("*", "TuningNote", true, false)
	check(notes.size() >= 10, "the lab carries %d notes" % notes.size())
	for node: Node in notes:
		var note: TuningNote = node as TuningNote
		check(note.file_path.is_empty() or ResourceLoader.exists(note.file_path), "%s points at an existing file (%s)" % [note.name, note.file_path])
		check(not note.title.is_empty() and not (note.get_node("%Badge") as Label).text.is_empty(), "%s shows a title and its scope" % note.name)


func _check_hidden_autoplay(tabs: TabContainer) -> void:
	print("\n[GROUP] an autoplay in a hidden tab presses nothing")
	var autoplay: ShowcaseAutoplay = tabs.get_node("HUD/Autoplay") as ShowcaseAutoplay
	check(autoplay != null and autoplay.preview_enabled, "the HUD tab carries its autoplay")
	if autoplay == null:
		return
	autoplay.interval = 0.05
	await get_tree().create_timer(0.3).timeout
	var hidden_cursor: int = autoplay._cursor
	await get_tree().create_timer(0.3).timeout
	check(autoplay._cursor == hidden_cursor, "hidden, the HUD autoplay stays put")
	tabs.current_tab = 1
	await get_tree().create_timer(0.4).timeout
	check(autoplay._cursor != hidden_cursor or autoplay._presses.size() == 1, "shown, the HUD autoplay presses")
	var status: Label = tabs.get_node("HUD/Margin/Rows/AutoplayStatus") as Label
	check(status != null and status.text.begins_with("AUTOPLAY"), "the autoplay says what it is doing on the canvas")
	tabs.current_tab = 0
	await _frames(2)


func _check_layout(tabs: TabContainer) -> void:
	print("\n[GROUP] the sizes section follows the layout profile")
	tabs.current_tab = 4
	await _frames(3)
	var preview: LayoutPreview = tabs.get_node("Misure/Rows/LayoutPreview") as LayoutPreview
	var cards: Array[Node] = preview.find_children("*", "CardUI", true, false)
	var layout: LayoutProfile = LayoutProfile.get_default()
	check(cards.size() == 2, "it shows a table card and an answer card")
	if cards.size() == 2:
		check((cards[0] as Control).custom_minimum_size == layout.table_card_size(), "the table card has the table size")
		check((cards[1] as Control).custom_minimum_size == layout.option_card_size(), "the answer card has the answer size")


func _frames(count: int) -> void:
	for _i: int in count:
		await get_tree().process_frame
