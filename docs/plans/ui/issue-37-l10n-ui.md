# План задачи #37 — Локализация ENG / RUS всех экранов UI и DwarfView

**Контракт:** `docs/architecture/l10n-contract.md`  
**Зона:** `src/presentation/views/dwarf_view.gd`, `src/presentation/screens/*.gd` + `.tscn`

## 1. Единый паттерн обновления локали на лету
Каждый из 6 экранов реализует:
- `func set_locale(_active_locale: String) -> void` → вызывает `refresh_localization()`
- `func refresh_localization() -> void` → обновляет все статические заголовки/кнопки и перерисовывает текущие данные экрана через `L10n.*`
- в `_notification(what)`: при `what == NOTIFICATION_TRANSLATION_CHANGED` и `is_node_ready()` → вызывает `refresh_localization()`

## 2. Изменения по файлам
1. `src/presentation/views/dwarf_view.gd` — `_action_label` → `L10n.action_callout(action_id)`.
2. `src/presentation/screens/main_menu_screen.tscn` + `.gd`:
   - В `BottomRow` добавить кнопку `%LanguageButton` (`locale_toggled`, `L10n.t(&"UI_LANG_BUTTON", "Язык: РУС")`).
   - Перевести все строки экрана и модалки подтверждения новой династии на `L10n.t`/`L10n.tf`.
3. `src/presentation/screens/rules_overlay.tscn` + `.gd`:
   - Перевести заголовок, 5 блоков (Title1..5, Body1..5) и `%CloseButton` на `L10n.t`.
4. `src/presentation/screens/birth_screen.tscn` + `.gd`:
   - Перевести шапку, бейдж наследия, имя героя (`L10n.dwarf_display_name`), статы, карточки 3 частей (`L10n.slot_name`, `part_name`, `ability_*`, `passive_*`, `part_desc`) и кнопку входа.
5. `src/presentation/screens/retirement_screen.tscn` + `.gd`:
   - Перевести шапку, карточку героя (баннер, поколение, имя, `title_text`, `epitaph_text`, счёт, статистику), подсказку `recommend_reason_text`, 3 кнопки выбора частей и кнопку подтверждения.
6. `src/presentation/screens/hall_of_ancestors_screen.tscn` + `.gd`:
   - Перевести шапку, сводку, пустое состояние, карточку выбранного предка и строки списка предков.
7. `src/presentation/screens/duel_screen.tscn` + `.gd`:
   - Перевести все подписи шапки, карточек бойцов (включая `L10n.bot_name` по `get_bot_strategy_id()`), пассивов/активок, таймера, истории, баннеров/попапов боя, 4 кнопок действий и `FinishOverlay`, сохранив последние состояния фазы/таймера/финиша для мгновенной перерисовки при смене языка.

## 3. Верификация
- `godot --headless --path . --import` — exit 0.
- `godot --headless --path . --check-only --script` по всем 7 скриптам — exit 0.
- `godot --headless --path . --script res://tests/run_tests.gd` — 100% PASS (121/121), exit 0.
- Скриншот в английской локали `sandbox/ui/l10n_en_shot.png` (проверка вёрстки `720×1280` без обрезаний и переполнений).
