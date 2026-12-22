# Архитектурный контракт Этапа 4 (`PvE MVP`, `v0.5-pve-mvp`)

**Статус:** рабочий архитектурный контракт Этапа 4 (развитие [stage3-career-contract.md](stage3-career-contract.md))  
**Дата:** 2026-12-22  
**Версия:** `0.5-pve-mvp` (боевое ядро `v0.3-variation` и домен карьеры `v0.4-career` не меняются)  
**Источники правды:**
- `docs/gdd/stage4-pve-mvp.md` — UX-структура, тексты Главного меню, 1-экранная памятка правил, Зал предков и карта 10 SFX;
- `docs/DECISIONS.md` (`DEC-001`–`DEC-007`);
- `docs/architecture/stage3-career-contract.md` (контракт Career, `CareerSaveStore`, `Main` и изоляция `user://`).

> **Цель документа:** зафиксировать навигацию `MAIN_MENU / HALL_OF_ANCESTORS / BIRTH / DUEL / RETIREMENT` + `RulesOverlay`, слой настроек `user://settings.json`, процедурный `AudioSfxManager` (0 КБ аудио-ассетов), контракты новых экранов и фона таверны `tavern_arena.png`, а также конфигурацию однопоточного Web-экспорта `export_presets.cfg` — с полной совместимостью с Web/APK и сохранением 100% зелёных существующих 98 тестов.

---

## 1. Границы слоёв, Web/APK-инварианты и обратная совместимость 98 тестов

### 1.1. Карта слоёв Этапа 4

```text
Presentation (src/presentation/screens/, ui) ◄─── Arena BG (assets/arenas/tavern_arena.png, art)
  MainMenuScreen · HallOfAncestorsScreen · RulesOverlay · BirthScreen · DuelScreen · RetirementScreen
        │ сигналы навигации и команд
        ▼
Application (src/main.gd + src/application/, architect)
  Main (навигация) · DuelController (пауза / reset_to_idle) · AudioSfxManager (процедурный PCM)
        │                          │                          │
        ▼                          ▼                          ▼
Persistence (architect)     Domain Career (gameplay)    Domain Combat/Gen + AI (gameplay)
  CareerSaveStore             (без изменений)             (без изменений)
  SettingsStore (user://settings.json)
```

Ключевые архитектурные правила:
1. **`src/domain/` (`gameplay`) в Этапе 4 не меняется:** боевая логика, генератор и карьера полностью готовы.
2. **Без Autoload-синглтонов:** `DuelController` и `AudioSfxManager` создаются и связываются явно в `Main` (`src/main.gd`), без глобальных синглтонов и EventBus.
3. **Разделение сохранений (`DEC-004`):** прогресс династии живёт в `user://career_save.json` (`CareerSaveStore`), настройки звука — в отдельном `user://settings.json` (`SettingsStore`), чтобы сброс «Новая династия» не сбрасывал `sound_enabled`. Оба файла строго под `user://`, без `Thread`, с немедленным `FileAccess.close()`.
4. **Нулевой вес аудио в `.pck`:** `AudioSfxManager` синтезирует 10 коротких 16-bit PCM буферов (`AudioStreamWAV`) в памяти чистым GDScript — `0 КБ` сторонних аудио-ассетов, полная поддержка Web Autoplay policy (воспроизведение после первого пользовательского ввода) и headless-безопасность.
5. **Ноль `DirAccess` по `res://`:** все новые сцены и фон арены загружаются по явным константам путей `res://` через `ResourceLoader.exists(...)` + `ResourceLoader.load(...)` с безопасным fallback.

### 1.2. Обратная совместимость 98 существующих тестов

Чтобы все 98 существующих тестов (`Core Lab`, `Stage 2 Variation`, `Stage 3 Career`, `Smoke`) оставались зелёными на всех волнах Этапа 4:

| Режим `Main.forced_mode` | Поведение при `_ready()` | Затрагивает `user://`? | Какие тесты используют |
|---|---|---|---|
| `AppMode.AUTO` (реальный запуск) | Если существует `main_menu_screen.tscn` и `not skip_main_menu` → открывает **`ScreenState.MAIN_MENU`** (загружает `SettingsStore` и существующий `CareerSaveStore` **без** перезаписи). Пока `main_menu_screen.tscn` ещё не создан `ui` → ведёт себя как в Этапе 3 (`CAREER`). | Да (через `test_save_path_override` и `test_settings_path_override` в раннере!) | Реальная игра, `test_main_smoke.gd`, новый `test_stage4_pve_mvp_flow.gd` |
| `AppMode.CAREER` | Прямой вход в карьеру (`BIRTH` / `DUEL` / `RETIREMENT`) **без** `MAIN_MENU`. | Да (если `persistence_enabled == true`) | Юнит-тесты `test_duel_controller.gd` (уже ставят `AppMode.CAREER`!) и `test_stage3_career_flow.gd` (в Волне C добавится 1 строка `main_node.forced_mode = Main.AppMode.CAREER`) |
| `AppMode.VARIATION` | Прямой вход в `DUEL` Stage 2 (с рероллом, без карьеры). | Нет (`persistence_enabled = false`) | `test_stage2_variation_flow.gd`, юнит-тесты Variation |
| `AppMode.CORE_LAB` | Прямой вход в `DUEL` Core Lab (`75 HP / 40 SP`). | Нет | `test_core_lab_duel_flow.gd` |

Дополнительно в `tests/run_tests.gd` (`tester`, Волна C) рядом с `CareerSaveStore.test_save_path_override` добавляется изоляция `SettingsStore.test_settings_path_override = "user://test_runner_settings.json"` с очисткой между тестами и после прогона — реальные `user://career_save.json` и `user://settings.json` игрока никогда не затрагиваются автотестами.

---

## 2. Настройки (`src/persistence/settings_store.gd`, владелец — `architect`)

Файл сохранения: **`user://settings.json`** (`schema_version = 1`).  
Юнит-тесты владельца: `tests/unit/persistence/test_settings_store.gd`.

```gdscript
class_name SettingsStore
extends RefCounted

const SCHEMA_VERSION: int = 1
const DEFAULT_SETTINGS_PATH: String = "user://settings.json"

## Перекрывает DEFAULT_SETTINGS_PATH во время автотестов.
static var test_settings_path_override: String = ""

class SettingsData extends RefCounted:
	var schema_version: int = 1
	var sound_enabled: bool = true
	var sfx_volume: float = 0.8 # [0.0..1.0]

	func clone() -> SettingsData
	func to_dict() -> Dictionary
	static func from_dict(data: Dictionary) -> SettingsData

func _init(p_path: String = "") -> void
func get_settings_path() -> String
func has_settings() -> bool
func load_settings() -> SettingsData # при NOT_FOUND или битом JSON безопасно возвращает дефолт (sound_enabled = true)
func save_settings(data: SettingsData) -> Error # атомарная запись .tmp -> rename под user:// + немедленный close()
func delete_settings() -> Error
```

JSON-схема `user://settings.json`:
```json
{
	"schema_version": 1,
	"sound_enabled": true,
	"sfx_volume": 0.8
}
```

Правила безопасности:
- Принимаются только пути под `user://` без `..` (иначе `ERR_INVALID_PARAMETER`).
- При отсутствии файла, повреждённом JSON или неверной `schema_version` `load_settings()` **не падает**, возвращает свежий `SettingsData.new()` (`sound_enabled = true`, `sfx_volume = 0.8`).

---

## 3. Процедурный звук (`src/application/audio_sfx_manager.gd`, владелец — `architect`)

Класс: `class_name AudioSfxManager`, `extends Node`.  
Юнит-тесты владельца: `tests/unit/application/test_audio_sfx_manager.gd`.

### 3.1. Константы 10 SFX-кодов (строго по `docs/gdd/stage4-pve-mvp.md` §5.1)

```gdscript
const SFX_UI_TAP: StringName = &"ui_tap"
const SFX_STRIKE_HIT: StringName = &"strike_hit"
const SFX_STRIKE_CLASH: StringName = &"strike_clash"
const SFX_GUARD_BLOCK: StringName = &"guard_block"
const SFX_TAUNT_HIT: StringName = &"taunt_hit"
const SFX_THROWING_AXE: StringName = &"throwing_axe"
const SFX_ALE_GULP: StringName = &"ale_gulp"
const SFX_STONE_STANCE: StringName = &"stone_stance"
const SFX_VICTORY: StringName = &"victory"
const SFX_DEFEAT: StringName = &"defeat"

const ALL_SFX_IDS: Array[StringName] = [
	SFX_UI_TAP, SFX_STRIKE_HIT, SFX_STRIKE_CLASH, SFX_GUARD_BLOCK,
	SFX_TAUNT_HIT, SFX_THROWING_AXE, SFX_ALE_GULP, SFX_STONE_STANCE,
	SFX_VICTORY, SFX_DEFEAT,
]
```

### 3.2. Публичный API и инварианты

```gdscript
const MIX_RATE: int = 22050
const PLAYER_POOL_SIZE: int = 4

func set_enabled(enabled: bool) -> void
func is_enabled() -> bool
func set_volume_linear(volume: float) -> void # clampf(volume, 0.0, 1.0)
func get_volume_linear() -> float

func unlock_audio() -> void # также вызывается автоматически в _input при первом mouse/touch/key press
func is_audio_unlocked() -> bool

func play_sfx(sfx_id: StringName) -> bool
func play_for_round_result(result: RoundResult) -> StringName # возвращает выбранный sfx_id (или &"" для тишины)
func play_for_duel_outcome(outcome: DuelState.Outcome) -> StringName # WINNER_A -> victory, WINNER_B -> defeat, DRAW -> &""

func get_or_build_stream(sfx_id: StringName) -> AudioStreamWAV # 16-bit mono PCM, кэшируется в памяти
func get_last_played_sfx() -> StringName # для детерминированных юнит-тестов

static func resolve_round_sfx_id(result: RoundResult) -> StringName
static func resolve_duel_outcome_sfx_id(outcome: DuelState.Outcome) -> StringName
```

Инварианты реализации:
1. **Формат буфера:** `AudioStreamWAV.FORMAT_16_BITS`, `stereo = false`, `mix_rate = 22050`, `loop_mode = AudioStreamWAV.LOOP_DISABLED`. Размер `data` строго чётный (`samples * 2` байт), мягкая огибающая attack/decay (без клиппинга и щелчков), детерминированный локальный RNG для шумовой компоненты.
2. **Web Autoplay (`DEC-004`):** в `_input(event)` первый `InputEventMouseButton` (pressed), `InputEventScreenTouch` (pressed) или `InputEventKey` (pressed) вызывает `unlock_audio()`. На Web (`OS.has_feature("web")`) `play_sfx(...)` не запускает плеер до `is_audio_unlocked() == true`.
3. **Headless-безопасность:** при `DisplayServer.get_name() == "headless"` менеджер валидирует `sfx_id`, строит/кэширует `AudioStreamWAV`, обновляет `last_played_sfx` (если `enabled`), и безопасно пропускает `AudioStreamPlayer.play()` без ошибок/спама в `Dummy` audio driver.
4. **Анти-каша приоритета (`resolve_round_sfx_id`, `stage4-pve-mvp.md` §5.2):**
   1. Активные способности с контр-приоритетом: `stone_stance` (блок или `stone_stance_wasted`) / `throwing_axe` (попадание, пробитие блока, прерывание `taunt`/`ale_gulp` — **не** когда заблокирован `stone_stance` и **не** когда прерван `strike`) / `ale_gulp` (успешное лечение/SP/игнор насмешки — **не** когда прерван `strike` или `throwing_axe`). При `throwing_axe` vs `throwing_axe` (`REASON_THROWING_AXE_CLASH`) → `strike_clash`.
   2. `guard_block` (`REASON_GUARD_BLOCKS_STRIKE` / `REASON_GUARD_COUNTER`).
   3. `strike_clash` (`REASON_STRIKE_CLASH` / `REASON_THROWING_AXE_CLASH`).
   4. `strike_hit` (`REASON_STRIKE_HIT` / `REASON_STRIKE_INTERRUPTS_*`).
   5. `taunt_hit` (`REASON_TAUNT_HIT` / `REASON_TAUNT_CLASH`).
   6. Иначе `&""` (пустой раунд без громких эффектов).
   *(Если в этом раунде дуэль завершилась победой или поражением, `Main` / `AudioSfxManager` проигрывает `victory`/`defeat` отдельно — при `DRAW` победный/проигрышный джингл не звучит.)*

---

## 4. Расширение Application (`DuelController` и `Main`, владелец — `architect`)

### 4.1. Минимальное расширение `DuelController` (`src/application/duel_controller.gd`)

Обратно совместимо со всеми 98 тестами. Добавляются 3 метода для паузы при `RulesOverlay` и чистого выхода в `MainMenu`:

```gdscript
func set_paused(paused: bool) -> void
func is_paused() -> bool
func reset_to_idle() -> void
```

Инварианты:
- Пока `is_paused() == true`:
  - `set_process(false)` — таймер не тикает в `_process`;
  - `step_time(delta)` игнорирует тик (защита от `pass`-таймаута во время чтения `RulesOverlay` и в headless-тестах!);
  - `submit_player_action(action_id)` возвращает `false` (ввод кнопок и хоткеев боя под оверлеем заблокирован!).
- При `set_paused(false)`: `_process` возобновляется (если фаза `SELECTING` или `PRESENTING`), отсчёт продолжается строго с оставшегося `_selection_time_left_sec`.
- `reset_to_idle()`: сбрасывает `_paused = false`, `_pending_*`, таймеры, `_initial_state = null`, `_round_results.clear()`, `_state = null`, `_finished_emitted = false`, переводит в `Phase.IDLE` (используется при возврате в `MainMenu` из незавершённой дуэли без записи в `CareerStats`).

### 4.2. Расширение `Main` (`src/main.gd`)

Новые константы сцен:
```gdscript
const MAIN_MENU_SCENE_PATH: String = "res://src/presentation/screens/main_menu_screen.tscn"
const HALL_OF_ANCESTORS_SCENE_PATH: String = "res://src/presentation/screens/hall_of_ancestors_screen.tscn"
const RULES_OVERLAY_SCENE_PATH: String = "res://src/presentation/screens/rules_overlay.tscn"
```

Расширенный `ScreenState` (существующие имена сохранены):
```gdscript
enum ScreenState {
	FALLBACK,
	MAIN_MENU,
	BIRTH,
	DUEL,
	RETIREMENT,
	HALL_OF_ANCESTORS,
}
```

Дополнительные свойства для тестов (до `add_child`):
```gdscript
var skip_main_menu: bool = false
var settings_path: String = "" # если пусто -> SettingsStore.test_settings_path_override -> user://settings.json
```

**Жизненный цикл `Main` в Этапе 4 (`AppMode.AUTO` при наличии `main_menu_screen.tscn`):**
1. Загружает `_settings_store = SettingsStore.new(settings_path)` → `_settings = _settings_store.load_settings()`.
2. Создаёт `_sfx = AudioSfxManager.new(); add_child(_sfx)`, применяет `_sfx.set_enabled(_settings.sound_enabled)` и `_sfx.set_volume_linear(_settings.sfx_volume)`.
3. Подключает `_controller.player_action_locked`, `_controller.round_resolved`, `_controller.duel_finished` к `_sfx` (звук срабатывает централизованно без дублирования в экранах!).
4. Монтирует экраны (`DuelScreen`, `BirthScreen`, `RetirementScreen`, `MainMenuScreen`, `HallOfAncestorsScreen`) и верхний оверлей `RulesOverlay` (всегда последним дочерним узлом поверх всех экранов, скрыт по умолчанию).
5. Загружает существующую `_dynasty` из `CareerSaveStore` (если `persistence_enabled` и файл есть; при битом файле бэкап `.corrupt.json` уже создаётся, `_dynasty` остаётся `null` — на Главном меню игрок видит «Начать династию»). **В отличие от Stage 3, при открытии `MAIN_MENU` без сохранения файл `career_save.json` не создаётся до нажатия «Начать династию»!**
6. Открывает `ScreenState.MAIN_MENU` и вызывает `main_menu.show_menu(_dynasty, showcase_profile, _settings.sound_enabled)`.

**Публичные методы `Main` для экранов и тестов:**
- `get_audio_sfx_manager() -> AudioSfxManager`
- `get_settings_store() -> SettingsStore`
- `is_sound_enabled() -> bool`
- `set_sound_enabled(enabled: bool) -> void` (обновляет `_sfx`, сохраняет `user://settings.json`, синхронизирует `set_sound_enabled` в `MainMenuScreen` и `DuelScreen`)
- `open_main_menu() -> void` (если идёт незавершённая дуэль — вызывает `_controller.reset_to_idle()`, закрывает `RulesOverlay`, обновляет `MainMenuScreen.show_menu(...)`, переключает на `ScreenState.MAIN_MENU`)
- `continue_dynasty() -> void` (нет `_dynasty` → `start_new_dynasty()`; `is_finished()` → `open_retirement_screen()`; `duels_played == 0` → `_show_birth_screen()`; иначе → `_start_career_duel()`)
- `open_hall_of_ancestors() -> void` (передаёт `_dynasty.ancestors` или `[]`, `_part_catalog`, `_balance_config` в `HallOfAncestorsScreen`, переключает на `ScreenState.HALL_OF_ANCESTORS`)
- `open_rules_overlay() -> void` (показывает `RulesOverlay`, вызывает `_controller.set_paused(true)`)
- `close_rules_overlay() -> void` (скрывает `RulesOverlay`, вызывает `_controller.set_paused(false)`)
- `is_rules_overlay_open() -> bool`

---

## 5. Контракты Presentation (`src/presentation/screens/`, владелец — `ui`) и фона арены (`art`)

Все экраны — Portrait 9:16 (`720×1280`), `Control` Full Rect, Safe Area, стиль Вариант A (`DEC-001`), тексты строго по `docs/gdd/stage4-pve-mvp.md`, без игровой/карьерной логики.

### 5.1. Фон тавернской арены (`art`)

- **Файл:** `res://assets/arenas/tavern_arena.png` (+ `tavern_arena.png.import`).
- **Размеры и формат:** `720×512` (или `720×640`) PNG RGB/RGBA, стиль A (жирный картун с cel-shading и тёмным контуром, тёплые приглушённые деревянные тона таверны — дощатый пол в нижней четверти на линии ног дварфов, задняя стена с бочками/стойкой/факелом без персонажей и текста).
- **Бюджет веса под Web/APK:** **`<= 250 КБ`**.
- **Интеграция в `DuelScreen` (`ui`):** узел `%ArenaBackground` (`TextureRect`, `expand_mode = IGNORE_SIZE`, `stretch_mode = KEEP_ASPECT_COVERED`, `mouse_filter = IGNORE`) позади `%PlayerDwarf` и `%OpponentDwarf` внутри `%ArenaSection`. Загружается через `ResourceLoader.exists("res://assets/arenas/tavern_arena.png")` → `ResourceLoader.load(...)`; если файла нет — `%ArenaBackground.visible = false` и работает существующий цветовой fallback `%ArenaFloor`.

### 5.2. `MainMenuScreen` (`src/presentation/screens/main_menu_screen.tscn` + `main_menu_screen.gd`)

```gdscript
class_name MainMenuScreen
extends Control

signal continue_requested
signal new_dynasty_requested
signal hall_requested
signal rules_requested
signal sound_toggled(enabled: bool)

func show_menu(
	dynasty: DynastyState,
	showcase_profile: DwarfProfile,
	sound_enabled: bool
) -> void
func set_sound_enabled(enabled: bool) -> void
```

Обязательные уникальные узлы:
- `%TitleLabel` (`Label`) — `"DWARFCRAFT"`
- `%SubtitleLabel` (`Label`) — `"«Три хода, борода и честь таверны»"`
- `%ShowcaseDwarfView` (`DwarfView`) — 4-слойный портрет в `idle` через `apply_profile(showcase_profile)`
- `%ContinueButton` (`Button`, высота ≥ 76 px) — `"Начать династию"` (без сейва) или `"Продолжить династию"` (с сейвом) + подпись `%ContinueSubLabel` (`Новый герой · Пок. #1` / `Пок. #N · WВ–LП` / `Пок. #N · Итоги пенсии`)
- `%NewDynastyButton` (`Button`) — скрыта при `dynasty == null`; при наличии прогресса (`duels_played > 0` или `generation > 1` или `not ancestors.is_empty()`) открывает `%NewDynastyConfirmOverlay`, иначе сразу эмитит `new_dynasty_requested`
- `%HallButton` (`Button`) — `"Зал предков (N)"`
- `%RulesButton` (`Button`) — `"Правила"`
- `%SoundToggleButton` (`Button`) — `"Звук: ВКЛ"` / `"Звук: ВЫКЛ"`
- `%NewDynastyConfirmOverlay` (`Control`, скрыт по умолчанию) + `%ConfirmNewDynastyButton` (`Button`, `"Сбросить и начать"`) + `%CancelNewDynastyButton` (`Button`, `"Отмена"`).

### 5.3. `HallOfAncestorsScreen` (`src/presentation/screens/hall_of_ancestors_screen.tscn` + `hall_of_ancestors_screen.gd`)

```gdscript
class_name HallOfAncestorsScreen
extends Control

signal back_requested

func show_hall(
	ancestors: Array[AncestorRecord],
	catalog: DwarfPartCatalog,
	config: BalanceConfig
) -> void
func get_selected_ancestor_index() -> int # -1 если зал пуст
```

Обязательные уникальные узлы (тексты строго по `stage4-pve-mvp.md` §4):
- `%BackButton` (`Button`, также `Escape` при `visible == true`) — `"← Меню"`
- `%SummaryLabel` (`Label`) — `"Поколений: N · Чемпионов: C · На пенсии: R"`
- `%EmptyStatePanel` (`Control`) + `%EmptyBackButton` (`Button`) — видимы при `ancestors.is_empty()`
- `%ContentContainer` (`Control`) — видим при `not ancestors.is_empty()`
- Карточка выбранного предка: `%SelectedDwarfView` (`DwarfView`, 4-слойный портрет, собранный через `DwarfGenerator.build_profile`), `%SelectedNameLabel`, `%SelectedGenerationLabel`, `%SelectedOutcomeLabel`, `%SelectedTitleLabel`, `%SelectedEpitaphLabel`, `%SelectedStatsLabel`, `%SelectedPassedPartLabel`, `%SelectedInheritedLabel`
- `%AncestorsList` (`VBoxContainer` внутри `ScrollContainer`) — отсортирован по **`generation` убыванию** (`#N → #1`), по умолчанию выбран самый свежий предок (`index 0`).

### 5.4. `RulesOverlay` (`src/presentation/screens/rules_overlay.tscn` + `rules_overlay.gd`)

```gdscript
class_name RulesOverlay
extends Control

signal closed

func open_overlay() -> void
func close_overlay() -> void
```

Обязательные уникальные узлы:
- `%Backdrop` (`ColorRect` / `Button`, блокирует клики под оверлеем; тап по фону закрывает памятку)
- `%RulesCard` (`PanelContainer`) с заголовком `"Правила тавернской драки"` и 5 компактными блоками строго по `stage4-pve-mvp.md` §3.2 (помещается в `720×1280` без обязательного скролла)
- `%CloseButton` (`Button`, высота ≥ 68 px, также `Escape` / `Enter` при `visible == true`) — `"Понятно!"`, вызывает `close_overlay()` и эмитит `closed`.

### 5.5. Минимальные дополнения к `DuelScreen`, `BirthScreen`, `RetirementScreen`

- **`DuelScreen`:**
  - Новые сигналы: `rules_requested`, `menu_requested`, `sound_toggled(enabled: bool)`.
  - Новый метод: `set_sound_enabled(enabled: bool) -> void`.
  - Новые узлы: `%ArenaBackground` (`TextureRect`), компактные кнопки в шапке `%RulesButton` (`"?"`), `%SoundButton` (`"🔊"`/`"🔇"` или `"Звук"`), `%MenuButton` (`"Меню"`, видима когда активен режим меню/карьеры — не мешает Core Lab / Variation тестам!).
- **`BirthScreen` и `RetirementScreen`:**
  - Сигналы `menu_requested` (оба экрана) и `rules_requested` (`BirthScreen`) + компактные кнопки `%MenuButton` / `%RulesButton` в шапке (подключаются `Main` безопасно через `has_signal`, не ломают `test_stage3_career_flow.gd`).

---

## 6. Конфигурация Web (HTML5) экспорта (`export_presets.cfg`, владелец — `architect`)

Файл: **`export_presets.cfg`** в корне репозитория (зона `architect`).  
Требования `DEC-004` — однопоточный WebGL 2 без `COOP`/`COEP` заголовков (хостинг на GitHub Pages / itch.io / локальном `python -m http.server`):

- **`[preset.0]` — `name="Web"`, `platform="Web"`, `runnable=true`:**
  - `export_filter="all_resources"` (гарантирует упаковку всех PNG в `assets/dwarves/parts/`, `assets/arenas/tavern_arena.png` и `.tres` в `content/`).
  - `exclude_filter="sandbox/*,docs/*,tests/*,tools/*,reports/*"` (исключает тесты, симулятор, Python-скрипты и доки из `.pck`).
  - `export_path="exports/web/index.html"` (`/exports/` уже в `.gitignore`!).
- **Обязательные `[preset.0.options]` под Godot 4.8:**
  - `variant/thread_support=false` (**однопоточный WASM — без COOP/COEP!**)
  - `variant/extensions_support=false`
  - `vram_texture_compression/for_desktop=true`
  - `vram_texture_compression/for_mobile=true`
  - `html/canvas_resize_policy=2` (Adaptive — масштабирование 9:16 в браузере)
  - `html/focus_canvas_on_start=true`
  - `html/experimental_virtual_keyboard=false`
  - `progressive_web_app/orientation=2` (Portrait)
- **Целевой бюджет сборки:** суммарный вес ассетов проекта (`assets/` + `content/` + `src/`) ~`1 МБ`, итоговый Web-экспорт (с Godot WASM runtime) — **`<= 25 МБ`** (сжатый gzip/brotli на хостинге `<= 8–10 МБ`).
- **Команды проверки (добавляются в `README.md`):**
  ```bash
  # Сборка Web-версии (требуются установленные export templates Godot 4.8)
  godot --headless --path . --export-release "Web" exports/web/index.html

  # Локальный запуск в браузере (без COOP/COEP)
  python -m http.server 8000 --directory exports/web
  ```

---

## 7. Параллельные волны задач Этапа 4 (PvE MVP)

| Волна | Роль | Область работы | Зависимости |
|---|---|---|---|
| **A** | `architect` | `SettingsStore` (`user://settings.json`), `AudioSfxManager` (10 процедурных PCM SFX + Web autoplay + headless-безопасность), `DuelController` (`set_paused`, `reset_to_idle`), расширение `Main` (навигация `MAIN_MENU` / `HALL_OF_ANCESTORS` / `RulesOverlay` с безопасным fallback пока `ui` рисует экраны), `export_presets.cfg` + обновление `README.md`, юнит-тесты `test_settings_store.gd`, `test_audio_sfx_manager.gd` и расширение `test_duel_controller.gd` | этот контракт + `stage4-pve-mvp.md` |
| **A** | `ui` | `MainMenuScreen`, `HallOfAncestorsScreen`, `RulesOverlay`, расширение `DuelScreen` (`%ArenaBackground` с fallback, `?`, звук, меню) + кнопки меню/`?` на `BirthScreen` / `RetirementScreen` | этот контракт + `stage4-pve-mvp.md` |
| **A** | `art` | Фон тавернской арены `assets/arenas/tavern_arena.png` (`720×512` или `720×640`, стиль A, `<= 250 КБ`) + `.import` + запись в `docs/art/pipeline.md` | этот контракт (`§5.1`) |
| **B** | `tester` | Изоляция `SettingsStore.test_settings_path_override` в `tests/run_tests.gd`, `forced_mode = Main.AppMode.CAREER` в `test_stage3_career_flow.gd`, сквозной `tests/integration/test_stage4_pve_mvp_flow.gd` (Меню → Памятка с паузой таймера → Начать/Продолжить/Новая династия с подтверждением → Зал предков со свежим предком сверху и `DwarfView` → Звук + `settings.json` → фон арены → все 10 SFX), проверка `export_presets.cfg` и QA-отчёт Этапа 4 | Волна A (`architect` + `ui` + `art`) |

---

## 8. Вне скоупа Этапа 4 (не делать сейчас)

- Тяжёлая фоновая музыка (BGM), публичный рейтинг, аккаунты, магазин, асинхронные «призраки» и сетевой PvP (`src/network/`) → **Этап 5 (PvP)** / `[LATER]`.
- Кнопка экспорта PNG-визиток в соцсети и сложные туториал-квесты → `[LATER]`.
