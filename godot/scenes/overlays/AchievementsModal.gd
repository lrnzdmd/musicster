class_name AchievementsModal
extends BaseModal

## The player's achievements, opened from the lobby: the counter "23 / 40" in the header
## and every achievement as an `AchievementRow`, grouped by category. A ghost track shows only that
## it exists until it is unlocked. Opening the modal marks everything as seen, which clears the
## lobby button's "nuova" badge; the rows still show which ones were new when it opened.

@onready var header: ModalHeader = %Header
@onready var _list: VBoxContainer = %List


func _ready() -> void:
	super._ready()
	header.close_pressed.connect(_on_close_pressed)
	populate()
	Progression.mark_all_seen()
	Tutorials.show_intro(&"screen_achievements")


## Rebuilds the list from the catalog and the player's progress.
func populate() -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var catalog: AchievementCatalog = Progression.catalog()
	var total: int = catalog.enabled_defs().size()
	header.kicker = tr("ACHIEVEMENTS_COUNTER") % [Progression.unlocked_count(), total]
	for category: int in AchievementDef.Category.size():
		var defs: Array[AchievementDef] = catalog.in_category(category as AchievementDef.Category)
		if defs.is_empty():
			continue
		var heading: Label = Label.new()
		heading.theme_type_variation = &"LabelSubheading"
		heading.text = tr("ACHIEVEMENTS_CAT_%d" % category)
		_list.add_child(heading)
		for def: AchievementDef in defs:
			var row: AchievementRow = AchievementRow.create()
			_list.add_child(row)
			var unlocked_at: int = int(Progression.store().unlocked.get(str(def.id), 0))
			var is_new: bool = unlocked_at > 0 and not Progression.store().is_seen(def.id)
			row.setup(def, unlocked_at, Progression.progress_of(def), is_new)
			if is_new:
				row.resized.connect(func() -> void: row.pivot_offset = row.size * 0.5)
				Juice.pop(row, JuiceProfile.resolve(juice).progression.row_pop)


func _on_close_pressed() -> void:
	close()
