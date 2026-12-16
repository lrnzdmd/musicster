@tool
class_name TutorialDef
extends Resource

## One tutorial: the pages a guide character tells the first time a player opens a mode or a
## screen. Listed in `TutorialCatalog` (`data/tutorials/catalog.tres`); shown through `Tutorials`.

## INTRO is a modal, opened only where no clock runs (a screen, the solo setup, the waiting room).
## TIP is one non-modal bubble inside a match, which never takes input or pauses anything.
enum Kind { INTRO, TIP }

## Stable id, saved in settings.json once dismissed: never rename a shipped one. A mode's is
## `BaseGameMode.tutorial_id()` (`mode_classic`), a screen's starts with `screen_`.
@export var id: StringName = &""
@export var kind: Kind = Kind.INTRO
## The avatar id of the character telling it; one free from the first launch
## (`ProgressionConfig.base_avatars`), so a guide never spoils a reward.
@export var guide: StringName = &""
@export var pages: Array[TutorialPage] = []
