# Dwarfcraft

Дуэльный тактический roguelite на **Godot 4.8** (типизированный GDScript, 2D): два дварфа одновременно и скрытно выбирают действие (`Удар > Насмешка > Защита > Удар`), управляют HP/SP и активной способностью Торса, а карьера героя до 3 побед или 3 поражений передаёт 1 выбранную часть тела потомку.

Документы проекта:
- [docs/GDD.md](docs/GDD.md) — источник игровых требований и этапов разработки.
- [docs/DECISIONS.md](docs/DECISIONS.md) — журнал утверждённых решений (`DEC-001`–`DEC-007`).
- Архитектурные контракты: [Core Lab](docs/architecture/core-lab-contract.md), [Stage 2 Variation](docs/architecture/stage2-variation-contract.md), [Stage 3 Career](docs/architecture/stage3-career-contract.md), [Stage 4 PvE MVP](docs/architecture/stage4-pve-mvp-contract.md), [Localization ENG/RUS](docs/architecture/l10n-contract.md), [Stage 5A Ghost Duels](docs/architecture/stage5a-ghost-duels-contract.md), [Stage 5B 5×5×5 Compatibility](docs/architecture/stage5b-expansion-notes.md).

## Стек и настройки проекта

- **Движок:** Godot **4.8 stable**, обычная сборка (не .NET). Проверено на `4.8.stable.official.6b1d9928d`.
- **Язык:** чистый **типизированный GDScript** (`debug/gdscript/warnings/untyped_declaration = Error`, предупреждения на `unsafe_*` и `return_value_discarded`). Без сторонних аддонов и фреймворков.
- **Рендерер:** `gl_compatibility` (WebGL 2.0 / OpenGL ES 3.0) — единый рендерер для desktop, Web (HTML5) и Android (APK).
- **Экран и ввод:** базовый viewport **Portrait 9:16 (`720×1280`)**, `stretch/mode = "canvas_items"`, `stretch/aspect = "keep"` (центрированная вертикальная колонка 9:16 с тёмными боковыми полями `Color(0.06, 0.05, 0.07, 1)` на широких мониторах), `handheld/orientation = Portrait`, `emulate_mouse_from_touch = true`. Для удобства на десктопе задан размер окна `450×800` (9:16).
- **Звук:** процедурный 16-bit PCM синтезатор `AudioSfxManager` (`0 КБ` внешних аудиофайлов в `.pck`), разблокировка Web Autoplay по первому вводу, настройка в `user://settings.json`.

## Команды запуска и проверки

Все команды выполняются **из корня репозитория**. В `PATH` должна быть консольная сборка `godot` (путь к бинарнику в общие файлы репозитория не записывается).

```bash
# 1. Проверить версию движка (должна быть 4.8.stable.*)
godot --version

# 2. Импорт и валидация ресурсов (обязательно без ошибок перед коммитом)
godot --headless --path . --import

# 3. Проверка синтаксиса и типов отдельного скрипта
godot --headless --path . --check-only --script res://src/main.gd

# 4. Headless smoke-запуск главной сцены (1 итерация и выход)
godot --headless --path . --quit

# 5. Полный прогон юнит- и интеграционных тестов (exit 0 = PASS)
godot --headless --path . --script res://tests/run_tests.gd

# 6. Headless-симулятор баланса (27 сборок x 3 профиля ботов)
godot --headless --path . --script res://tools/simulate/run_simulation.gd

# 7. Открыть проект в редакторе или запустить игру
godot --path . --editor
godot --path .

# 8. Снять кадр сцены для визуальной проверки (кадры хранить только в sandbox/<роль>/)
godot --path . --write-movie sandbox/<роль>/shot.png --quit-after 30 res://src/main.tscn
```

## Web-экспорт и публикация (itch.io / GitHub Pages)

Пресет **`Web`** настроен в [export_presets.cfg](export_presets.cfg) как **однопоточный WebGL 2 билд без `COOP`/`COEP`-заголовков** (`variant/thread_support=false`, `gl_compatibility`, `exclude_filter` исключает `sandbox/*`, `docs/*`, `tests/*`, `tools/*`, `reports/*`).

### Шаг 1. Установить экспортные шаблоны Godot 4.8 (один раз на машине)
В редакторе Godot 4.8: **`Editor → Manage Export Templates… → Download and Install`** (шаблоны сохраняются в `%APPDATA%\Godot\export_templates\4.8.stable` на Windows / `~/.local/share/godot/export_templates/4.8.stable` на Linux).

### Шаг 2. Собрать релизный Web-билд из корня репозитория

```bash
mkdir -p exports/web
godot --headless --path . --export-release "Web" exports/web/index.html
```

*(В Windows PowerShell: `New-Item -ItemType Directory -Force exports/web; godot --headless --path . --export-release "Web" exports/web/index.html`. Каталог `exports/` в `.gitignore`.)*

### Шаг 3. Локально проверить в браузере

```bash
python -m http.server 8000 --directory exports/web
```

Откройте `http://localhost:8000` — так как `thread_support=false`, прокси с `Cross-Origin-Opener-Policy` / `Cross-Origin-Embedder-Policy` не требуется.

### Шаг 4. Публикация

#### Автодеплой на GitHub Pages (рекомендуемый способ — 3 шага)

В репозитории настроен workflow [`.github/workflows/deploy-web-pages.yml`](.github/workflows/deploy-web-pages.yml): при пуше в `main` (кроме `docs/**` и `sandbox/**`) или ручном запуске `workflow_dispatch` он скачивает официальный Godot 4.8 + Web-шаблоны, прогоняет `--import` и **весь набор тестов `tests/run_tests.gd`** (при падении тестов деплой блокируется), собирает однопоточный Web-билд без `COOP`/`COEP` и публикует его через `actions/deploy-pages` без секретов и токенов.

Как включить GitHub Pages в репозитории (один раз):
1. Откройте на GitHub **`Settings → Pages`** в репозитории `TonyZub/TheDwarfcraft`.
2. В разделе **Build and deployment → Source** выберите **`GitHub Actions`** (вместо `Deploy from a branch`).
3. Откройте вкладку **`Actions → Deploy Web Build to GitHub Pages → Run workflow`** (или запушьте коммит в `main`). Через ~1–2 минуты игра будет доступна по адресу **`https://tonyzub.github.io/TheDwarfcraft/`** — включая прямые ссылки на призраков друзей `https://tonyzub.github.io/TheDwarfcraft/?ghost=DC1-...`!

#### Публикация на itch.io (ручной архив)
- Упакуйте содержимое `exports/web/` (где `index.html` в корне архива) в `dwarfcraft-web.zip`, выберите тип проекта *HTML* и отметьте *This file will be played in the browser*. Включать *SharedArrayBuffer support* **не нужно**.

## Архитектурные и платформенные правила (Web / APK ready)

Слои проекта (`docs/GDD.md` §9.2–9.3):
- `src/domain/` — чистое боевое ядро (`combat/`), генерация (`generation/`), карьера и династия (`career/`), асинхронные призраки (`ghost/`: `GhostChallenge`, `GhostCodec` `DC1-`): только `RefCounted`/`Resource`, без `Node`, сцен, UI, файлового I/O и скрытого RNG.
- `src/ai/` — стратегии ботов (`RandomBotStrategy`, `ProfileBotStrategy`, `GhostBotStrategy`, детерминированный `RandomNumberGenerator` с явным `seed`, без доступа к скрытому ходу игрока).
- `src/persistence/` — `CareerSaveStore` (`user://career_save.json`) и `SettingsStore` (`user://settings.json` — звук + язык `auto/ru/en`).
- `src/network/` — транспортный шов `DuelTransport` / `LocalBotTransport` и платформенный хелпер `WebGhostLink` (`?ghost=`).
- `src/application/` — `DuelController` (FSM + пауза + транспорт), `AudioSfxManager` (процедурный PCM) и `L10n` (`TranslationServer` ENG/RUS).
- `src/presentation/` — экраны (`MainMenuScreen`, `BirthScreen`, `DuelScreen`, `RetirementScreen`, `HallOfAncestorsScreen`, `RulesOverlay`) и 4-слойный риг `DwarfView`.
- `src/main.tscn`, `src/main.gd` — корневая сцена-композитор и навигатор (включая изолированный режим `GHOST_DUEL`).
- `content/` — `.tres` ресурсы-конфиги (строго read-only во время боя) и локализация `content/l10n/strings.csv` → `.translation`.
- `tests/`, `tools/simulate/` — автоматические тесты и headless-симулятор.

Базовые ограничения для бесшовного экспорта в Web (HTML5) и Android (APK):
1. **Единый resolver:** вся боевая логика и проверка доступности действий живут в `CombatResolver` (`src/domain/combat/`); UI, контроллер, боты и симулятор только вызывают его.
2. **Без многопоточности:** не использовать `Thread` / `WorkerThreadPool`, чтобы работал однопоточный Web-экспорт без серверных заголовков `COOP`/`COEP`.
3. **Сохранения только в `user://`:** сохранять версионированный JSON сразу после значимых событий (старт династии, конец дуэли, подтверждение наследия, смена звука), немедленно закрывать `FileAccess` и не полагаться на `NOTIFICATION_WM_CLOSE_REQUEST`.
4. **Пути и ресурсы:** все файлы и папки в `res://` строго в нижнем `snake_case`; контент регистрируется явными ссылками или реестром `.tres`, а не сканированием каталогов через `DirAccess`.
5. **Ввод и звук:** верстать UI на `Control`-контейнерах и якорях, не прятать критичную информацию только в hover-тултипах, запускать аудио только после первого пользовательского ввода (autoplay-политика браузеров).
6. **Изоляция сети:** будущий PvP-транспорт (`src/network/`) держится отдельно от домена (в Web работают WebSocket/WebRTC, но не сырой UDP/ENet).
7. **Файлы Godot:** `.godot/` не коммитится; `*.uid` и `*.import` коммитятся вместе со своими файлами.
