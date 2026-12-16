extends Node

var _tests_passed: int = 0
var _tests_failed: int = 0

func _assert(condition: bool, msg: String) -> void:
    if condition:
        _tests_passed += 1
        print("[ok]   ", msg)
    else:
        _tests_failed += 1
        push_error("[FAIL] " + msg)

func _ready() -> void:
    _run()

func _run() -> void:
    print("--- Running AudioDirector & CassettePlayer Continuous Playback Test ---")

    # 1. CassettePlayer instance
    var cp_scene: PackedScene = load("res://scenes/ui/CassettePlayer.tscn")
    _assert(cp_scene != null, "CassettePlayer.tscn loads as PackedScene")
    var cp: CassettePlayer = cp_scene.instantiate() as CassettePlayer
    add_child(cp)
    _assert(cp != null, "CassettePlayer instantiates")

    var test_url: String = "https://audio-ssl.itunes.apple.com/itunes-assets/AudioPreview221/v4/f0/67/fd/f067fd31-f5e4-d0c7-0e41-15261012f2b4/mzaf_3351098631939327147.plus.aac.p.m4a"

    # 2. Start playback
    cp.start_playback(30.0, test_url)
    _assert(cp.is_playing == true, "cp.is_playing is true after start_playback")
    _assert(cp.time_left == 30.0, "cp.time_left is 30.0")
    _assert(AudioDirector.has_stream(), "AudioDirector has a stream after start_playback")

    # Let it play briefly
    await get_tree().create_timer(1.0).timeout
    _assert(AudioDirector.has_stream(), "AudioDirector stream is still active during playback")

    # 2b. Test live volume adjustment during playback
    SettingsManager.game_music_volume = 0.3
    SettingsManager.apply_settings()
    var expected_db_03: float = linear_to_db(0.3 * AudioDirector.TRACK_GAIN_RATIO) + AudioDirector.get_track_gain_db()
    _assert(is_equal_approx(AudioDirector._player.volume_db, expected_db_03), "AudioDirector._player volume_db updates immediately when game_music_volume changes during playback")

    SettingsManager.game_music_volume = 0.0
    SettingsManager.apply_settings()
    _assert(AudioDirector._player.volume_db <= -79.0, "AudioDirector._player volume_db mutes (-80 dB) immediately during playback when game_music_volume is 0")

    # Restore volume
    SettingsManager.game_music_volume = 0.8
    SettingsManager.apply_settings()

    # 3. Test Pause
    cp.pause_playback("IN PAUSA TEST")
    _assert(cp.is_playing == false, "cp.is_playing is false after pause_playback")
    _assert(AudioDirector.is_paused == true, "AudioDirector.is_paused is true after pause_playback")

    # Test volume adjustment while stream is paused
    SettingsManager.game_music_volume = 0.4
    SettingsManager.apply_settings()
    var expected_db_04: float = linear_to_db(0.4 * AudioDirector.TRACK_GAIN_RATIO) + AudioDirector.get_track_gain_db()
    _assert(is_equal_approx(AudioDirector._player.volume_db, expected_db_04), "AudioDirector._player volume_db updates while stream is paused")
    SettingsManager.game_music_volume = 0.8
    SettingsManager.apply_settings()

    # 4. Test Resume
    cp.resume_playback("IN RIPRODUZIONE TEST")
    _assert(cp.is_playing == true, "cp.is_playing is true after resume_playback")
    _assert(AudioDirector.is_paused == false, "AudioDirector.is_paused is false after resume_playback")
    _assert(AudioDirector.has_stream(), "AudioDirector stream is still active after resume")

    # 5. Test Stop
    cp.stop_playback("STOP TEST")
    _assert(cp.is_playing == false, "cp.is_playing is false after stop_playback")
    _assert(not AudioDirector.has_stream(), "AudioDirector stream cleared after stop_playback")

    # 6. Test Timer Expiration stops playback
    cp.start_playback(0.2, test_url)
    _assert(cp.is_playing == true, "cp.is_playing is true after second start_playback")
    var tracker: Dictionary = {"expired": false}
    cp.time_expired.connect(func(): tracker["expired"] = true)
    
    # Wait for the 0.2s timer to elapse in _process
    await get_tree().create_timer(0.5).timeout
    _assert(tracker["expired"] == true, "time_expired signal emitted when timer reaches zero")
    _assert(cp.is_playing == false, "cp.is_playing is false after timer expired")
    _assert(not AudioDirector.has_stream(), "AudioDirector stream stopped after timer expired")

    print("\n--- Audio Playback Test Summary ---")
    print("Passed: %d, Failed: %d" % [_tests_passed, _tests_failed])
    if _tests_failed == 0:
        print("AUDIO PLAYBACK TEST RESULT: OK")
        get_tree().quit(0)
    else:
        get_tree().quit(1)
