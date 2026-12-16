class_name StartCountdown
extends Control

## Fullscreen dramatic countdown overlay before match start.
## Displays "3", "2", "1", "VIA!" with punchy scale-pop tweens, SFX, and input blocking.

signal countdown_finished

@export_group("Juice override (this node only)")
## Overrides the project juice profile for this overlay; empty uses `data/juice/default.tres`.
@export var juice: JuiceProfile
@export_group("")

@onready var count_label: Label = $CenterContainer/CountLabel
@onready var backdrop: ColorRect = $Backdrop

func _ready() -> void:
	# Ensure overlay blocks inputs to elements underneath
	mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	count_label.pivot_offset = count_label.size / 2.0
	count_label.text = ""

func start_countdown() -> void:
	show()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_run_countdown_sequence()

func _run_countdown_sequence() -> void:
	var steps: Array[Dictionary] = [
		{"text": "3", "role": &"CountdownStep", "is_via": false},
		{"text": "2", "role": &"CountdownStep", "is_via": false},
		{"text": "1", "role": &"CountdownStep", "is_via": false},
		{"text": "VIA!", "role": &"CountdownVia", "is_via": true}
	]

	for step in steps:
		await _animate_step(step["text"], step["role"], step["is_via"])

	# Grace period / fade out before dismissing
	var fade_tween: Tween = Juice.tween_to(self, ^"modulate:a", 0.0, _fx().countdown_dismiss)
	await fade_tween.finished

	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()
	modulate.a = 1.0
	countdown_finished.emit()

func _animate_step(text_value: String, role: StringName, is_via: bool) -> void:
	count_label.text = text_value
	count_label.theme_type_variation = role
	count_label.pivot_offset = count_label.size / 2.0

	if is_via:
		SoundManager.play_success()
	else:
		SoundManager.play_card_place()
		SoundManager.play_chip_clack()

	# Scale pop & punch tween
	var fx: ModalJuice = _fx()
	count_label.scale = fx.countdown_pop.from_scale
	count_label.modulate.a = 0.0

	var tween: Tween = Juice.begin(count_label, &"countdown")
	# Pop in with overshoot, fading in alongside.
	fx.countdown_pop.tween.tween_property(tween, count_label, ^"scale", Vector2.ONE * fx.countdown_pop.overshoot)
	fx.countdown_fade_in.tween_property(tween.parallel(), count_label, ^"modulate:a", 1.0)

	# Settle down to rest.
	fx.countdown_pop.settle.tween_property(tween, count_label, ^"scale", Vector2.ONE)

	# Hold, then (numbers only) grow and fade out; the exit runs alongside the hold.
	tween.tween_interval(fx.countdown_via_hold if is_via else fx.countdown_hold)
	if not is_via:
		fx.countdown_exit.tween_property(tween.parallel(), count_label, ^"scale", Vector2.ONE * fx.countdown_exit_scale)
		fx.countdown_exit_fade.tween_property(tween.parallel(), count_label, ^"modulate:a", 0.0)

	await tween.finished

func _fx() -> ModalJuice:
	return JuiceProfile.resolve(juice).modals
