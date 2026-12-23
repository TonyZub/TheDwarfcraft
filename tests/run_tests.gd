extends SceneTree
## Нативный headless тест-раннер Dwarfcraft (без сторонних фреймворков).
## Запуск из корня репозитория:
##   godot --headless --path . --script res://tests/run_tests.gd
## Опциональный фильтр по пути/имени:
##   godot --headless --path . --script res://tests/run_tests.gd -- --filter=smoke

const SCAN_ROOTS: Array[String] = [
	"res://tests/unit",
	"res://tests/integration",
]
const REPORT_DIR: String = "reports"
const REPORT_PATH: String = "reports/test_report.txt"
const TEST_SAVE_PATH_OVERRIDE: String = "user://test_runner_career_save.json"
const TEST_SETTINGS_PATH_OVERRIDE: String = "user://test_runner_settings.json"
const TEST_SYSTEM_LOCALE_OVERRIDE: String = "ru"

var _report_lines: Array[String] = []
var _suites_run: int = 0
var _tests_run: int = 0
var _tests_passed: int = 0
var _tests_failed: int = 0
var _assertions_total: int = 0


var _has_run: bool = false


func _process(_delta: float) -> bool:
	if _has_run:
		return true
	_has_run = true
	_run_all_tests()
	return true


func _run_all_tests() -> void:
	_setup_isolated_save_store()
	var filter_query: String = _parse_filter_arg()
	_log("=== Dwarfcraft Test Runner ===")
	_log("Roots: %s" % ", ".join(SCAN_ROOTS))
	if not filter_query.is_empty():
		_log("Filter: %s" % filter_query)
	_log("")

	var test_files: Array[String] = []
	for root_dir: String in SCAN_ROOTS:
		_collect_test_files(root_dir, test_files)
	test_files.sort()

	for file_path: String in test_files:
		_run_suite_file(file_path, filter_query)

	if _tests_run == 0 and _tests_failed == 0:
		_tests_failed += 1
		_log("[FAIL] No tests were executed (check test discovery or --filter).")

	_log("")
	_log("=== Summary ===")
	_log(
		"Suites: %d | Tests: %d | Passed: %d | Failed: %d | Assertions: %d" % [
			_suites_run,
			_tests_run,
			_tests_passed,
			_tests_failed,
			_assertions_total,
		]
	)

	var all_passed: bool = _tests_failed == 0
	_log("Result: %s" % ("PASS" if all_passed else "FAIL"))
	_cleanup_isolated_save_store()
	_write_report_file()
	quit(0 if all_passed else 1)


func _parse_filter_arg() -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for arg: String in args:
		if arg.begins_with("--filter="):
			return arg.substr("--filter=".length()).strip_edges()
	return ""


func _collect_test_files(dir_path: String, out_files: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return

	var subdirs: Array[String] = []
	var files: Array[String] = []

	var begin_err: Error = dir.list_dir_begin()
	if begin_err != OK:
		return

	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not entry.begins_with("."):
			var full_path: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				subdirs.append(full_path)
			elif entry.begins_with("test_") and entry.ends_with(".gd"):
				files.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()

	files.sort()
	for file_path: String in files:
		out_files.append(file_path)

	subdirs.sort()
	for subdir_path: String in subdirs:
		_collect_test_files(subdir_path, out_files)


func _run_suite_file(file_path: String, filter_query: String) -> void:
	var loaded: Resource = ResourceLoader.load(file_path)
	if loaded == null or not (loaded is GDScript):
		_suites_run += 1
		_tests_failed += 1
		_log("[SUITE] %s" % file_path)
		_log("  [FAIL] <load> Failed to load GDScript resource")
		return

	var script: GDScript = loaded
	if not script.can_instantiate():
		_suites_run += 1
		_tests_failed += 1
		_log("[SUITE] %s" % file_path)
		_log("  [FAIL] <compile> Script failed to parse/compile (can_instantiate == false)")
		return
	var instance_variant: Variant = script.new()
	if not (instance_variant is TestCase):
		_suites_run += 1
		_tests_failed += 1
		_log("[SUITE] %s" % file_path)
		_log("  [FAIL] <suite> Script must extend TestCase")
		if instance_variant is Node:
			var leaked_node: Node = instance_variant
			leaked_node.free()
		return

	var suite: TestCase = instance_variant
	suite.tree = self

	var method_names: Array[String] = _extract_test_methods(suite, file_path, filter_query)
	if method_names.is_empty():
		if filter_query.is_empty():
			_suites_run += 1
			_tests_failed += 1
			_log("[SUITE] %s" % file_path)
			_log("  [FAIL] <suite> No test_* methods found")
		return

	_suites_run += 1
	_log("[SUITE] %s" % file_path)

	for method_name: String in method_names:
		_run_single_test(suite, method_name)


func _extract_test_methods(suite: TestCase, file_path: String, filter_query: String) -> Array[String]:
	var names: Array[String] = []
	var seen: Dictionary = {}
	var methods: Array[Dictionary] = suite.get_method_list()
	for method_info: Dictionary in methods:
		var name_variant: Variant = method_info.get("name", "")
		var method_name: String = str(name_variant)
		if not method_name.begins_with("test_"):
			continue
		if seen.has(method_name):
			continue
		seen[method_name] = true
		if not filter_query.is_empty():
			var full_key: String = "%s::%s" % [file_path, method_name]
			if not full_key.contains(filter_query):
				continue
		names.append(method_name)
	names.sort()
	return names


func _run_single_test(suite: TestCase, method_name: String) -> void:
	_tests_run += 1
	suite._reset_test_state()
	CareerSaveStore.test_save_path_override = TEST_SAVE_PATH_OVERRIDE
	SettingsStore.test_settings_path_override = TEST_SETTINGS_PATH_OVERRIDE
	L10n.test_system_locale_override = TEST_SYSTEM_LOCALE_OVERRIDE
	var _loc: String = L10n.set_locale(L10n.LOCALE_AUTO)
	WebGhostLink.test_url_override = ""
	suite.before_each()
	var _call_result: Variant = suite.call(method_name)
	suite.after_each()
	suite._cleanup_managed_nodes()
	_clear_isolated_save_files()

	_assertions_total += suite._get_assertion_count()
	var failures: Array[String] = suite._get_failures()
	if failures.is_empty():
		_tests_passed += 1
		_log("  [PASS] %s" % method_name)
	else:
		_tests_failed += 1
		_log("  [FAIL] %s" % method_name)
		for reason: String in failures:
			_log("         - %s" % reason)


func _setup_isolated_save_store() -> void:
	CareerSaveStore.test_save_path_override = TEST_SAVE_PATH_OVERRIDE
	SettingsStore.test_settings_path_override = TEST_SETTINGS_PATH_OVERRIDE
	L10n.test_system_locale_override = TEST_SYSTEM_LOCALE_OVERRIDE
	var _loc: String = L10n.set_locale(L10n.LOCALE_AUTO)
	WebGhostLink.test_url_override = ""
	_clear_isolated_save_files()


func _cleanup_isolated_save_store() -> void:
	_clear_isolated_save_files()
	CareerSaveStore.test_save_path_override = ""
	SettingsStore.test_settings_path_override = ""
	L10n.test_system_locale_override = ""
	WebGhostLink.test_url_override = ""


func _clear_isolated_save_files() -> void:
	var isolated_store: CareerSaveStore = CareerSaveStore.new(TEST_SAVE_PATH_OVERRIDE)
	var _rm_err: Error = isolated_store.delete_save()
	var _bak_err: Error = isolated_store.delete_corrupt_backup()
	var isolated_settings: SettingsStore = SettingsStore.new(TEST_SETTINGS_PATH_OVERRIDE)
	var _set_err: Error = isolated_settings.delete_settings()


func _log(line: String) -> void:
	print(line)
	_report_lines.append(line)


func _write_report_file() -> void:
	var project_root: String = ProjectSettings.globalize_path("res://")
	var abs_dir: String = project_root.path_join(REPORT_DIR)
	var dir_err: Error = DirAccess.make_dir_recursive_absolute(abs_dir)
	if dir_err != OK:
		printerr("Warning: could not create report directory: %s (err=%d)" % [abs_dir, dir_err])
		return

	var abs_path: String = project_root.path_join(REPORT_PATH)
	var file: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
	if file == null:
		printerr("Warning: could not open report file for writing: %s" % abs_path)
		return
	var _stored: bool = file.store_string("\n".join(_report_lines) + "\n")
	file.close()
