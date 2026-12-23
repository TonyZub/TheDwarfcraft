# Dwarfcraft — Арт-пайплайн и реестр ассетов (`DEC-001` / `DEC-002` / `DEC-004` / `DEC-006`)

**Версия:** `0.4-pve-mvp` (Этап 1 эталон `ref_dwarf` + Этап 2 модульный каталог `3×3×3` = 12 спрайтов + Этап 4 фон тавернской арены `720×1280`)  
**Владелец:** `art`  
**Связанные документы:** `docs/DECISIONS.md` (`DEC-001`, `DEC-002`, `DEC-004`, `DEC-006`), `docs/GDD.md` (§4.3, §13), `docs/gdd/stage2-parts-catalog.md`, `docs/inbox/art/dwarf-rig-spec.md`

---

## 1. Художественный стиль (Вариант A, `DEC-001`)

- **Направление:** выразительный жирный 2D-картун с плоским cel-shading и толстым чёрным контуром (ориентиры: *Castle Crashers*, *Kingdom Rush*).
- **Контур:** ровная тёмная обводка (`#141218`–`#18141C`), толщина **5–8 px** в исходнике `512×512` (на экране Portrait `720×1280` при масштабе `DwarfView` ~`0.60–0.70` даёт читаемые `3–5 px`).
- **Шейдинг:** плоский cel-shading (1 базовый тон + 1 чёткая жёсткая тень + минимальный жёсткий блик на металле). Запрещены мягкие градиенты, акварельная/painterly-текстура, шум и pixel art.
- **Фон генерации:** строго чистый однородный белый `#FFFFFF` без падающей тени на земле, без линии пола, без рамок и текста.

---

## 2. Единый холст-шаблон `512×512` и контракт рига (`DEC-002`)

Согласовано с `ui` (`docs/inbox/art/dwarf-rig-spec.md`), зафиксировано как единый источник правды в `tools/art/rig_spec.py` и визуализировано в `assets/dwarves/base_mannequin.png`.

### 2.1. Базовые параметры
- **Холст каждого слоя:** `512×512 px`, PNG `RGBA` с прозрачным фоном (координаты `0..512`, ось `+X` вправо, `+Y` вниз).
- **Ориентация:** базовый спрайт смотрит **вправо (`+X`)**. Правого бойца `DwarfView` зеркалит через `BodyRig.scale.x = -1` (отдельный `VFXRoot` не зеркалится).
- **Безопасный отступ от краёв холста:** `>= 4 px` со всех сторон (отсутствие обрезки).
- **Ориентиры зон габаритов (для `720×1280`):**
  - тело без вытянутого оружия: `x ∈ [140, 372]`;
  - зона оружия/щита в передней руке: `x ∈ [372, 504]`;
  - макушка стандартной головы: `y ≈ 96..112`, верхняя зона под шлемы/рога: `y ∈ [16, 96]`.

### 2.2. Утверждённые координаты суставов и слоёв

| Слой (`Z`) | Файл | Pivot-сустав | Координата на `512×512` | `Sprite2D.offset` (`centered = false`) | Локальная позиция узла в `DwarfView` |
|---:|---|---|---|---|---|
| `0` (`Legs`) | `legs.png` | `feet` | `(256, 472)` | `(-256, -472)` | `LegsPivot` в `(0, 0)` от `BodyRig` |
| `1` (`Torso`) | `torso.png` | `waist` | `(256, 376)` | `(-256, -376)` | `TorsoPivot` в `(0, -96)` от `BodyRig` |
| `2` (`Head`) | `head.png` | `neck` | `(256, 232)` | `(-256, -232)` | `HeadPivot` в `(0, -144)` от `TorsoPivot` |
| `3` (`FrontArm`) | `front_arm.png` | `shoulder` | `(216, 268)` | `(-216, -268)` | `FrontArmPivot` в `(-40, -108)` от `TorsoPivot` |

### 2.3. Обязательные требования стыковки (для поворотов `±30°` без щелей)
1. **`legs.png`:** без запечённой тени на земле (тень рисует отдельный узел `GroundShadow`). Верхняя кромка бёдер/штанов заходит выше `waist.y = 376` минимум на `18–30 px`.
2. **`torso.png`:** полностью прорисованный воротник (под бородой) и закрытая передняя сторона жилета/туники под передним плечом `(216, 268)` — **без** передней руки и наплечника. Дальняя (задняя) рука, если видна, рисуется в `torso.png`. Подол/пояс перекрывает `waist.y = 376` вниз на `18–22 px`.
3. **`head.png`:** полностью замкнутый контур шлема и бороды; борода/подбородок опускаются ниже `neck.y = 232` минимум на `20–70 px`, перекрывая воротник при запрокидывании в `taunt`.
4. **`front_arm.png`:** нейтральная поза вперёд-вправо (`+X`, в пределах `x <= 504`). Геометрический центр округлого плечевого наплечника совмещается точно с `shoulder = (216, 268)` для чистого вращения `FrontArmPivot` в диапазоне `-45°..+45°`.

---

## 3. Протокол генерации и постобработки (жёсткий лимит 24 МБ)

Чтобы никогда не переполнять лимит 24 МБ контекста сессии и генерации (`.claude/crew/roles/art.md`):

1. **Изолированные вызовы:** каждая генерация выполняется новым изолированным вызовом сабагента `image-generator` (Nano Banana) — прошлые треды и прошлые изображения никогда не переиспользуются.
2. **Максимум 1 компактный референс на вызов (`<= 512×512`, `<= 150 КБ`):**
   - Для генерации эталонного концепта дварфа передаётся только `sandbox/art/mannequin_guide.png` (~`6 КБ`).
   - Полученный сырой JPG (`1024×1024`) сжимается скриптом в компактный референс `sandbox/art/ref_concept_512.jpg` (`512×512`, ~`30 КБ`).
   - Далее запускаются **4 независимых параллельных вызова** `image-generator` (по одному на `legs`, `torso`, `head`, `front_arm`), каждый из которых получает только `ref_concept_512.jpg` (`30 КБ`).
3. **Инструментальная очистка и валидация (вместо открытия сырых рендеров):**
   - Очистка альфы, деконтаминация контура и посадка на холст `512×512`: `tools/art/clean_sprite.py`.
   - Автоматическая проверка размеров, веса под Web-бюджет (`<= 150 КБ/слой`, `<= 350 КБ/дварф`), пыли (`1<=a<=16`), полупрозрачности, белой бахромы, отступов и попиксельного перехлёста суставов: `tools/art/validate_sprites.py`.
   - Визуальная проверка глазами — **одним** компактным контакт-листом `tools/art/assemble_preview.py` (`1024×512` JPEG ~`100 КБ`, `MediaResolution: "low"/"medium"`), показывающим 4 слоя на шахматке + собранного дварфа с маркерами суставов + 3 стресс-позы (`Strike`, `Guard`, `Taunt` с поворотами до `±32°`).
4. **Чистка песочницы:** сырые файлы и превью удаляются из `sandbox/art/` до финального `godot --headless --path . --import` и коммита.

### Воспроизводимые команды CLI (из корня репозитория)

```powershell
# 1. Сборка шаблона-манекена и компактного силуэта-гайда
python tools/art/build_mannequin.py --output assets/dwarves/base_mannequin.png --clean-guide sandbox/art/mannequin_guide.png

# 2. Очистка сырого слоя и посадка на 512x512 (пример для ref_dwarf)
python tools/art/clean_sprite.py <raw_legs.jpg>      assets/dwarves/ref_dwarf/legs.png      --bg white --canvas 512 --anchor 256,472 --target-height 134 --align-x center --align-y bottom
python tools/art/clean_sprite.py <raw_torso.jpg>     assets/dwarves/ref_dwarf/torso.png     --bg white --canvas 512 --anchor 256,396 --target-height 188 --align-x center --align-y bottom
python tools/art/clean_sprite.py <raw_head.jpg>      assets/dwarves/ref_dwarf/head.png      --bg white --canvas 512 --anchor 260,302 --target-height 228 --align-x center --align-y bottom
python tools/art/clean_sprite.py <raw_front_arm.jpg> assets/dwarves/ref_dwarf/front_arm.png --bg white --canvas 512 --anchor 185,218 --target-width 258  --align-x left   --align-y top

# 3. Автоматическая валидация (манекен + ref_dwarf + все 12 частей и 27 комбинаций; выход 0 = PASS)
python tools/art/validate_sprites.py
python tools/art/validate_sprites.py --parts-dir assets/dwarves/parts

# 4. Сборка компактного контакт-листа для визуальной проверки (<=768px JPEG, ~50-100 КБ, временный файл в sandbox/art/)
python tools/art/assemble_preview.py --dwarf-dir assets/dwarves/ref_dwarf --output sandbox/art/ref_preview_sheet.jpg --tile-size 192 --quality 75
python tools/art/assemble_preview.py --stage2-combos assets/dwarves/parts --output sandbox/art/preview_combos.jpg --tile-size 192 --quality 75

# 5. Импорт ресурсов в Godot 4.8 (создаёт *.png.import)
godot --headless --path . --import
```

---

## 4. Реестр принятых ассетов, промптов и лицензий

Все перечисленные ассеты сгенерированы специально для проекта Dwarfcraft (оригинальные ассеты проекта, сторонних несвободных лицензий нет).

### 4.1. Метрики принятых файлов

| Файл | Инструмент | Размеры / формат | Вес | BBox (`x0,y0,x1,y1`) | Альфа (`semi` / `dust` / `fringe`) | Статус |
|---|---|---|---:|---|---|---|
| `assets/dwarves/base_mannequin.png` | Python / Pillow (`tools/art/build_mannequin.py`) | `512×512` PNG RGBA | `24.7 КБ` | полный холст (шаблон) | — | PASS |
| `assets/dwarves/ref_dwarf/legs.png` | Nano Banana (`image-generator`) + `clean_sprite.py` | `512×512` PNG RGBA | `28.3 КБ` | `(183, 338, 329, 471)` | `2.5%` / `0.00%` / `0.00%` | PASS |
| `assets/dwarves/ref_dwarf/torso.png` | Nano Banana (`image-generator`) + `clean_sprite.py` | `512×512` PNG RGBA | `50.9 КБ` | `(176, 208, 336, 395)` | `1.7%` / `0.00%` / `0.00%` | PASS |
| `assets/dwarves/ref_dwarf/head.png` | Nano Banana (`image-generator`) + `clean_sprite.py` | `512×512` PNG RGBA | `54.6 КБ` | `(177, 74, 342, 301)` | `2.4%` / `0.00%` / `0.00%` | PASS |
| `assets/dwarves/ref_dwarf/front_arm.png` | Nano Banana (`image-generator`) + `clean_sprite.py` | `512×512` PNG RGBA | `46.8 КБ` | `(185, 218, 442, 372)` | `4.1%` / `0.00%` / `0.00%` | PASS |

- **Суммарный вес эталонного дварфа `ref_dwarf` (4 слоя):** **`180.6 КБ`** (при бюджете `<= 350 КБ` под Web/APK `DEC-004`).
- **Попиксельный перехлёст суставов (под повороты `±30°`):**
  - `legs ∩ torso` (`waist`): **`5708 px`** (минимум `150 px`);
  - `torso ∩ head` (`neck`): **`5621 px`** (минимум `150 px`);
  - `torso ∩ front_arm` (`shoulder`): **`10695 px`** (минимум `150 px`).

### 4.2. Базовые промпты `ref_dwarf` (Nano Banana / `image-generator`)

- **Общий стилевой блок (используется во всех вызовах):**
  > `Bold 2D cartoon game sprite in the style of Castle Crashers / Kingdom Rush. Thick uniform dark-black ink outlines (~6-8px at 512px scale). Flat cel shading (1 base color + 1 clean hard shadow tone + minimal crisp highlight, NO soft gradients, NO painterly texture, NO photorealism, NO pixel art). Pure solid flat white background (#FFFFFF), NO ground shadow, NO floor line, NO text, NO borders, centered with generous white margin on all four sides (1:1 square).`
- **Эталонный концепт (`ref_concept`, референс: `mannequin_guide.png` `6 КБ`):**
  > `Facing right (+X), side three-quarter view matching the mannequin proportions: chunky stocky dwarf with big helmeted head, expressive determined eyes, big round nose, thick braided copper-red beard, sturdy barrel torso in dark forest-green tunic with riveted brown leather vest/belt and brass buckle, short thick legs in dark slate trousers and heavy steel-toed brown boots, front arm wearing a rounded iron shoulder pauldron and holding a chunky single-bit steel battle axe pointing forward-right.`
- **Слой `legs` (референс: `ref_concept_512.jpg` `30 КБ`):**
  > `ONLY the dwarf's lower body: rounded pelvis/hip top overlap (for seamless waist rotation behind the torso), short sturdy dark-slate trousers, and heavy brown leather boots with riveted steel toe caps and thick dark soles, facing right (+X). DO NOT draw the torso, belt, head, beard, arms, axe, or any ground shadow.`
- **Слой `torso` (референс: `ref_concept_512.jpg` `30 КБ`):**
  > `ONLY the dwarf's chunky barrel torso facing right (+X): dark forest-green tunic collar and upper chest (complete and filled in where the beard normally overlaps), riveted brown leather vest, and brown leather waist belt with rectangular brass buckle at the bottom. DO NOT draw the front arm, iron shoulder pauldron, axe, head, helmet, beard, legs, or boots. Complete the near side of the vest/tunic cleanly where the front arm attaches.`
- **Слой `head` (референс: `ref_concept_512.jpg` `30 КБ`):**
  > `ONLY the dwarf's head facing right (+X): riveted steel dome helmet with cheek guard, expressive furrowed brows and determined eyes, big round cartoon nose, thick copper-red mustache and full braided beard extending cleanly downward as an overlap piece over the neck. DO NOT draw torso, shoulders, arms, axe, or legs. Closed outer black outline around bottom of beard.`
- **Слой `front_arm` (референс: `ref_concept_512.jpg` `30 КБ`):**
  > `ONLY the dwarf's detached front arm holding the battle axe in neutral forward-right pose (+X): rounded riveted iron shoulder pauldron with clean closed contour at top-left pivot, short forest-green tunic sleeve, bent forearm with brown riveted leather bracer, clenched fist gripping wooden handle of chunky single-bit steel battle axe pointing forward-right (+X). DO NOT draw torso, chest, head, beard, or legs.`

---

## 5. Каталог модульных частей Этапа 2 (`0.3-variation`, `DEC-006`: тавернская рукопашка, 12 спрайтов)

Все 12 спрайтов сгенерированы изолированными вызовами Nano Banana (`image-generator`) по 1–2 за шаг с компактным стилевым референсом от соответствующего слоя `ref_dwarf` (`7–13 КБ` JPEG), очищены через `tools/art/clean_sprite.py`, проверены глазами на компактных JPEG-превью (`576×384`, `49–58 КБ`, суммарно `< 0.3 МБ` медиа-бюджета сессии) и провалидированы скриптом `tools/art/validate_sprites.py --parts-dir assets/dwarves/parts` + `godot --headless --path . --import`.

**Лицензия:** оригинальные ассеты проекта Dwarfcraft, сгенерированные специально для репозитория (`Nano Banana` / `image-generator` + постобработка `tools/art/clean_sprite.py`). Сторонних несвободных ресурсов нет.

### 5.1. Метрики принятых файлов (`assets/dwarves/parts/`)

| Файл (`512×512` PNG RGBA) | Слот / `part_id` | Вес | BBox (`x0,y0,x1,y1`) | Альфа (`semi` / `dust` / `fringe`) | Посадка (`clean_sprite.py`) | Статус |
|---|---|---:|---|---|---|---|
| `assets/dwarves/parts/head/head_bucket.png` | `head_bucket` | `68.1 КБ` | `(177, 68, 343, 299)` | `2.5%` / `0.00%` / `0.00%` | `--anchor 260,300 --target-height 232 --align-x center --align-y bottom --strip-white-holes` | PASS |
| `assets/dwarves/parts/head/head_bard.png` | `head_bard` | `83.3 КБ` | `(149, 44, 366, 299)` | `3.1%` / `0.00%` / `0.00%` | `--anchor 258,300 --target-height 256 --align-x center --align-y bottom` | PASS |
| `assets/dwarves/parts/head/head_horned.png` | `head_horned` | `62.3 КБ` | `(180, 53, 344, 304)` | `3.5%` / `0.00%` / `0.00%` | `--anchor 262,305 --target-height 252 --align-x center --align-y bottom` | PASS |
| `assets/dwarves/parts/torso/torso_blacksmith_torso.png` | `torso_blacksmith` | `49.7 КБ` | `(185, 208, 326, 395)` | `2.4%` / `0.00%` / `0.00%` | `--anchor 256,396 --target-height 188 --align-x center --align-y bottom` | PASS |
| `assets/dwarves/parts/torso/torso_blacksmith_front_arm.png` | `torso_blacksmith` | `44.2 КБ` | `(185, 222, 414, 352)` | `3.4%` / `0.00%` / `0.00%` | `--anchor 185,222 --target-width 230 --align-x left --align-y top` | PASS |
| `assets/dwarves/parts/torso/torso_brewer_torso.png` | `torso_brewer` | `59.8 КБ` | `(178, 208, 334, 395)` | `2.2%` / `0.00%` / `0.00%` | `--anchor 256,396 --target-height 188 --align-x center --align-y bottom` | PASS |
| `assets/dwarves/parts/torso/torso_brewer_front_arm.png` | `torso_brewer` | `45.7 КБ` | `(185, 222, 419, 348)` | `3.9%` / `0.00%` / `0.00%` | `--anchor 185,222 --target-width 235 --align-x left --align-y top --strip-white-holes` | PASS |
| `assets/dwarves/parts/torso/torso_bouncer_torso.png` | `torso_bouncer` | `64.1 КБ` | `(168, 208, 343, 395)` | `1.7%` / `0.00%` / `0.00%` | `--anchor 256,396 --target-height 188 --align-x center --align-y bottom` | PASS |
| `assets/dwarves/parts/torso/torso_bouncer_front_arm.png` | `torso_bouncer` | `57.8 КБ` | `(185, 220, 422, 374)` | `2.8%` / `0.00%` / `0.00%` | `--anchor 185,220 --target-width 238 --align-x left --align-y top` | PASS |
| `assets/dwarves/parts/legs/legs_iron_boots.png` | `legs_iron_boots` | `30.4 КБ` | `(178, 338, 333, 471)` | `4.3%` / `0.00%` / `0.00%` | `--anchor 256,472 --target-height 134 --align-x center --align-y bottom` | PASS |
| `assets/dwarves/parts/legs/legs_slippers.png` | `legs_slippers` | `40.2 КБ` | `(180, 338, 332, 471)` | `3.1%` / `0.00%` / `0.00%` | `--anchor 256,472 --target-height 134 --align-x center --align-y bottom --strip-white-holes` | PASS |
| `assets/dwarves/parts/legs/legs_pegleg.png` | `legs_pegleg` | `28.0 КБ` | `(187, 338, 324, 471)` | `3.6%` / `0.00%` / `0.00%` | `--anchor 256,472 --target-height 134 --align-x center --align-y bottom` | PASS |

- **Суммарный вес каталога (12 спрайтов):** **`633.7 КБ`** (все `*.png.import` сгенерированы `godot --headless --path . --import`, exit 0).
- **Проверка всех `27/27` комбинаций (`3×3×3`):**
  - максимальный вес собранного дварфа: **`245.5 КБ`** (при бюджете `<= 350 КБ/дварф`);
  - минимальный попиксельный перехлёст суставов среди всех 27 сборок: `waist = 4732 px`, `neck = 5126 px`, `shoulder = 9224 px` (требуется `>= 150 px`).
  - внутренние замкнутые `#FFFFFF` полости (под дужкой ведра `head_bucket`, внутри ручки кружки `torso_brewer_front_arm`, между ногами/ушками `legs_slippers` и между ногами `ref_dwarf/legs`) вычищены (`clean_sprite.py --strip-white-holes` / `--hole-seed`) и проверяются автоматически в `validate_sprites.py`.
  - жёсткий defringe (`clean_sprite.py --defringe-only` / `hard_defringe_ink`) перекрашивает RGB всех граничных полупрозрачных пикселей в цвет тёмного ink-контура `#161218` и зачищает отбеленный 1-px ободок; в `validate_sprites.py` закреплён строгий порог **`fringe = 0.00%`** (`MAX_BRIGHT_FRINGE_RATIO = 0.0` в `rig_spec.py`).

### 5.2. Резюме промптов каталога Этапа 2 (поверх общего стилевого блока §4.2)

- **Головы (`head`, референс стиля: `ref_head_style.jpg` `13 КБ`):**
  - `head_bucket`: помятое деревянное ведро вверх дном с клёпаными железными обручами и откинутой проволочной дужкой, грубая прорезь с прищуренными глазами, нос-картошка, лохматая тёмно-русая борода с замкнутым нижним контуром.
  - `head_bard`: лихая бордово-фиолетовая бардовская шляпа набекрень с высоким изогнутым кремовым пером, широкая хитрая ухмылка, закрученные рыжие усы и окладистая золотисто-рыжая борода с двумя золотыми колечками.
  - `head_horned`: побитый тёмный железный шлем с двумя изогнутыми костяными рогами (один кончик комично надломлен), насупленные брови, большой красный нос и огненно-рыжая борода с двумя перевязанными косицами.
- **Торсы (`torso`, референс стиля: `ref_torso_style.jpg` `11 КБ`, строго без передней руки):**
  - `torso_blacksmith_torso`: тёмно-угольная холщовая рубаха с закрытым воротником, кожаный кузнечный фартук с медными заклёпками, широкий кожаный пояс с небольшим метательным топориком, заткнутым сбоку за ремень.
  - `torso_brewer_torso`: кремовая шнурованная рубаха, изумрудно-зелёный жилет на латунных пуговицах, кожаный ремень с маленьким деревянным краником и фляжкой.
  - `torso_bouncer_torso`: распиленная дубовая пивная бочка-кираса с клёпаными стальными обручами, кожаными подтяжками через плечи и широким бордовым кушаком по нижнему краю.
- **Передние руки (`front_arm`, `DEC-006` тавернская рукопашка БЕЗ длинных топоров, референс позы/стиля: `ref_front_arm_style.jpg` `11 КБ`):**
  - `torso_blacksmith_front_arm`: округлый железный наплечник с медными заклёпками, короткий угольный рукав, массивная кованая железная перчатка-кастет с заклёпками, сжатая в огромный кулак (`+X`).
  - `torso_brewer_front_arm`: кремовый закатанный рукав с кожаной накладкой на плече, крепкое предплечье, большая дубовая кружка эля с железными обручами и пышной белой пеной (`+X`).
  - `torso_bouncer_front_arm`: дубово-кожаный наплечник, наруч с бордовой отделкой, круглая толстая крышка от дубовой бочки с железным ободом и скобой как импровизированный баклэр (`+X`).
- **Ноги (`legs`, референс стиля: `ref_legs_style.jpg` `7 КБ`, строго без тени на земле):**
  - `legs_iron_boots`: тёмно-синие плотные штаны, массивные кованые стальные сапоги-латы с клёпаными носками и толстыми подошвами.
  - `legs_slippers`: красно-белые полосатые шерстяные панталоны и пушистые кремово-белые тавернские тапки-зайцы с ушками на мягкой подошве.
  - `legs_pegleg`: потрёпанные оливково-коричневые штаны с заплаткой, дальняя нога в кожаном сапоге, передняя — резная деревянная нога-протез с железным обручем и плоской пяткой на уровне `feet.y = 472`.

---

## 6. Фоны арен (`assets/arenas/`, Этап 4 `PvE MVP`)

### 6.1. Метрики принятых фонов

| Файл | Инструмент | Размеры / формат | Вес | Зоны композиции (`720×1280`) | Статус |
|---|---|---|---:|---|---|
| `assets/arenas/tavern_arena.png` | Nano Banana (`image-generator`) + Pillow (`ImageOps.fit`, RGB step=8, `PSNR=40.74 dB`) | `720×1280` PNG RGB (без альфы) | `446.2 КБ` | `y=0..320` тёмный потолок под TopHUD; `y=320..740` спокойная каменная стена с бочками/фонарями по краям; `y=740` ровная линия плинтуса; `y=740..960` чистый деревянный ринг под дварфов; `y=960..1280` тёплая тень пола под 4 кнопками | PASS |

- **Лицензия:** оригинальный ассет проекта Dwarfcraft, сгенерированный специально для репозитория (`Nano Banana` / `image-generator` + постобработка Python/Pillow). Сторонних несвободных ресурсов нет.
- **Промпт (`tavern_arena`, референс стиля: `style_ref_barrel.jpg` `11 КБ`):**
  > `Vertical portrait 9:16 2D cartoon medieval dwarven tavern brawl arena background in Castle Crashers / Kingdom Rush style (clean dark-ink outlines, flat cel shading, warm oak wood and riveted iron palette). STRICTLY NO characters, dwarves, people, creatures, text, or UI. Top 25%: deeply shadowed timber ceiling rafters under HUD; Middle wall (25%–58%): calm warm muted stone masonry & oak wainscoting with iron-hooped ale barrels, wall sconces, and mug shelves pushed to left/right edges so foreground fighters pop; straight horizontal floor line at ~58%; Lower-middle ring (58%–78%): wide clean unobstructed warm-lit oak plank floor; Bottom 22%: smooth dark-brown vignette shadow under action buttons.`
- **Визуальная проверка:** проведена на компактном JPEG-превью `720×640` (`66.6 КБ`) с направляющими и реалистичным мокапом `DuelScreen` (TopHUD, 4 кнопки и два собранных дварфа из `assets/dwarves/parts/` на `y=865` с `GroundShadow`); `godot --headless --path . --import` — exit 0 (`assets/arenas/tavern_arena.png.import`).

---

## 7. Заметки для дальнейшего масштабирования (Этап 4+)

- Для новых частей (`head`, `torso`+`front_arm`, `legs`) и арен передавать максимум 1 компактный референс (`<= 150 КБ`) в изолированный вызов `image-generator` (1–2 спрайта за шаг), проверять метрики через `tools/art/validate_sprites.py`, а визуальный осмотр делать только через компактные JPEG-превью (`<= 768 px`, `quality=75`, ~`50–100 КБ`).
- При приближении к страховочному лимиту хука (`16 МБ` накопленных превью за множество задач) фиксировать прогресс в `docs/art/` и issue и запрашивать `crew restart art --new` у `manager`.
