# Архитектурный контракт Этапа 3 (`Career`, `v0.4-career`)

**Статус:** рабочий архитектурный контракт Этапа 3 (развитие [stage2-variation-contract.md](stage2-variation-contract.md))  
**Дата:** 2026-12-22  
**Версия правил карьеры:** `0.4-career` (боевые правила и каталог `3×3×3` наследуются от `v0.3-variation` без изменений)  
**Источники правды:**
- `docs/gdd/stage3-career.md` — правила карьеры `3W/3L`, 19 полей `CareerStats`, формула `recommended_slot` (3-ступенчатый тайбрейк), 11 титулов/эпитафий, генерация потомка, схема `user://career_save.json` v1 и 4 фикстуры;
- `docs/DECISIONS.md` (`DEC-003`, `DEC-004`, `DEC-007`);
- `docs/architecture/stage2-variation-contract.md` (контракт Этапа 2 и совместимость с существующими тестами).

> **Цель документа:** зафиксировать точные классы, сигнатуры, схему сериализации, протокол сохранений `user://`, навигацию `BIRTH → DUEL → RETIREMENT` и контракты экранов, чтобы `gameplay`, `architect`, `ui` и `tester` могли работать параллельно без конфликтов, с полной совместимостью с Web/APK и сохранением 100% зелёных существующих 71 теста.

---

## 1. Границы слоёв, Web/APK-инварианты и обратная совместимость

### 1.1. Карта слоёв Этапа 3

```text
Presentation (src/presentation/screens/, ui)
  BirthScreen · DuelScreen (HUD W-L) · RetirementScreen
        │ сигналы навигации и команд
        ▼
Application (src/main.gd + src/application/duel_controller.gd, architect)
        │                          │                          │
        ▼                          ▼                          ▼
Persistence (architect)     Domain Career (gameplay)    Domain Combat/Gen + AI (gameplay)
src/persistence/            src/domain/career/          src/domain/combat/ + generation/ + ai/
career_save_store.gd ─────► to_dict() / from_dict()
  (user://career_save.json)
```

Жёсткие правила границ:
1. **`src/domain/career/` и `src/domain/generation/` (`gameplay`) — ноль файлового I/O:** запрещены `FileAccess`, `DirAccess`, `ResourceLoader`, `Node`, `SceneTree`, `Time`, `OS` и глобальный `rand*`. Домен сериализует и восстанавливает модели строго через `Dictionary` (`to_dict()` / `from_dict(...)`), а пересборка `DwarfStats`, `ability` и `passive_ids` выполняется из переданных `DwarfPartCatalog` и `BalanceConfig`.
2. **`src/persistence/` (`architect`) — единственный слой файлового I/O:** читает/пишет только в `user://` (никаких путей в `res://` и никаких `DirAccess` по `res://`), без `Thread`/`WorkerThreadPool` (однопоточный Web-экспорт без COOP/COEP), с немедленным `close()` после каждой записи (IndexedDB в Web) и защитой битых файлов (`.corrupt.json`).
3. **`src/application/` и `src/main.gd` (`architect`) — оркестрация без игровой математики:** не считают формулы `recommended_slot`, титулы и статистику боя — всё делегируется в `CareerService`, `DwarfGenerator` и `CombatResolver`.
4. **`src/presentation/` (`ui`) — только отображение и ввод:** `BirthScreen`, `RetirementScreen` и `DuelScreen` не читают сохранения, не вызывают `CareerService`/`DwarfGenerator` и не хранят состояние династии.
5. **Единый источник баланса:** боевые параметры продолжают загружаться из `content/balance/variation_balance.tres` (`ruleset_version = "0.3-variation"`, не ломает тесты Этапа 2!). В `DynastyState` и `user://career_save.json` записывается `CareerService.CAREER_RULESET_VERSION = "0.4-career"`.

### 1.2. Обратная совместимость 71 существующего теста и изоляция `user://`

Чтобы ни один из существующих 71 теста (Core Lab + Stage 2 Variation + Smoke) не сломался и не затронул реальный `user://career_save.json` игрока:
1. **Пошаговая авто-активация режима `CAREER` в `Main`:**
   - `Main` определяет режим автоматически (`AppMode.AUTO`):
     - **`CAREER`** — только когда одновременно существуют `dwarf_part_catalog.tres`, `birth_screen.tscn` и `retirement_screen.tscn`;
     - **`VARIATION`** — когда есть `dwarf_part_catalog.tres`, но карьерные экраны ещё не созданы `ui` (все 71 тест остаются зелёными на Волнах A и B без единой правки!);
     - **`CORE_LAB`** — когда нет `dwarf_part_catalog.tres`.
2. **Явные режимы для регрессионных тестов:**
   - `Main` предоставляет свойства, задаваемые **до `add_child()`** (`forced_mode: AppMode`, `persistence_enabled: bool`, `save_path: String`), а также методы после монтирования (`set_core_lab_mode(true)`, `set_variation_mode(true)`).
   - В Волне C (когда `birth_screen.tscn` и `retirement_screen.tscn` появятся и `AppMode.AUTO` переключится в `CAREER`), `tester` добавляет в `_mount_main()` в `test_stage2_variation_flow.gd` 2 строки (`main_node.forced_mode = Main.AppMode.VARIATION; main_node.persistence_enabled = false`) — точно так же, как ранее был переведён `test_core_lab_duel_flow.gd` на `set_core_lab_mode(true)`.
3. **Жёсткая изоляция сохранения в тестах:**
   - `CareerSaveStore` поддерживает как кастомный путь в конструкторе `CareerSaveStore.new(custom_path)`, так и глобальный тестовый оверрайд `CareerSaveStore.test_save_path_override: String = ""`.
   - При наличии `test_save_path_override != ""` (или `persistence_enabled == false`) реальный `user://career_save.json` игрока гарантированно не читается и не перезаписывается. Рекомендуется в `tests/run_tests.gd` (Волна C) на время прогона выставлять `CareerSaveStore.test_save_path_override = "user://test_runner_career_save.json"` с очисткой в конце прогона.

---

## 2. Расширение `src/domain/generation/` (владелец — `gameplay`)

### 2.1. `DwarfProfile` (`src/domain/generation/dwarf_profile.gd`)

К существующим полям добавляются 5 обратно совместимых полей династии (`stage3-career.md` §5.1, копируются в `clone()`):

| Поле | Тип | Дефолт | Назначение |
|---|---|---:|---|
| `generation` | `int` | `1` | Номер поколения (`1` — основатель, `parent.generation + 1` — потомок) |
| `inherited_slot` | `StringName` | `&""` | Слот унаследованной части (`&"head"` / `&"torso"` / `&"legs"`, `&""` для основателя) |
| `inherited_part_id` | `StringName` | `&""` | ID унаследованной части (`&""` для основателя) |
| `parent_dwarf_id` | `String` | `""` | `dwarf_id` непосредственного предка |
| `parent_display_name` | `String` | `""` | Имя предка для бейджа «Наследие от …» |

Новые методы `DwarfProfile`:
```gdscript
func has_inheritance() -> bool # inherited_slot != &"" and inherited_part_id != &""
func get_inherited_part() -> DwarfPartDefinition # get_part_for_slot(inherited_slot) if has_inheritance() else null
func to_dict() -> Dictionary # строго по схеме §6.1 stage3-career.md (только part_id и метаданные династии)
static func from_dict(
	data: Dictionary,
	catalog: DwarfPartCatalog,
	config: BalanceConfig
) -> DwarfProfile
# Пересобирает stats, ability и passive_ids через DwarfGenerator.build_profile(...) из catalog + config.
# Возвращает null, если отсутствует/не найден любой из 3 part_id или невалиден inherited_slot.
```

### 2.2. `DwarfGenerator.generate_successor(...)` (`src/domain/generation/dwarf_generator.gd`)

```gdscript
static func generate_successor(
	catalog: DwarfPartCatalog,
	config: BalanceConfig,
	parent: DwarfProfile,
	inherited_slot: StringName,
	generation_seed: int,
	dwarf_id: String = ""
) -> DwarfProfile
```

Детерминированный алгоритм (строго по `docs/gdd/stage3-career.md` §5.2):
1. Валидация: если `catalog == null or not catalog.is_complete() or parent == null or not DwarfSlots.is_valid_slot(inherited_slot)` → вернуть `null`.
2. Унаследованная часть: `parent_inherited = parent.get_part_for_slot(inherited_slot)` (резолвится по `catalog.find_part(parent_inherited.part_id)`, если не найдена → `null`).
3. Локальный `rng = RandomNumberGenerator.new(); rng.seed = generation_seed`.
4. Два неунаследованных слота обходятся в фиксированном порядке `head → torso → legs` (пропуская `inherited_slot`):
   - `candidates` = все части слота из `catalog`, у которых `part.part_id != parent_part.part_id`;
   - если `candidates` пуст (крайний случай каталога из 1 части), используется полный список слота;
   - выбирается `candidates[rng.randi_range(0, candidates.size() - 1)]`.
5. Генерация имени (анти-дубль базового имени):
   - из `catalog.base_names` исключается первое слово `parent.display_name` (если после фильтра остаётся ≥ 1 вариант);
   - базовое имя и прозвище (слот `0 = torso, 1 = head, 2 = legs` и индекс прозвища) выбираются по `rng`.
6. Сборка через `build_profile(head, torso, legs, cfg, display_name, generation_seed, resolved_id)` → строгий `0 BP` бюджет без бонусов за `generation`.
7. Заполнение метаданных династии (без накопления):
   - `generation = maxi(1, parent.generation) + 1`
   - `inherited_slot = inherited_slot`
   - `inherited_part_id = inherited_part.part_id`
   - `parent_dwarf_id = parent.dwarf_id`
   - `parent_display_name = parent.display_name`.

---

## 3. Контракт Domain Career (`src/domain/career/`, владелец — `gameplay`)

Все классы наследуют `RefCounted`, полностью типизированы, не имеют I/O и не мутируют входные аргументы в сервисных методах.

### 3.1. `CareerStats` (`src/domain/career/career_stats.gd`)

19 целочисленных (`int`) полей строго по `docs/gdd/stage3-career.md` §2 (дефолт `0`, кроме `min_win_hp = -1`):
- `duels_played`, `wins`, `losses`, `draws`, `total_rounds`
- `strike_uses`, `guard_uses`, `taunt_uses`, `ability_uses`, `pass_uses`
- `successful_blocks`, `successful_counters`, `successful_taunts`
- `physical_damage_dealt`, `mental_damage_dealt`, `damage_taken`, `hp_restored`
- `low_sp_rounds`, `min_win_hp: int = -1`

Методы: `clone() -> CareerStats`, `to_dict() -> Dictionary`, `static func from_dict(data: Dictionary) -> CareerStats`.

### 3.2. `AncestorRecord` (`src/domain/career/ancestor_record.gd`)

Хронологическая запись завершившего карьеру предка (1-в-1 со схемой `ancestors[]` в `stage3-career.md` §6.1):
- `dwarf_id: String`, `display_name: String`, `generation: int`
- `head_part_id: StringName`, `torso_part_id: StringName`, `legs_part_id: StringName`
- `inherited_slot: StringName`, `inherited_part_id: StringName`, `parent_display_name: String`
- `passed_slot: StringName`, `passed_part_id: StringName`
- `outcome: StringName` (`&"champion"` | `&"retired"`)
- `wins: int`, `losses: int`, `draws: int`, `total_rounds: int`
- `recommended_slot: StringName`, `title_id: StringName`, `career_title: String`, `career_epitaph: String`, `favorite_action: StringName`

Методы: `clone() -> AncestorRecord`, `to_dict() -> Dictionary`, `static func from_dict(data: Dictionary) -> AncestorRecord`.

### 3.3. `CareerState` (`src/domain/career/career_state.gd`)

```gdscript
class_name CareerState
extends RefCounted

enum Outcome {
	ACTIVE,
	CHAMPION,
	RETIRED,
}

var career_id: String = ""
var outcome: Outcome = Outcome.ACTIVE
var profile: DwarfProfile = null
var stats: CareerStats = null
var recorded_duel_ids: Array[String] = []

# Вычисляемые итоги (заполняются CareerService при переходе в CHAMPION/RETIRED и при from_dict):
var recommended_slot: StringName = &""
var recommended_reason_code: StringName = &""
var title_id: StringName = &""
var career_title: String = ""
var career_epitaph: String = ""
var favorite_action: StringName = &""

func is_finished() -> bool
func is_champion() -> bool
func has_recorded_duel(duel_id: String) -> bool
func get_generation() -> int
static func outcome_to_string(p_outcome: Outcome) -> String # "active" | "champion" | "retired"
static func outcome_from_string(raw: String) -> Outcome
func clone() -> CareerState
func to_dict() -> Dictionary
static func from_dict(data: Dictionary, catalog: DwarfPartCatalog, config: BalanceConfig) -> CareerState
```

*(В `from_dict(...)`: если загружена завершённая карьера `CHAMPION`/`RETIRED`, `CareerService.refresh_summary(state)` пересчитывает `recommended_slot`, `recommended_reason_code`, `title_id`, `career_title`, `career_epitaph`, `favorite_action` из `stats` и `outcome` — в JSON хранить их дубликатом в `active_career` не требуется, схема §6.1 соблюдается точно.)*

### 3.4. `DynastyState` (`src/domain/career/dynasty_state.gd`)

Корневой снимок состояния династии, соответствующий верхнему уровню `user://career_save.json` (`schema_version = 1`):

```gdscript
class_name DynastyState
extends RefCounted

var schema_version: int = 1
var ruleset_version: String = "0.4-career"
var next_seed: int = 1
var duel_counter: int = 0
var active_career: CareerState = null
var ancestors: Array[AncestorRecord] = []

func clone() -> DynastyState
func to_dict() -> Dictionary
static func from_dict(data: Dictionary, catalog: DwarfPartCatalog, config: BalanceConfig) -> DynastyState
```

Валидация в `DynastyState.from_dict(...)`: возвращает `null`, если `active_career` отсутствует или `CareerState.from_dict(...)` вернул `null` (например, неизвестный `part_id`), либо `ancestors` имеет некорректный тип.

### 3.5. `CareerRecordResult` и `CareerService` (`src/domain/career/`)

**`src/domain/career/career_record_result.gd`** (`class_name CareerRecordResult`, `extends RefCounted`):
```gdscript
const ERR_NONE: StringName = &""
const ERR_INVALID_INPUT: StringName = &"invalid_input"
const ERR_DUEL_NOT_FINISHED: StringName = &"duel_not_finished"
const ERR_EMPTY_DUEL_ID: StringName = &"empty_duel_id"
const ERR_DUPLICATE_DUEL_ID: StringName = &"duplicate_duel_id"
const ERR_CAREER_ALREADY_FINISHED: StringName = &"career_already_finished"

var ok: bool = false
var error_code: StringName = ERR_NONE
var career: CareerState = null
var just_finished: bool = false
```

**`src/domain/career/career_service.gd`** (`class_name CareerService`, `extends RefCounted`):
```gdscript
const CAREER_RULESET_VERSION: String = "0.4-career"
const WIN_TARGET: int = 3
const LOSS_TARGET: int = 3

const REASON_STYLE_DEFAULT: StringName = &"style_default"
const REASON_STYLE_TORSO: StringName = &"style_torso"
const REASON_STYLE_HEAD: StringName = &"style_head"
const REASON_STYLE_LEGS: StringName = &"style_legs"

# 11 констант TITLE_* строго по таблице §4 docs/gdd/stage3-career.md

static func start_new_dynasty(
	catalog: DwarfPartCatalog,
	config: BalanceConfig,
	initial_seed: int
) -> DynastyState

static func create_career(profile: DwarfProfile, career_id: String) -> CareerState

static func record_duel(
	career: CareerState,
	initial_state: DuelState,
	final_state: DuelState,
	round_results: Array[RoundResult],
	config: BalanceConfig
) -> CareerRecordResult

static func compute_recommended_slot(stats: CareerStats) -> StringName
static func compute_recommended_reason_code(stats: CareerStats, recommended_slot: StringName) -> StringName
static func compute_favorite_action(stats: CareerStats) -> StringName
static func evaluate_title(
	outcome: CareerState.Outcome,
	stats: CareerStats,
	recommended_slot: StringName
) -> Dictionary # { "title_id": StringName, "career_title": String, "career_epitaph": String }

static func refresh_summary(career: CareerState) -> void

static func complete_retirement_and_create_successor(
	dynasty: DynastyState,
	inherited_slot: StringName,
	catalog: DwarfPartCatalog,
	config: BalanceConfig,
	successor_seed: int
) -> DynastyState # возвращает иммутабельную новую DynastyState, или null при невалидном входе
```

Инварианты `record_duel(...)`:
- Не мутирует входной `career` — клонирует и возвращает обновлённую копию в `result.career`.
- Отклоняет с соответствующим `error_code`: `career == null` / `final_state == null` (`ERR_INVALID_INPUT`), `not final_state.finished` (`ERR_DUEL_NOT_FINISHED`), `final_state.duel_id.is_empty()` (`ERR_EMPTY_DUEL_ID`), `career.has_recorded_duel(final_state.duel_id)` (`ERR_DUPLICATE_DUEL_ID`), `career.is_finished()` (`ERR_CAREER_ALREADY_FINISHED`).
- Накапливает все 19 счётчиков строго по §2 `docs/gdd/stage3-career.md`:
  - `low_sp_rounds`: для раунда `i` сравнивает `pre_stamina < strike_cost`, где `pre_stamina` для `i == 0` берётся из `initial_state.fighter_a.stamina` (если `initial_state != null`), а для `i > 0` — из `round_results[i - 1].next_state.fighter_a.stamina`.
  - Если `round_results` пуст (упрощённые тесты переходов `3W/3L`), корректно засчитывает `wins`/`losses`/`draws`/`duels_played`/`min_win_hp` и `total_rounds += final_state.history.size()`.
- При `wins >= WIN_TARGET` → `Outcome.CHAMPION`, при `losses >= LOSS_TARGET` → `Outcome.RETIRED`; `DRAW` не завершает карьеру. При переходе в `CHAMPION`/`RETIRED` выставляет `just_finished = true` и вызывает `refresh_summary(next_career)`.

---

## 4. Контракт Persistence (`src/persistence/career_save_store.gd`, владелец — `architect`)

Класс: `class_name CareerSaveStore`, `extends RefCounted`.  
Юнит-тесты владельца: `tests/unit/persistence/test_career_save_store.gd`.

```gdscript
class_name CareerSaveStore
extends RefCounted

const SCHEMA_VERSION: int = 1
const DEFAULT_SAVE_PATH: String = "user://career_save.json"

## Перекрывает DEFAULT_SAVE_PATH во время автотестов, чтобы никогда не трогать сохранение игрока.
static var test_save_path_override: String = ""

enum LoadStatus {
	OK,
	NOT_FOUND,
	CORRUPT_JSON,
	UNSUPPORTED_SCHEMA,
	INVALID_DATA,
	IO_ERROR,
}

class LoadResult extends RefCounted:
	var status: LoadStatus = LoadStatus.NOT_FOUND
	var dynasty: DynastyState = null
	var error_message: String = ""
	var backup_path: String = ""

func _init(p_save_path: String = "") -> void
func get_save_path() -> String
func has_save() -> bool
func save_dynasty(dynasty: DynastyState) -> Error
func load_dynasty(catalog: DwarfPartCatalog, config: BalanceConfig) -> LoadResult
func delete_save() -> Error
```

Обязательные гарантии `CareerSaveStore` (`GDD §9.4`, `DEC-004`, `stage3-career.md` §6):
1. **Разрешение пути (`get_save_path()`):** явный `p_save_path` (если не пуст) → иначе `test_save_path_override` (если не пуст) → иначе `DEFAULT_SAVE_PATH`. Все пути обязаны находиться в `user://` (для тестов также допускаются пути в `user://test_*`).
2. **Атомарная запись (`save_dynasty`):**
   - `JSON.stringify(dynasty.to_dict(), "\t")` → запись UTF-8 в `path + ".tmp"` → немедленное `file.close()` (критично для IndexedDB на Web!).
   - Замена целевого файла: на desktop/Android безопасная замена `tmp → path` через `DirAccess` (на Windows при существующем `path` выполняется безопасная замена), с fallback на прямую запись в `path` + `close()` и удалением `.tmp`, если rename на платформе вернул ошибку.
   - Никакого `Thread` / `WorkerThreadPool`.
3. **Защита от битых файлов (`load_dynasty`):**
   - Повреждённый JSON, не-`Dictionary` корень, неподдерживаемая `schema_version != 1`, отсутствие `active_career` или неизвестный `part_id` (не найденный в `catalog`) **никогда** не валят игру исключением и не перезаписывают исходный файл молча.
   - Перед возвратом статуса ошибки (`CORRUPT_JSON` / `UNSUPPORTED_SCHEMA` / `INVALID_DATA`) исходный файл копируется в `<basename>.corrupt.json` (`backup_path`), чтобы пользователь/разработчик не потерял диагностику.
   - `Main` при ошибке загрузки создаёт свежую династию поколение `#1` и продолжает работу штатно.

---

## 5. Контракт Application и навигации (`src/application/` и `src/main.gd`, владелец — `architect`)

### 5.1. Минимальное расширение `DuelController` (`src/application/duel_controller.gd`)

Все существующие фазы, сигналы и методы сохраняются без изменений. Добавляются только read-only геттеры истории текущей дуэли (нужны `Main` для передачи в `CareerService.record_duel(...)`):
```gdscript
func get_initial_state() -> DuelState    # клон снимка на старте дуэли (null в IDLE)
func get_round_results() -> Array[RoundResult] # копия массива RoundResult текущей дуэли
```

### 5.2. Навигация `BIRTH → DUEL → RETIREMENT → BIRTH` в `Main` (`src/main.gd`)

```gdscript
const BIRTH_SCREEN_SCENE_PATH: String = "res://src/presentation/screens/birth_screen.tscn"
const RETIREMENT_SCREEN_SCENE_PATH: String = "res://src/presentation/screens/retirement_screen.tscn"

enum AppMode {
	AUTO,
	CORE_LAB,
	VARIATION,
	CAREER,
}

enum ScreenState {
	FALLBACK,
	BIRTH,
	DUEL,
	RETIREMENT,
}

# Настройки для тестов (можно выставлять до add_child):
var forced_mode: AppMode = AppMode.AUTO
var persistence_enabled: bool = true
var save_path: String = ""
```

**Жизненный цикл `Main` в режиме `CAREER`:**
1. **Загрузка/старт династии (`_boot_career_mode()`):**
   - Загружает `variation_balance.tres`, `dwarf_part_catalog.tres`, 3 `BotProfile.tres` и инициализирует `_save_store = CareerSaveStore.new(save_path)`.
   - Монтирует `DuelScreen` (скрыт пока не `DUEL`), `BirthScreen`, `RetirementScreen`, подписывается на:
     - `DuelController.duel_finished` → `_on_career_duel_finished`
     - `BirthScreen.enter_tavern_requested` → `enter_tavern()`
     - `DuelScreen.rematch_requested` → `_on_rematch_requested()`
     - `DuelScreen.retirement_requested` → `open_retirement_screen()`
     - `RetirementScreen.inheritance_confirmed` → `confirm_inheritance(slot)`
   - Загружает `_dynasty` из `_save_store` (если `persistence_enabled` и файл есть и валиден); иначе вызывает `CareerService.start_new_dynasty(...)` и **автосохраняет** (момент №1).
   - Выбирает стартовый экран:
     - `_dynasty.active_career.is_finished()` → `ScreenState.RETIREMENT` (восстановление выбора наследия после перезапуска!);
     - `_dynasty.active_career.stats.duels_played == 0` → `ScreenState.BIRTH`;
     - иначе → `ScreenState.DUEL` (сразу запускает следующий бой текущей карьеры).
2. **Учёт дуэли (`_on_career_duel_finished`):**
   - Вызывается сразу при сигнале `DuelController.duel_finished`.
   - Вызывает `CareerService.record_duel(_dynasty.active_career, _controller.get_initial_state(), final_state, _controller.get_round_results(), _balance_config)`.
   - Обновляет `_dynasty.active_career = res.career`, обновляет `_dynasty.duel_counter`, **немедленно сохраняет в `user://`** (момент №2 — включая случай `CHAMPION`/`RETIRED` до выбора наследия!) и вызывает `_sync_duel_screen_career_context()` (чтобы на `FinishOverlay` появилась правильная кнопка: «Следующий соперник» или «Итоги карьеры»).
3. **Завершение пенсии и рождение потомка (`confirm_inheritance(inherited_slot)`):**
   - Вызывает `CareerService.complete_retirement_and_create_successor(_dynasty, inherited_slot, _part_catalog, _balance_config, successor_seed)`.
   - Обновляет `_dynasty`, `_current_player_profile = _dynasty.active_career.profile`, **немедленно сохраняет в `user://`** (момент №3) и переходит в `ScreenState.BIRTH` с новым потомком (`generation + 1`).

**Публичные методы `Main` для тестов и UI:**
- Все существующие методы Этапов 1–2 сохраняются (`set_core_lab_mode`, `start_new_duel`, `reroll_player_and_start_duel`, `start_fixed_duel`, `select_bot_profile`, `configure_variation_runtime`, …).
- Новые методы Этапа 3:
  - `is_career_enabled() -> bool`
  - `set_variation_mode(enabled: bool = true) -> void` (переключает на Stage 2 Variation без карьерных экранов и без сохранения)
  - `get_screen_state() -> ScreenState`
  - `get_dynasty_state() -> DynastyState` (возвращает `.clone()`)
  - `get_active_career() -> CareerState` (возвращает `.clone()`)
  - `get_save_store() -> CareerSaveStore`
  - `start_new_dynasty(initial_seed: int = -1) -> void`
  - `enter_tavern() -> void`
  - `open_retirement_screen() -> void`
  - `confirm_inheritance(inherited_slot: StringName, successor_seed: int = -1) -> bool`

---

## 6. Контракты Presentation (`src/presentation/screens/`, владелец — `ui`)

Все экраны — Portrait 9:16 (`720×1280`), `Control` Full Rect, Safe Area, стиль A (`DEC-001`), без критичной информации только в `hover`, без игровой/карьерной логики.

### 6.1. `BirthScreen` (`src/presentation/screens/birth_screen.tscn` + `birth_screen.gd`)

```gdscript
class_name BirthScreen
extends Control

signal enter_tavern_requested

func show_hero(career: CareerState, config: BalanceConfig) -> void
```

Обязательные уникальные узлы:
- `%GenerationLabel` (`Label`) — «ПОКОЛЕНИЕ #N»
- `%HeroNameLabel` (`Label`) — `profile.display_name`
- `%HeroDwarfView` (`DwarfView`) — `apply_profile(profile)` (реальные 4-слойные спрайты с fallback)
- `%InheritanceBanner` (`Control`) — видим только при `profile.has_inheritance()` (`generation >= 2`): «Наследие от `<parent_display_name>`»
- `%StatsSummaryLabel` (`Label`) — итоговые `HP / STR / CHA / SP`
- `%HeadPartCard`, `%TorsoPartCard`, `%LegsPartCard` (`Control`) — карточки 3 частей (унаследованная часть выделена рамкой и бейджем «НАСЛЕДИЕ»)
- `%EnterTavernButton` (`Button`, высота ≥ 76 px, хоткей `Enter`/`Space` при `visible == true`) — «В ТАВЕРНУ!», эмитит `enter_tavern_requested`.

### 6.2. `RetirementScreen` (`src/presentation/screens/retirement_screen.tscn` + `retirement_screen.gd`)

```gdscript
class_name RetirementScreen
extends Control

signal inheritance_confirmed(inherited_slot: StringName)

func show_retirement(career: CareerState, config: BalanceConfig) -> void
func get_selected_slot() -> StringName
```

Обязательные уникальные узлы:
- **Шарабельная карточка-визитка (`%HeroCardPanel`):**
  - `%OutcomeBannerLabel` (`Label`) — «ЗАЛ ДОБЛЕСТИ» (`CHAMPION`) или «ЗАСЛУЖЕННАЯ ПЕНСИЯ» (`RETIRED`)
  - `%GenerationLabel` (`Label`) — «ПОКОЛЕНИЕ #N»
  - `%HeroNameLabel` (`Label`) — `profile.display_name`
  - `%TitleLabel` (`Label`) — `career.career_title`
  - `%EpitaphLabel` (`Label`) — `career.career_epitaph`
  - `%ScoreLabel` (`Label`) — счёт `3–1` (+ `(1Н)` при `draws > 0`)
  - `%StatsRowLabel` (`Label`) — 3–4 ключевые цифры (раунды, урон, блоки, любимый ход)
  - `%HeroDwarfView` (`DwarfView`) — `apply_profile(profile)`
- **Выбор 1 из 3 частей предка (`DEC-007`):**
  - `%RecommendedReasonLabel` (`Label`) — текст причины по `career.recommended_reason_code` (`stage3-career.md` §3.3)
  - `%SelectHeadButton`, `%SelectTorsoButton`, `%SelectLegsButton` (`Button`) — 3 кликабельные карточки частей (`Голова`, `Торс`, `Ноги`); на слоте `career.recommended_slot` отображается бейдж **«★ Коронная часть»**; по умолчанию выбрана `career.recommended_slot`; 1 тап меняет выбор
  - `%ConfirmInheritanceButton` (`Button`, высота ≥ 76 px, хоткей `Enter`/`Space` при `visible == true`) — «ПЕРЕДАТЬ ПОТОМКУ», эмитит `inheritance_confirmed.emit(_selected_slot)`.

### 6.3. Расширение `DuelScreen` (`src/presentation/screens/duel_screen.gd` / `.tscn`)

```gdscript
signal retirement_requested

func set_career_context(career: CareerState) -> void
```

Обязательные элементы:
- `%CareerBadgePanel` (`PanelContainer`) и `%CareerBadgeLabel` (`Label`) в верхней шапке:
  - при `career == null` (Core Lab / Variation): скрыт; `%HeaderRerollButton` и `%NewDwarfButton` работают как в Этапе 2; `%RetirementButton` скрыт.
  - при `career != null` (режим `CAREER`): видим с текстом **`Пок. #N · WВ–LП`** (или **`Пок. #N · WВ–LП · DН`** при `draws > 0`); `%HeaderRerollButton` и `%NewDwarfButton` скрыты.
- `%RetirementButton` (`Button`) на `%FinishOverlay`:
  - при `career != null and career.is_finished()`: видим («ИТОГИ КАРЬЕРЫ», эмитит `retirement_requested`), `%RematchButton` скрыт; `Enter`/`Space` на `FinishOverlay` вызывает `retirement_requested`.
  - при `career != null and not career.is_finished()`: `%RematchButton` видим («СЛЕДУЮЩИЙ СОПЕРНИК»), `%RetirementButton` скрыт.

---

## 7. Тесты и параллельные волны задач Этапа 3

### 7.1. Разбивка на волны

| Волна | Роль | Область работы | Зависимости |
|---|---|---|---|
| **A** | `gameplay` | `src/domain/career/` (`CareerStats`, `AncestorRecord`, `CareerState`, `DynastyState`, `CareerRecordResult`, `CareerService`), расширение `DwarfProfile` + `DwarfGenerator.generate_successor`, юнит-тесты `tests/unit/career/` (все 4 фикстуры `stage3-career.md` §7) | этот контракт |
| **B** | `architect` | `src/persistence/career_save_store.gd` + `tests/unit/persistence/test_career_save_store.gd`, расширение `DuelController` (`get_initial_state`, `get_round_results`) и навигация `BIRTH→DUEL→RETIREMENT` в `src/main.gd` + расширение `tests/unit/application/test_duel_controller.gd` | Волна A (`gameplay`) |
| **B** | `ui` | `BirthScreen` (`birth_screen.tscn/.gd`), `RetirementScreen` (`retirement_screen.tscn/.gd`), расширение `DuelScreen` (`set_career_context`, `%CareerBadgePanel`, `%RetirementButton`, `retirement_requested`) | Волна A (`gameplay`, или параллельно с `architect`) |
| **C** | `tester` | Изоляция `CareerSaveStore.test_save_path_override` в `tests/run_tests.gd`, обновление `_mount_main()` в `test_stage2_variation_flow.gd` под явный `VARIATION`, новый сквозной `tests/integration/test_stage3_career_flow.gd` (полный цикл 2+ поколений, перезапуск с `user://`, битый JSON, восстановление экрана Пенсии) и QA-отчёт Этапа 3 | Волна B (`architect` + `ui`) |

### 7.2. Обязательный минимум проверок перед сдачей Этапа 3
- Юнит-тесты `gameplay` (`tests/unit/career/`): все 4 фикстуры `stage3-career.md` §7 (переходы `3–0`, `3–2`, `0–3`, `2–3`, ничьи, дубли `duel_id`, 19 счётчиков `CareerStats`, все 3 ступени тайбрейка `recommended_slot`, 11 приоритетов титулов, свежесть 2 слотов и отсутствие накопления наследия в `gen=3`, round-trip `to_dict`/`from_dict`).
- Юнит-тесты `architect` (`tests/unit/persistence/` + `tests/unit/application/`): запись/чтение `user://` с кастомным путём, бэкап `.corrupt.json` при битом JSON / неверной `schema_version` / неизвестном `part_id`, закрытие `FileAccess`, полная навигация `BIRTH → DUEL → RETIREMENT → BIRTH`, восстановление экрана Пенсии после «перезапуска».
- Интеграционные тесты `tester`: все старые 71 тест (Core Lab + Stage 2) + полный сквозной цикл династии через UI-кнопки `BirthScreen` / `DuelScreen` / `RetirementScreen` с реальной перезагрузкой `Main` из изолированного файла в `user://`.

---

## 8. Вне скоупа Этапа 3 (не делать сейчас)

- Экран **Зала предков** (список `ancestors[]` уже накапливается и сохраняется в JSON, но UI-экран архива — Этап 4).
- Главное меню, настройки, обучение, звук/музыка, финальный фон арены → **Этап 4 (PvE MVP)**.
- Сетевой PvP (`src/network/`) и асинхронные «призраки» → **Этап 5 (PvP)**.
