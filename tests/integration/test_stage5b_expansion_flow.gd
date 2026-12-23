extends TestCase
## Сквозные интеграционные тесты расширения контента 5x5x5 = 125 комбинаций (Stage 5B, v0.7-expansion):
## загрузка всех 20 PNG спрайтов (512x512) и 125 профилей через DwarfView.apply_profile,
## append-only совместимость каталога (индексы 0..2 и 3..4) и 0 BP бюджет,
## сквозной бой с headbutt на DuelScreen (показ цены 8 HP, 1-тап, дизейбл ERR_INSUFFICIENT_HP),
## сквозной бой с ancestral_roast (пробитие stone_stance, сжигание 15 SP) + все 12 SFX в headless,
## GhostCodec DC1- roundtrip (32 символа) через UI для новых билдов 3..4 в RU и EN без сырых ключей.
## Источники: docs/gdd/stage5b-content-expansion.md, docs/architecture/stage5b-expansion-notes.md.

const MAIN_SCENE_PATH: String = "res://src/main.tscn"
const DWARF_VIEW_SCENE_PATH: String = "res://src/presentation/views/dwarf_view.tscn"
const VARIATION_BALANCE_PATH: String = "res://content/balance/variation_balance.tres"
const PART_CATALOG_PATH: String = "res://content/parts/dwarf_part_catalog.tres"

const TEST_CAREER_SAVE_PATH: String = "user://test_stage5b_expansion_career.json"
const TEST_SETTINGS_SAVE_PATH: String = "user://test_stage5b_expansion_settings.json"

const NEW_STAGE5B_ABILITY_PATHS: Array[String] = [
	"res://content/abilities/headbutt.tres",
	"res://content/abilities/ancestral_roast.tres",
]

const NEW_STAGE5B_PART_PATHS: Array[String] = [
	"res://content/parts/head/head_miner.tres",
	"res://content/parts/head/head_crown.tres",
	"res://content/parts/torso/torso_berserker.tres",
	"res://content/parts/torso/torso_skald.tres",
	"res://content/parts/legs/legs_spring_boots.tres",
	"res://content/parts/legs/legs_kilt.tres",
]

const ALL_20_SPRITE_PATHS: Array[String] = [
	# Stage 2 (12 PNG)
	"res://assets/dwarves/parts/head/head_bucket.png",
	"res://assets/dwarves/parts/head/head_bard.png",
	"res://assets/dwarves/parts/head/head_horned.png",
	"res://assets/dwarves/parts/torso/torso_blacksmith_torso.png",
	"res://assets/dwarves/parts/torso/torso_blacksmith_front_arm.png",
	"res://assets/dwarves/parts/torso/torso_brewer_torso.png",
	"res://assets/dwarves/parts/torso/torso_brewer_front_arm.png",
	"res://assets/dwarves/parts/torso/torso_bouncer_torso.png",
	"res://assets/dwarves/parts/torso/torso_bouncer_front_arm.png",
	"res://assets/dwarves/parts/legs/legs_iron_boots.png",
	"res://assets/dwarves/parts/legs/legs_slippers.png",
	"res://assets/dwarves/parts/legs/legs_pegleg.png",
	# Stage 5B (8 PNG)
	"res://assets/dwarves/parts/head/head_miner.png",
	"res://assets/dwarves/parts/head/head_crown.png",
	"res://assets/dwarves/parts/torso/torso_berserker_torso.png",
	"res://assets/dwarves/parts/torso/torso_berserker_front_arm.png",
	"res://assets/dwarves/parts/torso/torso_skald_torso.png",
	"res://assets/dwarves/parts/torso/torso_skald_front_arm.png",
	"res://assets/dwarves/parts/legs/legs_spring_boots.png",
	"res://assets/dwarves/parts/legs/legs_kilt.png",
]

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


func _mount_main(mode: int = Main.AppMode.AUTO, persistence: bool = true) -> Main:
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
	main_node.forced_mode = mode
	main_node.persistence_enabled = persistence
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


func _make_key_press(keycode: Key) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	ev.echo = false
	return ev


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


func _play_single_duel(main_node: Main, duel_screen: DuelScreen) -> void:
	var controller: DuelController = main_node.get_duel_controller()
	var config: BalanceConfig = main_node.get_balance_config()
	var strike_btn: Button = _btn(duel_screen, "%StrikeButton")
	var guard_btn: Button = _btn(duel_screen, "%GuardButton")
	var taunt_btn: Button = _btn(duel_screen, "%TauntButton")
	var ability_btn: Button = _btn(duel_screen, "%AbilityButton")

	var pres_step: float = config.presentation_timeout_sec + 0.05
	var iters: int = 0
	var max_iters: int = config.max_rounds + 2
	while controller.get_phase() != DuelController.Phase.FINISHED and iters < max_iters:
		assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
		if ability_btn.visible and not ability_btn.disabled:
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


func test_all_20_part_sprites_and_125_combinations_load_via_dwarf_view_apply_profile() -> void:
	# 1. Все 20 PNG спрайтов (12 Stage 2 + 8 Stage 5B) существуют и имеют размер 512x512.
	assert_eq(ALL_20_SPRITE_PATHS.size(), 20)
	for sprite_path: String in ALL_20_SPRITE_PATHS:
		assert_true(ResourceLoader.exists(sprite_path), "Sprite must exist: %s" % sprite_path)
		var tex_res: Resource = ResourceLoader.load(sprite_path)
		assert_true(tex_res is Texture2D, "Sprite must load as Texture2D: %s" % sprite_path)
		if tex_res is Texture2D:
			var tex: Texture2D = tex_res as Texture2D
			assert_eq(tex.get_width(), 512, "Sprite width must be 512px: %s" % sprite_path)
			assert_eq(tex.get_height(), 512, "Sprite height must be 512px: %s" % sprite_path)

	# 2. Все 8 новых .tres (2 активки + 6 частей) и append-only каталог 5x5x5.
	for ab_path: String in NEW_STAGE5B_ABILITY_PATHS:
		assert_true(ResourceLoader.exists(ab_path), "Stage 5B ability must exist: %s" % ab_path)
		var ab_res: Resource = ResourceLoader.load(ab_path)
		assert_true(ab_res is AbilityDefinition, "Must load as AbilityDefinition: %s" % ab_path)

	for part_path: String in NEW_STAGE5B_PART_PATHS:
		assert_true(ResourceLoader.exists(part_path), "Stage 5B part must exist: %s" % part_path)
		var part_res: Resource = ResourceLoader.load(part_path)
		assert_true(part_res is DwarfPartDefinition, "Must load as DwarfPartDefinition: %s" % part_path)
		if part_res is DwarfPartDefinition:
			var part: DwarfPartDefinition = part_res as DwarfPartDefinition
			assert_true(part.is_valid(), "Stage 5B part must be valid: %s" % part_path)
			assert_true(ResourceLoader.exists(part.sprite_path), "Part sprite must exist: %s" % part.sprite_path)
			if part.slot == DwarfSlots.TORSO:
				assert_not_null(part.ability, "Torso part must link AbilityDefinition: %s" % part_path)
				assert_true(
					ResourceLoader.exists(part.front_arm_sprite_path),
					"Torso front_arm sprite must exist: %s" % part.front_arm_sprite_path
				)

	var config: BalanceConfig = ResourceLoader.load(VARIATION_BALANCE_PATH) as BalanceConfig
	var catalog: DwarfPartCatalog = ResourceLoader.load(PART_CATALOG_PATH) as DwarfPartCatalog
	assert_not_null(config)
	assert_not_null(catalog)
	if config == null or catalog == null:
		return

	assert_eq(config.abilities.size(), 5, "variation_balance.tres must register all 5 abilities")
	assert_true(catalog.is_complete())
	assert_eq(catalog.heads.size(), 5)
	assert_eq(catalog.torsos.size(), 5)
	assert_eq(catalog.legs.size(), 5)

	# Строгий инвариант append-only (0..2 прежние, 3..4 новые).
	assert_eq(catalog.heads[0].part_id, &"head_bucket")
	assert_eq(catalog.heads[1].part_id, &"head_bard")
	assert_eq(catalog.heads[2].part_id, &"head_horned")
	assert_eq(catalog.heads[3].part_id, &"head_miner")
	assert_eq(catalog.heads[4].part_id, &"head_crown")

	assert_eq(catalog.torsos[0].part_id, &"torso_blacksmith")
	assert_eq(catalog.torsos[1].part_id, &"torso_brewer")
	assert_eq(catalog.torsos[2].part_id, &"torso_bouncer")
	assert_eq(catalog.torsos[3].part_id, &"torso_berserker")
	assert_eq(catalog.torsos[4].part_id, &"torso_skald")

	assert_eq(catalog.legs[0].part_id, &"legs_iron_boots")
	assert_eq(catalog.legs[1].part_id, &"legs_slippers")
	assert_eq(catalog.legs[2].part_id, &"legs_pegleg")
	assert_eq(catalog.legs[3].part_id, &"legs_spring_boots")
	assert_eq(catalog.legs[4].part_id, &"legs_kilt")

	# 3. Загрузка всех 125 профилей через DwarfView.apply_profile без фолбэка на заглушки.
	var view_scene: PackedScene = ResourceLoader.load(DWARF_VIEW_SCENE_PATH) as PackedScene
	assert_not_null(view_scene)
	if view_scene == null:
		return
	var dwarf_view: DwarfView = view_scene.instantiate() as DwarfView
	assert_not_null(dwarf_view)
	add_child_auto_free(dwarf_view)

	var legs_ph: Node2D = dwarf_view.get_node_or_null("BodyRig/LegsPivot/LegsPlaceholder") as Node2D
	var torso_ph: Node2D = dwarf_view.get_node_or_null("BodyRig/TorsoPivot/TorsoPlaceholder") as Node2D
	var head_ph: Node2D = dwarf_view.get_node_or_null("BodyRig/TorsoPivot/HeadPivot/HeadPlaceholder") as Node2D
	var arm_ph: Node2D = dwarf_view.get_node_or_null("BodyRig/TorsoPivot/FrontArmPivot/FrontArmPlaceholder") as Node2D

	var all_profiles: Array[DwarfProfile] = DwarfGenerator.generate_all_combinations(catalog, config)
	assert_eq(all_profiles.size(), 125, "5x5x5 catalog must generate exactly 125 profiles")

	var min_hp: int = 999
	var max_hp: int = 0
	for profile: DwarfProfile in all_profiles:
		min_hp = mini(min_hp, profile.stats.max_hp)
		max_hp = maxi(max_hp, profile.stats.max_hp)
		dwarf_view.apply_profile(profile)
		_assert_dwarf_sprites_loaded(dwarf_view, profile.display_name)
		assert_false(legs_ph.visible)
		assert_false(torso_ph.visible)
		assert_false(head_ph.visible)
		assert_false(arm_ph.visible)

	assert_eq(min_hp, 63, "Minimum HP across 125 builds must be 63")
	assert_eq(max_hp, 87, "Maximum HP across 125 builds must be 87")


func test_headbutt_duel_screen_shows_hp_cost_1tap_works_and_disables_on_insufficient_hp() -> void:
	var main_node: Main = _mount_main(Main.AppMode.VARIATION, false)
	if main_node == null:
		return

	var screen: DuelScreen = main_node.get_node_or_null("DuelScreen") as DuelScreen
	var controller: DuelController = main_node.get_duel_controller()
	var catalog: DwarfPartCatalog = main_node.get_part_catalog()
	var config: BalanceConfig = main_node.get_balance_config()
	if screen == null or controller == null or catalog == null or config == null:
		return

	# Часть 1: Фикстура 1 (headbutt + legs_spring_boots vs strike в Раунде 1), цена "8 HP · 1/1" и 1-тап.
	var bruiser_prof: DwarfProfile = DwarfGenerator.build_profile(
		catalog.find_part(&"head_horned"),
		catalog.find_part(&"torso_berserker"),
		catalog.find_part(&"legs_spring_boots"),
		config,
		"Гримнир Буян"
	)
	var striker_prof: DwarfProfile = DwarfGenerator.build_profile(
		catalog.find_part(&"head_horned"),
		catalog.find_part(&"torso_blacksmith"),
		catalog.find_part(&"legs_pegleg"),
		config,
		"Торвальд Кузнец"
	)
	controller.start_duel_from_profiles(
		bruiser_prof,
		striker_prof,
		config,
		FixedActionBotStrategy.always_strike(),
		8101,
		"stage5b_headbutt_1tap"
	)

	var ability_btn: Button = _btn(screen, "%AbilityButton")
	var ability_title_lbl: Label = _lbl(screen, "%AbilityTitleLabel")
	var ability_cost_lbl: Label = _lbl(screen, "%AbilityCostLabel")
	var ability_desc_lbl: Label = _lbl(screen, "%AbilityDescLabel")
	var outcome_title_lbl: Label = _lbl(screen, "%OutcomeTitleLabel")
	var outcome_detail_lbl: Label = _lbl(screen, "%OutcomeDetailLabel")
	var taunt_btn: Button = _btn(screen, "%TauntButton")
	var pres_step: float = config.presentation_timeout_sec + 0.05

	assert_true(ability_btn.visible)
	assert_false(ability_btn.disabled)
	assert_has(ability_title_lbl.text, "[4]")
	assert_has(ability_title_lbl.text, "Удар головой")
	assert_eq(ability_cost_lbl.text, "8 HP · 1/1", "Headbutt button must show HP cost instead of SP")
	_assert_dwarf_sprites_loaded(screen.get_node_or_null("%PlayerDwarf") as DwarfView, "Headbutt PlayerDwarf")
	_assert_no_raw_keys_in_tree(screen, "DuelScreen headbutt R1 RU")

	# 1-тап по кнопке Удар головой -> немедленный резолв Раунда 1.
	ability_btn.pressed.emit()
	assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)
	assert_true(ability_btn.disabled)

	var r1_state: DuelState = controller.get_state()
	var r1_results: Array[RoundResult] = controller.get_round_results()
	assert_eq(r1_state.history.size(), 1)
	assert_eq(r1_results.size(), 1)
	var r1_entry: RoundHistoryEntry = r1_state.history[0]
	var r1: RoundResult = r1_results[0]
	assert_eq(r1_entry.action_a, CombatActions.HEADBUTT)
	assert_eq(r1_entry.action_b, CombatActions.STRIKE)
	assert_eq(r1_entry.summary_code, CombatResolver.SUMMARY_HEADBUTT_OVERPOWER)
	assert_eq(r1_state.fighter_a.ability_charges, 0)
	assert_eq(r1_state.fighter_a.hp, 60, "79 - 8 self - floor(22/2) = 60 HP")
	assert_eq(r1_state.fighter_b.hp, 42, "71 - (24 + 5 opening_lunge) = 42 HP")
	assert_has(outcome_title_lbl.text, "Удар головой проломил атаку")
	assert_has(outcome_detail_lbl.text, "Первый выпад +5")
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r1), AudioSfxManager.SFX_HEADBUTT)
	_assert_no_raw_keys_in_tree(screen, "DuelScreen headbutt outcome RU")

	# Раунд 2: заряд исчерпан -> кнопка отключена (ERR_NO_ABILITY_CHARGES).
	controller.step_time(pres_step)
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(controller.get_player_ability_unavailable_reason(), RoundResult.ERR_NO_ABILITY_CHARGES)
	assert_true(ability_btn.disabled)

	# Часть 2: Опускаем HP игрока с неиспользованным зарядом headbutt до 3 HP (<= 8 HP) -> ERR_INSUFFICIENT_HP.
	var fragile_bruiser: DwarfProfile = DwarfGenerator.build_profile(
		catalog.find_part(&"head_crown"),
		catalog.find_part(&"torso_berserker"),
		catalog.find_part(&"legs_spring_boots"),
		config,
		"Кнуд Буян"
	)
	var heavy_striker: DwarfProfile = DwarfGenerator.build_profile(
		catalog.find_part(&"head_miner"),
		catalog.find_part(&"torso_blacksmith"),
		catalog.find_part(&"legs_slippers"),
		config,
		"Дургин Рудокоп"
	)
	assert_eq(fragile_bruiser.stats.max_hp, 75)
	assert_eq(heavy_striker.stats.strength, 24)

	controller.start_duel_from_profiles(
		fragile_bruiser,
		heavy_striker,
		config,
		FixedActionBotStrategy.always_strike(),
		8102,
		"stage5b_headbutt_low_hp"
	)

	# 3 раунда подставляем Насмешку под Удар (24 урона x 3 = 72 урона -> остаётся ровно 3 HP).
	for _r: int in range(3):
		assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
		taunt_btn.pressed.emit()
		assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)
		controller.step_time(pres_step)

	var low_hp_state: DuelState = controller.get_state()
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(low_hp_state.round_index, 4)
	assert_eq(low_hp_state.fighter_a.hp, 3, "Player must be at 3 HP (<= 8 HP threshold) with charge intact")
	assert_eq(low_hp_state.fighter_a.ability_charges, 1)
	assert_eq(
		controller.get_player_ability_unavailable_reason(),
		RoundResult.ERR_INSUFFICIENT_HP,
		"Headbutt must be unavailable with ERR_INSUFFICIENT_HP when HP <= 8"
	)
	assert_true(ability_btn.disabled, "Headbutt button must be disabled when HP <= 8")
	assert_eq(ability_cost_lbl.text, "8 HP · 1/1")
	assert_eq(ability_desc_lbl.text, "Мало HP (нужно > 8 HP)")
	_assert_no_raw_keys_in_tree(screen, "DuelScreen headbutt low HP RU")

	# Ни клик, ни хоткей 4 не срабатывают при ERR_INSUFFICIENT_HP.
	ability_btn.pressed.emit()
	screen._unhandled_input(_make_key_press(KEY_4))
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(controller.get_state().history.size(), 3)

	# Проверяем локализацию ошибки ERR_INSUFFICIENT_HP в EN.
	var _loc_en: String = L10n.set_locale(L10n.LOCALE_EN)
	screen.refresh_localization()
	assert_eq(ability_desc_lbl.text, "Too low HP (needs > 8 HP)")
	assert_has(ability_title_lbl.text, "Headbutt")
	_assert_no_raw_keys_in_tree(screen, "DuelScreen headbutt low HP EN")


func test_ancestral_roast_pierces_stone_stance_drains_sp_and_all_12_sfx_play_headless() -> void:
	var main_node: Main = _mount_main(Main.AppMode.VARIATION, false)
	if main_node == null:
		return

	var screen: DuelScreen = main_node.get_node_or_null("DuelScreen") as DuelScreen
	var controller: DuelController = main_node.get_duel_controller()
	var catalog: DwarfPartCatalog = main_node.get_part_catalog()
	var config: BalanceConfig = main_node.get_balance_config()
	var sfx: AudioSfxManager = main_node.get_audio_sfx_manager()
	if screen == null or controller == null or catalog == null or config == null or sfx == null:
		return

	var skald_prof: DwarfProfile = DwarfGenerator.build_profile(
		catalog.find_part(&"head_crown"),
		catalog.find_part(&"torso_skald"),
		catalog.find_part(&"legs_kilt"),
		config,
		"Ульфрик Трубач"
	)
	var bouncer_prof: DwarfProfile = DwarfGenerator.build_profile(
		catalog.find_part(&"head_bucket"),
		catalog.find_part(&"torso_bouncer"),
		catalog.find_part(&"legs_pegleg"),
		config,
		"Брин Вышибала"
	)
	var stone_bot: FixedActionBotStrategy = FixedActionBotStrategy.new(
		CombatActions.STONE_STANCE,
		CombatActions.GUARD,
		&"always_stone_stance"
	)
	controller.start_duel_from_profiles(
		skald_prof,
		bouncer_prof,
		config,
		stone_bot,
		8103,
		"stage5b_roast_vs_stone"
	)

	var ability_btn: Button = _btn(screen, "%AbilityButton")
	var ability_title_lbl: Label = _lbl(screen, "%AbilityTitleLabel")
	var ability_cost_lbl: Label = _lbl(screen, "%AbilityCostLabel")
	var outcome_title_lbl: Label = _lbl(screen, "%OutcomeTitleLabel")

	assert_true(ability_btn.visible)
	assert_false(ability_btn.disabled)
	assert_has(ability_title_lbl.text, "Проклятие предков")
	assert_eq(ability_cost_lbl.text, "10 SP · 1/1")
	_assert_dwarf_sprites_loaded(screen.get_node_or_null("%PlayerDwarf") as DwarfView, "Skald PlayerDwarf")
	_assert_no_raw_keys_in_tree(screen, "DuelScreen roast R1 RU")

	# 1-тап Проклятие предков против Каменной стойки: пробивает Стойку и сжигает 15 SP без блок-бонуса!
	ability_btn.pressed.emit()
	assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)

	var r1_state: DuelState = controller.get_state()
	var r1_results: Array[RoundResult] = controller.get_round_results()
	assert_eq(r1_state.history.size(), 1)
	assert_eq(r1_results.size(), 1)
	var r1_entry: RoundHistoryEntry = r1_state.history[0]
	var r1: RoundResult = r1_results[0]
	assert_eq(r1_entry.action_a, CombatActions.ANCESTRAL_ROAST)
	assert_eq(r1_entry.action_b, CombatActions.STONE_STANCE)
	assert_eq(r1_entry.summary_code, CombatResolver.SUMMARY_ROAST_PIERCES_STONE)
	assert_eq(r1_state.fighter_a.ability_charges, 0)
	assert_eq(r1_state.fighter_b.ability_charges, 0, "Opponent must spend Stone Stance charge")
	assert_eq(
		r1_state.fighter_b.hp,
		bouncer_prof.stats.max_hp - 16,
		"Ancestral Roast deals 18 - 2 (thick_skull) = 16 mental damage through Stone Stance"
	)
	assert_eq(
		r1_state.fighter_b.stamina,
		30,
		"Opponent SP: 40 - 15 (roast drain) + 5 (base regen, no guard bonus) = 30 SP"
	)
	assert_eq(r1_state.fighter_a.stamina, 35, "Player SP: 40 - 10 + 5 = 35 SP")
	assert_has(outcome_title_lbl.text, "Проклятие предков пробило Стойку")
	assert_eq(AudioSfxManager.resolve_round_sfx_id(r1), AudioSfxManager.SFX_ANCESTRAL_ROAST)
	_assert_no_raw_keys_in_tree(screen, "DuelScreen roast outcome RU")

	# Проверка всех 12 процедурных SFX в headless (включая headbutt и ancestral_roast).
	assert_eq(AudioSfxManager.ALL_SFX_IDS.size(), 12, "AudioSfxManager must expose exactly 12 procedural SFX")
	assert_has(AudioSfxManager.ALL_SFX_IDS, AudioSfxManager.SFX_HEADBUTT)
	assert_has(AudioSfxManager.ALL_SFX_IDS, AudioSfxManager.SFX_ANCESTRAL_ROAST)
	sfx.set_enabled(true)
	sfx.unlock_audio()
	for sfx_id: StringName in AudioSfxManager.ALL_SFX_IDS:
		var stream: AudioStreamWAV = sfx.get_or_build_stream(sfx_id)
		assert_not_null(stream, "Procedural SFX stream must build: %s" % String(sfx_id))
		if stream != null:
			assert_eq(stream.format, AudioStreamWAV.FORMAT_16_BITS)
			assert_false(stream.stereo)
			assert_true(stream.data.size() > 100, "Procedural SFX must contain PCM bytes: %s" % String(sfx_id))
		assert_true(sfx.play_sfx(sfx_id), "SFX must play cleanly in headless: %s" % String(sfx_id))


func test_ghost_codec_dc1_roundtrip_via_ui_for_stage5b_builds_indices_3_and_4_ru_and_en() -> void:
	var main_node: Main = _mount_main(Main.AppMode.AUTO, true)
	if main_node == null:
		return

	var menu: MainMenuScreen = main_node.get_node_or_null("MainMenuScreen") as MainMenuScreen
	var duel: DuelScreen = main_node.get_node_or_null("DuelScreen") as DuelScreen
	var birth: BirthScreen = main_node.get_node_or_null("BirthScreen") as BirthScreen
	var catalog: DwarfPartCatalog = main_node.get_part_catalog()
	var config: BalanceConfig = main_node.get_balance_config()
	if menu == null or duel == null or birth == null or catalog == null or config == null:
		return

	# Два новых билда Stage 5B на индексах 3..4 + новые прозвища (EPITHETS 19..30).
	var ch_idx3: GhostChallenge = GhostChallenge.new()
	ch_idx3.head_part_id = &"head_miner"
	ch_idx3.torso_part_id = &"torso_berserker"
	ch_idx3.legs_part_id = &"legs_spring_boots"
	ch_idx3.generation = 5
	ch_idx3.wins = 3
	ch_idx3.losses = 0
	ch_idx3.draws = 0
	ch_idx3.outcome = GhostChallenge.OUTCOME_CHAMPION
	ch_idx3.title_id = &"title_undefeated"
	ch_idx3.display_name = "Гримнир Буян"
	ch_idx3.strike_pct = 50
	ch_idx3.guard_pct = 30
	ch_idx3.taunt_pct = 20
	ch_idx3.ability_pct = 45
	ch_idx3.block_skill_pct = 60
	ch_idx3.taunt_skill_pct = 40

	var ch_idx4: GhostChallenge = GhostChallenge.new()
	ch_idx4.head_part_id = &"head_crown"
	ch_idx4.torso_part_id = &"torso_skald"
	ch_idx4.legs_part_id = &"legs_kilt"
	ch_idx4.generation = 7
	ch_idx4.wins = 3
	ch_idx4.losses = 2
	ch_idx4.draws = 1
	ch_idx4.outcome = GhostChallenge.OUTCOME_CHAMPION
	ch_idx4.title_id = &"title_champion_head"
	ch_idx4.display_name = "Ульфрик Трубач"
	ch_idx4.strike_pct = 35
	ch_idx4.guard_pct = 25
	ch_idx4.taunt_pct = 40
	ch_idx4.ability_pct = 50
	ch_idx4.block_skill_pct = 55
	ch_idx4.taunt_skill_pct = 70

	var code_idx3: String = GhostCodec.encode(ch_idx3)
	var code_idx4: String = GhostCodec.encode(ch_idx4)
	assert_true(code_idx3.begins_with(GhostCodec.CODE_PREFIX))
	assert_eq(code_idx3.length(), 32, "Stage 5B index-3 ghost code must remain exactly 32 chars")
	assert_true(code_idx4.begins_with(GhostCodec.CODE_PREFIX))
	assert_eq(code_idx4.length(), 32, "Stage 5B index-4 ghost code must remain exactly 32 chars")

	# 1. RU: превью обоих билдов 3..4 в %GhostChallengeOverlay (код и ?ghost= URL) + все 4 PNG слоя.
	_btn(menu, "%GhostDuelButton").pressed.emit()
	var overlay: Control = _ctrl(menu, "%GhostChallengeOverlay")
	var code_input: LineEdit = menu.get_node_or_null("%GhostCodeInput") as LineEdit
	var start_btn: Button = _btn(menu, "%StartGhostDuelButton")
	var preview_dwarf: DwarfView = menu.get_node_or_null("%GhostPreviewDwarfView") as DwarfView

	code_input.text = code_idx3
	code_input.text_changed.emit(code_idx3)
	assert_false(start_btn.disabled)
	assert_eq(_lbl(menu, "%GhostPreviewNameLabel").text, "Призрак: Гримнир Буян")
	_assert_dwarf_sprites_loaded(preview_dwarf, "GhostPreview idx3 RU")
	_assert_no_raw_keys_in_tree(overlay, "GhostOverlay idx3 RU")

	code_input.text = "https://example.test/dwarfcraft/?ghost=%s" % code_idx4
	code_input.text_changed.emit(code_input.text)
	assert_false(start_btn.disabled)
	assert_eq(_lbl(menu, "%GhostPreviewNameLabel").text, "Призрак: Ульфрик Трубач")
	_assert_dwarf_sprites_loaded(preview_dwarf, "GhostPreview idx4 RU")
	_assert_no_raw_keys_in_tree(overlay, "GhostOverlay idx4 RU")

	# Запускаем призрачный бой против билда #4 (RU), проверяем 4 слоя, активку и отсутствие сохранения.
	start_btn.pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.DUEL)
	assert_true(main_node.is_ghost_duel_active())
	var ghost_state: DuelState = main_node.get_duel_controller().get_state()
	assert_eq(ghost_state.fighter_b.profile.head.part_id, &"head_crown")
	assert_eq(ghost_state.fighter_b.profile.torso.part_id, &"torso_skald")
	assert_eq(ghost_state.fighter_b.profile.legs.part_id, &"legs_kilt")
	assert_eq(ghost_state.fighter_b.ability_id, CombatActions.ANCESTRAL_ROAST)
	assert_eq(_lbl(duel, "%OpponentNameLabel").text, "Призрак: Ульфрик Трубач")
	_assert_dwarf_sprites_loaded(duel.get_node_or_null("%OpponentDwarf") as DwarfView, "Ghost Opponent idx4 RU")
	_assert_no_raw_keys_in_tree(duel, "Ghost Duel idx4 RU")

	_play_single_duel(main_node, duel)
	assert_false(main_node.get_save_store().has_save(), "Guest Stage 5B ghost duel must not create career_save.json")
	_btn(duel, "%FinishMenuButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.MAIN_MENU)

	# 2. EN: переключение языка -> локализация новых имён/прозвищ/частей/активок/пассивов без сырых ключей.
	_btn(menu, "%LanguageButton").pressed.emit()
	assert_eq(L10n.get_active_locale(), L10n.LOCALE_EN)
	_btn(menu, "%GhostDuelButton").pressed.emit()

	code_input.text = code_idx3
	code_input.text_changed.emit(code_idx3)
	assert_eq(_lbl(menu, "%GhostPreviewNameLabel").text, "Ghost: Grimnir the Bruiser")
	_assert_no_raw_keys_in_tree(overlay, "GhostOverlay idx3 EN")

	code_input.text = code_idx4
	code_input.text_changed.emit(code_idx4)
	assert_eq(_lbl(menu, "%GhostPreviewNameLabel").text, "Ghost: Ulfrik Hornblower")
	_assert_no_raw_keys_in_tree(overlay, "GhostOverlay idx4 EN")

	start_btn.pressed.emit()
	assert_eq(_lbl(duel, "%OpponentNameLabel").text, "Ghost: Ulfrik Hornblower")
	_assert_no_raw_keys_in_tree(duel, "Ghost Duel idx4 EN")

	# 3. BirthScreen: проверка отображения цены в HP (8 HP) для torso_berserker в EN и RU без сырых ключей.
	var berserker_career: CareerState = CareerState.new()
	berserker_career.profile = DwarfGenerator.build_profile(
		catalog.find_part(&"head_miner"),
		catalog.find_part(&"torso_berserker"),
		catalog.find_part(&"legs_spring_boots"),
		config,
		"Гримнир Буян"
	)
	berserker_career.profile.generation = 1
	birth.show_hero(berserker_career, config)
	assert_has(_lbl(birth, "%TorsoFeatureLabel").text, "8 HP")
	assert_has(_lbl(birth, "%TorsoFeatureLabel").text, "Headbutt")
	assert_has(_lbl(birth, "%HeadFeatureLabel").text, "Candle Focus")
	assert_has(_lbl(birth, "%LegsFeatureLabel").text, "First Lunge")
	_assert_no_raw_keys_in_tree(birth, "BirthScreen Stage 5B idx3 EN")

	var _loc_ru: String = L10n.set_locale(L10n.LOCALE_RU)
	birth.refresh_localization()
	assert_has(_lbl(birth, "%TorsoFeatureLabel").text, "8 HP")
	assert_has(_lbl(birth, "%TorsoFeatureLabel").text, "Удар головой")
	assert_has(_lbl(birth, "%HeadFeatureLabel").text, "Свет свечи")
	assert_has(_lbl(birth, "%LegsFeatureLabel").text, "Первый выпад")
	_assert_no_raw_keys_in_tree(birth, "BirthScreen Stage 5B idx3 RU")
