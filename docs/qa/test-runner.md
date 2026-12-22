# Тест-раннер Dwarfcraft (`tests/run_tests.gd`)

Нативный headless тест-раннер на чистом типизированном GDScript (`Godot 4.8`), без сторонних аддонов и фреймворков.

## Запуск

Из корня репозитория:

```bash
# 1. Импорт и проверка ресурсов (обязательно при добавлении новых скриптов/ресурсов)
godot --headless --path . --import

# 2. Полный прогон всех наборов
godot --headless --path . --script res://tests/run_tests.gd

# 3. Выборочный запуск по подстроке пути или имени теста
godot --headless --path . --script res://tests/run_tests.gd -- --filter=combat
```

- **Exit code:** `0` — все тесты прошли; `1` — хотя бы один тест упал, набор не загрузился или не выполнено ни одного теста.
- **Отчёт:** выводится в `stdout` и дублируется в `reports/test_report.txt` (каталог `reports/` в `.gitignore`).

## Автопоиск наборов

Раннер автоматически и рекурсивно ищет все файлы `test_*.gd` в:
- `tests/unit/` — юнит-тесты владельцев кода:
  - `gameplay`: `tests/unit/combat/`, `tests/unit/ai/`
  - `architect`: `tests/unit/application/`, `tests/unit/persistence/`
- `tests/integration/` — интеграционные и smoke-тесты (`tester`).

Новые файлы `test_*.gd` подхватываются автоматически — править `tests/run_tests.gd` не нужно.

## Формат тест-файла

1. Файл именуется `test_<тема>.gd` в нижнем `snake_case`.
2. Скрипт наследует `TestCase` (`res://tests/test_case.gd`, глобальный `class_name TestCase`).
3. Соблюдается строгая типизация проекта (`untyped_declaration = Error`, предупреждения `unsafe_*` и `return_value_discarded`).
4. Все публичные методы с префиксом `test_` выполняются автоматически в алфавитном порядке.
5. Опциональные хуки жизненного цикла: `before_each() -> void` и `after_each() -> void`.
6. Все ассерты возвращают `void` (чтобы не срабатывало предупреждение `return_value_discarded`).

### Доступные ассерты (`TestCase`)

- `assert_true(condition: bool, message: String = "") -> void`
- `assert_false(condition: bool, message: String = "") -> void`
- `assert_eq(actual: Variant, expected: Variant, message: String = "") -> void`
- `assert_ne(actual: Variant, unexpected: Variant, message: String = "") -> void`
- `assert_null(value: Variant, message: String = "") -> void`
- `assert_not_null(value: Variant, message: String = "") -> void`
- `assert_approx_eq(actual: float, expected: float, epsilon: float = 0.0001, message: String = "") -> void`
- `assert_has(container: Variant, item: Variant, message: String = "") -> void`
- `assert_not_has(container: Variant, item: Variant, message: String = "") -> void`
- `fail(message: String) -> void`
- `has_failures() -> bool`

### Работа с `Node` и `SceneTree` (для контроллера и сцен)

В `TestCase` доступно поле `tree: SceneTree` и хелперы очистки:
- `add_child_auto_free(node: Node) -> void` — добавляет узел в `tree.root` (срабатывает `_ready()`) и автоматически удаляет и освобождает его после завершения теста.
- `auto_free(node: Node) -> void` — освобождает узел после завершения теста без добавления в дерево.

## Пример юнит-теста (`gameplay`)

```gdscript
extends TestCase

var _config: BalanceConfig = null


func before_each() -> void:
	_config = BalanceConfig.new()


func test_strike_vs_guard_starting_fixture() -> void:
	var a: CombatantState = CombatResolver.create_fixed_fighter(&"player", "A", _config)
	var b: CombatantState = CombatResolver.create_fixed_fighter(&"opponent", "B", _config)
	var state: DuelState = CombatResolver.create_initial_state("duel_1", a, b, _config)

	var cmd_a: ActionCommand = ActionCommand.new()
	cmd_a.duel_id = "duel_1"
	cmd_a.round_index = 1
	cmd_a.actor_id = &"player"
	cmd_a.action_id = CombatActions.STRIKE

	var cmd_b: ActionCommand = ActionCommand.new()
	cmd_b.duel_id = "duel_1"
	cmd_b.round_index = 1
	cmd_b.actor_id = &"opponent"
	cmd_b.action_id = CombatActions.GUARD

	var res: RoundResult = CombatResolver.resolve_round(state, cmd_a, cmd_b, _config)
	assert_true(res.ok, "Round resolution must succeed")
	if res.next_state == null:
		return
	assert_eq(res.next_state.fighter_a.hp, 67, "Attacker takes guard counter")
	assert_eq(res.next_state.fighter_a.stamina, 25, "Attacker spends 20 SP and regens 5 SP")
	assert_eq(res.next_state.fighter_b.hp, 75, "Defender blocks strike")
	assert_eq(res.next_state.fighter_b.stamina, 55, "Defender gains +10 block bonus and +5 regen")
```

## Пример теста `Node`-контроллера (`architect`)

```gdscript
extends TestCase


func test_controller_starts_in_selecting_phase() -> void:
	var controller: DuelController = DuelController.new()
	add_child_auto_free(controller)
	assert_eq(controller.get_phase(), DuelController.Phase.IDLE)
```
