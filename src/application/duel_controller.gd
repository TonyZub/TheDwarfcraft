class_name DuelController
extends Node
## Контроллер дуэли (Core Lab v0.2 + Variation v0.3):
## конечный автомат, 1-тап ввод (базовые действия + активка), таймеры, делегирование в CombatResolver.
## Контракты: docs/architecture/core-lab-contract.md (§5), docs/architecture/stage2-variation-contract.md (§5).

const DEFAULT_PLAYER_ACTOR_ID: StringName = &"player"
const DEFAULT_OPPONENT_ACTOR_ID: StringName = &"opponent"

enum Phase {
	IDLE,
	SETUP,
	SELECTING,
	RESOLVING,
	PRESENTING,
	FINISHED,
}

signal duel_started(state: DuelState, config: BalanceConfig)
signal phase_changed(new_phase: Phase, old_phase: Phase)
signal round_opened(round_index: int, available_player_actions: Array[StringName], duration_sec: float)
signal selection_timer_updated(time_left_sec: float, duration_sec: float)
signal player_action_locked(action_id: StringName)
signal round_resolved(result: RoundResult)
signal duel_finished(final_state: DuelState, outcome: DuelState.Outcome, end_reason: DuelState.EndReason)

var _phase: Phase = Phase.IDLE
var _state: DuelState = null
var _initial_state: DuelState = null
var _round_results: Array[RoundResult] = []
var _config: BalanceConfig = null
var _transport: DuelTransport = null
var _player_id: StringName = &""
var _bot_id: StringName = &""

var _pending_player_action: ActionCommand = null
var _pending_bot_action: ActionCommand = null
var _expected_opponent_round: int = 0

var _selection_duration_sec: float = 0.0
var _selection_time_left_sec: float = 0.0
var _presentation_timeout_sec: float = 0.0
var _presentation_time_left_sec: float = 0.0

var _duel_counter: int = 0
var _finished_emitted: bool = false
var _paused: bool = false


func _ready() -> void:
	_sync_process_state()


func _process(delta: float) -> void:
	step_time(delta)


func start_duel_from_profiles(
	player_profile: DwarfProfile,
	opponent_profile: DwarfProfile,
	config: BalanceConfig,
	bot: BotStrategy,
	bot_seed: int,
	duel_id: String = ""
) -> void:
	var transport: LocalBotTransport = LocalBotTransport.new(bot, bot_seed)
	start_duel_from_profiles_with_transport(
		player_profile,
		opponent_profile,
		config,
		transport,
		duel_id
	)


func start_duel_from_profiles_with_transport(
	player_profile: DwarfProfile,
	opponent_profile: DwarfProfile,
	config: BalanceConfig,
	transport: DuelTransport,
	duel_id: String = ""
) -> void:
	if player_profile == null or opponent_profile == null:
		push_error("DuelController.start_duel_from_profiles_with_transport: player_profile and opponent_profile must not be null")
		return

	var resolved_cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var fighter_a: CombatantState = CombatResolver.create_fighter_from_profile(
		DEFAULT_PLAYER_ACTOR_ID,
		player_profile,
		resolved_cfg
	)
	var fighter_b: CombatantState = CombatResolver.create_fighter_from_profile(
		DEFAULT_OPPONENT_ACTOR_ID,
		opponent_profile,
		resolved_cfg
	)
	start_duel_with_transport(fighter_a, fighter_b, resolved_cfg, transport, duel_id)


func start_duel(
	fighter_a: CombatantState,
	fighter_b: CombatantState,
	config: BalanceConfig,
	bot: BotStrategy,
	bot_seed: int,
	duel_id: String = ""
) -> void:
	var transport: LocalBotTransport = LocalBotTransport.new(bot, bot_seed)
	start_duel_with_transport(fighter_a, fighter_b, config, transport, duel_id)


func start_duel_with_transport(
	fighter_a: CombatantState,
	fighter_b: CombatantState,
	config: BalanceConfig,
	transport: DuelTransport,
	duel_id: String = ""
) -> void:
	if fighter_a == null or fighter_b == null:
		push_error("DuelController.start_duel_with_transport: fighter_a and fighter_b must not be null")
		return

	_detach_transport(true)

	_config = config if config != null else BalanceConfig.new()
	var resolved_transport: DuelTransport = transport if transport != null else LocalBotTransport.new(RandomBotStrategy.new(), 0)
	_attach_transport(resolved_transport)

	_duel_counter += 1
	var resolved_duel_id: String = duel_id if not duel_id.is_empty() else "duel_%d" % _duel_counter

	_pending_player_action = null
	_pending_bot_action = null
	_expected_opponent_round = 0
	_round_results.clear()
	_selection_duration_sec = maxf(0.0, _config.selection_duration_sec)
	_selection_time_left_sec = 0.0
	_presentation_timeout_sec = maxf(0.0, _config.presentation_timeout_sec)
	_presentation_time_left_sec = 0.0
	_finished_emitted = false
	_paused = false

	_set_phase(Phase.SETUP)

	_state = CombatResolver.create_initial_state(resolved_duel_id, fighter_a, fighter_b, _config)
	_initial_state = _state.clone()
	_player_id = _state.fighter_a.actor_id
	_bot_id = _state.fighter_b.actor_id

	_transport.on_duel_started(_state.clone(), _config, _bot_id)
	duel_started.emit(_state.clone(), _config)

	# Защита на случай, если обработчик duel_started уже изменил фазу.
	if _phase != Phase.SETUP:
		return

	if _state.finished:
		_finish_duel()
		return

	_open_round()


func submit_player_action(action_id: StringName) -> bool:
	if _paused:
		return false
	if _phase != Phase.SELECTING:
		return false
	if _state == null or _config == null:
		return false
	if _pending_player_action != null:
		return false
	if not CombatResolver.is_action_available(_state, _player_id, action_id, _config):
		return false

	_pending_player_action = ActionCommand.new(_state.duel_id, _state.round_index, _player_id, action_id)
	player_action_locked.emit(action_id)

	if _transport != null:
		_transport.send_player_action(_pending_player_action.clone())

	if _phase == Phase.SELECTING and _pending_player_action != null and _pending_bot_action != null:
		_resolve_current_round()

	return true


func notify_presentation_finished() -> void:
	if _phase != Phase.PRESENTING:
		return
	_presentation_time_left_sec = 0.0

	if _state == null or _state.finished:
		_finish_duel()
		return

	_open_round()


func step_time(delta: float) -> void:
	if _paused or delta <= 0.0:
		return

	if _transport != null:
		_transport.poll(delta)

	match _phase:
		Phase.SELECTING:
			_selection_time_left_sec = maxf(0.0, _selection_time_left_sec - delta)
			selection_timer_updated.emit(_selection_time_left_sec, _selection_duration_sec)
			if _phase == Phase.SELECTING and _selection_time_left_sec <= 0.0:
				_handle_selection_timeout()
		Phase.PRESENTING:
			_presentation_time_left_sec = maxf(0.0, _presentation_time_left_sec - delta)
			if _phase == Phase.PRESENTING and _presentation_time_left_sec <= 0.0:
				notify_presentation_finished()
		_:
			pass


func set_paused(paused: bool) -> void:
	if _paused == paused:
		return
	_paused = paused
	_sync_process_state()


func is_paused() -> bool:
	return _paused


func reset_to_idle() -> void:
	_detach_transport(true)
	_paused = false
	_pending_player_action = null
	_pending_bot_action = null
	_expected_opponent_round = 0
	_selection_time_left_sec = 0.0
	_presentation_time_left_sec = 0.0
	_round_results.clear()
	_initial_state = null
	_state = null
	_finished_emitted = false
	_set_phase(Phase.IDLE)


func get_transport() -> DuelTransport:
	return _transport


func get_phase() -> Phase:
	return _phase


func get_state() -> DuelState:
	return _state.clone() if _state != null else null


func get_initial_state() -> DuelState:
	return _initial_state.clone() if _initial_state != null else null


func get_round_results() -> Array[RoundResult]:
	return _round_results.duplicate()


func get_config() -> BalanceConfig:
	return _config


func get_available_player_actions() -> Array[StringName]:
	if _state == null or _config == null or _phase != Phase.SELECTING:
		return []
	return CombatResolver.get_available_actions(_state, _player_id, _config)


func get_player_ability_unavailable_reason() -> StringName:
	if _state == null or _config == null:
		return RoundResult.ERR_INVALID_ACTOR
	return CombatResolver.get_ability_unavailable_reason(_state, _player_id, _config)


func get_bot_strategy_id() -> StringName:
	if _transport == null:
		return &""
	return _transport.get_opponent_strategy_id()


func get_bot_display_name() -> String:
	if _transport == null:
		return ""
	return _transport.get_opponent_display_name()


func get_selection_time_left() -> float:
	return _selection_time_left_sec


func get_selection_duration() -> float:
	return _selection_duration_sec


func _open_round() -> void:
	_pending_player_action = null
	_pending_bot_action = null
	_expected_opponent_round = _state.round_index
	if _transport != null:
		_transport.request_opponent_action(_state.clone(), _config)
	_selection_duration_sec = maxf(0.0, _config.selection_duration_sec)
	_selection_time_left_sec = _selection_duration_sec

	var available: Array[StringName] = CombatResolver.get_available_actions(_state, _player_id, _config)
	_set_phase(Phase.SELECTING)
	round_opened.emit(_state.round_index, available, _selection_duration_sec)


func _on_transport_opponent_action_ready(round_index: int, action_id: StringName) -> void:
	if _state == null or _config == null:
		return
	if round_index != _expected_opponent_round or round_index != _state.round_index:
		return
	if _pending_bot_action != null:
		return

	var chosen: StringName = action_id
	if not CombatResolver.is_action_available(_state, _bot_id, chosen, _config):
		var available: Array[StringName] = CombatResolver.get_available_actions(_state, _bot_id, _config)
		if not available.is_empty():
			push_warning(
				"DuelController: transport '%s' returned unavailable action '%s'; fallback to '%s'" % [
					String(_transport.get_transport_id()) if _transport != null else "unknown",
					String(chosen),
					String(available[0]),
				]
			)
			chosen = available[0]
		else:
			chosen = CombatActions.PASS

	_pending_bot_action = ActionCommand.new(_state.duel_id, _state.round_index, _bot_id, chosen)

	if _phase == Phase.SELECTING and _pending_player_action != null and _pending_bot_action != null:
		_resolve_current_round()


func _attach_transport(transport: DuelTransport) -> void:
	_transport = transport
	if _transport != null and not _transport.opponent_action_ready.is_connected(_on_transport_opponent_action_ready):
		var err: Error = _transport.opponent_action_ready.connect(_on_transport_opponent_action_ready)
		if err != OK:
			push_error("DuelController: failed to connect DuelTransport.opponent_action_ready (error %d)" % err)


func _detach_transport(clear_reference: bool) -> void:
	if _transport != null:
		if _transport.opponent_action_ready.is_connected(_on_transport_opponent_action_ready):
			_transport.opponent_action_ready.disconnect(_on_transport_opponent_action_ready)
		_transport.close()
	if clear_reference:
		_transport = null


func _handle_selection_timeout() -> void:
	if _phase != Phase.SELECTING or _state == null:
		return
	if _pending_player_action == null:
		_pending_player_action = ActionCommand.new(
			_state.duel_id,
			_state.round_index,
			_player_id,
			CombatActions.PASS
		)
	if _pending_bot_action == null:
		_pending_bot_action = ActionCommand.new(
			_state.duel_id,
			_state.round_index,
			_bot_id,
			CombatActions.PASS
		)
	_resolve_current_round()


func _resolve_current_round() -> void:
	if _phase != Phase.SELECTING or _state == null or _config == null:
		return

	var player_cmd: ActionCommand = _pending_player_action
	var bot_cmd: ActionCommand = _pending_bot_action
	_pending_player_action = null
	_pending_bot_action = null
	_selection_time_left_sec = 0.0

	_set_phase(Phase.RESOLVING)

	var result: RoundResult = CombatResolver.resolve_round(_state, player_cmd, bot_cmd, _config)
	if not result.ok or result.next_state == null:
		push_error("DuelController: CombatResolver.resolve_round failed with error '%s'" % String(result.error_code))
		_finish_duel()
		return

	_state = result.next_state.clone()
	_round_results.append(result)
	_presentation_timeout_sec = maxf(0.0, _config.presentation_timeout_sec)
	_presentation_time_left_sec = _presentation_timeout_sec

	_set_phase(Phase.PRESENTING)
	round_resolved.emit(result)


func _finish_duel() -> void:
	_pending_player_action = null
	_pending_bot_action = null
	_expected_opponent_round = 0
	_detach_transport(false)
	_selection_time_left_sec = 0.0
	_presentation_time_left_sec = 0.0
	_set_phase(Phase.FINISHED)
	if _finished_emitted or _state == null:
		return
	_finished_emitted = true
	duel_finished.emit(_state.clone(), _state.outcome, _state.end_reason)


func _set_phase(next_phase: Phase) -> void:
	if _phase == next_phase:
		return
	var previous_phase: Phase = _phase
	_phase = next_phase
	_sync_process_state()
	phase_changed.emit(_phase, previous_phase)


func _sync_process_state() -> void:
	set_process(not _paused and (_phase == Phase.SELECTING or _phase == Phase.PRESENTING))
