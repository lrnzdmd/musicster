@tool
class_name TutorialPage
extends Resource

## One page of a tutorial: a title and one or two lines in the guide's speech bubble, the pose the
## guide strikes while saying it, and optionally a node to light up and a tiny looping scene.
## Listed in a `TutorialDef`.

## Translation key of the bubble's title (`TUTORIAL_MODE_CLASSIC_1_TITLE`).
@export var title_key: String = ""
## Translation key of the bubble's text: one or two short lines.
@export var body_key: String = ""
## What the guide does on this page: IDLE to introduce, TURN to point at the spotlight, CHEER on
## the last page, SAD on a "watch out" page.
@export var pose: AvatarCatalog.Pose = AvatarCatalog.Pose.IDLE
## Unique name (`%Name`) of a node of the open screen to light up, or empty for none.
@export var spotlight: StringName = &""
## A very simple looping scene shown under the bubble (a card dropping into a slot), or null.
@export var diorama: PackedScene = null
