class_name SettingsStore
extends RefCounted
## Версионированное локальное хранилище пользовательских настроек (user://settings.json, schema_version = 1).
## Хранится отдельно от user://career_save.json, чтобы сброс династии не сбрасывал настройки звука и языка.
## Контракты: docs/architecture/stage4-pve-mvp-contract.md (§2), docs/architecture/l10n-contract.md (§2), DEC-004.

const SCHEMA_VERSION: int = 1
const DEFAULT_SETTINGS_PATH: String = "user://settings.json"
const DEFAULT_LOCALE: String = "auto"
const DEFAULT_MUSIC_ENABLED: bool = true
const DEFAULT_MUSIC_VOLUME: float = 0.45
const VALID_LOCALES: Array[String] = ["auto", "ru", "en"]

## Перекрывает DEFAULT_SETTINGS_PATH во время автотестов, чтобы не задевать реальные настройки игрока.
static var test_settings_path_override: String = ""


static func normalize_locale(code: String) -> String:
	var cleaned: String = code.strip_edges().to_lower()
	if VALID_LOCALES.has(cleaned):
		return cleaned
	return DEFAULT_LOCALE


class SettingsData extends RefCounted:
	var schema_version: int = SCHEMA_VERSION
	var sound_enabled: bool = true
	var sfx_volume: float = 0.8
	var music_enabled: bool = DEFAULT_MUSIC_ENABLED
	var music_volume: float = DEFAULT_MUSIC_VOLUME
	var locale: String = DEFAULT_LOCALE

	func clone() -> SettingsData:
		var copy: SettingsData = SettingsData.new()
		copy.schema_version = schema_version
		copy.sound_enabled = sound_enabled
		copy.sfx_volume = clampf(sfx_volume, 0.0, 1.0)
		copy.music_enabled = music_enabled
		copy.music_volume = clampf(music_volume, 0.0, 1.0)
		copy.locale = SettingsStore.normalize_locale(locale)
		return copy

	func to_dict() -> Dictionary:
		return {
			"schema_version": SCHEMA_VERSION,
			"sound_enabled": sound_enabled,
			"sfx_volume": clampf(sfx_volume, 0.0, 1.0),
			"music_enabled": music_enabled,
			"music_volume": clampf(music_volume, 0.0, 1.0),
			"locale": SettingsStore.normalize_locale(locale),
		}

	static func from_dict(data: Dictionary) -> SettingsData:
		if data.is_empty():
			return null
		var schema_raw: Variant = data.get("schema_version", null)
		var schema_type: int = typeof(schema_raw)
		if (schema_type != TYPE_INT and schema_type != TYPE_FLOAT) or int(schema_raw) != SCHEMA_VERSION:
			return null

		var result: SettingsData = SettingsData.new()
		var sound_raw: Variant = data.get("sound_enabled", true)
		if sound_raw is bool:
			result.sound_enabled = sound_raw as bool

		var vol_raw: Variant = data.get("sfx_volume", 0.8)
		var vol_type: int = typeof(vol_raw)
		if vol_type == TYPE_FLOAT or vol_type == TYPE_INT:
			result.sfx_volume = clampf(float(vol_raw), 0.0, 1.0)

		var music_en_raw: Variant = data.get("music_enabled", DEFAULT_MUSIC_ENABLED)
		if music_en_raw is bool:
			result.music_enabled = music_en_raw as bool

		var music_vol_raw: Variant = data.get("music_volume", DEFAULT_MUSIC_VOLUME)
		var music_vol_type: int = typeof(music_vol_raw)
		if music_vol_type == TYPE_FLOAT or music_vol_type == TYPE_INT:
			result.music_volume = clampf(float(music_vol_raw), 0.0, 1.0)

		var locale_raw: Variant = data.get("locale", DEFAULT_LOCALE)
		if locale_raw is String:
			result.locale = SettingsStore.normalize_locale(locale_raw as String)
		return result


var _custom_path: String = ""


func _init(p_path: String = "") -> void:
	_custom_path = p_path.strip_edges()


func get_settings_path() -> String:
	if not _custom_path.is_empty():
		return _custom_path
	if not test_settings_path_override.is_empty():
		return test_settings_path_override
	return DEFAULT_SETTINGS_PATH


func has_settings() -> bool:
	var path: String = get_settings_path()
	if not _is_allowed_user_path(path):
		return false
	return FileAccess.file_exists(path)


func load_settings() -> SettingsData:
	var target_path: String = get_settings_path()
	if not _is_allowed_user_path(target_path):
		return SettingsData.new()
	if not FileAccess.file_exists(target_path):
		return SettingsData.new()

	var file: FileAccess = FileAccess.open(target_path, FileAccess.READ)
	if file == null:
		return SettingsData.new()
	var raw_text: String = file.get_as_text()
	file.close()

	var json: JSON = JSON.new()
	if json.parse(raw_text) != OK or not (json.data is Dictionary):
		return SettingsData.new()

	var parsed: SettingsData = SettingsData.from_dict(json.data as Dictionary)
	return parsed if parsed != null else SettingsData.new()


func save_settings(data: SettingsData) -> Error:
	if data == null:
		return ERR_INVALID_PARAMETER

	var target_path: String = get_settings_path()
	if not _is_allowed_user_path(target_path):
		push_error("SettingsStore.save_settings: path must be under user://, got '%s'" % target_path)
		return ERR_INVALID_PARAMETER

	var dir_err: Error = _ensure_parent_dir(target_path)
	if dir_err != OK:
		return dir_err

	var json_text: String = JSON.stringify(data.to_dict(), "\t")
	var tmp_path: String = target_path + ".tmp"
	var write_tmp_err: Error = _write_text_and_close(tmp_path, json_text)
	if write_tmp_err != OK:
		_remove_file_if_exists(tmp_path)
		return write_tmp_err

	var rename_err: Error = DirAccess.rename_absolute(tmp_path, target_path)
	if rename_err == OK:
		return OK

	if FileAccess.file_exists(target_path):
		var _rm_err: Error = DirAccess.remove_absolute(target_path)
		rename_err = DirAccess.rename_absolute(tmp_path, target_path)
		if rename_err == OK:
			return OK

	var direct_err: Error = _write_text_and_close(target_path, json_text)
	_remove_file_if_exists(tmp_path)
	return direct_err


func delete_settings() -> Error:
	var target_path: String = get_settings_path()
	if not _is_allowed_user_path(target_path):
		return ERR_INVALID_PARAMETER
	_remove_file_if_exists(target_path + ".tmp")
	if not FileAccess.file_exists(target_path):
		return OK
	return DirAccess.remove_absolute(target_path)


func _is_allowed_user_path(path: String) -> bool:
	return path.begins_with("user://") and path.length() > 7 and not path.contains("..")


func _ensure_parent_dir(file_path: String) -> Error:
	var base_dir: String = file_path.get_base_dir()
	if base_dir.is_empty() or base_dir == "user://" or base_dir == "user:":
		return OK
	return DirAccess.make_dir_recursive_absolute(base_dir)


func _write_text_and_close(file_path: String, text: String) -> Error:
	var file: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	var io_err: Error = file.get_error()
	file.close()
	return io_err


func _remove_file_if_exists(file_path: String) -> void:
	if FileAccess.file_exists(file_path):
		var _err: Error = DirAccess.remove_absolute(file_path)
