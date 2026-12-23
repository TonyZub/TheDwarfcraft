# Архитектурный контракт Этапа 5A: Асинхронные дуэли с «призраками» друзей (`stage5a-ghost-duels-contract.md`)

**Версия контракта:** `1.0` (`v0.6-ghost-pvp`)  
**Дата:** 2026-12-23  
**Владелец контракта:** `architect`  
**Потребители:** `gameplay` (`GhostChallenge`, `GhostCodec`, `GhostBotStrategy`), `architect` (`DuelTransport`, `LocalBotTransport`, `WebGhostLink`, `DuelController`, `Main`), `gdd` (RU/EN ключи в `content/l10n/strings.csv`), `ui` (`MainMenuScreen`, `RetirementScreen`, `HallOfAncestorsScreen`, `DuelScreen`), `tester` (сквозная интеграция и QA-отчёт).  
**Основание:** `docs/GDD.md` (§7.2, §9), `docs/DECISIONS.md` (`DEC-002`, `DEC-003`, `DEC-004`, `DEC-007`), `docs/architecture/l10n-contract.md`, утверждённый пользователем поэтапный план из `docs/inbox/manager/architect-pvp-analysis.md`.

---

## 1. Цели, границы и инварианты Этапа 5A

1. **Нулевая инфраструктура и вечная работоспособность (`DEC-004`):** обмен вызовами происходит через короткий переносимый код **`DC1-...`** или Web-ссылку **`?ghost=DC1-...`** — без сервера, без `Thread`, без `DirAccess` на `res://`, одинаково работает на Web HTML5 (itch.io / GitHub Pages), Android APK и Desktop Windows.
2. **Античит и честные `0 BP` статы:** код содержит только ID/индексы частей (`head`, `torso`, `legs`), метаданные истории и профиль привычек. Боевые характеристики (`HP`, `Strength`, `Charisma`, `Max SP`), активная способность и пассивы **всегда пересчитываются локально из `DwarfPartCatalog` и `BalanceConfig`** (`DwarfGenerator.build_profile(...)`). «Накрутить статы» в коде невозможно.
3. **Честная маркировка призрака (`GDD §7.2`):** на экране дуэли и в предпросмотре соперник явно подписан как **«Призрак: <Имя>»** / **«Ghost: <Name>»** — игра никогда не выдаёт ИИ-призрака за живого человека.
4. **Изоляция от карьеры игрока (`GHOST_DUEL`):** дуэль с призраком запускается в отдельном режиме и **никогда не изменяет** `CareerState`, счёт `W-L-D`, `ancestors` и файл `user://career_save.json`.
5. **Мгновенный вход по ссылке даже без сохранения:** если друг перешёл по Web-ссылке `?ghost=DC1-...` впервые (без `career_save.json`), игра открывает Главное меню с готовой карточкой-предпросмотром призрака и даёт в 1 тап подраться детерминированным гостевым дварфом, **не создавая** `career_save.json`.
6. **Полная локализация ENG / RUS (`l10n-contract.md`):** имена, прозвища, части, способности, пассивы, титулы и весь UI локализуются на языке получателя ссылки; код, созданный в RUS-клиенте, нативно отображается по-английски у ENG-друга и наоборот.
7. **Архитектурный шов под Этап 5B (`DuelTransport`):** `DuelController` получает ходы соперника через минимальный интерфейс `DuelTransport` (`LocalBotTransport` сейчас; на опциональном Шаге 5B — `WebSocketDuelTransport` к headless Godot на Windows VDS + Cloudflare HTTPS без переписывания `DuelScreen` и `CombatResolver`).

---

## 2. Доменная модель и кодек (`src/domain/ghost/`, владелец — `gameplay`)

Оба класса — чистые `RefCounted` без зависимостей от `Node`, `SceneTree`, `FileAccess`, `DisplayServer`, `JavaScriptBridge` и `TranslationServer`.

### 2.1. `GhostChallenge` (`src/domain/ghost/ghost_challenge.gd`)

```gdscript
class_name GhostChallenge
extends RefCounted

const SCHEMA_VERSION: int = 1
const OUTCOME_ACTIVE: StringName = &"active"
const OUTCOME_CHAMPION: StringName = &"champion"
const OUTCOME_RETIRED: StringName = &"retired"

var schema_version: int = SCHEMA_VERSION
var head_part_id: StringName = &""
var torso_part_id: StringName = &""
var legs_part_id: StringName = &""
var generation: int = 1
var wins: int = 0
var losses: int = 0
var draws: int = 0
var outcome: StringName = OUTCOME_ACTIVE
var title_id: StringName = &""
## Каноническое имя (как в DwarfProfile / AncestorRecord; в UI прогоняется через L10n.dwarf_display_name()).
var display_name: String = ""

## Квантованный профиль привычек игрока (0..100, целые числа):
var strike_pct: int = 34
var guard_pct: int = 33
var taunt_pct: int = 33
var ability_pct: int = 35
var block_skill_pct: int = 40
var taunt_skill_pct: int = 40

func clone() -> GhostChallenge
func build_dwarf_profile(catalog: DwarfPartCatalog, config: BalanceConfig) -> DwarfProfile
func get_dominant_style_code() -> StringName # &"style_torso" | &"style_head" | &"style_legs" | &"style_default"

static func from_career(career: CareerState) -> GhostChallenge
static func from_ancestor(record: AncestorRecord) -> GhostChallenge
```

#### Правила заполнения профиля привычек
- **`GhostChallenge.from_career(career: CareerState)`** (экран Пенсии и активная карьера — есть полный `CareerStats`):
  - `base_total = stats.strike_uses + stats.guard_uses + stats.taunt_uses`.
  - Если `base_total > 0`:
    - `strike_pct = clampi(int(round(100.0 * float(stats.strike_uses) / float(base_total))), 0, 100)`
    - `guard_pct = clampi(int(round(100.0 * float(stats.guard_uses) / float(base_total))), 0, 100)`
    - `taunt_pct = clampi(100 - strike_pct - guard_pct, 0, 100)`
  - Иначе: `34 / 33 / 33`.
  - `ability_pct = clampi(int(round(100.0 * float(stats.ability_uses) / float(maxi(1, stats.total_rounds)))), 0, 100)` (если `total_rounds == 0`, дефолт `35`).
  - `block_skill_pct = clampi(int(round(100.0 * float(stats.successful_blocks) / float(maxi(1, stats.guard_uses)))), 0, 100)` (если `guard_uses == 0`, дефолт `40`).
  - `taunt_skill_pct = clampi(int(round(100.0 * float(stats.successful_taunts) / float(maxi(1, stats.taunt_uses)))), 0, 100)` (если `taunt_uses == 0`, дефолт `40`).
- **`GhostChallenge.from_ancestor(record: AncestorRecord)`** (Зал предков — без изменения `career_save.json` v1):
  - Базовые доли определяются по `record.favorite_action`:
    - `CombatActions.STRIKE`: `strike=54, guard=22, taunt=24, ability=35, block_skill=40, taunt_skill=40`
    - `CombatActions.GUARD`: `strike=24, guard=52, taunt=24, ability=35, block_skill=65, taunt_skill=35`
    - `CombatActions.TAUNT`: `strike=24, guard=22, taunt=54, ability=35, block_skill=35, taunt_skill=65`
    - `&"ability"`: `strike=36, guard=30, taunt=34, ability=65, block_skill=45, taunt_skill=45`
    - Иное / `PASS`: `34 / 33 / 33`, `ability=35`, `block_skill=40`, `taunt_skill=40`.
  - Если `record.recommended_slot` указывает на другой слот, добавить мягкий сдвиг (`+8` к профильному действию слота с перебалансировкой до суммы `100`, чтобы характер предка читался точнее).
- **`build_dwarf_profile(catalog, config)`:**
  - Ищет части `head_part_id`, `torso_part_id`, `legs_part_id` строго через `catalog.find_part(...)` и проверяет совпадение слотов (`HEAD`/`TORSO`/`LEGS`).
  - Собирает профиль через `DwarfGenerator.build_profile(head, torso, legs, cfg, display_name, 0, ghost_dwarf_id)`, выставляет `profile.generation = maxi(1, generation)`.
  - При неполном каталоге или неизвестном `part_id` возвращает `null`.

---

### 2.2. `GhostCodec` (`src/domain/ghost/ghost_codec.gd`)

#### Бинарный формат кода `DC1-<Base64URL>` (21 байт → 32 символа!)

Префикс формата: **`DC1-`** + **Base64URL без `=` padding** (`+` → `-`, `/` → `_`, без `=`).  
Для 99.9% канонических дварфов длина полезной нагрузки — **21 байт**, итоговый код — **ровно 32 символа** (`DC1-` + 28 символов Base64URL, например `DC1-AQABAgABAwAABAEACwAkISMjKChb`).

| Байт(ы) | Поле | Тип | Описание и канонические таблицы (только дописывать в конец!) |
|---|---|---|---|
| `0` | `schema_version` | `uint8` | Строго `1` |
| `1` | `head_idx` | `uint8` | `0=head_bucket`, `1=head_bard`, `2=head_horned` |
| `2` | `torso_idx` | `uint8` | `0=torso_blacksmith`, `1=torso_brewer`, `2=torso_bouncer` |
| `3` | `legs_idx` | `uint8` | `0=legs_iron_boots`, `1=legs_slippers`, `2=legs_pegleg` |
| `4..5` | `generation` | `uint16` BE | `1..65535` |
| `6` | `wins` | `uint8` | `0..255` |
| `7` | `losses` | `uint8` | `0..255` |
| `8` | `draws` | `uint8` | `0..255` |
| `9` | `outcome_code` | `uint8` | `0=active`, `1=champion`, `2=retired` |
| `10` | `title_idx` | `uint8` | `0=none`, `1..11` в каноническом порядке `CareerEvaluator.TITLE_*` (см. ниже) |
| `11` | `first_name_idx` | `uint8` | `0..15` (`Торвальд..Гуннар`), `16` (`Дварф`), `255` = кастомное UTF-8 имя |
| `12` | `epithet_idx` | `uint8` | `0` = без прозвища, `1..18` (18 канонических прозвищ), `255` = кастомное UTF-8 имя |
| `13` | `strike_pct` | `uint8` | `0..100` |
| `14` | `guard_pct` | `uint8` | `0..100` |
| `15` | `taunt_pct` | `uint8` | `0..100` |
| `16` | `ability_pct` | `uint8` | `0..100` |
| `17` | `block_skill_pct` | `uint8` | `0..100` |
| `18` | `taunt_skill_pct` | `uint8` | `0..100` |
| *(опц.)* | `custom_name` | `uint8 len` + `UTF-8` | Присутствует **только** если `first_name_idx == 255` или `epithet_idx == 255`; `len <= 40`, очищается от управляющих символов (`< 0x20`) |
| `N-2..N-1` | `crc16` | `uint16` BE | **CRC-16/CCITT-FALSE** (`poly=0x1021`, `init=0xFFFF`) по всем байтам `[0 .. N-3]` |

**Канонический порядок `TITLE_IDS` (индексы `1..11`, индекс `0` = `&""`):**
1. `title_undefeated_champion`
2. `title_last_stand`
3. `title_stubborn_duelist`
4. `title_champion_torso`
5. `title_champion_head`
6. `title_champion_legs`
7. `title_bitter_zero`
8. `title_close_retirement`
9. `title_retired_torso`
10. `title_retired_head`
11. `title_retired_legs`

**Канонический порядок `FIRST_NAMES` (`0..16`):** `Торвальд`, `Брин`, `Гримнир`, `Дургин`, `Хальвор`, `Борин`, `Снорри`, `Ульфрик`, `Рагнар`, `Кнуд`, `Фрости`, `Бруни`, `Трод`, `Харальд`, `Скильд`, `Гуннар`, `Дварф`.  
**Канонический порядок `EPITHETS` (`1..18`, индекс `0` = `""`):** `Ведроголовый`, `Медный Лоб`, `Острослов`, `Краснобай`, `Рогатый`, `Твёрдолоб`, `Костолом`, `Железный Кулак`, `Пивовар`, `Хмельной`, `Вышибала`, `Бочкопуз`, `Железнопят`, `Тяжелоступ`, `В Тапках`, `Домосед`, `Деревяшка`, `Одноногий`.

#### Публичный API `GhostCodec`

```gdscript
class_name GhostCodec
extends RefCounted

const CODE_PREFIX: String = "DC1-"
const MAX_CUSTOM_NAME_BYTES: int = 40

const ERR_NONE: StringName = &""
const ERR_EMPTY_INPUT: StringName = &"empty_input"
const ERR_INVALID_FORMAT: StringName = &"invalid_format"
const ERR_UNSUPPORTED_VERSION: StringName = &"unsupported_version"
const ERR_BAD_CHECKSUM: StringName = &"bad_checksum"
const ERR_UNKNOWN_PART: StringName = &"unknown_part"
const ERR_CATALOG_INCOMPLETE: StringName = &"catalog_incomplete"

class DecodeResult extends RefCounted:
	var ok: bool = false
	var error_code: StringName = ERR_NONE
	var challenge: GhostChallenge = null
	var profile: DwarfProfile = null # пересчитан локально по 0 BP из каталога!
	var extracted_code: String = ""

static func encode(challenge: GhostChallenge) -> String
static func decode(
	raw_input: String,
	catalog: DwarfPartCatalog,
	config: BalanceConfig = null
) -> DecodeResult
static func extract_code_from_input(raw_input: String) -> String
static func crc16_ccitt(bytes: PackedByteArray, length: int = -1) -> int
```

#### Правила `extract_code_from_input(raw_input: String)`
Принимает **любой** из форматов:
1. Сырой код (`DC1-...`, с пробелами/переносами/кавычками вокруг).
2. Полную Web-ссылку (`https://example.com/dwarfcraft/?ghost=DC1-...&ref=tg` или `#ghost=DC1-...`).
3. Целое скопированное сообщение из мессенджера (`"Побей моего чемпиона! https://.../?ghost=DC1-..."` или `"Код: DC1-..."`) — ищет подстроку, начинающуюся с `DC1-` и состоящую из символов `[A-Za-z0-9_-]`.

#### Правила строгой валидации `decode(...)`
1. `catalog == null` или `not catalog.is_complete()` → `ERR_CATALOG_INCOMPLETE`.
2. Пустой ввод → `ERR_EMPTY_INPUT`.
3. Нет валидного токена `DC1-<base64url>` или битый Base64URL или длина < 21 байт → `ERR_INVALID_FORMAT`.
4. Проверка CRC-16 по всем байтам кроме последних 2 → при несовпадении `ERR_BAD_CHECKSUM` (отлавливает опечатки и подмену байтов).
5. `bytes[0] != 1` → `ERR_UNSUPPORTED_VERSION`.
6. Проверка индексов частей в канонических таблицах + наличие в `catalog.find_part(...)` и совпадение слотов (`HEAD`/`TORSO`/`LEGS`) → иначе `ERR_UNKNOWN_PART`.
7. Проверка `generation >= 1`, `outcome_code in [0..2]`, `title_idx <= 11`, все `*_pct <= 100`.
8. Локальный пересчёт `profile = challenge.build_dwarf_profile(catalog, cfg)` — гарантирует `0 BP` статы.

---

## 3. Стратегия ИИ призрака (`src/ai/ghost_bot_strategy.gd`, владелец — `gameplay`)

```gdscript
class_name GhostBotStrategy
extends BotStrategy

const STRATEGY_ID: StringName = &"ghost_bot"

func _init(p_challenge: GhostChallenge = null) -> void
func get_strategy_id() -> StringName # returns &"ghost_bot"
func get_challenge() -> GhostChallenge
func choose_action(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig,
	rng: RandomNumberGenerator
) -> StringName
```

### Логика выбора хода (детерминирована по `rng`, использует только публичный `DuelState`)
1. Берёт `available = CombatResolver.get_available_actions(state, actor_id, config)`. При пустом списке возвращает `&""`.
2. **Базовые веса** стартуют от привычек друга с защитным полом от тривиального спама:
   - `w_strike = maxi(8, challenge.strike_pct)`
   - `w_guard = maxi(8, challenge.guard_pct)`
   - `w_taunt = maxi(8, challenge.taunt_pct)`
3. **Экономика SP:**
   - Если у соперника `opp.stamina < strike_cost`: `w_guard = 0` (или `5`, если `challenge.block_skill_pct >= 60`, но не бессмысленная глухая защита против истощённого игрока).
   - Если у себя `me.stamina < strike_cost`: `strike` автоматически исключается фильтром `available`.
4. **Лёгкая 1-раундовая адаптация по стилю друга** (если `not state.history.is_empty()`):
   - Соперник прошлым ходом нанёс `STRIKE` и `challenge.block_skill_pct >= 40` → `w_guard += 20`.
   - Соперник прошлым ходом заблокировал мой `STRIKE` через `GUARD` и `challenge.taunt_skill_pct >= 40` → `w_taunt += 20`.
   - Соперник прошлым ходом прервал мою `TAUNT` ударом → `w_guard += 15` (если `block_skill_pct >= 35`), иначе `w_strike += 15`.
5. **Ситуативная активка (`me.ability_id`, если доступна):**
   - `throwing_axe`: `w_ab = maxi(10, challenge.ability_pct)` (+20 если соперник защищался прошлым ходом или у соперника `hp <= 22`).
   - `ale_gulp`: `0`, если `me.hp >= me.stats.max_hp` и `me.stamina >= me.stats.max_stamina - 5`; иначе `maxi(10, challenge.ability_pct)` (+25 при `me.hp * 2 <= me.stats.max_hp` или `me.stamina < strike_cost`).
   - `stone_stance`: `0`, если соперник не может бить (`opp.stamina < strike_cost`) и у него нет зарядов `throwing_axe`; иначе `maxi(10, challenge.ability_pct)` (+25 при `me.hp * 5 <= me.stats.max_hp * 2`).
6. Финальный выбор строго через `BotStrategy._pick_weighted(actions, weights, available, rng)` — гарантирует 100% легальный ход и воспроизводимость по `seed`.

---

## 4. Транспортный шов и платформа (`src/network/`, `src/application/`, `src/main.gd`, владелец — `architect`)

### 4.1. `DuelTransport` (`src/network/duel_transport.gd`) и `LocalBotTransport` (`src/network/local_bot_transport.gd`)

```gdscript
class_name DuelTransport
extends RefCounted

signal opponent_action_ready(round_index: int, action_id: StringName)
signal transport_error(error_code: StringName, message: String)

func get_transport_id() -> StringName
func is_remote() -> bool
func get_opponent_strategy_id() -> StringName
func get_opponent_display_name() -> String
func on_duel_started(initial_state: DuelState, config: BalanceConfig, opponent_actor_id: StringName) -> void
func request_opponent_action(state: DuelState, config: BalanceConfig) -> void
func send_player_action(command: ActionCommand) -> void
func poll(delta: float) -> void
func close() -> void
```

- **`LocalBotTransport` (`extends DuelTransport`):**
  - `_init(p_bot: BotStrategy = null, p_bot_seed: int = 0)`
  - Хранит `_bot` и `_rng` (засеянный `p_bot_seed`), на `request_opponent_action(state, config)` немедленно вызывает `_bot.choose_action(...)` с fallback на первый легальный ход и синхронно эмитит `opponent_action_ready(state.round_index, chosen)`.
  - `get_opponent_strategy_id()` возвращает `_bot.get_strategy_id()`.
  - `get_opponent_display_name()` возвращает имя профиля (`ProfileBotStrategy`), `"Случайный"` для `random`, `"Призрак"` для `ghost_bot` и т. д.
- **Задел под Этап 5B (`WebSocketDuelTransport` — НЕ реализуется в 5A):**
  - Подключится в `DuelController.start_duel_with_transport(...)` с `is_remote() == true`, `WebSocketPeer` в `poll(delta)` (без потоков), `wss://` к headless Godot на Windows VDS за Cloudflare HTTPS.

### 4.2. Расширение `DuelController` (`src/application/duel_controller.gd`)

- **100% обратная совместимость:** существующие `start_duel(...)` и `start_duel_from_profiles(...)` продолжают работать с прежней сигнатурой, создавая `LocalBotTransport.new(bot, bot_seed)` и делегируя в `start_duel_with_transport(...)`.
- **Новые методы:**
  - `start_duel_with_transport(fighter_a, fighter_b, config, transport: DuelTransport, duel_id: String = "") -> void`
  - `start_duel_from_profiles_with_transport(player_profile, opponent_profile, config, transport: DuelTransport, duel_id: String = "") -> void`
  - `get_transport() -> DuelTransport`
- В `step_time(delta)` при активном транспорте вызывается `_transport.poll(delta)`.
- В `reset_to_idle()` и `_finish_duel()` вызывается `_transport.close()`.

### 4.3. `WebGhostLink` (`src/network/web_ghost_link.gd`)

Безопасный платформенный хелпер URL (никаких ошибок на Desktop/Android/headless):
```gdscript
class_name WebGhostLink
extends RefCounted

const QUERY_PARAM: String = "ghost"
static var test_url_override: String = "" # для юнит/интеграционных тестов

## Возвращает "https://host/path?ghost=DC1-..." в Web-сборке (или при test_url_override),
## иначе возвращает чистый код "DC1-..." (Desktop / Android / headless).
static func build_share_text(code: String) -> String

## Извлекает параметр ?ghost=... или #ghost=... из текущего URL браузера (через JavaScriptBridge на Web)
## или из test_url_override; на Desktop/Android/headless возвращает "".
static func read_initial_ghost_param() -> String

## Чистый парсер URL (удобен для юнит-тестов на любых ОС).
static func extract_ghost_param_from_url(url: String) -> String
```
- Вызов `JavaScriptBridge.eval(...)` выполняется **строго** при `OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge")`.

### 4.4. Расширение `Main` (`src/main.gd`) — режим `GHOST_DUEL`

- Отдельный флаг состояния дуэли `_is_ghost_duel_active: bool = false` и `_active_ghost_challenge: GhostChallenge = null` (при этом `_active_mode` и `_dynasty` **не разрушаются**).
- **Инвариант безопасности карьеры:** в `_on_controller_duel_finished(...)` при `_is_ghost_duel_active == true` проигрывается SFX победы/поражения, и функция делает немедленный `return` — `CareerService.record_duel()` и `_persist_dynasty()` **не вызываются**!
- **Герой игрока в дуэли с призраком:**
  - Если есть активный герой в `_dynasty.active_career.profile` → используется его клон (игрок дерётся своим текущим дварфом).
  - Если сохранения ещё нет (друг открыл ссылку впервые) → генерируется гостевой дварф (`_get_showcase_profile()`), без записи `user://career_save.json`.
- **Публичный API `Main`:**
  - `is_ghost_duel_active() -> bool`
  - `get_active_ghost_challenge() -> GhostChallenge`
  - `build_ghost_code_for_active_career() -> String`
  - `build_ghost_code_for_ancestor(record: AncestorRecord) -> String`
  - `copy_ghost_challenge(code: String) -> String` (строит `WebGhostLink.build_share_text(code)`, вызывает `DisplayServer.clipboard_set(...)` вне `headless`, проигрывает `SFX_UI_TAP`, возвращает скопированную строку)
  - `parse_ghost_challenge(raw_input: String) -> GhostCodec.DecodeResult`
  - `start_ghost_duel(challenge: GhostChallenge, bot_seed: int = -1) -> bool`
  - `start_ghost_duel_from_input(raw_input: String, bot_seed: int = -1) -> GhostCodec.DecodeResult`
  - `rematch_ghost_duel(bot_seed: int = -1) -> bool`
- **Обработка `rematch_requested` от `DuelScreen`:** если `_is_ghost_duel_active`, запускает `rematch_ghost_duel()`; иначе — штатный `start_new_duel()`.
- **Обработка `open_main_menu()`:** сбрасывает `_is_ghost_duel_active = false`, очищает контекст призрака на `DuelScreen`.
- **Запуск с Web-ссылкой `?ghost=DC1-...`:** в `_boot_main_menu_mode()` читает `WebGhostLink.read_initial_ghost_param()`; если параметр не пуст, парсит через `parse_ghost_challenge(...)` и сразу вызывает `_main_menu_screen.open_ghost_dialog(param, res.challenge, res.error_code)` поверх Главного меню (аудио-разблокировка браузера сохраняется при тапе «В бой!»).

---

## 5. Контракты Presentation (`src/presentation/screens/`, владелец — `ui`)

Все новые элементы — Portrait `9:16` (`720×1280`), стиль Вариант A (`DEC-001`), 100% через `L10n.t()` / `L10n.tf()` / `L10n.dwarf_display_name()` (никаких зашитых русских/английских строк).

### 5.1. `MainMenuScreen` (`main_menu_screen.tscn` / `.gd`)
- **Новые сигналы:**
  - `ghost_duel_requested(raw_input: String)` (или прямое открытие/валидация через `GhostCodec` + передача в `Main`) — чтобы `MainMenuScreen` мог показывать превью в реальном времени при вставке текста, экран может валидировать превью через `GhostCodec.decode(raw_input, catalog, config)` (или делегировать `Main` через сигнал `ghost_preview_requested` / переданный `catalog`). **Рекомендация:** добавить опциональный метод `set_ghost_catalog(catalog: DwarfPartCatalog, config: BalanceConfig)` (вызывается `Main` при монтировании) и сигнал **`ghost_duel_requested(challenge: GhostChallenge)`** — тогда превью карточки в диалоге обновляется мгновенно при вводе/вставке без лишних кругов сигналов!
- **Новые узлы:**
  - `%GhostDuelButton` (`Button`, под «Зал предков», текст `UI_GHOST_MENU_BTN`)
  - `%GhostChallengeOverlay` (`ColorRect` / `Control`, скрыт по умолчанию) + `%GhostChallengeCard`:
    - `%GhostDialogTitleLabel` (`UI_GHOST_DIALOG_TITLE`)
    - `%GhostCodeInput` (`LineEdit`, placeholder `UI_GHOST_INPUT_PLACEHOLDER`)
    - `%PasteGhostButton` (`Button`, `UI_GHOST_BTN_PASTE`, вставляет из `DisplayServer.clipboard_get()`)
    - `%GhostErrorLabel` (`Label`, скрыт когда валидно/пусто)
    - `%GhostPreviewCard` (`PanelContainer`, видим когда код валиден): `%GhostPreviewDwarfView` (`DwarfView`, 4 слоя), `%GhostPreviewNameLabel` (`UI_GHOST_NAME_PREFIX`), `%GhostPreviewMetaLabel` (`Пок. #N · WВ–LП · Титул`), `%GhostPreviewPartsLabel`
    - `%StartGhostDuelButton` (`Button`, `UI_GHOST_BTN_FIGHT`, активна только при валидном превью)
    - `%CloseGhostOverlayButton` (`Button`, `UI_GHOST_BTN_CLOSE` + `Escape`)
- **Новый метод:** `open_ghost_dialog(prefill_input: String = "", preview_challenge: GhostChallenge = null, error_code: StringName = &"") -> void`.

### 5.2. `RetirementScreen` (`retirement_screen.tscn` / `.gd`)
- **Новый сигнал:** `share_ghost_requested` (или `share_ghost_requested(career: CareerState)` — без аргументов достаточно, т. к. `Main` владеет `_dynasty.active_career`). Используем **`signal share_ghost_requested`**.
- **Новые узлы:**
  - `%ChallengeFriendButton` (`Button`, компактная вторичная кнопка рядом/над «Передать потомку», текст `UI_GHOST_BTN_CHALLENGE`)
  - `%CopyToastLabel` (`Label`, скрыт по умолчанию; после тапа на ~2.0 с показывает `UI_GHOST_COPIED_TOAST`, метод `show_copy_toast()`).

### 5.3. `HallOfAncestorsScreen` (`hall_of_ancestors_screen.tscn` / `.gd`)
- **Новый сигнал:** `share_ancestor_ghost_requested(record: AncestorRecord)`.
- **Новые узлы (внутри карточки выбранного предка):**
  - `%ChallengeAncestorButton` (`Button`, текст `UI_GHOST_BTN_CHALLENGE`)
  - `%CopyToastLabel` (`Label`, метод `show_copy_toast()`).

### 5.4. `DuelScreen` (`duel_screen.tscn` / `.gd`)
- **Новый метод:** `set_ghost_context(challenge: GhostChallenge) -> void` (вызывается `Main` при старте `GHOST_DUEL` и с `null` при обычной дуэли).
- **Поведение при `challenge != null`:**
  - Имя соперника в карточке: `L10n.tf(&"UI_GHOST_OPPONENT_NAME", [L10n.dwarf_display_name(challenge.display_name)], "Призрак: %s")` (`GDD §7.2`).
  - Бейдж стиля бота на карточке соперника: `L10n.tf(&"UI_GHOST_OPPONENT_BADGE", [challenge.generation, challenge.wins, challenge.losses], "Призрак · Пок. #%d · %dВ–%dП")`.
  - Скрыты `%CareerBadgePanel`, `%HeaderRerollButton`, `%NewDwarfButton`, `%RetirementButton`.
  - На `FinishOverlay`:
    - Подзаголовок результата включает пометку `UI_GHOST_FINISH_NOTE` («Дружеский бой с призраком — карьера не изменена»).
    - Кнопка `%RematchButton` имеет текст `UI_GHOST_BTN_REMATCH` («РЕВАНШ  [Enter]»), эмитит `rematch_requested`.
    - Кнопка `%FinishMenuButton` (или видимая кнопка возврата в меню на оверлее финала) эмитит `menu_requested`.

---

## 6. Реестр новых ключей локализации (`content/l10n/strings.csv`, владелец — `gdd`)

Все ключи добавляются в конец `res://content/l10n/strings.csv` (соблюдая правила `docs/architecture/l10n-contract.md` §5):

| Ключ | Плейсхолдеры | `ru` | `en` (ориентир) |
|---|---|---|---|
| `BOT_GHOST_NAME` | — | `Призрак` | `Ghost` |
| `UI_GHOST_MENU_BTN` | — | `Дуэль с призраком` | `Ghost Duel` |
| `UI_GHOST_BTN_CHALLENGE` | — | `Бросить вызов другу` | `Challenge a Friend` |
| `UI_GHOST_COPIED_TOAST` | — | `Код вызова скопирован!` | `Challenge code copied!` |
| `UI_GHOST_DIALOG_TITLE` | — | `Дуэль с призраком друга` | `Friend's Ghost Duel` |
| `UI_GHOST_DIALOG_HINT` | — | `Вставь код DC1-... или ссылку от друга. Бой не влияет на твою карьеру.` | `Paste a friend's DC1-... code or link. This duel won't affect your career.` |
| `UI_GHOST_INPUT_PLACEHOLDER` | — | `Код DC1-... или ссылка` | `DC1-... code or link` |
| `UI_GHOST_BTN_PASTE` | — | `Из буфера` | `Paste` |
| `UI_GHOST_BTN_FIGHT` | — | `В БОЙ!  [Enter]` | `FIGHT!  [Enter]` |
| `UI_GHOST_BTN_CLOSE` | — | `Закрыть` | `Close` |
| `UI_GHOST_OPPONENT_NAME` | `%s` (name) | `Призрак: %s` | `Ghost: %s` |
| `UI_GHOST_OPPONENT_BADGE` | `%d, %d, %d` (gen, W, L) | `Призрак · Пок. #%d · %dВ–%dП` | `Ghost · Gen #%d · %dW–%dL` |
| `UI_GHOST_PREVIEW_META` | `%d, %d, %d, %s` (gen, W, L, title) | `Пок. #%d · %dВ–%dП · %s` | `Gen #%d · %dW–%dL · %s` |
| `UI_GHOST_PREVIEW_HABITS` | `%d, %d, %d` (strike%, guard%, taunt%) | `Стиль: Удар %d%% · Защита %d%% · Насм. %d%%` | `Style: Strike %d%% · Guard %d%% · Taunt %d%%` |
| `UI_GHOST_FINISH_NOTE` | — | `Бой с призраком · карьера не изменена` | `Ghost duel · career unchanged` |
| `UI_GHOST_BTN_REMATCH` | — | `РЕВАНШ  [Enter]` | `REMATCH  [Enter]` |
| `UI_GHOST_BTN_BACK_MENU` | — | `В МЕНЮ` | `MAIN MENU` |
| `GHOST_ERR_EMPTY_INPUT` | — | `Вставь код DC1-... или ссылку` | `Paste a DC1-... code or link` |
| `GHOST_ERR_INVALID_FORMAT` | — | `Неверный формат кода (нужен DC1-...)` | `Invalid code format (expected DC1-...)` |
| `GHOST_ERR_UNSUPPORTED_VERSION` | — | `Код создан в другой версии игры` | `Code was created in another game version` |
| `GHOST_ERR_BAD_CHECKSUM` | — | `Код повреждён или скопирован не полностью` | `Code is damaged or incomplete` |
| `GHOST_ERR_UNKNOWN_PART` | — | `В коде указана неизвестная часть дварфа` | `Code references an unknown dwarf part` |
| `GHOST_ERR_CATALOG_INCOMPLETE` | — | `Каталог частей не загружен` | `Part catalog is not loaded` |

---

## 7. Параллельные волны реализации Этапа 5A

| Волна | Роль | Объём работы | Зависимости |
|---|---|---|---|
| **0 (закрыто в #39)** | `architect` | Этот контракт `docs/architecture/stage5a-ghost-duels-contract.md` | `l10n-contract.md`, `architect-pvp-analysis.md` |
| **A (параллельно)** | `gameplay` | `src/domain/ghost/ghost_challenge.gd`, `src/domain/ghost/ghost_codec.gd`, `src/ai/ghost_bot_strategy.gd` + юнит-тесты `tests/unit/ghost/test_ghost_codec.gd` и `tests/unit/ai/test_ghost_bot_strategy.gd` (roundtrip 32-char `DC1-...`, извлечение из URL и текста мессенджера, CRC-16, античит `0 BP`, детерминизм и легальность `GhostBotStrategy`) | Волна 0 |
| **A (параллельно)** | `gdd` | Добавить 23 новых ключа из §6 в `content/l10n/strings.csv`, прогнать `godot --headless --path . --import`, закоммитить `.csv` + `.import` + `.translation` | Волна 0 |
| **B (после `gameplay`)** | `architect` | `src/network/duel_transport.gd`, `src/network/local_bot_transport.gd`, `src/network/web_ghost_link.gd`, интеграция `DuelTransport` в `DuelController`, режим `GHOST_DUEL` и URL-автооткрытие `?ghost=` в `Main` (с гарантией сохранности `career_save.json`), юнит-тесты `tests/unit/application/test_ghost_duel.gd` | Волна A (`gameplay`) |
| **B (после `gameplay` + `gdd`)** | `ui` | Кнопка «Бросить вызов другу» + тост на `RetirementScreen` и `HallOfAncestorsScreen`, кнопка «Дуэль с призраком» + `%GhostChallengeOverlay` с превью-карточкой на `MainMenuScreen`, режим призрака в `DuelScreen` («Призрак: <Имя>», «Реванш» / «В меню») | Волна A (`gameplay`, `gdd`) |
| **C (после B)** | `tester` | Сквозной интеграционный тест `tests/integration/test_stage5a_ghost_duel_flow.gd` (генерация кода из Пенсии и Зала → вставка в Меню → `?ghost=` автопревью → битый код → полный бой с призраком + реванш → `career_save.json` не тронут → проверка RU/EN без сырых ключей) и QA-отчёт Этапа 5A | Волна B (`architect`, `ui`) |

---

## 8. Задел на опциональный Этап 5B (НЕ делать в 5A)

- Реализация `WebSocketDuelTransport` (`wss://` к headless Godot 4.8 на Windows VDS пользователя за Cloudflare HTTPS) с приватными 4-значными комнатами (`?room=ABCD`), `session_token` и 25-секундным окном реконнекта (защита от сворачивания браузера на мобилке).
- Доска призраков сообщества (Cloudflare Workers + KV) или публичный рейтинг — вне скоупа 5A.
