class_name TestCase
extends RefCounted
## Базовый класс тест-набора для headless-раннера Dwarfcraft (tests/run_tests.gd).
## Наследуйте TestCase и объявляйте методы с префиксом test_ (строгая типизация).

var tree: SceneTree = null

var _failures: Array[String] = []
var _assertion_count: int = 0
var _managed_nodes: Array[Node] = []


## Вызывается раннером перед каждым test_* методом.
func before_each() -> void:
	pass


## Вызывается раннером после каждого test_* метода.
func after_each() -> void:
	pass


## Добавляет узел в корень SceneTree (срабатывает _ready) и гарантирует удаление после теста.
func add_child_auto_free(node: Node) -> void:
	if node == null:
		fail("add_child_auto_free: node is null")
		return
	if tree == null or tree.root == null:
		fail("add_child_auto_free: SceneTree is not attached")
		return
	tree.root.add_child(node)
	_managed_nodes.append(node)


## Регистрирует узел для гарантированного освобождения после теста (без добавления в дерево).
func auto_free(node: Node) -> void:
	if node != null:
		_managed_nodes.append(node)


func fail(message: String) -> void:
	_assertion_count += 1
	_failures.append(message if not message.is_empty() else "Test failed")


func assert_true(condition: bool, message: String = "") -> void:
	_assertion_count += 1
	if not condition:
		_record_failure("Expected true, got false", message)


func assert_false(condition: bool, message: String = "") -> void:
	_assertion_count += 1
	if condition:
		_record_failure("Expected false, got true", message)


func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	_assertion_count += 1
	if not _variants_equal(actual, expected):
		_record_failure(
			"Expected %s, got %s" % [_format_value(expected), _format_value(actual)],
			message
		)


func assert_ne(actual: Variant, unexpected: Variant, message: String = "") -> void:
	_assertion_count += 1
	if _variants_equal(actual, unexpected):
		_record_failure(
			"Expected value different from %s" % _format_value(unexpected),
			message
		)


func assert_null(value: Variant, message: String = "") -> void:
	_assertion_count += 1
	if value != null:
		_record_failure("Expected null, got %s" % _format_value(value), message)


func assert_not_null(value: Variant, message: String = "") -> void:
	_assertion_count += 1
	if value == null:
		_record_failure("Expected non-null value, got null", message)


func assert_approx_eq(actual: float, expected: float, epsilon: float = 0.0001, message: String = "") -> void:
	_assertion_count += 1
	if absf(actual - expected) > epsilon:
		_record_failure(
			"Expected %f (±%f), got %f" % [expected, epsilon, actual],
			message
		)


func assert_has(container: Variant, item: Variant, message: String = "") -> void:
	_assertion_count += 1
	if container is Array:
		var arr: Array = container
		if not arr.has(item):
			_record_failure(
				"Expected array %s to contain %s" % [_format_value(container), _format_value(item)],
				message
			)
		return
	if container is Dictionary:
		var dict: Dictionary = container
		if not dict.has(item):
			_record_failure(
				"Expected dictionary %s to contain key %s" % [_format_value(container), _format_value(item)],
				message
			)
		return
	if container is String and (item is String or item is StringName):
		var text: String = container
		if not text.contains(str(item)):
			_record_failure(
				"Expected string %s to contain %s" % [_format_value(container), _format_value(item)],
				message
			)
		return
	_record_failure(
		"assert_has: unsupported container type %s" % type_string(typeof(container)),
		message
	)


func assert_not_has(container: Variant, item: Variant, message: String = "") -> void:
	_assertion_count += 1
	if container is Array:
		var arr: Array = container
		if arr.has(item):
			_record_failure(
				"Expected array %s NOT to contain %s" % [_format_value(container), _format_value(item)],
				message
			)
		return
	if container is Dictionary:
		var dict: Dictionary = container
		if dict.has(item):
			_record_failure(
				"Expected dictionary %s NOT to contain key %s" % [_format_value(container), _format_value(item)],
				message
			)
		return
	if container is String and (item is String or item is StringName):
		var text: String = container
		if text.contains(str(item)):
			_record_failure(
				"Expected string %s NOT to contain %s" % [_format_value(container), _format_value(item)],
				message
			)
		return
	_record_failure(
		"assert_not_has: unsupported container type %s" % type_string(typeof(container)),
		message
	)


func has_failures() -> bool:
	return not _failures.is_empty()


## Внутренний API раннера: сброс состояния перед запуском отдельного теста.
func _reset_test_state() -> void:
	_failures.clear()
	_assertion_count = 0


## Внутренний API раннера: список ошибок текущего теста.
func _get_failures() -> Array[String]:
	return _failures.duplicate()


## Внутренний API раннера: количество выполненных ассертов в текущем тесте.
func _get_assertion_count() -> int:
	return _assertion_count


## Внутренний API раннера: освобождение узлов, зарегистрированных в тесте.
func _cleanup_managed_nodes() -> void:
	for idx: int in range(_managed_nodes.size() - 1, -1, -1):
		var node: Node = _managed_nodes[idx]
		if is_instance_valid(node):
			var parent: Node = node.get_parent()
			if parent != null:
				parent.remove_child(node)
			node.free()
	_managed_nodes.clear()


func _record_failure(detail: String, message: String) -> void:
	if message.is_empty():
		_failures.append(detail)
	else:
		_failures.append("%s (%s)" % [message, detail])


func _variants_equal(a: Variant, b: Variant) -> bool:
	if a == null or b == null:
		return a == null and b == null
	var type_a: int = typeof(a)
	var type_b: int = typeof(b)
	if type_a == type_b:
		return a == b
	var a_is_string: bool = type_a == TYPE_STRING or type_a == TYPE_STRING_NAME
	var b_is_string: bool = type_b == TYPE_STRING or type_b == TYPE_STRING_NAME
	if a_is_string and b_is_string:
		return str(a) == str(b)
	return false


func _format_value(value: Variant) -> String:
	if value == null:
		return "null"
	if value is Object:
		return str(value)
	return var_to_str(value)
