# QA-отчёт Этапа 1 (Core Lab)

- **Дата:** 2026-12-22
- **Задача:** `#10`
- **Версия правил:** `0.2-core-lab` (`DEC-001`–`DEC-005`)
- **Движок:** `Godot 4.8.stable.official.6b1d9928d` (`gl_compatibility`, headless Windows)
- **Проверенный срез (`main`):** до коммита `be2b5c1` + новый интеграционный набор `tests/integration/test_core_lab_duel_flow.gd`
- **Итоговый статус:** **PASS** (блокирующих и критических дефектов не обнаружено)

---

## 1. Выполненные команды и результаты

| Проверка | Команда | Результат | Exit code |
|---|---|---|---:|
| Импорт и валидация ресурсов | `godot --headless --path . --import` | Без ошибок и предупреждений | `0` |
| Статическая проверка интеграционного теста | `godot --headless --path . --check-only --script res://tests/integration/test_core_lab_duel_flow.gd` | 0 ошибок, 0 предупреждений | `0` |
| Полный прогон автотестов | `godot --headless --path . --script res://tests/run_tests.gd` | **5 suites · 41/41 tests PASS · 2230 assertions** | `0` |
| Headless smoke-запуск главной сцены | `godot --headless --path . --quit` | Загрузка `res://src/main.tscn` без ошибок | `0` |
| Headless-симулятор баланса | `godot --headless --path . --script res://tools/simulate/run_simulation.gd` | **14 700 дуэлей, 0 ошибок** (`6025 ms`, отчёты `reports/simulation_summary.{csv,json}`) | `0` |

---

## 2. Покрытие автотестов (`5 suites / 41 tests`)

| Набор | Кол-во тестов | Что проверено | Статус |
|---|---:|---|---|
| `tests/integration/test_core_lab_duel_flow.gd` *(новый)* | 5 | Полный стек `Main + DuelController + DuelScreen + DwarfView + core_lab_balance.tres`: монтирование `DuelScreen` без fallback, параметры `DEC-005` (`0.2-core-lab`), 4-слойный риг `DwarfView`, 1-тап ввод через UI и защита от дублей, немедленное обновление HUD, дизейбл кнопки «Удар» при `SP < 20` при доступных «Защите» и «Насмешке», таймаут выбора (`PASS`) через `step_time`, полный бой до `FINISHED`, отображение `FinishOverlay`, чистый реванш через `rematch_requested` (`75 HP / 40 SP / раунд 1`, новый `duel_id`) | **PASS** |
| `tests/integration/test_main_smoke.gd` | 2 | Существование, загрузка `PackedScene`, инстанцирование и вход `res://src/main.tscn` в `SceneTree` | **PASS** |
| `tests/unit/combat/test_combat_resolver.gd` | 13 | Матрица 3×3, стартовая фикстура `DEC-005`, зеркальная симметрия всех 16 пар, пороги `SP` `20/19` и кап `60`, контратака Защиты (включая KO и отсутствие бонуса против `pass`), округление разменов, Ярость (раунды 7/8/9 и исключение 0 урона), лимит 15 раундов без float, валидация ошибок, иммутабельность и детерминизм | **PASS** |
| `tests/unit/ai/test_bot_strategies.gd` | 7 | `RandomBotStrategy`, `FixedActionBotStrategy`, `CounterLast`, `CounterFrequent`, `StaminaAware`, соблюдение нехватки SP, воспроизводимость симулятора | **PASS** |
| `tests/unit/application/test_duel_controller.gd` | 14 | Конечный автомат `IDLE → SETUP → SELECTING → RESOLVING → PRESENTING → FINISHED`, 1-тап и защита от реентерабельного двойного тапа, выбор бота до ввода игрока (нет утечки), таймаут выбора (`PASS`), таймаут презентации, однократный `duel_finished`, детерминизм по `bot_seed`, реванш, изоляция состояния | **PASS** |

---

## 3. Сводка прогона симулятора (`0.2-core-lab`, `core_lab_balance.tres`)

Параметры прогона: `seed = 20261222`, `matches/pair = 300`, `7` стратегий, всего `14 700` дуэлей, `0` ошибок `CombatResolver`.

- **`random vs random`:** `WinA 50.3% / WinB 43.7% / Draw 6.0%`, средняя длина **`8.74` раунда** (медиана `9`, P90 `10`), срабатывание Ярости `85.7%`, достижение лимита 15 раундов `0.0%`, контратак Защиты `1.75` за дуэль.
- **Частоты действий у `random` / `stamina_aware`:** `Strike ~29–31%`, `Guard ~34–35%`, `Taunt ~35%`, доля ходов с нехваткой SP `~12–13%` — коллапса Защиты и спама одного действия нет.
- **Проверка контрпиков:** `always_strike vs always_guard = 0% / 100%`, `always_guard vs always_taunt = 0% / 100%`, `always_taunt vs always_strike = 100% / 0%`; одноходовые боты уверенно обыгрываются адаптивными стратегиями (`counter_last` `67.8%`, `stamina_aware` `60.2%`).

---

## 4. Найденные баги и неблокирующие наблюдения

- **Блокирующие / критические / средние баги:** не обнаружены.
- **Неблокирующие наблюдения (для учёта на плейтесте / этапе полировки):**
  1. **Превью бейджа Ярости в `PRESENTING` 7-го раунда (`DuelScreen._on_round_resolved`):** сразу после разрешения 7-го раунда `result.next_state.rage_bonus_damage` уже содержит бонус грядущего 8-го раунда (`+5`), поэтому бейдж `ЯРОСТЬ +5` появляется на полсекунды раньше открытия 8-го раунда (на урон 7-го раунда это не влияет — проверено юнит-тестами). Если при плейтесте это покажется ранним, можно передавать `rage_bonus` предыдущего раунда до `round_opened(8)`.
  2. **Ручной визуальный smoke-тест:** headless-прогон подтвердил корректность логики, сигналов, HUD, 4-слойного рига и отсутствия утечек узлов; перед go/no-go Core Lab рекомендуется также короткий ручной запуск `godot --path .` для субъективной оценки темпа 4-секундного таймера и читаемости на окне `450×800` (`GDD §10.1`, `§10.3`).
