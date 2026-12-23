extends TestCase
## Юнит-тесты локализации ENG / RUS: L10n (TranslationServer + ID-резолверы) и интеграция Main.
## Контракт: docs/architecture/l10n-contract.md.

var _saved_sys_override: String = ""
var _saved_setting_locale: String = ""
var _saved_server_locale: String = ""
var _registered_translations: Array[Translation] = []
var _temp_save_stores: Array[CareerSaveStore] = []
var _temp_settings_stores: Array[SettingsStore] = []


func before_each() -> void:
	_saved_sys_override = L10n.test_system_locale_override
	_saved_setting_locale = L10n.get_setting_locale()
	_saved_server_locale = TranslationServer.get_locale()
	_registered_translations.clear()
	_temp_save_stores.clear()
	_temp_settings_stores.clear()


func after_each() -> void:
	for tr_res: Translation in _registered_translations:
		L10n.unregister_translation(tr_res)
	_registered_translations.clear()
	for c_store: CareerSaveStore in _temp_save_stores:
		var _e1: Error = c_store.delete_save()
		var _e2: Error = c_store.delete_corrupt_backup()
	_temp_save_stores.clear()
	for s_store: SettingsStore in _temp_settings_stores:
		var _e3: Error = s_store.delete_settings()
	_temp_settings_stores.clear()
	L10n.test_system_locale_override = _saved_sys_override
	var _restored: String = L10n.set_locale(_saved_setting_locale)
	if not _saved_server_locale.is_empty():
		TranslationServer.set_locale(_saved_server_locale)


func _add_temp_translation(locale_code: String, entries: Dictionary) -> Translation:
	var tr_res: Translation = Translation.new()
	tr_res.locale = locale_code
	for key_raw: Variant in entries.keys():
		var key_name: StringName = StringName(str(key_raw))
		var value_str: String = str(entries[key_raw])
		tr_res.add_message(key_name, StringName(value_str))
	L10n.register_translation(tr_res)
	_registered_translations.append(tr_res)
	return tr_res


func _make_isolated_save_path(tag: String) -> String:
	var path: String = "user://test_l10n_main/p%d_%s_career.json" % [OS.get_process_id(), tag]
	var store: CareerSaveStore = CareerSaveStore.new(path)
	var _e1: Error = store.delete_save()
	var _e2: Error = store.delete_corrupt_backup()
	_temp_save_stores.append(store)
	return path


func _make_isolated_settings_path(tag: String) -> String:
	var path: String = "user://test_l10n_main/p%d_%s_settings.json" % [OS.get_process_id(), tag]
	var store: SettingsStore = SettingsStore.new(path)
	var _e1: Error = store.delete_settings()
	_temp_settings_stores.append(store)
	return path


func test_auto_locale_resolution_and_toggle() -> void:
	L10n.test_system_locale_override = "ru_RU"
	assert_eq(L10n.resolve_effective_locale("auto"), L10n.LOCALE_RU)
	assert_eq(L10n.set_locale("auto"), L10n.LOCALE_RU)
	assert_eq(L10n.get_setting_locale(), L10n.LOCALE_AUTO)
	assert_eq(L10n.get_active_locale(), L10n.LOCALE_RU)

	L10n.test_system_locale_override = "en_US"
	assert_eq(L10n.set_locale("auto"), L10n.LOCALE_EN)
	assert_eq(L10n.get_active_locale(), L10n.LOCALE_EN)

	L10n.test_system_locale_override = "de-DE"
	assert_eq(L10n.set_locale("auto"), L10n.LOCALE_EN, "Non-ru OS locale must resolve to 'en'")

	# Явный выбор перебивает системную локаль.
	assert_eq(L10n.set_locale("ru"), L10n.LOCALE_RU)
	assert_eq(L10n.get_setting_locale(), L10n.LOCALE_RU)
	assert_eq(L10n.toggle_locale(), L10n.LOCALE_EN)
	assert_eq(L10n.get_setting_locale(), L10n.LOCALE_EN)
	assert_eq(L10n.toggle_locale(), L10n.LOCALE_RU)

	# Некорректный код нормализуется в "auto".
	assert_eq(L10n.normalize_setting_locale("jp"), L10n.LOCALE_AUTO)


func test_t_and_tf_use_translation_server_and_fallback_when_missing() -> void:
	var _tr_ru: Translation = _add_temp_translation("ru", {
		"UI_TEST_RULES": "Правила",
		"UI_TEST_SUMMARY": "Поколений: %d · Чемпионов: %d",
	})
	var _tr_en: Translation = _add_temp_translation("en", {
		"UI_TEST_RULES": "Rules",
		"UI_TEST_SUMMARY": "Generations: %d · Champions: %d",
	})

	var _l1: String = L10n.set_locale("ru")
	assert_eq(L10n.t(&"UI_TEST_RULES", "Fallback"), "Правила")
	assert_eq(L10n.tf(&"UI_TEST_SUMMARY", [4, 2], "Fallback %d %d"), "Поколений: 4 · Чемпионов: 2")

	var _l2: String = L10n.set_locale("en")
	assert_eq(L10n.t(&"UI_TEST_RULES", "Fallback"), "Rules")
	assert_eq(L10n.tf(&"UI_TEST_SUMMARY", [4, 2], "Fallback %d %d"), "Generations: 4 · Champions: 2")

	# Отсутствующий ключ безопасно возвращает fallback или имя ключа.
	assert_eq(L10n.t(&"UI_NONEXISTENT_KEY_XYZ", "Безопасный запасной текст"), "Безопасный запасной текст")
	assert_eq(L10n.t(&"UI_NONEXISTENT_KEY_XYZ"), "UI_NONEXISTENT_KEY_XYZ")


func test_domain_and_tres_id_resolvers_cover_parts_abilities_passives_bots_titles_and_reasons() -> void:
	var cfg: BalanceConfig = BalanceConfig.new()
	var catalog: DwarfPartCatalog = DwarfPartCatalog.create_default_stage2_catalog(cfg)
	var head: DwarfPartDefinition = catalog.find_part(&"head_bucket")
	var torso: DwarfPartDefinition = catalog.find_part(&"torso_blacksmith")

	var _tr_en: Translation = _add_temp_translation("en", {
		"PART_TORSO_BLACKSMITH_NAME": "Bonebreaker Smith",
		"PART_TORSO_BLACKSMITH_DESC": "Heavy guard-breaking brawler",
		"ABILITY_THROWING_AXE_NAME": "Throwing Axe",
		"ABILITY_THROWING_AXE_SHORT": "Axe",
		"ABILITY_THROWING_AXE_DESC": "12 dmg, pierces guard",
		"PASSIVE_THICK_SKULL_NAME": "Thick Skull",
		"PASSIVE_THICK_SKULL_DESC": "-2 incoming mental dmg (min 1)",
		"PASSIVE_THICK_SKULL_SHORT": "-2 mnt dmg",
		"BOT_AGGRESSOR_NAME": "Aggressor",
		"BOT_RANDOM_NAME": "Random",
		"TITLE_UNDEFEATED_CHAMPION": "Undefeated Tavern Champion",
		"EPITAPH_UNDEFEATED_CHAMPION": "Three fights, three wins — not a scratch!",
		"RECOMMEND_STYLE_TORSO": "★ Signature part: carried with strikes and specials",
		"REASON_KO": "Knockout!",
		"UI_SLOT_TORSO": "Torso",
		"UI_SLOT_TORSO_UPPER": "TORSO",
		"UI_ACTION_STRIKE": "Strike",
		"UI_CALLOUT_STRIKE": "STRIKE",
	})

	var _l_en: String = L10n.set_locale("en")
	assert_eq(L10n.part_name(torso), "Bonebreaker Smith")
	assert_eq(L10n.part_name_by_id(&"torso_blacksmith", catalog), "Bonebreaker Smith")
	assert_eq(L10n.part_desc(torso), "Heavy guard-breaking brawler")
	assert_eq(L10n.ability_name(torso.ability), "Throwing Axe")
	assert_eq(L10n.ability_short_name(CombatActions.THROWING_AXE), "Axe")
	assert_eq(L10n.ability_desc(torso.ability), "12 dmg, pierces guard")
	assert_eq(L10n.passive_name(head), "Thick Skull")
	assert_eq(L10n.passive_desc(head), "-2 incoming mental dmg (min 1)")
	assert_eq(L10n.passive_short(CombatPassives.THICK_SKULL), "-2 mnt dmg")
	assert_eq(L10n.bot_name(&"bot_aggressor"), "Aggressor")
	assert_eq(L10n.bot_name(&"random_bot"), "Random")
	assert_eq(L10n.title_text(CareerEvaluator.TITLE_UNDEFEATED_CHAMPION, "Fallback"), "Undefeated Tavern Champion")
	assert_eq(L10n.epitaph_text(CareerEvaluator.TITLE_UNDEFEATED_CHAMPION, "Fallback"), "Three fights, three wins — not a scratch!")
	assert_eq(L10n.recommend_reason_text(CareerService.REASON_STYLE_TORSO), "★ Signature part: carried with strikes and specials")
	assert_eq(L10n.finish_reason_text(DuelState.EndReason.KO, DuelState.Outcome.WINNER_A), "Knockout!")
	assert_eq(L10n.slot_name(DwarfSlots.TORSO), "Torso")
	assert_eq(L10n.slot_name(DwarfSlots.TORSO, true), "TORSO")
	assert_eq(L10n.action_name(CombatActions.STRIKE), "Strike")
	assert_eq(L10n.action_callout(CombatActions.STRIKE), "STRIKE")

	# Без перевода для "ru" резолверы безопасно откатываются на поля .tres и русские дефолты.
	var _l_ru: String = L10n.set_locale("ru")
	assert_eq(L10n.part_name(torso), "Кузнец-костолом")
	assert_eq(L10n.ability_name(torso.ability), "Метательный топор")
	assert_eq(L10n.passive_name(head), "Толстолобый")
	assert_eq(L10n.bot_name(&"bot_aggressor"), "Агрессор")
	assert_eq(L10n.bot_name(&"random_bot"), "Случайный")
	assert_eq(L10n.finish_reason_text(DuelState.EndReason.DOUBLE_KO, DuelState.Outcome.DRAW), "Обоюдный нокаут!")
	assert_eq(L10n.slot_name(DwarfSlots.HEAD), "Голова")


func test_dwarf_display_name_translates_first_name_and_multiword_epithet_preserving_custom_names() -> void:
	var _tr_en: Translation = _add_temp_translation("en", {
		"NAME_FIRST_TORVALD": "Torvald",
		"NAME_FIRST_BRIN": "Brin",
		"NAME_EPITHET_BONEBREAKER": "Bonebreaker",
		"NAME_EPITHET_IRON_FIST": "Iron Fist",
		"NAME_EPITHET_SLIPPERED": "the Slippered",
	})

	var _l_en: String = L10n.set_locale("en")
	assert_eq(L10n.dwarf_display_name("Торвальд"), "Torvald")
	assert_eq(L10n.dwarf_display_name("Торвальд Костолом"), "Torvald Bonebreaker")
	assert_eq(L10n.dwarf_display_name("Торвальд Железный Кулак"), "Torvald Iron Fist")
	assert_eq(L10n.dwarf_display_name("Брин В Тапках"), "Brin the Slippered")
	assert_eq(L10n.dwarf_display_name("CustomHero 42"), "CustomHero 42", "Unknown custom names must stay intact")
	assert_eq(L10n.dwarf_display_name(""), "")


func test_main_persists_locale_across_restart_and_dynasty_reset() -> void:
	var save_file: String = _make_isolated_save_path("locale_flow")
	var settings_file: String = _make_isolated_settings_path("locale_flow")
	var packed: PackedScene = ResourceLoader.load("res://src/main.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return

	L10n.test_system_locale_override = "ru_RU"

	var main_node: Main = packed.instantiate() as Main
	main_node.forced_mode = Main.AppMode.AUTO
	main_node.save_path = save_file
	main_node.settings_path = settings_file
	main_node.persistence_enabled = true
	add_child_auto_free(main_node)

	assert_eq(main_node.get_locale_setting(), L10n.LOCALE_AUTO)
	assert_eq(main_node.get_active_locale(), L10n.LOCALE_RU)
	assert_false(FileAccess.file_exists(settings_file), "Boot must not write settings.json until user toggles")

	var toggled: String = main_node.toggle_locale()
	assert_eq(toggled, L10n.LOCALE_EN)
	assert_eq(main_node.get_locale_setting(), L10n.LOCALE_EN)
	assert_eq(main_node.get_active_locale(), L10n.LOCALE_EN)
	assert_eq(TranslationServer.get_locale(), L10n.LOCALE_EN)
	assert_true(FileAccess.file_exists(settings_file), "toggle_locale must persist settings.json")

	# Сброс династии не должен сбрасывать выбранный язык.
	main_node.start_new_dynasty(2026)
	assert_eq(main_node.get_locale_setting(), L10n.LOCALE_EN)
	assert_eq(main_node.get_active_locale(), L10n.LOCALE_EN)

	# Перезапуск Main восстанавливает сохранённый язык 'en' даже при системной локали ru_RU.
	var restarted: Main = packed.instantiate() as Main
	restarted.forced_mode = Main.AppMode.AUTO
	restarted.save_path = save_file
	restarted.settings_path = settings_file
	restarted.persistence_enabled = true
	add_child_auto_free(restarted)

	assert_eq(restarted.get_locale_setting(), L10n.LOCALE_EN)
	assert_eq(restarted.get_active_locale(), L10n.LOCALE_EN)
	assert_eq(TranslationServer.get_locale(), L10n.LOCALE_EN)


func test_stage5b_abilities_passives_epithets_and_insufficient_hp_reason() -> void:
	var _tr_en: Translation = _add_temp_translation("en", {
		"ABILITY_HEADBUTT_NAME": "Headbutt",
		"ABILITY_HEADBUTT_SHORT": "Headbutt",
		"ABILITY_HEADBUTT_DESC": "24 dmg for 8 HP, beats Strike",
		"ABILITY_ANCESTRAL_ROAST_NAME": "Ancestral Roast",
		"ABILITY_ANCESTRAL_ROAST_SHORT": "Roast",
		"ABILITY_ANCESTRAL_ROAST_DESC": "18 mnt & -15 SP, breaks Stance",
		"PASSIVE_CANDLE_FOCUS_NAME": "Candle Focus",
		"PASSIVE_CANDLE_FOCUS_SHORT": "+3 SP low-SP",
		"PASSIVE_ROYAL_BOAST_NAME": "Royal Boast",
		"PASSIVE_ROYAL_BOAST_SHORT": "+2 in Rage",
		"PASSIVE_OPENING_LUNGE_NAME": "First Lunge",
		"PASSIVE_OPENING_LUNGE_SHORT": "+5 phys R1",
		"PASSIVE_GRIT_GUARD_NAME": "Stubborn Grit",
		"PASSIVE_GRIT_GUARD_SHORT": "+3 interrupt",
		"UI_CALLOUT_HEADBUTT": "HEADBUTT",
		"UI_CALLOUT_ANCESTRAL_ROAST": "ROAST",
		"UI_DUEL_BTN_NO_HP": "Too low HP (needs > %d HP)",
		"NAME_FIRST_TORVALD": "Torvald",
		"NAME_FIRST_BRIN": "Brin",
		"NAME_EPITHET_BRUISER": "the Bruiser",
		"NAME_EPITHET_CHAINFIST": "Chainfist",
		"NAME_EPITHET_TAVERN_KING": "Tavern King",
		"NAME_EPITHET_HIGHLANDER": "Highlander",
	})

	# 1. Проверка английских переводов 5x5x5.
	var _l_en: String = L10n.set_locale("en")
	assert_eq(L10n.ability_name_by_id(CombatActions.HEADBUTT), "Headbutt")
	assert_eq(L10n.ability_short_name(CombatActions.HEADBUTT), "Headbutt")
	assert_eq(L10n.ability_desc_by_id(CombatActions.HEADBUTT), "24 dmg for 8 HP, beats Strike")
	assert_eq(L10n.ability_name_by_id(CombatActions.ANCESTRAL_ROAST), "Ancestral Roast")
	assert_eq(L10n.ability_short_name(CombatActions.ANCESTRAL_ROAST), "Roast")
	assert_eq(L10n.action_name(CombatActions.HEADBUTT), "Headbutt")
	assert_eq(L10n.action_name(CombatActions.ANCESTRAL_ROAST), "Roast")
	assert_eq(L10n.action_callout(CombatActions.HEADBUTT), "HEADBUTT")
	assert_eq(L10n.action_callout(CombatActions.ANCESTRAL_ROAST), "ROAST")
	assert_eq(L10n.passive_name_by_id(CombatPassives.CANDLE_FOCUS), "Candle Focus")
	assert_eq(L10n.passive_short(CombatPassives.ROYAL_BOAST), "+2 in Rage")
	assert_eq(L10n.passive_short(CombatPassives.OPENING_LUNGE), "+5 phys R1")
	assert_eq(L10n.passive_short(CombatPassives.GRIT_GUARD), "+3 interrupt")
	assert_eq(L10n.ability_unavailable_text(RoundResult.ERR_INSUFFICIENT_HP, 8), "Too low HP (needs > 8 HP)")
	assert_eq(L10n.dwarf_display_name("Торвальд Буян"), "Torvald the Bruiser")
	assert_eq(L10n.dwarf_display_name("Торвальд Цепной Кулак"), "Torvald Chainfist")
	assert_eq(L10n.dwarf_display_name("Брин Король Кабака"), "Brin Tavern King")
	assert_eq(L10n.dwarf_display_name("Брин Горец"), "Brin Highlander")

	# 2. Проверка русских fallback-ов без зарегистрированных 5B ключей в ru.
	var _l_ru: String = L10n.set_locale("ru")
	assert_eq(L10n.ability_name_by_id(CombatActions.HEADBUTT), "Удар головой")
	assert_eq(L10n.ability_short_name(CombatActions.HEADBUTT), "Таран")
	assert_eq(L10n.ability_name_by_id(CombatActions.ANCESTRAL_ROAST), "Проклятие предков")
	assert_eq(L10n.ability_short_name(CombatActions.ANCESTRAL_ROAST), "Проклятие")
	assert_eq(L10n.action_callout(CombatActions.HEADBUTT), "ТАРАН")
	assert_eq(L10n.action_callout(CombatActions.ANCESTRAL_ROAST), "ПРОКЛЯТИЕ")
	assert_eq(L10n.passive_name_by_id(CombatPassives.CANDLE_FOCUS), "Свет свечи")
	assert_eq(L10n.passive_short(CombatPassives.CANDLE_FOCUS), "+3 SP при <20")
	assert_eq(L10n.passive_short(CombatPassives.GRIT_GUARD), "+3 прерыв.")
	assert_eq(L10n.ability_unavailable_text(RoundResult.ERR_INSUFFICIENT_HP, 8), "Мало HP (нужно > 8 HP)")

	# 3. Все 30 канонических прозвищ из GhostCodec.EPITHETS[1..30] покрыты таблицей L10n.EPITHET_KEYS.
	for idx: int in range(1, GhostCodec.EPITHETS.size()):
		var epithet: String = GhostCodec.EPITHETS[idx]
		assert_true(
			L10n.EPITHET_KEYS.has(epithet),
			"L10n.EPITHET_KEYS must cover GhostCodec epithet '%s' (idx=%d)" % [epithet, idx]
		)
