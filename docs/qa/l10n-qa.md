# QA-отчёт локализации ENG / RUS (`#38`)

- **Дата:** 2026-12-23
- **Задача:** `#38`
- **Контракт:** `docs/architecture/l10n-contract.md`
- **Движок:** `Godot 4.8.stable.official.6b1d9928d` (`gl_compatibility`, headless Windows)
- **Проверенный срез (`main`):** коммиты `#35`–`#37` (`7a30080`, `6f9b47d`, `0f9d293`) + изоляция системной локали в `tests/run_tests.gd` + интеграционный набор `tests/integration/test_l10n_flow.gd`
- **Итоговый статус:** **PASS** (блокирующих и критических дефектов не обнаружено)

---

## 1. Выполненные проверки и коды возврата

| Проверка | Команда | Результат | Exit code |
|---|---|---|---:|
| Импорт и валидация ресурсов (`.csv` → `.translation`) | `godot --headless --path . --import` | Без ошибок и предупреждений | `0` |
| Статическая проверка раннера и нового набора | `godot --headless --path . --check-only --script res://tests/run_tests.gd` / `res://tests/integration/test_l10n_flow.gd` | 0 ошибок, 0 предупреждений | `0` |
| Прогон интеграционного набора локализации | `godot --headless --path . --script res://tests/run_tests.gd -- --filter=test_l10n_flow` | **1 suite · 4/4 PASS · 3 573 assertions** | `0` |
| Полный прогон всех автотестов | `godot --headless --path . --script res://tests/run_tests.gd` | **18 suites · 125/125 PASS · 20 714 assertions** | `0` |
| Headless smoke-запуск главной сцены | `godot --headless --path . --quit` | Загрузка `res://src/main.tscn` без ошибок | `0` |

---

## 2. Что проверено в `tests/integration/test_l10n_flow.gd` (`4` теста, `3 573` assertions)

1. **`test_all_csv_keys_present_in_ru_and_en_with_matching_placeholders`:**
   - Читает `res://content/l10n/strings.csv` через `FileAccess.get_csv_line()` (включая многострочный ключ `UI_DUEL_FINISH_SUMMARY`).
   - Подтверждает наличие всех **288 уникальных ключей**, отсутствие дублей и пустых переводов.
   - Для каждого из 288 ключей сверяет `L10n.t(key)` в `ru` и `en` с `strings.csv` (через скомпилированные `.translation` в `TranslationServer`), проверяет отсутствие отката на «сырой» ключ и **точное совпадение последовательности формат-плейсхолдеров** (`%s`, `%d`, `%+d`, `%.1f`) между `ru` и `en`.
2. **`test_live_language_toggle_ru_en_ru_updates_main_menu_immediately`:**
   - Монтирует `Main` на `MainMenuScreen`, нажимает `%LanguageButton` (`ru → en → ru`).
   - Проверяет мгновенное обновление заголовков, подзаголовков и кнопок (`Язык: РУС` ↔ `Lang: ENG`, `Начать династию` ↔ `Start Dynasty`, `Зал предков (0)` ↔ `Hall of Ancestors (0)`, `Правила` ↔ `Rules`, `Звук: ВКЛ` ↔ `Sound: ON`) и отсутствие сырых ключей по всему дереву узлов.
3. **`test_locale_persists_across_restart_and_all_screens_render_in_english`:**
   - Переключает язык на `en` через `%LanguageButton`, убеждается в записи `locale = "en"` в изолированный `settings.json`, принудительно сбрасывает статическую локаль `L10n` в `ru` и перезапускает `Main` с нуля.
   - Проверяет, что `Main` стартует на английском, и сквозно проходит **все 6 экранов** (`MainMenuScreen` → `BirthScreen` → `DuelScreen` → `RulesOverlay` → `RetirementScreen` → `BirthScreen` Пок. `#2` → `HallOfAncestorsScreen`): локализованы имя дварфа, части тела, активка, пассивы, стиль бота, титул, эпитафия, «★ Signature part», история и Зал предков; во всём дереве каждого экрана **0 сырых ключей** (`UI_*`, `PART_*`, `ABILITY_*`, `PASSIVE_*`, `BOT_*`, `TITLE_*`, `EPITAPH_*`, `RECOMMEND_*`, `REASON_*`, `NAME_*`).
4. **`test_auto_locale_respects_system_locale_and_falls_back_to_en`:**
   - При пустом `settings.json` (`locale = "auto"`) проверяет автовыбор локали ОС: `en_US → en`, `de_DE → en` (fallback), `ru_RU → ru`.

---

## 3. Изоляция среды в `tests/run_tests.gd`

По рекомендации `docs/architecture/l10n-contract.md` (§6) в `tests/run_tests.gd` добавлена фиксация `L10n.test_system_locale_override = "ru"` и сброс `L10n.set_locale(L10n.LOCALE_AUTO)` перед каждым тестом (с очисткой после прогона). Все 121 предыдущих тестов Этапов 1–4 теперь 100% независимы от системной локали ОС и не подвержены утечке состояния локали между тестами.

---

## 4. Баги

- Блокирующих / критических / средних багов не обнаружено.
