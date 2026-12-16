@tool
class_name AchievementDef
extends Resource

## One achievement (docs/ACHIEVEMENTS_PLAN.md §3.3), an entry of `AchievementCatalog`. The id is
## saved on disk: never rename a shipped one. Name and description are translation keys.

enum Category { FIRST_STEPS, MASTERY, THEFT, ECONOMY, MODES, SOCIAL, COLLECTION }

@export var id: StringName = &""
@export var name_key: String = ""
@export var desc_key: String = ""
## Musical-pip style, no emoji. Empty: the row shows the category's note.
@export var icon: Texture2D = null
@export var category: Category = Category.FIRST_STEPS
## A *Ghost Track*: name and description stay hidden until it is unlocked.
@export var secret: bool = false
@export var condition: AchievementCondition = null
@export var rewards: Array[UnlockReward] = []
## Position inside its category.
@export var order: int = 0
## Lets a designer park one without deleting it.
@export var enabled: bool = true
