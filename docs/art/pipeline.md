# Dwarfcraft — Арт-пайплайн и реестр ассетов (`DEC-001` / `DEC-002` / `DEC-004`)

**Версия:** `0.1-core-lab-rnd` (Этап 1 — R&D пайплайна и 1 эталонный дварф)  
**Владелец:** `art`  
**Связанные документы:** `docs/DECISIONS.md` (`DEC-001`, `DEC-002`, `DEC-004`), `docs/GDD.md` (§4.3, §13), `docs/inbox/art/dwarf-rig-spec.md`

> **Ограничение этапов (GDD §13, `DEC-001`):** на Этапе 1 (Core Lab) ведётся только R&D пайплайна, единого шаблона-манекена и 1 эталонного дварфа (`ref_dwarf`). Массовая генерация модульного каталога (`3×3×3` и далее) и арен запускается **только после go/no-go Core Lab**.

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

# 3. Автоматическая валидация (выход 0 = PASS)
python tools/art/validate_sprites.py --mannequin assets/dwarves/base_mannequin.png --dwarf-dir assets/dwarves/ref_dwarf

# 4. Сборка контакт-листа для визуальной проверки (временный файл в sandbox/art/)
python tools/art/assemble_preview.py --dwarf-dir assets/dwarves/ref_dwarf --output sandbox/art/ref_preview_sheet.jpg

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
| `assets/dwarves/ref_dwarf/legs.png` | Nano Banana (`image-generator`) + `clean_sprite.py` | `512×512` PNG RGBA | `29.4 КБ` | `(183, 338, 329, 471)` | `2.2%` / `0.00%` / `0.00%` | PASS |
| `assets/dwarves/ref_dwarf/torso.png` | Nano Banana (`image-generator`) + `clean_sprite.py` | `512×512` PNG RGBA | `51.7 КБ` | `(176, 208, 336, 395)` | `1.7%` / `0.00%` / `0.68%` | PASS |
| `assets/dwarves/ref_dwarf/head.png` | Nano Banana (`image-generator`) + `clean_sprite.py` | `512×512` PNG RGBA | `55.5 КБ` | `(177, 74, 342, 301)` | `2.4%` / `0.00%` / `0.00%` | PASS |
| `assets/dwarves/ref_dwarf/front_arm.png` | Nano Banana (`image-generator`) + `clean_sprite.py` | `512×512` PNG RGBA | `48.2 КБ` | `(185, 218, 442, 372)` | `4.1%` / `0.00%` / `0.00%` | PASS |

- **Суммарный вес эталонного дварфа `ref_dwarf` (4 слоя):** **`184.8 КБ`** (при бюджете `<= 350 КБ` под Web/APK `DEC-004`).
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

## 5. Заметки для масштабирования после go/no-go Core Lab (Этап 2 / Этап 4)

- Для набора `3×3×3` частей (`head`, `torso`+`front_arm`, `legs`) в каждый изолированный вызов передаётся **1 компактный эталон стиля** (`<= 150 КБ`) + текстовое описание новой части.
- Для единообразия обводки и масштаба все новые части прогоняются через `tools/art/clean_sprite.py` и проверяются `tools/art/validate_sprites.py --dwarf-dir <dir>` перед импортом в Godot.
- После серии из 5–8 визуальных проверок рекомендуется начинать новую сессию (`crew art --new`) для удержания контекста с большим запасом ниже лимита 24 МБ.
