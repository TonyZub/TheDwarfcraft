extends TestCase
## Юнит-тесты контроллера дуэли DuelController (src/application/duel_controller.gd)
## и безопасной интеграции Main (src/main.gd) по docs/architecture/core-lab-contract.md.


class SpyBotStrategy extends BotStrategy:
	var call_count: int = 0
	var seen_round_indices: Array[int] = []
	var seen_history_sizes: Array[int] = []
	var forced_action: StringName = CombatActions.GUARD

	func _init(p_action: StringName = CombatActions.GUARD) -> void:
		forced_action = p_action

	func get_strategy_id() -> StringName:
		return &"spy_bot"

	func choose_action(
		state: DuelState,
		_actor_id: StringName,
		_config: BalanceConfig,
		_rng: RandomNumberGenerator
	) -> StringName:
		call_count += 1
		seen_round_indices.append(state.round_index)
		seen_history_sizes.append(state.history.size())
		return forced_action


var _config: BalanceConfig = null
var _controller: DuelController = null
var _temp_save_stores: Array[CareerSaveStore] = []
var _temp_settings_stores: Array[SettingsStore] = []
var _saved_settings_override: String = ""


func before_each() -> void:
	_saved_settings_override = SettingsStore.test_settings_path_override
	var default_settings: String = "user://test_main_settings/p%d_default.json" % OS.get_process_id()
	SettingsStore.test_settings_path_override = default_settings
	var default_store: SettingsStore = SettingsStore.new(default_settings)
	var _rm_def: Error = default_store.delete_settings()
	_temp_settings_stores.clear()
	_temp_settings_stores.append(default_store)

	_config = BalanceConfig.new()
	_controller = DuelController.new()
	add_child_auto_free(_controller)
	_temp_save_stores.clear()


func after_each() -> void:
	for store: CareerSaveStore in _temp_save_stores:
		var _rm1: Error = store.delete_save()
		var _rm2: Error = store.delete_corrupt_backup()
	_temp_save_stores.clear()
	for s_store: SettingsStore in _temp_settings_stores:
		var _rm_s: Error = s_store.delete_settings()
	_temp_settings_stores.clear()
	SettingsStore.test_settings_path_override = _saved_settings_override


func _connect_sig(sig: Signal, target: Callable) -> void:
	var err: Error = sig.connect(target)
	assert_eq(err, OK, "Signal connection must succeed")


func _start_fixed_duel(
	bot: BotStrategy,
	bot_seed: int = 101,
	duel_id: String = "test_duel",
	cfg: BalanceConfig = null
) -> void:
	var active_cfg: BalanceConfig = cfg if cfg != null else _config
	var fighter_a: CombatantState = CombatResolver.create_fixed_fighter(&"player", "Player", active_cfg)
	var fighter_b: CombatantState = CombatResolver.create_fixed_fighter(&"opponent", "Bot", active_cfg)
	_controller.start_duel(fighter_a, fighter_b, active_cfg, bot, bot_seed, duel_id)


func test_initial_state_is_idle() -> void:
	assert_eq(_controller.get_phase(), DuelController.Phase.IDLE, "New controller must start in IDLE")
	assert_null(_controller.get_state(), "State must be null before start_duel")
	assert_true(_controller.get_available_player_actions().is_empty(), "No actions available in IDLE")
	assert_false(_controller.submit_player_action(CombatActions.STRIKE), "Submit must fail in IDLE")
	assert_approx_eq(_controller.get_selection_time_left(), 0.0, 0.0001)


func test_start_duel_transitions_to_selecting_and_emits_signals() -> void:
	var phases: Array[int] = []
	var started_count: Array[int] = [0]
	var opened_rounds: Array[int] = []
	var opened_actions: Array[StringName] = []
	var opened_durations: Array[float] = []

	_connect_sig(_controller.phase_changed, func(new_phase: DuelController.Phase, _old_phase: DuelController.Phase) -> void:
		phases.append(new_phase)
	)
	_connect_sig(_controller.duel_started, func(state: DuelState, cfg: BalanceConfig) -> void:
		started_count[0] += 1
		assert_eq(state.duel_id, "duel_boot")
		assert_eq(state.round_index, 1)
		assert_eq(cfg.ruleset_version, "0.2-core-lab")
	)
	_connect_sig(_controller.round_opened, func(round_index: int, available: Array[StringName], duration_sec: float) -> void:
		opened_rounds.append(round_index)
		opened_actions.assign(available)
		opened_durations.append(duration_sec)
	)

	_start_fixed_duel(FixedActionBotStrategy.always_guard(), 7, "duel_boot")

	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(started_count[0], 1, "duel_started must emit once")
	assert_eq(phases.size(), 2, "Must transition IDLE -> SETUP -> SELECTING")
	assert_eq(phases[0], DuelController.Phase.SETUP)
	assert_eq(phases[1], DuelController.Phase.SELECTING)
	assert_eq(opened_rounds.size(), 1)
	assert_eq(opened_rounds[0], 1)
	assert_approx_eq(opened_durations[0], 4.0, 0.0001)
	assert_has(opened_actions, CombatActions.STRIKE)
	assert_has(opened_actions, CombatActions.GUARD)
	assert_has(opened_actions, CombatActions.TAUNT)
	assert_not_has(opened_actions, CombatActions.PASS)
	assert_approx_eq(_controller.get_selection_time_left(), 4.0, 0.0001)


func test_one_tap_submit_locks_immediately_and_resolves_early() -> void:
	var locked_actions: Array[StringName] = []
	var results: Array[RoundResult] = []
	var phases: Array[int] = []

	_start_fixed_duel(FixedActionBotStrategy.always_guard(), 11, "duel_one_tap")

	_connect_sig(_controller.player_action_locked, func(action_id: StringName) -> void:
		locked_actions.append(action_id)
	)
	_connect_sig(_controller.round_resolved, func(result: RoundResult) -> void:
		results.append(result)
	)
	_connect_sig(_controller.phase_changed, func(new_phase: DuelController.Phase, _old_phase: DuelController.Phase) -> void:
		phases.append(new_phase)
	)

	# 1 тап в 1-м раунде сразу фиксирует и резолвит раунд без ожидания 4.0 с.
	var accepted: bool = _controller.submit_player_action(CombatActions.STRIKE)
	assert_true(accepted, "Valid 1-tap action must be accepted")
	assert_eq(locked_actions.size(), 1)
	assert_eq(locked_actions[0], CombatActions.STRIKE)
	assert_eq(phases.size(), 2, "Must transition SELECTING -> RESOLVING -> PRESENTING")
	assert_eq(phases[0], DuelController.Phase.RESOLVING)
	assert_eq(phases[1], DuelController.Phase.PRESENTING)
	assert_eq(_controller.get_phase(), DuelController.Phase.PRESENTING)
	assert_eq(results.size(), 1)

	# Проверка стартовой фикстуры DEC-005: A(75/40, Strike) vs B(75/40, Guard) -> A(67/25), B(75/55).
	var res: RoundResult = results[0]
	assert_true(res.ok)
	assert_eq(res.resolved_round_index, 1)
	assert_eq(res.action_a.action_id, CombatActions.STRIKE)
	assert_eq(res.action_b.action_id, CombatActions.GUARD)
	assert_eq(res.next_state.fighter_a.hp, 67)
	assert_eq(res.next_state.fighter_a.stamina, 25)
	assert_eq(res.next_state.fighter_b.hp, 75)
	assert_eq(res.next_state.fighter_b.stamina, 55)


func test_double_tap_and_reentrant_submit_are_rejected() -> void:
	var resolved_count: Array[int] = [0]
	var reentrant_accepted: Array[bool] = [true]

	_start_fixed_duel(FixedActionBotStrategy.always_guard(), 12, "duel_double_tap")

	_connect_sig(_controller.player_action_locked, func(_action_id: StringName) -> void:
		# Имитация мультитача / двойного клика прямо в момент фиксации первого тапа.
		reentrant_accepted[0] = _controller.submit_player_action(CombatActions.TAUNT)
	)
	_connect_sig(_controller.round_resolved, func(_result: RoundResult) -> void:
		resolved_count[0] += 1
	)

	assert_true(_controller.submit_player_action(CombatActions.STRIKE))
	assert_false(reentrant_accepted[0], "Reentrant second tap during lock must be rejected")
	assert_false(_controller.submit_player_action(CombatActions.GUARD), "Submit during PRESENTING must be rejected")
	assert_eq(resolved_count[0], 1, "Round must resolve strictly once")


func test_invalid_and_low_stamina_actions_are_rejected() -> void:
	var low_sp_cfg: BalanceConfig = BalanceConfig.new()
	low_sp_cfg.starting_stamina = 19
	low_sp_cfg.strike_cost = 20

	var opened_actions: Array[StringName] = []
	_connect_sig(_controller.round_opened, func(_round_idx: int, available: Array[StringName], _dur: float) -> void:
		opened_actions.assign(available)
	)

	_start_fixed_duel(FixedActionBotStrategy.always_guard(), 13, "duel_low_sp", low_sp_cfg)

	assert_not_has(opened_actions, CombatActions.STRIKE, "Strike must not be available at 19 SP")
	assert_has(opened_actions, CombatActions.GUARD)
	assert_has(opened_actions, CombatActions.TAUNT)
	assert_false(_controller.submit_player_action(CombatActions.STRIKE), "Strike at 19 SP must be rejected")
	assert_false(_controller.submit_player_action(CombatActions.PASS), "Manual PASS must be rejected")
	assert_false(_controller.submit_player_action(&"unknown_skill"), "Unknown action must be rejected")
	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING, "Rejected input must keep SELECTING")

	assert_true(_controller.submit_player_action(CombatActions.TAUNT), "Valid TAUNT must still succeed")
	assert_eq(_controller.get_phase(), DuelController.Phase.PRESENTING)


func test_selection_timeout_submits_pass_and_emits_timer_updates() -> void:
	var timer_ticks: Array[float] = []
	var results: Array[RoundResult] = []

	_start_fixed_duel(FixedActionBotStrategy.always_strike(), 14, "duel_timeout")

	_connect_sig(_controller.selection_timer_updated, func(time_left: float, _duration: float) -> void:
		timer_ticks.append(time_left)
	)
	_connect_sig(_controller.round_resolved, func(result: RoundResult) -> void:
		results.append(result)
	)

	_controller.step_time(1.5)
	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING)
	assert_approx_eq(_controller.get_selection_time_left(), 2.5, 0.0001)

	_controller.step_time(1.5)
	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING)
	assert_approx_eq(_controller.get_selection_time_left(), 1.0, 0.0001)

	# Истечение оставшейся секунды запускает PASS и разрешение раунда.
	_controller.step_time(1.0)
	assert_eq(_controller.get_phase(), DuelController.Phase.PRESENTING)
	assert_eq(timer_ticks.size(), 3)
	assert_approx_eq(timer_ticks[2], 0.0, 0.0001)
	assert_eq(results.size(), 1)

	var res: RoundResult = results[0]
	assert_eq(res.action_a.action_id, CombatActions.PASS, "Timeout must convert to PASS")
	assert_eq(res.action_b.action_id, CombatActions.STRIKE)
	assert_eq(res.next_state.fighter_a.hp, 55, "Player takes full Strike damage (20) on PASS")


func test_bot_chooses_on_round_open_before_player_input() -> void:
	var spy: SpyBotStrategy = SpyBotStrategy.new(CombatActions.TAUNT)
	_start_fixed_duel(spy, 15, "duel_no_leak")

	# Бот уже сделал выбор на входе в SELECTING, до любого вызова submit_player_action.
	assert_eq(spy.call_count, 1, "Bot must choose immediately when round opens")
	assert_eq(spy.seen_round_indices[0], 1)
	assert_eq(spy.seen_history_sizes[0], 0)

	# Даже если сменить forced_action шпиона после открытия раунда, ход бота в раунде 1 уже зафиксирован!
	spy.forced_action = CombatActions.GUARD
	var resolved_results: Array[RoundResult] = []
	_connect_sig(_controller.round_resolved, func(result: RoundResult) -> void:
		resolved_results.append(result)
	)

	assert_true(_controller.submit_player_action(CombatActions.STRIKE))
	assert_eq(spy.call_count, 1, "Bot must not re-run after player input")
	assert_eq(resolved_results.size(), 1)
	assert_eq(resolved_results[0].action_b.action_id, CombatActions.TAUNT, "Locked bot choice must be used")


func test_presentation_finished_and_sync_callback_advance_round() -> void:
	var opened_rounds: Array[int] = []
	_connect_sig(_controller.round_opened, func(round_index: int, _available: Array[StringName], _dur: float) -> void:
		opened_rounds.append(round_index)
	)

	_start_fixed_duel(FixedActionBotStrategy.always_guard(), 16, "duel_pres")
	assert_true(_controller.submit_player_action(CombatActions.TAUNT))
	assert_eq(_controller.get_phase(), DuelController.Phase.PRESENTING)

	_controller.notify_presentation_finished()
	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(_controller.get_state().round_index, 2)
	assert_eq(opened_rounds.size(), 2)
	assert_eq(opened_rounds[1], 2)

	# Повторный вызов в SELECTING идемпотентно игнорируется.
	_controller.notify_presentation_finished()
	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(_controller.get_state().round_index, 2)

	# Синхронный вызов notify_presentation_finished прямо внутри round_resolved корректно открывает раунд 3.
	_connect_sig(_controller.round_resolved, func(_result: RoundResult) -> void:
		_controller.notify_presentation_finished()
	)
	assert_true(_controller.submit_player_action(CombatActions.TAUNT))
	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(_controller.get_state().round_index, 3)


func test_presentation_timeout_auto_advances_without_ui_callback() -> void:
	_start_fixed_duel(FixedActionBotStrategy.always_guard(), 17, "duel_pres_timeout")
	assert_true(_controller.submit_player_action(CombatActions.TAUNT))
	assert_eq(_controller.get_phase(), DuelController.Phase.PRESENTING)

	# За 1.0 с (< 1.5 с) всё ещё PRESENTING.
	_controller.step_time(1.0)
	assert_eq(_controller.get_phase(), DuelController.Phase.PRESENTING)

	# По истечении 1.5 с страховочный таймер автоматически переводит в раунд 2.
	_controller.step_time(0.5)
	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(_controller.get_state().round_index, 2)


func test_full_duel_to_ko_emits_duel_finished_once() -> void:
	var finished_calls: Array[int] = [0]
	var final_outcomes: Array[int] = []
	var final_reasons: Array[int] = []

	_connect_sig(_controller.duel_finished, func(
		_final_state: DuelState,
		outcome: DuelState.Outcome,
		end_reason: DuelState.EndReason
	) -> void:
		finished_calls[0] += 1
		final_outcomes.append(outcome)
		final_reasons.append(end_reason)
	)

	_start_fixed_duel(FixedActionBotStrategy.always_taunt(), 18, "duel_ko")

	var safety: int = 0
	while _controller.get_phase() != DuelController.Phase.FINISHED and safety < 30:
		safety += 1
		assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING)
		var available: Array[StringName] = _controller.get_available_player_actions()
		var choice: StringName = CombatActions.STRIKE if available.has(CombatActions.STRIKE) else CombatActions.TAUNT
		assert_true(_controller.submit_player_action(choice))
		assert_eq(_controller.get_phase(), DuelController.Phase.PRESENTING)
		_controller.notify_presentation_finished()

	assert_eq(_controller.get_phase(), DuelController.Phase.FINISHED, "Duel must finish by KO")
	assert_eq(finished_calls[0], 1, "duel_finished must emit strictly once")
	assert_eq(final_outcomes[0], DuelState.Outcome.WINNER_A)
	assert_eq(final_reasons[0], DuelState.EndReason.KO)

	# Поздний ввод, notify и тики времени после FINISHED не меняют состояние и не дублируют сигнал.
	assert_false(_controller.submit_player_action(CombatActions.GUARD))
	_controller.notify_presentation_finished()
	_controller.step_time(10.0)
	assert_eq(_controller.get_phase(), DuelController.Phase.FINISHED)
	assert_eq(finished_calls[0], 1)


func test_determinism_by_bot_seed() -> void:
	var run_trace := func(seed_val: int) -> Dictionary:
		var ctrl: DuelController = DuelController.new()
		add_child_auto_free(ctrl)
		var cfg: BalanceConfig = BalanceConfig.new()
		var fa: CombatantState = CombatResolver.create_fixed_fighter(&"player", "A", cfg)
		var fb: CombatantState = CombatResolver.create_fixed_fighter(&"opponent", "B", cfg)
		ctrl.start_duel(fa, fb, cfg, RandomBotStrategy.new(), seed_val, "seed_duel")

		var bot_actions: Array[StringName] = []
		var cycle: Array[StringName] = [CombatActions.STRIKE, CombatActions.GUARD, CombatActions.TAUNT]
		var step: int = 0
		while ctrl.get_phase() != DuelController.Phase.FINISHED and step < 30:
			var desired: StringName = cycle[step % cycle.size()]
			var available: Array[StringName] = ctrl.get_available_player_actions()
			var chosen: StringName = desired if available.has(desired) else CombatActions.GUARD
			var ok: bool = ctrl.submit_player_action(chosen)
			assert_true(ok)
			var st: DuelState = ctrl.get_state()
			bot_actions.append(st.history[st.history.size() - 1].action_b)
			ctrl.notify_presentation_finished()
			step += 1

		var final_state: DuelState = ctrl.get_state()
		return {
			"bot_actions": bot_actions,
			"hp_a": final_state.fighter_a.hp,
			"sp_a": final_state.fighter_a.stamina,
			"hp_b": final_state.fighter_b.hp,
			"sp_b": final_state.fighter_b.stamina,
			"outcome": final_state.outcome,
			"reason": final_state.end_reason,
		}

	var trace_1: Dictionary = run_trace.call(424242)
	var trace_2: Dictionary = run_trace.call(424242)
	assert_eq(trace_1["bot_actions"], trace_2["bot_actions"], "Same bot_seed must yield identical bot choices")
	assert_eq(trace_1["hp_a"], trace_2["hp_a"])
	assert_eq(trace_1["sp_a"], trace_2["sp_a"])
	assert_eq(trace_1["hp_b"], trace_2["hp_b"])
	assert_eq(trace_1["sp_b"], trace_2["sp_b"])
	assert_eq(trace_1["outcome"], trace_2["outcome"])
	assert_eq(trace_1["reason"], trace_2["reason"])


func test_rematch_restarts_cleanly_from_finished() -> void:
	var finished_count: Array[int] = [0]
	_connect_sig(_controller.duel_finished, func(
		_s: DuelState,
		_o: DuelState.Outcome,
		_r: DuelState.EndReason
	) -> void:
		finished_count[0] += 1
	)

	for match_idx: int in range(2):
		_start_fixed_duel(FixedActionBotStrategy.always_taunt(), 20 + match_idx, "rematch_%d" % match_idx)
		assert_eq(_controller.get_state().round_index, 1)
		assert_true(_controller.get_state().history.is_empty())
		var guard_iters: int = 0
		while _controller.get_phase() != DuelController.Phase.FINISHED and guard_iters < 30:
			guard_iters += 1
			var available: Array[StringName] = _controller.get_available_player_actions()
			var choice: StringName = CombatActions.STRIKE if available.has(CombatActions.STRIKE) else CombatActions.TAUNT
			assert_true(_controller.submit_player_action(choice))
			_controller.notify_presentation_finished()
		assert_eq(_controller.get_phase(), DuelController.Phase.FINISHED)

	assert_eq(finished_count[0], 2, "Each rematch must emit duel_finished once")


func test_state_isolation_from_external_mutation() -> void:
	_start_fixed_duel(FixedActionBotStrategy.always_guard(), 33, "duel_iso")
	var external_snapshot: DuelState = _controller.get_state()
	external_snapshot.fighter_a.hp = 1
	external_snapshot.fighter_a.stamina = 0
	external_snapshot.round_index = 99

	var fresh_snapshot: DuelState = _controller.get_state()
	assert_eq(fresh_snapshot.fighter_a.hp, 75, "Mutating returned state must not affect controller")
	assert_eq(fresh_snapshot.fighter_a.stamina, 40)
	assert_eq(fresh_snapshot.round_index, 1)


func test_main_exposes_controller_and_safe_fallback() -> void:
	var packed: PackedScene = ResourceLoader.load("res://src/main.tscn") as PackedScene
	assert_not_null(packed, "res://src/main.tscn must load")
	if packed == null:
		return
	var main_node: Main = packed.instantiate() as Main
	assert_not_null(main_node)
	main_node.forced_mode = Main.AppMode.VARIATION
	main_node.persistence_enabled = false
	add_child_auto_free(main_node)

	var ctrl: DuelController = main_node.get_duel_controller()
	assert_not_null(ctrl, "Main must create DuelController child")
	assert_not_null(main_node.get_balance_config(), "Main must load or construct BalanceConfig")
	if main_node.is_duel_screen_mounted():
		assert_eq(ctrl.get_phase(), DuelController.Phase.SELECTING)
	else:
		assert_eq(ctrl.get_phase(), DuelController.Phase.IDLE, "Without duel_screen.tscn controller stays IDLE")
		main_node.start_new_duel(777)
		assert_eq(ctrl.get_phase(), DuelController.Phase.SELECTING, "Manual start_new_duel works cleanly")


func _make_variation_config() -> BalanceConfig:
	var cfg: BalanceConfig = BalanceConfig.new()
	cfg.ruleset_version = "0.3-variation"
	return cfg


func _build_test_profile(
	catalog: DwarfPartCatalog,
	cfg: BalanceConfig,
	head_id: StringName,
	torso_id: StringName,
	legs_id: StringName,
	display_name: String
) -> DwarfProfile:
	return DwarfGenerator.build_profile(
		catalog.find_part(head_id),
		catalog.find_part(torso_id),
		catalog.find_part(legs_id),
		cfg,
		display_name,
		1,
		"test_%s_%s_%s" % [String(head_id), String(torso_id), String(legs_id)]
	)


func test_start_duel_from_profiles_initializes_abilities_passives_and_bot_name() -> void:
	var cfg: BalanceConfig = _make_variation_config()
	var catalog: DwarfPartCatalog = DwarfPartCatalog.create_default_stage2_catalog(cfg)
	var player_profile: DwarfProfile = _build_test_profile(
		catalog, cfg, &"head_bucket", &"torso_blacksmith", &"legs_slippers", "Торвальд Костолом"
	)
	var opp_profile: DwarfProfile = _build_test_profile(
		catalog, cfg, &"head_bard", &"torso_bouncer", &"legs_iron_boots", "Брин Вышибала"
	)

	var opened_actions: Array[StringName] = []
	_connect_sig(_controller.round_opened, func(_r: int, available: Array[StringName], _d: float) -> void:
		opened_actions.assign(available)
	)

	_controller.start_duel_from_profiles(
		player_profile,
		opp_profile,
		cfg,
		ProfileBotStrategy.create_defender(),
		505,
		"var_duel_1"
	)

	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(_controller.get_bot_strategy_id(), &"bot_defender")
	assert_eq(_controller.get_bot_display_name(), "Защитник")
	assert_eq(_controller.get_player_ability_unavailable_reason(), RoundResult.ERR_NONE)

	var st: DuelState = _controller.get_state()
	assert_not_null(st)
	assert_eq(st.ruleset_version, "0.3-variation")
	assert_eq(st.fighter_a.display_name, "Торвальд Костолом")
	assert_eq(st.fighter_a.ability_id, CombatActions.THROWING_AXE)
	assert_eq(st.fighter_a.ability_max_charges, 1)
	assert_eq(st.fighter_a.ability_charges, 1)
	assert_eq(st.fighter_a.next_available_round, 1)
	assert_eq(st.fighter_a.stamina, 50, "second_wind passive must add +10 starting SP (40 -> 50)")
	assert_has(st.fighter_a.passive_ids, CombatPassives.THICK_SKULL)
	assert_has(st.fighter_a.passive_ids, CombatPassives.SECOND_WIND)
	assert_not_null(st.fighter_a.profile)
	assert_not_null(st.fighter_b.profile)
	assert_eq(st.fighter_b.ability_id, CombatActions.STONE_STANCE)

	assert_eq(opened_actions.size(), 4, "All 3 base actions + throwing_axe must be open")
	assert_has(opened_actions, CombatActions.THROWING_AXE)


func test_one_tap_ability_throwing_axe_spends_charge_and_locks_next_round() -> void:
	var cfg: BalanceConfig = _make_variation_config()
	var catalog: DwarfPartCatalog = DwarfPartCatalog.create_default_stage2_catalog(cfg)
	var player_profile: DwarfProfile = _build_test_profile(
		catalog, cfg, &"head_horned", &"torso_blacksmith", &"legs_pegleg", "Торвальд Костолом"
	)
	var opp_profile: DwarfProfile = _build_test_profile(
		catalog, cfg, &"head_horned", &"torso_bouncer", &"legs_iron_boots", "Брин Вышибала"
	)

	var results: Array[RoundResult] = []
	var locked: Array[StringName] = []
	_connect_sig(_controller.player_action_locked, func(act: StringName) -> void:
		locked.append(act)
	)
	_connect_sig(_controller.round_resolved, func(res: RoundResult) -> void:
		results.append(res)
	)

	_controller.start_duel_from_profiles(
		player_profile, opp_profile, cfg, FixedActionBotStrategy.always_guard(), 101, "axe_duel"
	)

	# 1 тап по 4-й кнопке: throwing_axe пробивает guard на 12 HP и тратит единственный заряд.
	assert_true(_controller.submit_player_action(CombatActions.THROWING_AXE))
	assert_eq(locked.size(), 1)
	assert_eq(locked[0], CombatActions.THROWING_AXE)
	assert_eq(_controller.get_phase(), DuelController.Phase.PRESENTING)
	assert_eq(results.size(), 1)
	assert_eq(results[0].action_a.action_id, CombatActions.THROWING_AXE)
	assert_eq(results[0].next_state.fighter_a.ability_charges, 0)
	assert_eq(results[0].next_state.fighter_b.hp, opp_profile.stats.max_hp - 12, "Axe pierces guard for 12 HP")

	_controller.notify_presentation_finished()
	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(_controller.get_player_ability_unavailable_reason(), RoundResult.ERR_NO_ABILITY_CHARGES)
	assert_not_has(_controller.get_available_player_actions(), CombatActions.THROWING_AXE)
	assert_false(
		_controller.submit_player_action(CombatActions.THROWING_AXE),
		"Spent ability must be rejected on next round"
	)
	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING)


func test_ale_gulp_cooldown_blocks_r_plus_1_and_2_then_reopens() -> void:
	var cfg: BalanceConfig = _make_variation_config()
	var catalog: DwarfPartCatalog = DwarfPartCatalog.create_default_stage2_catalog(cfg)
	var player_profile: DwarfProfile = _build_test_profile(
		catalog, cfg, &"head_horned", &"torso_brewer", &"legs_pegleg", "Снорри Пивовар"
	)
	var opp_profile: DwarfProfile = _build_test_profile(
		catalog, cfg, &"head_horned", &"torso_bouncer", &"legs_pegleg", "Брин Вышибала"
	)

	_controller.start_duel_from_profiles(
		player_profile, opp_profile, cfg, FixedActionBotStrategy.always_guard(), 202, "ale_cd_duel"
	)

	# Раунд 1: используем 1-й заряд ale_gulp (КД = 2 -> next_available_round = 1 + 2 + 1 = 4).
	assert_eq(_controller.get_player_ability_unavailable_reason(), RoundResult.ERR_NONE)
	assert_true(_controller.submit_player_action(CombatActions.ALE_GULP))
	assert_eq(_controller.get_state().fighter_a.ability_charges, 1)
	assert_eq(_controller.get_state().fighter_a.next_available_round, 4)
	_controller.notify_presentation_finished()

	# Раунд 2: на КД.
	assert_eq(_controller.get_state().round_index, 2)
	assert_eq(_controller.get_player_ability_unavailable_reason(), RoundResult.ERR_ABILITY_ON_COOLDOWN)
	assert_false(_controller.submit_player_action(CombatActions.ALE_GULP), "Ale must be blocked on R+1")
	assert_true(_controller.submit_player_action(CombatActions.GUARD))
	_controller.notify_presentation_finished()

	# Раунд 3: всё ещё на КД.
	assert_eq(_controller.get_state().round_index, 3)
	assert_eq(_controller.get_player_ability_unavailable_reason(), RoundResult.ERR_ABILITY_ON_COOLDOWN)
	assert_false(_controller.submit_player_action(CombatActions.ALE_GULP), "Ale must be blocked on R+2")
	assert_true(_controller.submit_player_action(CombatActions.GUARD))
	_controller.notify_presentation_finished()

	# Раунд 4: снова доступен 2-й заряд.
	assert_eq(_controller.get_state().round_index, 4)
	assert_eq(_controller.get_player_ability_unavailable_reason(), RoundResult.ERR_NONE)
	assert_has(_controller.get_available_player_actions(), CombatActions.ALE_GULP)
	assert_true(_controller.submit_player_action(CombatActions.ALE_GULP))
	assert_eq(_controller.get_state().fighter_a.ability_charges, 0)
	_controller.notify_presentation_finished()

	# Раунд 5: заряды кончились.
	assert_eq(_controller.get_player_ability_unavailable_reason(), RoundResult.ERR_NO_ABILITY_CHARGES)
	assert_false(_controller.submit_player_action(CombatActions.ALE_GULP))


func test_ability_unavailable_reason_low_sp_and_core_lab_fighter() -> void:
	# 1) В IDLE причина — ERR_INVALID_ACTOR.
	assert_eq(_controller.get_player_ability_unavailable_reason(), RoundResult.ERR_INVALID_ACTOR)

	# 2) У фиксированного бойца Core Lab нет активки -> ERR_ABILITY_NOT_OWNED.
	_start_fixed_duel(RandomBotStrategy.new(), 5, "no_ability_duel")
	assert_eq(_controller.get_player_ability_unavailable_reason(), RoundResult.ERR_ABILITY_NOT_OWNED)
	assert_eq(_controller.get_bot_display_name(), "Случайный")

	# 3) У torso_blacksmith при 9 SP (< 10) -> ERR_INSUFFICIENT_STAMINA.
	var low_cfg: BalanceConfig = _make_variation_config()
	low_cfg.starting_stamina = 9
	var catalog: DwarfPartCatalog = DwarfPartCatalog.create_default_stage2_catalog(low_cfg)
	var player_profile: DwarfProfile = _build_test_profile(
		catalog, low_cfg, &"head_horned", &"torso_blacksmith", &"legs_pegleg", "Хальвор Костолом"
	)
	var opp_profile: DwarfProfile = _build_test_profile(
		catalog, low_cfg, &"head_horned", &"torso_bouncer", &"legs_pegleg", "Брин Вышибала"
	)
	_controller.start_duel_from_profiles(
		player_profile, opp_profile, low_cfg, FixedActionBotStrategy.always_guard(), 6, "low_sp_axe"
	)
	assert_eq(_controller.get_player_ability_unavailable_reason(), RoundResult.ERR_INSUFFICIENT_STAMINA)
	assert_false(_controller.submit_player_action(CombatActions.THROWING_AXE))


func test_main_variation_rematch_keeps_player_and_rotates_opponent() -> void:
	var packed: PackedScene = ResourceLoader.load("res://src/main.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var main_node: Main = packed.instantiate() as Main
	main_node.forced_mode = Main.AppMode.VARIATION
	main_node.persistence_enabled = false
	add_child_auto_free(main_node)

	var cfg: BalanceConfig = _make_variation_config()
	var catalog: DwarfPartCatalog = DwarfPartCatalog.create_default_stage2_catalog(cfg)
	main_node.configure_variation_runtime(catalog, cfg)
	assert_true(main_node.is_variation_enabled(), "Variation mode must activate with complete catalog")

	main_node.reroll_player_and_start_duel(1001, 2001, 3001)
	var ctrl: DuelController = main_node.get_duel_controller()
	assert_eq(ctrl.get_phase(), DuelController.Phase.SELECTING)

	var st1: DuelState = ctrl.get_state()
	assert_eq(st1.ruleset_version, "0.3-variation")
	assert_not_null(st1.fighter_a.profile)
	assert_not_null(st1.fighter_b.profile)
	var player_id_1: String = st1.fighter_a.profile.dwarf_id
	var player_name_1: String = st1.fighter_a.display_name
	var opp_id_1: String = st1.fighter_b.profile.dwarf_id

	# Играем 1 раунд (чтобы изменить HP/SP), затем делаем rematch через start_new_duel.
	assert_true(ctrl.submit_player_action(CombatActions.GUARD))
	ctrl.notify_presentation_finished()

	main_node.start_new_duel(3002, 2002)
	var st2: DuelState = ctrl.get_state()
	assert_eq(st2.round_index, 1, "Rematch must reset round to 1")
	assert_eq(st2.fighter_a.profile.dwarf_id, player_id_1, "Rematch must keep current player dwarf")
	assert_eq(st2.fighter_a.display_name, player_name_1)
	assert_eq(st2.fighter_a.hp, st2.fighter_a.stats.max_hp, "Rematch must restore full HP")
	assert_eq(st2.fighter_a.ability_charges, st2.fighter_a.ability_max_charges, "Rematch must restore charges")
	assert_ne(st2.fighter_b.profile.dwarf_id, opp_id_1, "Rematch must generate a new opponent")


func test_main_variation_reroll_and_bot_selection_and_fixed_fallback() -> void:
	var packed: PackedScene = ResourceLoader.load("res://src/main.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var main_node: Main = packed.instantiate() as Main
	main_node.forced_mode = Main.AppMode.VARIATION
	main_node.persistence_enabled = false
	add_child_auto_free(main_node)

	var cfg: BalanceConfig = _make_variation_config()
	var catalog: DwarfPartCatalog = DwarfPartCatalog.create_default_stage2_catalog(cfg)
	main_node.configure_variation_runtime(catalog, cfg)

	# Проверка выбора конкретного профиля бота.
	main_node.select_bot_profile(&"bot_provoker")
	main_node.reroll_player_and_start_duel(111, 222, 333)
	var ctrl: DuelController = main_node.get_duel_controller()
	assert_eq(ctrl.get_bot_strategy_id(), &"bot_provoker")
	assert_eq(ctrl.get_bot_display_name(), "Провокатор")

	var first_profile: DwarfProfile = main_node.get_current_player_profile()
	assert_not_null(first_profile)

	# Интерактивный реролл без явного seed должен сгенерировать другого дварфа и сбросить раунд.
	main_node.select_bot_profile(&"bot_aggressor")
	main_node.reroll_player_and_start_duel()
	var second_profile: DwarfProfile = main_node.get_current_player_profile()
	assert_not_null(second_profile)
	assert_ne(second_profile.dwarf_id, first_profile.dwarf_id, "Reroll must produce a new player dwarf")
	assert_eq(ctrl.get_bot_strategy_id(), &"bot_aggressor")
	assert_eq(ctrl.get_bot_display_name(), "Агрессор")
	assert_eq(ctrl.get_state().round_index, 1)

	# Явный Core Lab fallback работает даже при включённом Variation.
	main_node.start_fixed_duel(77)
	var fixed_state: DuelState = ctrl.get_state()
	assert_null(fixed_state.fighter_a.profile, "Fixed duel has no DwarfProfile")
	assert_eq(fixed_state.fighter_a.ability_id, &"")
	assert_eq(fixed_state.ruleset_version, "0.2-core-lab")
	assert_eq(ctrl.get_bot_display_name(), "Случайный")

	# Переключатель set_core_lab_mode(true) удерживает Core Lab даже после rematch.
	main_node.set_core_lab_mode(true)
	assert_false(main_node.is_variation_enabled())
	assert_eq(ctrl.get_state().ruleset_version, "0.2-core-lab")
	assert_eq(ctrl.get_state().fighter_a.hp, 75)
	main_node.start_new_duel(88)
	assert_eq(ctrl.get_state().ruleset_version, "0.2-core-lab")
	assert_eq(ctrl.get_state().fighter_a.hp, 75)


func test_main_loads_real_stage2_tres_content_when_present() -> void:
	if not ResourceLoader.exists(Main.PART_CATALOG_PATH):
		return
	var packed: PackedScene = ResourceLoader.load("res://src/main.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return
	var main_node: Main = packed.instantiate() as Main
	main_node.forced_mode = Main.AppMode.VARIATION
	main_node.persistence_enabled = false
	add_child_auto_free(main_node)

	assert_true(main_node.is_variation_enabled(), "Main must enable Variation when catalog .tres exists")
	assert_not_null(main_node.get_part_catalog())
	assert_eq(main_node.get_balance_config().ruleset_version, "0.3-variation")
	var st: DuelState = main_node.get_duel_controller().get_state()
	assert_not_null(st)
	assert_eq(st.ruleset_version, "0.3-variation")
	assert_not_null(st.fighter_a.profile)
	assert_not_null(st.fighter_b.profile)
	assert_true(CombatActions.is_ability_action(st.fighter_a.ability_id))


func _make_isolated_main_save_path(tag: String) -> String:
	var path: String = "user://test_main_career/p%d_%s.json" % [OS.get_process_id(), tag]
	var store: CareerSaveStore = CareerSaveStore.new(path)
	var _rm1: Error = store.delete_save()
	var _rm2: Error = store.delete_corrupt_backup()
	_temp_save_stores.append(store)
	return path


func _drive_controller_to_finish(ctrl: DuelController) -> DuelState:
	var guard_iters: int = 0
	while ctrl.get_phase() != DuelController.Phase.FINISHED and guard_iters < 30:
		guard_iters += 1
		assert_eq(ctrl.get_phase(), DuelController.Phase.SELECTING)
		var available: Array[StringName] = ctrl.get_available_player_actions()
		var choice: StringName = CombatActions.STRIKE if available.has(CombatActions.STRIKE) else CombatActions.TAUNT
		assert_true(ctrl.submit_player_action(choice))
		ctrl.notify_presentation_finished()
	assert_eq(ctrl.get_phase(), DuelController.Phase.FINISHED)
	return ctrl.get_state()


func test_controller_exposes_initial_state_and_round_results_for_career_stats() -> void:
	assert_null(_controller.get_initial_state(), "Initial state must be null in IDLE")
	assert_true(_controller.get_round_results().is_empty(), "Round results must be empty in IDLE")

	var cfg: BalanceConfig = _make_variation_config()
	var catalog: DwarfPartCatalog = DwarfPartCatalog.create_default_stage2_catalog(cfg)
	var player_prof: DwarfProfile = _build_test_profile(
		catalog, cfg, &"head_horned", &"torso_blacksmith", &"legs_pegleg", "Торвальд Костолом"
	)
	var opp_prof: DwarfProfile = _build_test_profile(
		catalog, cfg, &"head_horned", &"torso_bouncer", &"legs_pegleg", "Брин Вышибала"
	)
	_controller.start_duel_from_profiles(
		player_prof, opp_prof, cfg, FixedActionBotStrategy.always_taunt(), 77, "career_stats_duel"
	)

	var init_st: DuelState = _controller.get_initial_state()
	assert_not_null(init_st)
	assert_eq(init_st.fighter_a.stamina, 40)
	assert_true(_controller.get_round_results().is_empty())

	var final_st: DuelState = _drive_controller_to_finish(_controller)
	var results: Array[RoundResult] = _controller.get_round_results()
	assert_eq(results.size(), final_st.history.size(), "Round results count must match played rounds")
	assert_eq(_controller.get_initial_state().fighter_a.stamina, 40, "Initial snapshot must stay immutable")

	var career: CareerState = CareerService.create_career(player_prof, "career_test_1")
	var rec: CareerRecordResult = CareerService.record_duel(career, init_st, final_st, results, cfg)
	assert_true(rec.ok)
	assert_eq(rec.career.stats.wins, 1)
	assert_eq(rec.career.stats.total_rounds, results.size())
	assert_true(rec.career.stats.strike_uses > 0)
	assert_true(rec.career.stats.physical_damage_dealt > 0)


func test_main_career_full_cycle_birth_duel_retirement_successor_and_save() -> void:
	var save_file: String = _make_isolated_main_save_path("full_cycle")
	var packed: PackedScene = ResourceLoader.load("res://src/main.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return

	var main_node: Main = packed.instantiate() as Main
	main_node.forced_mode = Main.AppMode.CAREER
	main_node.save_path = save_file
	main_node.persistence_enabled = true
	add_child_auto_free(main_node)

	assert_true(main_node.is_career_enabled(), "Main must run in CAREER mode")
	assert_eq(main_node.get_screen_state(), Main.ScreenState.BIRTH, "Fresh dynasty must open on BIRTH")
	assert_true(main_node.get_save_store().has_save(), "Fresh dynasty must auto-save immediately")

	var gen1_career: CareerState = main_node.get_active_career()
	assert_not_null(gen1_career)
	assert_eq(gen1_career.get_generation(), 1)
	var gen1_torso_id: StringName = gen1_career.profile.torso.part_id

	# Входим в таверну и проводим дуэли до 3 побед или 3 поражений.
	main_node.enter_tavern(101, 201)
	var ctrl: DuelController = main_node.get_duel_controller()
	var safety: int = 0
	while not main_node.get_active_career().is_finished() and safety < 12:
		safety += 1
		if ctrl.get_phase() == DuelController.Phase.FINISHED:
			main_node.start_new_duel(101 + safety, 201 + safety)
		var _fin: DuelState = _drive_controller_to_finish(ctrl)

	var finished_career: CareerState = main_node.get_active_career()
	assert_true(finished_career.is_finished(), "Career must finish after 3W or 3L")
	assert_ne(finished_career.title_id, &"", "Finished career must have evaluated title")
	assert_ne(finished_career.recommended_slot, &"", "Finished career must have recommended_slot")

	# Переходим на экран Пенсии и выбираем наследование Торса.
	main_node.open_retirement_screen()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.RETIREMENT)

	var inherited_ok: bool = main_node.confirm_inheritance(DwarfSlots.TORSO, 9090)
	assert_true(inherited_ok, "confirm_inheritance must succeed on finished career")
	assert_eq(main_node.get_screen_state(), Main.ScreenState.BIRTH, "Successor must open on BIRTH")

	var gen2_career: CareerState = main_node.get_active_career()
	assert_eq(gen2_career.get_generation(), 2)
	assert_eq(gen2_career.stats.duels_played, 0)
	assert_eq(gen2_career.profile.inherited_slot, DwarfSlots.TORSO)
	assert_eq(gen2_career.profile.inherited_part_id, gen1_torso_id)
	assert_eq(gen2_career.profile.torso.part_id, gen1_torso_id)
	assert_eq(main_node.get_dynasty_state().ancestors.size(), 1)

	# Проверяем, что сохранение на диске отражает поколение #2 и 1 предка.
	var reload_res: CareerSaveStore.LoadResult = main_node.get_save_store().load_dynasty(
		main_node.get_part_catalog(),
		main_node.get_balance_config()
	)
	assert_eq(reload_res.status, CareerSaveStore.LoadStatus.OK)
	assert_eq(reload_res.dynasty.active_career.get_generation(), 2)
	assert_eq(reload_res.dynasty.ancestors.size(), 1)


func test_main_career_restores_retirement_screen_after_restart() -> void:
	var save_file: String = _make_isolated_main_save_path("restore_retirement")
	var cfg: BalanceConfig = _make_variation_config()
	var catalog: DwarfPartCatalog = DwarfPartCatalog.create_default_stage2_catalog(cfg)
	var dynasty: DynastyState = CareerService.start_new_dynasty(catalog, cfg, 404)
	for i: int in range(3):
		var fa: CombatantState = CombatResolver.create_fixed_fighter(&"player", "P", cfg)
		var fb: CombatantState = CombatResolver.create_fixed_fighter(&"opponent", "O", cfg)
		fb.hp = 0
		var st: DuelState = CombatResolver.create_initial_state("saved_d%d" % i, fa, fb, cfg)
		st.finished = true
		st.outcome = DuelState.Outcome.WINNER_A
		st.end_reason = DuelState.EndReason.KO
		var rec: CareerRecordResult = CareerService.record_duel(dynasty.active_career, null, st, [], cfg)
		assert_true(rec.ok)
		dynasty.active_career = rec.career
		dynasty.duel_counter += 1

	var store: CareerSaveStore = CareerSaveStore.new(save_file)
	assert_eq(store.save_dynasty(dynasty), OK)

	# Имитируем перезапуск игры: новый Main читает тот же save_file.
	var packed: PackedScene = ResourceLoader.load("res://src/main.tscn") as PackedScene
	var restarted: Main = packed.instantiate() as Main
	restarted.forced_mode = Main.AppMode.CAREER
	restarted.save_path = save_file
	restarted.persistence_enabled = true
	add_child_auto_free(restarted)

	assert_eq(
		restarted.get_screen_state(),
		Main.ScreenState.RETIREMENT,
		"Restart with finished career must open RETIREMENT screen directly"
	)
	assert_eq(restarted.get_active_career().stats.wins, 3)
	assert_eq(restarted.get_active_career().outcome, CareerState.Outcome.CHAMPION)


func test_main_career_resumes_in_duel_and_recovers_from_corrupt_save() -> void:
	# 1. Возобновление активной карьеры с duels_played > 0 -> сразу DUEL с уникальным duel_id.
	var resume_file: String = _make_isolated_main_save_path("resume_duel")
	var cfg: BalanceConfig = _make_variation_config()
	var catalog: DwarfPartCatalog = DwarfPartCatalog.create_default_stage2_catalog(cfg)
	var dynasty: DynastyState = CareerService.start_new_dynasty(catalog, cfg, 505)
	var fa: CombatantState = CombatResolver.create_fixed_fighter(&"player", "P", cfg)
	var fb: CombatantState = CombatResolver.create_fixed_fighter(&"opponent", "O", cfg)
	fb.hp = 0
	var d1: DuelState = CombatResolver.create_initial_state("career_g1_d1", fa, fb, cfg)
	d1.finished = true
	d1.outcome = DuelState.Outcome.WINNER_A
	d1.end_reason = DuelState.EndReason.KO
	var r1: CareerRecordResult = CareerService.record_duel(dynasty.active_career, null, d1, [], cfg)
	assert_true(r1.ok)
	dynasty.active_career = r1.career
	dynasty.duel_counter = 1
	assert_eq(CareerSaveStore.new(resume_file).save_dynasty(dynasty), OK)

	var packed: PackedScene = ResourceLoader.load("res://src/main.tscn") as PackedScene
	var resumed: Main = packed.instantiate() as Main
	resumed.forced_mode = Main.AppMode.CAREER
	resumed.save_path = resume_file
	resumed.persistence_enabled = true
	add_child_auto_free(resumed)

	assert_eq(resumed.get_screen_state(), Main.ScreenState.DUEL, "Active career with duels_played > 0 resumes in DUEL")
	var resumed_ctrl: DuelController = resumed.get_duel_controller()
	assert_eq(resumed_ctrl.get_phase(), DuelController.Phase.SELECTING)
	assert_ne(resumed_ctrl.get_state().duel_id, "career_g1_d1", "Resumed duel_id must not collide with recorded ids")

	# 2. Восстановление из битого JSON -> бэкап .corrupt.json + свежая династия gen=1 на BIRTH.
	var corrupt_file: String = _make_isolated_main_save_path("corrupt_boot")
	var _dir_err: Error = DirAccess.make_dir_recursive_absolute(corrupt_file.get_base_dir())
	var f: FileAccess = FileAccess.open(corrupt_file, FileAccess.WRITE)
	assert_not_null(f)
	if f != null:
		f.store_string("{broken json")
		f.close()

	var recovered: Main = packed.instantiate() as Main
	recovered.forced_mode = Main.AppMode.CAREER
	recovered.save_path = corrupt_file
	recovered.persistence_enabled = true
	add_child_auto_free(recovered)

	assert_eq(recovered.get_screen_state(), Main.ScreenState.BIRTH)
	assert_eq(recovered.get_active_career().get_generation(), 1)
	assert_true(FileAccess.file_exists(recovered.get_save_store().get_corrupt_backup_path()))


func test_main_forced_variation_mode_does_not_touch_save_file() -> void:
	var unused_save: String = _make_isolated_main_save_path("variation_no_save")
	var packed: PackedScene = ResourceLoader.load("res://src/main.tscn") as PackedScene
	var main_node: Main = packed.instantiate() as Main
	main_node.forced_mode = Main.AppMode.VARIATION
	main_node.save_path = unused_save
	main_node.persistence_enabled = false
	add_child_auto_free(main_node)

	assert_false(main_node.is_career_enabled())
	assert_true(main_node.is_variation_enabled())
	assert_eq(main_node.get_screen_state(), Main.ScreenState.DUEL)
	assert_false(FileAccess.file_exists(unused_save), "Variation mode must not write save file")


func _make_isolated_main_settings_path(tag: String) -> String:
	var path: String = "user://test_main_settings/p%d_%s.json" % [OS.get_process_id(), tag]
	var store: SettingsStore = SettingsStore.new(path)
	var _rm: Error = store.delete_settings()
	_temp_settings_stores.append(store)
	return path


func test_controller_pause_freezes_timer_and_blocks_input_then_resumes() -> void:
	_start_fixed_duel(FixedActionBotStrategy.always_guard(), 11, "pause_test")
	assert_false(_controller.is_paused())
	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING)

	_controller.step_time(2.0)
	var left_before_pause: float = _controller.get_selection_time_left()
	assert_approx_eq(left_before_pause, _config.selection_duration_sec - 2.0, 0.001)

	# Пауза в SELECTING замораживает таймер и блокирует ввод.
	_controller.set_paused(true)
	assert_true(_controller.is_paused())
	_controller.step_time(15.0)
	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING, "Timer must not expire while paused")
	assert_approx_eq(_controller.get_selection_time_left(), left_before_pause, 0.001)
	assert_false(_controller.submit_player_action(CombatActions.STRIKE), "Input must be blocked while paused")

	# Снятие паузы возвращает отсчёт и приём ввода.
	_controller.set_paused(false)
	assert_false(_controller.is_paused())
	_controller.step_time(1.0)
	assert_approx_eq(_controller.get_selection_time_left(), left_before_pause - 1.0, 0.001)
	assert_true(_controller.submit_player_action(CombatActions.STRIKE))
	assert_eq(_controller.get_phase(), DuelController.Phase.PRESENTING)

	# Пауза в PRESENTING также замораживает таймер презентации.
	_controller.set_paused(true)
	_controller.step_time(_config.presentation_timeout_sec + 5.0)
	assert_eq(_controller.get_phase(), DuelController.Phase.PRESENTING, "Presentation must freeze while paused")
	_controller.set_paused(false)
	_controller.step_time(_config.presentation_timeout_sec + 0.1)
	assert_eq(_controller.get_phase(), DuelController.Phase.SELECTING)
	assert_eq(_controller.get_state().round_index, 2)


func test_controller_reset_to_idle_aborts_duel_cleanly() -> void:
	_start_fixed_duel(FixedActionBotStrategy.always_guard(), 12, "reset_idle_test")
	assert_true(_controller.submit_player_action(CombatActions.STRIKE))
	_controller.set_paused(true)

	_controller.reset_to_idle()
	assert_eq(_controller.get_phase(), DuelController.Phase.IDLE)
	assert_false(_controller.is_paused(), "reset_to_idle must clear paused flag")
	assert_null(_controller.get_state())
	assert_null(_controller.get_initial_state())
	assert_true(_controller.get_round_results().is_empty())
	assert_true(_controller.get_available_player_actions().is_empty())
	assert_false(_controller.submit_player_action(CombatActions.GUARD))


func test_main_stage4_navigation_menu_hall_rules_pause_and_settings_persistence() -> void:
	var save_file: String = _make_isolated_main_save_path("stage4_nav")
	var settings_file: String = _make_isolated_main_settings_path("stage4_nav")
	var packed: PackedScene = ResourceLoader.load("res://src/main.tscn") as PackedScene
	assert_not_null(packed)
	if packed == null:
		return

	var main_node: Main = packed.instantiate() as Main
	main_node.forced_mode = Main.AppMode.AUTO
	main_node.save_path = save_file
	main_node.settings_path = settings_file
	main_node.persistence_enabled = true
	add_child_auto_free(main_node)

	assert_not_null(main_node.get_audio_sfx_manager())
	assert_not_null(main_node.get_settings_store())
	assert_true(main_node.is_sound_enabled(), "Fresh settings must default to sound_enabled=true")
	assert_false(FileAccess.file_exists(settings_file), "Boot must not write settings.json until toggled")

	var has_menu_scene: bool = ResourceLoader.exists(Main.MAIN_MENU_SCENE_PATH)
	if has_menu_scene:
		assert_eq(main_node.get_screen_state(), Main.ScreenState.MAIN_MENU, "AUTO with MainMenuScreen opens MAIN_MENU")
		assert_false(FileAccess.file_exists(save_file), "Opening MAIN_MENU without save must not create career_save.json")

	# Переключение звука сохраняется в settings.json и синхронизируется с AudioSfxManager.
	main_node.set_sound_enabled(false)
	assert_false(main_node.is_sound_enabled())
	assert_false(main_node.get_audio_sfx_manager().is_enabled())
	assert_true(FileAccess.file_exists(settings_file), "set_sound_enabled must persist settings.json")

	# Продолжение без сейва создаёт свежую династию на BIRTH.
	main_node.continue_dynasty()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.BIRTH)
	assert_true(FileAccess.file_exists(save_file), "Starting dynasty must persist career_save.json")

	# Вход в дуэль и проверка паузы через RulesOverlay.
	main_node.enter_tavern(101, 201)
	assert_eq(main_node.get_screen_state(), Main.ScreenState.DUEL)
	var ctrl: DuelController = main_node.get_duel_controller()
	assert_eq(ctrl.get_phase(), DuelController.Phase.SELECTING)
	var time_before: float = ctrl.get_selection_time_left()

	main_node.open_rules_overlay()
	assert_true(main_node.is_rules_overlay_open())
	assert_true(ctrl.is_paused(), "Opening RulesOverlay must pause DuelController")
	ctrl.step_time(8.0)
	assert_approx_eq(ctrl.get_selection_time_left(), time_before, 0.001)
	assert_false(ctrl.submit_player_action(CombatActions.GUARD))

	main_node.close_rules_overlay()
	assert_false(main_node.is_rules_overlay_open())
	assert_false(ctrl.is_paused(), "Closing RulesOverlay must unpause DuelController")

	# Выход в Главное меню во время незавершённой дуэли сбрасывает контроллер в IDLE.
	main_node.open_main_menu()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.MAIN_MENU)
	assert_eq(ctrl.get_phase(), DuelController.Phase.IDLE)

	# Переход в Зал предков и сброс династии (сброс династии не должен сбрасывать настройки звука!).
	main_node.open_hall_of_ancestors()
	assert_eq(main_node.get_screen_state(), Main.ScreenState.HALL_OF_ANCESTORS)
	main_node.start_new_dynasty(777)
	assert_eq(main_node.get_screen_state(), Main.ScreenState.BIRTH)
	assert_false(main_node.is_sound_enabled(), "Resetting dynasty must NOT reset sound settings")

	# Перезапуск Main восстанавливает sound_enabled=false из settings.json.
	var restarted: Main = packed.instantiate() as Main
	restarted.forced_mode = Main.AppMode.AUTO
	restarted.save_path = save_file
	restarted.settings_path = settings_file
	restarted.persistence_enabled = true
	add_child_auto_free(restarted)
	assert_false(restarted.is_sound_enabled(), "Restarted Main must restore sound_enabled=false")
	assert_false(restarted.get_audio_sfx_manager().is_enabled())


func test_export_presets_web_config_is_single_threaded_without_coop_coep() -> void:
	assert_true(FileAccess.file_exists("res://export_presets.cfg"), "export_presets.cfg must exist in project root")
	var cfg: ConfigFile = ConfigFile.new()
	var err: Error = cfg.load("res://export_presets.cfg")
	assert_eq(err, OK, "export_presets.cfg must parse cleanly as ConfigFile")
	if err != OK:
		return

	assert_eq(String(cfg.get_value("preset.0", "name", "")), "Web")
	assert_eq(String(cfg.get_value("preset.0", "platform", "")), "Web")
	assert_true(bool(cfg.get_value("preset.0", "runnable", false)))
	assert_eq(String(cfg.get_value("preset.0", "export_filter", "")), "all_resources")
	assert_eq(String(cfg.get_value("preset.0", "export_path", "")), "exports/web/index.html")

	var exclude_str: String = String(cfg.get_value("preset.0", "exclude_filter", ""))
	assert_true(exclude_str.contains("sandbox/*"), "exclude_filter must exclude sandbox/*")
	assert_true(exclude_str.contains("tests/*"), "exclude_filter must exclude tests/*")
	assert_true(exclude_str.contains("tools/*"), "exclude_filter must exclude tools/*")
	assert_true(exclude_str.contains("docs/*"), "exclude_filter must exclude docs/*")

	assert_false(
		bool(cfg.get_value("preset.0.options", "variant/thread_support", true)),
		"Web preset must disable thread_support (no COOP/COEP required)"
	)
	assert_false(bool(cfg.get_value("preset.0.options", "variant/extensions_support", true)))
	assert_eq(int(cfg.get_value("preset.0.options", "html/canvas_resize_policy", -1)), 2)
	assert_eq(int(cfg.get_value("preset.0.options", "progressive_web_app/orientation", -1)), 2)
	if bool(cfg.get_value("preset.0.options", "vram_texture_compression/for_mobile", false)):
		assert_true(
			bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc", false)),
			"Web export with for_mobile=true requires rendering/textures/vram_compression/import_etc2_astc=true"
		)
	if bool(cfg.get_value("preset.0.options", "vram_texture_compression/for_desktop", false)):
		assert_true(
			bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_s3tc_bptc", false)),
			"Web export with for_desktop=true requires rendering/textures/vram_compression/import_s3tc_bptc=true"
		)
	assert_eq(
		String(ProjectSettings.get_setting("display/window/stretch/aspect", "")),
		"keep",
		"Portrait 9:16 layout must use stretch/aspect='keep' so wide 16:9/21:9 monitors stay centered"
	)
	var clear_col: Color = ProjectSettings.get_setting(
		"rendering/environment/defaults/default_clear_color",
		Color.MAGENTA
	) as Color
	assert_approx_eq(clear_col.r, 0.06, 0.002)
	assert_approx_eq(clear_col.g, 0.05, 0.002)
	assert_approx_eq(clear_col.b, 0.07, 0.002)
