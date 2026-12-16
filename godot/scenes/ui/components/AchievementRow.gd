@tool
class_name AchievementRow
extends PanelContainer

## One achievement in the Achievements modal: its note (or icon), name, description or "Ghost Track" while
## a secret one is locked, a progress bar, the "Sblocca: ..." line of its rewards and the date it
## was unlocked. The node tree lives in `AchievementRow.tscn`; this script only fills it and decides
## nothing. Inert in the editor: the scene is authored empty.

const SCENE_PATH: String = "res://scenes/ui/components/AchievementRow.tscn"
## The note each category wears when the achievement has no icon of its own (procedural pips).
const CATEGORY_NOTES: Dictionary = {
	AchievementDef.Category.FIRST_STEPS: "♪",
	AchievementDef.Category.MASTERY: "♬",
	AchievementDef.Category.THEFT: "♫",
	AchievementDef.Category.ECONOMY: "♩",
	AchievementDef.Category.MODES: "♬",
	AchievementDef.Category.SOCIAL: "♫",
	AchievementDef.Category.COLLECTION: "♩",
}

@onready var _note: Label = %Note
@onready var _icon: TextureRect = %Icon
@onready var _name: Label = %NameLabel
@onready var _desc: Label = %DescLabel
@onready var _bar: ProgressBar = %Bar
@onready var _reward: Label = %RewardLabel
@onready var _date: Label = %DateLabel
@onready var _new_dot: Label = %NewDot


## Instances a row. Loaded by path: a `preload` of the scene that references this script is a cycle.
static func create() -> AchievementRow:
	return (load(SCENE_PATH) as PackedScene).instantiate() as AchievementRow


## Shows `def`. `unlocked_at` is the unix time of the unlock (0 = still locked), `progress` the
## (current, target) of its bar, `is_new` whether the player has not looked at it yet.
func setup(def: AchievementDef, unlocked_at: int, progress: Vector2i, is_new: bool = false) -> void:
	var done: bool = unlocked_at > 0
	var hidden: bool = def.secret and not done
	theme_type_variation = &"AchievementRowDone" if done else &"AchievementRow"
	_name.text = tr("GHOST_TRACK") if hidden else tr(def.name_key)
	_desc.text = tr("GHOST_TRACK_DESC") if hidden else tr(def.desc_key)
	_icon.texture = def.icon
	_icon.visible = def.icon != null
	_note.visible = def.icon == null
	_note.text = CATEGORY_NOTES.get(def.category, "♪")
	_bar.visible = not done and not hidden and progress.y > 0
	if _bar.visible:
		_bar.max_value = progress.y
		_bar.value = progress.x
	var rewards: PackedStringArray = []
	if not hidden:
		for reward: UnlockReward in def.rewards:
			if reward != null:
				rewards.append(reward.describe())
	_reward.text = tr("ACHIEVEMENTS_UNLOCK_LINE") % ", ".join(rewards) if not rewards.is_empty() else ""
	_reward.visible = not rewards.is_empty()
	_date.text = tr("ACHIEVEMENTS_DONE_ON") % Time.get_date_string_from_unix_time(unlocked_at) if done else (
		"%d / %d" % [progress.x, progress.y] if _bar.visible else "")
	_date.visible = not _date.text.is_empty()
	_new_dot.text = tr("ACHIEVEMENTS_NEW")
	_new_dot.visible = is_new
