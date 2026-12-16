class_name BaseModal
extends Control

## Base class for modal overlay dialogs in Musicster.
## Handles backdrop fade, centered dialog panel, close button and ESC dismissal.

signal closed

@export var close_on_backdrop: bool = true
## Width of the panel, from `data/look/layout.tres` → Modals. Custom keeps the scene's own size
## (the full-screen browsers). The editor shows the panel at its content width; the real width
## appears in the game.
@export var size_class: LayoutProfile.ModalSize = LayoutProfile.ModalSize.CUSTOM
@export_group("Juice override (this node only)")
## Overrides the project juice profile for this modal; empty uses `data/juice/default.tres`.
@export var juice: JuiceProfile
@export_group("")
@onready var panel_container: PanelContainer = $CenterContainer/PanelContainer

func _ready() -> void:
	var width: float = LayoutProfile.get_default().modal_width(size_class)
	if width > 0.0:
		panel_container.custom_minimum_size.x = width
	# Subtle entrance pop-up animation
	pivot_offset = size * 0.5
	modulate.a = 0.0
	Juice.pop(self, _fx().open_pop)
	Juice.tween_to(self, ^"modulate:a", 1.0, _fx().open_fade)

func close() -> void:
	# Closing wins over a still-running entrance; a second close() replaces the first, so the
	# modal is popped once.
	SoundManager.play("modal_close")
	Juice.stop(self, &"scale")
	Juice.stop(self, &"modulate:a")
	var fx: ModalJuice = _fx()
	var tween: Tween = Juice.begin(self, &"modal_close").set_parallel(true)
	fx.close.tween_property(tween, self, ^"scale", Vector2.ONE * fx.close_scale)
	fx.close.tween_property(tween, self, ^"modulate:a", 0.0)
	tween.chain().tween_callback(_on_close_finished)

func _fx() -> ModalJuice:
	return JuiceProfile.resolve(juice).modals

func _on_close_finished() -> void:
	closed.emit()
	OverlayManager.pop_modal(self)

func on_esc() -> void:
	close()

func _gui_input(event: InputEvent) -> void:
	if close_on_backdrop and event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var panel_rect: Rect2 = panel_container.get_global_rect()
			if not panel_rect.has_point(event.global_position):
				close()
				get_viewport().set_input_as_handled()
