class_name AvatarPickerModal
extends BaseModal

## The avatar picker, opened from the lobby profile: every character of `AvatarCatalog` as an
## `AvatarTile`. The ones the player has not unlocked are dark silhouettes with a "?" and cannot be
## picked. Picking one saves it (`SettingsManager.avatar`) and closes the modal; in a room the
## others' seats follow through the roster.

@onready var header: ModalHeader = %Header
@onready var _grid: GridContainer = %Grid
## "Musicista del giorno: <name>": the character that wins an achievement today.
@onready var _daily: Label = %DailyLabel


func _ready() -> void:
	super._ready()
	header.close_pressed.connect(_on_close_pressed)
	populate()
	Tutorials.show_intro(&"screen_avatars")


## Rebuilds the grid from the catalog and the player's unlocks.
func populate() -> void:
	for child: Node in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	var group := ButtonGroup.new()
	var unlocked: int = 0
	var all: Array[AvatarDef] = Avatars.available()
	for def: AvatarDef in all:
		var locked: bool = not Progression.is_avatar_unlocked(def.id)
		if not locked:
			unlocked += 1
		var tile: AvatarTile = AvatarTile.create()
		tile.button_group = group
		tile.setup(def, locked, _hint(def) if locked else "", Progression.avatar_wins(def.id))
		tile.button_pressed = def.id == Avatars.local_avatar
		tile.chosen.connect(_on_chosen)
		_grid.add_child(tile)
	header.kicker = tr("AVATAR_COUNTER") % [unlocked, all.size()]
	var daily: AvatarDef = Avatars.daily_def()
	_daily.visible = daily != null
	if daily != null:
		_daily.text = tr("AVATAR_DAILY") % tr(daily.name_key)


## "Sblocca con <achievement>" for a locked character, or a plain "locked" when no achievement
## gives it yet.
func _hint(def: AvatarDef) -> String:
	var unlocker: AchievementDef = Progression.unlocker_of_avatar(def.id)
	if unlocker == null:
		return tr("AVATAR_LOCKED")
	return tr("AVATAR_LOCKED_BY") % tr(unlocker.name_key)


func _on_chosen(avatar_id: StringName) -> void:
	SoundManager.play("token_bling")
	SettingsManager.avatar = String(avatar_id)
	SettingsManager.apply_avatar()
	SettingsManager.save_settings()
	close()


func _on_close_pressed() -> void:
	close()
