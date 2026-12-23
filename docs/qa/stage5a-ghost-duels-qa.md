# QA-отчёт Этапа 5A: Асинхронные дуэли с призраками друзей (`v0.6-ghost-pvp`)

- **Дата:** 2026-12-23
- **Задача:** `#44`
- **Контракт:** `docs/architecture/stage5a-ghost-duels-contract.md`
- **Движок:** `Godot 4.8.stable.official.6b1d9928d` (`gl_compatibility`, headless Windows)
- **Проверенный срез (`main`):** коммиты Этапа 5A (`1ae2d2f`..`c6066e3`) + изоляция `WebGhostLink.test_url_override` в `tests/run_tests.gd` + сквозной интеграционный набор `tests/integration/test_stage5a_ghost_duel_flow.gd`
- **Итоговый статус:** **PASS** (блокирующих и критических дефектов не обнаружено)

---

## 1. Выполненные проверки и коды возврата

| Проверка | Команда | Результат | Exit code |
|---|---|---|---:|
| Импорт и валидация ресурсов | `godot --headless --path . --import` | Без ошибок и предупреждений | `0` |
| Статическая проверка раннера и набора 5A | `godot --headless --path . --check-only --script res://tests/run_tests.gd` / `res://tests/integration/test_stage5a_ghost_duel_flow.gd` | 0 ошибок, 0 предупреждений | `0` |
| Интеграционный набор Этапа 5A | `godot --headless --path . --script res://tests/run_tests.gd -- --filter=test_stage5a_ghost_duel_flow` | **1 suite · 5/5 PASS · 619 assertions** | `0` |
| Полный прогон всех автотестов | `godot --headless --path . --script res://tests/run_tests.gd` | **22 suites · 146/146 PASS · 32 231 assertions** | `0` |
| Headless smoke-запуск главной сцены | `godot --headless --path . --quit` | Загрузка `res://src/main.tscn` без ошибок | `0` |
| Проверка на секреты | `crew scan-secrets` | Секретов не найдено (`394` файла + версии в коммитах для пуша) | `0` |

---

## 2. Покрытие Этапа 5A (`test_stage5a_ghost_duel_flow.gd` + юнит-наборы)

### 2.1. Сквозной интеграционный набор (`tests/integration/test_stage5a_ghost_duel_flow.gd`, `5` тестов, `619` assertions)

1. **`test_encode_from_retirement_and_hall_produces_valid_32_char_dc1_codes`:**
   - Полный путь до `RetirementScreen` → кнопка `%ChallengeFriendButton` → сигнал `share_ghost_requested`, показ тоста `%CopyToastLabel`, 32-символьный код `DC1-...`, декодирование с точным пересчётом `0 BP` статов.
   - Переход в `HallOfAncestorsScreen` → кнопка `%ChallengeAncestorButton` → сигнал `share_ancestor_ghost_requested`, показ тоста, 32-символьный код `DC1-...`, декодирование предка.
2. **`test_paste_code_and_url_in_ghost_overlay_shows_preview_and_rejects_corrupt`:**
   - `%GhostChallengeOverlay` на `MainMenuScreen`: проверка локализованных ошибок `GHOST_ERR_INVALID_FORMAT` и `GHOST_ERR_BAD_CHECKSUM` (кнопка боя заблокирована, превью скрыто, без падений).
   - Вставка сырого 32-символьного кода `DC1-...` и полной ссылки `?ghost=DC1-...` внутри сообщения мессенджера → превью-карточка с 4-слойным `DwarfView`, именем `Призрак: ...`, поколением/счётом/титулом и привычками (`%`).
3. **`test_boot_with_web_ghost_link_auto_opens_preview_without_creating_career_save`:**
   - Старт `Main` с `WebGhostLink.test_url_override = "https://example.test/?ghost=DC1-..."` без сохранения на диске → автооткрытие `%GhostChallengeOverlay` с готовым превью и `DwarfView`; гостевой бой в 1 тап до `FINISHED` **не создаёт** `career_save.json`.
4. **`test_full_ghost_duel_rematch_back_to_menu_preserves_career_save_byte_identical`:**
   - При наличии реального сохранения карьеры (`1` сыгранный бой): запуск дуэли с призраком → честная подпись на `DuelScreen` (`Призрак: ...`, `Призрак · Пок. #4 · 3В–1П`), скрытие карьерных элементов → завершение боя (`Бой с призраком · карьера не изменена`) → «РЕВАНШ» → завершение реванша → «В МЕНЮ`.
   - Файл `career_save.json` проверен побайтово (`FileAccess.get_file_as_bytes`): **байт-в-байт идентичен**, `CareerStats` не изменились.
5. **`test_ghost_ui_english_localization_has_zero_raw_keys`:**
   - Переключение на `en` → проверка `MainMenuScreen`, `%GhostChallengeOverlay` (ошибка + превью с переводом русского канонического имени `Торвальд Костолом` → `Ghost: Torvald Bonebreaker`, титула и привычек) и `DuelScreen` (боёвка + `FinishOverlay`: `Ghost duel · career unchanged`, `REMATCH  [Enter]`, `MAIN MENU`) — **0 сырых ключей** (`UI_GHOST_*`, `GHOST_ERR_*` и др.) по всему дереву узлов.

### 2.2. Юнит-покрытие Этапа 5A и регрессия (`22 suites / 146 tests`)

| Набор | Тестов | Статус |
|---|---:|---|
| `tests/integration/test_stage5a_ghost_duel_flow.gd` *(новый)* | 5 | **PASS** |
| `tests/unit/ghost/test_ghost_codec.gd` | 7 | **PASS** |
| `tests/unit/ai/test_ghost_bot_strategy.gd` | 4 | **PASS** |
| `tests/unit/application/test_ghost_duel.gd` | 5 | **PASS** |
| `tests/integration/test_l10n_flow.gd` *(311 ключей RU/EN + `GHOST_`)* | 4 | **PASS** |
| Регрессия Этапов 1–4 (`Core Lab`, `Variation`, `Career`, `PvE MVP`, `L10n`, `Audio`, `Persistence`) | 121 | **PASS** |

---

## 3. Изоляция тестовой среды

В `tests/run_tests.gd` добавлен сброс `WebGhostLink.test_url_override = ""` перед каждым тестом и при завершении прогона (рядом с `CareerSaveStore`, `SettingsStore` и `L10n`), исключая взаимное влияние тестов URL-ссылок.

---

## 4. Баги

- Блокирующих / критических / средних багов не обнаружено.
