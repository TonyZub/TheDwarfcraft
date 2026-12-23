extends TestCase
## Сквозные интеграционные тесты Этапа 5A (Асинхронные дуэли с призраками друзей, v0.6-ghost-pvp):
## кодирование DC1-... (32 символа) из RetirementScreen и HallOfAncestorsScreen,
## вставка кода и ссылки ?ghost= в %GhostChallengeOverlay на MainMenuScreen,
## автооткрытие превью при старте с WebGhostLink.test_url_override (без создания career_save.json),
## локализованные ошибки при битом коде, полный бой с призраком + реванш + возврат в меню,
## гарантия байт-в-байт неизменности career_save.json и проверка RU/EN без сырых ключей.
## Контракт: docs/architecture/stage5a-ghost-duels-contract.md (§5–§7).

const MAIN_SCENE_PATH: String = "res://src/main.tscn"
const TEST_CAREER_SAVE_PATH: String = "user://test_stage5a_ghost_career.json"
const TEST_SETTINGS_SAVE_PATH: String = "user://test_stage5a_ghost_settings.json"

const RAW_KEY_PREFIXES: Array[String] = [
	"UI_",
	"PART_",
	"ABILITY_",
	"PASSIVE_",
	"BOT_",
	"TITLE_",
	"EPITAPH_",
	"RECOMMEND_",
	"REASON_",
	"NAME_FIRST_",
	"NAME_EPITHET_",
	"GHOST_",
]


func before_each() -> void:
	CareerSaveStore.test_save_path_override = TEST_CAREER_SAVE_PATH
	SettingsStore.test_settings_path_override = TEST_SETTINGS_SAVE_PATH
	WebGhostLink.test_url_override = ""
	L10n.test_system_locale_override = "ru"
	var _loc: String = L10n.set_locale(L10n.LOCALE_AUTO)
	_cleanup_isolated_files()


func after_each() -> void:
	_cleanup_isolated_files()
	WebGhostLink.test_url_override = ""
	L10n.test_system_locale_override = "ru"
	var _loc: String = L10n.set_locale(L10n.LOCALE_AUTO)


func _cleanup_isolated_files() -> void:
	var career_store: CareerSaveStore = CareerSaveStore.new(TEST_CAREER_SAVE_PATH)
	var _e1: Error = career_store.delete_save()
	var _e2: Error = career_store.delete_corrupt_backup()
	var settings_store: SettingsStore = SettingsStore.new(TEST_SETTINGS_SAVE_PATH)
	var _e3: Error = settings_store.delete_settings()


func _mount_auto_main() -> Main:
	var loaded: Resource = ResourceLoader.load(MAIN_SCENE_PATH)
	assert_true(loaded is PackedScene, "Main scene must load as PackedScene")
	if not (loaded is PackedScene):
		return null
	var packed: PackedScene = loaded as PackedScene
	var instance: Node = packed.instantiate()
	assert_true(instance is Main, "Main scene root must be Main")
	if not (instance is Main):
		if instance != null:
			instance.free()
		return null
	var main_node: Main = instance as Main
	add_child_auto_free(main_node)
	return main_node


func _btn(root: Node, unique_name: String) -> Button:
	var node: Node = root.get_node_or_null(unique_name)
	assert_true(node is Button, "Expected Button %s under %s" % [unique_name, root.name])
	return node as Button if node is Button else null


func _lbl(root: Node, unique_name: String) -> Label:
	var node: Node = root.get_node_or_null(unique_name)
	assert_true(node is Label, "Expected Label %s under %s" % [unique_name, root.name])
	return node as Label if node is Label else null


func _ctrl(root: Node, unique_name: String) -> Control:
	var node: Node = root.get_node_or_null(unique_name)
	assert_true(node is Control, "Expected Control %s under %s" % [unique_name, root.name])
	return node as Control if node is Control else null


func _contains_raw_key(text: String) -> bool:
	for prefix: String in RAW_KEY_PREFIXES:
		if text.contains(prefix):
			return true
	return false


func _assert_no_raw_keys_in_tree(root: Node, screen_label: String) -> void:
	if root == null or root.is_queued_for_deletion():
		return
	if root is Label:
		var lbl: Label = root as Label
		if not lbl.text.is_empty():
			assert_false(
				_contains_raw_key(lbl.text),
				"%s Label '%s' contains raw l10n key: '%s'" % [screen_label, lbl.name, lbl.text]
			)
	elif root is Button:
		var btn: Button = root as Button
		if not btn.text.is_empty():
			assert_false(
				_contains_raw_key(btn.text),
				"%s Button '%s' contains raw l10n key: '%s'" % [screen_label, btn.name, btn.text]
			)
	elif root is LineEdit:
		var edit: LineEdit = root as LineEdit
		if not edit.placeholder_text.is_empty():
			assert_false(
				_contains_raw_key(edit.placeholder_text),
				"%s LineEdit '%s' placeholder contains raw l10n key: '%s'" % [screen_label, edit.name, edit.placeholder_text]
			)
	for child: Node in root.get_children():
		_assert_no_raw_keys_in_tree(child, screen_label)


func _assert_dwarf_sprites_loaded(dwarf: DwarfView, label: String) -> void:
	assert_not_null(dwarf, "DwarfView must exist: %s" % label)
	if dwarf == null:
		return
	for slot_name: StringName in [&"legs", &"torso", &"head", &"front_arm"]:
		assert_true(
			dwarf.has_loaded_sprite_for_slot(slot_name),
			"%s must load sprite for slot %s" % [label, String(slot_name)]
		)


func _make_sample_challenge() -> GhostChallenge:
	var ch: GhostChallenge = GhostChallenge.new()
	ch.head_part_id = &"head_horned"
	ch.torso_part_id = &"torso_blacksmith"
	ch.legs_part_id = &"legs_iron_boots"
	ch.generation = 4
	ch.wins = 3
	ch.losses = 1
	ch.draws = 0
	ch.outcome = GhostChallenge.OUTCOME_CHAMPION
	ch.title_id = &"title_champion_torso"
	ch.display_name = "Торвальд Костолом"
	ch.strike_pct = 55
	ch.guard_pct = 25
	ch.taunt_pct = 20
	ch.ability_pct = 40
	ch.block_skill_pct = 65
	ch.taunt_skill_pct = 35
	return ch


func _corrupt_code_last_char(code: String) -> String:
	if code.length() <= 4:
		return "DC1-BROKEN"
	var last_ch: String = code.substr(code.length() - 1, 1)
	var replacement: String = "A" if last_ch != "A" else "B"
	return code.substr(0, code.length() - 1) + replacement


func _play_single_duel(main_node: Main, duel_screen: DuelScreen, force_pass_loss: bool = false) -> void:
	var controller: DuelController = main_node.get_duel_controller()
	var config: BalanceConfig = main_node.get_balance_config()
	var strike_btn: Button = _btn(duel_screen, "%StrikeButton")
	var guard_btn: Button = _btn(duel_screen, "%GuardButton")
	var taunt_btn: Button = _btn(duel_screen, "%TauntButton")
	var ability_btn: Button = _btn(duel_screen, "%AbilityButton")

	var pres_step: float = config.presentation_timeout_sec + 0.05
	var sel_timeout: float = config.selection_duration_sec + 0.05
	var iters: int = 0
	var max_iters: int = config.max_rounds + 2
	while controller.get_phase() != DuelController.Phase.FINISHED and iters < max_iters:
		assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
		if force_pass_loss:
			controller.step_time(sel_timeout)
		elif ability_btn.visible and not ability_btn.disabled:
			ability_btn.pressed.emit()
		elif not strike_btn.disabled:
			strike_btn.pressed.emit()
		elif not taunt_btn.disabled:
			taunt_btn.pressed.emit()
		else:
			guard_btn.pressed.emit()
		assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)
		controller.step_time(pres_step)
		iters += 1
	assert_eq(controller.get_phase(), DuelController.Phase.FINISHED)


func _finish_career_via_ui(main_node: Main, duel_screen: DuelScreen) -> CareerState:
	var rematch_btn: Button = _btn(duel_screen, "%RematchButton")
	var safety: int = 0
	while safety < 15:
		safety += 1
		_play_single_duel(main_node, duel_screen, true)
		var career_now: CareerState = main_node.get_active_career()
		if career_now.is_finished():
			return career_now
		rematch_btn.pressed.emit()
	fail("Career did not finish within 15 duels")
	return main_node.get_active_career()


func test_encode_from_retirement_and_hall_produces_valid_32_char_dc1_codes() -> void:
	var main_node: Main = _mount_auto_main()
	if main_node == null:
		return

	var menu: MainMenuScreen = main_node.get_node_or_null("MainMenuScreen") as MainMenuScreen
	var birth: BirthScreen = main_node.get_node_or_null("BirthScreen") as BirthScreen
	var duel: DuelScreen = main_node.get_node_or_null("DuelScreen") as DuelScreen
	var ret: RetirementScreen = main_node.get_node_or_null("RetirementScreen") as RetirementScreen
	var hall: HallOfAncestorsScreen = main_node.get_node_or_null("HallOfAncestorsScreen") as HallOfAncestorsScreen
	if menu == null or birth == null or duel == null or ret == null or hall == null:
		return

	_btn(menu, "%ContinueButton").pressed.emit()
	var gen1_profile: DwarfProfile = main_node.get_active_career().profile
	_btn(birth, "%EnterTavernButton").pressed.emit()
	var gen1_finished: CareerState = _finish_career_via_ui(main_node, duel)
	_btn(duel, "%RetirementButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.RETIREMENT)

	# 1. Кодирование героя на экране Пенсии (кнопка «Бросить вызов другу»).
	var ret_share_emits: Array[int] = [0]
	var err_ret_sig: Error = ret.share_ghost_requested.connect(func() -> void:
		ret_share_emits[0] += 1
	)
	assert_eq(err_ret_sig, OK)

	_btn(ret, "%ChallengeFriendButton").pressed.emit()
	assert_eq(ret_share_emits[0], 1, "RetirementScreen must emit share_ghost_requested")
	assert_true(_lbl(ret, "%CopyToastLabel").visible, "RetirementScreen must show copy toast after sharing")

	var ret_code: String = main_node.build_ghost_code_for_active_career()
	assert_true(ret_code.begins_with(GhostCodec.CODE_PREFIX), "Ghost code must start with DC1-")
	assert_eq(ret_code.length(), 32, "Canonical dwarf ghost code must be exactly 32 chars")

	var decoded_ret: GhostCodec.DecodeResult = main_node.parse_ghost_challenge(ret_code)
	assert_true(decoded_ret.ok, "Retirement ghost code must decode cleanly")
	assert_not_null(decoded_ret.challenge)
	assert_not_null(decoded_ret.profile)
	assert_eq(decoded_ret.challenge.head_part_id, gen1_profile.head.part_id)
	assert_eq(decoded_ret.challenge.torso_part_id, gen1_profile.torso.part_id)
	assert_eq(decoded_ret.challenge.legs_part_id, gen1_profile.legs.part_id)
	assert_eq(decoded_ret.challenge.wins, gen1_finished.stats.wins)
	assert_eq(decoded_ret.challenge.losses, gen1_finished.stats.losses)
	assert_eq(decoded_ret.challenge.title_id, gen1_finished.title_id)
	assert_eq(decoded_ret.profile.stats.max_hp, gen1_profile.stats.max_hp, "Decoded profile must recompute exact 0 BP stats")

	# 2. Завершаем пенсию -> переходим в Зал предков и кодируем предка из архива.
	_btn(ret, "%ConfirmInheritanceButton").pressed.emit()
	_btn(birth, "%MenuButton").pressed.emit()
	_btn(menu, "%HallButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.HALL_OF_ANCESTORS)

	var hall_shared: Array[AncestorRecord] = []
	var err_hall_sig: Error = hall.share_ancestor_ghost_requested.connect(func(rec: AncestorRecord) -> void:
		hall_shared.append(rec)
	)
	assert_eq(err_hall_sig, OK)

	_btn(hall, "%ChallengeAncestorButton").pressed.emit()
	assert_eq(hall_shared.size(), 1, "HallOfAncestorsScreen must emit share_ancestor_ghost_requested")
	assert_true(_lbl(hall, "%CopyToastLabel").visible, "HallOfAncestorsScreen must show copy toast after sharing")

	var hall_code: String = main_node.build_ghost_code_for_ancestor(hall_shared[0])
	assert_true(hall_code.begins_with(GhostCodec.CODE_PREFIX))
	assert_eq(hall_code.length(), 32, "Canonical ancestor ghost code must be exactly 32 chars")

	var decoded_hall: GhostCodec.DecodeResult = main_node.parse_ghost_challenge(hall_code)
	assert_true(decoded_hall.ok, "Hall ancestor ghost code must decode cleanly")
	assert_eq(decoded_hall.challenge.head_part_id, gen1_profile.head.part_id)
	assert_eq(decoded_hall.challenge.torso_part_id, gen1_profile.torso.part_id)
	assert_eq(decoded_hall.challenge.legs_part_id, gen1_profile.legs.part_id)
	assert_eq(decoded_hall.challenge.display_name, gen1_profile.display_name)
	assert_eq(decoded_hall.challenge.title_id, gen1_finished.title_id)


func test_paste_code_and_url_in_ghost_overlay_shows_preview_and_rejects_corrupt() -> void:
	var main_node: Main = _mount_auto_main()
	if main_node == null:
		return

	var menu: MainMenuScreen = main_node.get_node_or_null("MainMenuScreen") as MainMenuScreen
	if menu == null:
		return

	var sample: GhostChallenge = _make_sample_challenge()
	var valid_code: String = GhostCodec.encode(sample)
	assert_eq(valid_code.length(), 32)

	_btn(menu, "%GhostDuelButton").pressed.emit()
	var overlay: Control = _ctrl(menu, "%GhostChallengeOverlay")
	var code_input: LineEdit = menu.get_node_or_null("%GhostCodeInput") as LineEdit
	var err_lbl: Label = _lbl(menu, "%GhostErrorLabel")
	var preview_card: Control = _ctrl(menu, "%GhostPreviewCard")
	var start_btn: Button = _btn(menu, "%StartGhostDuelButton")
	assert_true(overlay.visible)
	assert_not_null(code_input)
	assert_false(preview_card.visible)
	assert_true(start_btn.disabled)

	# 1. Неверный формат -> локализованная ошибка GHOST_ERR_INVALID_FORMAT, кнопка боя отключена.
	code_input.text = "not-a-valid-ghost-code"
	code_input.text_changed.emit(code_input.text)
	assert_true(err_lbl.visible)
	assert_false(preview_card.visible)
	assert_true(start_btn.disabled)
	assert_eq(err_lbl.text, L10n.t(&"GHOST_ERR_INVALID_FORMAT"))
	_assert_no_raw_keys_in_tree(overlay, "GhostOverlay (invalid format RU)")

	# 2. Битая контрольная сумма -> GHOST_ERR_BAD_CHECKSUM, игра не падает.
	code_input.text = _corrupt_code_last_char(valid_code)
	code_input.text_changed.emit(code_input.text)
	assert_true(err_lbl.visible)
	assert_false(preview_card.visible)
	assert_true(start_btn.disabled)
	assert_eq(err_lbl.text, L10n.t(&"GHOST_ERR_BAD_CHECKSUM"))
	_assert_no_raw_keys_in_tree(overlay, "GhostOverlay (bad checksum RU)")

	# 3. Валидный сырой код DC1-... -> открывается карточка-превью с DwarfView, именем, титулом и привычками.
	code_input.text = valid_code
	code_input.text_changed.emit(code_input.text)
	assert_false(err_lbl.visible)
	assert_true(preview_card.visible)
	assert_false(start_btn.disabled)
	assert_eq(_lbl(menu, "%GhostPreviewNameLabel").text, "Призрак: Торвальд Костолом")
	assert_has(_lbl(menu, "%GhostPreviewMetaLabel").text, "Пок. #4 · 3В–1П")
	assert_has(_lbl(menu, "%GhostPreviewMetaLabel").text, L10n.title_text(sample.title_id))
	assert_has(_lbl(menu, "%GhostPreviewHabitsLabel").text, "55%")
	assert_has(_lbl(menu, "%GhostPreviewHabitsLabel").text, "25%")
	assert_has(_lbl(menu, "%GhostPreviewHabitsLabel").text, "20%")
	_assert_dwarf_sprites_loaded(menu.get_node_or_null("%GhostPreviewDwarfView") as DwarfView, "GhostPreview raw code")
	_assert_no_raw_keys_in_tree(overlay, "GhostOverlay (valid preview RU)")

	# 4. Полная ссылка ?ghost=DC1-... внутри сообщения из мессенджера также декодируется в превью.
	code_input.text = "Побей моего чемпиона! https://example.test/dwarfcraft/?ghost=%s&ref=tg" % valid_code
	code_input.text_changed.emit(code_input.text)
	assert_false(err_lbl.visible)
	assert_true(preview_card.visible)
	assert_false(start_btn.disabled)
	assert_eq(_lbl(menu, "%GhostPreviewNameLabel").text, "Призрак: Торвальд Костолом")


func test_boot_with_web_ghost_link_auto_opens_preview_without_creating_career_save() -> void:
	var sample: GhostChallenge = _make_sample_challenge()
	var valid_code: String = GhostCodec.encode(sample)
	WebGhostLink.test_url_override = "https://example.test/?ghost=%s" % valid_code

	var main_node: Main = _mount_auto_main()
	if main_node == null:
		return

	var menu: MainMenuScreen = main_node.get_node_or_null("MainMenuScreen") as MainMenuScreen
	var duel: DuelScreen = main_node.get_node_or_null("DuelScreen") as DuelScreen
	if menu == null or duel == null:
		return

	# Main автоматически открывает превью-диалог поверх Главного меню без создания career_save.json.
	assert_eq(main_node.get_screen_state(), Main.ScreenState.MAIN_MENU)
	assert_true(_ctrl(menu, "%GhostChallengeOverlay").visible, "Web ?ghost= link must auto-open GhostChallengeOverlay")
	assert_true(_ctrl(menu, "%GhostPreviewCard").visible, "Auto-opened overlay must display decoded ghost preview")
	assert_false(_btn(menu, "%StartGhostDuelButton").disabled)
	assert_eq(_lbl(menu, "%GhostPreviewNameLabel").text, "Призрак: Торвальд Костолом")
	_assert_dwarf_sprites_loaded(menu.get_node_or_null("%GhostPreviewDwarfView") as DwarfView, "GhostPreview auto-open")
	assert_false(main_node.get_save_store().has_save(), "Opening ?ghost= link must not create career_save.json")

	# Гостевой бой по ссылке в 1 тап не создаёт career_save.json.
	_btn(menu, "%StartGhostDuelButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.DUEL)
	assert_true(main_node.is_ghost_duel_active())
	_play_single_duel(main_node, duel, false)
	assert_false(main_node.get_save_store().has_save(), "Guest ghost duel must never create career_save.json")


func test_full_ghost_duel_rematch_back_to_menu_preserves_career_save_byte_identical() -> void:
	var main_node: Main = _mount_auto_main()
	if main_node == null:
		return

	var menu: MainMenuScreen = main_node.get_node_or_null("MainMenuScreen") as MainMenuScreen
	var birth: BirthScreen = main_node.get_node_or_null("BirthScreen") as BirthScreen
	var duel: DuelScreen = main_node.get_node_or_null("DuelScreen") as DuelScreen
	if menu == null or birth == null or duel == null:
		return

	# Создаём реальную карьеру и проводим 1 карьерную дуэль, затем возвращаемся в Меню.
	_btn(menu, "%ContinueButton").pressed.emit()
	_btn(birth, "%EnterTavernButton").pressed.emit()
	_play_single_duel(main_node, duel, false)
	var career_before: CareerState = main_node.get_active_career()
	assert_eq(career_before.stats.duels_played, 1)

	_btn(duel, "%MenuButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.MAIN_MENU)

	# Снимаем байтовый снимок career_save.json ДО дуэлей с призраком.
	assert_true(FileAccess.file_exists(TEST_CAREER_SAVE_PATH), "Career save file must exist before ghost duel")
	var bytes_before: PackedByteArray = FileAccess.get_file_as_bytes(TEST_CAREER_SAVE_PATH)
	assert_true(bytes_before.size() > 20)

	# Запускаем дуэль с призраком через UI-диалог.
	var sample: GhostChallenge = _make_sample_challenge()
	var valid_code: String = GhostCodec.encode(sample)
	_btn(menu, "%GhostDuelButton").pressed.emit()
	var code_input: LineEdit = menu.get_node_or_null("%GhostCodeInput") as LineEdit
	code_input.text = valid_code
	code_input.text_changed.emit(valid_code)
	_btn(menu, "%StartGhostDuelButton").pressed.emit()

	assert_eq(main_node.get_screen_state(), Main.ScreenState.DUEL)
	assert_true(main_node.is_ghost_duel_active())

	# Проверяем честную маркировку призрака на DuelScreen (RU) и скрытие карьерных элементов.
	assert_eq(_lbl(duel, "%OpponentNameLabel").text, "Призрак: Торвальд Костолом")
	assert_eq(_lbl(duel, "%OpponentBotStyleLabel").text, "Призрак · Пок. #4 · 3В–1П")
	assert_false(_ctrl(duel, "%CareerBadgePanel").visible, "CareerBadgePanel must be hidden in ghost duel")
	assert_false(_btn(duel, "%HeaderRerollButton").visible)
	assert_false(_btn(duel, "%NewDwarfButton").visible)
	_assert_no_raw_keys_in_tree(duel, "DuelScreen (ghost RU)")

	# Полный бой до FINISHED.
	var first_ghost_duel_id: String = main_node.get_duel_controller().get_state().duel_id
	_play_single_duel(main_node, duel, false)
	assert_true(_ctrl(duel, "%FinishOverlay").visible)
	assert_true(_lbl(duel, "%GhostFinishNoteLabel").visible)
	assert_eq(_lbl(duel, "%GhostFinishNoteLabel").text, "Бой с призраком · карьера не изменена")
	assert_eq(_btn(duel, "%RematchButton").text, "РЕВАНШ  [Enter]")
	assert_true(_btn(duel, "%FinishMenuButton").visible)
	assert_eq(_btn(duel, "%FinishMenuButton").text, "В МЕНЮ")
	assert_false(_btn(duel, "%RetirementButton").visible)
	_assert_no_raw_keys_in_tree(duel, "DuelScreen FinishOverlay (ghost RU)")

	# Реванш с тем же призраком.
	_btn(duel, "%RematchButton").pressed.emit()
	assert_true(main_node.is_ghost_duel_active())
	assert_eq(main_node.get_duel_controller().get_phase(), DuelController.Phase.SELECTING)
	assert_ne(main_node.get_duel_controller().get_state().duel_id, first_ghost_duel_id)
	_play_single_duel(main_node, duel, false)

	# Возврат в Главное меню кнопкой «В МЕНЮ» на FinishOverlay.
	_btn(duel, "%FinishMenuButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.MAIN_MENU)
	assert_false(main_node.is_ghost_duel_active())

	# Проверка: career_save.json остался байт-в-байт нетронутым, CareerStats не изменились!
	var bytes_after: PackedByteArray = FileAccess.get_file_as_bytes(TEST_CAREER_SAVE_PATH)
	assert_eq(bytes_after, bytes_before, "career_save.json must remain byte-for-byte identical after ghost duels")
	assert_eq(
		main_node.get_active_career().stats.to_dict(),
		career_before.stats.to_dict(),
		"CareerStats must not change after ghost duel and rematch"
	)


func test_ghost_ui_english_localization_has_zero_raw_keys() -> void:
	var main_node: Main = _mount_auto_main()
	if main_node == null:
		return

	var menu: MainMenuScreen = main_node.get_node_or_null("MainMenuScreen") as MainMenuScreen
	var duel: DuelScreen = main_node.get_node_or_null("DuelScreen") as DuelScreen
	if menu == null or duel == null:
		return

	# Переключаемся на английский язык.
	_btn(menu, "%LanguageButton").pressed.emit()
	assert_eq(L10n.get_active_locale(), L10n.LOCALE_EN)
	assert_eq(_btn(menu, "%GhostDuelButton").text, "Ghost Duel")

	var sample: GhostChallenge = _make_sample_challenge()
	var valid_code: String = GhostCodec.encode(sample)

	_btn(menu, "%GhostDuelButton").pressed.emit()
	var overlay: Control = _ctrl(menu, "%GhostChallengeOverlay")
	var code_input: LineEdit = menu.get_node_or_null("%GhostCodeInput") as LineEdit

	# Ошибка в EN.
	code_input.text = _corrupt_code_last_char(valid_code)
	code_input.text_changed.emit(code_input.text)
	assert_eq(_lbl(menu, "%GhostErrorLabel").text, "Code is damaged or incomplete")
	_assert_no_raw_keys_in_tree(overlay, "GhostOverlay (error EN)")

	# Превью в EN (код с каноническим русским именем переводится на английский!).
	code_input.text = valid_code
	code_input.text_changed.emit(valid_code)
	assert_eq(_lbl(menu, "%GhostPreviewNameLabel").text, "Ghost: Torvald Bonebreaker")
	assert_has(_lbl(menu, "%GhostPreviewMetaLabel").text, "Gen #4 · 3W–1L")
	assert_has(_lbl(menu, "%GhostPreviewMetaLabel").text, "Hall of Valor Bonebreaker")
	assert_has(_lbl(menu, "%GhostPreviewHabitsLabel").text, "Style: Strike 55% · Guard 25% · Taunt 20%")
	assert_eq(_btn(menu, "%StartGhostDuelButton").text, "FIGHT!  [Enter]")
	_assert_no_raw_keys_in_tree(overlay, "GhostOverlay (preview EN)")

	# Экран боя с призраком в EN + FinishOverlay.
	_btn(menu, "%StartGhostDuelButton").pressed.emit()
	assert_eq(_lbl(duel, "%OpponentNameLabel").text, "Ghost: Torvald Bonebreaker")
	assert_eq(_lbl(duel, "%OpponentBotStyleLabel").text, "Ghost · Gen #4 · 3W–1L")
	_assert_no_raw_keys_in_tree(duel, "DuelScreen (ghost EN)")

	_play_single_duel(main_node, duel, false)
	assert_eq(_lbl(duel, "%GhostFinishNoteLabel").text, "Ghost duel · career unchanged")
	assert_eq(_btn(duel, "%RematchButton").text, "REMATCH  [Enter]")
	assert_eq(_btn(duel, "%FinishMenuButton").text, "MAIN MENU")
	_assert_no_raw_keys_in_tree(duel, "DuelScreen FinishOverlay (ghost EN)")
