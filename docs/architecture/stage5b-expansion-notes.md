# Заметки совместимости расширения контента `3×3×3 → 5×5×5` (`stage5b-expansion-notes.md`)

**Версия:** `1.0`  
**Дата:** 2026-12-23  
**Владелец:** `architect`  
**Потребители:** `gdd`, `gameplay`, `art`, `ui`, `tester`  
**Цель:** зафиксировать инварианты обратной совместимости при расширении каталога с `3×3×3 = 27` до **`5×5×5 = 125` комбинаций** (+2 Головы, +2 Торса с 2 новыми активками, +2 Ноги; итого +4 новых пассива и +2 новые активки), чтобы **100% старых сохранений `user://career_save.json` (`schema_version = 1`) и 100% старых кодов призраков `DC1-...`** продолжали работать без миграции и без сброса прогресса.

---

## 1. Главный инвариант — строго Append-Only (индексы `0..2` неприкосновенны!)

| Компонент | Что сохраняется неизменным | Как добавлять 2 новые части в каждый слот |
|---|---|---|
| `GhostCodec.HEAD_PART_IDS` | `[0] head_bucket`, `[1] head_bard`, `[2] head_horned` | Дописывать строго в конец: `[3]`, `[4]` |
| `GhostCodec.TORSO_PART_IDS` | `[0] torso_blacksmith`, `[1] torso_brewer`, `[2] torso_bouncer` | Дописывать строго в конец: `[3]`, `[4]` |
| `GhostCodec.LEGS_PART_IDS` | `[0] legs_iron_boots`, `[1] legs_slippers`, `[2] legs_pegleg` | Дописывать строго в конец: `[3]`, `[4]` |
| `GhostCodec.EPITHETS` | `[0] ""`, `[1..18]` существующие 18 прозвищ | Дописывать строго в конец: `[19..30]` (по 2 на каждую из 6 новых частей) |
| `content/parts/dwarf_part_catalog.tres` | Первые 3 элемента в `heads`, `torsos`, `legs` и их `part_id` | Дописывать 2 новые `.tres` части в конец каждого массива |

---

## 2. Аудит совместимости подсистем

### 2.1. `GhostCodec` (`src/domain/ghost/ghost_codec.gd`) — **100% совместимо с `DC1-` (`schema_version = 1`)**
- В бинарном формате `DC1-` (21 байт → 32 символа Base64URL + CRC-16) поля `head_idx`, `torso_idx`, `legs_idx` и `epithet_idx` имеют тип `uint8` (`0..254`).
- При дописывании новых частей на индексы `3, 4` и новых прозвищ на `19..30`:
  - **Формат `DC1-` и `schema_version = 1` не меняются** — длина кода остаётся ровно **32 символа**.
  - **Все старые коды `DC1-...`** от Этапа 5A декодируются в те же части, имена и честные `0 BP` статы без единой правки.
  - Античит-проверка `challenge.build_dwarf_profile(catalog, config)` автоматически валидирует и собирает новые части `3..4` локально из `DwarfPartCatalog`.
- **Запрещено:** менять порядок существующих элементов `0..2` в `HEAD_PART_IDS`/`TORSO_PART_IDS`/`LEGS_PART_IDS` и `0..18` в `EPITHETS` или переименовывать существующие `part_id`.

### 2.2. `CareerSaveStore` (`src/persistence/career_save_store.gd`) и модели карьеры — **100% совместимо (`schema_version = 1`)**
- `user://career_save.json` хранит строковые идентификаторы `part_id` (`"head_bucket"`, `"torso_blacksmith"`, …), а **не** числовые индексы массивов.
- При загрузке `DynastyState.from_dict()` ищет каждую часть через `catalog.find_part(part_id)` и пересобирает статы/активки/пассивы из актуального каталога.
- Пока все 9 прежних `part_id` остаются в `dwarf_part_catalog.tres`, старые династии (активный герой + весь Зал предков) загружаются без миграции и без `.corrupt.json` бэкапов.
- Новые 6 частей автоматически поддерживаются в наследовании `DEC-007` (выбор 1 из 3 частей предка, а для 2 свежих слотов генератор выбирает уже из 4 новых вариантов вместо 2 — визуальное разнообразие потомков заметно растёт).

### 2.3. `DwarfPartCatalog` и `DwarfGenerator` (`src/domain/generation/`) — **готовы из коробки**
- `DwarfPartCatalog.heads / torsos / legs` — динамические `Array[DwarfPartDefinition]`; `is_complete()` проверяет валидность каждой части независимо от длины массива.
- `DwarfGenerator.generate(...)`, `generate_successor(...)` и `generate_all_combinations(...)` не зашивают число `3` и автоматически работают с `5×5×5 = 125` комбинациями.
- **Важно для регрессии (`gameplay`):** метод `DwarfPartCatalog.create_default_stage2_catalog()` используется в существующих юнит-тестах Этапа 2 (`test_dwarf_generator.gd` проверяет ровно 27 сборок). Его **не менять** — для тестов `5×5×5` завести отдельный фабричный метод (например, `create_default_5x5x5_catalog()`) либо загружать реальный `res://content/parts/dwarf_part_catalog.tres`.
- **Инварианты `DEC-002` / `DEC-006`:** все 6 новых частей строго соблюдают горизонтальный бюджет **`0 BP`**, тему тавернской рукопашки + подручного реквизита и **4-слойный риг** (`Legs`, `Torso`, `Head`, `FrontArm`, `512×512`, стиль A, `0.00` fringe).

### 2.4. Боевое ядро и ИИ (`src/domain/combat/`, `src/ai/`, `gameplay`)
1. **Явная матрица взаимодействий (`GDD §5.3`):** 2 новые активки Торса расширяют множество действий с `7` до `9` (`3` базовых + `5` активок + `pass` → **`9×9 = 81` парных комбинаций**). Никаких «универсальных приоритетов по умолчанию» — каждое новое действие обязано иметь явное правило против всех 8 остальных (включая `throwing_axe`, `ale_gulp`, `stone_stance` и вторую новую активку) + тест зеркальной симметрии всех 81 пар.
2. **Регистрация в коде и конфиге:**
   - `CombatActions`: добавить 2 константы, обновить `SELECTABLE_ABILITIES` и `is_ability_action()`.
   - `CombatPassives`: добавить 4 константы в `ALL_PASSIVES`.
   - `BalanceConfig`: добавить параметры 2 активок и 4 пассивов (`get_ability_definition()`, `get_passive_value()`), зарегистрировать 2 новых `AbilityDefinition` `.tres` в `content/balance/variation_balance.tres`.
   - `DuelEvent`: добавить коды `REASON_*` для новых эффектов (для чистого лога, SFX и UI).
3. **ИИ (`ProfileBotStrategy` и `GhostBotStrategy`):** добавить ветки в `_compute_ability_weight(...)` для 2 новых активок, чтобы боты и призраки применяли их осмысленно и не тратили впустую.
4. **Калибровка симулятором:** прогнать `tools/simulate/run_simulation.gd` по всем **125 сборкам × 3 профиля ботов** — проверить отсутствие доминирующей сборки, здоровый разброс винрейтов и длительность боя 5–9 раундов.

### 2.5. Локализация (`L10n` + `content/l10n/strings.csv`), звук (`AudioSfxManager`) и UI
- **Уже работают автоматически по ID:** `L10n.part_name()`, `part_desc()`, `ability_name()`, `ability_desc()`, `passive_name()`, `passive_desc()` строят ключи динамически (`PART_<ID>_NAME`, `ABILITY_<ID>_NAME`, `PASSIVE_<ID>_NAME`).
- **Что нужно дописать точечно (при внедрении 5B):**
  - `gdd` (`content/l10n/strings.csv`): дописать RU/EN ключи для 6 частей (`PART_*_NAME/_DESC`), 2 активок (`ABILITY_*_NAME/_SHORT/_DESC`, `UI_CALLOUT_*`), 4 пассивов (`PASSIVE_*_NAME/_DESC/_SHORT`), 12 прозвищ (`NAME_EPITHET_*`) и строк боевого лога/подсказок (`UI_DUEL_LOG_*`, `UI_DUEL_NOTE_*`), прогнать `--import`.
  - `architect`:
    - `src/application/l10n.gd`: добавить 12 новых прозвищ в `EPITHET_KEYS` (синхронно с `GhostCodec.EPITHETS[19..30]`), 2 активки в `ability_name_by_id`/`ability_short_name`/`ability_desc_by_id`/`action_name`/`action_callout`, 4 пассива в `passive_short`.
    - `src/application/audio_sfx_manager.gd`: добавить `DuelEvent` причины 2 новых активок в Tier 1 `resolve_round_sfx_id()` (с использованием существующих или +2 процедурных PCM SFX, `0 КБ` внешних файлов).
  - `ui`:
    - `ActionIcon` / `DwarfView` / `DuelScreen`: добавить векторные иконки, цвета 4-й кнопки, выкрики, баннеры и анимации для 2 новых активок (количество кнопок в бою остаётся строго `4`, риг остаётся `4`-слойным).
- **`Main` и `export_presets.cfg`:** изменений **не требуют** — `export_filter="all_resources"` автоматически упакует все 8 новых спрайтов (`2` head + `2×2` torso/front_arm + `2` legs) и 8 новых `.tres` файлов в Web/APK `.pck`.

---

## 3. Рекомендуемый порядок внедрения `5×5×5`

1. **Дизайн (`gdd`):** спецификация 6 новых частей (`0 BP`), 2 активок (`9×9` матрица), 4 пассивов, 12 прозвищ и визуальных брифов для `art` (`docs/gdd/stage5b-parts-expansion.md`).
2. **Арт (`art`) + Контент (`gdd`) + Ядро (`gameplay`):** параллельно — 8 спрайтов `512×512` (стиль A, `0.00` fringe), 8 `.tres` + обновление `dwarf_part_catalog.tres` и `strings.csv`, расширение `CombatResolver` (`9×9`), `GhostCodec` (`[3..4]`, `[19..30]`), ботов и симулятора.
3. **Платформа (`architect`) + Презентация (`ui`):** точечные апдейты `L10n` + `AudioSfxManager`, иконки/анимации/цвета 2 активок в `DuelScreen` / `DwarfView` / `ActionIcon`.
4. **Верификация (`tester`):** проверка совместимости старых `DC1-` кодов и старых сохранений v1, прогон всех `125` комбинаций (загрузка спрайтов, L10n RU/EN, симулятор, полный набор автотестов).
