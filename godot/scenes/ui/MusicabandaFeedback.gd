class_name MusicabandaFeedback
extends Control

## Non-blocking score beat; appearance belongs to the theme, motion to this node.
var flash: Panel
var points_label: Label
var beat: Tween
var extra_flashes: Array[Panel] = []
var ring_targets: Array[Control] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash = Panel.new()
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.theme_type_variation = &"MusicabandaFlashOk"
	add_child(flash)
	flash.modulate.a = 0.0
	points_label = Label.new()
	points_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	points_label.theme_type_variation = &"MusicabandaPointsOk"
	points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	points_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(points_label)
	points_label.visible = false

func show_points(points: int, targets: Array[Control], verdicts: Array[bool]) -> void:
	clear()
	if targets.is_empty():
		return
	ring_targets = targets.duplicate()
	var success: bool = points > 0 or (points == 0 and verdicts[0])
	points_label.theme_type_variation = &"MusicabandaPointsOk" if success else &"MusicabandaPointsKo"
	points_label.text = tr("MBF_SCORE_POP") % points
	points_label.visible = true
	points_label.modulate.a = 1.0
	var bounds: Rect2 = _target_rect(targets[0])
	points_label.size = Vector2(180, 80)
	points_label.position = bounds.get_center() - points_label.size * 0.5
	points_label.pivot_offset = points_label.size * 0.5
	var fx: CardJuice = JuiceProfile.get_default().card
	points_label.scale = Vector2.ONE * fx.score_points_from_scale
	beat = create_tween()
	beat.set_parallel(true)
	for index: int in range(targets.size()):
		var ring: Panel = flash if index == 0 else Panel.new()
		if index > 0:
			ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(ring)
			move_child(ring, points_label.get_index())
			extra_flashes.append(ring)
		ring.theme_type_variation = &"MusicabandaFlashOk" if verdicts[index] else &"MusicabandaFlashKo"
		var rect: Rect2 = _target_rect(targets[index]).grow(4.0)
		ring.position = rect.position
		ring.size = rect.size
		ring.pivot_offset = ring.size * 0.5
		ring.scale = Vector2.ONE
		ring.modulate.a = 1.0
		fx.score_ring_grow.tween_property(beat, ring, ^"scale", Vector2.ONE * fx.score_ring_scale)
		fx.score_ring_fade.tween_property(beat, ring, ^"modulate:a", 0.0)
	fx.score_points_pop.tween_property(beat, points_label, ^"scale", Vector2.ONE * fx.score_points_peak_scale)
	fx.score_points_settle.tween_property(beat.chain(), points_label, ^"scale", Vector2.ONE)
	beat.chain().tween_interval(fx.score_points_hold)
	fx.score_points_fade.tween_property(beat.chain(), points_label, ^"modulate:a", 0.0)
	beat.chain().tween_callback(func() -> void: points_label.visible = false)
	if success:
		SoundManager.play_success()
	else:
		SoundManager.play_failure()

## Target-local geometry in the shared design canvas, independent of screen pixels.
func _target_rect(target: Control) -> Rect2:
	var transform: Transform2D = get_global_transform().affine_inverse() * target.get_global_transform()
	return transform * Rect2(Vector2.ZERO, target.size)

func _process(_delta: float) -> void:
	for index: int in range(ring_targets.size()):
		if not is_instance_valid(ring_targets[index]):
			continue
		var target: Control = ring_targets[index]
		var ring: Panel = flash if index == 0 else extra_flashes[index - 1]
		var rect: Rect2 = _target_rect(target).grow(4.0)
		ring.position = rect.position
		ring.size = rect.size
		ring.pivot_offset = ring.size * 0.5
		if index == 0:
			points_label.position = rect.get_center() - points_label.size * 0.5

static func punch(control: Control) -> void:
	var previous: Tween = control.get_meta("recognition_punch") as Tween if control.has_meta("recognition_punch") else null
	if previous != null and previous.is_valid():
		previous.kill()
	var fx: CardJuice = JuiceProfile.get_default().card
	control.pivot_offset = control.size * 0.5
	control.scale = Vector2.ONE * fx.option_press_from_scale
	var tween: Tween = control.create_tween()
	control.set_meta("recognition_punch", tween)
	fx.option_press_up.tween_property(tween, control, ^"scale", Vector2.ONE * fx.option_press_peak_scale)
	fx.option_press_settle.tween_property(tween, control, ^"scale", Vector2.ONE)

static func enter(control: Control, index: int) -> void:
	var fx: CardJuice = JuiceProfile.get_default().card
	control.pivot_offset = control.size * 0.5
	control.scale = Vector2.ONE * fx.option_enter_from_scale
	var entrance: Tween = control.create_tween()
	entrance.tween_interval(index * fx.option_enter_stagger)
	fx.option_enter.tween_property(entrance, control, ^"scale", Vector2.ONE)

func clear() -> void:
	if beat != null and beat.is_valid():
		beat.kill()
	flash.modulate.a = 0.0
	for ring: Panel in extra_flashes:
		ring.queue_free()
	extra_flashes.clear()
	ring_targets.clear()
	points_label.visible = false
