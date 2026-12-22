# Итоговый QA-отчёт Этапа 4 (PvE MVP, `v0.5-pve-mvp`)

- **Дата:** 2026-12-22
- **Задача:** `#33`
- **Версия продукта:** `0.5-pve-mvp` (`DEC-001`–`DEC-007`, `docs/architecture/stage4-pve-mvp-contract.md`; боёвка `0.3-variation`, карьера `0.4-career`)
- **Движок:** `Godot 4.8.stable.official.6b1d9928d` (`gl_compatibility`, headless Windows)
- **Проверенный срез (`main`):** коммиты Этапа 4 (`b748d6f`..`44922d6`) + сквозной интеграционный набор `tests/integration/test_stage4_pve_mvp_flow.gd`
- **Итоговый статус PvE MVP:** **PASS** (блокирующих и критических дефектов не обнаружено)

---

## 1. Выполненные проверки и коды возврата

| Проверка | Команда | Результат | Exit code |
|---|---|---|---:|
| Импорт и валидация ресурсов | `godot --headless --path . --import` | Без ошибок и предупреждений | `0` |
| Статическая проверка нового набора | `godot --headless --path . --check-only --script res://tests/integration/test_stage4_pve_mvp_flow.gd` | 0 ошибок, 0 предупреждений | `0` |
| Полный прогон автотестов | `godot --headless --path . --script res://tests/run_tests.gd` | **16 suites · 115/115 tests PASS · 17 108 assertions** | `0` |
| Headless smoke-запуск главной сцены | `godot --headless --path . --quit` | Загрузка `res://src/main.tscn` в `MAIN_MENU` без ошибок | `0` |
| Headless-симулятор (регрессия боёвки) | `godot --headless --path . --script res://tools/simulate/run_simulation.gd` | **13 122 дуэли, 0 ошибок** (`10 235 ms`, метрики идентичны Этапам 2–3) | `0` |
| Валидатор 2D-спрайтов и 27 сборок | `python tools/art/validate_sprites.py` | **PASS:** манекен + `ref_dwarf` + **12/12** частей + **27/27** сборок | `0` |

---

## 2. Покрытие автотестов (`16 suites / 115 tests`)

| Набор | Тестов | Что проверено | Статус |
|---|---:|---|---|
| `tests/integration/test_stage4_pve_mvp_flow.gd` *(новый)* | 5 | Изолированные `CareerSaveStore` и `SettingsStore`; старт `Main` на `MainMenuScreen` без создания файла сохранения, скрытие `NewDynastyButton` при пустом сейве, пустое состояние `HallOfAncestorsScreen`; «Начать династию» → `BirthScreen` → `DuelScreen` с проверкой загрузки `assets/arenas/tavern_arena.png`; открытие `RulesOverlay` во время `SELECTING` реально ставит таймер `DuelController` на паузу (`step_time` не уменьшает время, ввод боя заблокирован), закрытие возобновляет таймер и ввод; переключение звука в mute сохраняется в `settings.json`, переживает перезапуск `Main` и не сбрасывается при подтверждении «Новая династия»; завершение карьеры + наследие → `HallOfAncestorsScreen` с карточкой предка и 4-слойным `DwarfView` → «Продолжить династию» на Поколение #2; проигрывание всех 10 процедурных SFX в headless и проверка `export_presets.cfg` | **PASS** |
| `tests/integration/test_stage3_career_flow.gd` | 4 | Регрессия Этапа 3 (цикл 3 поколений через UI, 0 BP, перезапуск в середине карьеры `1–1` и на Пенсии, `.corrupt.json` бэкап) в явном `AppMode.CAREER` | **PASS** |
| `tests/integration/test_stage2_variation_flow.gd` | 6 | Регрессия Этапа 2 (17 `.tres`, 12 спрайтов `512×512`, 4-я кнопка/хоткей 4, заряды/КД, пассивы, rematch/reroll) в явном `AppMode.VARIATION` | **PASS** |
| `tests/integration/test_core_lab_duel_flow.gd` | 5 | Регрессия Этапа 1 (Core Lab `0.2-core-lab`) | **PASS** |
| `tests/integration/test_main_smoke.gd` | 2 | Smoke-загрузка и вход `res://src/main.tscn` в `SceneTree` | **PASS** |
| `tests/unit/application/test_audio_sfx_manager.gd` | 4 | Синтез всех 10 16-bit PCM WAV, mute/volume/unlock в headless, приоритеты анти-каши и итоги боя | **PASS** |
| `tests/unit/persistence/test_settings_store.gd` | 4 | Запись/чтение `settings.json`, fallback при битом JSON/схеме, изоляция override, запрет путей вне `user://` | **PASS** |
| `tests/unit/application/test_duel_controller.gd` | 30 | `DuelController` (включая `set_paused`/`reset_to_idle`), навигация `Main` Этапа 4, `export_presets.cfg` без `COOP/COEP`, регрессия Этапов 1–3 | **PASS** |
| `tests/unit/persistence/test_career_save_store.gd` | 8 | Хранилище карьеры `user://`, атомарная запись, `.corrupt.json` бэкапы | **PASS** |
| `tests/unit/career/` (`test_career_service`, `test_career_inheritance_and_serialization`) | 10 | 19 счётчиков `CareerStats`, 3W/3L, `recommended_slot`, 11 титулов, наследование и сериализация | **PASS** |
| `tests/unit/combat/` (`test_combat_resolver`, `test_stage2_combat`) | 22 | Матрицы `3×3` и `7×7`, пассивы, Ярость, симметрия | **PASS** |
| `tests/unit/generation/test_dwarf_generator.gd` | 4 | Генератор `3×3×3`, 0 BP, детерминизм | **PASS** |
| `tests/unit/ai/` (`test_bot_strategies`, `test_profile_bots`) | 11 | Стратегии Core Lab и 3 профиля ботов Stage 2 | **PASS** |

---

## 3. Проверка ассетов, звука и Web-бюджета (`DEC-004`)

### 3.1. Замер веса ресурсов на диске

| Категория | Размер | Примечание |
|---|---:|---|
| `assets/` (все файлы, включая `.import`) | **1 321.0 KB** (`1 352 696 B`) | В т. ч. все PNG — `1 302.1 KB` |
| `assets/dwarves/parts/` (12 PNG `512×512`) | **646.9 KB** | Макс. 4-слойный дварф: `250.4 KB / 350 KB` |
| `assets/arenas/tavern_arena.png` (`720×1280` RGB) | **446.2 KB** (`456 941 B`) | Портретный фон таверны (стиль A) |
| `content/` (18 `.tres`) | **15.3 KB** (`15 688 B`) | Баланс, 3 активки, 9 частей, каталог, 3 бота |
| Аудио-ассеты (`AudioSfxManager`) | **0.0 KB** | Все 10 SFX синтезируются в памяти (16-bit mono PCM) |
| `src/` (скрипты и сцены) | **498.3 KB** (`510 248 B`) | Типизированный GDScript + `.tscn` |
| **Итого `assets/ + content/`** | **1 336.3 KB (`1.305 MB`)** | **В рамках Web-бюджета `<= 15–25 MB`** (< 9% бюджета) |
| **Итого `assets/ + content/ + src/`** | **1 834.6 KB (`1.792 MB`)** | С учётом Godot WASM runtime сборка уверенно укладывается в `<= 25 MB` |

### 3.2. Валидация спрайтов и Web-экспорта
- `python tools/art/validate_sprites.py`: **PASS** — `12/12` модульных частей (`dust = 0.00%`, `fringe <= 0.17%`), все `27/27` комбинаций в бюджете (`<= 250.4 KB / 350 KB`), минимальные перекрытия суставов `waist = 4732 px`, `neck = 5126 px`, `shoulder = 9224 px`.
- `export_presets.cfg`: проверен однопоточный WebGL 2 пресет (`platform="Web"`, `variant/thread_support=false`, `ensure_cross_origin_isolation_headers=false`, `exclude_filter` исключает `sandbox/*,docs/*,tests/*,tools/*,reports/*`).
- Изоляция `user://`: `tests/run_tests.gd` изолирует и `CareerSaveStore.test_save_path_override`, и `SettingsStore.test_settings_path_override`, очищая временные файлы между тестами и после прогона.

---

## 4. Сводка регрессии симулятора

- `tools/simulate/run_simulation.gd` (`seed = 20261222`, `repeats = 2`, `13 122` дуэли): **0 ошибок**, `SideA = 46.98% / SideB = 46.56% / Draw = 6.45%`, `AvgR = 9.06` (медиана `9`, P90 `11`), `Lim = 0.0%` — полное совпадение с контрольными прогонами Этапов 2 и 3.

---

## 5. Баги и неблокирующие наблюдения

- **Блокирующие / критические / средние баги:** не обнаружены.
- **Неблокирующие наблюдения:**
  1. **Размер `assets/arenas/tavern_arena.png` (`446.2 KB`):** так как фон выполнен в полном портретном разрешении `720×1280` (для использования и в `MainMenuScreen`, и в `DuelScreen`), он превышает ранний ориентир `<= 250 KB` из контракта §5.1 (рассчитанный на кроп `720×512`). При общем весе `assets/ + content/ = 1.305 MB` это **не является блокером** для Web-бюджета `<= 15–25 MB`; при желании перед релизом файл можно дополнительно сжать палитрой PNG-8/WebP.
  2. **Ручной плейтест PvE MVP (`GDD §13`):** перед показом внешнему игроку рекомендуется короткий ручной запуск `godot --path .` (и, при установленных Web export templates, проверка `godot --headless --path . --export-release "Web" exports/web/index.html` в браузере), чтобы субъективно оценить звук 10 SFX, читаемость памятки правил и баланс на реальной сессии.
