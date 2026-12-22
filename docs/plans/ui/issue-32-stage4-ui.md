# План реализации Issue #32 — Этап 4 (`PvE MVP`): UI-экраны и фон таверны

Опора: `docs/architecture/stage4-pve-mvp-contract.md` (§5), `docs/gdd/stage4-pve-mvp.md`, `DEC-001`, `DEC-004`.

## 1. `MainMenuScreen` (`src/presentation/screens/main_menu_screen.tscn` + `.gd`)
- `class_name MainMenuScreen`, `extends Control` (Full Rect, Portrait 9:16 `720×1280`, Safe Area).
- Сигналы: `continue_requested`, `new_dynasty_requested`, `hall_requested`, `rules_requested`, `sound_toggled(enabled: bool)`.
- Методы: `show_menu(dynasty: DynastyState, showcase_profile: DwarfProfile, sound_enabled: bool) -> void`, `set_sound_enabled(enabled: bool) -> void`.
- Узлы: `%TitleLabel`, `%SubtitleLabel`, `%ShowcaseDwarfView` (`DwarfView.apply_profile`), `%ContinueButton` + `%ContinueSubLabel`, `%NewDynastyButton`, `%HallButton`, `%RulesButton`, `%SoundToggleButton`, `%NewDynastyConfirmOverlay` + `%ConfirmNewDynastyButton` + `%CancelNewDynastyButton`.
- Фон: `res://assets/arenas/tavern_arena.png` (`KEEP_ASPECT_COVERED`, с безопасным fallback и лёгким затемнением).

## 2. `RulesOverlay` (`src/presentation/screens/rules_overlay.tscn` + `.gd`)
- `class_name RulesOverlay`, `extends Control` (`z_index = 120`, Full Rect).
- Сигнал: `closed`. Методы: `open_overlay()`, `close_overlay()`.
- Узлы: `%Backdrop` (блокирует ввод под оверлеем, тап закрывает), `%RulesCard` (заголовок «Правила тавернской драки» + 5 компактных блоков строго по `stage4-pve-mvp.md` §3.2 с векторными `ActionIcon`), `%CloseButton` («Понятно!», ≥ 68 px, `Esc`/`Enter`).

## 3. `HallOfAncestorsScreen` (`src/presentation/screens/hall_of_ancestors_screen.tscn` + `.gd`)
- `class_name HallOfAncestorsScreen`, `extends Control` (Full Rect, Portrait `720×1280`, Safe Area).
- Сигнал: `back_requested`. Методы: `show_hall(ancestors, catalog, config)`, `get_selected_ancestor_index() -> int`.
- Узлы: `%BackButton` (`Esc`), `%SummaryLabel`, `%EmptyStatePanel` + `%EmptyBackButton`, `%ContentContainer`, `%SelectedDwarfView`, `%SelectedNameLabel`, `%SelectedGenerationLabel`, `%SelectedOutcomeLabel`, `%SelectedTitleLabel`, `%SelectedEpitaphLabel`, `%SelectedStatsLabel`, `%SelectedPassedPartLabel`, `%SelectedInheritedLabel`, `%AncestorsList` (сортировка `generation` по убыванию, строки ≥ 64 px).

## 4. Обновление `DuelScreen`, `BirthScreen`, `RetirementScreen`
- **`DuelScreen`:** полноэкранный `%ArenaBackground` (`TextureRect`, `KEEP_ASPECT_COVERED`, `res://assets/arenas/tavern_arena.png` с fallback на цветные заглушки), сигналы `rules_requested`, `menu_requested`, `sound_toggled(enabled)`, метод `set_sound_enabled(enabled)`, кнопки `%RulesButton` (`?`), `%SoundButton`, `%MenuButton` в шапке.
- **`BirthScreen`:** сигналы `menu_requested`, `rules_requested`, кнопки `%MenuButton`, `%RulesButton` в шапке.
- **`RetirementScreen`:** сигнал `menu_requested`, кнопка `%MenuButton` над карточкой-визиткой.

## 5. Проверки
- `godot --headless --path . --import` (exit 0)
- `godot --headless --path . --check-only --script ...` для всех новых и изменённых `.gd` (exit 0, ноль warnings)
- `godot --headless --path . --script res://tests/run_tests.gd` (все тесты PASS)
- Визуальные кадры `MainMenuScreen`, `HallOfAncestorsScreen`, `RulesOverlay` и `DuelScreen` с `tavern_arena.png` в `720×1280` проверены глазами.
