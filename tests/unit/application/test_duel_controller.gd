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


func before_each() -> void:
	_config = BalanceConfig.new()
	_controller = DuelController.new()
	add_child_auto_free(_controller)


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
