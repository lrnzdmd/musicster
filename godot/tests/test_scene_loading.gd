extends Node

## Smoke test: every scene must load, instantiate and enter the tree without
## errors after the theme migration. A broken .tscn fails here loudly instead of
## surfacing as a missing node at runtime.
##
## Run: godot --headless --path godot res://tests/test_scene_loading.tscn

const SCENES := [
	"res://scenes/app/Main.tscn",
	"res://scenes/app/LobbyScene.tscn",
	"res://scenes/app/WaitingRoomScene.tscn",
	"res://scenes/app/GameScene.tscn",
	"res://scenes/app/MusicQuizScene.tscn",
	"res://scenes/app/MusicabandaScene.tscn",
	"res://scenes/app/AnswerRoundScene.tscn",
	"res://scenes/app/HandSortScene.tscn",
	"res://scenes/app/IntroFlashScene.tscn",
	"res://scenes/overlays/CollectionModal.tscn",
	"res://scenes/overlays/AchievementsModal.tscn",
	"res://scenes/overlays/DeckViewModal.tscn",
	"res://scenes/overlays/ConfirmModal.tscn",
	"res://scenes/overlays/RandomDeckModal.tscn",
	"res://scenes/overlays/YearEditModal.tscn",
	"res://scenes/overlays/ExitConfirmModal.tscn",
	"res://scenes/overlays/PauseMenuModal.tscn",
	"res://scenes/overlays/GameOverPodium.tscn",
	"res://scenes/overlays/GameRulesModal.tscn",
	"res://scenes/overlays/NamingDialog.tscn",
	"res://scenes/overlays/PlayModal.tscn",
	"res://scenes/overlays/RemotePauseOverlay.tscn",
	"res://scenes/overlays/SettingsModal.tscn",
	"res://scenes/overlays/SinglePlayerModal.tscn",
	"res://scenes/overlays/StartCountdown.tscn",
	"res://scenes/ui/Card.tscn",
	"res://scenes/ui/CassettePlayer.tscn",
	"res://scenes/ui/ChatBox.tscn",
	"res://scenes/ui/PowerCard.tscn",
	"res://scenes/ui/TokenWallet.tscn",
	"res://scenes/ui/ActiveEffectsStrip.tscn",
	"res://scenes/ui/TimelineSlot.tscn",
	"res://scenes/ui/TimelineView.tscn",
	"res://scenes/ui/components/PowerBar.tscn",
	"res://scenes/ui/components/YearPicker.tscn",
	"res://scenes/ui/components/DecadePicker.tscn",
	"res://scenes/ui/components/OrderPicker.tscn",
	"res://scenes/ui/components/YearRuler.tscn",
	"res://scenes/ui/components/SortableCardRow.tscn",
	"res://scenes/ui/components/SortableCardItem.tscn",
	"res://scenes/ui/components/HandOrderRecap.tscn",
	"res://scenes/ui/components/BetToken.tscn",
	"res://scenes/ui/components/HandOrderRow.tscn",
	"res://scenes/ui/components/HandOrderChip.tscn",
	"res://scenes/overlays/EnemyPickModal.tscn",
	"res://scenes/ui/components/FragmentSteps.tscn",
]

var failures: int = 0

func _run() -> void:
	for path: String in SCENES:
		var label: String = path.get_file()
		if not ResourceLoader.exists(path):
			failures += 1
			print("[FAIL] ", label, " does not exist")
			continue
		var packed: PackedScene = load(path)
		if packed == null:
			failures += 1
			print("[FAIL] ", label, " failed to load")
			continue
		var inst: Node = packed.instantiate()
		if inst == null:
			failures += 1
			print("[FAIL] ", label, " failed to instantiate")
			continue
		add_child(inst)
		await get_tree().process_frame
		await get_tree().process_frame
		print("[ok]   ", label, " loaded and entered the tree")
		inst.queue_free()
		await get_tree().process_frame

	print("SCENE LOAD RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)

func _ready() -> void:
	_run()
