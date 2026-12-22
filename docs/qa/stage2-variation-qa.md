# QA-отчёт Этапа 2 (Variation, `v0.3-variation`)

- **Дата:** 2026-12-22
- **Задача:** `#19`
- **Версия правил:** `0.3-variation` (`DEC-001`–`DEC-006`, `docs/architecture/stage2-variation-contract.md`)
- **Движок:** `Godot 4.8.stable.official.6b1d9928d` (`gl_compatibility`, headless Windows)
- **Проверенный срез (`main`):** коммиты Этапа 2 (`dfa161e`..`a3ec764`) + новый интеграционный набор `tests/integration/test_stage2_variation_flow.gd`
- **Итоговый статус:** **PASS** (блокирующих и критических дефектов не обнаружено)

---

## 1. Выполненные проверки и коды возврата

| Проверка | Команда | Результат | Exit code |
|---|---|---|---:|
| Импорт и валидация ресурсов | `godot --headless --path . --import` | Без ошибок и предупреждений | `0` |
| Статическая проверка нового теста | `godot --headless --path . --check-only --script res://tests/integration/test_stage2_variation_flow.gd` | 0 ошибок, 0 предупреждений | `0` |
| Полный прогон автотестов | `godot --headless --path . --script res://tests/run_tests.gd` | **9 suites · 71/71 tests PASS · 14 262 assertions** | `0` |
| Headless smoke-запуск главной сцены | `godot --headless --path . --quit` | Загрузка `res://src/main.tscn` в режиме Variation без ошибок | `0` |
| Headless-симулятор Этапа 2 (`27×27×3×3×2`) | `godot --headless --path . --script res://tools/simulate/run_simulation.gd` | **13 122 дуэли, 0 ошибок** (`10 509 ms`, отчёты `reports/variation_summary.{csv,json}`) | `0` |
| Валидатор 2D-спрайтов и 27 сборок | `python tools/art/validate_sprites.py` | **PASS:** манекен + ref_dwarf + **12/12** частей + **27/27** сборок | `0` |

---

## 2. Покрытие автотестов (`9 suites / 71 tests`)

| Набор | Тестов | Что проверено | Статус |
|---|---:|---|---|
| `tests/integration/test_stage2_variation_flow.gd` *(новый)* | 6 | Явная загрузка всех **17 `.tres`** (без `DirAccess`); загрузка всех **12 PNG `512×512`** и 27 комбинаций через `DwarfView.apply_profile` + полный (`null`) и послойный fallback; автозапуск `Main` в режиме `0.3-variation`, сетка 2×2, 4-я кнопка активки (`%AbilityButton`), 1-тап + хоткей `KEY_4`/`KEY_KP_4`, списание зарядов (`throwing_axe` 1/1 → 0/1) и цикл КД (`ale_gulp` КД 2р → 1р → открыто в R+3), бейджи пассивов с описанием по тапу, стиль бота (`Агрессор`/`Защитник`/`Провокатор`), полный бой до `FINISHED`, `rematch_requested` (тот же игрок, новый оппонент, сброс HP/SP/зарядов) и `new_dwarf_requested` (реролл игрока с шапки и экрана финала) | **PASS** |
| `tests/integration/test_core_lab_duel_flow.gd` | 5 | Регрессия Core Lab (`0.2-core-lab`) через `set_core_lab_mode(true)` | **PASS** |
| `tests/integration/test_main_smoke.gd` | 2 | Smoke-загрузка и вход `res://src/main.tscn` в `SceneTree` | **PASS** |
| `tests/unit/combat/test_stage2_combat.gd` | 9 | Матрица `7×7`, зеркальная симметрия 49 пар с пассивами и Яростью, 5 контрольных фикстур, заряды/КД, 6 пассивов, ошибки валидации активок | **PASS** |
| `tests/unit/combat/test_combat_resolver.gd` | 13 | Регрессия базовой матрицы `3×3`, порогов SP, контратаки, Ярости и лимита 15 раундов | **PASS** |
| `tests/unit/generation/test_dwarf_generator.gd` | 4 | 0 BP бюджет, 27 сборок, экстремумы статов, детерминизм по seed, 96 имён, защита от неполного каталога | **PASS** |
| `tests/unit/ai/test_profile_bots.gd` | 4 | 3 профиля ботов, 1-раундовая адаптация, ситуативные веса активок, воспроизводимость симулятора | **PASS** |
| `tests/unit/ai/test_bot_strategies.gd` | 7 | Базовые стратегии Core Lab и детерминизм RNG | **PASS** |
| `tests/unit/application/test_duel_controller.gd` | 21 | `DuelController` FSM, `start_duel_from_profiles`, 1-тап активки, причины недоступности, `Main` в Variation/Core Lab, rematch и reroll | **PASS** |

---

## 3. Проверка ассетов (`tools/art/validate_sprites.py`)

- **Манекен и эталон (`ref_dwarf`):** `base_mannequin.png` (`24.7 KB`) + 4 слоя `ref_dwarf` (`184.8 KB / 350 KB`), перекрытия суставов `5621..10695 px` — **PASS**.
- **Каталог Этапа 2 (`assets/dwarves/parts/`):** все **12/12 PNG `512×512 RGBA`** валидны (`dust = 0.00%`, `fringe <= 0.17%`, суммарный вес каталога **`647.4 KB`**).
- **Все 27/27 сборок:** максимальный размер одного дварфа **`250.7 KB / 350 KB`** (в рамках Web/APK-бюджета), минимальные перекрытия суставов: `waist = 4732 px`, `neck = 5126 px`, `shoulder = 9224 px` — **PASS**.

---

## 4. Сводка симулятора Этапа 2 (`0.3-variation`, `13 122` дуэли)

Параметры: `seed = 20261222`, `repeats/cell = 2`, конфиг `variation_balance.tres`, каталог `dwarf_part_catalog.tres`, `0` ошибок `CombatResolver`.

- **Глобальная симметрия и темп:** `SideA = 46.98%`, `SideB = 46.56%` (расхождение `0.42 pp`), `Draw = 6.45%`, средняя длина **`9.06` раунда** (медиана `9`, P90 `11`), срабатывание Ярости `84.4%`, достижение лимита 15 раундов **`0.0%`**.
- **Баланс по слотам (разброс винрейта):**
  - Головы: `head_bucket 49.11%` / `head_horned 46.42%` / `head_bard 44.79%` (разброс `4.32 pp`).
  - Торсы / активки: `torso_bouncer (stone_stance) 50.58%` / `torso_blacksmith (throwing_axe) 46.60%` / `torso_brewer (ale_gulp) 43.13%` (разброс `7.45 pp`, применяемость активок `77.7%–83.9%` дуэлей, отсутствие спама в 1-м раунде: `throwing_axe 0.0%`, `stone_stance 0.0%`, `ale_gulp 8.9%`).
  - Ноги: `legs_iron_boots 50.23%` / `legs_pegleg 46.09%` / `legs_slippers 44.00%` (разброс `6.23 pp`).
- **Профили ботов:** `bot_aggressor 49.68%` (`Strike 39.5%`), `bot_defender 47.04%` (`Guard 39.6%`), `bot_provoker 43.60%` (`Taunt 47.8%`) — различимые поведенческие архетипы.
- **Экстремумы из 27 сборок:** диапазон `39.09%` (`bard+brewer+slippers`) — `57.10%` (`horned+bouncer+iron_boots`), «сломанных» или неиграбельных сборок нет.

---

## 5. Баги и рекомендации

- **Блокирующие / критические / средние баги:** не обнаружены.
- **Заметки для плейтеста / `gdd` (неблокирующие):**
  1. Комбинация `torso_bouncer + legs_iron_boots` (`stone_stance` + `iron_stance`) стабильно занимает топ-3 среди 27 сборок (`52.7%–57.1%`), а `torso_brewer + legs_slippers` — низ (`39.1%–40.1%`). Диапазон здоровый для первой итерации Variation; при желании `gdd` может тонко подкрутить `ale_gulp` / `iron_stance` после живого плейтеста (отдельным балансным проходом).
  2. Перед переходом к Этапу 3 (Career) рекомендуется короткий ручной запуск `godot --path .` для визуальной оценки компоновки 2×2 кнопок, спрайтов `512×512` и анимаций 3 активок на окне `450×800` (`GDD §10.1`).
