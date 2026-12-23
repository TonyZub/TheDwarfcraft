extends TestCase
## Юнит-тесты слоя пользовательских настроек SettingsStore (src/persistence/settings_store.gd).
## Контракт: docs/architecture/stage4-pve-mvp-contract.md (§2), DEC-004.
## Все тесты используют PID-изолированные пути в user://test_settings_store и чистят их в after_each().

const TEST_DIR: String = "user://test_settings_store"

var _created_stores: Array[SettingsStore] = []
var _saved_override: String = ""


func before_each() -> void:
	_saved_override = SettingsStore.test_settings_path_override
	SettingsStore.test_settings_path_override = ""
	_created_stores.clear()


func after_each() -> void:
	for store: SettingsStore in _created_stores:
		var _rm: Error = store.delete_settings()
	_created_stores.clear()
	SettingsStore.test_settings_path_override = _saved_override


func _make_isolated_store(tag: String) -> SettingsStore:
	var path: String = "%s/p%d_%s.json" % [TEST_DIR, OS.get_process_id(), tag]
	var store: SettingsStore = SettingsStore.new(path)
	var _rm: Error = store.delete_settings()
	_created_stores.append(store)
	return store


func _write_raw(path: String, text: String) -> void:
	var _dir_err: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "Must be able to write test fixture at %s" % path)
	if file != null:
		file.store_string(text)
		file.close()


func test_load_returns_defaults_when_missing() -> void:
	var store: SettingsStore = _make_isolated_store("missing")
	assert_false(store.has_settings(), "Settings file must not exist before first save")

	var loaded: SettingsStore.SettingsData = store.load_settings()
	assert_not_null(loaded)
	assert_eq(loaded.schema_version, SettingsStore.SCHEMA_VERSION)
	assert_true(loaded.sound_enabled, "Default sound_enabled must be true")
	assert_approx_eq(loaded.sfx_volume, 0.8, 0.0001, "Default sfx_volume must be 0.8")
	assert_true(loaded.music_enabled, "Default music_enabled must be true")
	assert_approx_eq(loaded.music_volume, SettingsStore.DEFAULT_MUSIC_VOLUME, 0.0001, "Default music_volume must be 0.45")
	assert_eq(loaded.locale, SettingsStore.DEFAULT_LOCALE, "Default locale must be 'auto'")
	assert_false(store.has_settings(), "load_settings must not create file when missing")


func test_save_and_load_roundtrip_and_overwrite_cleanly() -> void:
	var store: SettingsStore = _make_isolated_store("roundtrip")
	var data: SettingsStore.SettingsData = SettingsStore.SettingsData.new()
	data.sound_enabled = false
	data.sfx_volume = 0.45

	assert_eq(store.save_settings(data), OK, "save_settings must return OK")
	assert_true(store.has_settings(), "Settings file must exist after save_settings")
	assert_false(FileAccess.file_exists(store.get_settings_path() + ".tmp"), "Temp file must be cleaned up")

	var reloaded: SettingsStore.SettingsData = store.load_settings()
	assert_not_null(reloaded)
	assert_eq(reloaded.schema_version, SettingsStore.SCHEMA_VERSION)
	assert_false(reloaded.sound_enabled, "sound_enabled=false must survive roundtrip")
	assert_approx_eq(reloaded.sfx_volume, 0.45, 0.0001, "sfx_volume must survive roundtrip")

	# Перезапись с выходом громкости за пределы [0, 1] должна зажать значение.
	var data2: SettingsStore.SettingsData = SettingsStore.SettingsData.new()
	data2.sound_enabled = true
	data2.sfx_volume = 1.75
	assert_eq(store.save_settings(data2), OK, "Second save must overwrite cleanly")

	var reloaded2: SettingsStore.SettingsData = store.load_settings()
	assert_true(reloaded2.sound_enabled)
	assert_approx_eq(reloaded2.sfx_volume, 1.0, 0.0001, "sfx_volume must clamp to 1.0")


func test_corrupt_json_and_bad_schema_fallback_safely_to_defaults() -> void:
	# 1. Битый JSON.
	var corrupt_store: SettingsStore = _make_isolated_store("corrupt_json")
	_write_raw(corrupt_store.get_settings_path(), "{not valid json!!!")
	var res1: SettingsStore.SettingsData = corrupt_store.load_settings()
	assert_not_null(res1)
	assert_true(res1.sound_enabled, "Corrupt JSON must fallback to sound_enabled=true")
	assert_approx_eq(res1.sfx_volume, 0.8, 0.0001, "Corrupt JSON must fallback to sfx_volume=0.8")

	# 2. Неподдерживаемая версия схемы.
	var bad_schema_store: SettingsStore = _make_isolated_store("bad_schema")
	_write_raw(bad_schema_store.get_settings_path(), '{"schema_version": 99, "sound_enabled": false, "sfx_volume": 0.2}')
	var res2: SettingsStore.SettingsData = bad_schema_store.load_settings()
	assert_not_null(res2)
	assert_true(res2.sound_enabled, "Unsupported schema must fallback to defaults")
	assert_approx_eq(res2.sfx_volume, 0.8, 0.0001)

	# 3. Некорректный корневой тип JSON (массив вместо словаря).
	var array_store: SettingsStore = _make_isolated_store("json_array")
	_write_raw(array_store.get_settings_path(), "[1, 2, 3]")
	var res3: SettingsStore.SettingsData = array_store.load_settings()
	assert_not_null(res3)
	assert_true(res3.sound_enabled)
	assert_approx_eq(res3.sfx_volume, 0.8, 0.0001)


func test_override_priority_and_rejects_non_user_paths() -> void:
	var pid: int = OS.get_process_id()
	var override_path: String = "%s/p%d_override.json" % [TEST_DIR, pid]
	SettingsStore.test_settings_path_override = override_path

	var default_store: SettingsStore = SettingsStore.new()
	_created_stores.append(default_store)
	assert_eq(default_store.get_settings_path(), override_path, "test_settings_path_override must shadow default path")

	var explicit_path: String = "%s/p%d_explicit.json" % [TEST_DIR, pid]
	var explicit_store: SettingsStore = SettingsStore.new(explicit_path)
	_created_stores.append(explicit_store)
	assert_eq(explicit_store.get_settings_path(), explicit_path, "Explicit path must win over override")

	var sample: SettingsStore.SettingsData = SettingsStore.SettingsData.new()
	var bad_res_store: SettingsStore = SettingsStore.new("res://must_not_write_settings.json")
	assert_eq(bad_res_store.save_settings(sample), ERR_INVALID_PARAMETER, "Non-user:// path must be rejected")
	assert_false(bad_res_store.has_settings())
	assert_true(bad_res_store.load_settings().sound_enabled)

	var bad_traversal: SettingsStore = SettingsStore.new("user://../escape.json")
	assert_eq(bad_traversal.save_settings(sample), ERR_INVALID_PARAMETER, "Path traversal must be rejected")
	assert_eq(default_store.save_settings(null), ERR_INVALID_PARAMETER, "Null SettingsData must be rejected")


func test_locale_roundtrip_normalization_and_backward_compatibility() -> void:
	# 1. Старый settings.json из Stage 4 без поля locale загружается с locale="auto".
	var legacy_store: SettingsStore = _make_isolated_store("legacy_v1_no_locale")
	_write_raw(legacy_store.get_settings_path(), '{"schema_version": 1, "sound_enabled": false, "sfx_volume": 0.5}')
	var legacy: SettingsStore.SettingsData = legacy_store.load_settings()
	assert_not_null(legacy)
	assert_false(legacy.sound_enabled)
	assert_approx_eq(legacy.sfx_volume, 0.5, 0.0001)
	assert_eq(legacy.locale, SettingsStore.DEFAULT_LOCALE, "Legacy settings.json without locale must default to 'auto'")

	# 2. Сохранение и нормализация валидных/невалидных кодов локали.
	var store: SettingsStore = _make_isolated_store("locale_roundtrip")
	var data: SettingsStore.SettingsData = SettingsStore.SettingsData.new()
	data.locale = "  EN "
	assert_eq(store.save_settings(data), OK)
	assert_eq(store.load_settings().locale, "en", "Locale '  EN ' must normalize and persist as 'en'")

	data.locale = "RU"
	assert_eq(store.save_settings(data), OK)
	assert_eq(store.load_settings().locale, "ru", "Locale 'RU' must normalize and persist as 'ru'")

	data.locale = "fr_FR"
	assert_eq(store.save_settings(data), OK)
	assert_eq(store.load_settings().locale, "auto", "Unsupported locale must normalize safely to 'auto'")


func test_music_settings_roundtrip_clamp_and_legacy_backward_compatibility() -> void:
	# 1. Старый settings.json (Stage 4/5A, schema_version=1 без music_enabled/music_volume) загружается с дефолтами.
	var legacy_store: SettingsStore = _make_isolated_store("legacy_v1_no_music")
	_write_raw(
		legacy_store.get_settings_path(),
		'{"schema_version": 1, "sound_enabled": false, "sfx_volume": 0.65, "locale": "en"}'
	)
	var legacy: SettingsStore.SettingsData = legacy_store.load_settings()
	assert_not_null(legacy)
	assert_false(legacy.sound_enabled, "Legacy sound_enabled must be preserved")
	assert_approx_eq(legacy.sfx_volume, 0.65, 0.0001, "Legacy sfx_volume must be preserved")
	assert_eq(legacy.locale, "en", "Legacy locale must be preserved")
	assert_true(legacy.music_enabled, "Missing music_enabled in v1 JSON must default to true")
	assert_approx_eq(
		legacy.music_volume,
		SettingsStore.DEFAULT_MUSIC_VOLUME,
		0.0001,
		"Missing music_volume in v1 JSON must default to 0.45"
	)

	# 2. Круговой цикл сохранения/загрузки и независимость sound_enabled от music_enabled.
	var store: SettingsStore = _make_isolated_store("music_roundtrip")
	var data: SettingsStore.SettingsData = SettingsStore.SettingsData.new()
	data.sound_enabled = true
	data.sfx_volume = 0.8
	data.music_enabled = false
	data.music_volume = 0.35
	assert_eq(store.save_settings(data), OK)

	var reloaded: SettingsStore.SettingsData = store.load_settings()
	assert_true(reloaded.sound_enabled, "sound_enabled must remain independent of music_enabled")
	assert_false(reloaded.music_enabled, "music_enabled=false must survive roundtrip")
	assert_approx_eq(reloaded.music_volume, 0.35, 0.0001, "music_volume=0.35 must survive roundtrip")

	# 3. Зажим громкости музыки в [0.0, 1.0].
	data.music_enabled = true
	data.music_volume = 2.0
	assert_eq(store.save_settings(data), OK)
	var hi: SettingsStore.SettingsData = store.load_settings()
	assert_true(hi.music_enabled)
	assert_approx_eq(hi.music_volume, 1.0, 0.0001, "music_volume > 1.0 must clamp to 1.0")

	data.music_volume = -0.5
	assert_eq(store.save_settings(data), OK)
	var lo: SettingsStore.SettingsData = store.load_settings()
	assert_approx_eq(lo.music_volume, 0.0, 0.0001, "music_volume < 0.0 must clamp to 0.0")
