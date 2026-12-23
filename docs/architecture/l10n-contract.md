# Архитектурный контракт локализации ENG / RUS (`l10n-contract.md`)

**Версия контракта:** `1.0`  
**Дата:** 2026-12-23  
**Владелец контракта:** `architect`  
**Потребители:** `gdd` (наполнение `content/l10n/strings.csv`), `ui` (перевод всех экранов и кнопка смены языка), `tester` (автотесты ENG/RUS и изоляция локали)  
**Платформы:** Godot 4.8 stable (`gl_compatibility`, типизированный GDScript), Web HTML5 (однопоточный), Android APK, Desktop Windows (`DEC-004`).

---

## 1. Архитектурное решение (единый источник правды)

1. **Нативный механизм Godot 4.8:** один CSV-файл **`res://content/l10n/strings.csv`** (UTF-8, разделитель запятая `,`, первая строка `keys,ru,en`), который при `godot --headless --path . --import` автоматически компилируется движком в два бинарных ресурса:
   - `res://content/l10n/strings.ru.translation`
   - `res://content/l10n/strings.en.translation`
   - `res://content/l10n/strings.csv.import` (коммитится вместе с `strings.csv` и `.translation`!).
2. **Безопасная загрузка без `DirAccess` на `res://` (`DEC-004`):** `L10n.ensure_loaded()` явно проверяет `ResourceLoader.exists(...)` для обоих `.translation` файлов и регистрирует их через `TranslationServer.add_translation(...)`.
   - Пока `gdd` ещё не создал `strings.csv`, игра и все тесты работают с **нулевым числом ошибок** благодаря fallback на переданные строки / тексты `.tres`.
   - В `export_presets.cfg` уже выставлен `export_filter="all_resources"`, поэтому `.translation` попадут в Web/APK `.pck` автоматически (вес ~10–20 КБ).
3. **Обратная совместимость сохранений `schema_version = 1`:**
   - `user://career_save.json` **не меняется**: в нём уже хранятся стабильные ID (`head_part_id`, `torso_part_id`, `legs_part_id`, `title_id`, `recommended_slot`, `favorite_action`) и канонические имена.
   - `user://settings.json` остаётся `schema_version = 1`: добавлено опциональное поле `"locale": "auto" | "ru" | "en"` (при отсутствии поля в старом файле — безопасный дефолт `"auto"`).
   - Чистый слой `src/domain/` (`CombatResolver`, `DwarfGenerator`, `CareerService`) не зависит от `TranslationServer` и не ломает существующие юнит-тесты; перевод доменных сущностей и `.tres` выполняется в слое Presentation/Application через `L10n` по стабильным ID.
4. **Определение языка при `"auto"`:**
   - `L10n.resolve_effective_locale("auto")`: если `OS.get_locale_language().to_lower() == "ru"` → `"ru"`, иначе → `"en"`.
   - Для детерминированных автотестов предусмотрено `static var test_system_locale_override: String = ""`.
5. **Мгновенное переключение на лету (без перезапуска сцены):**
   - `Main.toggle_locale()` / `Main.set_locale(code)` обновляет `SettingsStore` (`user://settings.json`), вызывает `L10n.set_locale(...)` (внутри `TranslationServer.set_locale(...)`, что рассылает `NOTIFICATION_TRANSLATION_CHANGED` по дереву), и синхронизирует все смонтированные экраны через `set_locale(active_locale)` / `refresh_localization()`.

---

## 2. Расширение `SettingsStore` (`src/persistence/settings_store.gd`)

Формат `user://settings.json` (`schema_version = 1`, обратно совместим со Stage 4):

```json
{
	"schema_version": 1,
	"sound_enabled": true,
	"sfx_volume": 0.8,
	"locale": "auto"
}
```

- `SettingsStore.DEFAULT_LOCALE: String = "auto"`
- Допустимые значения `SettingsData.locale`: `"auto"`, `"ru"`, `"en"` (регистронезависимая нормализация; неизвестное или отсутствующее значение → `"auto"`).
- Сброс династии (`Main.start_new_dynasty()`) **не** сбрасывает `locale` и звук.

---

## 3. Контракт хелпера `L10n` (`src/application/l10n.gd`)

```gdscript
class_name L10n
extends RefCounted

const LOCALE_AUTO: String = "auto"
const LOCALE_RU: String = "ru"
const LOCALE_EN: String = "en"
const SUPPORTED_LOCALES: Array[String] = ["ru", "en"]
const TRANSLATION_PATHS: Array[String] = [
	"res://content/l10n/strings.ru.translation",
	"res://content/l10n/strings.en.translation",
]

## Переопределение системной локали ОС для детерминированных автотестов (напр. "ru_RU", "en_US", "de_DE").
static var test_system_locale_override: String = ""

## Загрузка .translation и управление локалью
static func ensure_loaded() -> void
static func register_translation(translation: Translation) -> void
static func normalize_setting_locale(code: String) -> String
static func resolve_effective_locale(setting_locale: String) -> String
static func set_locale(code: String) -> String          # принимает "auto"|"ru"|"en", возвращает активную "ru"|"en"
static func get_active_locale() -> String               # "ru" | "en"
static func get_setting_locale() -> String              # "auto" | "ru" | "en"
static func toggle_locale() -> String                   # переключает "ru" <-> "en"

## Базовый перевод
static func t(key: StringName, fallback: String = "") -> String
static func tf(key: StringName, args: Array, fallback: String = "") -> String

## Типизированные резолверы по стабильным ID (.tres и domain)
static func part_name(part: DwarfPartDefinition) -> String
static func part_name_by_id(part_id: StringName, catalog: DwarfPartCatalog = null, fallback: String = "") -> String
static func part_desc(part: DwarfPartDefinition) -> String

static func ability_name(ability: AbilityDefinition) -> String
static func ability_name_by_id(ability_id: StringName, fallback: String = "") -> String
static func ability_short_name(ability_id: StringName, fallback: String = "") -> String
static func ability_desc(ability: AbilityDefinition) -> String
static func ability_desc_by_id(ability_id: StringName, fallback: String = "") -> String

static func passive_name(part: DwarfPartDefinition) -> String
static func passive_name_by_id(passive_id: StringName, fallback: String = "") -> String
static func passive_desc(part: DwarfPartDefinition) -> String
static func passive_desc_by_id(passive_id: StringName, fallback: String = "") -> String
static func passive_short(passive_id: StringName, fallback: String = "") -> String

static func bot_name(profile_id: StringName, fallback: String = "") -> String
static func slot_name(slot: StringName) -> String
static func action_name(action_id: StringName) -> String
static func action_callout(action_id: StringName) -> String

static func title_text(title_id: StringName, fallback: String = "") -> String
static func epitaph_text(title_id: StringName, fallback: String = "") -> String
static func recommend_reason_text(reason_code: StringName, fallback: String = "") -> String
static func finish_reason_text(end_reason: DuelState.EndReason, _outcome: DuelState.Outcome = DuelState.Outcome.NONE) -> String

## Перевод имени и прозвища дварфа из сохранённой/сгенерированной строки без ломки save v1
static func dwarf_display_name(raw_name: String) -> String
```

### Поведение `L10n.t(key, fallback)`
1. Гарантирует `ensure_loaded()`.
2. Вызывает `TranslationServer.translate(key)`.
3. Если перевод найден и не пуст и отличается от `String(key)` — возвращает перевод.
4. Иначе возвращает `fallback` (если не пуст), либо `String(key)`.

### Поведение `L10n.dwarf_display_name(raw_name)`
- Каноническая строка из `DwarfGenerator` имеет вид `"<Имя>"` или `"<Имя> <Прозвище>"` (прозвище может состоять из 2 слов, напр. `"Железный Кулак"`, `"Медный Лоб"`, `"В Тапках"`).
- `dwarf_display_name` разбивает строку по первому пробелу, переводит первое слово по таблице `NAME_FIRST_*` и остаток по таблице `NAME_EPITHET_*`. Неизвестные/пользовательские имена (например, из тестов или будущего PvP) остаются без искажений.

---

## 4. Контракт `Main` и экранов Presentation (`ui`)

### `Main` (`src/main.gd`)
- В `_ready()` после загрузки `_settings` вызывает `L10n.set_locale(_settings.locale)` **до** монтирования экранов.
- Публичные методы:
  - `get_locale_setting() -> String` (`"auto"` / `"ru"` / `"en"`)
  - `get_active_locale() -> String` (`"ru"` / `"en"`)
  - `set_locale(locale_code: String) -> String` — применяет локаль, сохраняет в `SettingsStore` (при `persistence_enabled`), вызывает `_sync_locale_ui_state()` и обновляет текущий экран.
  - `toggle_locale() -> String` — переключает `"ru"` ↔ `"en"` через `set_locale(...)`.
- Безопасно подключает опциональные сигналы на экранах (`MainMenuScreen`, `DuelScreen`, `BirthScreen`, `RetirementScreen`, `HallOfAncestorsScreen`):
  - `locale_toggled` (без аргументов) → `_play_ui_tap()` + `toggle_locale()`
  - `locale_selected(locale_code: String)` → `_play_ui_tap()` + `set_locale(locale_code)`

### Обязательства экранов (`ui`)
1. Кнопка переключения языка в `MainMenuScreen` (`%LanguageButton`, подпись `L10n.t(&"UI_LANG_BUTTON", "Язык: РУС")` → `"Язык: РУС"` / `"Lang: ENG"`), эмитит `locale_toggled`.
2. Опциональный метод `set_locale(_active_locale: String) -> void` и/или обработка `_notification(NOTIFICATION_TRANSLATION_CHANGED)` на каждом экране (`MainMenuScreen`, `BirthScreen`, `DuelScreen`, `RetirementScreen`, `HallOfAncestorsScreen`, `RulesOverlay`) для мгновенной перерисовки всех динамических надписей и статичных заголовков.
3. Все тексты частей, способностей, пассивов, ботов, титулов, эпитафий, имён дварфов и UI-подписей проходят через `L10n.*` — никаких зашитых русских строк без ключа.

---

## 5. Полный реестр ключей для `content/l10n/strings.csv` (`gdd`)

**Правила оформления CSV (`res://content/l10n/strings.csv`):**
- Кодировка: **UTF-8 без BOM**, переводы строк `LF`.
- Заголовок: `keys,ru,en`.
- Строки с запятыми, кавычками или `\n` заключать в двойные кавычки `"..."` (внутренние `"` экранировать как `""`).
- Плейсхолдеры форматирования (`%s`, `%d`, `%+d`, `%.1f`) и их **порядок и типы** обязаны совпадать в колонках `ru` и `en`!
- Ключи строго в `UPPER_SNAKE_CASE`, без пробелов.

### 5.1. Части тела (`PART_<part_id>_NAME` / `_DESC`) — 18 ключей

| Ключ | ID / источник | Опорный текст (`ru`) |
|---|---|---|
| `PART_HEAD_BUCKET_NAME` | `head_bucket` | `Ведро на голове` |
| `PART_HEAD_BUCKET_DESC` | `head_bucket` | `Помятое ведро гасит обиды` |
| `PART_HEAD_BARD_NAME` | `head_bard` | `Хмельной бард` |
| `PART_HEAD_BARD_DESC` | `head_bard` | `Ядовитая шутка заряжает куражом` |
| `PART_HEAD_HORNED_NAME` | `head_horned` | `Рогатый забияка` |
| `PART_HEAD_HORNED_DESC` | `head_horned` | `В лобовом размене бьёт сильнее` |
| `PART_TORSO_BLACKSMITH_NAME` | `torso_blacksmith` | `Кузнец-костолом` |
| `PART_TORSO_BLACKSMITH_DESC` | `torso_blacksmith` | `Силовой пробиватель Защиты` |
| `PART_TORSO_BREWER_NAME` | `torso_brewer` | `Пивовар` |
| `PART_TORSO_BREWER_DESC` | `torso_brewer` | `Ресурсный темповик с кружкой эля` |
| `PART_TORSO_BOUNCER_NAME` | `torso_bouncer` | `Вышибала` |
| `PART_TORSO_BOUNCER_DESC` | `torso_bouncer` | `Живучий защитник в бочке-кирасе` |
| `PART_LEGS_IRON_BOOTS_NAME` | `legs_iron_boots` | `Кованые сапоги` |
| `PART_LEGS_IRON_BOOTS_DESC` | `legs_iron_boots` | `Усиленная контратака Защиты` |
| `PART_LEGS_SLIPPERS_NAME` | `legs_slippers` | `Тавернские тапки` |
| `PART_LEGS_SLIPPERS_DESC` | `legs_slippers` | `Бодрый старт с лишними SP` |
| `PART_LEGS_PEGLEG_NAME` | `legs_pegleg` | `Штаны с деревяшкой` |
| `PART_LEGS_PEGLEG_DESC` | `legs_pegleg` | `Дополнительный SP за удачный блок` |

### 5.2. Активные способности (`ABILITY_<ability_id>_NAME` / `_SHORT` / `_DESC`) — 9 ключей

| Ключ | ID | Опорный текст (`ru`) |
|---|---|---|
| `ABILITY_THROWING_AXE_NAME` | `throwing_axe` | `Метательный топор` |
| `ABILITY_THROWING_AXE_SHORT` | `throwing_axe` | `Топор` |
| `ABILITY_THROWING_AXE_DESC` | `throwing_axe` | `12 урона, пробивает блок` |
| `ABILITY_ALE_GULP_NAME` | `ale_gulp` | `Глоток эля` |
| `ABILITY_ALE_GULP_SHORT` | `ale_gulp` | `Глоток эля` |
| `ABILITY_ALE_GULP_DESC` | `ale_gulp` | `+8 HP, +25 SP, игнор насм.` |
| `ABILITY_STONE_STANCE_NAME` | `stone_stance` | `Каменная стойка` |
| `ABILITY_STONE_STANCE_SHORT` | `stone_stance` | `Кам. стойка` |
| `ABILITY_STONE_STANCE_DESC` | `stone_stance` | `Блок всего +10 SP` |

### 5.3. Пассивы (`PASSIVE_<passive_id>_NAME` / `_DESC` / `_SHORT`) — 18 ключей

| Ключ | ID | Опорный текст (`ru`) |
|---|---|---|
| `PASSIVE_THICK_SKULL_NAME` | `thick_skull` | `Толстолобый` |
| `PASSIVE_THICK_SKULL_DESC` | `thick_skull` | `-2 входящего мент. урона (мин. 1)` |
| `PASSIVE_THICK_SKULL_SHORT` | `thick_skull` | `-2 мент. ур.` |
| `PASSIVE_HECKLER_MOMENTUM_NAME` | `heckler_momentum` | `Кураж заводилы` |
| `PASSIVE_HECKLER_MOMENTUM_DESC` | `heckler_momentum` | `+5 SP за чистую насмешку` |
| `PASSIVE_HECKLER_MOMENTUM_SHORT` | `heckler_momentum` | `+5 SP за насм.` |
| `PASSIVE_RAM_CLASH_NAME` | `ram_clash` | `Лоб в лоб` |
| `PASSIVE_RAM_CLASH_DESC` | `ram_clash` | `+3 физ. урона при размене Ударов` |
| `PASSIVE_RAM_CLASH_SHORT` | `ram_clash` | `+3 в размене` |
| `PASSIVE_IRON_STANCE_NAME` | `iron_stance` | `Железная стойка` |
| `PASSIVE_IRON_STANCE_DESC` | `iron_stance` | `+2 урона контратаки Защиты` |
| `PASSIVE_IRON_STANCE_SHORT` | `iron_stance` | `+2 контр.` |
| `PASSIVE_SECOND_WIND_NAME` | `second_wind` | `Лёгкий шаг` |
| `PASSIVE_SECOND_WIND_DESC` | `second_wind` | `+10 стартового SP в начале дуэли` |
| `PASSIVE_SECOND_WIND_SHORT` | `second_wind` | `+10 старт SP` |
| `PASSIVE_STEADY_PEG_NAME` | `steady_peg` | `Упор на деревяшку` |
| `PASSIVE_STEADY_PEG_DESC` | `steady_peg` | `+4 SP сверх бонуса блока` |
| `PASSIVE_STEADY_PEG_SHORT` | `steady_peg` | `+4 SP блок` |

### 5.4. Профили ботов (`BOT_<profile>_NAME`) — 5 ключей

| Ключ | ID стратегии / профиля | Опорный текст (`ru`) |
|---|---|---|
| `BOT_AGGRESSOR_NAME` | `bot_aggressor` | `Агрессор` |
| `BOT_DEFENDER_NAME` | `bot_defender` | `Защитник` |
| `BOT_PROVOKER_NAME` | `bot_provoker` | `Провокатор` |
| `BOT_RANDOM_NAME` | `random_bot` | `Случайный` |
| `BOT_GENERIC_NAME` | fallback | `БОТ` |

### 5.5. Титулы и эпитафии карьеры (`TITLE_*`, `EPITAPH_*`) — 23 ключа

> `L10n` автоматически убирает ведущий префикс `title_` из `CareerEvaluator.TITLE_*` (например, `&"title_undefeated_champion"` → `TITLE_UNDEFEATED_CHAMPION` и `EPITAPH_UNDEFEATED_CHAMPION`).

| Ключ титула | Ключ эпитафии | Опорный титул (`ru`) |
|---|---|---|
| `TITLE_UNDEFEATED_CHAMPION` | `EPITAPH_UNDEFEATED_CHAMPION` | `Непобедимый Чемпион Таверны` |
| `TITLE_LAST_STAND` | `EPITAPH_LAST_STAND` | `Чудом Уцелевший` |
| `TITLE_STUBBORN_DUELIST` | `EPITAPH_STUBBORN_DUELIST` | `Мастер Вечных Ничьих` |
| `TITLE_CHAMPION_TORSO` | `EPITAPH_CHAMPION_TORSO` | `Костолом Зала Доблести` |
| `TITLE_CHAMPION_HEAD` | `EPITAPH_CHAMPION_HEAD` | `Король Кабацких Насмешек` |
| `TITLE_CHAMPION_LEGS` | `EPITAPH_CHAMPION_LEGS` | `Несдвигаемая Стена` |
| `TITLE_BITTER_ZERO` | `EPITAPH_BITTER_ZERO` | `Озлобленный Завсегдатай` |
| `TITLE_CLOSE_RETIREMENT` | `EPITAPH_CLOSE_RETIREMENT` | `В Шаге от Славы` |
| `TITLE_RETIRED_TORSO` | `EPITAPH_RETIRED_TORSO` | `Упрямый Драчун на Пенсии` |
| `TITLE_RETIRED_HEAD` | `EPITAPH_RETIRED_HEAD` | `Непонятый Шутник` |
| `TITLE_RETIRED_LEGS` | `EPITAPH_RETIRED_LEGS` | `Усталый Страж Лавки` |
| `TITLE_VETERAN_FALLBACK` | — | `Ветеран Таверны` |

### 5.6. Подсказки «Коронной части» и причины конца дуэли (`RECOMMEND_*`, `REASON_*`) — 9 ключей

| Ключ | Код | Опорный текст (`ru`) |
|---|---|---|
| `RECOMMEND_STYLE_TORSO` | `style_torso` | `★ Коронная часть: тащил силовыми ударами и спецприёмом` |
| `RECOMMEND_STYLE_HEAD` | `style_head` | `★ Коронная часть: задавил соперников острым языком` |
| `RECOMMEND_STYLE_LEGS` | `style_legs` | `★ Коронная часть: выстоял в глухой защите и на блоках` |
| `RECOMMEND_STYLE_DEFAULT` | `style_default` | `★ Коронная часть: надёжный выбор для нового поколения` |
| `REASON_KO` | `EndReason.KO` | `Нокаут!` |
| `REASON_DOUBLE_KO` | `EndReason.DOUBLE_KO` | `Обоюдный нокаут!` |
| `REASON_ROUND_LIMIT_WIN` | `EndReason.ROUND_LIMIT_HP_RATIO` | `Лимит раундов — победа по доле HP` |
| `REASON_ROUND_LIMIT_DRAW` | `EndReason.ROUND_LIMIT_DRAW` | `Лимит раундов — равная доля HP` |
| `REASON_DUEL_FINISHED` | fallback | `Дуэль завершена` |

### 5.7. Имена и прозвища дварфов (`NAME_FIRST_*`, `NAME_EPITHET_*`) — 35 ключей

**Имена (`16` + fallback `NAME_FIRST_DWARF`):**

| Ключ | `ru` | Ключ | `ru` |
|---|---|---|---|
| `NAME_FIRST_TORVALD` | `Торвальд` | `NAME_FIRST_RAGNAR` | `Рагнар` |
| `NAME_FIRST_BRIN` | `Брин` | `NAME_FIRST_KNUD` | `Кнуд` |
| `NAME_FIRST_GRIMNIR` | `Гримнир` | `NAME_FIRST_FROSTI` | `Фрости` |
| `NAME_FIRST_DURGIN` | `Дургин` | `NAME_FIRST_BRUNI` | `Бруни` |
| `NAME_FIRST_HALVOR` | `Хальвор` | `NAME_FIRST_TROD` | `Трод` |
| `NAME_FIRST_BORIN` | `Борин` | `NAME_FIRST_HARALD` | `Харальд` |
| `NAME_FIRST_SNORRI` | `Снорри` | `NAME_FIRST_SKILD` | `Скильд` |
| `NAME_FIRST_ULFRIK` | `Ульфрик` | `NAME_FIRST_GUNNAR` | `Гуннар` |
| `NAME_FIRST_DWARF` | `Дварф` | | |

**Прозвища (`18`, по 2 на каждую часть каталога):**

| Ключ | `ru` | Часть |
|---|---|---|
| `NAME_EPITHET_BUCKETHEAD` | `Ведроголовый` | `head_bucket` |
| `NAME_EPITHET_COPPERBROW` | `Медный Лоб` | `head_bucket` |
| `NAME_EPITHET_SHARPTONGUE` | `Острослов` | `head_bard` |
| `NAME_EPITHET_SILVERBARD` | `Краснобай` | `head_bard` |
| `NAME_EPITHET_HORNED` | `Рогатый` | `head_horned` |
| `NAME_EPITHET_HARDSKULL` | `Твёрдолоб` | `head_horned` |
| `NAME_EPITHET_BONEBREAKER` | `Костолом` | `torso_blacksmith` |
| `NAME_EPITHET_IRON_FIST` | `Железный Кулак` | `torso_blacksmith` |
| `NAME_EPITHET_BREWER` | `Пивовар` | `torso_brewer` |
| `NAME_EPITHET_TIPSY` | `Хмельной` | `torso_brewer` |
| `NAME_EPITHET_BOUNCER` | `Вышибала` | `torso_bouncer` |
| `NAME_EPITHET_BARRELBELLY` | `Бочкопуз` | `torso_bouncer` |
| `NAME_EPITHET_IRONHEEL` | `Железнопят` | `legs_iron_boots` |
| `NAME_EPITHET_HEAVYSTEP` | `Тяжелоступ` | `legs_iron_boots` |
| `NAME_EPITHET_SLIPPERED` | `В Тапках` | `legs_slippers` |
| `NAME_EPITHET_HOMEBODY` | `Домосед` | `legs_slippers` |
| `NAME_EPITHET_PEGLEG` | `Деревяшка` | `legs_pegleg` |
| `NAME_EPITHET_ONELEG` | `Одноногий` | `legs_pegleg` |

### 5.8. Интерфейс (`UI_*`)

#### Общие термины, слоты, действия, статы и выкрики `DwarfView`

| Ключ | Плейсхолдеры | Опорный текст (`ru`) |
|---|---|---|
| `UI_BACK_MENU` | — | `← Меню` |
| `UI_MENU_SHORT` | — | `Меню` |
| `UI_RULES` | — | `Правила` |
| `UI_SOUND_ON` | — | `Звук: ВКЛ` |
| `UI_SOUND_OFF` | — | `Звук: ВЫКЛ` |
| `UI_SOUND_SHORT_ON` | — | `Звук` |
| `UI_SOUND_SHORT_OFF` | — | `Тихо` |
| `UI_LANG_BUTTON` | — | `Язык: РУС` *(в `en`: `Lang: ENG`)* |
| `UI_STAT_STR_SHORT` | — | `СИЛ` |
| `UI_STAT_CHA_SHORT` | — | `ХАР` |
| `UI_STAT_BASE_FULL` | — | `Базовые статы` |
| `UI_STAT_BASE_SHORT` | — | `База` |
| `UI_SLOT_HEAD` | — | `Голова` |
| `UI_SLOT_TORSO` | — | `Торс` |
| `UI_SLOT_LEGS` | — | `Ноги` |
| `UI_SLOT_HEAD_UPPER` | — | `ГОЛОВА` |
| `UI_SLOT_TORSO_UPPER` | — | `ТОРС` |
| `UI_SLOT_LEGS_UPPER` | — | `НОГИ` |
| `UI_ACTION_STRIKE` | — | `Удар` |
| `UI_ACTION_GUARD` | — | `Защита` |
| `UI_ACTION_TAUNT` | — | `Насмешка` |
| `UI_ACTION_ABILITY` | — | `Спецприём` |
| `UI_ACTION_PASS` | — | `Пропуск` |
| `UI_CALLOUT_STRIKE` | — | `УДАР` |
| `UI_CALLOUT_GUARD` | — | `ЗАЩИТА` |
| `UI_CALLOUT_TAUNT` | — | `НАСМЕШКА` |
| `UI_CALLOUT_THROWING_AXE` | — | `ТОПОР` |
| `UI_CALLOUT_ALE_GULP` | — | `ЭЛЬ` |
| `UI_CALLOUT_STONE_STANCE` | — | `СТОЙКА` |
| `UI_CALLOUT_PASS` | — | `ПРОПУСК` |
| `UI_ANCESTOR_FALLBACK` | — | `предка` |

#### Главное меню (`MainMenuScreen`)

| Ключ | Плейсхолдеры | Опорный текст (`ru`) |
|---|---|---|
| `UI_MENU_TITLE` | — | `DWARFCRAFT` |
| `UI_MENU_SUBTITLE` | — | `«Три хода, борода и честь таверны»` |
| `UI_MENU_START_DYNASTY` | — | `Начать династию` |
| `UI_MENU_START_SUB` | — | `Новый герой · Пок. #1` |
| `UI_MENU_CONTINUE_DYNASTY` | — | `Продолжить династию` |
| `UI_MENU_CONTINUE_RETIREMENT_SUB` | `%d` (gen) | `Пок. #%d · Итоги пенсии` |
| `UI_MENU_CONTINUE_RECORD_SUB` | `%d, %d, %d` (gen, W, L) | `Пок. #%d · %dВ–%dП` |
| `UI_MENU_CONTINUE_RECORD_DRAWS_SUB` | `%d, %d, %d, %d` (gen, W, L, D) | `Пок. #%d · %dВ–%dП · %dН` |
| `UI_MENU_NEW_DYNASTY` | — | `Новая династия` |
| `UI_MENU_HALL` | `%d` (count) | `Зал предков (%d)` |
| `UI_MENU_CONFIRM_TITLE` | — | `Начать новую династию?` |
| `UI_MENU_CONFIRM_BODY` | — | `Текущий дварф и весь Зал предков будут сброшены. Начать с 1-го поколения?` |
| `UI_MENU_CONFIRM_CANCEL` | — | `Отмена` |
| `UI_MENU_CONFIRM_OK` | — | `Сбросить и начать` |

#### Памятка правил (`RulesOverlay`)

| Ключ | Опорный текст (`ru`) |
|---|---|
| `UI_RULES_TITLE` | `Правила тавернской драки` |
| `UI_RULES_1_TITLE` | `1. Три хода за 4 секунды` |
| `UI_RULES_1_BODY` | `Оба дварфа выбирают ход одновременно в 1 тап: Удар > Насмешка > Защита > Удар. Одинаковые атаки сталкиваются вполсилы (1/2 урона).` |
| `UI_RULES_2_TITLE` | `2. Выносливость (SP) и блок` |
| `UI_RULES_2_BODY` | `Удар стоит 20 SP (реген +5 SP каждый раунд). Защита бесплатна: блокирует Удар, бьёт в ответ на 8 HP и даёт +10 SP. При SP < 20 доступны Защита и Насмешка.` |
| `UI_RULES_3_TITLE` | `3. Ярость с 8-го раунда` |
| `UI_RULES_3_BODY` | `С 8-го раунда любой урон растёт на +5 HP каждый раунд (+5, +10, +15…). Затягивать бой опасно!` |
| `UI_RULES_4_TITLE` | `4. Три части: активка + 2 пассива` |
| `UI_RULES_4_BODY` | `Торс даёт 4-ю кнопку: Топор > Эль > Стойка > Топор. Голова и Ноги дают пассивы — смотри их бейджи в карточках обоих бойцов.` |
| `UI_RULES_5_TITLE` | `5. Карьера и династия` |
| `UI_RULES_5_BODY` | `3 победы — Зал Доблести, 3 поражения — Пенсия (ничьи не считаются). На Пенсии ты выбираешь 1 из 3 частей предка, и она переходит потомку!` |
| `UI_RULES_CLOSE` | `Понятно!  [Esc]` |

#### Экран Рождения (`BirthScreen`)

| Ключ | Плейсхолдеры | Опорный текст (`ru`) |
|---|---|---|
| `UI_BIRTH_HEADER` | — | `НОВЫЙ ГЕРОЙ` |
| `UI_BIRTH_GEN` | `%d` (gen) | `ПОКОЛЕНИЕ #%d` |
| `UI_BIRTH_INHERITANCE_BANNER` | `%s, %s` (parent, part) | `★ Наследие от %s: %s` |
| `UI_BIRTH_INHERITED_TAG` | — | `★ НАСЛЕДИЕ` |
| `UI_BIRTH_STATS_SUMMARY` | `%d, %d, %d, %d, %d` (HP, STR, CHA, SP, maxSP) | `HP %d   ·   СИЛ %d   ·   ХАР %d   ·   SP %d/%d` |
| `UI_BIRTH_ABILITY_LINE` | `%s, %s, %d, %s, %s` (name, cost, charges, cd_part, desc) | `Активка: %s (%s · %d зар.%s) — %s` |
| `UI_BIRTH_COOLDOWN_PART` | `%d` (cd) | ` · КД %d р.` |
| `UI_BIRTH_PASSIVE_LINE` | `%s, %s` (name, desc) | `Пассив: %s — %s` |
| `UI_BIRTH_ENTER_TAVERN` | — | `В ТАВЕРНУ!  [Enter]` |

#### Экран Пенсии (`RetirementScreen`)

| Ключ | Плейсхолдеры | Опорный текст (`ru`) |
|---|---|---|
| `UI_RETIRE_HEADER` | — | `ИТОГИ КАРЬЕРЫ` |
| `UI_RETIRE_CHAMPION_BANNER` | — | `ЗАЛ ДОБЛЕСТИ` |
| `UI_RETIRE_RETIRED_BANNER` | — | `ЗАСЛУЖЕННАЯ ПЕНСИЯ` |
| `UI_RETIRE_SCORE` | `%d, %d` (W, L) | `Счёт: %d–%d` |
| `UI_RETIRE_SCORE_DRAWS` | `%d, %d, %d` (W, L, D) | `Счёт: %d–%d (%dН)` |
| `UI_RETIRE_STATS_ROW` | `%d, %d, %d, %s` (rounds, dmg, blocks, fav_action) | `Раундов: %d  ·  Урон: %d  ·  Блоков: %d  ·  Ход: %s` |
| `UI_RETIRE_PICK_PROMPT` | — | `ВЫБЕРИТЕ 1 ЧАСТЬ ДЛЯ ПОТОМКА` |
| `UI_RETIRE_CROWN_TAG` | — | `★ Коронная часть` |
| `UI_RETIRE_SELECTED_TAG` | — | `ВЫБРАНО` |
| `UI_RETIRE_ABILITY_LINE` | `%s, %s` (name, desc) | `Активка: %s — %s` |
| `UI_RETIRE_PASSIVE_LINE` | `%s, %s` (name, desc) | `Пассив: %s — %s` |
| `UI_RETIRE_CONFIRM` | — | `ПЕРЕДАТЬ ПОТОМКУ  [Enter]` |

#### Зал предков (`HallOfAncestorsScreen`)

| Ключ | Плейсхолдеры | Опорный текст (`ru`) |
|---|---|---|
| `UI_HALL_HEADER` | — | `ЗАЛ ПРЕДКОВ` |
| `UI_HALL_SUMMARY` | `%d, %d, %d` (total, champs, retired) | `Поколений: %d · Чемпионов: %d · На пенсии: %d` |
| `UI_HALL_EMPTY_TITLE` | — | `Зал пока пуст` |
| `UI_HALL_EMPTY_BODY` | — | `Сыграй первую карьеру до 3 побед или 3 поражений — здесь появится твой первый легендарный предок.` |
| `UI_HALL_EMPTY_BACK` | — | `Вернуться в меню` |
| `UI_HALL_GEN` | `%d` (gen) | `Поколение #%d` |
| `UI_HALL_OUTCOME_CHAMP` | `%s` (score_str) | `★ Чемпион · %s` |
| `UI_HALL_OUTCOME_RETIRED` | `%s` (score_str) | `◆ Пенсия · %s` |
| `UI_HALL_DRAWS_INLINE` | `%d` (draws) | ` · %dН` |
| `UI_HALL_DRAWS_PAREN` | `%d` (draws) | ` (%dН)` |
| `UI_HALL_STATS` | `%d, %s` (rounds, fav_action) | `Раундов: %d · Любимый ход: %s` |
| `UI_HALL_PASSED` | `%s, %s` (part_name, slot_name) | `Передал потомку: %s (%s)` |
| `UI_HALL_INHERITED` | `%s, %s` (parent_name, part_name) | `Унаследовал от %s: %s` |
| `UI_HALL_LIST_HEADER` | — | `История династии (от свежего к первому):` |

#### Экран Дуэли (`DuelScreen`)

| Ключ | Плейсхолдеры | Опорный текст (`ru`) |
|---|---|---|
| `UI_DUEL_ROUND` | `%d, %d` (round, max) | `РАУНД %d / %d` |
| `UI_DUEL_ROUND_SHORT` | `%d` (round) | `РАУНД %d` |
| `UI_DUEL_CAREER_BADGE` | `%d, %d, %d` (gen, W, L) | `Пок. #%d · %dВ–%dП` |
| `UI_DUEL_CAREER_BADGE_DRAWS` | `%d, %d, %d, %d` (gen, W, L, D) | `Пок. #%d · %dВ–%dП · %dН` |
| `UI_DUEL_RAGE_BADGE` | `%d` (rage) | `ЯРОСТЬ +%d` |
| `UI_DUEL_PHASE_YOUR_TURN` | — | `ВАШ ХОД` |
| `UI_DUEL_PHASE_EXCHANGE` | — | `ОБМЕН` |
| `UI_DUEL_PHASE_FINISH` | — | `ФИНАЛ` |
| `UI_DUEL_PHASE_START` | — | `СТАРТ` |
| `UI_DUEL_YOU_TAG` | — | `ВЫ` |
| `UI_DUEL_READY_TAG` | — | `ГОТОВ` |
| `UI_DUEL_NEW_DWARF` | — | `Новый дварф` |
| `UI_DUEL_NEW_DWARF_BTN` | — | `НОВЫЙ ДВАРФ  [R]` |
| `UI_DUEL_STATS_LINE` | `%d, %d` (STR, CHA) | `СИЛ %d  ·  ХАР %d` |
| `UI_DUEL_ABILITY_STATUS_CD` | `%d, %d, %d` (cur, max, cd) | `%d/%d · КД %dр` |
| `UI_DUEL_TIMER_SEC` | `%.1f` (sec) | `%.1f с` |
| `UI_DUEL_HISTORY_EMPTY` | — | `История раундов появится после 1-го хода` |
| `UI_DUEL_HISTORY_ROUND` | `%d` (round) | `Р%d` |
| `UI_DUEL_START_TITLE` | — | `Бой начался! Выберите действие` |
| `UI_DUEL_START_SUB_CORE` | — | `Удар > Насмешка > Защита > Удар` |
| `UI_DUEL_START_SUB_VAR` | — | `Тап по пассиву/активке в карточке показывает описание` |
| `UI_DUEL_SELECT_TITLE` | `%d` (round) | `Раунд %d — выберите действие!` |
| `UI_DUEL_SELECT_RAGE_TITLE` | `%d, %d` (round, rage) | `Раунд %d — ЯРОСТЬ +%d урона!` |
| `UI_DUEL_SELECT_HINT` | `%s` (hotkeys) | `Нажмите действие (%s) — ввод в 1 касание` |
| `UI_DUEL_BTN_STRIKE` | — | `[1] УДАР` |
| `UI_DUEL_BTN_NO_SP` | `%d` (cost) | `Нет выносливости (нужно %d SP)` |
| `UI_DUEL_BTN_STRIKE_DESC_VAR` | `%d` (STR) | `%d физ. · сбивает Насм./Эль` |
| `UI_DUEL_BTN_STRIKE_DESC_CORE` | `%d` (STR) | `%d физ. урона · прерывает Насмешку · слаб к Защите` |
| `UI_DUEL_BTN_GUARD` | — | `[2] ЗАЩИТА` |
| `UI_DUEL_BTN_GUARD_DESC_VAR` | `%d, %d` (counter, sp) | `Блок Удара: контр %d, +%d SP` |
| `UI_DUEL_BTN_GUARD_DESC_CORE` | `%d, %d` (counter, sp) | `Блок Удара: контр %d и +%d SP · уязвима к Насмешке` |
| `UI_DUEL_BTN_TAUNT` | — | `[3] НАСМЕШКА` |
| `UI_DUEL_BTN_TAUNT_DESC_VAR` | `%d` (CHA) | `%d мент. · пробивает Защиту` |
| `UI_DUEL_BTN_TAUNT_DESC_CORE` | `%d` (CHA) | `%d мент. урона · пробивает Защиту · слаба к Удару` |
| `UI_DUEL_BTN_ABILITY_CD_COST` | `%d` (cd) | `КД: %d р.` |
| `UI_DUEL_BTN_ABILITY_NO_CHARGES` | `%d` (max) | `Заряды исчерпаны (0/%d)` |
| `UI_DUEL_BTN_ABILITY_COOLDOWN` | `%d` (cd) | `Перезарядка: ещё %d р.` |
| `UI_DUEL_LEGEND_VAR` | — | `Удар > Насмешка > Защита > Удар  ·  Клавиши 1–4` |
| `UI_DUEL_LEGEND_CORE` | — | `Удар > Насмешка > Защита > Удар  ·  Клавиши 1 / 2 / 3` |
| `UI_DUEL_POPUP_WASTED` | — | `ВПУСТУЮ` |
| `UI_DUEL_POPUP_BLOCK` | — | `БЛОК!` |
| `UI_DUEL_POPUP_IGNORE` | — | `ИГНОР!` |
| `UI_DUEL_POPUP_STONE_BLOCK` | — | `КАМ. БЛОК!` |
| `UI_DUEL_NOTE_THICK_SKULL` | `%d` (val) | `Толстолобый -%d` |
| `UI_DUEL_NOTE_RAM_CLASH` | `%d` (val) | `Лоб в лоб +%d` |
| `UI_DUEL_NOTE_IRON_STANCE` | `%d` (val) | `Жел. стойка +%d` |
| `UI_DUEL_NOTE_ALE_IGNORES_TAUNT` | — | `Эль проигнорировал насмешку` |
| `UI_DUEL_NOTE_HECKLER` | `%d` (val) | `Кураж +%d SP` |
| `UI_DUEL_NOTE_STEADY_PEG` | `%d` (val) | `Опора +%d SP` |
| `UI_DUEL_NOTE_RAGE` | `%d` (rage) | `Ярость +%d` |
| `UI_DUEL_LOG_ROUND_DONE` | `%d` (round) | `Раунд %d завершён` |
| `UI_DUEL_LOG_STRIKE_INTERRUPTS_TAUNT` | `%s` (attacker) | `%s: удар прервал насмешку!` |
| `UI_DUEL_LOG_GUARD_COUNTER` | `%s` (defender) | `%s: блок и контратака!` |
| `UI_DUEL_LOG_TAUNT_PIERCES_GUARD` | `%s` (taunter) | `%s: насмешка пробила защиту!` |
| `UI_DUEL_LOG_STRIKE_CLASH` | — | `Размен ударами!` |
| `UI_DUEL_LOG_TAUNT_CLASH` | — | `Обмен насмешками!` |
| `UI_DUEL_LOG_BOTH_GUARD` | — | `Оба в защите — передышка` |
| `UI_DUEL_LOG_STRIKE_PASS` | `%s` (striker) | `%s ударил по пропуску хода!` |
| `UI_DUEL_LOG_TAUNT_PASS` | `%s` (mocker) | `%s высмеял пропуск хода!` |
| `UI_DUEL_LOG_GUARD_PASS` | — | `Защита против пропуска хода` |
| `UI_DUEL_LOG_BOTH_PASS` | — | `Оба пропустили ход` |
| `UI_DUEL_LOG_AXE_PIERCES_GUARD` | `%s` (thrower) | `%s: топор пробил защиту!` |
| `UI_DUEL_LOG_AXE_HIT` | `%s` (thrower) | `%s: меткий бросок топора!` |
| `UI_DUEL_LOG_AXE_CLASH` | — | `Встречный бросок топоров!` |
| `UI_DUEL_LOG_STRIKE_INTERRUPTS_AXE` | `%s` (breaker) | `%s: удар прервал бросок топора!` |
| `UI_DUEL_LOG_ALE_DRINK` | `%s` (drinker) | `%s выпил кружку эля!` |
| `UI_DUEL_LOG_BOTH_ALE` | — | `Оба выпили по кружке эля!` |
| `UI_DUEL_LOG_ALE_INTERRUPTED` | `%s` (spoiler) | `%s: сбил кружку эля!` |
| `UI_DUEL_LOG_STONE_COUNTER` | `%s` (defender) | `%s: Каменная стойка — блок и контр!` |
| `UI_DUEL_LOG_STONE_BLOCK` | `%s` (defender) | `%s: Каменная стойка отразила атаку!` |
| `UI_DUEL_LOG_STONE_WASTED` | `%s` (actor) | `%s: Каменная стойка впустую` |
| `UI_DUEL_OUTCOME_WIN` | — | `ПОБЕДА!` |
| `UI_DUEL_OUTCOME_LOSS` | — | `ПОРАЖЕНИЕ` |
| `UI_DUEL_OUTCOME_DRAW` | — | `НИЧЬЯ` |
| `UI_DUEL_FINISH_SUMMARY` | `%s, %d, %d, %s, %d, %d, %d` | `%s: %d/%d HP\n%s: %d/%d HP\nСыграно раундов: %d` |
| `UI_DUEL_BTN_CAREER_SUMMARY` | — | `ИТОГИ КАРЬЕРЫ  [Enter]` |
| `UI_DUEL_BTN_NEXT_OPPONENT` | — | `СЛЕДУЮЩИЙ СОПЕРНИК  [Enter]` |
| `UI_DUEL_BTN_NEXT_DUEL` | — | `СЛЕДУЮЩИЙ БОЙ  [Enter]` |
| `UI_DUEL_BTN_REMATCH` | — | `ЕЩЁ БОЙ  [Enter]` |

---

## 6. Волны внедрения и правила тестирования (`gdd`, `ui`, `tester`)

| Волна | Роль | Задача |
|---|---|---|
| **A (выполнена в #35)** | `architect` | `docs/architecture/l10n-contract.md`, `SettingsStore.locale`, `src/application/l10n.gd`, `Main` интеграция локали, юнит-тесты |
| **B (параллельно после #35)** | `gdd` | Создать `content/l10n/strings.csv` со всеми ключами раздела 5 (`ru` + художественный `en`), прогнать `godot --headless --path . --import`, закоммитить `strings.csv` + `strings.csv.import` + `strings.ru.translation` + `strings.en.translation` |
| **B (параллельно после #35)** | `ui` | Перевести все 6 экранов + `DwarfView` на `L10n.t()` / `L10n.tf()` / ID-резолверы, добавить `%LanguageButton` в `MainMenuScreen` (`locale_toggled`), обработать смену языка на лету (`set_locale` / `NOTIFICATION_TRANSLATION_CHANGED`), проверить вёрстку ENG на переполнение (`720×1280`) |
| **C (после B)** | `tester` | В `tests/run_tests.gd` фиксировать `L10n.test_system_locale_override = "ru"` (чтобы регрессионные тесты Этапов 1–4 не зависели от локали ОС CI/разработчика), добавить сквозной тест переключения `RUS ↔ ENG` (включая `settings.json`, Зал предков, Памятку правил, Карточку дуэли и проверку отсутствия «сырых» ключей `UI_*`/`PART_*`/`TITLE_*`) |
