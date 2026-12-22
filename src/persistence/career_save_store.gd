class_name CareerSaveStore
extends RefCounted
## Версионированное локальное хранилище династии и карьеры (user://career_save.json, schema_version = 1).
## Контракт: docs/architecture/stage3-career-contract.md (§4), DEC-004, GDD §9.4.
## Web/APK-безопасно: только user://, без Thread, немедленное close() после записи, бэкап .corrupt.json.

const SCHEMA_VERSION: int = 1
const DEFAULT_SAVE_PATH: String = "user://career_save.json"

## Перекрывает DEFAULT_SAVE_PATH во время автотестов, чтобы не задевать реальное сохранение игрока.
static var test_save_path_override: String = ""

enum LoadStatus {
	OK,
	NOT_FOUND,
	CORRUPT_JSON,
	UNSUPPORTED_SCHEMA,
	INVALID_DATA,
	IO_ERROR,
}


class LoadResult extends RefCounted:
	var status: LoadStatus = LoadStatus.NOT_FOUND
	var dynasty: DynastyState = null
	var error_message: String = ""
	var backup_path: String = ""

	static func make(
		p_status: LoadStatus,
		p_dynasty: DynastyState = null,
		p_error_message: String = "",
		p_backup_path: String = ""
	) -> LoadResult:
		var res: LoadResult = LoadResult.new()
		res.status = p_status
		res.dynasty = p_dynasty
		res.error_message = p_error_message
		res.backup_path = p_backup_path
		return res


var _custom_path: String = ""


func _init(p_save_path: String = "") -> void:
	_custom_path = p_save_path.strip_edges()


func get_save_path() -> String:
	if not _custom_path.is_empty():
		return _custom_path
	if not test_save_path_override.is_empty():
		return test_save_path_override
	return DEFAULT_SAVE_PATH


func get_corrupt_backup_path() -> String:
	return _build_corrupt_backup_path(get_save_path())


func has_save() -> bool:
	var path: String = get_save_path()
	if not _is_allowed_user_path(path):
		return false
	return FileAccess.file_exists(path)


func save_dynasty(dynasty: DynastyState) -> Error:
	if dynasty == null:
		return ERR_INVALID_PARAMETER

	var target_path: String = get_save_path()
	if not _is_allowed_user_path(target_path):
		push_error("CareerSaveStore.save_dynasty: path must be under user://, got '%s'" % target_path)
		return ERR_INVALID_PARAMETER

	var dir_err: Error = _ensure_parent_dir(target_path)
	if dir_err != OK:
		return dir_err

	var payload: Dictionary = dynasty.to_dict()
	payload["schema_version"] = SCHEMA_VERSION
	var json_text: String = JSON.stringify(payload, "\t")

	var tmp_path: String = target_path + ".tmp"
	var write_tmp_err: Error = _write_text_and_close(tmp_path, json_text)
	if write_tmp_err != OK:
		_remove_file_if_exists(tmp_path)
		return write_tmp_err

	# Атомарная замена временного файла на целевой с безопасным fallback для Windows/Web.
	var rename_err: Error = DirAccess.rename_absolute(tmp_path, target_path)
	if rename_err == OK:
		return OK

	if FileAccess.file_exists(target_path):
		var _rm_err: Error = DirAccess.remove_absolute(target_path)
		rename_err = DirAccess.rename_absolute(tmp_path, target_path)
		if rename_err == OK:
			return OK

	# Fallback на прямую запись, если платформа не поддерживает rename_absolute в user://.
	var direct_err: Error = _write_text_and_close(target_path, json_text)
	_remove_file_if_exists(tmp_path)
	return direct_err


func load_dynasty(catalog: DwarfPartCatalog, config: BalanceConfig) -> LoadResult:
	var target_path: String = get_save_path()
	if not _is_allowed_user_path(target_path):
		return LoadResult.make(
			LoadStatus.IO_ERROR,
			null,
			"Save path must be under user://, got '%s'" % target_path
		)

	if not FileAccess.file_exists(target_path):
		return LoadResult.make(LoadStatus.NOT_FOUND)

	var file: FileAccess = FileAccess.open(target_path, FileAccess.READ)
	if file == null:
		return LoadResult.make(
			LoadStatus.IO_ERROR,
			null,
			"Failed to open save file (err=%d)" % FileAccess.get_open_error()
		)
	var raw_text: String = file.get_as_text()
	file.close()

	var json: JSON = JSON.new()
	var parse_err: Error = json.parse(raw_text)
	if parse_err != OK or not (json.data is Dictionary):
		var backup_json: String = _backup_corrupt_file(target_path, raw_text)
		return LoadResult.make(
			LoadStatus.CORRUPT_JSON,
			null,
			"Corrupt JSON: %s" % json.get_error_message(),
			backup_json
		)

	var data: Dictionary = json.data as Dictionary
	var schema_raw: Variant = data.get("schema_version", null)
	var schema_type: int = typeof(schema_raw)
	if (schema_type != TYPE_INT and schema_type != TYPE_FLOAT) or int(schema_raw) != SCHEMA_VERSION:
		var backup_schema: String = _backup_corrupt_file(target_path, raw_text)
		return LoadResult.make(
			LoadStatus.UNSUPPORTED_SCHEMA,
			null,
			"Unsupported schema_version: %s" % str(schema_raw),
			backup_schema
		)

	if catalog == null:
		return LoadResult.make(LoadStatus.INVALID_DATA, null, "Catalog is null")

	var dynasty: DynastyState = DynastyState.from_dict(data, catalog, config)
	if dynasty == null or dynasty.active_career == null or dynasty.active_career.profile == null:
		var backup_data: String = _backup_corrupt_file(target_path, raw_text)
		return LoadResult.make(
			LoadStatus.INVALID_DATA,
			null,
			"Invalid dynasty structure or unknown part_id",
			backup_data
		)

	return LoadResult.make(LoadStatus.OK, dynasty)


func delete_save() -> Error:
	var target_path: String = get_save_path()
	if not _is_allowed_user_path(target_path):
		return ERR_INVALID_PARAMETER
	_remove_file_if_exists(target_path + ".tmp")
	if not FileAccess.file_exists(target_path):
		return OK
	return DirAccess.remove_absolute(target_path)


func delete_corrupt_backup() -> Error:
	var backup_path: String = get_corrupt_backup_path()
	if not _is_allowed_user_path(backup_path):
		return ERR_INVALID_PARAMETER
	if not FileAccess.file_exists(backup_path):
		return OK
	return DirAccess.remove_absolute(backup_path)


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


func _backup_corrupt_file(source_path: String, raw_text: String) -> String:
	var backup_path: String = _build_corrupt_backup_path(source_path)
	if not _is_allowed_user_path(backup_path):
		return ""
	var _dir_err: Error = _ensure_parent_dir(backup_path)
	var write_err: Error = _write_text_and_close(backup_path, raw_text)
	return backup_path if write_err == OK else ""


func _build_corrupt_backup_path(source_path: String) -> String:
	return source_path.get_basename() + ".corrupt.json"


func _remove_file_if_exists(file_path: String) -> void:
	if FileAccess.file_exists(file_path):
		var _err: Error = DirAccess.remove_absolute(file_path)
