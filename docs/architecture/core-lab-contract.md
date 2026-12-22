# Контракт слоёв Core Lab (Этап 1)

**Статус:** рабочий контракт Этапа 0 → Этапа 1 (Core Lab, версия правил `0.2-core-lab`)  
**Источник правил:** `docs/GDD.md` (§3, §7.1, §8.1–8.2, §9.2–9.6, §13) и `docs/DECISIONS.md` (`DEC-001`–`DEC-005` от 22.12.2026)  
**Цель документа:** зафиксировать минимальные границы, модели данных, методы и сигналы между `Domain`, `AI`, `Application` и `Presentation`, чтобы `gameplay`, `architect`, `ui`, `gdd` и `tester` могли работать параллельно без конфликтов и дублирования правил.

> Числовые значения баланса и правила боёвки Core Lab утверждены в `docs/DECISIONS.md` (`DEC-005`, `v0.2-core-lab`) и хранятся как данные в `content/balance/*.tres` (`gdd`). Этот документ задаёт **архитектурный контракт** и точные имена полей/сигнатур.

---

## 1. Карта слоёв и правило зависимостей

```text
Presentation (src/presentation/, ui)
        │ вызывает команды / слушает сигналы
        ▼
Application (src/application/, architect) ──► AI (src/ai/, gameplay)
        │ вызывает чистый resolver                 │ читает публичный снимок
        ▼                                          ▼
     Domain (src/domain/combat/, gameplay) ◄───────┘
        ▲
        │ read-only .tres данные
Content (content/balance/, gdd)
```

Жёсткие правила границ:
1. **`src/domain/combat/`** — только типизированные `RefCounted` и `Resource` (классы конфигов). **Запрещено:** `Node`, `SceneTree`, `get_tree()`, `Timer`, `Input`, `Control`, `Node2D`, `RandomNumberGenerator`/`rand*`, `Time`, `OS`, файловый ввод-вывод.
2. **`src/ai/`** — зависит только от `src/domain/combat/`. Использует переданный `RandomNumberGenerator` (явный `seed`), никогда не видит скрытый выбор игрока текущего раунда.
3. **`src/application/`** — зависит от `src/domain/combat/` и `src/ai/`. Управляет фазами, таймерами и защитой ввода. **Не содержит** формул урона, проверки стоимости SP и матрицы контрприёмов — всё делегирует в `CombatResolver`.
4. **`src/presentation/`** — зависит от публичного API/сигналов `DuelController` и read-only моделей `DuelState`, `RoundResult`, `DuelEvent`, `BalanceConfig`. **Запрещено:** вызывать `CombatResolver`, мутировать `DuelState`/`CombatantState`, считать урон/SP или определять исход дуэли.
5. **`content/balance/`** — `.tres` ресурсы строго **read-only** во время боя. Изменяемое состояние (`hp`, `stamina`, временные эффекты раунда) хранится только в `CombatantState` / `DuelState`.
6. **Без autoload-синглтонов для боя:** в Core Lab `DuelController` и экран дуэли связываются явно из корневой сцены `src/main.gd` (никакого глобального `EventBus` или `DI`-контейнера).

---

## 2. Идентификаторы действий (`src/domain/combat/combat_actions.gd`)

Для `action_id` используется `StringName` (O(1) сравнение, простая сериализация, расширение спецприёмами на Этапе 2 без ломки сигнатур):

```gdscript
class_name CombatActions
extends RefCounted

const STRIKE: StringName = &"strike"
const GUARD: StringName = &"guard"
const TAUNT: StringName = &"taunt"
const PASS: StringName = &"pass" # системный таймаут; недоступен для выбора игроком/ботом

const SELECTABLE_BASE: Array[StringName] = [STRIKE, GUARD, TAUNT]
```

---

## 3. Контракт Domain (`src/domain/combat/`, владелец — `gameplay`)

Все числа здоровья, урона и выносливости — **целые (`int`)**. Все модели — с явными статическими типами.

### 3.1. `BalanceConfig` (`src/domain/combat/balance_config.gd`, `extends Resource`)

Поля `BalanceConfig` согласованы с `DEC-005` (`v0.2-core-lab`). Все значения задаются в `content/balance/core_lab_balance.tres` (`gdd`); дефолты в скрипте совпадают со стартовыми значениями `DEC-005`:

| Поле | Тип | Стартовое значение (`DEC-005`) | Назначение |
|---|---:|---:|---|
| `ruleset_version` | `String` | `"0.2-core-lab"` | Версия правил, пишется в `DuelState` |
| `fixed_max_hp` | `int` | `75` | Стартовый `max_hp` фиксированного дварфа |
| `fixed_strength` | `int` | `20` | Стартовый `strength` (физический урон) |
| `fixed_charisma` | `int` | `15` | Стартовый `charisma` (ментальный урон) |
| `fixed_max_stamina` | `int` | `60` | Стартовый `max_stamina` |
| `starting_stamina` | `int` | `40` | Начальный SP в 1-м раунде (clamp в `[0, fixed_max_stamina]`) |
| `strike_cost` | `int` | `20` | Цена `strike` в SP |
| `taunt_cost` | `int` | `0` | Цена `taunt` в SP (вынесено в конфиг для плейтестов) |
| `base_stamina_regen` | `int` | `5` | Базовое восстановление SP выжившим в конце раунда |
| `guard_block_stamina_bonus` | `int` | `10` | Доп. SP при успешном блоке обычного `strike` (итого `+15 SP`) |
| `guard_counter_damage` | `int` | `8` | Контратака Защиты (только при успешном блоке обычного `strike`) |
| `rage_start_round` | `int` | `8` | Номер раунда старта «Ярости» (`0` — отключено) |
| `rage_damage_per_round` | `int` | `5` | Шаг прироста бонуса «Ярости» за раунд |
| `max_rounds` | `int` | `15` | Предел раундов дуэли (тайбрейк по доле HP без `float`) |
| `selection_duration_sec` | `float` | `4.0` | Длительность фазы `SELECTING` |
| `presentation_timeout_sec` | `float` | `1.5` | Страховочный лимит фазы `PRESENTING` в `DuelController` |

`DuelController` и `Presentation` не вычисляют формулы боя сами — всю математику матрицы, контратаки и Ярости считает `CombatResolver`.

### 3.2. Модели состояния и команд

| Класс | Файл | Минимальные поля и методы |
|---|---|---|
| `DwarfStats` | `dwarf_stats.gd` | `max_hp: int`, `strength: int`, `max_stamina: int`, `charisma: int`; `clone() -> DwarfStats` |
| `CombatantState` | `combatant_state.gd` | `actor_id: StringName` (`&"player"` / `&"opponent"` в PvE), `display_name: String`, `stats: DwarfStats`, `hp: int`, `stamina: int`; `is_alive() -> bool`, `clone() -> CombatantState` |
| `RoundHistoryEntry` | `round_history_entry.gd` | `round_index: int`, `action_a: StringName`, `action_b: StringName`, `summary_code: StringName` |
| `DuelState` | `duel_state.gd` | `enum Outcome { NONE, WINNER_A, WINNER_B, DRAW }`; `enum EndReason { NONE, KO, DOUBLE_KO, ROUND_LIMIT_HP_RATIO, ROUND_LIMIT_DRAW }`; поля: `duel_id: String`, `round_index: int` (с `1`), `fighter_a: CombatantState`, `fighter_b: CombatantState`, `finished: bool`, `outcome: Outcome`, `end_reason: EndReason`, `ruleset_version: String`, `rage_bonus_damage: int` (активный бонус «Ярости» для текущего `round_index`, `0` при `round_index < rage_start_round`), `history: Array[RoundHistoryEntry]`; методы: `get_fighter(actor_id: StringName) -> CombatantState`, `get_opponent(actor_id: StringName) -> CombatantState`, `clone() -> DuelState` |
| `ActionCommand` | `action_command.gd` | `duel_id: String`, `round_index: int`, `actor_id: StringName`, `action_id: StringName` |

> **Инвариант скрытости:** `DuelState` никогда не содержит скрытый выбор текущего раунда. В `history` попадают только уже разрешённые раунды.

### 3.3. События и результат раунда

- **`DuelEvent`** (`src/domain/combat/duel_event.gd`):
  - `type: StringName` — машиночитаемый тип события:
    - `&"action_revealed"` — раскрыто действие бойца (`actor_id`, `reason` = `action_id`)
    - `&"stamina_spent"` — списан SP (`actor_id`, `value`)
    - `&"action_interrupted"` — насмешка прервана (`actor_id` = прервавший, `target_id` = чей ход прерван, `reason`)
    - `&"attack_blocked"` — удар заблокирован (`actor_id` = защитившийся, `target_id` = атакующий, `reason`)
    - `&"damage_dealt"` — нанесён урон (`actor_id`, `target_id`, `value`, `damage_type`: `&"physical"` | `&"mental"`, `reason`)
    - `&"stamina_restored"` — восстановлен SP (`target_id`, `value`, `reason`: `&"base_regen"` | `&"guard_bonus"`)
    - `&"status_applied"` — применён/потрачен временный эффект (напр. бафф блока или активация «Ярости», `target_id`, `value`, `reason`)
    - `&"timeout_pass"` — пропуск по таймауту (`actor_id`)
    - `&"duel_ended"` — дуэль завершена (`actor_id` = победитель или `&""` при ничьей, `reason`)
  - `actor_id: StringName`
  - `target_id: StringName`
  - `value: int`
  - `damage_type: StringName` (`&""`, `&"physical"`, `&"mental"`) — позволяет `Presentation` различать физический и ментальный урон **и цветом, и символом** (GDD §8.2) без парсинга текста.
  - `reason: StringName` — стабильный код причины (`&"strike_hit"`, `&"strike_interrupts_taunt"`, `&"strike_clash"`, `&"taunt_hit"`, `&"taunt_clash"`, `&"guard_counter"`, `&"guard_bonus"`, `&"base_regen"`, `&"rage"`, `&"timeout"`, и т. п.). Текстовые строки для игрока хранятся в `Presentation`, не в `Domain`.

- **`RoundResult`** (`src/domain/combat/round_result.gd`):
  - `ok: bool`
  - `error_code: StringName` (`&""` при `ok == true`; иначе: `&"duel_finished"`, `&"invalid_duel_id"`, `&"round_mismatch"`, `&"invalid_actor"`, `&"invalid_action"`, `&"insufficient_stamina"`)
  - `resolved_round_index: int`
  - `action_a: ActionCommand`
  - `action_b: ActionCommand`
  - `next_state: DuelState` (`null`, если `ok == false`)
  - `events: Array[DuelEvent]`
  - `duel_finished: bool`
  - `outcome: DuelState.Outcome`
  - `end_reason: DuelState.EndReason`

### 3.4. `CombatResolver` (`src/domain/combat/combat_resolver.gd`)

```gdscript
class_name CombatResolver
extends RefCounted

static func create_fixed_fighter(
	actor_id: StringName,
	display_name: String,
	config: BalanceConfig
) -> CombatantState

static func create_initial_state(
	duel_id: String,
	fighter_a: CombatantState,
	fighter_b: CombatantState,
	config: BalanceConfig
) -> DuelState

static func get_rage_bonus(round_index: int, config: BalanceConfig) -> int

static func get_action_cost(action_id: StringName, config: BalanceConfig) -> int

static func get_available_actions(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig
) -> Array[StringName]

static func is_action_available(
	state: DuelState,
	actor_id: StringName,
	action_id: StringName,
	config: BalanceConfig
) -> bool

static func resolve_round(
	state: DuelState,
	action_a: ActionCommand,
	action_b: ActionCommand,
	config: BalanceConfig
) -> RoundResult
```

Инварианты `CombatResolver`:
- `resolve_round` **никогда не мутирует** входной `state` — возвращает новый снимок в `result.next_state`.
- Полный детерминизм: одинаковые `(state, action_a, action_b, config)` всегда дают побитово эквивалентный результат и порядок событий, независимо от порядка передачи сторон (зеркальная симметрия A ↔ B).
- `CombatActions.PASS` **не входит** в `get_available_actions`, но допускается в `resolve_round` как валидная команда таймаута.
- Невалидная команда не исправляется молча внутри `resolve_round`, а возвращает `RoundResult` с `ok = false` и `error_code`.
- Тайбрейк по доле оставшегося HP при достижении `max_rounds` считается без `float` (перекрёстное умножение `hp_a * max_hp_b` vs `hp_b * max_hp_a`).

---

## 4. Контракт AI (`src/ai/`, владелец — `gameplay`)

```gdscript
class_name BotStrategy
extends RefCounted

func choose_action(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig,
	rng: RandomNumberGenerator
) -> StringName
```

Инварианты AI:
- Реализация для Core Lab: `RandomBotStrategy` (`src/ai/random_bot_strategy.gd`), равномерно выбирает действие из `CombatResolver.get_available_actions(state, actor_id, config)` с помощью переданного `rng`.
- Бот всегда возвращает допустимое действие из `get_available_actions` (никогда `pass`, никогда `strike` при нехватке SP).
- `DuelController` вызывает `bot.choose_action(...)` **до приёма ввода игрока** (при открытии фазы `SELECTING`) и держит выбор бота скрытым до `RESOLVING` — утечка скрытого выбора игрока исключена структурно.

---

## 5. Контракт Application (`src/application/duel_controller.gd`, владелец — `architect`)

Конечный автомат (`extends Node`, `class_name DuelController`):

```text
IDLE ──► SETUP ──► SELECTING ──► RESOLVING ──► PRESENTING ──► SELECTING (следующий раунд)
                                                     └──────► FINISHED
```

### 5.1. Перечисление фаз

```gdscript
enum Phase {
	IDLE,
	SETUP,
	SELECTING,
	RESOLVING,
	PRESENTING,
	FINISHED,
}
```

### 5.2. Модель 1-тап ввода (Portrait 9:16, без кнопки «Подтвердить»)

1. При входе в `SELECTING` контроллер:
   - запрашивает доступные действия игрока через `CombatResolver.get_available_actions`;
   - фиксирует скрытый выбор бота (`bot.choose_action(...)`) до любого ввода игрока;
   - запускает таймер `config.selection_duration_sec` (4.0 с);
   - эмитит `round_opened(round_index, available_player_actions, duration_sec)`.
2. Игрок делает **один тап/клик** по кнопке действия (или нажимает горячую клавишу `1`/`2`/`3` на десктопе) → `Presentation` вызывает `controller.submit_player_action(action_id)`.
3. Контроллер атомарно проверяет:
   - `phase == Phase.SELECTING`;
   - выбор игрока в текущем раунде ещё не зафиксирован (защита от двойного тапа и мультитача);
   - `CombatResolver.is_action_available(state, player_id, action_id, config) == true`.
4. Если выбор принят:
   - контроллер фиксирует `ActionCommand` игрока (повторный вызов в этом раунде вернёт `false`);
   - эмитит `player_action_locked(action_id)` — UI мгновенно блокирует кнопки и подсвечивает выбранную;
   - так как в PvE выбор бота уже зафиксирован, оба участника готовы → контроллер сразу переходит в `RESOLVING` (раннее закрытие раунда без ожидания остатка таймера).
5. Если таймер истёк до ввода игрока:
   - контроллер формирует команду `CombatActions.PASS` для игрока и переходит в `RESOLVING`.
6. В `RESOLVING`:
   - контроллер ровно один раз вызывает `CombatResolver.resolve_round(...)`, сохраняет `next_state`, переходит в `PRESENTING` и эмитит `round_resolved(result)`.
7. В `PRESENTING`:
   - `Presentation` сразу обновляет HP/SP и историю из `result.next_state` и запускает анимации по `result.events`;
   - по завершении анимаций (0.5–1.0 с) `Presentation` вызывает `controller.notify_presentation_finished()`;
   - если `Presentation` не вызвал метод (например, в headless-тесте или при пропуске анимации), контроллер автоматически завершает `PRESENTING` по таймеру `config.presentation_timeout_sec`;
   - исход боя и числа HP/SP **никогда не зависят** от завершения анимации;
   - затем переход в `FINISHED` (сигнал `duel_finished`) либо в `SELECTING` следующего раунда.

### 5.3. Публичный API и сигналы `DuelController`

```gdscript
# Сигналы (Application -> Presentation)
signal duel_started(state: DuelState, config: BalanceConfig)
signal phase_changed(new_phase: Phase, old_phase: Phase)
signal round_opened(round_index: int, available_player_actions: Array[StringName], duration_sec: float)
signal selection_timer_updated(time_left_sec: float, duration_sec: float)
signal player_action_locked(action_id: StringName)
signal round_resolved(result: RoundResult)
signal duel_finished(final_state: DuelState, outcome: DuelState.Outcome, end_reason: DuelState.EndReason)

# Команды и запросы (Presentation / Main / Tests -> Application)
func start_duel(
	fighter_a: CombatantState,
	fighter_b: CombatantState,
	config: BalanceConfig,
	bot: BotStrategy,
	bot_seed: int,
	duel_id: String = ""
) -> void

func submit_player_action(action_id: StringName) -> bool
func notify_presentation_finished() -> void

func get_phase() -> Phase
func get_state() -> DuelState
func get_available_player_actions() -> Array[StringName]
func get_selection_time_left() -> float
func get_selection_duration() -> float
```

*(Для детерминированных юнит- и интеграционных тестов `DuelController` также предоставит метод `step_time(delta: float) -> void`, вызываемый из `_process(delta)`, чтобы `tester` и `architect` могли проверять таймауты и фазы в headless-режиме без реального ожидания секунд!)*

---

## 6. Контракт Presentation и интеграция с `Main` (`src/presentation/`, владелец — `ui`)

1. **Точка входа экрана дуэли:** `src/presentation/screens/duel_screen.tscn` (скрипт `duel_screen.gd`, `class_name DuelScreen`, `extends Control`, `anchors_preset = Full Rect`).
2. **Привязка к контроллеру:** `Main` (`src/main.gd`) создаёт `DuelController`, загружает `content/balance/core_lab_balance.tres`, инстанцирует `DuelScreen` и вызывает:
   ```gdscript
   # Обязательный контракт DuelScreen для Main:
   signal rematch_requested
   func bind_controller(controller: DuelController) -> void
   ```
   `DuelScreen` подписывается на сигналы `controller` внутри `bind_controller`, а при нажатии игроком кнопки «Реванш / Ещё бой» после `duel_finished` эмитит `rematch_requested` — перезапуск новой дуэли (с новым `duel_id` и новым `bot_seed`) выполняет `Main`.
3. **Требования Portrait 9:16 (`720×1280`, `canvas_items` + `expand`):**
   - Вёрстка строго на `Control`-контейнерах и якорях, без жёстких пиксельных координат экрана.
   - Вертикальная компоновка: верх — HUD (раунд, таймер, HP/SP, статы и индикатор Ярости), центр — арена с двумя `DwarfView`-заглушками (4-слойная иерархия по `DEC-002`: `Legs`, `Torso`, `Head`, `FrontArm` + незеркалируемый `VFXRoot`), баннером причины исхода и историей раундов, низ — 3 крупные 1-тап кнопки (`Удар`, `Защита`, `Насмешка`, высота ≥ 88 px в 720×1280) с ценой SP прямо на кнопке.
   - Хоткеи `1` (`strike`), `2` (`guard`), `3` (`taunt`) вызывают тот же путь `controller.submit_player_action(...)` и работают только при разблокированном вводе.
   - Никакой критичной информации только в hover-тултипах.
   - Обновление HP/SP и истории происходит немедленно в обработчике `round_resolved(result)` из `result.next_state`; анимация не управляет логикой боя и по окончании вызывает `controller.notify_presentation_finished()`.

---

## 7. Контракт тестов (`tests/run_tests.gd`, владелец — `tester`)

- Единый headless-раннер: `godot --headless --path . --script res://tests/run_tests.gd`.
- Возвращает `exit code = 0`, если все проверки зелёные, и `exit code != 0` при любом падении.
- Владельцы пишут юнит-тесты в своих зонах:
  - `gameplay`: `tests/unit/combat/` и `tests/unit/ai/`
  - `architect`: `tests/unit/application/` (и `tests/unit/persistence/` на Этапе 3)
  - `tester`: раннер `tests/run_tests.gd` и `tests/integration/` (интеграционные тесты `DuelController` + `CombatResolver` + `RandomBotStrategy`, smoke-загрузка сцен).
- Соглашение по обнаружению/регистрации тест-наборов (явный список файлов или единый интерфейс `run_all() -> Dictionary`) фиксирует `tester` при создании `tests/run_tests.gd` — без сканирования `res://` в runtime игры.

---

## 8. Порядок расширения (не делать в Core Lab)

Следующие элементы **намеренно исключены** из контракта Core Lab и добавляются на последующих этапах по `docs/GDD.md` §13:
- Этап 2 (Variation): генерация 3 частей тела (Голова / Торс / Ноги), `ability_id` / 4-я кнопка активной способности, пассивы Головы/Ног, расширенные профили ботов.
- Этап 3 (Career): `CareerState` (3 победы / 3 поражения), наследование 1 части предка, версионированные сохранения в `user://`.
- Этап 4 (PvE MVP): сгенерированный арт-пайплайн, Зал предков, обучение, звук.
- Этап 5 (PvP): сетевой адаптер в `src/network/`.
