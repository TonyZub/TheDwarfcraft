# QA-отчёт Этапа 3 (Career, `v0.4-career`)

- **Дата:** 2026-12-22
- **Задача:** `#25`
- **Версия правил карьеры:** `0.4-career` (`DEC-003`, `DEC-004`, `DEC-007`, `docs/architecture/stage3-career-contract.md`; боевые правила `0.3-variation`)
- **Движок:** `Godot 4.8.stable.official.6b1d9928d` (`gl_compatibility`, headless Windows)
- **Проверенный срез (`main`):** коммиты Этапа 3 (`1cf005d`..`4dfa659`) + сквозной интеграционный набор `tests/integration/test_stage3_career_flow.gd`
- **Итоговый статус:** **PASS** (блокирующих и критических дефектов не обнаружено)

---

## 1. Выполненные проверки и коды возврата

| Проверка | Команда | Результат | Exit code |
|---|---|---|---:|
| Импорт и валидация ресурсов | `godot --headless --path . --import` | Без ошибок и предупреждений | `0` |
| Статическая проверка нового набора | `godot --headless --path . --check-only --script res://tests/integration/test_stage3_career_flow.gd` | 0 ошибок, 0 предупреждений | `0` |
| Полный прогон автотестов | `godot --headless --path . --script res://tests/run_tests.gd` | **13 suites · 98/98 tests PASS · 16 572 assertions** | `0` |
| Headless smoke-запуск главной сцены | `godot --headless --path . --quit` | Загрузка `res://src/main.tscn` в режиме Career без ошибок | `0` |
| Headless-симулятор (регрессия боёвки) | `godot --headless --path . --script res://tools/simulate/run_simulation.gd` | **13 122 дуэли, 0 ошибок** (`10 152 ms`, метрики идентичны Этапу 2) | `0` |

---

## 2. Покрытие автотестов (`13 suites / 98 tests`)

| Набор | Тестов | Что проверено | Статус |
|---|---:|---|---|
| `tests/integration/test_stage3_career_flow.gd` *(новый)* | 4 | Изолированный `CareerSaveStore.test_save_path_override`; сквозной цикл **3 поколений** через реальные UI-кнопки (`BirthScreen` → `DuelScreen` с `%CareerBadgePanel` `Пок. #N · WВ–LП` → 3W/3L → `%RetirementButton` → `RetirementScreen` с визиткой, бейджем «★ Коронная часть», переключением слота 1 тапом и `%ConfirmInheritanceButton` → рождение Пок. #2 и Пок. #3 с переносом ровно 1 выбранной части, свежестью 2 остальных слотов, 0 BP бюджетом и отсутствием накопления); перезапуск `Main` в середине активной карьеры (`1–1`) с точным восстановлением всех 19 полей `CareerStats`; перезапуск `Main` на незавершённой Пенсии с прямым открытием `RetirementScreen`; восстановление после битого JSON с созданием `.corrupt.json` бэкапа и чистым стартом Пок. #1 | **PASS** |
| `tests/unit/career/test_career_service.gd` | 6 | Все 19 счётчиков `CareerStats`, переходы `3–0`/`3–2`/`0–3`/`2–3`, ничьи, идемпотентность по `duel_id`, все 3 ступени тайбрейка `recommended_slot`, 11 титулов/эпитафий, валидация ошибок | **PASS** |
| `tests/unit/career/test_career_inheritance_and_serialization.gd` | 4 | Фикстура 4 (`generate_successor`, свежесть 2 слотов, 0 BP, отсутствие накопления в Пок. #3), `to_dict`/`from_dict` round-trip и отклонение битых/несогласованных данных | **PASS** |
| `tests/unit/persistence/test_career_save_store.gd` | 8 | Запись/чтение `user://`, атомарная перезапись, бэкапы `.corrupt.json` при битом JSON / неподдерживаемой `schema_version` / неизвестном `part_id`, приоритет `test_save_path_override`, запрет путей вне `user://` | **PASS** |
| `tests/unit/application/test_duel_controller.gd` | 26 | `DuelController` (включая `get_initial_state`/`get_round_results`), навигация `Main` (`BIRTH → DUEL → RETIREMENT → BIRTH`), восстановление `RetirementScreen`, регрессия Core Lab и Variation | **PASS** |
| `tests/integration/test_stage2_variation_flow.gd` | 6 | Регрессия Этапа 2 (17 `.tres`, 12 спрайтов `512×512`, 4-я кнопка/хоткей 4, КД, пассивы, rematch/reroll) в явном `AppMode.VARIATION` | **PASS** |
| `tests/integration/test_core_lab_duel_flow.gd` | 5 | Регрессия Этапа 1 (Core Lab `0.2-core-lab`) | **PASS** |
| `tests/integration/test_main_smoke.gd` | 2 | Smoke-загрузка и вход `res://src/main.tscn` в `SceneTree` | **PASS** |
| `tests/unit/combat/` (`test_combat_resolver`, `test_stage2_combat`) | 22 | Регрессия боевой матрицы `3×3` и `7×7`, пассивов, Ярости, симметрии и порогов SP | **PASS** |
| `tests/unit/generation/test_dwarf_generator.gd` | 4 | Регрессия генерации `3×3×3`, 0 BP и детерминизма | **PASS** |
| `tests/unit/ai/` (`test_bot_strategies`, `test_profile_bots`) | 11 | Регрессия ботов Core Lab и 3 профилей Stage 2 | **PASS** |

---

## 3. Проверка изоляции сохранений и регрессии симулятора

- **Изоляция `user://`:** раннер `tests/run_tests.gd` на время всего прогона выставляет `CareerSaveStore.test_save_path_override = "user://test_runner_career_save.json"` (а `test_stage3_career_flow.gd` — `"user://test_stage3_career_flow.json"`) и удаляет временные файлы и `.corrupt.json` после каждого теста. Реальный `user://career_save.json` игрока не читается и не изменяется.
- **Симулятор (`tools/simulate/run_simulation.gd`):** `13 122` дуэли, `0` ошибок, `SideA = 46.98% / SideB = 46.56% / Draw = 6.45%`, `AvgR = 9.06`, `Lim = 0.0%` — полное совпадение с контрольным прогоном Этапа 2 (`b823235`), регрессий в боевом ядре нет.

---

## 4. Баги и рекомендации

- **Блокирующие / критические / средние баги:** не обнаружены.
- **Рекомендация к go/no-go Этапа 3 (`GDD §13`):** выполнить короткий ручной прогон 1–2 поколений через `godot --path .` (окно `450×800`) для субъективной проверки шарабельной визитки на `RetirementScreen`, читаемости 3 карточек частей на `BirthScreen` и желания начать новое поколение с унаследованной частью предка.
