# План реализации Issue #9 — `DuelScreen` (9:16, 1-тап) и `DwarfView` (4 слоя, `512×512`)

Опора: `docs/architecture/core-lab-contract.md` (§5.3, §6), `docs/DECISIONS.md` (`DEC-001`, `DEC-002`, `DEC-004`, `DEC-005`), `docs/inbox/art/dwarf-rig-spec.md`.

## Файлы (зона `ui`: `src/presentation/`)
1. `src/presentation/views/action_icon.gd` (`class_name ActionIcon`, `extends Control`)
   - Векторные иконки в стиле DEC-001 (толстый чёрный контур + плоский цвет) для действий и типов урона (`strike`, `guard`, `taunt`, `pass`, `rage`, `stamina`, `physical`, `mental`), чтобы не зависеть от системных emoji-шрифтов.
2. `src/presentation/views/dwarf_rig_placeholder.gd` (`class_name DwarfPartPlaceholder`, `extends Node2D`)
   - Отрисовка 4 слоёв заглушки (`legs`, `torso`, `head`, `front_arm`) в координатах холста `512×512` (`offset = -joint_pos`) с перехлёстом суставов и толстым чёрным контуром. Автоматически скрывается, когда в соответствующий `Sprite2D` назначена `Texture2D`.
3. `src/presentation/views/dwarf_view.tscn` + `src/presentation/views/dwarf_view.gd` (`class_name DwarfView`, `extends Node2D`)
   - Иерархия `GroundShadow` + `BodyRig` (`LegsPivot`, `TorsoPivot` → `HeadPivot`, `FrontArmPivot`) + незеркалируемый `VFXRoot` (`OverheadAnchor`, `CenterAnchor`).
   - Анкоры `Marker2D` синхронизированы с `art` (#8): `feet=(256, 472)`, `waist=(256, 376)`, `neck=(256, 232)`, `shoulder=(216, 268)`.
   - Tween-анимации: `idle`, `strike`, `guard`, `taunt`, `hit_phys`, `hit_mental`, `pass`, `victory`, `defeat`, плюс комбинированный `play_round_exchange(...)` и вылетающие числа/бейджи в `VFXRoot`.
4. `src/presentation/screens/duel_screen.tscn` + `src/presentation/screens/duel_screen.gd` (`class_name DuelScreen`, `extends Control`, `Full Rect`)
   - Контракт: `signal rematch_requested`, `func bind_controller(controller: DuelController) -> void`.
   - Portrait 9:16 (`720×1280`, `Control`-контейнеры, Safe Area):
     - Верх: номер раунда, индикатор Ярости (`rage_bonus_damage > 0`), таймер, HP/SP бары и статы обоих бойцов.
     - Центр: арена с двумя `DwarfView`, плашка причины исхода (русский маппинг кодов `DuelEvent`/`RoundHistoryEntry`), лента истории раундов.
     - Низ: 3 крупные 1-тап кнопки (`min_height = 92 px`, цена SP из `BalanceConfig`, без hover-зависимости) + хоткеи `1`/`2`/`3`.
     - Конец дуэли: оверлей с исходом, причиной и кнопкой «Ещё бой» (`rematch_requested`, хоткей `Enter`/`Space`).
   - Немедленное обновление HP/SP и истории в `round_resolved(result)`; вызов `controller.notify_presentation_finished()` по окончании анимации.

## Проверки
- `godot --headless --path . --import` (exit 0, без ошибок/варнингов по нашим файлам)
- `godot --headless --path . --check-only --script ...` для каждого нового `.gd`
- `godot --headless --path . --script res://tests/run_tests.gd` (все тесты PASS)
- `godot --path . --write-movie sandbox/ui/duel_shot.png --quit-after 30 res://src/main.tscn` — визуальный осмотр PNG
