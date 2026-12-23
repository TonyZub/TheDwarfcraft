# План задачи #52 — UI расширения контента `5×5×5` (`headbutt`, `ancestral_roast`, 4 пассива)

**Источники:** `docs/gdd/stage5b-content-expansion.md`, `docs/architecture/stage5b-expansion-notes.md`  
**Зона:** `src/presentation/views/action_icon.gd`, `src/presentation/views/dwarf_view.gd`, `src/presentation/screens/duel_screen.gd`, `src/presentation/screens/birth_screen.gd`

## 1. `ActionIcon` (`src/presentation/views/action_icon.gd`)
- Добавить `ICON_HEADBUTT` (таранная каска/удар лбом с искрами) и `ICON_ANCESTRAL_ROAST` (боевой рог со звуковой волной) + цвета и рендер в `_draw()`.

## 2. `DwarfView` (`src/presentation/views/dwarf_view.gd`)
- Добавить `ANIM_HEADBUTT` и `ANIM_ANCESTRAL_ROAST`, цвета `_action_color` и иконки `_action_icon_kind`.
- Реализовать `_play_headbutt(is_blocked)` (глубокий замах + мощный выпад головой и торсом + вспышка самоурона и звёздные искры удара) и `_play_ancestral_roast()` (подъём рога + запрокидывание головы + огненно-золотая звуковая волна до соперника).
- Обновить `play_round_exchange(...)` под `headbutt`, `ancestral_roast`, прерывание `ancestral_roast` и пробитие `stone_stance`.

## 3. `DuelScreen` и `BirthScreen`
- Показ HP-цены (`8 HP`) для способностей с `self_damage_hp > 0` на 4-й кнопке `%AbilityButton`, в чипе способности и в карточке торса на `BirthScreen`.
- Дизейбл и текст `UI_DUEL_BTN_NO_HP` при `RoundResult.ERR_INSUFFICIENT_HP`.
- Попапы (`-8 HP`, `-15 SP`, `ПРОБИЛ!/SHATTER!`, `+3 SP`) и заметки/баннеры для всех новых `DuelEvent.REASON_*` и `CombatResolver.SUMMARY_*` строго через `L10n` (RU+EN).

## 4. Верификация
- `godot --headless --path . --import` — exit 0.
- `godot --headless --path . --check-only --script` по всем 4 скриптам — exit 0.
- `godot --headless --path . --script res://tests/run_tests.gd` — все тесты PASS, exit 0.
- Визуальные кадры `5×5×5` (`head_miner`/`head_crown`, `torso_berserker`/`torso_skald`, `legs_spring_boots`/`legs_kilt`) в `720×1280` (RU + EN) в `sandbox/ui/`.
