# Dwarfcraft — Спецификация расширения контента `5×5×5 = 125` комбинаций (`v0.7-expansion`)

**Версия правил:** `0.7-expansion` (расширение `v0.3-variation` с полной обратной совместимостью `DC1-` кодов Этапа 5A)  
**Дата:** 2026-12-23  
**Владелец:** `gdd`  
**Связанные документы:** `docs/gdd/stage2-parts-catalog.md`, `docs/DECISIONS.md` (`DEC-001`–`DEC-007`), `docs/architecture/stage5a-ghost-duels-contract.md`, `docs/art/pipeline.md`, `docs/architecture/l10n-contract.md`

> Этот документ задаёт **+6 новых модульных частей** (`+2 head`, `+2 torso`, `+2 legs`), **2 новые активные способности** (`headbutt`, `ancestral_roast`), **4 новых целочисленных пассива**, полную матрицу `9×9`, веса для `ProfileBotStrategy` и `GhostBotStrategy`, **4 тестовые фикстуры**, визуальные брифы **8 новых PNG** для `art` и таблицу **59 новых ключей RU + EN** для `content/l10n/strings.csv`. Пробелов и «TBD» нет.

---

## 1. Обратная совместимость `GhostCodec` (`DC1-`) и инварианты бюджета `0 BP`

### 1.1. Фиксированные индексы `GhostCodec` (`src/domain/ghost/ghost_codec.gd`)
Первые 3 элемента каждого слота (`0..2`) и первые 18 прозвищ (`1..18`) **НЕ МЕНЯЮТСЯ** — все ранее сгенерированные коды `DC1-` остаются валидными навсегда. Новые части строго дописываются на индексы **`3` и `4`**, а 12 новых прозвищ — на индексы **`19..30`**:

| Слот | Индексы `0..2` (существующие) | Индекс `3` (новый) | Индекс `4` (новый) |
|---|---|---|---|
| `HEAD_PART_IDS` | `head_bucket`, `head_bard`, `head_horned` | **`head_miner`** | **`head_crown`** |
| `TORSO_PART_IDS` | `torso_blacksmith`, `torso_brewer`, `torso_bouncer` | **`torso_berserker`** | **`torso_skald`** |
| `LEGS_PART_IDS` | `legs_iron_boots`, `legs_slippers`, `legs_pegleg` | **`legs_spring_boots`** | **`legs_kilt`** |

### 1.2. Проверка `0 BP` бюджета и экстремумов по всем `125` сборкам (`5×5×5`)
Базовое шасси и правило обмена неизменны (`75 HP / 20 STR / 15 CHA / 60 max_SP / 40 start_SP`; `1 BP` ≈ `4 HP` ≈ `2 STR` ≈ `2 CHA` ≈ `5..10 max_SP`). Каждая из 15 частей каталога имеет **нулевую нетто-дельту (`0 BP`)**.

| Параметр | Мин. среди 125 | Макс. среди 125 | Среднее по 125 | Проверка баланса |
|---|---:|---:|---:|---|
| `max_hp` | `63` (`-4 -4 -4`) | `87` (`+4 +4 +4`) | `74.2` | Границы `±16%` идентичны `3×3×3`; ни одна сборка не умирает с 2 обычных Ударов |
| `strength` | `18` (`-2`) | `24` (`+2 +2`) | `20.4` | Макс. `24 STR` против `63 HP` требует 3 чистых Удара (`72 >= 63`) |
| `charisma` | `11` (`-2 -2`) | `19` (`+2 +2`) | `14.6` | Макс. бесплатная Насмешка `19` остаётся ниже базового Удара `20` |
| `max_stamina` | `55` (`-5`) | `90` (`+10 +10 +10`) | `64.0` | **У всех 125 сборок `starting_stamina + 15 <= max_stamina`** (`40+15=55`, у `slippers` `50+15=65<=70`, у `pegleg` `40+19=59<=60`) — **0 сборок сливают блок 1-го раунда в кап!** |

---

## 2. Новые Торсы (`+2 torso` = 4 PNG) и 2 новые активные способности

Оба торса выдержаны в теме **тавернской рукопашки + подручного реквизита (`DEC-006`)**, строго в 4 слоях (`Legs`, `Torso`, `Head`, `FrontArm`, без `BackArm` и без длинных топоров в `FrontArm`).

### 2.1. Сводка 2 новых Торсов

| Индекс | `part_id` | RU / EN название | `hp` | `str` | `cha` | `sp` | Прозвища RU / EN (`EPITHETS` 19–22) | Активка (`ability_id`) |
|---:|---|---|---:|---:|---:|---:|---|---|
| `3` | `torso_berserker` | Кабацкий буян / Tavern Bruiser | `+4` | `0` | `-2` | `0` | `Буян` (`the Bruiser`), `Цепной Кулак` (`Chainfist`) | **`headbutt`** (Удар головой) |
| `4` | `torso_skald` | Скальд-заводила / Tavern Skald | `-4` | `0` | `+2` | `0` | `Горлопан` (`Loudmouth`), `Трубач` (`Hornblower`) | **`ancestral_roast`** (Проклятие предков) |

### 2.2. Точные параметры 2 новых активных способностей

| `ability_id` | RU / EN название | Цена SP | Цена HP (самоурон) | Зарядов | КД | Урон / тип | Эффект и условия |
|---|---|---:|---:|---:|---:|---|---|
| **`headbutt`** | Удар головой / Headbutt | `0` | **`8 HP`** (требует `hp > 8`!) | `1` | `0` | **`24` физ.** (+`R`) | Работает даже при `0 SP`! **Перебивает `strike`** (наносит полные `24`, но получает половинный отпор `floor(S_opp/2)`), **прерывает `taunt`, `throwing_axe`, `ale_gulp`, `ancestral_roast`**. **Жестоко контрится `guard` и `stone_stance`** (блок `0` урона + контратака + `+10 SP` защитнику, итого `-16 HP` Буяну!). |
| **`ancestral_roast`** | Проклятие предков / Ancestral Roast | `10` | `0` | `1` | `0` | **`18` мент.** (+`R`) | **Единственная активка, пробивающая `stone_stance`!** Также **пробивает `guard`** (без контры и бонуса SP) и **перекрикивает `taunt`**. При чистом попадании дополнительно **сжигает `15 SP`** у выжившего соперника! **Игнорируется `ale_gulp`** («пьяному плевать!»), **прерывается физическими `strike`, `throwing_axe`, `headbutt`**. |

**Особые правила 2 новых активок (`CombatResolver`):**
1. **Доступность `headbutt` по HP (`ERR_INSUFFICIENT_HP = &"insufficient_hp"`):** `headbutt` доступен на начало раунда только если `fighter.hp > ability.self_damage_hp` (`hp >= 9`), чтобы нельзя было добить самого себя ценой способности.
2. **Оплата самоурона `headbutt` (Шаг 3):** при выборе `headbutt` (даже если его заблокировали!) `fighter.hp = maxi(1, fighter.hp - 8)` **до** применения входящего урона соперника. Ярость на цену `8 HP` **не влияет**. Эмитится `TYPE_STATUS_APPLIED` (`actor_id = fighter`, `target_id = fighter`, `value = 8`, `reason = REASON_HEADBUTT_SELF_COST`) — не искажает счётчик `CareerStats.damage_taken` от врага, но даёт UI попап `"-8 HP"`.
3. **Сжигание SP от `ancestral_roast` (Шаг 7b):** применяется только при попадании по `guard`, `taunt`, `stone_stance` или `pass` (НЕ при `ancestral_roast_clash`, НЕ при прерывании, НЕ при игноре `ale_gulp`) и только если цель выжила (`hp > 0`), **до** Шага 8 (регена SP): `victim.stamina = clampi(victim.stamina - 15, 0, victim.stats.max_stamina)`. Эмитится `TYPE_STAMINA_SPENT` (`actor_id = roaster`, `target_id = victim`, `value = drained`, `reason = REASON_ANCESTRAL_ROAST_DRAIN`).
4. **Защита `head_bard` (`heckler_momentum`):** триггерится только на базовую `taunt`, **не** на `ancestral_roast`. Зато `head_bucket` (`thick_skull`, `-2` к любому входящему `DAMAGE_MENTAL`, min 1) **работает** против `ancestral_roast` (`18 → 16` до Ярости).

---

## 3. Новые Головы (`+2 head`) и Новые Ноги (`+2 legs`) — 4 новых целочисленных пассива

Ни один пассив не добавляет кнопку боя, не использует RNG и не вводит многораундовых дебафф-таймеров в `CombatantState`.

### 3.1. Слот `head` (индексы `3`, `4`)

| Индекс | `part_id` | RU / EN название | `hp` | `str` | `cha` | `sp` | Прозвища RU / EN (`EPITHETS` 23–26) | `passive_id` | Точное целочисленное правило пассива |
|---:|---|---|---:|---:|---:|---:|---|---|---|
| `3` | `head_miner` | Шахтёрская каска / Miner's Helmet | `0` | `+2` | `-2` | `0` | `Рудокоп` (`Digger`), `Копчёный` (`Sootbeard`) | **`candle_focus`** (Свет свечи / Candle Focus) | Если владелец **начал раунд** с `stamina < config.strike_cost` (`< 20 SP`, фиксируется до списания цены хода!) и выжил (`hp > 0`), на Шаге 8 он дополнительно восстанавливает **`+3 SP`** (итого `+8 SP` вместо `+5`, clamp `max_stamina`). |
| `4` | `head_crown` | Жестяная корона / Tin Crown | `-4` | `0` | `0` | `+10` | `Самозванец` (`Pretender`), `Король Кабака` (`Tavern King`) | **`royal_boast`** (Царский гонор / Royal Boast) | В раундах **«Ярости»** (`rage_bonus > 0`, с 8-го раунда) каждый **ненулевой** урон, наносимый владельцем (физ. или мент., включая размен, контратаку и активку), дополнительно увеличен на **`+2 HP`** сверх Ярости! |

### 3.2. Слот `legs` (индексы `3`, `4`)

| Индекс | `part_id` | RU / EN название | `hp` | `str` | `cha` | `sp` | Прозвища RU / EN (`EPITHETS` 27–30) | `passive_id` | Точное целочисленное правило пассива |
|---:|---|---|---:|---:|---:|---:|---|---|---|
| `3` | `legs_spring_boots` | Пружинные сапоги / Spring Boots | `0` | `0` | `0` | `0` | `Попрыгун` (`Springheel`), `Пружина` (`Coilspring`) | **`opening_lunge`** (Первый выпад / First Lunge) | В **1-м раунде дуэли (`round_index == 1`)** любой **ненулевой физический урон**, наносимый владельцем (`strike`, `strike_clash`, `guard_counter`, `throwing_axe`, `headbutt`), увеличен на **`+5 HP`** до Ярости. |
| `4` | `legs_kilt` | Клетчатый килт / Battle Kilt | `+4` | `0` | `0` | `-5` | `Горец` (`Highlander`), `Килтоносец` (`Kilted`) | **`grit_guard`** (Упрямый норов / Stubborn Grit) | Когда обычный **`strike`** владельца **прерывает** действие соперника (`taunt`, `throwing_axe`, `ale_gulp` или `ancestral_roast`), этот Удар дополнительно наносит **`+3 HP`** физического урона до Ярости. |

---

## 4. Полная матрица взаимодействий `9×9` (новые строки и столбцы)

Все 49 пар старой матрицы `7×7` (`strike`, `guard`, `taunt`, `pass`, `throwing_axe`, `ale_gulp`, `stone_stance`) **остаются на 100% без изменений** (`docs/gdd/stage2-parts-catalog.md` §5.1). Ниже — все **32 новые ячейки** (строгая зеркальная симметрия A ↔ B).

Обозначения: `S` — `strength`; `K` — `guard_counter_damage` (`8`); `+R` — Ярость (`+5` с 8-го раунда) + `royal_boast` (`+2` при `R > 0`); `блок-SP` — `+10 SP` (+`steady_peg` `+4 SP`).

### 4.1. Строка `A = headbutt` (`0 SP`, самоурон `8 HP` всегда) против всех 9 действий `B`

| `B` | Исход для `A` (`headbutt`) и `B` | `DuelEvent.reason` / `summary_code` |
|---|---|---|
| **`strike`** | A **перебивает** Удар: A наносит физ. `24` (+`opening_lunge` +`R`) по B; B наносит половинный физ. отпор `floor(S_b/2)` (+`opening_lunge` +`R`) по A (`ram_clash` **не** срабатывает) | `REASON_HEADBUTT_OVERPOWERS_STRIKE` + `REASON_STRIKE_CLASH` (для отпора B) / `SUMMARY_HEADBUTT_OVERPOWER` |
| **`guard`** | B **блокирует** (`0` урона B); B наносит контр-физ. `K_b` (+`iron_stance` +`opening_lunge` +`R`) по A и получает `блок-SP` | `REASON_GUARD_BLOCKS_HEADBUTT` + `REASON_GUARD_COUNTER` / `SUMMARY_HEADBUTT_BLOCKED` |
| **`taunt`** | A **прерывает** B: A наносит физ. `24` (+`opening_lunge` +`R`) по B; B наносит `0` | `REASON_HEADBUTT_INTERRUPTS_TAUNT` / `SUMMARY_HEADBUTT_HIT` |
| **`pass`** | A наносит физ. `24` (+`opening_lunge` +`R`) по B; B наносит `0` | `REASON_HEADBUTT_HIT` / `SUMMARY_HEADBUTT_HIT` |
| **`throwing_axe`** | A **прерывает** топор B: A наносит физ. `24` (+`opening_lunge` +`R`) по B; B теряет `10 SP` и `1` заряд | `REASON_HEADBUTT_INTERRUPTS_AXE` / `SUMMARY_HEADBUTT_HIT` |
| **`ale_gulp`** | A **прерывает** эль B: A наносит физ. `24` (+`opening_lunge` +`R`) по B; B не лечится, теряет `1` заряд и КД `2` | `REASON_HEADBUTT_INTERRUPTS_ALE` / `SUMMARY_HEADBUTT_HIT` |
| **`stone_stance`** | B **блокирует** (`0` урона B); B наносит контр-физ. `K_b` (+`iron_stance` +`opening_lunge` +`R`) по A, получает `блок-SP` и тратит `1` заряд | `REASON_STONE_STANCE_BLOCKS_HEADBUTT` + `REASON_GUARD_COUNTER` / `SUMMARY_STONE_STANCE_COUNTER` |
| **`headbutt`** | Оба платят `8 HP` самоурон + оба получают половинный физ. урон `floor(24/2) = 12` (+`opening_lunge` +`R`) | `REASON_HEADBUTT_CLASH` / `SUMMARY_HEADBUTT_CLASH` |
| **`ancestral_roast`** | A **прерывает** проклятие B: A наносит физ. `24` (+`opening_lunge` +`R`) по B; B наносит `0` урона и `0` SP-дрейна, теряет `10 SP` и `1` заряд | `REASON_HEADBUTT_INTERRUPTS_ROAST` / `SUMMARY_HEADBUTT_HIT` |

### 4.2. Строка `A = ancestral_roast` (`10 SP`, `1` заряд) против всех 9 действий `B`

| `B` | Исход для `A` (`ancestral_roast`) и `B` | `DuelEvent.reason` / `summary_code` |
|---|---|---|
| **`strike`** | B **прерывает** A: B наносит физ. `S_b` (+`grit_guard` `+3` +`opening_lunge` +`R`) по A; A наносит `0` урона и `0` SP-дрейна, теряет `10 SP` и `1` заряд | `REASON_STRIKE_INTERRUPTS_ROAST` / `SUMMARY_ROAST_INTERRUPTED` |
| **`guard`** | A **пробивает `guard`**: A наносит мент. `18` (-`thick_skull` +`R`) по B и **сжигает `15 SP`** у B; у B нет контры и нет `блок-SP` | `REASON_ROAST_PIERCES_GUARD` + `REASON_ANCESTRAL_ROAST_DRAIN` / `SUMMARY_ROAST_HIT` |
| **`taunt`** | A **перекрикивает `taunt`**: A наносит мент. `18` (-`thick_skull` +`R`) по B и **сжигает `15 SP`** у B; B наносит `0` (`heckler_momentum` **не** срабатывает) | `REASON_ROAST_INTERRUPTS_TAUNT` + `REASON_ANCESTRAL_ROAST_DRAIN` / `SUMMARY_ROAST_HIT` |
| **`pass`** | A наносит мент. `18` (-`thick_skull` +`R`) по B и **сжигает `15 SP`** у B | `REASON_ROAST_HIT` + `REASON_ANCESTRAL_ROAST_DRAIN` / `SUMMARY_ROAST_HIT` |
| **`throwing_axe`** | B **прерывает** A: B наносит физ. `12` (+`opening_lunge` +`R`) по A; A наносит `0` урона и `0` SP-дрейна | `REASON_THROWING_AXE_INTERRUPTS_ROAST` / `SUMMARY_ROAST_INTERRUPTED` |
| **`ale_gulp`** | B **игнорирует** проклятие (`0` урона, `0` SP-дрейна); B спокойно пьёт (`+8 HP`, `+25 SP` + реген); A тратит `10 SP` и `1` заряд | `REASON_ALE_IGNORES_ROAST` / `SUMMARY_ALE_GULP_SUCCESS` |
| **`stone_stance`** | A **пробивает `stone_stance`!** A наносит мент. `18` (-`thick_skull` +`R`) по B и **сжигает `15 SP`** у B; у B нет контры и нет `блок-SP`, B тратит `1` заряд | `REASON_ROAST_PIERCES_STONE_STANCE` + `REASON_ANCESTRAL_ROAST_DRAIN` / `SUMMARY_ROAST_PIERCES_STONE` |
| **`headbutt`** | B **прерывает** A: B платит `8 HP` самоурон, наносит физ. `24` (+`opening_lunge` +`R`) по A; A наносит `0` урона и `0` SP-дрейна | `REASON_HEADBUTT_INTERRUPTS_ROAST` / `SUMMARY_HEADBUTT_HIT` |
| **`ancestral_roast`** | Оба получают половинный мент. урон `floor(18/2) = 9` (-`thick_skull` +`R`); **без** доп. сжигания SP (оба уже потратили `10 SP` и `1` заряд) | `REASON_ROAST_CLASH` / `SUMMARY_ROAST_CLASH` |

### 4.3. Расширенный детерминированный порядок расчёта (`CombatResolver`)
1. **Валидация + фиксация `started_low_sp_a/b`** (`stamina < strike_cost` на начало раунда; для `headbutt` дополнительно `hp > self_damage_hp`, иначе `ERR_INSUFFICIENT_HP`).
2. **Раскрытие действий + расчёт `rage_bonus`.**
3. **Списание цены SP, цены самоурона HP (`headbutt`: `hp = maxi(1, hp - 8)`, `REASON_HEADBUTT_SELF_COST`), зарядов и установка КД.**
4. **Матрица `9×9`.**
5. **Пассивы модификации базового урона (только при `base_dmg > 0`, ДО Ярости):**
   - атакующие физ.: `ram_clash` (`+3` на `strike_clash`), `iron_stance` (`+2` на `guard_counter`), `opening_lunge` (`+5` на любой физ. урон в Раунде 1), `grit_guard` (`+3` на `strike`, прервавший `taunt`/`throwing_axe`/`ale_gulp`/`ancestral_roast`);
   - защитный мент.: `thick_skull` (`maxi(1, dmg - 2)` на любой `DAMAGE_MENTAL`).
6. **Ярость + `royal_boast` (только при `dmg > 0`):** `final_dmg = dmg + rage_bonus`, затем если `rage_bonus > 0` и у атакующего `royal_boast` → `final_dmg += 2` (`REASON_PASSIVE_ROYAL_BOAST`).
7. **Одновременное применение урона и лечения `ale_gulp` к HP** → затем **сжигание `15 SP` от `ancestral_roast`** выжившей цели (`hp > 0`, до регена).
8. **Восстановление SP выжившим (`hp > 0`) в фиксированном порядке:** `base_regen (+5)` → `passive_candle_focus (+3)` → `guard_bonus (+10)` → `passive_steady_peg (+4)` → `passive_heckler_sp (+5)` → `ale_gulp_sp (+25)`.
9. **Запись в `history` и проверка конца дуэли.**

---

## 5. Четыре числовые тестовые фикстуры (`gameplay` / `tester`)

1. **Фикстура 1 (`headbutt` vs `strike` с `legs_spring_boots` в Раунде 1 + проверка `ERR_INSUFFICIENT_HP`):**
   - Раунд 1: A (`head_horned` + `torso_berserker` + `legs_spring_boots`, `79 HP, 40 SP`) играет `headbutt`; B (`head_horned` + `torso_blacksmith` + `legs_pegleg`, `71 HP, STR=22, 40 SP`) играет `strike`.
   - Шаг 3: A платит `8 HP` → `71 HP`, `0` зарядов; B платит `20 SP` → `20 SP`.
   - Шаг 4–5: A наносит `24 + 5 (opening_lunge) = 29` физ. урона → B падает с `71` до **`42 HP`**. B наносит половинный отпор `floor(22/2) = 11` (`ram_clash` не работает!) → A падает с `71` до **`60 HP`**.
   - Шаг 8: A → `45 SP`, B → `25 SP`.
   - Проверка граничного случая: при `A.hp == 8` `is_action_available(..., &"headbutt")` возвращает `false`, а `get_ability_unavailable_reason` возвращает `ERR_INSUFFICIENT_HP`.
2. **Фикстура 2 (`headbutt` vs `guard` с `legs_iron_boots` — жестокое наказание блоком):**
   - Раунд 2: A (`torso_berserker`, `50 HP, 40 SP`) играет `headbutt`; B (`legs_iron_boots`, `75 HP, 30 SP`) играет `guard`.
   - A платит `8 HP` → `42 HP`; B блокирует (`0` урона B), наносит контратаку `8 + 2 (iron_stance) = 10 HP` → A падает до **`32 HP`** (`-18 HP` суммарно!).
   - SP: A → `45 SP`, B → `30 + 5 + 10 = 45 SP`.
3. **Фикстура 3 (`ancestral_roast` пробивает `stone_stance` на Раунде 8 с `head_crown` vs `head_bucket`):**
   - Раунд 8 (`rage_bonus = +5`): A (`head_crown` + `torso_skald` + `legs_pegleg`, `67 HP, 40 SP`) играет `ancestral_roast`; B (`head_bucket` + `torso_bouncer` + `legs_pegleg`, `83 HP, 25 SP`) играет `stone_stance`.
   - Урон A по B: база `18` → `thick_skull` (`18 - 2 = 16`) → `+5` Ярость (`21`) → `+2` `royal_boast` = **`23 HP`** → B падает до **`60 HP`**!
   - Сжигание SP (Шаг 7b): B `25 - 15 = 10 SP`; затем Шаг 8 (без блок-бонуса!): B `10 + 5 = 15 SP` (заблокирован от Удара на Раунде 9!), A `40 - 10 + 5 = 35 SP`, оба с `0` зарядов.
4. **Фикстура 4 (`strike` с `legs_kilt` прерывает `ancestral_roast` + `head_miner` выходит из низкого SP):**
   - Раунд 2: A (`head_miner` + `torso_bouncer` + `legs_kilt`, `83 HP, STR=20`, `20 SP`) играет `strike`; B (`head_miner` + `torso_skald` + `legs_pegleg`, `71 HP, 15 SP` → `started_low_sp_b = true`!) играет `ancestral_roast` (`10 SP`).
   - A прерывает `ancestral_roast` и наносит `20 + 3 (grit_guard) = 23 HP` → B падает до **`48 HP`**, A получает `0` урона и `0` SP-дрейна.
   - SP: A (`started_low_sp_a = false`, было `20 >= 20`) `20 - 20 + 5 = 5 SP`; B (`started_low_sp_b = true`, было `15 < 20`) `15 - 10 + 5 (base) + 3 (candle_focus) = 13 SP`!

---

## 6. Ситуативные веса ботов (`ProfileBotStrategy` и `GhostBotStrategy`)

### 6.1. `ProfileBotStrategy` (добавляются поля весов в `BotProfile`)
1. **`headbutt` (`headbutt_high_weight` / `headbutt_mid_weight` / `headbutt_base_weight`):**
   - Недоступна при `me.hp <= 8`.
   - Вес `0`, если `me.hp <= 16` и `opp.hp > 24 + rage_bonus` (бот не подставляется под самоубийство при низком HP, если не может добить!).
   - Высокий вес (`high`: Агрессор `65`, Провокатор `40`, Защитник `30`), если `opp.hp <= 24 + rage_bonus` (шанс добить!) ИЛИ (`me.stamina < strike_cost` и `me.hp >= 30` — неожиданный таран с пустым SP!).
   - Средний вес (`mid`: Агрессор `40`, Провокатор `25`, Защитник `20`), если в прошлом раунде соперник играл `strike`/`taunt`/`ale_gulp` (не сидит в глухом `guard`).
   - Базовый вес (`base`: `10` для всех, `0` в Раунде 1 для Защитника).
2. **`ancestral_roast` (`roast_high_weight` / `roast_mid_weight` / `roast_base_weight`):**
   - Раунд 1: `0` (не сливает 1 заряд до чтения соперника).
   - Высокий вес (`high`: Провокатор `65`, Агрессор `45`, Защитник `40`), если в прошлом раунде соперник играл `guard`, ИЛИ у соперника доступна `stone_stance`, ИЛИ `opp.stamina >= 20` и `opp.stamina <= 30` (идеальное окно выбить соперника из Удара сжиганием `15 SP`!).
   - Средний вес (`mid`: Провокатор `40`, Агрессор `30`, Защитник `25`), если `opp.hp <= 18 + rage_bonus` или `opp.stamina < strike_cost`.
   - Базовый вес (`base`: `15` для всех).

### 6.2. `GhostBotStrategy` (призрак друга)
- **`headbutt`:** `0`, если `me.hp <= 16` и `opp.hp > 24 + rage_bonus`; иначе `maxi(10, challenge.ability_pct)` (`+25`, если `me.stamina < strike_cost` и `me.hp >= 28`, либо `opp.hp <= 24 + rage_bonus`).
- **`ancestral_roast`:** `0` в Раунде 1; иначе `maxi(10, challenge.ability_pct)` (`+25`, если прошлым ходом соперник ставил `guard`, либо у соперника `20 <= opp.stamina <= 30`, либо у соперника доступна `stone_stance`).

---

## 7. Визуальные брифы 8 новых PNG для `art` (стиль A `DEC-001`, манекен `512×512`)

**Общие требования (`docs/art/pipeline.md`):** жирный 2D-картун (*Castle Crashers / Kingdom Rush*), равномерный чёрный контур `6–8 px`, плоский cel-shading, чистый PNG `RGBA` `512×512`, взгляд **вправо (`+X`)**, суставы `feet=(256,472)`, `waist=(256,376)`, `neck=(256,232)`, `shoulder=(216,268)`, перехлёст `18–32 px`, без теней на земле в `legs`, без длинных топоров в `front_arm`.

### 7.1. Новые Торсы (4 PNG: 2 `torso` + 2 `front_arm`)
1. **`torso_berserker` — Кабацкий буян** (палитра: грубый тёмно-бурый медвежий мех + обожжённая кожа + тёмная сталь цепей)
   - `assets/dwarves/parts/torso/torso_berserker_torso.png`: коренастый мощный торс в **рваной меховой безрукавке-шкуре** с перекрещенными кожаными ремнями и тяжёлым железным кольцом на поясе; на открытой части груди/плеча — синяя тавернская татуировка; воротник и зона переднего плеча `(216, 268)` закрыты чисто без передней руки.
   - `assets/dwarves/parts/torso/torso_berserker_front_arm.png`: мускулистая рука с куском мехового наплечника (центр на `(216, 268)`), предплечье и огромный сжатый кулак плотно **обмотаны толстой железной цепью и верёвкой** (импровизированный кастет-цепь), направленный вперёд-вправо (`+X`).
2. **`torso_skald` — Скальд-заводила** (палитра: королевский синий + яркое золото + тёмно-вишнёвый пояс)
   - `assets/dwarves/parts/torso/torso_skald_torso.png`: нарядный **сине-золотой камзол тавернского скальда** с расшитым золотом воротником, перевязью через грудь с маленькими медными колокольчиками и **свёрнутым пергаментным свитком частушек, заткнутым за пояс**. Без передней руки, бок камзола закрыт под `(216, 268)`.
   - `assets/dwarves/parts/torso/torso_skald_front_arm.png`: рука в пышном синем рукаве с золотой манжетой (центр плеча `(216, 268)`), кулак сжимает блестящий **изогнутый латунный питейный/боевой рог с резным раструбом**, направленный вперёд-вправо (`+X`, `x <= 496`).

### 7.2. Новые Головы (2 PNG)
3. **`head_miner` — Шахтёрская каска** (`assets/dwarves/parts/head/head_miner.png`, палитра: тёплая бронза/медь + ярко-жёлтый огонёк + угольно-чёрная борода)
   - Побитая медная **шахтёрская каска с приклёпанной оплывшей белой свечой и ярким жёлтым огоньком** в верхней зоне `y ∈ [16, 96]` (мгновенно узнаваемый силуэт!), прищуренные глаза, чуть перемазанный сажей крупный нос и густая чёрно-угольная борода с одной серебристой косичкой (`neck` overlap `30–65 px`).
4. **`head_crown` — Жестяная корона** (`assets/dwarves/parts/head/head_crown.png`, палитра: блестящая помятая латунь/жесть + рубиновая пуговица + золотисто-пшеничная борода)
   - Комично набекрень сидящая **кривая самодельная корона из жести/крышки от бочки** с неровными зубцами и одной огромной красной стекляшкой по центру (`y ∈ [16, 96]`), самодовольно задранный нос, хитрые полуприкрытые веки и пышная золотисто-рыжая «царская» борода с усами (`neck` overlap `30–65 px`).

### 7.3. Новые Ноги (2 PNG, строго без тени на земле!)
5. **`legs_spring_boots` — Пружинные сапоги** (`assets/dwarves/parts/legs/legs_spring_boots.png`, палитра: оливковые бриджи + тёмно-коричневая кожа + яркая сталь пружин)
   - Короткие плотные оливковые штаны-бриджи (перекрытие выше `waist.y = 376` на `20–30 px`) и смешные **инженерные сапоги на толстых блестящих стальных спиральных пружинах** под подошвами (нижний виток пружин ровно на `feet.y = 472`).
6. **`legs_kilt` — Клетчатый килт** (`assets/dwarves/parts/legs/legs_kilt.png`, палитра: красно-зелёная тартановая клетка + кремовые гетры + тёмно-коричневые башмаки)
   - Пышный **красно-зелёный клетчатый килт** с крупной латунной булавкой сбоку (перекрытие выше `waist.y = 376`), коренастые колени, кремовые шерстяные гетры и крепкие башмаки с пряжками (`feet.y = 472`).

---

## 8. Таблица 59 новых ключей RU + EN для `content/l10n/strings.csv`

Все плейсхолдеры (`%s`, `%d`) строго совпадают по типам и порядку в обеих колонках.

| Ключ | `ru` | `en` |
|---|---|---|
| `PART_HEAD_MINER_NAME` | Шахтёрская каска | Miner's Helmet |
| `PART_HEAD_MINER_DESC` | Быстрее переводит дух при низком SP | Recovers faster when low on SP |
| `PART_HEAD_CROWN_NAME` | Жестяная корона | Tin Crown |
| `PART_HEAD_CROWN_DESC` | Бьёт больнее в раундах Ярости | Hits harder during Rage rounds |
| `PART_TORSO_BERSERKER_NAME` | Кабацкий буян | Tavern Bruiser |
| `PART_TORSO_BERSERKER_DESC` | Бешеный таран за цену HP вместо SP | Reckless HP-fueled ramming brawler |
| `PART_TORSO_SKALD_NAME` | Скальд-заводила | Tavern Skald |
| `PART_TORSO_SKALD_DESC` | Рёвом рога пробивает Стойку и жжёт SP | War horn shatters Stance and burns SP |
| `PART_LEGS_SPRING_BOOTS_NAME` | Пружинные сапоги | Spring Boots |
| `PART_LEGS_SPRING_BOOTS_DESC` | Сокрушительный физ. выпад в 1-м раунде | Explosive physical burst on Round 1 |
| `PART_LEGS_KILT_NAME` | Клетчатый килт | Battle Kilt |
| `PART_LEGS_KILT_DESC` | Сильнее наказывает прерванный ход Ударом | Punishes interrupted moves harder |
| `ABILITY_HEADBUTT_NAME` | Удар головой | Headbutt |
| `ABILITY_HEADBUTT_SHORT` | Таран | Headbutt |
| `ABILITY_HEADBUTT_DESC` | 24 ур. за 8 HP, бьёт сквозь Удар | 24 dmg for 8 HP, beats Strike |
| `ABILITY_ANCESTRAL_ROAST_NAME` | Проклятие предков | Ancestral Roast |
| `ABILITY_ANCESTRAL_ROAST_SHORT` | Проклятие | Roast |
| `ABILITY_ANCESTRAL_ROAST_DESC` | 18 мент. и -15 SP, бьёт Стойку | 18 mnt & -15 SP, breaks Stance |
| `PASSIVE_CANDLE_FOCUS_NAME` | Свет свечи | Candle Focus |
| `PASSIVE_CANDLE_FOCUS_DESC` | +3 SP в конце раунда, начатого при < 20 SP | +3 SP after a round started below 20 SP |
| `PASSIVE_CANDLE_FOCUS_SHORT` | +3 SP при <20 | +3 SP low-SP |
| `PASSIVE_ROYAL_BOAST_NAME` | Царский гонор | Royal Boast |
| `PASSIVE_ROYAL_BOAST_DESC` | +2 к любому урону в раундах Ярости | +2 to all damage during Rage rounds |
| `PASSIVE_ROYAL_BOAST_SHORT` | +2 в Ярости | +2 in Rage |
| `PASSIVE_OPENING_LUNGE_NAME` | Первый выпад | First Lunge |
| `PASSIVE_OPENING_LUNGE_DESC` | +5 к физическому урону в 1-м раунде | +5 physical damage on Round 1 |
| `PASSIVE_OPENING_LUNGE_SHORT` | +5 физ. Р1 | +5 phys R1 |
| `PASSIVE_GRIT_GUARD_NAME` | Упрямый норов | Stubborn Grit |
| `PASSIVE_GRIT_GUARD_DESC` | +3 физ. урона, когда Удар прерывает ход врага | +3 phys. dmg when Strike interrupts foe |
| `PASSIVE_GRIT_GUARD_SHORT` | +3 прерыв. | +3 interrupt |
| `NAME_EPITHET_BRUISER` | Буян | the Bruiser |
| `NAME_EPITHET_CHAINFIST` | Цепной Кулак | Chainfist |
| `NAME_EPITHET_LOUDMOUTH` | Горлопан | Loudmouth |
| `NAME_EPITHET_HORNBLOWER` | Трубач | Hornblower |
| `NAME_EPITHET_DIGGER` | Рудокоп | Digger |
| `NAME_EPITHET_SOOTBEARD` | Копчёный | Sootbeard |
| `NAME_EPITHET_PRETENDER` | Самозванец | Pretender |
| `NAME_EPITHET_TAVERN_KING` | Король Кабака | Tavern King |
| `NAME_EPITHET_SPRINGHEEL` | Попрыгун | Springheel |
| `NAME_EPITHET_COILSPRING` | Пружина | Coilspring |
| `NAME_EPITHET_HIGHLANDER` | Горец | Highlander |
| `NAME_EPITHET_KILTED` | Килтоносец | Kilted |
| `UI_CALLOUT_HEADBUTT` | ТАРАН | HEADBUTT |
| `UI_CALLOUT_ANCESTRAL_ROAST` | ПРОКЛЯТИЕ | ROAST |
| `UI_DUEL_BTN_NO_HP` | Мало HP (нужно > %d HP) | Too low HP (needs > %d HP) |
| `UI_DUEL_POPUP_ROAST_PIERCE` | ПРОБИЛ! | SHATTER! |
| `UI_DUEL_NOTE_OPENING_LUNGE` | Первый выпад +%d | First Lunge +%d |
| `UI_DUEL_NOTE_GRIT_GUARD` | Упрямый норов +%d | Stubborn Grit +%d |
| `UI_DUEL_NOTE_ROYAL_BOAST` | Царский гонор +%d | Royal Boast +%d |
| `UI_DUEL_NOTE_CANDLE_FOCUS` | Свет свечи +%d SP | Candle Focus +%d SP |
| `UI_DUEL_LOG_HEADBUTT_OVERPOWER` | %s: Удар головой проломил атаку! | %s: Headbutt overpowered the strike! |
| `UI_DUEL_LOG_HEADBUTT_HIT` | %s: впечатал Удар головой! | %s: smashed with a Headbutt! |
| `UI_DUEL_LOG_HEADBUTT_CLASH` | Лоб в лоб — двойной Удар головой! | Double Headbutt collision! |
| `UI_DUEL_LOG_HEADBUTT_BLOCKED` | %s: блок и контратака против Удара головой! | %s: blocked & countered the Headbutt! |
| `UI_DUEL_LOG_ROAST_PIERCES_STONE` | %s: Проклятие предков пробило Стойку! | %s: Ancestral Roast shattered Stone Stance! |
| `UI_DUEL_LOG_ROAST_HIT` | %s: обрушил Проклятие предков (-15 SP)! | %s: unleashed Ancestral Roast (-15 SP)! |
| `UI_DUEL_LOG_ROAST_CLASH` | Громовая перебранка рогов! | Dueling war-horn roasts! |
| `UI_DUEL_LOG_ROAST_INTERRUPTED` | %s: прервал Проклятие предков! | %s: cut off Ancestral Roast! |
| `UI_DUEL_LOG_ALE_IGNORES_ROAST` | %s: эль заглушил Проклятие предков! | %s: ale shrugged off Ancestral Roast! |
