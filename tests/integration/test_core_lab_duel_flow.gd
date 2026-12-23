extends TestCase
## Интеграционные тесты полного вертикального стека Core Lab (Этап 1):
## Main + DuelController + DuelScreen + DwarfView + CombatResolver + RandomBotStrategy + core_lab_balance.tres.
## Контракт: docs/architecture/core-lab-contract.md (§5–§7), DEC-004, DEC-005.

const MAIN_SCENE_PATH: String = "res://src/main.tscn"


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
	add_child_auto_free(main_node)
	main_node.set_core_lab_mode(true)
	return main_node


func _get_duel_screen(main_node: Main) -> DuelScreen:
	var screen_node: Node = main_node.get_node_or_null("DuelScreen")
	assert_not_null(screen_node, "Main must mount DuelScreen child node")
	assert_true(screen_node is DuelScreen, "Mounted DuelScreen node must inherit DuelScreen")
	if screen_node is DuelScreen:
		return screen_node as DuelScreen
	return null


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


func _expected_finish_title(outcome: DuelState.Outcome) -> String:
	match outcome:
		DuelState.Outcome.WINNER_A:
			return "ПОБЕДА!"
		DuelState.Outcome.WINNER_B:
			return "ПОРАЖЕНИЕ"
		_:
			return "НИЧЬЯ"


func test_main_mounts_duel_screen_and_loads_core_lab_balance() -> void:
	var main_node: Main = _mount_main()
	if main_node == null:
		return

	assert_true(main_node.is_duel_screen_mounted(), "Main must mount DuelScreen without fallback")
	var fallback: Control = main_node.get_node_or_null("CenterContainer") as Control
	assert_not_null(fallback, "Fallback container should exist in main.tscn")
	if fallback != null:
		assert_false(fallback.visible, "Fallback container must be hidden when DuelScreen is mounted")

	var screen: DuelScreen = _get_duel_screen(main_node)
	var controller: DuelController = main_node.get_duel_controller()
	var config: BalanceConfig = main_node.get_balance_config()
	assert_not_null(controller, "Main must initialize DuelController")
	assert_not_null(config, "Main must load core_lab_balance.tres")
	if screen == null or controller == null or config == null:
		return

	# Проверка параметров DEC-005 из content/balance/core_lab_balance.tres.
	assert_eq(config.ruleset_version, "0.2-core-lab", "Ruleset version must be 0.2-core-lab")
	assert_eq(config.fixed_max_hp, 75)
	assert_eq(config.fixed_strength, 20)
	assert_eq(config.fixed_charisma, 15)
	assert_eq(config.fixed_max_stamina, 60)
	assert_eq(config.starting_stamina, 40)
	assert_eq(config.strike_cost, 20)
	assert_eq(config.guard_counter_damage, 8)
	assert_eq(config.rage_start_round, 8)
	assert_eq(config.max_rounds, 15)

	# Проверка начального состояния дуэли и HUD.
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING, "Duel must auto-start in SELECTING")
	var state: DuelState = controller.get_state()
	assert_not_null(state)
	if state == null:
		return
	assert_eq(state.round_index, 1)
	assert_eq(state.ruleset_version, "0.2-core-lab")
	assert_eq(state.fighter_a.hp, 75)
	assert_eq(state.fighter_a.stamina, 40)
	assert_eq(state.fighter_b.hp, 75)
	assert_eq(state.fighter_b.stamina, 40)

	var round_lbl: Label = _get_label(screen, "%RoundLabel")
	var player_hp_lbl: Label = _get_label(screen, "%PlayerHPLabel")
	var player_sp_lbl: Label = _get_label(screen, "%PlayerSPLabel")
	var opp_hp_lbl: Label = _get_label(screen, "%OpponentHPLabel")
	var opp_sp_lbl: Label = _get_label(screen, "%OpponentSPLabel")
	var rage_badge: Control = _get_control(screen, "%RageBadgePanel")
	var finish_overlay: Control = _get_control(screen, "%FinishOverlay")
	var outcome_banner: Control = _get_control(screen, "%OutcomeBanner")

	assert_eq(round_lbl.text, "1/15")
	assert_eq(player_hp_lbl.text, "75/75")
	assert_eq(player_sp_lbl.text, "40/60")
	assert_eq(opp_hp_lbl.text, "75/75")
	assert_eq(opp_sp_lbl.text, "40/60")
	assert_false(rage_badge.visible, "Rage badge must be hidden on round 1")
	assert_false(finish_overlay.visible, "Finish overlay must be hidden on duel start")
	assert_false(outcome_banner.visible, "OutcomeBanner must be hidden during initial SELECTING phase")

	var strike_btn: Button = _get_button(screen, "%StrikeButton")
	var guard_btn: Button = _get_button(screen, "%GuardButton")
	var taunt_btn: Button = _get_button(screen, "%TauntButton")
	assert_false(strike_btn.disabled, "Strike button must be enabled at 40 SP")
	assert_false(guard_btn.disabled, "Guard button must be enabled")
	assert_false(taunt_btn.disabled, "Taunt button must be enabled")

	# Проверка 4-слойного рига DwarfView на арене (DEC-002).
	var player_dwarf: Node = screen.get_node_or_null("%PlayerDwarf")
	var opp_dwarf: Node = screen.get_node_or_null("%OpponentDwarf")
	assert_true(player_dwarf is DwarfView, "PlayerDwarf must be a DwarfView")
	assert_true(opp_dwarf is DwarfView, "OpponentDwarf must be a DwarfView")
	if player_dwarf != null:
		assert_not_null(player_dwarf.get_node_or_null("BodyRig/LegsPivot"))
		assert_not_null(player_dwarf.get_node_or_null("BodyRig/TorsoPivot"))
		assert_not_null(player_dwarf.get_node_or_null("BodyRig/TorsoPivot/HeadPivot"))
		assert_not_null(player_dwarf.get_node_or_null("BodyRig/TorsoPivot/FrontArmPivot"))
		assert_not_null(player_dwarf.get_node_or_null("VFXRoot"))


func test_one_tap_via_duel_screen_and_duplicate_tap_protection() -> void:
	var main_node: Main = _mount_main()
	if main_node == null:
		return
	var screen: DuelScreen = _get_duel_screen(main_node)
	var controller: DuelController = main_node.get_duel_controller()
	if screen == null or controller == null:
		return

	var locked_actions: Array[StringName] = []
	var resolved_results: Array[RoundResult] = []
	var err1: Error = controller.player_action_locked.connect(func(action_id: StringName) -> void:
		locked_actions.append(action_id)
	)
	var err2: Error = controller.round_resolved.connect(func(result: RoundResult) -> void:
		resolved_results.append(result)
	)
	assert_eq(err1, OK)
	assert_eq(err2, OK)

	var strike_btn: Button = _get_button(screen, "%StrikeButton")
	var guard_btn: Button = _get_button(screen, "%GuardButton")
	var taunt_btn: Button = _get_button(screen, "%TauntButton")

	# 1-тап нажатие по кнопке Удара в DuelScreen немедленно фиксирует и резолвит раунд.
	strike_btn.pressed.emit()

	assert_eq(locked_actions.size(), 1, "player_action_locked must emit strictly once")
	assert_eq(locked_actions[0], CombatActions.STRIKE)
	assert_eq(resolved_results.size(), 1, "Round must resolve strictly once on 1-tap")
	assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)

	# После 1-тап выбора все кнопки действий должны быть заблокированы.
	assert_true(strike_btn.disabled, "Strike button must lock after tap")
	assert_true(guard_btn.disabled, "Guard button must lock after tap")
	assert_true(taunt_btn.disabled, "Taunt button must lock after tap")

	# Повторные нажатия в том же раунде (UI и прямой вызов контроллера) отклоняются.
	guard_btn.pressed.emit()
	taunt_btn.pressed.emit()
	assert_false(controller.submit_player_action(CombatActions.GUARD), "Duplicate action must be rejected")
	assert_eq(locked_actions.size(), 1)
	assert_eq(resolved_results.size(), 1)

	# HUD должен обновиться немедленно по result.next_state, не дожидаясь конца анимации.
	var next_state: DuelState = resolved_results[0].next_state
	assert_not_null(next_state)
	if next_state == null:
		return
	var player_hp_lbl: Label = _get_label(screen, "%PlayerHPLabel")
	var player_sp_lbl: Label = _get_label(screen, "%PlayerSPLabel")
	var opp_hp_lbl: Label = _get_label(screen, "%OpponentHPLabel")
	var opp_sp_lbl: Label = _get_label(screen, "%OpponentSPLabel")
	var outcome_banner: Control = _get_control(screen, "%OutcomeBanner")
	assert_true(outcome_banner.visible, "OutcomeBanner must appear during PRESENTING phase")
	assert_eq(player_hp_lbl.text, "%d/%d" % [next_state.fighter_a.hp, next_state.fighter_a.stats.max_hp])
	assert_eq(player_sp_lbl.text, "%d/%d" % [next_state.fighter_a.stamina, next_state.fighter_a.stats.max_stamina])
	assert_eq(opp_hp_lbl.text, "%d/%d" % [next_state.fighter_b.hp, next_state.fighter_b.stats.max_hp])
	assert_eq(opp_sp_lbl.text, "%d/%d" % [next_state.fighter_b.stamina, next_state.fighter_b.stats.max_stamina])
	assert_eq(next_state.fighter_a.stamina, 25, "After 1st Strike: 40 - 20 + 5 = 25 SP")


func test_strike_button_disabled_below_20_sp_while_guard_and_taunt_available() -> void:
	var main_node: Main = _mount_main()
	if main_node == null:
		return
	var screen: DuelScreen = _get_duel_screen(main_node)
	var controller: DuelController = main_node.get_duel_controller()
	var config: BalanceConfig = main_node.get_balance_config()
	if screen == null or controller == null or config == null:
		return

	var strike_btn: Button = _get_button(screen, "%StrikeButton")
	var guard_btn: Button = _get_button(screen, "%GuardButton")
	var taunt_btn: Button = _get_button(screen, "%TauntButton")
	var strike_desc_lbl: Label = _get_label(screen, "%StrikeDescLabel")
	var pres_step: float = config.presentation_timeout_sec + 0.05

	# Раунд 1: Strike (SP: 40 -> 25).
	strike_btn.pressed.emit()
	assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)
	controller.step_time(pres_step)
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(controller.get_state().fighter_a.stamina, 25)
	assert_false(strike_btn.disabled, "Strike must still be enabled at 25 SP")

	# Раунд 2: Strike (SP: 25 -> 10). За 2 раунда при 75 HP оба бойца гарантированно живы.
	strike_btn.pressed.emit()
	assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)
	controller.step_time(pres_step)

	# Раунд 3: у игрока 10 SP (< 20), кнопка Удара отключена, Защита и Насмешка доступны.
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	var r3_state: DuelState = controller.get_state()
	assert_eq(r3_state.round_index, 3)
	assert_eq(r3_state.fighter_a.stamina, 10)
	assert_not_has(controller.get_available_player_actions(), CombatActions.STRIKE)
	assert_has(controller.get_available_player_actions(), CombatActions.GUARD)
	assert_has(controller.get_available_player_actions(), CombatActions.TAUNT)

	assert_true(strike_btn.disabled, "Strike button must be disabled when SP < 20")
	assert_false(guard_btn.disabled, "Guard button must remain enabled when SP < 20")
	assert_false(taunt_btn.disabled, "Taunt button must remain enabled when SP < 20")
	assert_has(strike_desc_lbl.text, "20 SP", "Disabled Strike button must explain required SP")

	# Попытка нажать Удар при 10 SP не закрывает раунд.
	strike_btn.pressed.emit()
	assert_false(controller.submit_player_action(CombatActions.STRIKE))
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(controller.get_state().history.size(), 2)

	# Выбор доступной Защиты или Насмешки корректно закрывает раунд 3.
	taunt_btn.pressed.emit()
	assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)
	assert_eq(controller.get_state().history.size(), 3)


func test_selection_timeout_via_step_time_resolves_as_pass_and_updates_screen() -> void:
	var main_node: Main = _mount_main()
	if main_node == null:
		return
	var screen: DuelScreen = _get_duel_screen(main_node)
	var controller: DuelController = main_node.get_duel_controller()
	var config: BalanceConfig = main_node.get_balance_config()
	if screen == null or controller == null or config == null:
		return

	var timer_lbl: Label = _get_label(screen, "%TimerLabel")
	var half_duration: float = config.selection_duration_sec * 0.5
	controller.step_time(half_duration)
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(timer_lbl.text, "%.1f с" % half_duration)

	controller.step_time(half_duration)
	assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)
	var st: DuelState = controller.get_state()
	assert_eq(st.history.size(), 1)
	assert_eq(st.history[0].action_a, CombatActions.PASS, "Selection timeout must resolve player action as PASS")

	controller.step_time(config.presentation_timeout_sec)
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(controller.get_state().round_index, 2)


func test_full_duel_to_finished_shows_outcome_and_rematch_resets_cleanly() -> void:
	var main_node: Main = _mount_main()
	if main_node == null:
		return
	var screen: DuelScreen = _get_duel_screen(main_node)
	var controller: DuelController = main_node.get_duel_controller()
	var config: BalanceConfig = main_node.get_balance_config()
	if screen == null or controller == null or config == null:
		return

	# Детерминированный seed для стабильной воспроизводимости полного боя.
	main_node.start_new_duel(20261222)
	var first_duel_id: String = controller.get_state().duel_id

	var finished_count: Array[int] = [0]
	var rematch_count: Array[int] = [0]
	var err_fin: Error = controller.duel_finished.connect(func(
		_final_state: DuelState,
		_outcome: DuelState.Outcome,
		_end_reason: DuelState.EndReason
	) -> void:
		finished_count[0] += 1
	)
	var err_rem: Error = screen.rematch_requested.connect(func() -> void:
		rematch_count[0] += 1
	)
	assert_eq(err_fin, OK)
	assert_eq(err_rem, OK)

	var strike_btn: Button = _get_button(screen, "%StrikeButton")
	var guard_btn: Button = _get_button(screen, "%GuardButton")
	var taunt_btn: Button = _get_button(screen, "%TauntButton")
	var finish_overlay: Control = _get_control(screen, "%FinishOverlay")
	var finish_title_lbl: Label = _get_label(screen, "%FinishTitleLabel")
	var finish_reason_lbl: Label = _get_label(screen, "%FinishReasonLabel")
	var finish_summary_lbl: Label = _get_label(screen, "%FinishSummaryLabel")
	var rematch_btn: Button = _get_button(screen, "%RematchButton")

	var pres_step: float = config.presentation_timeout_sec + 0.05
	var rounds_driven: int = 0
	var max_guard_iters: int = config.max_rounds + 2
	while controller.get_phase() != DuelController.Phase.FINISHED and rounds_driven < max_guard_iters:
		assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)
		if not strike_btn.disabled:
			strike_btn.pressed.emit()
		elif not taunt_btn.disabled:
			taunt_btn.pressed.emit()
		else:
			guard_btn.pressed.emit()
		assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)
		controller.step_time(pres_step)
		rounds_driven += 1

	assert_eq(controller.get_phase(), DuelController.Phase.FINISHED, "Duel must reach FINISHED within max_rounds")
	assert_eq(finished_count[0], 1, "duel_finished must emit strictly once")

	var final_state: DuelState = controller.get_state()
	assert_true(final_state.finished)
	assert_ne(final_state.outcome, DuelState.Outcome.NONE)
	assert_ne(final_state.end_reason, DuelState.EndReason.NONE)
	assert_eq(final_state.history.size(), rounds_driven)

	# Проверка отображения исхода на DuelScreen.
	assert_true(finish_overlay.visible, "FinishOverlay must become visible in FINISHED")
	assert_eq(finish_title_lbl.text, _expected_finish_title(final_state.outcome))
	assert_false(finish_reason_lbl.text.is_empty(), "Finish reason label must be populated")
	assert_has(finish_summary_lbl.text, "Сыграно раундов: %d" % rounds_driven)
	assert_true(strike_btn.disabled, "Action buttons must stay disabled in FINISHED")
	assert_true(guard_btn.disabled)
	assert_true(taunt_btn.disabled)

	# Повторные шаги времени и попытки ввода после FINISHED не дублируют сигнал.
	controller.step_time(5.0)
	strike_btn.pressed.emit()
	assert_eq(controller.get_phase(), DuelController.Phase.FINISHED)
	assert_eq(finished_count[0], 1)

	# Нажатие кнопки Реванша запускает чистую новую дуэль (75 HP, 40 SP, раунд 1).
	rematch_btn.pressed.emit()
	assert_eq(rematch_count[0], 1, "Rematch button must emit rematch_requested")
	assert_false(finish_overlay.visible, "FinishOverlay must hide on rematch")
	assert_eq(controller.get_phase(), DuelController.Phase.SELECTING)

	var reset_state: DuelState = controller.get_state()
	assert_ne(reset_state.duel_id, first_duel_id, "Rematch must create a fresh duel_id")
	assert_eq(reset_state.round_index, 1, "Rematch must reset round_index to 1")
	assert_false(reset_state.finished, "Rematch state must not be finished")
	assert_true(reset_state.history.is_empty(), "Rematch must clear round history")
	assert_eq(reset_state.rage_bonus_damage, 0, "Rematch must reset Rage bonus to 0")
	assert_eq(reset_state.fighter_a.hp, 75, "Rematch must reset player HP to 75")
	assert_eq(reset_state.fighter_a.stamina, 40, "Rematch must reset player SP to 40")
	assert_eq(reset_state.fighter_b.hp, 75, "Rematch must reset opponent HP to 75")
	assert_eq(reset_state.fighter_b.stamina, 40, "Rematch must reset opponent SP to 40")

	var round_lbl: Label = _get_label(screen, "%RoundLabel")
	var player_hp_lbl: Label = _get_label(screen, "%PlayerHPLabel")
	var player_sp_lbl: Label = _get_label(screen, "%PlayerSPLabel")
	var opp_hp_lbl: Label = _get_label(screen, "%OpponentHPLabel")
	var opp_sp_lbl: Label = _get_label(screen, "%OpponentSPLabel")
	var rage_badge: Control = _get_control(screen, "%RageBadgePanel")
	var outcome_banner: Control = _get_control(screen, "%OutcomeBanner")
	assert_eq(round_lbl.text, "1/15")
	assert_eq(player_hp_lbl.text, "75/75")
	assert_eq(player_sp_lbl.text, "40/60")
	assert_eq(opp_hp_lbl.text, "75/75")
	assert_eq(opp_sp_lbl.text, "40/60")
	assert_false(rage_badge.visible, "Rage badge must reset to hidden on rematch")
	assert_false(outcome_banner.visible, "OutcomeBanner must reset to hidden on rematch")
	assert_false(strike_btn.disabled, "Strike button must re-enable on rematch")
	assert_false(guard_btn.disabled, "Guard button must re-enable on rematch")
	assert_false(taunt_btn.disabled, "Taunt button must re-enable on rematch")

	# В новой дуэли можно сыграть следующий ход без ошибок.
	guard_btn.pressed.emit()
	assert_eq(controller.get_phase(), DuelController.Phase.PRESENTING)
	assert_eq(controller.get_state().history.size(), 1)
