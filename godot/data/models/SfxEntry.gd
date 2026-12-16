@tool
class_name SfxEntry
extends Resource

## One sound effect of the game: which file, how loud, how often, and whether it plays at all.
## Listed in `data/sfx/default.tres` (`SfxCatalog`); `SoundManager.play(id)` reads it.
##
## Turn `enabled` off to silence an effect without touching the code that asks for it, or drop
## another file into `stream` to replace it. "Play" in the inspector previews it in the editor.

## The name the code asks for: `SoundManager.play("chat_message")`.
@export var id: StringName = &""
## What it is for, in a few words: the dock and the inspector show it.
@export var note: String = ""
## Off = the game never plays it. The code that asks for it keeps working.
@export var enabled: bool = true
## The sound file. Drop another .wav or .ogg here to replace the effect.
@export var stream: AudioStream = null
## Extra gain on top of the player's SFX volume.
@export_range(-30.0, 12.0, 0.5, "suffix:dB") var volume_db: float = 0.0
## Random pitch variation, +/-: 0.05 is a little (keeps a repeated sound from sounding canned).
@export_range(0.0, 0.5, 0.01) var pitch_rand: float = 0.0
## How many copies of this sound may play at once; a new one steals the oldest.
@export_range(1, 8, 1) var max_voices: int = 2
## Seconds that must pass before the same sound can play again (anti-spam).
@export_range(0.0, 2.0, 0.01, "suffix:s") var cooldown: float = 0.05

@export_group("Editor Preview")
@export_tool_button("Play", "Play") var _preview_button: Callable = preview


## Plays the sound once at its own volume and pitch, from a throwaway player. Editor only, and
## only when asked: the game never calls it.
func preview() -> void:
	if not Engine.is_editor_hint() or stream == null:
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	player.finished.connect(player.queue_free)
	tree.root.add_child(player)
	player.play()
