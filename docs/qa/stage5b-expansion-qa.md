# QA-отчёт Этапа 5B: Расширение контента `5×5×5 = 125` комбинаций (`v0.7-expansion`)

- **Дата:** 2026-12-23
- **Задача:** `#53`
- **Источники:** `docs/gdd/stage5b-content-expansion.md`, `docs/architecture/stage5b-expansion-notes.md`
- **Движок:** `Godot 4.8.stable.official.6b1d9928d` (`gl_compatibility`, headless Windows)
- **Проверенный срез (`main`):** коммиты расширения 5B (`#46`–`#52`: `93cf10e`..`59ccb5e`, включая `d3f2e16`) + сквозной интеграционный набор `tests/integration/test_stage5b_expansion_flow.gd`
- **Итоговый статус:** **PASS** (блокирующих и критических дефектов не обнаружено)

---

## 1. Выполненные проверки и коды возврата

| Проверка | Команда | Результат | Exit code |
|---|---|---|---:|
| Импорт и валидация ресурсов | `godot --headless --path . --import` | Без ошибок | `0` |
| Статическая проверка набора 5B | `godot --headless --path . --check-only --script res://tests/integration/test_stage5b_expansion_flow.gd` | 0 ошибок, 0 предупреждений | `0` |
| Интеграционный набор Этапа 5B | `godot --headless --path . --script res://tests/run_tests.gd -- --filter=test_stage5b_expansion_flow` | **1 suite · 4/4 PASS · 2 024 assertions** | `0` |
| Полный прогон всех автотестов | `godot --headless --path . --script res://tests/run_tests.gd` | **24 suites · 165/165 PASS · 44 159 assertions** (0 `SCRIPT ERROR`) | `0` |
| Headless smoke-запуск главной сцены | `godot --headless --path . --quit` | Загрузка `res://src/main.tscn` без ошибок | `0` |
| Симулятор 125 сборок × 3 бота | `godot --headless --path . --script res://tools/simulate/run_simulation.gd` | **12 500 дуэлей** · `AvgR=8.44`, `Med=9`, `P90=10`, `Lim=0.0%`, `SideA=46.54% / SideB=47.48% / Draw=5.98%` (`9 608 ms`) | `0` |
| Валидатор спрайтов `5×5×5` | `python tools/art/validate_sprites.py` | **20 PNG (`1 052.2 KB`) · 125/125 комбинаций PASS** · `max_dwarf_size=245.5 KB / 350 KB` · `0.00%` dust/fringe | `0` |
| Проверка на секреты | `crew scan-secrets` | Секретов не найдено (`440` файлов + версии в коммитах для пуша) | `0` |

---

## 2. Покрытие Этапа 5B (`test_stage5b_expansion_flow.gd` + регрессия)

### 2.1. Сквозной интеграционный набор (`tests/integration/test_stage5b_expansion_flow.gd`, `4` теста, `2 024` assertions)

Все тесты используют изолированные `CareerSaveStore`, `SettingsStore`, `WebGhostLink` и `L10n`.

1. **`test_all_20_part_sprites_and_125_combinations_load_via_dwarf_view_apply_profile`:**
   - Явная проверка всех **20 PNG-спрайтов** (`512×512`, `Texture2D`): 12 спрайтов Stage 2 + 8 новых Stage 5B (`head_miner`, `head_crown`, `torso_berserker_{torso,front_arm}`, `torso_skald_{torso,front_arm}`, `legs_spring_boots`, `legs_kilt`).
   - Проверка всех 8 новых `.tres` (`2` активки + `6` частей), регистрации 5 активок в `variation_balance.tres` и строгого инварианта **append-only** в `dwarf_part_catalog.tres` (`0..2` без изменений, `3..4` новые).
   - Генерация всех **125 профилей** (`5×5×5`), проверка `0 BP` границ (`HP 63..87`) и применение каждого профиля в `DwarfView.apply_profile`: все 4 PNG-слоя загружены, все 4 заглушки скрыты.
2. **`test_headbutt_duel_screen_shows_hp_cost_1tap_works_and_disables_on_insufficient_hp`:**
   - Фикстура 1 на `DuelScreen`: показ цены в HP (`8 HP · 1/1`) на `%AbilityButton`, 1-тап активация (`headbutt + opening_lunge` против `strike`), точный расчёт `60 HP / 42 HP`, баннер `Удар головой проломил атаку!` и `Первый выпад +5`, `AudioSfxManager.resolve_round_sfx_id == SFX_HEADBUTT`, расход заряда `0/1` на Раунде 2.
   - Снижение HP игрока с неиспользованным зарядом до `3 HP` (`<= 8 HP`) за 3 реальных раунда → `ERR_INSUFFICIENT_HP`, кнопка `%AbilityButton` отключена, текст `Мало HP (нужно > 8 HP)` (RU) и `Too low HP (needs > 8 HP)` (EN), клик и хоткей `KEY_4` отклоняются, **0 сырых ключей**.
3. **`test_ancestral_roast_pierces_stone_stance_drains_sp_and_all_12_sfx_play_headless`:**
   - Сквозной бой `torso_skald` (`ancestral_roast`, `10 SP · 1/1`) против `stone_stance`: пробитие `stone_stance` (`18 - 2 thick_skull = 16` мент. урона), сжигание `15 SP` без блок-бонуса (`40 - 15 + 5 = 30 SP`), баннер `Проклятие предков пробило Стойку!`, `resolve_round_sfx_id == SFX_ANCESTRAL_ROAST`.
   - Все **12 процедурных SFX** (`AudioSfxManager.ALL_SFX_IDS`, включая `SFX_HEADBUTT` и `SFX_ANCESTRAL_ROAST`) синтезируются в валидный 16-bit mono PCM `AudioStreamWAV` и воспроизводятся в headless без ошибок.
4. **`test_ghost_codec_dc1_roundtrip_via_ui_for_stage5b_builds_indices_3_and_4_ru_and_en`:**
   - Кодирование/декодирование `GhostCodec` (`DC1-...`, ровно **32 символа**) для двух билдов Stage 5B на новых индексах `3` (`head_miner` + `torso_berserker` + `legs_spring_boots`, `Гримнир Буян`) и `4` (`head_crown` + `torso_skald` + `legs_kilt`, `Ульфрик Трубач`).
   - Превью в `%GhostChallengeOverlay` (сырой код и `?ghost=` URL) с 4-слойным `DwarfView`, полный призрачный бой без создания `career_save.json`, проверка перевода новых имён/прозвищ/частей/активок/пассивов в RU и EN (`Ghost: Grimnir the Bruiser`, `Ghost: Ulfrik Hornblower`) и отображение цены `8 HP` на `BirthScreen` — **0 сырых ключей**.

### 2.2. Итоговая сводка автотестов (`24 suites / 165 tests / 44 159 assertions`)

| Область | Тестов | Статус |
|---|---:|---|
| `tests/integration/test_stage5b_expansion_flow.gd` *(новый)* | 4 | **PASS** |
| `tests/unit/combat/test_stage5b_combat.gd` *(матрица 9×9, 4 фикстуры, 4 пассива)* | 7 | **PASS** |
| `tests/integration/test_l10n_flow.gd` *(все 370 ключей RU/EN + плейсхолдеры)* | 4 | **PASS** |
| `tests/integration/test_stage2_variation_flow.gd` *(append-only каталог + 125 профилей)* | 6 | **PASS** |
| `tests/integration/test_stage5a_ghost_duel_flow.gd` + `tests/unit/ghost/test_ghost_codec.gd` | 13 | **PASS** |
| `tests/unit/application/test_audio_sfx_manager.gd` *(12 SFX + анти-каша 9×9)* + `test_l10n.gd` | 11 | **PASS** |
| Регрессия Этапов 1–4 (`Core Lab`, `Career`, `PvE MVP`, `AI`, `Combat`, `Persistence`) | 120 | **PASS** |

---

## 3. Вес ассетов и контента для Web-деплоя (GitHub Pages)

| Категория | Объём | Примечание |
|---|---:|---|
| `assets/` (всего, включая 20 PNG частей, фон арены, UI, `.import`) | **1 772 607 B** (`1.691 MB`) | 20 PNG в `assets/dwarves/parts/` = `1 077 497 B` (`1 052.2 KB`) |
| `content/` (все `.tres`, `strings.csv`, `.translation`) | **94 392 B** (`0.090 MB`) | 0 внешних аудиофайлов (все 12 SFX процедурные в RAM) |
| **Итого `assets/ + content/`** | **1 866 999 B (`1.781 MB`)** | Прирост всего `+0.476 MB` относительно Stage 4 (`1.305 MB`), уверенно в Web-бюджете |

---

## 4. Сводка симулятора `5×5×5` (`12 500` дуэлей)

- **Симметрия сторон:** `SideA = 46.54%`, `SideB = 47.48%`, `Draw = 5.98%` (разница `< 1%`).
- **Длительность боя:** `AvgR = 8.44`, `Med = 9`, `P90 = 10`, `Lim = 0.0%` (ни одна дуэль не упёрлась в потолок 15 раундов).
- **Разброс по частям:** Головы `43.62%–50.60%`, Торсы `41.00%–51.42%` (`headbutt 51.42%`, `ancestral_roast 46.96%`), Ноги `43.88%–50.68%` (`legs_kilt 50.68%`, `legs_spring_boots 46.02%`). Все 125 сборок завершают бои без ошибок и без доминирующих поломок.

---

## 5. Баги

- Блокирующих / критических / средних багов не обнаружено.
