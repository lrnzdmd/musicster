extends Node

## Verification of CJK (Chinese, Japanese, Korean) localization and font fallbacks.
## Ensures non-Latin glyphs render properly without tofu / rectangles with numbers.
##
## Run: godot --headless --path godot res://tests/test_cjk_localization.tscn

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	_test_font_fallbacks_configured()
	_test_cjk_glyphs()
	_test_translations()
	_test_shaping()
	print("CJK LOCALIZATION RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _test_font_fallbacks_configured() -> void:
	print("\n[GROUP] font fallbacks")
	var font: Font = load("res://assets/fonts/SpaceGrotesk-Bold.ttf")
	check(font != null, "SpaceGrotesk-Bold.ttf loads")
	check(font.fallbacks.size() >= 2, "SpaceGrotesk-Bold has at least 2 fallback fonts configured (got %d)" % font.fallbacks.size())


func _test_cjk_glyphs() -> void:
	print("\n[GROUP] character coverage")
	var font: Font = load("res://assets/fonts/SpaceGrotesk-Bold.ttf")
	var test_chars: Array[Dictionary] = [
		{"char": "设", "lang": "zh (Simplified Chinese)"},
		{"char": "置", "lang": "zh (Simplified Chinese)"},
		{"char": "設", "lang": "ja/zh (Kanji/Traditional)"},
		{"char": "定", "lang": "ja/zh (Kanji)"},
		{"char": "日", "lang": "ja (Kanji)"},
		{"char": "本", "lang": "ja (Kanji)"},
		{"char": "語", "lang": "ja (Kanji)"},
		{"char": "あ", "lang": "ja (Hiragana)"},
		{"char": "め", "lang": "ja (Hiragana)"},
		{"char": "カ", "lang": "ja (Katakana)"},
		{"char": "ー", "lang": "ja (Katakana prolonged sound)"},
		{"char": "한", "lang": "ko (Hangul)"},
		{"char": "글", "lang": "ko (Hangul)"},
	]
	for item: Dictionary in test_chars:
		var ch: String = item["char"]
		var u: int = ch.unicode_at(0)
		check(font.has_char(u), "font supports '%s' (U+%04X, %s)" % [ch, u, item["lang"]])


func _test_translations() -> void:
	print("\n[GROUP] translations in strings.csv")
	var prev_locale: String = TranslationServer.get_locale()
	for lang: String in ["zh", "ja", "ko"]:
		TranslationServer.set_locale(lang)
		var tr_settings: String = tr("SETTINGS_HEADER")
		check(not tr_settings.is_empty() and tr_settings != "SETTINGS_HEADER",
			"locale '%s' translates SETTINGS_HEADER -> '%s'" % [lang, tr_settings])
	TranslationServer.set_locale(prev_locale)


func _test_shaping() -> void:
	print("\n[GROUP] text shaping")
	var font: Font = load("res://assets/fonts/SpaceGrotesk-Bold.ttf")
	var ts: TextServer = TextServerManager.get_primary_interface()
	var test_phrases: Array[String] = [
		"设置",
		"設定",
		"日本語",
		"ひらがな",
		"カタカナ",
		"한국어",
	]
	for s: String in test_phrases:
		var shaped: RID = ts.create_shaped_text()
		ts.shaped_text_add_string(shaped, s, font.get_rids(), 24)
		ts.shaped_text_shape(shaped)
		var glyphs: Array[Dictionary] = ts.shaped_text_get_glyphs(shaped)
		var all_valid: bool = not glyphs.is_empty()
		for g: Dictionary in glyphs:
			var font_rid: RID = g["font_rid"]
			if font_rid == RID():
				all_valid = false
				break
		check(all_valid, "phrase '%s' shaped with valid font RIDs (glyphs=%d)" % [s, glyphs.size()])
		ts.free_rid(shaped)
