# План задачи #43 — Этап 5A: UX дуэлей с призраками друзей (RU/EN)

**Контракт:** `docs/architecture/stage5a-ghost-duels-contract.md` (§5–§6)  
**Зона:** `src/presentation/screens/main_menu_screen.*`, `retirement_screen.*`, `hall_of_ancestors_screen.*`, `duel_screen.*`

## 1. `MainMenuScreen`
- Добавить `%GhostDuelButton` (`UI_GHOST_MENU_BTN`) под `%HallButton`.
- Добавить модальный оверлей `%GhostChallengeOverlay` + `%GhostChallengeCard`:
  - `%GhostDialogTitleLabel`, `%GhostDialogHintLabel`, `%GhostCodeInput`, `%PasteGhostButton`, `%GhostErrorLabel`.
  - `%GhostPreviewCard`: `%GhostPreviewStage` + `%GhostPreviewDwarfView` (`DwarfView`), `%GhostPreviewNameLabel`, `%GhostPreviewMetaLabel`, `%GhostPreviewHabitsLabel`, `%GhostPreviewPartsLabel`.
  - `%StartGhostDuelButton` (`Enter` при валидном превью), `%CloseGhostOverlayButton` (`Esc`).
- Методы `set_ghost_catalog(catalog, config)`, `open_ghost_dialog(prefill_input, preview_challenge, error_code)`, `close_ghost_dialog()`, сигнал `ghost_duel_requested(challenge: GhostChallenge)`.
- Мгновенная валидация через `GhostCodec.decode(...)` при вводе/вставке, локализация всех `GHOST_ERR_*` и превью при смене языка.

## 2. `RetirementScreen` и `HallOfAncestorsScreen`
- `RetirementScreen`: кнопка `%ChallengeFriendButton` (`UI_GHOST_BTN_CHALLENGE`), сигнал `share_ghost_requested`, плавающий тост `%CopyToastLabel` (`UI_GHOST_COPIED_TOAST`) с методом `show_copy_toast()`.
- `HallOfAncestorsScreen`: кнопка `%ChallengeAncestorButton` (`UI_GHOST_BTN_CHALLENGE`) внутри карточки выбранного предка, сигнал `share_ancestor_ghost_requested(record: AncestorRecord)`, плавающий тост `%CopyToastLabel` + `show_copy_toast()`.

## 3. `DuelScreen`
- Метод `set_ghost_context(challenge: GhostChallenge)`.
- В режиме призрака: честное имя `UI_GHOST_OPPONENT_NAME`, бейдж `UI_GHOST_OPPONENT_BADGE`, скрыт `%CareerBadgePanel`, видна `%MenuButton`; на `%FinishOverlay` отображаются `%GhostFinishNoteLabel` (`UI_GHOST_FINISH_NOTE`), `%RematchButton` (`UI_GHOST_BTN_REMATCH`), `%FinishMenuButton` (`UI_GHOST_BTN_BACK_MENU`, эмитит `menu_requested`).

## 4. Верификация
- `godot --headless --path . --import` — exit 0.
- `godot --headless --path . --check-only --script` по всем 4 скриптам — exit 0.
- `godot --headless --path . --script res://tests/run_tests.gd` — 136+ PASS, exit 0.
- Визуальные кадры `sandbox/ui/stage5a_ghost_dialog_shot.png` и `sandbox/ui/stage5a_ghost_duel_shot.png` (проверка вёрстки `720×1280` в RU и EN).
