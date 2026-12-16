extends Node

## Root orchestrator for Musicster
## Drives initial boots and background cross-fade.

@onready var title_bg: ColorRect = $BackgroundLayer/TitleBackground
@onready var table_bg: ColorRect = $BackgroundLayer/TableFeltBackground

func _ready() -> void:
	SceneRouter.scene_changed.connect(_on_scene_changed)
	# Start directly in the Lobby scene
	SceneRouter.change_scene(SceneRouter.AppScene.LOBBY)

func _on_scene_changed(new_scene: SceneRouter.AppScene) -> void:
	var tween: Tween = create_tween().set_parallel(true)
	var fade: TweenSpec = JuiceProfile.get_default().screens.background_crossfade
	# Title background in the menus, table background everywhere else (WaitingRoom, Game).
	var title_alpha: float = 1.0 if new_scene == SceneRouter.AppScene.LOBBY else 0.0
	fade.tween_property(tween, title_bg, ^"modulate:a", title_alpha)
	fade.tween_property(tween, table_bg, ^"modulate:a", 1.0 - title_alpha)
