extends TestCase
## Интеграционные тесты Этапа 2 (Variation, v0.3-variation):
## 17 .tres ресурсов (без DirAccess), 12 спрайтов 512x512 через DwarfView.apply_profile + fallback,
## сквозной стек Main + DuelController + DuelScreen (4-я кнопка 1-тап + хоткей 4, заряды/КД,
## бейджи пассивов, стиль бота, rematch и new_dwarf_requested).
## Контракт: docs/architecture/stage2-variation-contract.md (§5–§7).

const MAIN_SCENE_PATH: String = "res://src/main.tscn"
const DWARF_VIEW_SCENE_PATH: String = "res://src/presentation/views/dwarf_view.tscn"
const VARIATION_BALANCE_PATH: String = "res://content/balance/variation_balance.tres"
const PART_CATALOG_PATH: String = "res://content/parts/dwarf_part_catalog.tres"

const ABILITY_PATHS: Array[String] = [
	"res://content/abilities/throwing_axe.tres",
	"res://content/abilities/ale_gulp.tres",
	"res://content/abilities/stone_stance.tres",
]

const HEAD_PART_PATHS: Array[String] = [
	"res://content/parts/head/head_bucket.tres",
	"res://content/parts/head/head_bard.tres",
	"res://content/parts/head/head_horned.tres",
]

const TORSO_PART_PATHS: Array[String] = [
	"res://content/parts/torso/torso_blacksmith.tres",
	"res://content/parts/torso/torso_brewer.tres",
	"res://content/parts/torso/torso_bouncer.tres",
]

const LEGS_PART_PATHS: Array[String] = [
	"res://content/parts/legs/legs_iron_boots.tres",
	"res://content/parts/legs/legs_slippers.tres",
	"res://content/parts/legs/legs_pegleg.tres",
]

const BOT_PROFILE_PATHS: Array[String] = [
	"res://content/bots/bot_aggressor.tres",
	"res://content/bots/bot_defender.tres",
	"res://content/bots/bot_provoker.tres",
]

const EXPECTED_SPRITE_PATHS: Array[String] = [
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
]


func _mount_main() -> Main:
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
	main_node.forced_mode = Main.AppMode.VARIATION
	main_node.persistence_enabled = false
	add_child_auto_free(main_node)
	return main_node


func _get_duel_screen(main_node: Main) -> DuelScreen:
	var screen_node: Node = main_node.get_node_or_null("DuelScreen")
	assert_true(screen_node is DuelScreen, "Main must mount DuelScreen child")
	return screen_node as DuelScreen if screen_node is DuelScreen else null


func _get_button(screen: DuelScreen, unique_name: String) -> Button:
	var node: Node = screen.get_node_or_null(unique_name)
	assert_true(node is Button, "Expected Button at %s" % unique_name)
	return node as Button if node is Button else null


func _get_label(screen: DuelScreen, unique_name: String) -> Label:
	var node: Node = screen.get_node_or_null(unique_name)
	assert_true(node is Label, "Expected Label at %s" % unique_name)
	return node as Label if node is Label else null


func _get_control(screen: DuelScreen, unique_name: String) -> Control:
	var node: Node = screen.get_node_or_null(unique_name)
	assert_true(node is Control, "Expected Control at %s" % unique_name)
	return node as Control if node is Control else null


func _get_active_children(parent: Node) -> Array[Node]:
	var active: Array[Node] = []
	if parent == null:
		return active
	for child: Node in parent.get_children():
		if not child.is_queued_for_deletion():
			active.append(child)
	return active


func _make_key_press(keycode: Key) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	ev.echo = false
	return ev


func _profile_signature(profile: DwarfProfile) -> String:
	if profile == null:
		return ""
	var head_id: String = String(profile.head.part_id) if profile.head != null else ""
	var torso_id: String = String(profile.torso.part_id) if profile.torso != null else ""
	var legs_id: String = String(profile.legs.part_id) if profile.legs != null else ""
	return "%s|%s|%s" % [head_id, torso_id, legs_id]


func test_all_17_stage2_tres_resources_load_explicitly_without_dir_access() -> void:
	var loaded_count: int = 0

	# 1. BalanceConfig (1)
	assert_true(ResourceLoader.exists(VARIATION_BALANCE_PATH), "variation_balance.tres must exist")
	var bal_res: Resource = ResourceLoader.load(VARIATION_BALANCE_PATH)
	assert_true(bal_res is BalanceConfig, "variation_balance.tres must load as BalanceConfig")
	if not (bal_res is BalanceConfig):
		return
	var config: BalanceConfig = bal_res as BalanceConfig
	loaded_count += 1
	assert_eq(config.ruleset_version, "0.3-variation")
	assert_true(
		config.abilities.size() >= 3,
		"variation_balance.tres must register at least the 3 Stage 2 abilities (got %d)" % config.abilities.size()
	)

	# 2. Abilities (3)
	var ability_ids: Array[StringName] = []
	for path: String in ABILITY_PATHS:
		assert_true(ResourceLoader.exists(path), "Ability resource must exist: %s" % path)
		var res: Resource = ResourceLoader.load(path)
		assert_true(res is AbilityDefinition, "Must load as AbilityDefinition: %s" % path)
		if res is AbilityDefinition:
			var ab: AbilityDefinition = res as AbilityDefinition
			loaded_count += 1
			ability_ids.append(ab.ability_id)
			assert_false(ab.display_name.is_empty(), "Ability display_name must not be empty: %s" % path)
			assert_false(ab.short_description.is_empty(), "Ability short_description must not be empty: %s" % path)
			assert_true(ab.max_charges >= 1, "Ability max_charges must be >= 1: %s" % path)
	assert_has(ability_ids, CombatActions.THROWING_AXE)
	assert_has(ability_ids, CombatActions.ALE_GULP)
	assert_has(ability_ids, CombatActions.STONE_STANCE)

	# 3. Parts (9 = 3 heads + 3 torsos + 3 legs)
	for path: String in HEAD_PART_PATHS:
		assert_true(ResourceLoader.exists(path), "Head part must exist: %s" % path)
		var res: Resource = ResourceLoader.load(path)
		assert_true(res is DwarfPartDefinition, "Must load as DwarfPartDefinition: %s" % path)
		if res is DwarfPartDefinition:
			var part: DwarfPartDefinition = res as DwarfPartDefinition
			loaded_count += 1
			assert_true(part.is_valid(), "Head part must be valid: %s" % path)
			assert_eq(part.slot, DwarfSlots.HEAD)
			assert_null(part.ability, "Head part must not own an active ability")
			assert_ne(part.passive_id, &"", "Head part must declare passive_id")
			assert_false(part.passive_name.is_empty())
			assert_false(part.passive_description.is_empty())
			assert_true(ResourceLoader.exists(part.sprite_path), "Head sprite_path must exist: %s" % part.sprite_path)

	for path: String in TORSO_PART_PATHS:
		assert_true(ResourceLoader.exists(path), "Torso part must exist: %s" % path)
		var res: Resource = ResourceLoader.load(path)
		assert_true(res is DwarfPartDefinition, "Must load as DwarfPartDefinition: %s" % path)
		if res is DwarfPartDefinition:
			var part: DwarfPartDefinition = res as DwarfPartDefinition
			loaded_count += 1
			assert_true(part.is_valid(), "Torso part must be valid: %s" % path)
			assert_eq(part.slot, DwarfSlots.TORSO)
			assert_not_null(part.ability, "Torso part must link AbilityDefinition")
			assert_eq(part.passive_id, &"", "Torso part must not carry a passive")
			assert_true(ResourceLoader.exists(part.sprite_path), "Torso sprite_path must exist: %s" % part.sprite_path)
			assert_true(ResourceLoader.exists(part.front_arm_sprite_path), "FrontArm sprite_path must exist: %s" % part.front_arm_sprite_path)

	for path: String in LEGS_PART_PATHS:
		assert_true(ResourceLoader.exists(path), "Legs part must exist: %s" % path)
		var res: Resource = ResourceLoader.load(path)
		assert_true(res is DwarfPartDefinition, "Must load as DwarfPartDefinition: %s" % path)
		if res is DwarfPartDefinition:
			var part: DwarfPartDefinition = res as DwarfPartDefinition
			loaded_count += 1
			assert_true(part.is_valid(), "Legs part must be valid: %s" % path)
			assert_eq(part.slot, DwarfSlots.LEGS)
			assert_null(part.ability, "Legs part must not own an active ability")
			assert_ne(part.passive_id, &"", "Legs part must declare passive_id")
			assert_false(part.passive_name.is_empty())
			assert_false(part.passive_description.is_empty())
			assert_true(ResourceLoader.exists(part.sprite_path), "Legs sprite_path must exist: %s" % part.sprite_path)

	# 4. DwarfPartCatalog (1)
	assert_true(ResourceLoader.exists(PART_CATALOG_PATH), "dwarf_part_catalog.tres must exist")
	var cat_res: Resource = ResourceLoader.load(PART_CATALOG_PATH)
	assert_true(cat_res is DwarfPartCatalog, "dwarf_part_catalog.tres must load as DwarfPartCatalog")
	if cat_res is DwarfPartCatalog:
		var catalog: DwarfPartCatalog = cat_res as DwarfPartCatalog
		loaded_count += 1
		assert_true(catalog.is_complete(), "Part catalog must be complete")
		assert_true(catalog.heads.size() >= 3, "Part catalog must contain at least 3 heads (append-only)")
		assert_true(catalog.torsos.size() >= 3, "Part catalog must contain at least 3 torsos (append-only)")
		assert_true(catalog.legs.size() >= 3, "Part catalog must contain at least 3 legs (append-only)")
		assert_eq(catalog.base_names.size(), 16)

	# 5. BotProfiles (3)
	var bot_ids: Array[StringName] = []
	for path: String in BOT_PROFILE_PATHS:
		assert_true(ResourceLoader.exists(path), "BotProfile must exist: %s" % path)
		var res: Resource = ResourceLoader.load(path)
		assert_true(res is BotProfile, "Must load as BotProfile: %s" % path)
		if res is BotProfile:
			var bot: BotProfile = res as BotProfile
			loaded_count += 1
			bot_ids.append(bot.profile_id)
			assert_false(bot.display_name.is_empty(), "Bot display_name must not be empty: %s" % path)
			assert_eq(bot.weights_both_can_strike.size(), 3)
			assert_eq(bot.weights_opp_low_sp.size(), 3)
			assert_eq(bot.weights_self_low_sp.size(), 3)
	assert_has(bot_ids, &"bot_aggressor")
	assert_has(bot_ids, &"bot_defender")
	assert_has(bot_ids, &"bot_provoker")

	assert_eq(loaded_count, 17, "All 17 Stage 2 .tres resources must load cleanly")


func test_all_12_part_sprites_load_via_dwarf_view_apply_profile_and_fallback() -> void:
	# 1. Явная проверка всех 12 PNG-спрайтов (512x512).
	assert_eq(EXPECTED_SPRITE_PATHS.size(), 12)
	for sprite_path: String in EXPECTED_SPRITE_PATHS:
		assert_true(ResourceLoader.exists(sprite_path), "Sprite must exist: %s" % sprite_path)
		var tex_res: Resource = ResourceLoader.load(sprite_path)
		assert_true(tex_res is Texture2D, "Sprite must load as Texture2D: %s" % sprite_path)
		if tex_res is Texture2D:
			var tex: Texture2D = tex_res as Texture2D
			assert_eq(tex.get_width(), 512, "Sprite width must be 512px: %s" % sprite_path)
			assert_eq(tex.get_height(), 512, "Sprite height must be 512px: %s" % sprite_path)

	# 2. Загрузка всех 27 комбинаций (12 слоёв) через DwarfView.apply_profile.
	var view_scene: PackedScene = ResourceLoader.load(DWARF_VIEW_SCENE_PATH) as PackedScene
	assert_not_null(view_scene, "DwarfView scene must load")
	if view_scene == null:
		return
	var dwarf_view: DwarfView = view_scene.instantiate() as DwarfView
	assert_not_null(dwarf_view)
	add_child_auto_free(dwarf_view)

	var catalog: DwarfPartCatalog = ResourceLoader.load(PART_CATALOG_PATH) as DwarfPartCatalog
	var config: BalanceConfig = ResourceLoader.load(VARIATION_BALANCE_PATH) as BalanceConfig
	assert_not_null(catalog)
	assert_not_null(config)
	if catalog == null or config == null:
		return

	var legs_ph: Node2D = dwarf_view.get_node_or_null("BodyRig/LegsPivot/LegsPlaceholder") as Node2D
	var torso_ph: Node2D = dwarf_view.get_node_or_null("BodyRig/TorsoPivot/TorsoPlaceholder") as Node2D
	var head_ph: Node2D = dwarf_view.get_node_or_null("BodyRig/TorsoPivot/HeadPivot/HeadPlaceholder") as Node2D
	var arm_ph: Node2D = dwarf_view.get_node_or_null("BodyRig/TorsoPivot/FrontArmPivot/FrontArmPlaceholder") as Node2D
	assert_not_null(legs_ph)
	assert_not_null(torso_ph)
	assert_not_null(head_ph)
	assert_not_null(arm_ph)

	var expected_combo_count: int = catalog.heads.size() * catalog.torsos.size() * catalog.legs.size()
	assert_true(expected_combo_count >= 27, "Catalog must yield at least 3x3x3 = 27 profiles")
	var all_profiles: Array[DwarfProfile] = DwarfGenerator.generate_all_combinations(catalog, config)
	assert_eq(
		all_profiles.size(),
		expected_combo_count,
		"Catalog must yield heads*torsos*legs (%d) profiles" % expected_combo_count
	)

	for profile: DwarfProfile in all_profiles:
		dwarf_view.apply_profile(profile)
		assert_true(dwarf_view.has_loaded_sprite_for_slot(&"legs"), "Legs sprite must load for %s" % profile.display_name)
		assert_true(dwarf_view.has_loaded_sprite_for_slot(&"torso"), "Torso sprite must load for %s" % profile.display_name)
		assert_true(dwarf_view.has_loaded_sprite_for_slot(&"head"), "Head sprite must load for %s" % profile.display_name)
		assert_true(dwarf_view.has_loaded_sprite_for_slot(&"front_arm"), "FrontArm sprite must load for %s" % profile.display_name)
		assert_false(legs_ph.visible)
		assert_false(torso_ph.visible)
		assert_false(head_ph.visible)
		assert_false(arm_ph.visible)

	# 3. Полный fallback при profile == null.
	dwarf_view.apply_profile(null)
	assert_false(dwarf_view.has_loaded_sprite_for_slot(&"legs"))
	assert_false(dwarf_view.has_loaded_sprite_for_slot(&"torso"))
	assert_false(dwarf_view.has_loaded_sprite_for_slot(&"head"))
	assert_false(dwarf_view.has_loaded_sprite_for_slot(&"front_arm"))
	assert_true(legs_ph.visible, "Null profile must enable LegsPlaceholder fallback")
	assert_true(torso_ph.visible, "Null profile must enable TorsoPlaceholder fallback")
	assert_true(head_ph.visible, "Null profile must enable HeadPlaceholder fallback")
	assert_true(arm_ph.visible, "Null profile must enable FrontArmPlaceholder fallback")

	# 4. Послойный fallback: отсутствует только спрайт головы, остальные 3 слоя — реальные PNG.
	var missing_head: DwarfPartDefinition = DwarfPartDefinition.new()
	missing_head.part_id = &"head_missing_test"
	missing_head.slot = DwarfSlots.HEAD
	missing_head.display_name = "Без текстуры"
	missing_head.sprite_path = ""
	missing_head.sprite_texture = null

	var partial_profile: DwarfProfile = DwarfGenerator.build_profile(
		missing_head,
		catalog.torsos[0],
		catalog.legs[0],
		config,
		"Тест Послойный"
	)
	dwarf_view.apply_profile(partial_profile)
	assert_false(dwarf_view.has_loaded_sprite_for_slot(&"head"), "Missing head sprite must fall back")
	assert_true(head_ph.visible, "HeadPlaceholder must be visible when head sprite is missing")
	assert_true(dwarf_view.has_loaded_sprite_for_slot(&"legs"), "Legs sprite must remain loaded in partial fallback")
	assert_true(dwarf_view.has_loaded_sprite_for_slot(&"torso"), "Torso sprite must remain loaded in partial fallback")
	assert_true(dwarf_view.has_loaded_sprite_for_slot(&"front_arm"), "FrontArm sprite must remain loaded in partial fallback")
	assert_false(legs_ph.visible)
	assert_false(torso_ph.visible)
	assert_false(arm_ph.visible)


func test_main_boots_in_variation_mode_showing_passives_bot_style_and_sprites() -> void:
	var main_node: Main = _mount_main()
	if main_node == null:
		return

	assert_true(main_node.is_variation_enabled(), "Main must auto-boot in Stage 2 Variation mode")
	assert_true(main_node.is_duel_screen_mounted(), "Main must mount DuelScreen without fallback")

	var screen: DuelScreen = _get_duel_screen(main_node)
	var controller: DuelController = main_node.get_duel_controller()
	var config: BalanceConfig = main_node.get_balance_config()
	if screen == null or controller == null or config == null:
		return

	assert_eq(config.ruleset_version, "0.3-variation")
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)

	var state: DuelState = controller.get_state()
	assert_not_null(state)
	if state == null:
		return
	assert_eq(state.ruleset_version, "0.3-variation")
	assert_eq(state.round_index, 1)
	assert_not_null(state.fighter_a.profile, "Player fighter must have generated DwarfProfile")
	assert_not_null(state.fighter_b.profile, "Opponent fighter must have generated DwarfProfile")
	assert_true(state.fighter_a.has_ability(), "Player fighter must have an active ability from Torso")
	assert_true(state.fighter_b.has_ability(), "Opponent fighter must have an active ability from Torso")

	# Сетка 2x2 и 4-я кнопка активки.
	var grid: GridContainer = screen.get_node_or_null("%ActionButtonsGrid") as GridContainer
	assert_not_null(grid)
	if grid != null:
		assert_eq(grid.columns, 2, "Variation mode must display 2x2 action button grid")

	var ability_btn: Button = _get_button(screen, "%AbilityButton")
	var header_reroll_btn: Button = _get_button(screen, "%HeaderRerollButton")
	var player_ab_chip: Button = _get_button(screen, "%PlayerAbilityChip")
	var opp_ab_chip: Button = _get_button(screen, "%OpponentAbilityChip")
	assert_true(ability_btn.visible, "4th ability button must be visible in Variation mode")
	assert_false(ability_btn.disabled, "4th ability button must be enabled on round 1")
	assert_true(header_reroll_btn.visible, "Header reroll button must be visible in Variation mode")
	assert_true(player_ab_chip.visible, "Player ability chip must be visible")
	assert_true(opp_ab_chip.visible, "Opponent ability chip must be visible (open info)")

	# Стиль бота в карточке оппонента.
	var bot_style_lbl: Label = _get_label(screen, "%OpponentBotStyleLabel")
	assert_true(bot_style_lbl.visible)
	var expected_bot_names: Array[String] = ["Агрессор", "Защитник", "Провокатор"]
	assert_has(expected_bot_names, bot_style_lbl.text, "Bot style label must display one of 3 Stage 2 bot styles")
	assert_eq(bot_style_lbl.text, controller.get_bot_display_name())

	# Бейджи пассивов (по 2 у каждого бойца: Голова + Ноги) и показ описания по тапу.
	var player_passives_box: VBoxContainer = screen.get_node_or_null("%PlayerPassivesBox") as VBoxContainer
	var opp_passives_box: VBoxContainer = screen.get_node_or_null("%OpponentPassivesBox") as VBoxContainer
	assert_not_null(player_passives_box)
	assert_not_null(opp_passives_box)
	assert_true(player_passives_box.visible, "Player passives box must be visible")
	assert_true(opp_passives_box.visible, "Opponent passives box must be visible")

	var p_badges: Array[Node] = _get_active_children(player_passives_box)
	var o_badges: Array[Node] = _get_active_children(opp_passives_box)
	assert_eq(p_badges.size(), 2, "Player must show 2 passive badges (head + legs)")
	assert_eq(o_badges.size(), 2, "Opponent must show 2 passive badges (head + legs)")
	var outcome_banner: Control = _get_control(screen, "%OutcomeBanner")
	assert_false(outcome_banner.visible, "OutcomeBanner must start hidden during SELECTING")
	if p_badges.size() == 2 and p_badges[0] is Button:
		var first_badge: Button = p_badges[0] as Button
		var expected_part: DwarfPartDefinition = state.fighter_a.profile.get_passive_parts()[0]
		var expected_short: String = L10n.passive_short(expected_part.passive_id, expected_part.passive_description)
		assert_eq(first_badge.text, "★ %s" % expected_short, "Passive badge must show compact ★ short text")
		first_badge.pressed.emit()
		assert_true(outcome_banner.visible, "Tapping passive badge must reveal OutcomeBanner with details")
		var outcome_title: Label = _get_label(screen, "%OutcomeTitleLabel")
		var outcome_detail: Label = _get_label(screen, "%OutcomeDetailLabel")
		assert_has(outcome_title.text, expected_part.passive_name, "Tapping passive badge must show details in banner")
		assert_eq(outcome_detail.text, expected_part.passive_description)

	# Обе модели на арене загрузили все 4 PNG-слоя.
	var player_dwarf: DwarfView = screen.get_node_or_null("%PlayerDwarf") as DwarfView
	var opp_dwarf: DwarfView = screen.get_node_or_null("%OpponentDwarf") as DwarfView
	assert_not_null(player_dwarf)
	assert_not_null(opp_dwarf)
	if player_dwarf != null and opp_dwarf != null:
		for slot_name: StringName in [&"legs", &"torso", &"head", &"front_arm"]:
			assert_true(player_dwarf.has_loaded_sprite_for_slot(slot_name), "PlayerDwarf must load sprite: %s" % String(slot_name))
			assert_true(opp_dwarf.has_loaded_sprite_for_slot(slot_name), "OpponentDwarf must load sprite: %s" % String(slot_name))


func test_fourth_ability_button_one_tap_spends_charge_and_disables_next_round() -> void:
	var main_node: Main = _mount_main()
	if main_node == null:
		return
	var screen: DuelScreen = _get_duel_screen(main_node)
	var controller: DuelController = main_node.get_duel_controller()
	var catalog: DwarfPartCatalog = main_node.get_part_catalog()
	var config: BalanceConfig = main_node.get_balance_config()
	if screen == null or controller == null or catalog == null or config == null:
		return

	# Игрок с Метательным топором (1 заряд, 10 SP, КД 0) против бота-Защитника (fixed guard для детерминизма).
	var player_prof: DwarfProfile = DwarfGenerator.build_profile(
		catalog.find_part(&"head_horned"),
		catalog.find_part(&"torso_blacksmith"),
		catalog.find_part(&"legs_iron_boots"),
		config,
		"Торвальд Кузнец"
	)
	var opp_prof: DwarfProfile = DwarfGenerator.build_profile(
		catalog.find_part(&"head_bucket"),
		catalog.find_part(&"torso_bouncer"),
		catalog.find_part(&"legs_pegleg"),
		config,
		"Брин Вышибала"
	)
	controller.start_duel_from_profiles(
		player_prof,
		opp_prof,
		config,
		FixedActionBotStrategy.always_guard(),
		7001,
		"stage2_axe_1tap"
	)

	var ability_btn: Button = _get_button(screen, "%AbilityButton")
	var ability_title_lbl: Label = _get_label(screen, "%AbilityTitleLabel")
	var ability_cost_lbl: Label = _get_label(screen, "%AbilityCostLabel")
	var ability_desc_lbl: Label = _get_label(screen, "%AbilityDescLabel")
	var player_ab_chip: Button = _get_button(screen, "%PlayerAbilityChip")
	var strike_btn: Button = _get_button(screen, "%StrikeButton")

	assert_true(ability_btn.visible)
	assert_false(ability_btn.disabled)
	assert_eq(ability_title_lbl.text, "Метательный топор")
	assert_eq(ability_cost_lbl.text, "10 SP · 1/1")

	# 1-тап по 4-й кнопке: сразу резолвит раунд 1, тратит единственный заряд, пробивает Защиту.
	ability_btn.pressed.emit()
	assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)
	assert_true(ability_btn.disabled, "Ability button must lock after 1-tap")
	assert_true(strike_btn.disabled, "All buttons must lock after 1-tap")

	var r1_state: DuelState = controller.get_state()
	assert_eq(r1_state.history.size(), 1)
	assert_eq(r1_state.history[0].action_a, CombatActions.THROWING_AXE)
	assert_eq(r1_state.fighter_a.ability_charges, 0, "Throwing Axe must spend its 1/1 charge")
	assert_eq(r1_state.fighter_b.hp, opp_prof.stats.max_hp - 12, "Throwing Axe must pierce Guard for 12 damage")
	assert_has(player_ab_chip.text, "0/1")

	# Повторное нажатие в том же раунде отклоняется.
	ability_btn.pressed.emit()
	assert_false(controller.submit_player_action(CombatActions.THROWING_AXE))
	assert_eq(controller.get_state().history.size(), 1)

	# Раунд 2: заряды исчерпаны -> 4-я кнопка отключена, причина ERR_NO_ABILITY_CHARGES.
	controller.step_time(config.presentation_timeout_sec + 0.05)
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(controller.get_state().round_index, 2)
	assert_eq(controller.get_player_ability_unavailable_reason(), RoundResult.ERR_NO_ABILITY_CHARGES)
	assert_true(ability_btn.disabled, "Ability button must be disabled when charges == 0")
	assert_eq(ability_cost_lbl.text, "0/1")
	assert_has(ability_desc_lbl.text, "0/1")
	assert_false(strike_btn.disabled, "Base actions must remain enabled when ability has 0 charges")

	# Попытка вызвать активку кнопкой или хоткеем 4 в раунде 2 не проходит.
	ability_btn.pressed.emit()
	screen._unhandled_input(_make_key_press(KEY_4))
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(controller.get_state().history.size(), 1)


func test_fourth_ability_hotkey_4_and_cooldown_lifecycle_for_ale_gulp() -> void:
	var main_node: Main = _mount_main()
	if main_node == null:
		return
	var screen: DuelScreen = _get_duel_screen(main_node)
	var controller: DuelController = main_node.get_duel_controller()
	var catalog: DwarfPartCatalog = main_node.get_part_catalog()
	var config: BalanceConfig = main_node.get_balance_config()
	if screen == null or controller == null or catalog == null or config == null:
		return

	# Игрок с Глотком эля (2 заряда, 0 SP, КД 2 раунда) против пассивного бота-Защитника.
	var player_prof: DwarfProfile = DwarfGenerator.build_profile(
		catalog.find_part(&"head_bard"),
		catalog.find_part(&"torso_brewer"),
		catalog.find_part(&"legs_slippers"),
		config,
		"Снорри Пивовар"
	)
	var opp_prof: DwarfProfile = DwarfGenerator.build_profile(
		catalog.find_part(&"head_bucket"),
		catalog.find_part(&"torso_bouncer"),
		catalog.find_part(&"legs_iron_boots"),
		config,
		"Дургин Ведро"
	)
	controller.start_duel_from_profiles(
		player_prof,
		opp_prof,
		config,
		FixedActionBotStrategy.always_guard(),
		7002,
		"stage2_ale_hotkey"
	)

	var ability_btn: Button = _get_button(screen, "%AbilityButton")
	var ability_cost_lbl: Label = _get_label(screen, "%AbilityCostLabel")
	var ability_desc_lbl: Label = _get_label(screen, "%AbilityDescLabel")
	var player_ab_chip: Button = _get_button(screen, "%PlayerAbilityChip")
	var guard_btn: Button = _get_button(screen, "%GuardButton")
	var pres_step: float = config.presentation_timeout_sec + 0.05

	assert_false(ability_btn.disabled)
	assert_eq(ability_cost_lbl.text, "2/2")

	# Раунд 1: активация хоткеем KEY_4.
	screen._unhandled_input(_make_key_press(KEY_4))
	assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING, "Hotkey 4 must trigger 4th ability in 1 tap")
	var r1_state: DuelState = controller.get_state()
	assert_eq(r1_state.history[0].action_a, CombatActions.ALE_GULP)
	assert_eq(r1_state.fighter_a.ability_charges, 1, "Ale Gulp must have 1/2 charges left")
	assert_eq(r1_state.fighter_a.next_available_round, 4, "Cooldown 2 after round 1 -> next available round 4")

	# Раунд 2: на КД (осталось 2 р.), кнопка отключена, хоткей 4 игнорируется.
	controller.step_time(pres_step)
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(controller.get_state().round_index, 2)
	assert_eq(controller.get_player_ability_unavailable_reason(), RoundResult.ERR_ABILITY_ON_COOLDOWN)
	assert_true(ability_btn.disabled, "Ability button must be disabled on cooldown (round 2)")
	assert_eq(ability_cost_lbl.text, "CD 2")
	assert_eq(ability_desc_lbl.text, "CD 2")
	assert_has(player_ab_chip.text, "CD 2")

	screen._unhandled_input(_make_key_press(KEY_4))
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING, "Hotkey 4 must be ignored while on cooldown")

	# Проходим раунд 2 обычной Защитой -> раунд 3 (КД 1 р.).
	guard_btn.pressed.emit()
	controller.step_time(pres_step)
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(controller.get_state().round_index, 3)
	assert_eq(controller.get_player_ability_unavailable_reason(), RoundResult.ERR_ABILITY_ON_COOLDOWN)
	assert_true(ability_btn.disabled, "Ability button must stay disabled on cooldown (round 3)")
	assert_eq(ability_cost_lbl.text, "CD 1")

	# Проходим раунд 3 Защитой -> раунд 4: КД спал, 2-й заряд снова доступен!
	guard_btn.pressed.emit()
	controller.step_time(pres_step)
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(controller.get_state().round_index, 4)
	assert_eq(controller.get_player_ability_unavailable_reason(), RoundResult.ERR_NONE)
	assert_false(ability_btn.disabled, "Ability button must re-enable on round 4 after cooldown expires")
	assert_eq(ability_cost_lbl.text, "1/2")

	# Активация 2-го заряда через KEY_KP_4.
	screen._unhandled_input(_make_key_press(KEY_KP_4))
	assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)
	assert_eq(controller.get_state().fighter_a.ability_charges, 0, "Second charge must be spent")


func test_rematch_keeps_player_and_rotates_opponent_while_new_dwarf_rerolls_player() -> void:
	var main_node: Main = _mount_main()
	if main_node == null:
		return
	var screen: DuelScreen = _get_duel_screen(main_node)
	var controller: DuelController = main_node.get_duel_controller()
	var config: BalanceConfig = main_node.get_balance_config()
	if screen == null or controller == null or config == null:
		return

	# Фиксируем стартовые сиды, чтобы тест был на 100% воспроизводим.
	main_node.reroll_player_and_start_duel(1111, 2222, 3333)
	var initial_state: DuelState = controller.get_state()
	var player_profile_1: DwarfProfile = main_node.get_current_player_profile()
	var player_sig_1: String = _profile_signature(player_profile_1)
	var first_duel_id: String = initial_state.duel_id
	var first_opp_id: String = initial_state.fighter_b.profile.dwarf_id

	var rematch_emits: Array[int] = [0]
	var reroll_emits: Array[int] = [0]
	var err_r1: Error = screen.rematch_requested.connect(func() -> void:
		rematch_emits[0] += 1
	)
	var err_r2: Error = screen.new_dwarf_requested.connect(func() -> void:
		reroll_emits[0] += 1
	)
	assert_eq(err_r1, OK)
	assert_eq(err_r2, OK)

	var strike_btn: Button = _get_button(screen, "%StrikeButton")
	var guard_btn: Button = _get_button(screen, "%GuardButton")
	var taunt_btn: Button = _get_button(screen, "%TauntButton")
	var ability_btn: Button = _get_button(screen, "%AbilityButton")
	var finish_overlay: Control = _get_control(screen, "%FinishOverlay")
	var rematch_btn: Button = _get_button(screen, "%RematchButton")
	var new_dwarf_btn: Button = _get_button(screen, "%NewDwarfButton")
	var header_reroll_btn: Button = _get_button(screen, "%HeaderRerollButton")

	# Прогоняем полный бой до FINISHED через UI-кнопки (включая 4-ю кнопку активки).
	var pres_step: float = config.presentation_timeout_sec + 0.05
	var rounds_driven: int = 0
	var max_iters: int = config.max_rounds + 2
	while controller.get_phase() != DuelController.Phase.FINISHED and rounds_driven < max_iters:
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
		rounds_driven += 1

	assert_eq(controller.get_phase(), DuelController.Phase.FINISHED, "Variation duel must reach FINISHED")
	assert_true(finish_overlay.visible, "FinishOverlay must appear after duel finishes")
	assert_true(rematch_btn.visible)
	assert_true(new_dwarf_btn.visible, "NewDwarfButton must be visible on FinishOverlay in Variation mode")

	# 1. «Следующий бой» (rematch_requested): сохраняет профиль игрока, меняет оппонента, сбрасывает HP/SP/заряды.
	rematch_btn.pressed.emit()
	assert_eq(rematch_emits[0], 1, "Rematch button must emit rematch_requested")
	assert_false(finish_overlay.visible)
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)

	var rematch_state: DuelState = controller.get_state()
	var player_profile_after_rematch: DwarfProfile = main_node.get_current_player_profile()
	assert_ne(rematch_state.duel_id, first_duel_id, "Rematch must start a new duel_id")
	assert_eq(rematch_state.round_index, 1, "Rematch must reset to round 1")
	assert_true(rematch_state.history.is_empty(), "Rematch must clear round history")
	assert_eq(
		_profile_signature(player_profile_after_rematch),
		player_sig_1,
		"Rematch must preserve the player's dwarf parts"
	)
	assert_eq(
		player_profile_after_rematch.display_name,
		player_profile_1.display_name,
		"Rematch must preserve the player's dwarf name"
	)
	assert_eq(rematch_state.fighter_a.hp, player_profile_1.stats.max_hp, "Rematch must restore full HP")
	assert_eq(
		rematch_state.fighter_a.ability_charges,
		rematch_state.fighter_a.ability_max_charges,
		"Rematch must restore full ability charges"
	)
	assert_ne(
		rematch_state.fighter_b.profile.dwarf_id,
		first_opp_id,
		"Rematch must generate a fresh opponent dwarf"
	)

	# 2. Сыграем 1 раунд, затем нажмём «Новый дварф» (new_dwarf_requested) — должен сгенерироваться новый игрок и раунд 1.
	guard_btn.pressed.emit()
	controller.step_time(pres_step)
	assert_eq(controller.get_state().round_index, 2)

	header_reroll_btn.pressed.emit()
	assert_eq(reroll_emits[0], 1, "Header reroll button must emit new_dwarf_requested")
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	var reroll_state: DuelState = controller.get_state()
	var rerolled_profile: DwarfProfile = main_node.get_current_player_profile()
	assert_eq(reroll_state.round_index, 1, "new_dwarf_requested must reset duel to round 1")
	assert_true(reroll_state.history.is_empty(), "new_dwarf_requested must clear history")
	assert_ne(
		_profile_signature(rerolled_profile),
		player_sig_1,
		"new_dwarf_requested must generate a distinct player dwarf combination"
	)
	var player_name_lbl: Label = _get_label(screen, "%PlayerNameLabel")
	assert_eq(player_name_lbl.text, rerolled_profile.display_name, "HUD must update to new dwarf's name")

	# 3. Проверка кнопки %NewDwarfButton (сигнал new_dwarf_requested на экране финала).
	var sig_before_overlay_reroll: String = _profile_signature(rerolled_profile)
	new_dwarf_btn.pressed.emit()
	assert_eq(reroll_emits[0], 2, "NewDwarfButton must emit new_dwarf_requested")
	assert_eq(controller.get_state().round_index, 1)
	assert_ne(
		_profile_signature(main_node.get_current_player_profile()),
		sig_before_overlay_reroll,
		"NewDwarfButton must reroll player dwarf to a new combination"
	)
