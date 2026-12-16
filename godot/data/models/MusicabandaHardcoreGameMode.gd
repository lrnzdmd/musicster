class_name MusicabandaHardcoreGameMode
extends MusicabandaGameMode

func _init() -> void:
	super()
	mode_name = tr("MODE_MUSICABANDA_HARDCORE")
	is_hardcore = true

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_MUSICABANDA_HARDCORE")
	is_hardcore = true
