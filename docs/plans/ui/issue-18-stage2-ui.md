# План реализации Issue #18 — Этап 2 (`Variation`): `DwarfView` и `DuelScreen`

Опора: `docs/architecture/stage2-variation-contract.md` (§6), `docs/DECISIONS.md` (`DEC-001`, `DEC-002`, `DEC-004`, `DEC-006`).

## 1. `ActionIcon`, `DwarfPartPlaceholder` и `DwarfView` (`src/presentation/views/`)
- **`action_icon.gd`:**
  - Обновить `ICON_STRIKE` на кулак/перчатку (`DEC-006`).
  - Добавить `ICON_THROWING_AXE` (метательный топор), `ICON_ALE_GULP` (кружка эля с пеной), `ICON_STONE_STANCE` (тяжёлый каменный щит), `ICON_HEAL` (зелёный крест лечения), `ICON_PASSIVE` (руна/звезда).
- **`dwarf_rig_placeholder.gd`:**
  - Обновить `_draw_front_arm()` на рукопашную кованую перчатку/кулак без топора в `idle` (`DEC-006`).
- **`dwarf_view.gd` + `dwarf_view.tscn`:**
  - Добавить `apply_profile(profile: DwarfProfile) -> void` с приоритетом `sprite_texture` → `ResourceLoader.load(sprite_path)` (с кэшем) → послойный fallback на `DwarfPartPlaceholder`.
  - Обновить `strike` (рукопашный хук/выпад + дуга удара в `VFXRoot`) и `guard` (боксёрский блок перед лицом + синий VFX-ореол блока).
  - Добавить анимации 3 активок: `ANIM_THROWING_AXE` (бросок вращающегося 2D-топорика), `ANIM_ALE_GULP` (глоток + зелёно-золотая вспышка и брызги), `ANIM_STONE_STANCE` (глубокая стойка + стальной щит-вспышка).
  - Расширить `play_round_exchange(...)` на прерывания `throwing_axe`/`ale_gulp` и пробитие `guard` топором.

## 2. `DuelScreen` (`src/presentation/screens/duel_screen.gd` + `.tscn`)
- Добавить сигнал `new_dwarf_requested`, кнопку `%NewDwarfButton` на `%FinishOverlay` (+ хоткей `R`) и компактную кнопку `%HeaderRerollButton` в шапке (видна в Variation).
- Перевести нижние кнопки в `GridContainer` (`2×2` в Variation, `1×3` в Core Lab): добавить `%AbilityButton` (высота ≥ 104 px в 720×1280, хоткей `4`/`KP_4`, SP/заряды/КД, дизейбл по `controller.get_player_ability_unavailable_reason()`).
- В HUD обоих бойцов добавить: стиль бота (`controller.get_bot_display_name()`), открытую строку активки (название + заряды/КД), 2 компактных тапабельных бейджа пассивов (`head` + `legs`) с показом описания в `%OutcomeBanner` без `hover`.
- В `_on_duel_started`: вызовы `_player_dwarf.apply_profile(state.fighter_a.profile)` и `_opponent_dwarf.apply_profile(state.fighter_b.profile)`.
- Поддержать все новые `DuelEvent` (`TYPE_HP_RESTORED`, `TYPE_ABILITY_USED`, `REASON_*`) и 10 новых `SUMMARY_*` в попапах и `%OutcomeBanner`.

## 3. Проверки
- `godot --headless --path . --import` (exit 0)
- `godot --headless --path . --check-only --script ...` (exit 0, ноль warnings)
- `godot --headless --path . --script res://tests/run_tests.gd` (65/65+ PASS)
- `godot --path . --write-movie sandbox/ui/stage2_shot.png --quit-after 30 res://src/main.tscn` + проверка динамики (активка, попапы, FinishOverlay) глазами.
