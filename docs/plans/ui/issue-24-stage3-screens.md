# План реализации Issue #24 — Этап 3 (`Career`): `BirthScreen`, `RetirementScreen`, `DuelScreen`

Опора: `docs/architecture/stage3-career-contract.md` (§6), `docs/gdd/stage3-career.md`, `docs/DECISIONS.md` (`DEC-001`, `DEC-003`, `DEC-004`, `DEC-007`).

## 1. `BirthScreen` (`src/presentation/screens/birth_screen.tscn` + `birth_screen.gd`)
- `class_name BirthScreen`, `extends Control` (Full Rect, Portrait 9:16 `720×1280`, Safe Area).
- Контракт: `signal enter_tavern_requested`, `func show_hero(career: CareerState, config: BalanceConfig) -> void`.
- Узлы: `%GenerationLabel`, `%HeroNameLabel`, `%HeroDwarfView` (`DwarfView.apply_profile`), `%InheritanceBanner` (только при `profile.has_inheritance()`), `%StatsSummaryLabel`, `%HeadPartCard`, `%TorsoPartCard`, `%LegsPartCard` (подсветка унаследованной части рамкой и бейджем «★ НАСЛЕДИЕ»), `%EnterTavernButton` (≥ 76 px, хоткеи `Enter`/`Space` при `is_visible_in_tree()`).

## 2. `RetirementScreen` (`src/presentation/screens/retirement_screen.tscn` + `retirement_screen.gd`)
- `class_name RetirementScreen`, `extends Control` (Full Rect, Portrait 9:16 `720×1280`, Safe Area).
- Контракт: `signal inheritance_confirmed(inherited_slot: StringName)`, `func show_retirement(career: CareerState, config: BalanceConfig) -> void`, `func get_selected_slot() -> StringName`.
- Шарабельная карточка-визитка `%HeroCardPanel`: `%OutcomeBannerLabel` («ЗАЛ ДОБЛЕСТИ» / «ЗАСЛУЖЕННАЯ ПЕНСИЯ»), `%GenerationLabel`, `%HeroNameLabel`, `%TitleLabel`, `%EpitaphLabel`, `%ScoreLabel`, `%StatsRowLabel`, `%HeroDwarfView`.
- Выбор 1 из 3 частей предка: `%RecommendedReasonLabel` (маппинг `CareerService.REASON_STYLE_*`), `%SelectHeadButton`, `%SelectTorsoButton`, `%SelectLegsButton` (бейдж «★ Коронная часть» на `recommended_slot`, дефолтный выбор `recommended_slot`, 1-тап переключение + хоткеи `1`/`2`/`3`), `%ConfirmInheritanceButton` (≥ 76 px, хоткеи `Enter`/`Space`).

## 3. Расширение `DuelScreen` (`src/presentation/screens/duel_screen.tscn` + `duel_screen.gd`)
- Добавить `signal retirement_requested` и `func set_career_context(career: CareerState) -> void`.
- Добавить `%CareerBadgePanel` / `%CareerBadgeLabel` (`Пок. #N · WВ–LП` + `· DН` при `draws > 0`) в шапку; при `career != null` скрывать `%HeaderRerollButton` и `%NewDwarfButton`.
- Добавить `%RetirementButton` («ИТОГИ КАРЬЕРЫ») на `%FinishOverlay`: при `career.is_finished()` показывать `%RetirementButton` вместо `%RematchButton` (и направлять `Enter`/`Space` в `retirement_requested`); при `career != null` и активной карьере показывать «СЛЕДУЮЩИЙ СОПЕРНИК».
- Полная обратная совместимость при `career == null` (Core Lab / Variation).

## 4. Проверки
- `godot --headless --path . --import` (exit 0)
- `godot --headless --path . --check-only --script ...` для всех новых/изменённых скриптов (exit 0, ноль warnings)
- `godot --headless --path . --script res://tests/run_tests.gd` (все 81+ тестов PASS)
- Визуальные кадры `BirthScreen` (gen #2 с наследием), `RetirementScreen` (визитка + коронная часть) и `DuelScreen` (с карьерным бейджем) проверены глазами в Portrait `720×1280`.
