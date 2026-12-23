extends TestCase
## Сквозные интеграционные тесты Этапа 4 (PvE MVP, v0.5-pve-mvp):
## MainMenuScreen (старт, пустой Зал предков, Новая династия с подтверждением, Продолжить),
## DuelScreen с фоном tavern_arena.png, пауза таймера при открытом RulesOverlay,
## сохранение настроек звука в изолированном settings.json после перезапуска,
## завершение карьеры -> HallOfAncestorsScreen (карточка предка + 4-слойный DwarfView) -> Пок. #2,
## все 10 процедурных SFX в headless и проверка export_presets.cfg.
## Контракт: docs/architecture/stage4-pve-mvp-contract.md (§1–§7).

const MAIN_SCENE_PATH: String = "res://src/main.tscn"
const TAVERN_ARENA_PATH: String = "res://assets/arenas/tavern_arena.png"
const TEST_CAREER_SAVE_PATH: String = "user://test_stage4_pve_mvp_career.json"
const TEST_SETTINGS_SAVE_PATH: String = "user://test_stage4_pve_mvp_settings.json"


func before_each() -> void:
	CareerSaveStore.test_save_path_override = TEST_CAREER_SAVE_PATH
	SettingsStore.test_settings_path_override = TEST_SETTINGS_SAVE_PATH
	_cleanup_isolated_files()


func after_each() -> void:
	_cleanup_isolated_files()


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


func _free_node_now(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var parent: Node = node.get_parent()
	if parent != null:
		parent.remove_child(node)
	node.free()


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


func _find_action_icon(root: Node) -> ActionIcon:
	if root == null:
		return null
	if root is ActionIcon:
		return root as ActionIcon
	for child: Node in root.get_children():
		var found: ActionIcon = _find_action_icon(child)
		if found != null:
			return found
	return null


func _assert_dwarf_sprites_loaded(dwarf: DwarfView, label: String) -> void:
	assert_not_null(dwarf, "DwarfView must exist: %s" % label)
	if dwarf == null:
		return
	for slot_name: StringName in [&"legs", &"torso", &"head", &"front_arm"]:
		assert_true(
			dwarf.has_loaded_sprite_for_slot(slot_name),
			"%s must load sprite for slot %s" % [label, String(slot_name)]
		)


func _play_single_duel_via_ui(
	main_node: Main,
	duel_screen: DuelScreen,
	force_pass_loss: bool = false
) -> void:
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


func _finish_career_via_ui(main_node: Main, duel_screen: DuelScreen, force_pass_loss: bool = true) -> CareerState:
	var rematch_btn: Button = _btn(duel_screen, "%RematchButton")
	var safety: int = 0
	while safety < 15:
		safety += 1
		_play_single_duel_via_ui(main_node, duel_screen, force_pass_loss)
		var career_now: CareerState = main_node.get_active_career()
		if career_now.is_finished():
			return career_now
		rematch_btn.pressed.emit()
	fail("Career did not finish within 15 duels")
	return main_node.get_active_career()


func test_boot_without_save_shows_main_menu_and_empty_hall() -> void:
	var main_node: Main = _mount_auto_main()
	if main_node == null:
		return

	assert_eq(main_node.get_save_store().get_save_path(), TEST_CAREER_SAVE_PATH)
	assert_eq(main_node.get_settings_store().get_settings_path(), TEST_SETTINGS_SAVE_PATH)
	assert_false(main_node.get_save_store().has_save(), "Opening MainMenu without save must not create career_save.json")

	assert_eq(main_node.get_screen_state(), Main.ScreenState.MAIN_MENU)
	var menu: MainMenuScreen = main_node.get_node_or_null("MainMenuScreen") as MainMenuScreen
	var hall: HallOfAncestorsScreen = main_node.get_node_or_null("HallOfAncestorsScreen") as HallOfAncestorsScreen
	var rules: RulesOverlay = main_node.get_node_or_null("RulesOverlay") as RulesOverlay
	assert_not_null(menu, "Main must mount MainMenuScreen")
	assert_not_null(hall, "Main must mount HallOfAncestorsScreen")
	assert_not_null(rules, "Main must mount RulesOverlay")
	if menu == null or hall == null or rules == null:
		return

	assert_true(menu.visible)
	assert_false(hall.visible)
	assert_false(rules.visible)
	assert_eq(_lbl(menu, "%TitleLabel").text, "DWARFCRAFT")
	assert_eq(_lbl(menu, "%ContinueTitleLabel").text, "Начать династию")
	assert_eq(_lbl(menu, "%ContinueSubLabel").text, "#1")
	assert_false(_btn(menu, "%NewDynastyButton").visible, "NewDynastyButton must be hidden when there is no save")
	assert_eq(_btn(menu, "%HallButton").text, "Зал предков (0)")
	var sound_btn: Button = _btn(menu, "%SoundToggleButton")
	var sound_icon: ActionIcon = _find_action_icon(sound_btn)
	assert_eq(sound_btn.text, "")
	assert_eq(sound_btn.tooltip_text, "Звук: ВКЛ")
	assert_not_null(sound_icon)
	if sound_icon != null:
		assert_eq(sound_icon.icon_kind, ActionIcon.ICON_SPEAKER_ON)

	var menu_bg: TextureRect = menu.get_node_or_null("%MenuBackground") as TextureRect
	assert_not_null(menu_bg)
	if menu_bg != null:
		assert_true(menu_bg.visible, "MainMenu tavern background must be visible")
		assert_not_null(menu_bg.texture, "MainMenu tavern background texture must load")
	_assert_dwarf_sprites_loaded(menu.get_node_or_null("%ShowcaseDwarfView") as DwarfView, "MainMenu ShowcaseDwarfView")

	# Переход в Зал предков при пустом архиве.
	_btn(menu, "%HallButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.HALL_OF_ANCESTORS)
	assert_true(hall.visible)
	assert_false(menu.visible)
	assert_true(_ctrl(hall, "%EmptyStatePanel").visible, "Empty hall must show EmptyStatePanel")
	assert_false(_ctrl(hall, "%ContentContainer").visible, "Empty hall must hide ContentContainer")
	assert_eq(hall.get_selected_ancestor_index(), -1)
	assert_eq(_lbl(hall, "%SummaryLabel").text, "0 пок. · ★0 · ◆0")

	# Возврат из пустого зала в меню.
	_btn(hall, "%EmptyBackButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.MAIN_MENU)
	assert_true(menu.visible)
	assert_false(hall.visible)


func test_start_dynasty_tavern_background_and_rules_overlay_pauses_duel_timer() -> void:
	var main_node: Main = _mount_auto_main()
	if main_node == null:
		return

	var menu: MainMenuScreen = main_node.get_node_or_null("MainMenuScreen") as MainMenuScreen
	var birth: BirthScreen = main_node.get_node_or_null("BirthScreen") as BirthScreen
	var duel: DuelScreen = main_node.get_node_or_null("DuelScreen") as DuelScreen
	var rules: RulesOverlay = main_node.get_node_or_null("RulesOverlay") as RulesOverlay
	var controller: DuelController = main_node.get_duel_controller()
	if menu == null or birth == null or duel == null or rules == null or controller == null:
		return

	# Начать династию -> BirthScreen -> В таверну! -> DuelScreen.
	_btn(menu, "%ContinueButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.BIRTH)
	assert_true(birth.visible)
	assert_true(main_node.get_save_store().has_save(), "Starting dynasty must persist initial save")

	_btn(birth, "%EnterTavernButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.DUEL)
	assert_true(duel.visible)
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)

	# Проверка загрузки фона assets/arenas/tavern_arena.png в DuelScreen.
	assert_true(ResourceLoader.exists(TAVERN_ARENA_PATH), "tavern_arena.png must exist")
	var arena_bg: TextureRect = duel.get_node_or_null("%ArenaBackground") as TextureRect
	assert_not_null(arena_bg, "DuelScreen must have %ArenaBackground TextureRect")
	if arena_bg != null:
		assert_true(arena_bg.visible, "DuelScreen %ArenaBackground must be visible")
		assert_not_null(arena_bg.texture, "DuelScreen %ArenaBackground must load tavern_arena.png")
		if arena_bg.texture != null:
			assert_eq(arena_bg.texture.get_width(), 720)
			assert_true(arena_bg.texture.get_height() >= 512)

	# Тикаем 1.0 с таймера выбора, затем открываем RulesOverlay через кнопку «?» в шапке боя.
	var initial_duration: float = controller.get_selection_duration()
	controller.step_time(1.0)
	var time_before_pause: float = controller.get_selection_time_left()
	assert_approx_eq(time_before_pause, initial_duration - 1.0, 0.001)

	_btn(duel, "%RulesButton").pressed.emit()
	assert_true(main_node.is_rules_overlay_open(), "RulesOverlay must open from DuelScreen")
	assert_true(rules.visible)
	assert_true(controller.is_paused(), "Opening RulesOverlay must pause DuelController")

	# Во время открытой памятки таймер не уменьшается и ввод боя заблокирован.
	controller.step_time(5.0)
	assert_approx_eq(controller.get_selection_time_left(), time_before_pause, 0.001, "Timer must stay frozen while RulesOverlay is open")
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING, "Paused timer must not trigger PASS timeout")
	assert_false(controller.submit_player_action(CombatActions.STRIKE), "Combat action input must be blocked while paused")

	# Закрываем RulesOverlay кнопкой «Понятно!» -> пауза снимается, таймер и ввод работают.
	_btn(rules, "%CloseButton").pressed.emit()
	assert_false(main_node.is_rules_overlay_open())
	assert_false(rules.visible)
	assert_false(controller.is_paused(), "Closing RulesOverlay must unpause DuelController")

	controller.step_time(1.0)
	assert_approx_eq(controller.get_selection_time_left(), time_before_pause - 1.0, 0.001, "Timer must resume after closing RulesOverlay")
	_btn(duel, "%GuardButton").pressed.emit()
	assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING, "Combat input must work again after unpause")


func test_sound_mute_persists_across_restart_and_survives_new_dynasty_reset() -> void:
	var main1: Main = _mount_auto_main()
	if main1 == null:
		return

	var menu1: MainMenuScreen = main1.get_node_or_null("MainMenuScreen") as MainMenuScreen
	if menu1 == null:
		return

	var sound_btn1: Button = _btn(menu1, "%SoundToggleButton")
	var sound_icon1: ActionIcon = _find_action_icon(sound_btn1)
	assert_true(main1.is_sound_enabled())
	assert_true(main1.get_audio_sfx_manager().is_enabled())
	assert_eq(sound_btn1.text, "")
	assert_eq(sound_btn1.tooltip_text, "Звук: ВКЛ")
	if sound_icon1 != null:
		assert_eq(sound_icon1.icon_kind, ActionIcon.ICON_SPEAKER_ON)

	# Переключаем звук в ВЫКЛ через UI-кнопку Главного меню.
	sound_btn1.pressed.emit()
	assert_false(main1.is_sound_enabled(), "Main sound flag must become false")
	assert_false(main1.get_audio_sfx_manager().is_enabled(), "AudioSfxManager must be muted")
	assert_eq(sound_btn1.text, "")
	assert_eq(sound_btn1.tooltip_text, "Звук: ВЫКЛ")
	if sound_icon1 != null:
		assert_eq(sound_icon1.icon_kind, ActionIcon.ICON_SPEAKER_OFF)
	assert_true(main1.get_settings_store().has_settings(), "SettingsStore must save settings.json immediately")

	# Создадим династию и проведём 1 бой, чтобы затем проверить подтверждение «Новая династия».
	_btn(menu1, "%ContinueButton").pressed.emit()
	var birth1: BirthScreen = main1.get_node_or_null("BirthScreen") as BirthScreen
	var duel1: DuelScreen = main1.get_node_or_null("DuelScreen") as DuelScreen
	_btn(birth1, "%EnterTavernButton").pressed.emit()
	_play_single_duel_via_ui(main1, duel1, true)
	var old_dwarf_id: String = main1.get_active_career().profile.dwarf_id

	# Имитируем перезапуск приложения.
	_free_node_now(main1)

	var main2: Main = _mount_auto_main()
	if main2 == null:
		return
	var menu2: MainMenuScreen = main2.get_node_or_null("MainMenuScreen") as MainMenuScreen
	if menu2 == null:
		return

	# Mute обязан сохраниться после перезапуска.
	var sound_btn2: Button = _btn(menu2, "%SoundToggleButton")
	var sound_icon2: ActionIcon = _find_action_icon(sound_btn2)
	assert_false(main2.is_sound_enabled(), "Muted state must persist across Main restart")
	assert_false(main2.get_audio_sfx_manager().is_enabled(), "AudioSfxManager must boot muted from settings.json")
	assert_eq(sound_btn2.text, "")
	assert_eq(sound_btn2.tooltip_text, "Звук: ВЫКЛ")
	if sound_icon2 != null:
		assert_eq(sound_icon2.icon_kind, ActionIcon.ICON_SPEAKER_OFF)
	assert_true(_btn(menu2, "%NewDynastyButton").visible)

	# «Новая династия» при наличии прогресса открывает подтверждение, а сброс НЕ сбрасывает mute.
	_btn(menu2, "%NewDynastyButton").pressed.emit()
	var confirm_overlay: Control = _ctrl(menu2, "%NewDynastyConfirmOverlay")
	assert_true(confirm_overlay.visible, "NewDynastyButton with progress must open confirmation overlay")
	_btn(menu2, "%ConfirmNewDynastyButton").pressed.emit()
	assert_false(confirm_overlay.visible)
	assert_eq(main2.get_screen_state(), Main.ScreenState.BIRTH)
	assert_eq(main2.get_active_career().get_generation(), 1)
	assert_eq(main2.get_active_career().stats.duels_played, 0)
	assert_ne(main2.get_active_career().profile.dwarf_id, old_dwarf_id)
	assert_false(main2.is_sound_enabled(), "Resetting dynasty must NOT reset sound settings in settings.json")


func test_complete_career_hall_of_ancestors_card_and_continue_generation_2() -> void:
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

	# Старт династии Пок. #1 -> Таверна -> завершение карьеры -> Пенсия -> Выбор наследия -> Пок. #2.
	_btn(menu, "%ContinueButton").pressed.emit()
	var gen1_profile: DwarfProfile = main_node.get_active_career().profile
	_btn(birth, "%EnterTavernButton").pressed.emit()
	var gen1_finished: CareerState = _finish_career_via_ui(main_node, duel, true)
	assert_true(gen1_finished.is_finished())

	_btn(duel, "%RetirementButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.RETIREMENT)
	var passed_slot: StringName = ret.get_selected_slot()
	var passed_part: DwarfPartDefinition = gen1_profile.get_part_for_slot(passed_slot)

	_btn(ret, "%ConfirmInheritanceButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.BIRTH)
	var gen2_profile: DwarfProfile = main_node.get_active_career().profile
	assert_eq(gen2_profile.generation, 2)

	# Возврат в Главное меню с BirthScreen (кнопка «Меню»).
	_btn(birth, "%MenuButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.MAIN_MENU)
	assert_true(menu.visible)
	assert_eq(_lbl(menu, "%ContinueTitleLabel").text, "Продолжить династию")
	assert_eq(_lbl(menu, "%ContinueSubLabel").text, "#2 · 0–0")
	assert_eq(_btn(menu, "%HallButton").text, "Зал предков (1)")

	# Открываем Зал предков: проверяем карточку предка #1 и 4-слойный DwarfView.
	_btn(menu, "%HallButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.HALL_OF_ANCESTORS)
	assert_true(hall.visible)
	assert_false(_ctrl(hall, "%EmptyStatePanel").visible)
	assert_true(_ctrl(hall, "%ContentContainer").visible)
	assert_eq(hall.get_selected_ancestor_index(), 0)
	assert_eq(_lbl(hall, "%SummaryLabel").text, "1 пок. · ★0 · ◆1")
	assert_eq(_lbl(hall, "%SelectedNameLabel").text, gen1_profile.display_name)
	assert_eq(_lbl(hall, "%SelectedGenerationLabel").text, "#1")
	assert_eq(_lbl(hall, "%SelectedTitleLabel").text, gen1_finished.career_title)
	assert_has(_lbl(hall, "%SelectedEpitaphLabel").text, gen1_finished.career_epitaph)
	assert_has(_lbl(hall, "%SelectedPassedPartLabel").text, passed_part.display_name)
	_assert_dwarf_sprites_loaded(hall.get_node_or_null("%SelectedDwarfView") as DwarfView, "HallOfAncestors SelectedDwarfView")

	# Возврат в меню -> «Продолжить династию» открывает Поколение #2 на BirthScreen.
	_btn(hall, "%BackButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.MAIN_MENU)

	_btn(menu, "%ContinueButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.BIRTH)
	assert_true(birth.visible)
	assert_eq(_lbl(birth, "%GenerationLabel").text, "#2")
	assert_eq(_lbl(birth, "%HeroNameLabel").text, gen2_profile.display_name)
	assert_true(_ctrl(birth, "%InheritanceBanner").visible)


func test_all_10_sfx_play_in_headless_and_web_export_preset_configured() -> void:
	var main_node: Main = _mount_auto_main()
	if main_node == null:
		return

	var sfx: AudioSfxManager = main_node.get_audio_sfx_manager()
	assert_not_null(sfx, "Main must initialize AudioSfxManager")
	if sfx != null:
		sfx.unlock_audio()
		for sfx_id: StringName in AudioSfxManager.ALL_SFX_IDS:
			assert_true(sfx.play_sfx(sfx_id), "SFX must play cleanly in headless: %s" % String(sfx_id))
			assert_eq(sfx.get_last_played_sfx(), sfx_id)

	assert_true(FileAccess.file_exists("res://export_presets.cfg"), "export_presets.cfg must exist for Web MVP")
	var f: FileAccess = FileAccess.open("res://export_presets.cfg", FileAccess.READ)
	assert_not_null(f)
	if f != null:
		var cfg_text: String = f.get_as_text()
		f.close()
		assert_has(cfg_text, 'platform="Web"')
		assert_has(cfg_text, "variant/thread_support=false")
		assert_has(cfg_text, "tests/*")
		assert_has(cfg_text, "sandbox/*")
