# Dwarfcraft — Спецификация Этапа 3: Карьера, Наследие и Сохранения (`Career`, `v0.4-career`)

**Версия правил:** `0.4-career` (боевые правила и каталог `3×3×3` наследуются от `v0.3-variation` без изменений)  
**Дата:** 2026-12-22  
**Владелец:** `gdd`  
**Связанные документы:** `docs/DECISIONS.md` (`DEC-002`–`DEC-007`), `docs/GDD.md` (§2, §6, §8.3, §9.4, §13), `docs/gdd/stage2-parts-catalog.md`

> Этот документ — единственный источник правды по игровым правилам Этапа 3 (карьера `3W/3L`, статистика `CareerStats`, формула подсказки «Коронная часть» `recommended_slot`, таблица титулов/эпитафий, правила генерации потомка и состав сохранений `user://`). Все формулы целочисленные и 100% детерминированные; «TBD» и пробелов нет.

---

## 1. Правила карьеры (`3W / 3L` + ничьи + поток экранов)

### 1.1. Пороги и состояния карьеры (`[CORE]`)
- `CAREER_WIN_TARGET = 3` — очки **Доблести** (`wins`).
- `CAREER_LOSS_TARGET = 3` — очки **Пенсии** (`losses`).
- Состояние карьеры (`CareerOutcome`):
  - `ACTIVE` — карьера продолжается (`wins < 3` и `losses < 3`).
  - `CHAMPION` — **Зал Доблести** (`wins >= 3`; итоговые счета `3–0`, `3–1`, `3–2`).
  - `RETIRED` — **Заслуженная пенсия** (`losses >= 3`; итоговые счета `0–3`, `1–3`, `2–3`).

### 1.2. Учёт результата дуэли (`CareerService.record_duel`)
Игрок всегда является `fighter_a` (`&"player"`). При завершении дуэли (`final_state.finished == true`):

| `DuelState.Outcome` | Изменение `wins` | Изменение `losses` | Изменение `draws` | Изменение `duels_played` | Завершает карьеру? |
|---|---:|---:|---:|---:|---|
| `WINNER_A` (победа игрока) | `+1` | `0` | `0` | `+1` | Да, если стало `wins >= 3` → `CHAMPION` |
| `WINNER_B` (поражение игрока) | `0` | `+1` | `0` | `+1` | Да, если стало `losses >= 3` → `RETIRED` |
| `DRAW` (ничья) | `0` | `0` | `+1` | `+1` | **Нет** (никогда не завершает карьеру и не меняет героя) |

**Обязательные инварианты учёта:**
1. **Защита от двойного зачёта (`recorded_duel_ids`):** если `duel_id` пустой или уже присутствует в `career.recorded_duel_ids`, вызов `record_duel(...)` отклоняется без изменения состояния.
2. **Запрет учёта после завершения:** если `career.is_finished()` (`outcome != ACTIVE`), дальнейшие дуэли этим дварфом не засчитываются и не запускаются.
3. **Между дуэлями одной карьеры:** HP, SP, заряды активки и КД полностью восстанавливаются в начале каждой новой дуэли (`CombatResolver.create_fighter_from_profile`); `profile`, `generation`, счёт `wins/losses/draws` и `CareerStats` сохраняются.
4. **Крайний случай «закрыли игру на экране Пенсии»:** карьера сохраняется в `user://` **сразу** после 3-й победы/поражения в состоянии `outcome = CHAMPION | RETIRED` (до выбора наследия). При следующем запуске игра видит завершённую `active_career` и сразу открывает экран Пенсии, чтобы игрок выбрал 1 из 3 частей предка без потери прогресса.

### 1.3. Поток экранов цикла династии
1. **Рождение героя (`BirthScreen`):** новый дварф поколения `#N` (портрет 4-слойного `DwarfView`, имя, 3 части, 4 стата, активка, 2 пассива; для `generation >= 2` — выделенная рамка/бейдж **«Наследие от <Имя предка>»** на унаследованной части). Одна главная кнопка — **«В таверну!»** (переход к 1-й дуэли).
2. **Дуэль (`DuelScreen`):** в верхней шапке отображается счёт карьеры (`Пок. #N · 2В–1П` + при наличии ничьих `· 1Н`). Кнопка реролла игрока посреди карьеры в карьерном режиме скрыта (реролл доступен только через честный цикл карьеры или отдельную «Новую династию» с подтверждением — для Этапа 3 достаточно базового цикла).
3. **Итог дуэли (`FinishOverlay`):**
   - если карьера `ACTIVE` (`wins < 3` и `losses < 3`) → кнопка **«Следующий соперник»** (новый сгенерированный бот-оппонент, тот же дварф игрока);
   - если карьера завершена (`CHAMPION` или `RETIRED`) → единственная кнопка **«Итоги карьеры»** (переход на экран Пенсии).
4. **Пенсия и выбор наследия (`RetirementScreen`):**
   - верхняя часть — **шарабельная карточка-визитка** (портрет `DwarfView`, поколение `#N`, имя, **Титул** и **Эпитафия**, итог `3–1` + ничьи, 3–4 ключевых числа статистики);
   - нижняя часть — **3 кликабельные карточки частей предка** (`Голова`, `Торс`, `Ноги`) с краткой сводкой статов/активки/пассива; на одной из них горит бейдж **«★ Коронная часть»** (`recommended_slot`) и короткая строка причины;
   - игрок выбирает **любую 1 из 3 частей** (по умолчанию выделена `recommended_slot`, 1 тап меняет выбор) и жмёт **«Передать потомку»** → предок записывается в `ancestors[]`, генерируется потомок (`generation + 1`), выполняется автосохранение в `user://` → переход на экран **Рождения героя**.

---

## 2. Статистика карьеры (`CareerStats`)

Все 19 счётчиков — целые числа (`int`), без `float`. Начальное значение всех счётчиков — `0`, кроме `min_win_hp = -1` (означает «побед ещё не было»).

| Поле (`int`) | Значение по умолчанию | Точное правило накопления (игрок = `fighter_a` / `&"player"`) |
|---|---:|---|
| `duels_played` | `0` | `+1` за каждую засчитанную завершённую дуэль (`wins + losses + draws`) |
| `wins` | `0` | `+1` при `DuelState.Outcome.WINNER_A` |
| `losses` | `0` | `+1` при `DuelState.Outcome.WINNER_B` |
| `draws` | `0` | `+1` при `DuelState.Outcome.DRAW` |
| `total_rounds` | `0` | `+` число разрешённых раундов дуэли (`round_results.size()`) |
| `strike_uses` | `0` | `+1` за каждый раунд, где `action_a.action_id == &"strike"` |
| `guard_uses` | `0` | `+1` за каждый раунд, где `action_a.action_id == &"guard"` |
| `taunt_uses` | `0` | `+1` за каждый раунд, где `action_a.action_id == &"taunt"` |
| `ability_uses` | `0` | `+1` за каждый раунд, где `CombatActions.is_ability_action(action_a.action_id)` |
| `pass_uses` | `0` | `+1` за каждый раунд, где `action_a.action_id == &"pass"` |
| `successful_blocks` | `0` | `+1` за каждое событие `TYPE_ATTACK_BLOCKED` с `actor_id == player_id` и `reason != &"ale_ignores_taunt"` (`guard` против `strike`, `stone_stance` против `strike`/`taunt`/`throwing_axe`) |
| `successful_counters` | `0` | `+1` за каждое событие `TYPE_DAMAGE_DEALT` с `actor_id == player_id` и `reason == &"guard_counter"` |
| `successful_taunts` | `0` | `+1` за каждое событие `TYPE_DAMAGE_DEALT` с `actor_id == player_id` и `reason == &"taunt_hit"` (чистая насмешка по `guard`/`pass`, **не** `taunt_clash`) |
| `physical_damage_dealt` | `0` | сумма `ev.value` по `TYPE_DAMAGE_DEALT` с `actor_id == player_id` и `damage_type == &"physical"` |
| `mental_damage_dealt` | `0` | сумма `ev.value` по `TYPE_DAMAGE_DEALT` с `actor_id == player_id` и `damage_type == &"mental"` |
| `damage_taken` | `0` | сумма `ev.value` по `TYPE_DAMAGE_DEALT` с `target_id == player_id` |
| `hp_restored` | `0` | сумма `ev.value` по `TYPE_HP_RESTORED` с `target_id == player_id` |
| `low_sp_rounds` | `0` | `+1` за каждый раунд дуэли, который игрок начал с `pre_state.fighter_a.stamina < config.strike_cost` |
| `min_win_hp` | `-1` | только при `WINNER_A`: `final_hp` (если `min_win_hp < 0`) иначе `mini(min_win_hp, final_hp)`. При `WINNER_B` и `DRAW` не меняется |

**Любимое действие для карточки (`favorite_action`):**
- Сравниваются 4 счётчика: `strike_uses`, `taunt_uses`, `guard_uses`, `ability_uses`.
- Выбирается максимум; при равенстве фиксированный тайбрейк: **`&"strike"` > `&"taunt"` > `&"guard"` > `&"ability"`**. Если все 4 равны `0` (все раунды пропущены `pass`), возвращается `&"pass"`.

---

## 3. Формула подсказки «Коронная часть» (`recommended_slot`, DEC-007)

Чистая детерминированная функция `compute_recommended_slot(stats: CareerStats) -> StringName` (ноль `float`, ноль `rng`).

### 3.1. Очки вклада 3 слотов
Веса откалиброваны по реальным частотам симулятора `v0.3-variation` (`13 122` дуэли: средние вклады на дуэль `8.12 / 8.16 / 8.20` — погрешность паритета `< 1%`). Так как все 3 очка масштабируются линейно от числа раундов, формула автоматически инвариантна к длине карьеры (будь то `3–0` за 3 боя или `3–2` за 5 боёв + ничьи):

```text
score_torso = strike_uses * 2 + ability_uses * 3
score_head  = taunt_uses  * 2 + successful_taunts * 2
score_legs  = guard_uses  * 2 + successful_blocks * 3
```

### 3.2. Детерминированный выбор и 3-ступенчатый тайбрейк
1. **Ступень 1 (основной счёт):** побеждает слот с максимальным из `score_torso`, `score_head`, `score_legs`.
2. **Ступень 2 (тайбрейк по результативным срабатываниям):** если 2 или 3 слота разделили максимум, среди этих лидеров сравнивается профильный результативный счётчик:
   - `torso` → `ability_uses`
   - `head` → `successful_taunts`
   - `legs` → `successful_blocks`
3. **Ступень 3 (финальный фиксированный порядок при полном равенстве, включая `0 / 0 / 0`):**
   **`&"torso"` > `&"head"` > `&"legs"`** (Торс несёт активную способность — самый ощутимый выбор по умолчанию).

### 3.3. Код и текст причины подсказки (`recommended_reason_code`)

| Условие | `recommended_slot` | `recommended_reason_code` | Текст на экране Пенсии |
|---|---|---|---|
| `score_torso == 0` и `score_head == 0` и `score_legs == 0` | `&"torso"` | `&"style_default"` | «Надёжный выбор для нового поколения» |
| Победил `torso` (и `score_torso > 0`) | `&"torso"` | `&"style_torso"` | «Тащил силовыми ударами и спецприёмом» |
| Победил `head` (и `score_head > 0`) | `&"head"` | `&"style_head"` | «Задавил соперников острым языком» |
| Победил `legs` (и `score_legs > 0`) | `&"legs"` | `&"style_legs"` | «Выстоял в глухой защите и на блоках» |

---

## 4. Детерминированная таблица титулов и эпитафий (карточка-визитка)

Проверяется **строго сверху вниз** (первое совпавшее правило выигрывает) для завершённой карьеры (`outcome == CHAMPION` или `RETIRED`). Таблица полная: любой возможный исход (`3–0`, `3–1`, `3–2`, `2–3`, `1–3`, `0–3`) и любой `recommended_slot` гарантированно получают титул и эпитафию. Титулы **не дают игровых бонусов**.

| Приоритет | `title_id` (`StringName`) | Точное условие | Титул (`career_title`) | Эпитафия (`career_epitaph`) |
|---:|---|---|---|---|
| 1 | `&"title_undefeated_champion"` | `wins == 3` и `losses == 0` и `draws == 0` | Непобедимый Чемпион Таверны | Три боя, три победы — ни царапины на репутации! |
| 2 | `&"title_last_stand"` | `wins == 3` и `min_win_hp >= 1` и `min_win_hp <= 10` | Чудом Уцелевший | Вырвал победу на волоске — в таверне до сих пор не верят. |
| 3 | `&"title_stubborn_duelist"` | `draws >= 2` (при `wins == 3` или `losses == 3`) | Мастер Вечных Ничьих | Спорил кулаками до хрипоты и не уступил ни пяди. |
| 4 | `&"title_champion_torso"` | `wins == 3` и `recommended_slot == &"torso"` | Костолом Зала Доблести | Решал все споры кулаком и коронным приёмом. |
| 5 | `&"title_champion_head"` | `wins == 3` и `recommended_slot == &"head"` | Король Кабацких Насмешек | Доводил соперников до слёз раньше, чем поднимал кулак. |
| 6 | `&"title_champion_legs"` | `wins == 3` и `recommended_slot == &"legs"` | Несдвигаемая Стена | Переждал все удары и забрал три кружки победителя. |
| 7 | `&"title_bitter_zero"` | `losses == 3` и `wins == 0` | Озлобленный Завсегдатай | Ни одной победы, но клятву мести передал потомкам! |
| 8 | `&"title_close_retirement"` | `losses == 3` и `wins == 2` | В Шаге от Славы | Две победы в кармане — до легенды не хватило одного удара. |
| 9 | `&"title_retired_torso"` | `losses == 3` и `recommended_slot == &"torso"` | Упрямый Драчун на Пенсии | Бил от души, но таверна оказалась крепче. |
| 10 | `&"title_retired_head"` | `losses == 3` и `recommended_slot == &"head"` | Непонятый Шутник | Острил до последнего раунда, пока не отправили отдыхать. |
| 11 | `&"title_retired_legs"` | `losses == 3` и `recommended_slot == &"legs"` | Усталый Страж Лавки | Держал стойку изо всех сил и честно заработал пенсию. |

---

## 5. Правила генерации потомка (`DwarfGenerator.generate_successor`)

### 5.1. Метаданные династии в `DwarfProfile` (обратно совместимо с Этапом 2)
К существующим полям `DwarfProfile` добавляются 5 полей с безопасными дефолтами для основателя и Core Lab:
- `generation: int = 1` (`1` для основателя династии, `parent.generation + 1` для потомка);
- `inherited_slot: StringName = &""` (`&""` для основателя; иначе `&"head"`, `&"torso"` или `&"legs"`);
- `inherited_part_id: StringName = &""` (`&""` для основателя; иначе `part_id` унаследованной части);
- `parent_dwarf_id: String = ""` (ID непосредственного предка, `""` для основателя);
- `parent_display_name: String = ""` (имя предка для бейджа «От предка <Имя>», `""` для основателя).

### 5.2. Детерминированный алгоритм сборки потомка
Вход: `(catalog, config, parent, inherited_slot, generation_seed, dwarf_id = "")`. Проверка валидности: `catalog.is_complete()`, `parent != null`, `DwarfSlots.is_valid_slot(inherited_slot)`. Создаётся локальный `rng` с `rng.seed = generation_seed`:

1. **Унаследованный слот:** берётся часть `parent.get_part_for_slot(inherited_slot)` (если передана из старого экземпляра — резолвится по `catalog.find_part(part_id)`).
2. **Правило свежести 2 остальных слотов (избегаем клонов предка!):**
   - Слоты обходятся в фиксированном порядке: `head` → `torso` → `legs`, пропуская `inherited_slot`.
   - Для каждого неунаследованного слота строится отфильтрованный список `candidates` = все части слота из `catalog`, у которых `part.part_id != parent_part.part_id`.
   - Если `candidates` пуст (например, в тестовом каталоге только 1 часть в этом слоте), используется полный список слота из `catalog`.
   - Выбор делается через `candidates[rng.randi_range(0, candidates.size() - 1)]`.
   - **Гарантия для `3×3×3` каталога:** на каждом из 2 неунаследованных слотов выпадает одна из 2 *новых* частей (`2 × 2 = 4` свежих варианта), поэтому потомок **никогда** не повторяет целиком сборку предка и всегда зримо несёт ровно 1 фамильную часть!
3. **Имя потомка (мягкий анти-дубль базового имени):**
   - Базовое имя выбирается из `catalog.base_names`, исключая первое слово `parent.display_name` (если после фильтрации остался хотя бы 1 вариант).
   - Прозвище выбирается стандартно по `rng` из 3 слотов нового героя (`[torso, head, legs]`), как в `DwarfGenerator.generate_name(...)`.
4. **Инварианты горизонтальности (`DEC-003`, `DEC-007`):**
   - Итоговые `DwarfStats` считаются ровно через `DwarfGenerator.build_profile(...)` — **строгий `0 BP` бюджет**, ноль бонусов за `generation` или прошлые победы.
   - Наследие **не накапливается**: в потомке записан ровно 1 `inherited_slot` от непосредственного предка. Если в 3-м поколении игрок снова выберет ту же часть, она перейдёт в 3-е поколение как единственная унаследованная часть, а остальные 2 слота вновь обновятся.

---

## 6. Состав данных для сохранения в `user://` (`DEC-004`)

- **Файл:** `user://career_save.json` (UTF-8 JSON, атомарная запись через временный файл `user://career_save.tmp` с заменой, закрытие `FileAccess` сразу после записи).
- **Моменты автосохранения (Web/APK-безопасно, без опоры на `WM_CLOSE_REQUEST`):**
  1. Сразу при старте новой династии (поколение `#1`).
  2. Сразу после учёта каждой завершённой дуэли (включая переход в `CHAMPION` / `RETIRED` до выбора наследия).
  3. Сразу после выбора наследия и рождения потомка (`generation + 1`).
- **Повреждённый файл (GDD §9.4):** не перезаписывается молча — при ошибке парсинга или несовместимой `schema_version` сохраняется копия `user://career_save.corrupt.json` (если доступно), возвращается явный статус ошибки и безопасно создаётся свежая династия без падения игры.
- **Принцип пересборки профиля:** в JSON хранятся `head_part_id`, `torso_part_id`, `legs_part_id`, а числовые `DwarfStats`, `ability` и `passive_ids` **пересобираются из `DwarfPartCatalog` + `BalanceConfig` при загрузке** — это исключает рассинхрон при будущих патчах баланса.

### 6.1. Логическая схема JSON (`schema_version = 1`)

```json
{
  "schema_version": 1,
  "ruleset_version": "0.4-career",
  "next_seed": 20261223,
  "duel_counter": 4,
  "active_career": {
    "career_id": "career_g2_1",
    "outcome": "active",
    "profile": {
      "dwarf_id": "dwarf_20261222_head_bard_torso_brewer_legs_slippers",
      "display_name": "Брин Хмельной",
      "head_part_id": "head_bard",
      "torso_part_id": "torso_brewer",
      "legs_part_id": "legs_slippers",
      "generation": 2,
      "inherited_slot": "torso",
      "inherited_part_id": "torso_brewer",
      "parent_dwarf_id": "dwarf_1001_head_bucket_torso_brewer_legs_iron_boots",
      "parent_display_name": "Торвальд Ведроголовый",
      "generation_seed": 20261222,
      "ruleset_version": "0.4-career"
    },
    "stats": {
      "duels_played": 2,
      "wins": 1,
      "losses": 1,
      "draws": 0,
      "total_rounds": 17,
      "strike_uses": 5,
      "guard_uses": 5,
      "taunt_uses": 5,
      "ability_uses": 2,
      "pass_uses": 0,
      "successful_blocks": 2,
      "successful_counters": 2,
      "successful_taunts": 2,
      "physical_damage_dealt": 94,
      "mental_damage_dealt": 46,
      "damage_taken": 122,
      "hp_restored": 16,
      "low_sp_rounds": 2,
      "min_win_hp": 19
    },
    "recorded_duel_ids": ["career_g2_d3", "career_g2_d4"]
  },
  "ancestors": [
    {
      "dwarf_id": "dwarf_1001_head_bucket_torso_brewer_legs_iron_boots",
      "display_name": "Торвальд Ведроголовый",
      "generation": 1,
      "head_part_id": "head_bucket",
      "torso_part_id": "torso_brewer",
      "legs_part_id": "legs_iron_boots",
      "inherited_slot": "",
      "inherited_part_id": "",
      "parent_display_name": "",
      "passed_slot": "torso",
      "passed_part_id": "torso_brewer",
      "outcome": "champion",
      "wins": 3,
      "losses": 1,
      "draws": 0,
      "total_rounds": 34,
      "recommended_slot": "legs",
      "title_id": "title_champion_legs",
      "career_title": "Несдвигаемая Стена",
      "career_epitaph": "Переждал все удары и забрал три кружки победителя.",
      "favorite_action": "guard"
    }
  ]
}
```

*(Поле `ancestors` хранит завершённые записи `AncestorRecord` в хронологическом порядке — прямой задел под Зал предков Этапа 4 без реализации самого экрана Зала предков на Этапе 3.)*

---

## 7. Числовые фикстуры для юнит-тестов (`gameplay` / `tester`)

1. **Фикстура 1 (переходы `3W/3L`, ничьи и идемпотентность `duel_id`):**
   - Последовательность дуэлей: `d1 = WINNER_A`, `d2 = DRAW`, `d2 = DRAW` (дубль — игнорируется!), `d3 = WINNER_B`, `d4 = WINNER_A`, `d5 = WINNER_A`.
   - Итог: `wins = 3`, `losses = 1`, `draws = 1`, `duels_played = 5`, `outcome = CHAMPION`. Попытка записать `d6 = WINNER_B` отклоняется (`outcome` и `losses` не меняются).
2. **Фикстура 2 (формула `recommended_slot` и все 3 ступени тайбрейка):**
   - **2a (явный лидер `head`):** `strike=4, ability=1` (`score_torso = 11`); `taunt=5, successful_taunts=2` (`score_head = 14`); `guard=3, successful_blocks=2` (`score_legs = 12`) → `recommended_slot = &"head"`, `reason = &"style_head"`.
   - **2b (равенство ступени 1, победа на ступени 2):** `strike=3, ability=2` (`score_torso = 12`, `tie2 = 2`); `guard=3, successful_blocks=2` (`score_legs = 12`, `tie2 = 2`); `taunt=3, successful_taunts=3` (`score_head = 12`, `tie2 = 3`) → `recommended_slot = &"head"`.
   - **2c (полное равенство ступеней 1 и 2 → ступень 3):** `strike=3, ability=2` (`12 / 2`) vs `guard=3, successful_blocks=2` (`12 / 2`) → `recommended_slot = &"torso"` (`torso > head > legs`).
   - **2d (все раунды `pass` → `0 / 0 / 0`):** `recommended_slot = &"torso"`, `reason = &"style_default"`, `favorite_action = &"pass"`.
3. **Фикстура 3 (приоритет титулов):**
   - `wins=3, losses=0, draws=0, min_win_hp=5` → приоритет 1 побеждает приоритет 2: `title_undefeated_champion` («Непобедимый Чемпион Таверны»).
   - `wins=3, losses=1, draws=0, min_win_hp=8` → `title_last_stand` («Чудом Уцелевший»).
   - `wins=0, losses=3, draws=2, recommended_slot=&"legs"` → приоритет 3 побеждает приоритет 7: `title_stubborn_duelist` («Мастер Вечных Ничьих»).
   - `wins=0, losses=3, draws=0, recommended_slot=&"head"` → `title_bitter_zero` («Озлобленный Завсегдатай»).
4. **Фикстура 4 (генерация потомка и отсутствие накопления):**
   - Предок `gen=1` (`head_bucket`, `torso_brewer`, `legs_iron_boots`, имя `"Торвальд Ведроголовый"`), выбран `inherited_slot = &"torso"`.
   - Потомок `gen=2`: `torso.part_id == &"torso_brewer"`, `head.part_id != &"head_bucket"`, `legs.part_id != &"legs_iron_boots"`, `inherited_slot == &"torso"`, `inherited_part_id == &"torso_brewer"`, `parent_display_name == "Торвальд Ведроголовый"`, базовое имя `!= "Торвальд"`, статы равны сумме базы и новых 3 частей (`0 BP` без бонуса за `generation = 2`).
   - Поколение `gen=3` (унаследовано `legs`): в профиле хранится **только** `inherited_slot = &"legs"` от `gen=2`, никакого накопления `torso` из `gen=1`.
