# Dwarfcraft

Дуэльный тактический roguelite на **Godot 4.8** (типизированный GDScript, 2D): два дварфа одновременно и скрытно выбирают действие (`Удар > Насмешка > Защита > Удар`), управляют HP/SP, а карьера героя до 3 побед или 3 поражений формирует наследие следующего дварфа.

Документы проекта:
- [docs/GDD.md](docs/GDD.md) — источник игровых требований и этапов разработки.
- [docs/DECISIONS.md](docs/DECISIONS.md) — журнал утверждённых решений (`DEC-001`–`DEC-005`, ведёт `gdd`).
- [docs/architecture/core-lab-contract.md](docs/architecture/core-lab-contract.md) — технический контракт слоёв для Этапа 1 (Core Lab).

## Стек и настройки проекта

- **Движок:** Godot **4.8 stable**, обычная сборка (не .NET). Проверено на `4.8.stable.official.6b1d9928d`.
- **Язык:** чистый **типизированный GDScript** (`debug/gdscript/warnings/untyped_declaration = Error`, предупреждения на `unsafe_*` и `return_value_discarded`). Без сторонних аддонов и фреймворков.
- **Рендерер:** `gl_compatibility` (WebGL 2.0 / OpenGL ES 3.0) — единый рендерер для desktop, будущего Web (HTML5) и Android (APK).
- **Экран и ввод:** базовый viewport **Portrait 9:16 (`720×1280`)**, `stretch/mode = "canvas_items"`, `stretch/aspect = "expand"`, `handheld/orientation = Portrait`, `emulate_mouse_from_touch = true`. Для удобства на десктопе задан размер окна `450×800` (9:16).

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

# 5. Открыть проект в редакторе или запустить игру
godot --path . --editor
godot --path .

# 6. Снять кадр сцены для визуальной проверки (кадры хранить только в sandbox/<роль>/)
godot --path . --write-movie sandbox/<роль>/shot.png --quit-after 30 res://src/main.tscn
```

Команды Этапа 1 (будут активны после создания соответствующих entrypoint-скриптов):

```bash
# Юнит- и интеграционные тесты (создаст tester)
godot --headless --path . --script res://tests/run_tests.gd

# Headless-симулятор баланса (создаст gameplay)
godot --headless --path . --script res://tools/simulate/run_simulation.gd
```

## Архитектурные и платформенные правила (Web / APK ready)

Слои проекта (`docs/GDD.md` §9.2–9.3, создаются по мере появления потребителя):
- `src/domain/` — чистое боевое ядро, генерация, карьера (`RefCounted`/`Resource`, без `Node`, сцен, UI, таймеров и скрытого RNG).
- `src/ai/` — стратегии ботов (детерминированный `RandomNumberGenerator` с явным `seed`, без доступа к скрытому ходу игрока).
- `src/application/` — контроллеры и оркестрация (`DuelController`, конечный автомат дуэли).
- `src/presentation/` — экраны, HUD, `DwarfView`, анимации и ввод (только отображение событий `DuelController`, без расчёта правил боя).
- `src/main.tscn`, `src/main.gd` — корневая сцена-композитор и точка входа.
- `content/` — `.tres` ресурсы-конфиги (строго read-only во время боя).
- `tests/`, `tools/simulate/` — автоматические тесты и headless-симулятор.

Базовые ограничения для бесшовного экспорта в Web (HTML5) и Android (APK):
1. **Единый resolver:** вся боевая логика и проверка доступности действий живут в `CombatResolver` (`src/domain/combat/`); UI, контроллер, боты и симулятор только вызывают его.
2. **Без многопоточности:** не использовать `Thread` / `WorkerThreadPool`, чтобы работал однопоточный Web-экспорт без серверных заголовков `COOP`/`COEP`.
3. **Сохранения только в `user://`:** на этапе Career сохранять версионированный JSON сразу после значимых событий (конец дуэли/карьеры), немедленно закрывать `FileAccess` и не полагаться на `NOTIFICATION_WM_CLOSE_REQUEST`.
4. **Пути и ресурсы:** все файлы и папки в `res://` строго в нижнем `snake_case`; контент регистрируется явными ссылками или реестром `.tres`, а не сканированием каталогов через `DirAccess`.
5. **Ввод и звук:** верстать UI на `Control`-контейнерах и якорях, не прятать критичную информацию только в hover-тултипах (на тачскринах нет hover), запускать аудио только после первого пользовательского ввода (autoplay-политика браузеров).
6. **Изоляция сети:** будущий PvP-транспорт (`src/network/`) держится отдельно от домена (в Web работают WebSocket/WebRTC, но не сырой UDP/ENet).
7. **Файлы Godot:** `.godot/` не коммитится; `*.uid` и `*.import` коммитятся вместе со своими файлами.
