@tool
class_name AvatarTile
extends Button

## One character in the avatar picker: its sticker, its name and the matches won wearing it. A locked one shows only its dark
## silhouette with a "?", no name, and says in the tooltip which achievement unlocks it. The tile
## is a toggle: the picker gives every tile the same `button_group`, so the chosen one stays lit.
##
## Inert in the editor: the scene is authored empty.

## The player picked this character.
signal chosen(avatar_id: StringName)

const SCENE_PATH: String = "res://scenes/ui/components/AvatarTile.tscn"

var avatar_id: StringName = &""


## Instances a tile. Loaded by path, like `AchievementRow`.
static func create() -> AvatarTile:
	return (load(SCENE_PATH) as PackedScene).instantiate() as AvatarTile


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	pressed.connect(func() -> void: chosen.emit(avatar_id))


## Shows `def`. `locked` hides who it is; `hint` is the tooltip of a locked tile ("" for none);
## `wins` the matches won wearing it (hidden while locked).
func setup(def: AvatarDef, locked: bool, hint: String = "", wins: int = 0) -> void:
	avatar_id = def.id
	# Resolved by unique name here, so setup() also works before the tile enters the tree.
	(get_node(^"%Sticker") as AvatarSticker).show_avatar(def, 0, locked)
	(get_node(^"%NameLabel") as Label).text = "???" if locked else tr(def.name_key)
	disabled = locked
	tooltip_text = hint
	var wins_label: Label = get_node(^"%WinsLabel") as Label
	wins_label.text = tr("AVATAR_WINS") % wins
	wins_label.visible = not locked
