# Архитектурный контракт Этапа 2 (`Variation`, `v0.3-variation`)

**Статус:** рабочий архитектурный контракт Этапа 2 (развитие [core-lab-contract.md](core-lab-contract.md))  
**Дата:** 2026-12-22  
**Версия правил:** `0.3-variation`  
**Источники правды:**
- `docs/gdd/stage2-parts-catalog.md` — игровые данные (`3×3×3 = 27` сборок, 3 активки, 6 пассивов, матрица `7×7`, 3 бота, 96 имён, 12 спрайтов);
- `docs/DECISIONS.md` (`DEC-001`–`DEC-006`);
- `docs/art/pipeline.md` (манекен `512×512`, 4 слоя `Legs`/`Torso`/`Head`/`FrontArm`, суставы);
- `docs/architecture/core-lab-contract.md` (базовый контракт Core Lab `0.2-core-lab`).

> **Цель документа:** зафиксировать точные классы ресурсов, модели, сигнатуры методов, коды событий и границы слоёв Этапа 2 так, чтобы `gameplay`, `gdd`, `art`, `architect`, `ui` и `tester` могли работать параллельно без конфликтов, без дублирования правил и с полной совместимостью с Web (HTML5) и Android (APK).

---

## 1. Границы слоёв, Web/APK-инварианты и миграция `0.2-core-lab` → `0.3-variation`

### 1.1. Границы слоёв (расширение Core Lab)

```text
Presentation (src/presentation/, ui) ◄─── Assets 512x512 (assets/dwarves/parts/, art)
        │ команды / сигналы
        ▼
Application (src/application/ + src/main.gd, architect) ──► AI (src/ai/, gameplay)
        │ вызывает чистый resolver & generator                   │ читает публичный DuelState
        ▼                                                        ▼
Domain (src/domain/combat/ + src/domain/generation/, gameplay) ◄─┘
        ▲
        │ read-only .tres ресурсы (без DirAccess в runtime!)
Content (content/balance/, content/abilities/, content/parts/, content/bots/, gdd)
```

Жёсткие инварианты (дополнение к `core-lab-contract.md` §1):
1. **Ноль `DirAccess` в runtime (`DEC-004`):** ни `Domain`, ни `Application`, ни `Presentation` не сканируют каталоги `res://content/` или `res://assets/` через `DirAccess` (в экспортированном `.pck` на Web/APK файлы мапятся через `.remap`/`.import`). Все части, активки и профили ботов регистрируются **явными массивами ссылок в `.tres`** (`DwarfPartCatalog`, `BalanceConfig.abilities`, список `BOT_PROFILE_PATHS` в `Main`).
2. **Чистота `src/domain/`:** в `src/domain/combat/` и `src/domain/generation/` запрещены `Node`, `SceneTree`, `Timer`, `Input`, `ResourceLoader`, `DirAccess`, `FileAccess`, глобальный `rand*` и `Time`/`OS`. Все генераторы принимают `RandomNumberGenerator` или `generation_seed: int` явно.
3. **Read-only контент:** все `.tres` ресурсы (`BalanceConfig`, `AbilityDefinition`, `DwarfPartDefinition`, `DwarfPartCatalog`, `BotProfile`) никогда не мутируются во время боя. Изменяемые поля боя (`hp`, `stamina`, `ability_charges`, `next_available_round`) живут строго в `CombatantState`.
4. **Единый источник правил и доступности:** `CombatResolver` — единственное место, где считаются матрица `7×7`, 6 пассивов, заряды, КД и доступность 4-й кнопки. `Presentation` получает готовую причину недоступности активки через `DuelController`.
5. **Единый источник чисел:**
   - стат-дельты, прозвища, ссылки на активку/пассив и пути спрайтов → `content/parts/*/*.tres` (`DwarfPartDefinition`);
   - числа 3 активок (цена SP, заряды, КД, урон/лечение/SP) → `content/abilities/*.tres` (`AbilityDefinition`), подключённые в `DwarfPartDefinition.ability` и `BalanceConfig.abilities` (с дефолтным fallback в `BalanceConfig` для юнит-тестов без `.tres`);
   - числа 6 пассивов и общие параметры боя → `content/balance/variation_balance.tres` (`BalanceConfig`);
   - веса 3 ботов → `content/bots/*.tres` (`BotProfile`).

### 1.2. Безопасная миграция `0.2-core-lab` → `0.3-variation` (ноль сломанных тестов между коммитами)

1. **`content/balance/core_lab_balance.tres` (`ruleset_version = "0.2-core-lab"`) и дефолт `BalanceConfig.ruleset_version = "0.2-core-lab"` сохраняются**, чтобы существующие юнит-тесты Core Lab (`test_combat_resolver.gd`, `test_duel_controller.gd`) оставались зелёными без переписывания старых фикстур.
2. **`CombatResolver.create_fixed_fighter(...)`** продолжает создавать фиксированного бойца без активки (`ability_id = &""`, `ability_charges = 0`, `passive_ids = []`, `profile = null`).
3. **`gdd` создаёт отдельный `content/balance/variation_balance.tres`** с `ruleset_version = "0.3-variation"` и подключёнными `abilities` (`throwing_axe.tres`, `ale_gulp.tres`, `stone_stance.tres`).
4. **`Main` (`src/main.gd`) автоматически выбирает режим:**
   - если `res://content/parts/dwarf_part_catalog.tres` существует и валиден (`catalog.is_complete()`), `Main` запускается в режиме **Variation (`v0.3-variation`)** с `variation_balance.tres` (генерация игрока и оппонента `3×3×3`, 3 профиля ботов, 4-я кнопка);
   - пока `dwarf_part_catalog.tres` не создан, `Main` безопасно работает в режиме **Core Lab (`v0.2-core-lab`)**.
   - Кроме того, у `Main` остаётся метод `start_fixed_duel(...)` для регрессионных тестов Core Lab; `tester` добавляет полный Stage 2 интеграционный набор `tests/integration/test_stage2_variation_flow.gd`.

---

## 2. Модели ресурсов и генерации (`src/domain/generation/` и `src/domain/combat/`)

Владелец кода: **`gameplay`**. Владелец `.tres` данных в `content/`: **`gdd`**.

### 2.1. Константы слотов и пассивов

**`src/domain/generation/dwarf_slots.gd`** (`class_name DwarfSlots`, `extends RefCounted`):
```gdscript
const HEAD: StringName = &"head"
const TORSO: StringName = &"torso"
const LEGS: StringName = &"legs"
const ALL_SLOTS: Array[StringName] = [HEAD, TORSO, LEGS]

static func is_valid_slot(slot: StringName) -> bool
```

**`src/domain/combat/combat_passives.gd`** (`class_name CombatPassives`, `extends RefCounted`):
```gdscript
const THICK_SKULL: StringName = &"thick_skull"           # head_bucket: -2 входящий мент. урон (min 1) до Ярости
const HECKLER_MOMENTUM: StringName = &"heckler_momentum" # head_bard: +5 SP за чистый taunt_hit (выжившему)
const RAM_CLASH: StringName = &"ram_clash"               # head_horned: +3 физ. урона в strike_clash до Ярости
const IRON_STANCE: StringName = &"iron_stance"           # legs_iron_boots: +2 урона контратаки Защиты до Ярости
const SECOND_WIND: StringName = &"second_wind"           # legs_slippers: +10 starting_stamina в начале дуэли
const STEADY_PEG: StringName = &"steady_peg"             # legs_pegleg: +4 SP сверх бонуса блока (выжившему)

const ALL_PASSIVES: Array[StringName] = [
	THICK_SKULL, HECKLER_MOMENTUM, RAM_CLASH,
	IRON_STANCE, SECOND_WIND, STEADY_PEG,
]
```

### 2.2. `AbilityDefinition` (`src/domain/combat/ability_definition.gd`, `extends Resource`)

Хранится в `content/abilities/throwing_axe.tres`, `content/abilities/ale_gulp.tres`, `content/abilities/stone_stance.tres`.

| Поле (`@export`) | Тип | `throwing_axe` | `ale_gulp` | `stone_stance` | Назначение |
|---|---|---:|---:|---:|---|
| `ability_id` | `StringName` | `&"throwing_axe"` | `&"ale_gulp"` | `&"stone_stance"` | Стабильный ID (совпадает с `CombatActions.*`) |
| `display_name` | `String` | `"Метательный топор"` | `"Глоток эля"` | `"Каменная стойка"` | Название на 4-й кнопке и в HUD |
| `short_description` | `String` | `"12 урона, пробивает блок"` | `"+8 HP, +25 SP, игнор насм."` | `"Блок всего +10 SP"` | Короткий текст на кнопке/подсказке |
| `stamina_cost` | `int` | `10` | `0` | `0` | Цена в SP (проверяется на начало раунда) |
| `max_charges` | `int` | `1` | `2` | `1` | Число зарядов на дуэль |
| `cooldown_rounds` | `int` | `0` | `2` | `0` | Полных раундов запрета (`next = R + cd + 1`) |
| `damage` | `int` | `12` | `0` | `0` | Базовый физ. урон (до Ярости) |
| `heal_hp` | `int` | `0` | `8` | `0` | Лечение HP при успехе (Ярость не влияет) |
| `restore_stamina` | `int` | `0` | `25` | `0` | Доп. SP при успехе (поверх базового регена) |

### 2.3. `DwarfPartDefinition` (`src/domain/generation/dwarf_part_definition.gd`, `extends Resource`)

Хранится в 9 `.tres` файлах: `content/parts/{head,torso,legs}/<part_id>.tres`.

| Поле (`@export`) | Тип | Назначение |
|---|---|---|
| `part_id` | `StringName` | Стабильный ID (`&"torso_blacksmith"`, `&"head_bucket"`, `&"legs_pegleg"` и т. д.) |
| `slot` | `StringName` | `&"head"`, `&"torso"` или `&"legs"` (`DwarfSlots`) |
| `display_name` | `String` | Русское название части («Кузнец-костолом», «Ведро на голове»…) |
| `nicknames` | `PackedStringArray` | 2 прозвища на часть (по `stage2-parts-catalog.md` §7) |
| `description` | `String` | Краткое описание части для карточки героя |
| `hp_delta` | `int` | Сдвиг `max_hp` (целое) |
| `strength_delta` | `int` | Сдвиг `strength` (целое) |
| `charisma_delta` | `int` | Сдвиг `charisma` (целое) |
| `stamina_delta` | `int` | Сдвиг `max_stamina` (целое) |
| `ability` | `AbilityDefinition` | Прямая ссылка на `.tres` активки (только для `slot == &"torso"`, иначе `null`) |
| `passive_id` | `StringName` | ID пассива (только для `head`/`legs`, иначе `&""`) |
| `passive_name` | `String` | Русское название пассива для бейджа в HUD |
| `passive_description` | `String` | Краткое описание эффекта пассива для подсказки |
| `sprite_path` | `String` | Путь к PNG `512×512`: `head.png` / `legs.png` / `*_torso.png` (точные пути §8.4 каталога) |
| `front_arm_sprite_path` | `String` | Путь к PNG `512×512` `*_front_arm.png` (только для `torso`, иначе `""`) |
| `sprite_texture` | `Texture2D` | Опциональная прямая ссылка на текстуру (заполняется после сдачи `art` для гарантированного включения в `.pck` на Web/APK) |
| `front_arm_texture` | `Texture2D` | Опциональная прямая ссылка на `front_arm` (только для `torso`) |

Обязательные хелперы `DwarfPartDefinition`:
```gdscript
func get_ability_id() -> StringName # ability.ability_id if ability != null else &""
func is_valid() -> bool # part_id != &"", DwarfSlots.is_valid_slot(slot), torso имеет ability, head/legs не имеют ability
```

> **Почему и `sprite_path`, и опциональная `sprite_texture`?** Пока `art` дорисовывает 12 PNG, `gdd` и `gameplay` могут спокойно создать и протестировать все `.tres` со строками `sprite_path` без ошибок `--import` на отсутствующих `ExtResource` и без загрузки GPU-текстур в headless-симуляторе. После сдачи 12 PNG (или сразу через `ResourceLoader.exists(sprite_path)`) `DwarfView` подхватывает реальные спрайты; при финальной упаковке под Web/APK ссылки `sprite_texture` в `.tres` гарантируют включение всех PNG в `.pck` при любом режиме экспорта.

### 2.4. `DwarfPartCatalog` (`src/domain/generation/dwarf_part_catalog.gd`, `extends Resource`)

Единый явный реестр частей Этапа 2 (**без `DirAccess`**), файл: `res://content/parts/dwarf_part_catalog.tres`.

```gdscript
class_name DwarfPartCatalog
extends Resource

@export var heads: Array[DwarfPartDefinition] = []
@export var torsos: Array[DwarfPartDefinition] = []
@export var legs: Array[DwarfPartDefinition] = []
@export var base_names: PackedStringArray = PackedStringArray([
	"Торвальд", "Брин", "Гримнир", "Дургин",
	"Хальвор", "Борин", "Снорри", "Ульфрик",
	"Рагнар", "Кнуд", "Фрости", "Бруни",
	"Трод", "Харальд", "Скильд", "Гуннар",
])

func get_parts_for_slot(slot: StringName) -> Array[DwarfPartDefinition]
func find_part(part_id: StringName) -> DwarfPartDefinition
func is_complete() -> bool # not heads.is_empty() and not torsos.is_empty() and not legs.is_empty()
```

### 2.5. `DwarfProfile` (`src/domain/generation/dwarf_profile.gd`, `extends RefCounted`)

Иммутабельный снимок собранного дварфа (read-only для `Application` и `Presentation`; в Этапе 3 расширится полями `inherited_slot` / `inherited_part_id` по `DEC-003`).

| Поле | Тип | Назначение |
|---|---|---|
| `dwarf_id` | `String` | Уникальный ID героя |
| `display_name` | `String` | `"<Имя> <Прозвище>"` |
| `head` | `DwarfPartDefinition` | Выбранная часть `head` |
| `torso` | `DwarfPartDefinition` | Выбранная часть `torso` |
| `legs` | `DwarfPartDefinition` | Выбранная часть `legs` |
| `stats` | `DwarfStats` | Итоговые `max_hp`, `strength`, `max_stamina`, `charisma` |
| `ability` | `AbilityDefinition` | Активная способность из `torso.ability` (`null`, если нет) |
| `ability_id` | `StringName` | Стабильный ID активки (`&""`, если нет) |
| `passive_ids` | `Array[StringName]` | Упорядоченный список `[head.passive_id, legs.passive_id]` (без `&""`) |
| `generation_seed` | `int` | Seed генерации (для воспроизводимости и логов) |
| `ruleset_version` | `String` | Версия правил из `BalanceConfig` |

Обязательные методы `DwarfProfile`:
```gdscript
func get_part_for_slot(slot: StringName) -> DwarfPartDefinition
func has_passive(passive_id: StringName) -> bool
func get_passive_parts() -> Array[DwarfPartDefinition] # части с непустым passive_id (для бейджей в HUD)
func clone() -> DwarfProfile
```

### 2.6. `DwarfGenerator` (`src/domain/generation/dwarf_generator.gd`, `extends RefCounted`)

Чистый детерминированный генератор (никакого глобального RNG, одинаковые `(catalog, config, seed)` всегда дают побитово одинаковый `DwarfProfile`):

```gdscript
class_name DwarfGenerator
extends RefCounted

static func generate(
	catalog: DwarfPartCatalog,
	config: BalanceConfig,
	generation_seed: int,
	dwarf_id: String = ""
) -> DwarfProfile

static func build_profile(
	head: DwarfPartDefinition,
	torso: DwarfPartDefinition,
	legs: DwarfPartDefinition,
	config: BalanceConfig,
	display_name: String,
	generation_seed: int = 0,
	dwarf_id: String = ""
) -> DwarfProfile

static func generate_name(
	head: DwarfPartDefinition,
	torso: DwarfPartDefinition,
	legs: DwarfPartDefinition,
	catalog: DwarfPartCatalog,
	rng: RandomNumberGenerator
) -> String

static func generate_all_combinations(
	catalog: DwarfPartCatalog,
	config: BalanceConfig
) -> Array[DwarfProfile]
```

Фиксированный порядок выборок `rng` в `generate(...)` (для воспроизводимости между тестами и симулятором):
1. `head = catalog.heads[rng.randi_range(0, catalog.heads.size() - 1)]`
2. `torso = catalog.torsos[rng.randi_range(0, catalog.torsos.size() - 1)]`
3. `legs = catalog.legs[rng.randi_range(0, catalog.legs.size() - 1)]`
4. `base_name = catalog.base_names[rng.randi_range(0, catalog.base_names.size() - 1)]`
5. `nick_slot_idx = rng.randi_range(0, 2)` (`0 = torso`, `1 = head`, `2 = legs`)
6. `nickname = chosen_part.nicknames[rng.randi_range(0, chosen_part.nicknames.size() - 1)]`
7. `display_name = "%s %s" % [base_name, nickname]` (если `nicknames` пуст — только `base_name`).

Формулы статов в `build_profile(...)` (строго по `stage2-parts-catalog.md` §1.1):
- `max_hp = maxi(1, cfg.fixed_max_hp + head.hp_delta + torso.hp_delta + legs.hp_delta)`
- `strength = maxi(1, cfg.fixed_strength + head.strength_delta + torso.strength_delta + legs.strength_delta)`
- `charisma = maxi(1, cfg.fixed_charisma + head.charisma_delta + torso.charisma_delta + legs.charisma_delta)`
- `max_stamina = maxi(0, cfg.fixed_max_stamina + head.stamina_delta + torso.stamina_delta + legs.stamina_delta)`

*(Задел на Этап 3 `DEC-003`: `build_profile(...)` позволяет карьерному сервису зафиксировать 1 унаследованную часть предка и случайно сгенерировать 2 оставшихся слота без переписывания генератора.)*

---

## 3. Расширение боевого домена (`src/domain/combat/`, владелец — `gameplay`)

### 3.1. `CombatActions` (`src/domain/combat/combat_actions.gd`)

```gdscript
const STRIKE: StringName = &"strike"
const GUARD: StringName = &"guard"
const TAUNT: StringName = &"taunt"
const PASS: StringName = &"pass"

const THROWING_AXE: StringName = &"throwing_axe"
const ALE_GULP: StringName = &"ale_gulp"
const STONE_STANCE: StringName = &"stone_stance"

const SELECTABLE_BASE: Array[StringName] = [STRIKE, GUARD, TAUNT]
const SELECTABLE_ABILITIES: Array[StringName] = [THROWING_AXE, ALE_GULP, STONE_STANCE]

static func is_base_action(action_id: StringName) -> bool
static func is_ability_action(action_id: StringName) -> bool
static func is_selectable(action_id: StringName) -> bool          # base or ability
static func is_valid_command_action(action_id: StringName) -> bool # selectable or PASS
```

### 3.2. `BalanceConfig` (`src/domain/combat/balance_config.gd`)

Все существующие поля `0.2-core-lab` сохраняются без изменений. Добавляются:

```gdscript
@export_group("Stage 2 Abilities")
@export var abilities: Array[AbilityDefinition] = []
@export var throwing_axe_cost: int = 10
@export var throwing_axe_damage: int = 12
@export var throwing_axe_charges: int = 1
@export var throwing_axe_cooldown: int = 0
@export var ale_gulp_cost: int = 0
@export var ale_gulp_heal_hp: int = 8
@export var ale_gulp_restore_sp: int = 25
@export var ale_gulp_charges: int = 2
@export var ale_gulp_cooldown: int = 2
@export var stone_stance_cost: int = 0
@export var stone_stance_charges: int = 1
@export var stone_stance_cooldown: int = 0

@export_group("Stage 2 Passives")
@export var passive_thick_skull_reduction: int = 2
@export var passive_heckler_sp_bonus: int = 5
@export var passive_ram_clash_bonus: int = 3
@export var passive_iron_stance_bonus: int = 2
@export var passive_second_wind_sp_bonus: int = 10
@export var passive_steady_peg_sp_bonus: int = 4

func get_ability_definition(ability_id: StringName) -> AbilityDefinition
func get_passive_value(passive_id: StringName) -> int
```

Правило приоритета `get_ability_definition(ability_id)`:
1. Ищет ресурс с `def.ability_id == ability_id` в `abilities` (приоритет `.tres` от `gdd`).
2. Если не найден — собирает и возвращает `AbilityDefinition` из fallback-полей `BalanceConfig` для `throwing_axe` / `ale_gulp` / `stone_stance`, либо `null` для неизвестного ID.

### 3.3. `CombatantState` (`src/domain/combat/combatant_state.gd`)

Обратно совместимое расширение существующего конструктора (новые аргументы имеют дефолты):

| Поле | Тип | Дефолт | Назначение |
|---|---|---|---|
| `actor_id` | `StringName` | `&""` | ID бойца (`&"player"` / `&"opponent"`) |
| `display_name` | `String` | `""` | Отображаемое имя |
| `stats` | `DwarfStats` | `DwarfStats.new()` | Базовые статы (не меняются в бою) |
| `hp` | `int` | `0` | Текущее здоровье `[0, stats.max_hp]` |
| `stamina` | `int` | `0` | Текущий SP `[0, stats.max_stamina]` |
| `ability_id` | `StringName` | `&""` | ID активки бойца (`&""` в Core Lab) |
| `ability_max_charges` | `int` | `0` | Макс. зарядов на дуэль (для HUD `1/1`, `2/2`) |
| `ability_charges` | `int` | `0` | Текущие оставшиеся заряды |
| `next_available_round` | `int` | `1` | Номер раунда, с которого активка снова доступна (`1` = нет КД) |
| `passive_ids` | `Array[StringName]` | `[]` | Активные пассивы бойца (копируется в `clone()`) |
| `profile` | `DwarfProfile` | `null` | Read-only профиль частей для UI (`clone()` делает глубокую копию) |

Обязательные методы:
```gdscript
func is_alive() -> bool
func has_ability() -> bool # ability_id != &""
func has_passive(passive_id: StringName) -> bool
func get_cooldown_remaining(current_round: int) -> int # maxi(0, next_available_round - current_round)
func clone() -> CombatantState
```

> В `v0.3-variation` все эффекты активок и пассивов разрешаются в рамках текущего раунда либо через `ability_charges` / `next_available_round` / стартовый `stamina`. Дополнительных временных бафф-флагов в `CombatantState` не требуется.

### 3.4. `RoundResult` и новые коды ошибок валидации

К существующим `ERR_*` в `src/domain/combat/round_result.gd` добавляются:
- `const ERR_ABILITY_NOT_OWNED: StringName = &"ability_not_owned"`
- `const ERR_NO_ABILITY_CHARGES: StringName = &"no_ability_charges"`
- `const ERR_ABILITY_ON_COOLDOWN: StringName = &"ability_on_cooldown"`

### 3.5. `DuelEvent` (`src/domain/combat/duel_event.gd`) — полный контракт событий Этапа 2

Все события строго машиночитаемы (`ui` никогда не парсит локализованный текст):

**Новые `type`:**
- `TYPE_HP_RESTORED: StringName = &"hp_restored"` (`actor_id = лечащийся`, `target_id = лечащийся`, `value = фактически восстановленные HP > 0`, `damage_type = DAMAGE_NONE`, `reason = REASON_ALE_GULP_HEAL`)
- `TYPE_ABILITY_USED: StringName = &"ability_used"` (`actor_id = применивший`, `target_id = &""`, `value = оставшиеся заряды после списания`, `damage_type = DAMAGE_NONE`, `reason = ability_id`)

**Новые `reason`:**

| Группа | Константа (`StringName`) | `DuelEvent.type` | `actor_id` / `target_id` / `value` / `damage_type` |
|---|---|---|---|
| `throwing_axe` | `REASON_THROWING_AXE_HIT = &"throwing_axe_hit"` | `TYPE_DAMAGE_DEALT` | атакующий / цель / урон / `DAMAGE_PHYSICAL` |
| `throwing_axe` | `REASON_THROWING_AXE_PIERCES_GUARD = &"throwing_axe_pierces_guard"` | `TYPE_DAMAGE_DEALT` | атакующий / защитник / урон / `DAMAGE_PHYSICAL` |
| `throwing_axe` | `REASON_THROWING_AXE_INTERRUPTS_TAUNT = &"throwing_axe_interrupts_taunt"` | `TYPE_ACTION_INTERRUPTED` + `TYPE_DAMAGE_DEALT` | атакующий / цель / `0` (interrupted), урон (damage) / `DAMAGE_PHYSICAL` |
| `throwing_axe` | `REASON_THROWING_AXE_INTERRUPTS_ALE = &"throwing_axe_interrupts_ale"` | `TYPE_ACTION_INTERRUPTED` + `TYPE_DAMAGE_DEALT` | атакующий / пьющий / `0` (interrupted), урон (damage) / `DAMAGE_PHYSICAL` |
| `throwing_axe` | `REASON_THROWING_AXE_CLASH = &"throwing_axe_clash"` | `TYPE_DAMAGE_DEALT` | атакующий / цель / урон / `DAMAGE_PHYSICAL` |
| `throwing_axe` | `REASON_STRIKE_INTERRUPTS_AXE = &"strike_interrupts_axe"` | `TYPE_ACTION_INTERRUPTED` + `TYPE_DAMAGE_DEALT` | бьющий / метатель / `0` (interrupted), урон (damage) / `DAMAGE_PHYSICAL` |
| `ale_gulp` | `REASON_ALE_GULP_HEAL = &"ale_gulp_heal"` | `TYPE_HP_RESTORED` | пьющий / пьющий / `restored_hp > 0` / `DAMAGE_NONE` |
| `ale_gulp` | `REASON_ALE_GULP_SP = &"ale_gulp_sp"` | `TYPE_STAMINA_RESTORED` | пьющий / пьющий / `restored_sp > 0` / `DAMAGE_NONE` |
| `ale_gulp` | `REASON_ALE_IGNORES_TAUNT = &"ale_ignores_taunt"` | `TYPE_ATTACK_BLOCKED` | пьющий / насмехающийся / `0` / `DAMAGE_NONE` |
| `ale_gulp` | `REASON_STRIKE_INTERRUPTS_ALE = &"strike_interrupts_ale"` | `TYPE_ACTION_INTERRUPTED` + `TYPE_DAMAGE_DEALT` | бьющий / пьющий / `0` (interrupted), урон (damage) / `DAMAGE_PHYSICAL` |
| `stone_stance` | `REASON_STONE_STANCE_BLOCKS_STRIKE = &"stone_stance_blocks_strike"` | `TYPE_ATTACK_BLOCKED` | защитник / атакующий / `0` / `DAMAGE_NONE` |
| `stone_stance` | `REASON_STONE_STANCE_BLOCKS_TAUNT = &"stone_stance_blocks_taunt"` | `TYPE_ATTACK_BLOCKED` | защитник / насмехающийся / `0` / `DAMAGE_NONE` |
| `stone_stance` | `REASON_STONE_STANCE_BLOCKS_AXE = &"stone_stance_blocks_axe"` | `TYPE_ATTACK_BLOCKED` | защитник / метатель / `0` / `DAMAGE_NONE` |
| `stone_stance` | `REASON_STONE_STANCE_WASTED = &"stone_stance_wasted"` | `TYPE_STATUS_APPLIED` | защитник / защитник / `0` / `DAMAGE_NONE` |
| пассивы | `REASON_PASSIVE_THICK_SKULL = &"passive_thick_skull"` | `TYPE_STATUS_APPLIED` | защитник / защитник / величина снижения урона / `DAMAGE_NONE` |
| пассивы | `REASON_PASSIVE_RAM_CLASH = &"passive_ram_clash"` | `TYPE_STATUS_APPLIED` | атакующий / цель / `+3` / `DAMAGE_NONE` |
| пассивы | `REASON_PASSIVE_IRON_STANCE = &"passive_iron_stance"` | `TYPE_STATUS_APPLIED` | защитник / атакующий / `+2` / `DAMAGE_NONE` |
| пассивы | `REASON_PASSIVE_HECKLER_SP = &"passive_heckler_sp"` | `TYPE_STAMINA_RESTORED` | насмехающийся / насмехающийся / `restored_sp > 0` / `DAMAGE_NONE` |
| пассивы | `REASON_PASSIVE_STEADY_PEG = &"passive_steady_peg"` | `TYPE_STAMINA_RESTORED` | защитник / защитник / `restored_sp > 0` / `DAMAGE_NONE` |
| пассивы | `REASON_PASSIVE_SECOND_WIND = &"passive_second_wind"` | константа метаданных | применяется в `create_fighter_from_profile` |

*(Уточнение по `stone_stance` vs `strike`: эмитятся `TYPE_ATTACK_BLOCKED` с `REASON_STONE_STANCE_BLOCKS_STRIKE`, затем `TYPE_DAMAGE_DEALT` с `REASON_GUARD_COUNTER` — при наличии `iron_stance` перед ним `TYPE_STATUS_APPLIED` с `REASON_PASSIVE_IRON_STANCE` — и `TYPE_STAMINA_RESTORED` с `REASON_GUARD_BONUS` + при `steady_peg` `REASON_PASSIVE_STEADY_PEG`.)*

### 3.6. Расширение `CombatResolver` (`src/domain/combat/combat_resolver.gd`)

Новые и обновлённые статические методы:

```gdscript
static func create_fighter_from_profile(
	actor_id: StringName,
	profile: DwarfProfile,
	config: BalanceConfig
) -> CombatantState

static func get_ability_unavailable_reason(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig
) -> StringName
# Возвращает RoundResult.ERR_NONE (&""), если активка доступна;
# иначе: ERR_DUEL_FINISHED / ERR_INVALID_ACTOR / ERR_ABILITY_NOT_OWNED /
# ERR_NO_ABILITY_CHARGES / ERR_ABILITY_ON_COOLDOWN / ERR_INSUFFICIENT_STAMINA.

static func get_action_cost(action_id: StringName, config: BalanceConfig) -> int
# Возвращает цену strike/taunt/guard/pass и 3 активок (через config.get_ability_definition).

static func is_action_available(
	state: DuelState,
	actor_id: StringName,
	action_id: StringName,
	config: BalanceConfig
) -> bool
# Для активок проверяет: get_ability_unavailable_reason == ERR_NONE и fighter.ability_id == action_id.

static func get_available_actions(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig
) -> Array[StringName]
# Возвращает доступные из [strike, guard, taunt] + (если доступна) [fighter.ability_id].
```

Правила `create_fighter_from_profile(...)`:
- Берёт `stats = profile.stats.clone()`.
- Считает `start_sp = cfg.starting_stamina + (cfg.get_passive_value(CombatPassives.SECOND_WIND) if profile.has_passive(CombatPassives.SECOND_WIND) else 0)`, клампит в `[0, stats.max_stamina]`.
- Считывает `ability_def = profile.ability` (если `null` и `profile.ability_id != &""`, берёт `cfg.get_ability_definition(profile.ability_id)`).
- Выставляет `ability_id`, `ability_max_charges = ability_def.max_charges`, `ability_charges = ability_max_charges`, `next_available_round = 1`, `passive_ids = profile.passive_ids.duplicate()`, `profile = profile.clone()`.

Новые `SUMMARY_*` коды для `RoundHistoryEntry.summary_code` в матрице `7×7`:
- `SUMMARY_THROWING_AXE_PIERCE = &"throwing_axe_pierce"`
- `SUMMARY_THROWING_AXE_HIT = &"throwing_axe_hit"`
- `SUMMARY_THROWING_AXE_CLASH = &"throwing_axe_clash"`
- `SUMMARY_STRIKE_INTERRUPTS_AXE = &"strike_interrupts_axe"`
- `SUMMARY_ALE_GULP_SUCCESS = &"ale_gulp_success"`
- `SUMMARY_ALE_DOUBLE_GULP = &"ale_double_gulp"`
- `SUMMARY_ALE_INTERRUPTED = &"ale_interrupted"`
- `SUMMARY_STONE_STANCE_COUNTER = &"stone_stance_counter"`
- `SUMMARY_STONE_STANCE_BLOCK = &"stone_stance_block"`
- `SUMMARY_STONE_STANCE_WASTED = &"stone_stance_wasted"`

Матрица `7×7` и 9-шаговый порядок расчёта реализуются **строго без отклонений** по `docs/gdd/stage2-parts-catalog.md` §5.1–§5.2.

---

## 4. Контракт AI Этапа 2 (`src/ai/`, владелец кода — `gameplay`, `.tres` — `gdd`)

### 4.1. `BotProfile` (`src/ai/bot_profile.gd`, `extends Resource`)

Хранится в 3 `.tres` файлах:
- `res://content/bots/bot_aggressor.tres` (`profile_id = &"bot_aggressor"`, `display_name = "Агрессор"`)
- `res://content/bots/bot_defender.tres` (`profile_id = &"bot_defender"`, `display_name = "Защитник"`)
- `res://content/bots/bot_provoker.tres` (`profile_id = &"bot_provoker"`, `display_name = "Провокатор"`)

| Поле (`@export`) | Тип | Назначение |
|---|---|---|
| `profile_id` | `StringName` | `&"bot_aggressor"` / `&"bot_defender"` / `&"bot_provoker"` |
| `display_name` | `String` | Читаемое название стиля бота для HUD/симулятора |
| `weights_both_can_strike` | `PackedInt32Array` | `[strike, guard, taunt]` когда `opp.sp >= strike_cost` и `me.sp >= strike_cost` |
| `weights_opp_low_sp` | `PackedInt32Array` | `[strike, guard, taunt]` когда `opp.sp < strike_cost` |
| `weights_self_low_sp` | `PackedInt32Array` | `[strike, guard, taunt]` когда `me.sp < strike_cost` |
| `adapt_trigger` | `StringName` | Триггер 1-раундовой адаптации по прошлому раунду: `&"my_strike_blocked"` (`bot_aggressor`), `&"my_guard_taunted"` (`bot_defender`), `&"my_taunt_interrupted"` (`bot_provoker`), `&""` (выкл.) |
| `adapt_weights` | `PackedInt32Array` | `[strike, guard, taunt]` веса на 1 раунд при срабатывании `adapt_trigger` (§6.1 каталога) |
| `axe_high_weight` / `axe_mid_weight` / `axe_base_weight` | `int` | Веса `throwing_axe` по §6.2 (`60/35/15`, `35/20/15`, `45/30/15`) |
| `ale_safe_weight` / `ale_need_weight` / `ale_base_weight` | `int` | Веса `ale_gulp` по §6.2 (`50/35/10`, `65/45/10`, `55/35/10`) |
| `stone_critical_weight` / `stone_low_sp_weight` / `stone_base_weight` | `int` | Веса `stone_stance` по §6.2 (`35/25/10`, `60/35/10`, `40/25/10`) |

### 4.2. `ProfileBotStrategy` (`src/ai/profile_bot_strategy.gd`, `extends BotStrategy`)

```gdscript
class_name ProfileBotStrategy
extends BotStrategy

func _init(p_profile: BotProfile = null) -> void
static func create_aggressor() -> ProfileBotStrategy
static func create_defender() -> ProfileBotStrategy
static func create_provoker() -> ProfileBotStrategy

func get_strategy_id() -> StringName # profile.profile_id
func get_profile() -> BotProfile
func choose_action(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig,
	rng: RandomNumberGenerator
) -> StringName
```

Инварианты:
- Реализует правила §6.1–§6.2 `docs/gdd/stage2-parts-catalog.md` строго через публичный `DuelState`, `state.history` (последний раунд для 1-раундовой адаптации) и переданный `rng`.
- Недоступные действия всегда отфильтровываются через `CombatResolver.get_available_actions(state, actor_id, config)` (никогда не возвращает `pass` или недоступную активку).
- При `p_profile == null` использует безопасный дефолт (Агрессор); фабрики `create_*()` позволяют запускать юнит-тесты и симулятор без загрузки `.tres`.

---

## 5. Расширение Application (`src/application/duel_controller.gd` и `src/main.gd`, владелец — `architect`)

### 5.1. `DuelController` (`src/application/duel_controller.gd`)

Все сигналы и фазы `core-lab-contract.md` (§5) **сохраняются полностью без ломающих изменений**.
`submit_player_action(action_id: StringName)` уже работает с любой доступной активкой (`throwing_axe`, `ale_gulp`, `stone_stance`) через `CombatResolver.is_action_available(...)`.

Минимальные дополнения к публичному API `DuelController`:

```gdscript
func start_duel_from_profiles(
	player_profile: DwarfProfile,
	opponent_profile: DwarfProfile,
	config: BalanceConfig,
	bot: BotStrategy,
	bot_seed: int,
	duel_id: String = ""
) -> void
# Создаёт бойцов через CombatResolver.create_fighter_from_profile и вызывает start_duel(...).

func get_player_ability_unavailable_reason() -> StringName
# Делегирует в CombatResolver.get_ability_unavailable_reason(_state, _player_id, _config).
# Возвращает ERR_NONE (&""), если 4-я кнопка активки сейчас доступна игроку.

func get_bot_strategy_id() -> StringName
# Возвращает _bot.get_strategy_id() (или &"" в IDLE).

func get_bot_display_name() -> String
# Возвращает profile.display_name для ProfileBotStrategy (или "Случайный" / String(id) для других ботов).
```

### 5.2. `Main` (`src/main.gd`)

Явные пути контента (ноль `DirAccess`!):
```gdscript
const VARIATION_BALANCE_PATH: String = "res://content/balance/variation_balance.tres"
const PART_CATALOG_PATH: String = "res://content/parts/dwarf_part_catalog.tres"
const BOT_PROFILE_PATHS: PackedStringArray = PackedStringArray([
	"res://content/bots/bot_aggressor.tres",
	"res://content/bots/bot_defender.tres",
	"res://content/bots/bot_provoker.tres",
])
```

Поведение `Main` в Этапе 2:
1. **Авто-определение режима:**
   - загружает `DwarfPartCatalog` из `PART_CATALOG_PATH` (если существует и `is_complete()`): включает режим Variation (`is_variation_enabled() == true`), загружает `VARIATION_BALANCE_PATH` (fallback → `CORE_LAB_BALANCE_PATH` → `BalanceConfig.new()`) и 3 `BotProfile` из `BOT_PROFILE_PATHS` (fallback → `ProfileBotStrategy.create_*()`);
   - иначе остаётся в безопасном режиме Core Lab (`core_lab_balance.tres`, фиксированные бойцы, `RandomBotStrategy`).
2. **Жизненный цикл дварфа и реролл:**
   - `Main` хранит `_current_player_profile: DwarfProfile` и `_selected_bot_profile_id: StringName` (`&""` = случайный из 3 профилей `aggressor`/`defender`/`provoker` на каждую дуэль).
   - **`rematch_requested` от `DuelScreen` («Ещё бой» / «Следующий соперник»):**
     - в режиме Variation сохраняет `_current_player_profile` (HP/SP/заряды/КД полностью сбрасываются при создании `CombatantState`), генерирует **нового** дварфа-оппонента и выбирает бота (случайного из 3 профилей или зафиксированного через `select_bot_profile`), после чего запускает `start_duel_from_profiles(...)`;
     - в режиме Core Lab перезапускает фиксированную дуэль как прежде.
   - **`new_dwarf_requested` от `DuelScreen` («Новый дварф» / реролл):**
     - генерирует **нового** `_current_player_profile` через `DwarfGenerator.generate(...)` с новым `seed` (гарантированно меняя `seed`, а при желании можно избегать идентичной тройки слотов подряд, если не передан явный `player_seed`), генерирует нового оппонента и запускает новую дуэль.
   - Публичные методы `Main` для тестов и UI:
     - `is_variation_enabled() -> bool`
     - `get_part_catalog() -> DwarfPartCatalog`
     - `get_current_player_profile() -> DwarfProfile`
     - `start_new_duel(bot_seed: int = -1, opponent_seed: int = -1) -> void` (тот же игрок в Variation, новый оппонент)
     - `reroll_player_and_start_duel(player_seed: int = -1, opponent_seed: int = -1, bot_seed: int = -1) -> void`
     - `start_fixed_duel(bot_seed: int = -1) -> void` (явный запуск Core Lab фиксированных бойцов для регрессионных тестов)
     - `select_bot_profile(profile_id: StringName) -> void` (`&""` = случайный из 3 профилей, либо `&"bot_aggressor"` / `&"bot_defender"` / `&"bot_provoker"`).

---

## 6. Контракт Presentation: `DwarfView` и `DuelScreen` (`src/presentation/`, владелец — `ui`)

### 6.1. `DwarfView` (`src/presentation/views/dwarf_view.gd`) — интеграция 4-слойных спрайтов `art`

`DwarfView` уже использует утверждённые координаты `512×512` (`docs/art/pipeline.md`: `feet=(256,472)`, `waist=(256,376)`, `neck=(256,232)`, `shoulder=(216,268)`) и метод `set_part_textures(legs_tex, torso_tex, head_tex, front_arm_tex)`.

Новые требования к `DwarfView` для Этапа 2:
1. **Применение профиля (`apply_profile`):**
   ```gdscript
   func apply_profile(profile: DwarfProfile) -> void
   ```
   - Если `profile == null`: вызывает `set_part_textures(null, null, null, null)` (включает все 4 `DwarfPartPlaceholder`).
   - Если `profile != null`: резолвит 4 текстуры из `profile.legs`, `profile.torso` (`sprite` + `front_arm`) и `profile.head` по правилу приоритета для каждого слоя:
     1. прямая ссылка `part.sprite_texture` (или `part.front_arm_texture`), если `!= null`;
     2. иначе, если `not path.is_empty() and ResourceLoader.exists(path)`: `ResourceLoader.load(path) as Texture2D` (с простым локальным кэшем по пути);
     3. иначе `null` → `_refresh_placeholder_visibility()` автоматически оставляет `DwarfPartPlaceholder` **послойно** для недостающего спрайта!
   - Таким образом, игра и тесты чисто работают даже при частично готовых спрайтах и мгновенно показывают реальный арт, как только `art` добавит PNG по путям §8.4 `stage2-parts-catalog.md`.
2. **Новые константы и анимации 3 активок (длительность `0.55–0.78 с`, возврат в `start_idle()`):**
   - `ANIM_THROWING_AXE: StringName = &"throwing_axe"` — замах `FrontArmPivot` + бросок 2D-проджектайла топорика к оппоненту (рисованный `Node2D`/`Polygon2D` в `VFXRoot` или на арене `DuelScreen`, без новых PNG-зависимостей на Этапе 2).
   - `ANIM_ALE_GULP: StringName = &"ale_gulp"` — подъём `FrontArmPivot` ко рту + наклон `HeadPivot` назад + всплеск/зелёно-золотая вспышка; если прерван (`was_interrupted == true`), проигрывается прерывание физическим ударом.
   - `ANIM_STONE_STANCE: StringName = &"stone_stance"` — мощное приседание `BodyRig` + выставление `FrontArmPivot` вперёд + стальная/каменная вспышка щита.
3. **Расширение `play_round_exchange` и меток действий:**
   - `_action_label`, `_action_color`, `_action_icon_kind` (и `ActionIcon`) поддерживают `CombatActions.THROWING_AXE`, `CombatActions.ALE_GULP`, `CombatActions.STONE_STANCE`.
   - `play_round_exchange` корректно обрабатывает прерывание `throwing_axe` (ударом) и `ale_gulp` (ударом или топором), блок `stone_stance` и пробитие `guard` топором.

### 6.2. `DuelScreen` (`src/presentation/screens/duel_screen.gd` / `.tscn`)

**Сигналы `DuelScreen` → `Main`:**
```gdscript
signal rematch_requested      # следующий бой тем же дварфом (существующий)
signal new_dwarf_requested    # сгенерировать нового дварфа игрока и начать бой (новый)
```
*(Подключаются в `Main._try_mount_duel_screen()` безопасно через `has_signal`.)*

**Обязательные элементы UX (Portrait 9:16 `720×1280`, 1-тап, без критичной инфы в `hover`):**
1. **4-я кнопка активной способности (`%AbilityButton`, 1-тап + хоткей `KEY_4` / `KEY_KP_4`):**
   - В режиме Core Lab (`fighter_a.ability_id == &""`): скрыта (`visible = false`), работают 3 базовые кнопки.
   - В режиме Variation: видна в нижней панели (сетка `2×2`, высота кнопок ≥ `76 px` в `720×1280`), без скролла.
   - Прямо на кнопке отображаются: **название активки** (из `profile.ability.display_name` или `config.get_ability_definition`), **цена SP** (если `> 0`, напр. `"10 SP"` / `"0 SP"`), **заряды** (`"1/1"`, `"2/2"`, `"0/1"`) и **статус КД** (`"КД: 2 р."`), а при недоступности кнопка `disabled = true` на основании `controller.get_player_ability_unavailable_reason()`.
   - 1 тап по `%AbilityButton` (или клавиша `4`) вызывает `controller.submit_player_action(player_state.ability_id)` с мгновенной блокировкой всех 4 кнопок до следующего `round_opened`.
2. **Открытая информация о профилях в HUD (оба бойца):**
   - Отображаются сгенерированные имена (`state.fighter_a.display_name`, `state.fighter_b.display_name`) и стиль бота (`controller.get_bot_display_name()`).
   - У обоих бойцов видна **активная способность и остаток зарядов / КД** (GDD §5.1, §8.1: активка оппонента полностью открыта!).
   - Компактные **бейджи 2 пассивов** (`head` + `legs`) с читаемым названием (и кратким описанием по тапу или в строке карточки, не только по `hover`!).
   - В `_on_duel_started(state, config)`: вызовы `_player_dwarf.apply_profile(state.fighter_a.profile)` и `_opponent_dwarf.apply_profile(state.fighter_b.profile)`.
3. **Обратная связь раунда по новым `DuelEvent`:**
   - `TYPE_HP_RESTORED` → зелёный попап `"+8 HP"` над бойцом.
   - `TYPE_STAMINA_RESTORED` с `REASON_ALE_GULP_SP` / `REASON_PASSIVE_HECKLER_SP` / `REASON_PASSIVE_STEADY_PEG` → золотой попап SP с понятной подписью.
   - `TYPE_STATUS_APPLIED` с `REASON_PASSIVE_*` / `REASON_STONE_STANCE_WASTED` и `TYPE_ATTACK_BLOCKED` с `REASON_ALE_IGNORES_TAUNT` / `REASON_STONE_STANCE_*` → понятный текст в `%OutcomeBanner` (локализация кодов `reason` живёт в `DuelScreen`).
4. **Кнопка «Новый дварф» (`%NewDwarfButton`):**
   - Обязательна на `%FinishOverlay` рядом с `%RematchButton` (и опционально компактная кнопка реролла в верхней шапке для быстрого тестирования комбинаций `3×3×3`). При нажатии эмитит `new_dwarf_requested`.

---

## 7. Контракт симулятора и тестов Этапа 2

1. **`gameplay` (`tests/unit/combat/`, `tests/unit/generation/`, `tests/unit/ai/`, `tools/simulate/`):**
   - `test_combat_resolver.gd` + новый `test_stage2_combat.gd`: все 49 пар матрицы `7×7`, зеркальная симметрия A ↔ B, все 5 фикстур из `stage2-parts-catalog.md` §5.4, списание зарядов и КД (`R + 2 + 1`), 6 пассивов, ошибки валидации активок (`ERR_ABILITY_NOT_OWNED`, `ERR_NO_ABILITY_CHARGES`, `ERR_ABILITY_ON_COOLDOWN`).
   - `test_dwarf_generator.gd`: 0 BP бюджет, экстремумы статов всех 27 сборок (`HP 63..87`, `STR 18..22`, `CHA 13..17`, `SP 55..80`, отсутствие сгорания бонуса блока в кап в раунде 1), детерминизм по `seed`, генерация имён (`96` вариантов), валидация `DwarfPartCatalog`.
   - `test_profile_bots.gd`: 3 профиля (`aggressor`, `defender`, `provoker`), однораундовая адаптация, ситуативные веса активок, 100% валидность действий и воспроизводимость по `seed`.
   - `tools/simulate/run_simulation.gd`: режим прогона 27 сборок × 3 профилей ботов (отчёт в `reports/` — винрейт по частям/активкам/пассивам, частота использования активок, длительность боёв, доля ничьих).
2. **`architect` (`tests/unit/application/`):**
   - Расширение `test_duel_controller.gd`: `start_duel_from_profiles`, 1-тап вызов активки, списание зарядов и блокировка по КД в раундах `R+1..R+2`, `get_player_ability_unavailable_reason()`, `Main` в режимах Variation и Core Lab fallback, `reroll_player_and_start_duel` и `rematch`.
3. **`tester` (`tests/integration/test_stage2_variation_flow.gd`):**
   - Проверка загрузки всех `.tres` (`variation_balance.tres`, `dwarf_part_catalog.tres`, 9 частей, 3 активок, 3 ботов) без `DirAccess`.
   - Проверка загрузки 12 спрайтов `assets/dwarves/parts/` через `DwarfView.apply_profile` (и fallback при `null`).
   - Сквозной сценарий `Main` + `DuelController` + `DuelScreen`: 4-я кнопка 1-тап + хоткей `4`, обновление зарядов/КД/бейджей пассивов, «Ещё бой» (тот же дварф + новый оппонент) и «Новый дварф» (реролл игрока).

---

## 8. Рекомендуемый порядок задач Этапа 2 (параллельные волны)

| Волна | Роль | Область работы | Зависимости |
|---|---|---|---|
| **A** | `gameplay` | Классы `generation/`, расширение `combat/` (7×7 + 6 пассивов), `BotProfile` + `ProfileBotStrategy`, юнит-тесты и симулятор 27 билдов | этот контракт |
| **A** | `art` | 12 PNG спрайтов `512×512` в `assets/dwarves/parts/{head,torso,legs}/` по §8 `stage2-parts-catalog.md` и `docs/art/pipeline.md` | `stage2-parts-catalog.md` |
| **B** | `gdd` | 17 `.tres` файлов в `content/` (`variation_balance`, `dwarf_part_catalog`, 3 `abilities`, 9 `parts`, 3 `bots`) + калибровка баланса симулятором | `gameplay` (классы Resource) |
| **B** | `architect` | Расширение `DuelController` и `Main` + юнит-тесты `tests/unit/application/` | `gameplay` |
| **B** | `ui` | Обновление `DwarfView` (`apply_profile`, анимации 3 активок) и `DuelScreen` (4-я кнопка, бейджи пассивов, «Новый дварф») | `gameplay` + `architect` (или параллельно по этому контракту) |
| **C** | `tester` | Интеграционные тесты `test_stage2_variation_flow.gd`, проверка ассетов и QA-отчёт Этапа 2 | Волна A + Волна B |

---

## 9. Вне скоупа Этапа 2 (не делать сейчас)

- Карьера `3 победы / 3 поражения`, наследование 1 части предка (`DEC-003`), сохранения в `user://` → **Этап 3 (Career)**.
- Зал предков, финальный фон арены, звук/музыка, обучение → **Этап 4 (PvE MVP)**.
- Сетевой PvP (`src/network/`) и асинхронные «призраки» → **Этап 5 (PvP)**.
