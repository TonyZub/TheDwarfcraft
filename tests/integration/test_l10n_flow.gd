extends TestCase
## Сквозные интеграционные тесты локализации ENG / RUS (v0.5-pve-mvp):
## полнота всех ключей content/l10n/strings.csv (385+) в ru и en + совпадение плейсхолдеров,
## мгновенное переключение RU <-> EN через %LanguageButton на MainMenuScreen,
## сохранение locale в изолированном settings.json после перезапуска Main,
## сквозная проверка английских текстов и отсутствия «сырых» ключей на всех 6 экранах.
## Контракт: docs/architecture/l10n-contract.md.

const MAIN_SCENE_PATH: String = "res://src/main.tscn"
const STRINGS_CSV_PATH: String = "res://content/l10n/strings.csv"
const TEST_CAREER_SAVE_PATH: String = "user://test_l10n_flow_career.json"
const TEST_SETTINGS_SAVE_PATH: String = "user://test_l10n_flow_settings.json"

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
	L10n.test_system_locale_override = "ru"
	var _loc: String = L10n.set_locale(L10n.LOCALE_AUTO)
	_cleanup_isolated_files()


func after_each() -> void:
	_cleanup_isolated_files()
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


func _extract_placeholders(text: String) -> Array[String]:
	var result: Array[String] = []
	var regex: RegEx = RegEx.new()
	var compile_err: Error = regex.compile("%%|%[+#\\-0 ]*\\d*(?:\\.\\d+)?[sdif]")
	assert_eq(compile_err, OK)
	var matches: Array[RegExMatch] = regex.search_all(text)
	for m: RegExMatch in matches:
		var token: String = m.get_string(0)
		if token != "%%":
			result.append(token)
	return result


func _contains_raw_key(text: String) -> bool:
	for prefix: String in RAW_KEY_PREFIXES:
		if text.contains(prefix):
			return true
	return false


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
		if not btn.tooltip_text.is_empty():
			assert_false(
				_contains_raw_key(btn.tooltip_text),
				"%s Button '%s' tooltip contains raw l10n key: '%s'" % [screen_label, btn.name, btn.tooltip_text]
			)
	for child: Node in root.get_children():
		_assert_no_raw_keys_in_tree(child, screen_label)


func _play_single_duel_via_timeout(main_node: Main) -> void:
	var controller: DuelController = main_node.get_duel_controller()
	var config: BalanceConfig = main_node.get_balance_config()
	var sel_timeout: float = config.selection_duration_sec + 0.05
	var pres_step: float = config.presentation_timeout_sec + 0.05
	var iters: int = 0
	var max_iters: int = config.max_rounds + 2
	while controller.get_phase() != DuelController.Phase.FINISHED and iters < max_iters:
		assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
		controller.step_time(sel_timeout)
		assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)
		controller.step_time(pres_step)
		iters += 1
	assert_eq(controller.get_phase(), DuelController.Phase.FINISHED)


func _finish_career_via_ui(main_node: Main, duel_screen: DuelScreen) -> CareerState:
	var rematch_btn: Button = _btn(duel_screen, "%RematchButton")
	var safety: int = 0
	while safety < 15:
		safety += 1
		_play_single_duel_via_timeout(main_node)
		var career_now: CareerState = main_node.get_active_career()
		if career_now.is_finished():
			return career_now
		rematch_btn.pressed.emit()
	fail("Career did not finish within 15 duels")
	return main_node.get_active_career()


func test_all_csv_keys_present_in_ru_and_en_with_matching_placeholders() -> void:
	assert_true(FileAccess.file_exists(STRINGS_CSV_PATH), "content/l10n/strings.csv must exist")
	var file: FileAccess = FileAccess.open(STRINGS_CSV_PATH, FileAccess.READ)
	assert_not_null(file, "Must open strings.csv for reading")
	if file == null:
		return

	var header: PackedStringArray = file.get_csv_line()
	assert_eq(header.size(), 3, "strings.csv header must have 3 columns: keys,ru,en")
	assert_eq(header[0].strip_edges(), "keys")
	assert_eq(header[1].strip_edges(), "ru")
	assert_eq(header[2].strip_edges(), "en")

	var rows: Array[Dictionary] = []
	var seen_keys: Dictionary = {}
	while not file.eof_reached():
		var line: PackedStringArray = file.get_csv_line()
		if line.is_empty():
			continue
		var key_str: String = line[0].strip_edges()
		if key_str.is_empty():
			continue
		assert_eq(line.size(), 3, "CSV row '%s' must have exactly 3 columns" % key_str)
		if line.size() < 3:
			continue
		assert_false(seen_keys.has(key_str), "Duplicate CSV key detected: %s" % key_str)
		seen_keys[key_str] = true
		rows.append({
			"key": key_str,
			"ru": line[1],
			"en": line[2],
		})
	file.close()

	assert_true(
		rows.size() >= 385,
		"strings.csv must contain at least 385 contract keys (got %d)" % rows.size()
	)

	# Проверяем полноту и совпадение плейсхолдеров в RU и EN через L10n / TranslationServer.
	L10n.ensure_loaded()
	for row: Dictionary in rows:
		var key_str: String = str(row["key"])
		var key_name: StringName = StringName(key_str)
		var expected_ru: String = str(row["ru"])
		var expected_en: String = str(row["en"])

		assert_false(expected_ru.strip_edges().is_empty(), "RU translation must not be empty: %s" % key_str)
		assert_false(expected_en.strip_edges().is_empty(), "EN translation must not be empty: %s" % key_str)

		var _l_ru: String = L10n.set_locale(L10n.LOCALE_RU)
		var tr_ru: String = L10n.t(key_name)
		assert_eq(tr_ru, expected_ru, "L10n.t(ru) must match strings.csv for %s" % key_str)
		assert_ne(tr_ru, key_str, "RU translation must not fall back to raw key: %s" % key_str)

		var _l_en: String = L10n.set_locale(L10n.LOCALE_EN)
		var tr_en: String = L10n.t(key_name)
		assert_eq(tr_en, expected_en, "L10n.t(en) must match strings.csv for %s" % key_str)
		assert_ne(tr_en, key_str, "EN translation must not fall back to raw key: %s" % key_str)

		var ph_ru: Array[String] = _extract_placeholders(tr_ru)
		var ph_en: Array[String] = _extract_placeholders(tr_en)
		assert_eq(
			ph_en,
			ph_ru,
			"Format placeholders must match between RU and EN for key %s" % key_str
		)


func test_live_language_toggle_ru_en_ru_updates_main_menu_immediately() -> void:
	var main_node: Main = _mount_auto_main()
	if main_node == null:
		return

	var menu: MainMenuScreen = main_node.get_node_or_null("MainMenuScreen") as MainMenuScreen
	assert_not_null(menu)
	if menu == null:
		return

	# Начальное состояние: RU (иконочный UtilityBar + локализованные tooltip).
	var lang_btn: Button = _btn(menu, "%LanguageButton")
	var rules_btn: Button = _btn(menu, "%RulesButton")
	var sound_btn: Button = _btn(menu, "%SoundToggleButton")
	var music_btn: Button = _btn(menu, "%MusicButton")
	var sound_icon: ActionIcon = _find_action_icon(sound_btn)
	var music_icon: ActionIcon = _find_action_icon(music_btn)
	var lang_icon: ActionIcon = _find_action_icon(lang_btn)
	assert_not_null(sound_icon, "SoundToggleButton must carry vector ActionIcon")
	assert_not_null(music_icon, "MusicButton must carry vector ActionIcon")
	assert_not_null(lang_icon, "LanguageButton must carry vector globe ActionIcon")
	if sound_icon != null:
		assert_eq(sound_icon.icon_kind, ActionIcon.ICON_SPEAKER_ON)
	if music_icon != null:
		assert_eq(music_icon.icon_kind, ActionIcon.ICON_MUSIC_ON)
	if lang_icon != null:
		assert_eq(lang_icon.icon_kind, ActionIcon.ICON_GLOBE)

	assert_eq(L10n.get_active_locale(), L10n.LOCALE_RU)
	assert_eq(lang_btn.text, "RU")
	assert_eq(lang_btn.tooltip_text, "Язык: РУС")
	assert_eq(_lbl(menu, "%ContinueTitleLabel").text, "Начать династию")
	assert_eq(_lbl(menu, "%ContinueSubLabel").text, "#1")
	assert_eq(_btn(menu, "%HallButton").text, "Зал предков (0)")
	assert_eq(rules_btn.text, "?")
	assert_eq(rules_btn.tooltip_text, "Правила")
	assert_eq(sound_btn.text, "")
	assert_eq(sound_btn.tooltip_text, "Звук: ВКЛ")
	assert_eq(music_btn.text, "")
	assert_eq(music_btn.tooltip_text, "Музыка: ВКЛ")
	_assert_no_raw_keys_in_tree(menu, "MainMenu (RU initial)")

	# Переключение на лету: RU -> EN.
	lang_btn.pressed.emit()
	assert_eq(L10n.get_active_locale(), L10n.LOCALE_EN)
	assert_eq(lang_btn.text, "EN")
	assert_eq(lang_btn.tooltip_text, "Lang: ENG")
	assert_eq(_lbl(menu, "%ContinueTitleLabel").text, "Start Dynasty")
	assert_eq(_lbl(menu, "%ContinueSubLabel").text, "#1")
	assert_eq(_btn(menu, "%HallButton").text, "Hall of Ancestors (0)")
	assert_eq(rules_btn.text, "?")
	assert_eq(rules_btn.tooltip_text, "Rules")
	assert_eq(sound_btn.text, "")
	assert_eq(sound_btn.tooltip_text, "Sound: ON")
	assert_eq(music_btn.text, "")
	assert_eq(music_btn.tooltip_text, "Music: ON")
	_assert_no_raw_keys_in_tree(menu, "MainMenu (EN live)")

	# Обратное переключение на лету: EN -> RU.
	lang_btn.pressed.emit()
	assert_eq(L10n.get_active_locale(), L10n.LOCALE_RU)
	assert_eq(lang_btn.text, "RU")
	assert_eq(lang_btn.tooltip_text, "Язык: РУС")
	assert_eq(_lbl(menu, "%ContinueTitleLabel").text, "Начать династию")
	assert_eq(_lbl(menu, "%ContinueSubLabel").text, "#1")
	assert_eq(_btn(menu, "%HallButton").text, "Зал предков (0)")
	assert_eq(rules_btn.text, "?")
	assert_eq(rules_btn.tooltip_text, "Правила")
	assert_eq(sound_btn.text, "")
	assert_eq(sound_btn.tooltip_text, "Звук: ВКЛ")
	assert_eq(music_btn.text, "")
	assert_eq(music_btn.tooltip_text, "Музыка: ВКЛ")
	_assert_no_raw_keys_in_tree(menu, "MainMenu (RU restored)")


func test_locale_persists_across_restart_and_all_screens_render_in_english() -> void:
	# 1. В первой сессии переключаем язык на EN через UI и имитируем перезапуск Main.
	var main1: Main = _mount_auto_main()
	if main1 == null:
		return
	var menu1: MainMenuScreen = main1.get_node_or_null("MainMenuScreen") as MainMenuScreen
	assert_not_null(menu1)
	if menu1 == null:
		return

	_btn(menu1, "%LanguageButton").pressed.emit()
	assert_eq(L10n.get_active_locale(), L10n.LOCALE_EN)
	assert_true(main1.get_settings_store().has_settings(), "Toggling locale must save settings.json")
	var persisted_settings: SettingsStore.SettingsData = main1.get_settings_store().load_settings()
	assert_eq(persisted_settings.locale, L10n.LOCALE_EN, "settings.json must persist locale='en'")

	_free_node_now(main1)
	# Сбрасываем статическую локаль в RU до запуска Main #2, чтобы проверить реальную загрузку из settings.json.
	var _reset_ru: String = L10n.set_locale(L10n.LOCALE_RU)
	assert_eq(L10n.get_active_locale(), L10n.LOCALE_RU)

	# 2. Перезапуск Main #2: должен стартовать на английском.
	var main2: Main = _mount_auto_main()
	if main2 == null:
		return
	var menu: MainMenuScreen = main2.get_node_or_null("MainMenuScreen") as MainMenuScreen
	var birth: BirthScreen = main2.get_node_or_null("BirthScreen") as BirthScreen
	var duel: DuelScreen = main2.get_node_or_null("DuelScreen") as DuelScreen
	var ret: RetirementScreen = main2.get_node_or_null("RetirementScreen") as RetirementScreen
	var hall: HallOfAncestorsScreen = main2.get_node_or_null("HallOfAncestorsScreen") as HallOfAncestorsScreen
	var rules: RulesOverlay = main2.get_node_or_null("RulesOverlay") as RulesOverlay
	if menu == null or birth == null or duel == null or ret == null or hall == null or rules == null:
		return

	assert_eq(L10n.get_active_locale(), L10n.LOCALE_EN, "Restarted Main must restore locale='en' from settings.json")
	assert_eq(_btn(menu, "%LanguageButton").text, "EN")
	assert_eq(_btn(menu, "%LanguageButton").tooltip_text, "Lang: ENG")
	assert_eq(_lbl(menu, "%ContinueTitleLabel").text, "Start Dynasty")
	_assert_no_raw_keys_in_tree(menu, "MainMenu (EN restart)")

	# 3. BirthScreen (EN): имя героя, части, активка, пассивы без сырых ключей.
	_btn(menu, "%ContinueButton").pressed.emit()
	assert_eq(main2.get_screen_state(), Main.ScreenState.BIRTH)
	var gen1_profile: DwarfProfile = main2.get_active_career().profile
	var expected_en_name: String = L10n.dwarf_display_name(gen1_profile.display_name)
	assert_ne(expected_en_name, gen1_profile.display_name, "Generated RU dwarf name must translate into English")
	assert_eq(_lbl(birth, "%GenerationLabel").text, "#1")
	assert_eq(_lbl(birth, "%HeroNameLabel").text, expected_en_name)
	assert_has(_lbl(birth, "%HeadTitleLabel").text, L10n.part_name(gen1_profile.head))
	assert_has(_lbl(birth, "%TorsoTitleLabel").text, L10n.part_name(gen1_profile.torso))
	assert_has(_lbl(birth, "%LegsTitleLabel").text, L10n.part_name(gen1_profile.legs))
	assert_has(_lbl(birth, "%TorsoFeatureLabel").text, L10n.ability_name(gen1_profile.torso.ability))
	assert_has(_lbl(birth, "%HeadFeatureLabel").text, L10n.passive_name(gen1_profile.head))
	assert_has(_lbl(birth, "%LegsFeatureLabel").text, L10n.passive_name(gen1_profile.legs))
	assert_eq(_btn(birth, "%EnterTavernButton").text, "ENTER TAVERN!")
	_assert_no_raw_keys_in_tree(birth, "BirthScreen (EN)")

	# 4. DuelScreen (EN): раунд, 4 кнопки, стиль бота, имя игрока, скрытый баннер при выборе.
	_btn(birth, "%EnterTavernButton").pressed.emit()
	assert_eq(main2.get_screen_state(), Main.ScreenState.DUEL)
	assert_eq(_lbl(duel, "%RoundLabel").text, "1/15")
	assert_eq(_lbl(duel, "%CareerBadgeLabel").text, "#1 · 0–0")
	assert_eq(_lbl(duel, "%PlayerNameLabel").text, expected_en_name)
	assert_eq(_lbl(duel, "%StrikeTitleLabel").text, "STRIKE")
	assert_eq(_lbl(duel, "%GuardTitleLabel").text, "GUARD")
	assert_eq(_lbl(duel, "%TauntTitleLabel").text, "TAUNT")
	assert_has(_lbl(duel, "%AbilityTitleLabel").text, L10n.ability_name_by_id(gen1_profile.ability_id))
	var outcome_banner: Control = duel.get_node_or_null("%OutcomeBanner") as Control
	assert_not_null(outcome_banner)
	if outcome_banner != null:
		assert_false(outcome_banner.visible, "OutcomeBanner must be hidden while waiting for player choice")
	var en_bots: Array[String] = ["Aggressor", "Defender", "Provoker"]
	assert_has(en_bots, _lbl(duel, "%OpponentBotStyleLabel").text, "Opponent bot style must be localized to EN")
	_assert_no_raw_keys_in_tree(duel, "DuelScreen (EN)")

	# 5. RulesOverlay (EN).
	_btn(duel, "%RulesButton").pressed.emit()
	assert_true(rules.visible)
	assert_eq(_btn(rules, "%CloseButton").text, "Got it!  [Esc]")
	_assert_no_raw_keys_in_tree(rules, "RulesOverlay (EN)")
	_btn(rules, "%CloseButton").pressed.emit()
	assert_false(rules.visible)

	# 6. Завершаем карьеру -> RetirementScreen (EN) -> Наследие -> Пок. #2 -> HallOfAncestorsScreen (EN).
	var gen1_finished: CareerState = _finish_career_via_ui(main2, duel)
	assert_true(gen1_finished.is_finished())
	assert_eq(_btn(duel, "%RetirementButton").text, "CAREER SUMMARY")
	_btn(duel, "%RetirementButton").pressed.emit()
	assert_eq(main2.get_screen_state(), Main.ScreenState.RETIREMENT)
	assert_eq(_lbl(ret, "%GenerationLabel").text, "#1")
	assert_eq(_lbl(ret, "%HeroNameLabel").text, expected_en_name)
	assert_eq(_lbl(ret, "%TitleLabel").text, L10n.title_text(gen1_finished.title_id, gen1_finished.career_title))
	assert_eq(_lbl(ret, "%EpitaphLabel").text, L10n.epitaph_text(gen1_finished.title_id, gen1_finished.career_epitaph))
	assert_false(_lbl(ret, "%RecommendedReasonLabel").visible, "Decluttered RetirementScreen hides verbose RecommendedReasonLabel")
	assert_eq(_btn(ret, "%ConfirmInheritanceButton").text, "PASS TO HEIR")
	_assert_no_raw_keys_in_tree(ret, "RetirementScreen (EN)")

	_btn(ret, "%ConfirmInheritanceButton").pressed.emit()
	assert_eq(main2.get_screen_state(), Main.ScreenState.BIRTH)
	assert_eq(_lbl(birth, "%GenerationLabel").text, "#2")
	assert_has(_lbl(birth, "%InheritanceLabel").text, "★ ")
	assert_has(_lbl(birth, "%InheritanceLabel").text, expected_en_name)
	assert_has(_lbl(birth, "%InheritanceLabel").text, "→")
	_assert_no_raw_keys_in_tree(birth, "BirthScreen Gen2 (EN)")

	# 7. HallOfAncestorsScreen (EN).
	_btn(birth, "%MenuButton").pressed.emit()
	assert_eq(_btn(menu, "%HallButton").text, "Hall of Ancestors (1)")
	_btn(menu, "%HallButton").pressed.emit()
	assert_eq(main2.get_screen_state(), Main.ScreenState.HALL_OF_ANCESTORS)
	assert_eq(_lbl(hall, "%SummaryLabel").text, "1 gen · ★0 · ◆1")
	assert_eq(_lbl(hall, "%SelectedNameLabel").text, expected_en_name)
	assert_eq(_lbl(hall, "%SelectedGenerationLabel").text, "#1")
	assert_eq(_lbl(hall, "%SelectedTitleLabel").text, L10n.title_text(gen1_finished.title_id, gen1_finished.career_title))
	assert_true(_lbl(hall, "%SelectedPassedPartLabel").text.begins_with("→ "))
	_assert_no_raw_keys_in_tree(hall, "HallOfAncestorsScreen (EN)")


func test_auto_locale_respects_system_locale_and_falls_back_to_en() -> void:
	# При отсутствии settings.json auto следует за локалью ОС: ru_* -> ru, остальные -> en.
	L10n.test_system_locale_override = "en_US"
	var main_en: Main = _mount_auto_main()
	if main_en != null:
		var menu_en: MainMenuScreen = main_en.get_node_or_null("MainMenuScreen") as MainMenuScreen
		assert_eq(L10n.get_active_locale(), L10n.LOCALE_EN)
		assert_eq(_btn(menu_en, "%LanguageButton").text, "EN")
		assert_eq(_btn(menu_en, "%LanguageButton").tooltip_text, "Lang: ENG")
		_free_node_now(main_en)

	L10n.test_system_locale_override = "de_DE"
	var main_de: Main = _mount_auto_main()
	if main_de != null:
		var menu_de: MainMenuScreen = main_de.get_node_or_null("MainMenuScreen") as MainMenuScreen
		assert_eq(L10n.get_active_locale(), L10n.LOCALE_EN, "Non-Russian system locale must fall back to EN")
		assert_eq(_btn(menu_de, "%LanguageButton").text, "EN")
		assert_eq(_btn(menu_de, "%LanguageButton").tooltip_text, "Lang: ENG")
		_free_node_now(main_de)

	L10n.test_system_locale_override = "ru_RU"
	var main_ru: Main = _mount_auto_main()
	if main_ru != null:
		var menu_ru: MainMenuScreen = main_ru.get_node_or_null("MainMenuScreen") as MainMenuScreen
		assert_eq(L10n.get_active_locale(), L10n.LOCALE_RU)
		assert_eq(_btn(menu_ru, "%LanguageButton").text, "RU")
		assert_eq(_btn(menu_ru, "%LanguageButton").tooltip_text, "Язык: РУС")
		_free_node_now(main_ru)
