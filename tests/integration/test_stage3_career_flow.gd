extends TestCase
## Сквозные интеграционные тесты Этапа 3 (Career, v0.4-career):
## полный цикл 2+ поколений через реальные UI-кнопки BirthScreen / DuelScreen / RetirementScreen,
## перенос 1 выбранной части и 0 BP, перезапуск Main в середине карьеры и на экране Пенсии,
## восстановление после битого JSON с .corrupt.json бэкапом.
## Контракт: docs/architecture/stage3-career-contract.md (§5–§7).

const MAIN_SCENE_PATH: String = "res://src/main.tscn"
const TEST_SAVE_PATH: String = "user://test_stage3_career_flow.json"


func before_each() -> void:
	CareerSaveStore.test_save_path_override = TEST_SAVE_PATH
	_cleanup_test_save()


func after_each() -> void:
	_cleanup_test_save()


func _cleanup_test_save() -> void:
	var store: CareerSaveStore = CareerSaveStore.new(TEST_SAVE_PATH)
	var _e1: Error = store.delete_save()
	var _e2: Error = store.delete_corrupt_backup()


func _mount_career_main() -> Main:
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
	main_node.forced_mode = Main.AppMode.CAREER
	add_child_auto_free(main_node)
	return main_node


func _free_node_now(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var parent: Node = node.get_parent()
	if parent != null:
		parent.remove_child(node)
	node.free()


func _get_birth_screen(main_node: Main) -> BirthScreen:
	var node: Node = main_node.get_node_or_null("BirthScreen")
	assert_true(node is BirthScreen, "Main must mount BirthScreen")
	return node as BirthScreen if node is BirthScreen else null


func _get_duel_screen(main_node: Main) -> DuelScreen:
	var node: Node = main_node.get_node_or_null("DuelScreen")
	assert_true(node is DuelScreen, "Main must mount DuelScreen")
	return node as DuelScreen if node is DuelScreen else null


func _get_retirement_screen(main_node: Main) -> RetirementScreen:
	var node: Node = main_node.get_node_or_null("RetirementScreen")
	assert_true(node is RetirementScreen, "Main must mount RetirementScreen")
	return node as RetirementScreen if node is RetirementScreen else null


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
	var guard_iters: int = 0
	var max_iters: int = config.max_rounds + 2

	while controller.get_phase() != DuelController.Phase.FINISHED and guard_iters < max_iters:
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
		guard_iters += 1

	assert_eq(controller.get_phase(), DuelController.Phase.FINISHED, "Duel must finish within max_rounds")


func _finish_active_career_via_ui(
	main_node: Main,
	duel_screen: DuelScreen,
	force_pass_loss: bool = false
) -> CareerState:
	var rematch_btn: Button = _btn(duel_screen, "%RematchButton")
	var retirement_btn: Button = _btn(duel_screen, "%RetirementButton")
	var finish_overlay: Control = _ctrl(duel_screen, "%FinishOverlay")

	var safety_duels: int = 0
	while safety_duels < 20:
		safety_duels += 1
		_play_single_duel_via_ui(main_node, duel_screen, force_pass_loss)
		var career_now: CareerState = main_node.get_active_career()
		assert_true(finish_overlay.visible, "FinishOverlay must appear after duel")
		if career_now.is_finished():
			assert_true(retirement_btn.visible, "RetirementButton must be visible when career finishes")
			assert_false(rematch_btn.visible, "RematchButton must be hidden when career finishes")
			return career_now
		assert_true(rematch_btn.visible, "RematchButton must be visible while career is active")
		assert_false(retirement_btn.visible, "RetirementButton must be hidden while career is active")
		rematch_btn.pressed.emit()

	fail("Career did not finish within 20 duels")
	return main_node.get_active_career()


func _assert_part_zero_bp(part: DwarfPartDefinition, label: String) -> void:
	assert_not_null(part, "Part must not be null: %s" % label)
	if part == null:
		return
	# Инвариант бюджета 0 BP (§1.2 stage2-parts-catalog.md):
	# 1 BP = 4 HP = 2 STR = 2 CHA = +10 max_SP (штраф -5 max_SP = -1 BP).
	var sp_bp: int = 0
	if part.stamina_delta > 0:
		sp_bp = int(round(float(part.stamina_delta) / 10.0))
	elif part.stamina_delta < 0:
		sp_bp = int(round(float(part.stamina_delta) / 5.0))
	var net_bp: int = (
		int(round(float(part.hp_delta) / 4.0))
		+ int(round(float(part.strength_delta) / 2.0))
		+ int(round(float(part.charisma_delta) / 2.0))
		+ sp_bp
	)
	assert_eq(net_bp, 0, "Part %s (%s) must preserve 0 BP horizontal budget" % [String(part.part_id), label])


func _assert_dwarf_sprites_loaded(dwarf: DwarfView, label: String) -> void:
	assert_not_null(dwarf, "DwarfView must exist: %s" % label)
	if dwarf == null:
		return
	for slot_name: StringName in [&"legs", &"torso", &"head", &"front_arm"]:
		assert_true(
			dwarf.has_loaded_sprite_for_slot(slot_name),
			"%s must load sprite for slot %s" % [label, String(slot_name)]
		)


func _pick_alternative_slot(recommended: StringName) -> StringName:
	if recommended != DwarfSlots.LEGS:
		return DwarfSlots.LEGS
	return DwarfSlots.HEAD


func _slot_select_button(ret_screen: RetirementScreen, slot: StringName) -> Button:
	match slot:
		DwarfSlots.HEAD:
			return _btn(ret_screen, "%SelectHeadButton")
		DwarfSlots.TORSO:
			return _btn(ret_screen, "%SelectTorsoButton")
		_:
			return _btn(ret_screen, "%SelectLegsButton")


func test_full_multi_generation_career_cycle_via_real_ui_buttons() -> void:
	var main_node: Main = _mount_career_main()
	if main_node == null:
		return

	assert_true(main_node.is_career_enabled(), "Main in AUTO mode must boot in CAREER mode")
	assert_eq(
		main_node.get_save_store().get_save_path(),
		TEST_SAVE_PATH,
		"CareerSaveStore must use isolated test_save_path_override"
	)

	# Фиксируем seed династии для полной воспроизводимости теста.
	main_node.start_new_dynasty(20260301)

	var birth_screen: BirthScreen = _get_birth_screen(main_node)
	var duel_screen: DuelScreen = _get_duel_screen(main_node)
	var ret_screen: RetirementScreen = _get_retirement_screen(main_node)
	if birth_screen == null or duel_screen == null or ret_screen == null:
		return

	# === ПОКОЛЕНИЕ #1: BirthScreen ===
	assert_eq(main_node.get_screen_state(), Main.ScreenState.BIRTH)
	assert_true(birth_screen.visible)
	assert_false(duel_screen.visible)
	assert_false(ret_screen.visible)

	var gen1_career_start: CareerState = main_node.get_active_career()
	var gen1_profile: DwarfProfile = gen1_career_start.profile
	assert_eq(gen1_profile.generation, 1)
	assert_false(gen1_profile.has_inheritance())
	assert_eq(_lbl(birth_screen, "%GenerationLabel").text, "ПОКОЛЕНИЕ #1")
	assert_eq(_lbl(birth_screen, "%HeroNameLabel").text, gen1_profile.display_name)
	assert_false(_ctrl(birth_screen, "%InheritanceBanner").visible, "Gen #1 must not show InheritanceBanner")
	_assert_dwarf_sprites_loaded(birth_screen.get_node_or_null("%HeroDwarfView") as DwarfView, "BirthScreen Gen1")

	# Переход в таверну по кнопке «В ТАВЕРНУ!».
	_btn(birth_screen, "%EnterTavernButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.DUEL)
	assert_false(birth_screen.visible)
	assert_true(duel_screen.visible)

	# Проверка карьерного HUD в DuelScreen.
	assert_true(_ctrl(duel_screen, "%CareerBadgePanel").visible, "CareerBadgePanel must be visible in CAREER mode")
	assert_eq(_lbl(duel_screen, "%CareerBadgeLabel").text, "Пок. #1 · 0В–0П")
	assert_false(_btn(duel_screen, "%HeaderRerollButton").visible, "Reroll button must be hidden in CAREER mode")
	assert_false(_btn(duel_screen, "%NewDwarfButton").visible, "NewDwarfButton must be hidden in CAREER mode")

	# Проходим всю карьеру Пок. #1 до 3W или 3L через UI-кнопки.
	var gen1_finished: CareerState = _finish_active_career_via_ui(main_node, duel_screen, false)
	assert_true(gen1_finished.stats.wins == 3 or gen1_finished.stats.losses == 3)
	assert_has(
		_lbl(duel_screen, "%CareerBadgeLabel").text,
		"Пок. #1 · %dВ–%dП" % [gen1_finished.stats.wins, gen1_finished.stats.losses]
	)

	# Переход на экран Пенсии по кнопке «ИТОГИ КАРЬЕРЫ».
	_btn(duel_screen, "%RetirementButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.RETIREMENT)
	assert_false(duel_screen.visible)
	assert_true(ret_screen.visible)

	# Проверка карточки-визитки и бейджа «★ Коронная часть».
	var expected_banner: String = "ЗАЛ ДОБЛЕСТИ" if gen1_finished.is_champion() else "ЗАСЛУЖЕННАЯ ПЕНСИЯ"
	assert_eq(_lbl(ret_screen, "%OutcomeBannerLabel").text, expected_banner)
	assert_eq(_lbl(ret_screen, "%GenerationLabel").text, "ПОКОЛЕНИЕ #1")
	assert_eq(_lbl(ret_screen, "%HeroNameLabel").text, gen1_profile.display_name)
	assert_eq(_lbl(ret_screen, "%TitleLabel").text, gen1_finished.career_title)
	assert_eq(_lbl(ret_screen, "%EpitaphLabel").text, gen1_finished.career_epitaph)
	assert_has(
		_lbl(ret_screen, "%ScoreLabel").text,
		"%d–%d" % [gen1_finished.stats.wins, gen1_finished.stats.losses]
	)
	assert_has(
		_lbl(ret_screen, "%StatsRowLabel").text,
		"Раундов: %d" % gen1_finished.stats.total_rounds
	)
	assert_has(_lbl(ret_screen, "%RecommendedReasonLabel").text, "Коронная часть")
	_assert_dwarf_sprites_loaded(ret_screen.get_node_or_null("%HeroDwarfView") as DwarfView, "RetirementScreen Gen1")

	var rec_slot: StringName = gen1_finished.recommended_slot
	assert_eq(ret_screen.get_selected_slot(), rec_slot, "Recommended slot must be pre-selected by default")
	assert_eq(_lbl(ret_screen, "%HeadCrownLabel").visible, rec_slot == DwarfSlots.HEAD)
	assert_eq(_lbl(ret_screen, "%TorsoCrownLabel").visible, rec_slot == DwarfSlots.TORSO)
	assert_eq(_lbl(ret_screen, "%LegsCrownLabel").visible, rec_slot == DwarfSlots.LEGS)

	# Переключаем выбор слота 1 тапом на альтернативную часть и подтверждаем наследие.
	var chosen_slot_gen2: StringName = _pick_alternative_slot(rec_slot)
	_slot_select_button(ret_screen, chosen_slot_gen2).pressed.emit()
	assert_eq(ret_screen.get_selected_slot(), chosen_slot_gen2, "1-tap must switch selected inheritance slot")
	assert_eq(_lbl(ret_screen, "%HeadSelectedLabel").visible, chosen_slot_gen2 == DwarfSlots.HEAD)
	assert_eq(_lbl(ret_screen, "%TorsoSelectedLabel").visible, chosen_slot_gen2 == DwarfSlots.TORSO)
	assert_eq(_lbl(ret_screen, "%LegsSelectedLabel").visible, chosen_slot_gen2 == DwarfSlots.LEGS)

	_btn(ret_screen, "%ConfirmInheritanceButton").pressed.emit()

	# === ПОКОЛЕНИЕ #2: BirthScreen ===
	assert_eq(main_node.get_screen_state(), Main.ScreenState.BIRTH)
	assert_true(birth_screen.visible)
	assert_false(ret_screen.visible)

	var dynasty_gen2: DynastyState = main_node.get_dynasty_state()
	assert_eq(dynasty_gen2.ancestors.size(), 1, "Gen #1 must be archived in dynasty ancestors")
	assert_eq(dynasty_gen2.ancestors[0].dwarf_id, gen1_profile.dwarf_id)
	assert_eq(dynasty_gen2.ancestors[0].passed_slot, chosen_slot_gen2)

	var gen2_profile: DwarfProfile = dynasty_gen2.active_career.profile
	assert_eq(gen2_profile.generation, 2)
	assert_true(gen2_profile.has_inheritance())
	assert_eq(gen2_profile.inherited_slot, chosen_slot_gen2)
	assert_eq(
		gen2_profile.inherited_part_id,
		gen1_profile.get_part_for_slot(chosen_slot_gen2).part_id,
		"Gen #2 must inherit exact chosen part from Gen #1"
	)
	assert_eq(
		gen2_profile.get_part_for_slot(chosen_slot_gen2).part_id,
		gen1_profile.get_part_for_slot(chosen_slot_gen2).part_id
	)
	assert_eq(gen2_profile.parent_display_name, gen1_profile.display_name)

	# 2 остальных слота свежие + горизонтальный бюджет 0 BP.
	for slot: StringName in DwarfSlots.ALL_SLOTS:
		var part_gen2: DwarfPartDefinition = gen2_profile.get_part_for_slot(slot)
		_assert_part_zero_bp(part_gen2, "Gen2 %s" % String(slot))
		if slot != chosen_slot_gen2:
			assert_ne(
				part_gen2.part_id,
				gen1_profile.get_part_for_slot(slot).part_id,
				"Non-inherited slot %s must be freshly generated" % String(slot)
			)

	var cfg: BalanceConfig = main_node.get_balance_config()
	assert_eq(
		gen2_profile.stats.max_hp,
		cfg.fixed_max_hp + gen2_profile.head.hp_delta + gen2_profile.torso.hp_delta + gen2_profile.legs.hp_delta,
		"Gen #2 HP must follow 0 BP horizontal formula without power creep"
	)

	# Проверка отображения наследия на BirthScreen.
	assert_eq(_lbl(birth_screen, "%GenerationLabel").text, "ПОКОЛЕНИЕ #2")
	assert_true(_ctrl(birth_screen, "%InheritanceBanner").visible)
	assert_has(_lbl(birth_screen, "%InheritanceLabel").text, gen1_profile.display_name)
	assert_eq(_lbl(birth_screen, "%HeadInheritedTag").visible, chosen_slot_gen2 == DwarfSlots.HEAD)
	assert_eq(_lbl(birth_screen, "%TorsoInheritedTag").visible, chosen_slot_gen2 == DwarfSlots.TORSO)
	assert_eq(_lbl(birth_screen, "%LegsInheritedTag").visible, chosen_slot_gen2 == DwarfSlots.LEGS)
	_assert_dwarf_sprites_loaded(birth_screen.get_node_or_null("%HeroDwarfView") as DwarfView, "BirthScreen Gen2")

	# === ПОКОЛЕНИЕ #2 -> ПОКОЛЕНИЕ #3 (нет накопления наследия) ===
	_btn(birth_screen, "%EnterTavernButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.DUEL)
	assert_eq(_lbl(duel_screen, "%CareerBadgeLabel").text, "Пок. #2 · 0В–0П")

	var _gen2_finished: CareerState = _finish_active_career_via_ui(main_node, duel_screen, true)
	_btn(duel_screen, "%RetirementButton").pressed.emit()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.RETIREMENT)
	assert_eq(_lbl(ret_screen, "%GenerationLabel").text, "ПОКОЛЕНИЕ #2")

	var chosen_slot_gen3: StringName = DwarfSlots.TORSO
	_slot_select_button(ret_screen, chosen_slot_gen3).pressed.emit()
	_btn(ret_screen, "%ConfirmInheritanceButton").pressed.emit()

	assert_eq(main_node.get_screen_state(), Main.ScreenState.BIRTH)
	var dynasty_gen3: DynastyState = main_node.get_dynasty_state()
	assert_eq(dynasty_gen3.ancestors.size(), 2, "Dynasty must archive both Gen #1 and Gen #2")
	var gen3_profile: DwarfProfile = dynasty_gen3.active_career.profile
	assert_eq(gen3_profile.generation, 3)
	assert_eq(gen3_profile.inherited_slot, chosen_slot_gen3)
	assert_eq(gen3_profile.parent_display_name, gen2_profile.display_name)
	assert_eq(
		gen3_profile.get_part_for_slot(chosen_slot_gen3).part_id,
		gen2_profile.get_part_for_slot(chosen_slot_gen3).part_id
	)
	assert_eq(_lbl(birth_screen, "%GenerationLabel").text, "ПОКОЛЕНИЕ #3")
	assert_eq(_lbl(birth_screen, "%HeadInheritedTag").visible, false)
	assert_eq(_lbl(birth_screen, "%TorsoInheritedTag").visible, true)
	assert_eq(_lbl(birth_screen, "%LegsInheritedTag").visible, false)


func test_restart_main_mid_career_restores_exact_score_and_career_stats() -> void:
	var main1: Main = _mount_career_main()
	if main1 == null:
		return
	main1.start_new_dynasty(20260302)

	var birth1: BirthScreen = _get_birth_screen(main1)
	var duel1: DuelScreen = _get_duel_screen(main1)
	if birth1 == null or duel1 == null:
		return

	_btn(birth1, "%EnterTavernButton").pressed.emit()
	assert_eq(main1.get_screen_state(), Main.ScreenState.DUEL)

	# Проводим дуэли до достижения счёта 1–1 (при первом проигрыше играем активно,
	# при первой победе — пропускаем ходы во 2-й дуэли для гарантированного поражения).
	var rematch_btn: Button = _btn(duel1, "%RematchButton")
	var safety: int = 0
	while safety < 6:
		safety += 1
		var before_career: CareerState = main1.get_active_career()
		var want_loss: bool = before_career.stats.wins >= 1 and before_career.stats.losses == 0
		_play_single_duel_via_ui(main1, duel1, want_loss)
		var after_career: CareerState = main1.get_active_career()
		if after_career.stats.wins >= 1 and after_career.stats.losses >= 1 and not after_career.is_finished():
			break
		if after_career.is_finished():
			# Если seed дал 3 одинаковых исхода подряд, начинаем новую династию с другим seed.
			main1.start_new_dynasty(20260302 + safety * 17)
			_btn(birth1, "%EnterTavernButton").pressed.emit()
		else:
			rematch_btn.pressed.emit()

	var saved_career: CareerState = main1.get_active_career()
	assert_false(saved_career.is_finished(), "Career must still be active before restart")
	assert_true(saved_career.stats.wins >= 1 and saved_career.stats.losses >= 1, "Mid-career must have both win and loss (1-1)")
	assert_true(saved_career.stats.total_rounds > 0)
	assert_true(main1.get_save_store().has_save(), "Career save file must exist on disk")

	# Имитируем полный перезапуск приложения.
	_free_node_now(main1)

	var main2: Main = _mount_career_main()
	if main2 == null:
		return
	var duel2: DuelScreen = _get_duel_screen(main2)
	var birth2: BirthScreen = _get_birth_screen(main2)
	var ret2: RetirementScreen = _get_retirement_screen(main2)
	if duel2 == null or birth2 == null or ret2 == null:
		return

	# После перезапуска в середине карьеры Main должен сразу открыть DUEL и восстановить CareerStats.
	assert_eq(main2.get_screen_state(), Main.ScreenState.DUEL, "Restart mid-career must resume directly in DUEL")
	assert_true(duel2.visible)
	assert_false(birth2.visible)
	assert_false(ret2.visible)

	var restored_career: CareerState = main2.get_active_career()
	assert_eq(restored_career.profile.dwarf_id, saved_career.profile.dwarf_id)
	assert_eq(restored_career.profile.display_name, saved_career.profile.display_name)
	assert_eq(restored_career.stats.wins, saved_career.stats.wins)
	assert_eq(restored_career.stats.losses, saved_career.stats.losses)
	assert_eq(restored_career.stats.draws, saved_career.stats.draws)
	assert_eq(restored_career.stats.duels_played, saved_career.stats.duels_played)
	assert_eq(restored_career.stats.total_rounds, saved_career.stats.total_rounds)
	assert_eq(restored_career.stats.strike_uses, saved_career.stats.strike_uses)
	assert_eq(restored_career.stats.guard_uses, saved_career.stats.guard_uses)
	assert_eq(restored_career.stats.taunt_uses, saved_career.stats.taunt_uses)
	assert_eq(restored_career.stats.ability_uses, saved_career.stats.ability_uses)
	assert_eq(restored_career.stats.pass_uses, saved_career.stats.pass_uses)
	assert_eq(restored_career.stats.physical_damage_dealt, saved_career.stats.physical_damage_dealt)
	assert_eq(restored_career.stats.mental_damage_dealt, saved_career.stats.mental_damage_dealt)
	assert_eq(restored_career.stats.to_dict(), saved_career.stats.to_dict(), "All 19 CareerStats fields must restore identically")
	assert_eq(restored_career.recorded_duel_ids, saved_career.recorded_duel_ids)

	assert_has(
		_lbl(duel2, "%CareerBadgeLabel").text,
		"Пок. #%d · %dВ–%dП" % [
			restored_career.get_generation(),
			restored_career.stats.wins,
			restored_career.stats.losses,
		]
	)
	assert_eq(main2.get_duel_controller().get_phase(), DuelController.Phase.SELECTING)


func test_restart_main_on_unfinished_retirement_restores_retirement_screen() -> void:
	var main1: Main = _mount_career_main()
	if main1 == null:
		return
	main1.start_new_dynasty(20260303)

	var birth1: BirthScreen = _get_birth_screen(main1)
	var duel1: DuelScreen = _get_duel_screen(main1)
	if birth1 == null or duel1 == null:
		return

	_btn(birth1, "%EnterTavernButton").pressed.emit()
	# Быстро завершаем карьеру 3 поражениями, но НЕ выбираем наследие.
	var finished_career: CareerState = _finish_active_career_via_ui(main1, duel1, true)
	assert_true(finished_career.is_finished())
	assert_eq(finished_career.stats.losses, 3)

	# Имитируем закрытие приложения до выбора наследия на экране Пенсии.
	_free_node_now(main1)

	var main2: Main = _mount_career_main()
	if main2 == null:
		return
	var ret2: RetirementScreen = _get_retirement_screen(main2)
	var birth2: BirthScreen = _get_birth_screen(main2)
	var duel2: DuelScreen = _get_duel_screen(main2)
	if ret2 == null or birth2 == null or duel2 == null:
		return

	# Main обязан сразу открыть RetirementScreen того же предка.
	assert_eq(
		main2.get_screen_state(),
		Main.ScreenState.RETIREMENT,
		"Restart before inheritance choice must open RetirementScreen immediately"
	)
	assert_true(ret2.visible)
	assert_false(birth2.visible)
	assert_false(duel2.visible)
	assert_eq(_lbl(ret2, "%HeroNameLabel").text, finished_career.profile.display_name)
	assert_eq(_lbl(ret2, "%TitleLabel").text, finished_career.career_title)
	assert_eq(ret2.get_selected_slot(), finished_career.recommended_slot)

	# Подтверждение наследия после восстановления рождает Пок. #2 штатно.
	_btn(ret2, "%ConfirmInheritanceButton").pressed.emit()
	assert_eq(main2.get_screen_state(), Main.ScreenState.BIRTH)
	assert_eq(main2.get_active_career().get_generation(), 2)
	assert_eq(main2.get_dynasty_state().ancestors.size(), 1)


func test_corrupt_json_save_creates_backup_and_starts_fresh_generation_1() -> void:
	var corrupt_payload: String = "{not valid json for stage 3 career save"
	var writer: FileAccess = FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	assert_not_null(writer, "Test must be able to write corrupt save fixture to user://")
	if writer == null:
		return
	writer.store_string(corrupt_payload)
	writer.close()

	var main_node: Main = _mount_career_main()
	if main_node == null:
		return

	var birth_screen: BirthScreen = _get_birth_screen(main_node)
	if birth_screen == null:
		return

	# Игра не падает, стартует чистое Поколение #1 на BirthScreen.
	assert_true(main_node.is_career_enabled())
	assert_eq(main_node.get_screen_state(), Main.ScreenState.BIRTH)
	assert_true(birth_screen.visible)

	var fresh_career: CareerState = main_node.get_active_career()
	assert_not_null(fresh_career)
	assert_eq(fresh_career.get_generation(), 1, "Corrupt save recovery must start Generation #1")
	assert_eq(fresh_career.stats.duels_played, 0)
	assert_false(fresh_career.profile.has_inheritance())
	assert_eq(_lbl(birth_screen, "%GenerationLabel").text, "ПОКОЛЕНИЕ #1")
	assert_false(_ctrl(birth_screen, "%InheritanceBanner").visible)

	# Бэкап .corrupt.json создан и хранит исходный битый текст.
	var backup_path: String = main_node.get_save_store().get_corrupt_backup_path()
	assert_true(backup_path.ends_with(".corrupt.json"), "Backup path must end with .corrupt.json")
	assert_true(FileAccess.file_exists(backup_path), "Corrupt backup file must be created on recovery")
	var reader: FileAccess = FileAccess.open(backup_path, FileAccess.READ)
	assert_not_null(reader)
	if reader != null:
		assert_eq(reader.get_as_text(), corrupt_payload, "Corrupt backup must preserve original raw file content")
		reader.close()

	# Свежий файл сохранения валиден и читается без ошибок.
	var reload_res: CareerSaveStore.LoadResult = main_node.get_save_store().load_dynasty(
		main_node.get_part_catalog(),
		main_node.get_balance_config()
	)
	assert_eq(reload_res.status, CareerSaveStore.LoadStatus.OK, "Recovered fresh dynasty must be saved cleanly")
