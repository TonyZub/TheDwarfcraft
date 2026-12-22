class_name CounterLastBotStrategy
extends BotStrategy
## Контрольная стратегия: контрит последнее раскрытое действие соперника.
## В 1-м раунде (когда история пуста) выбирает равномерно случайно через переданный rng.


func get_strategy_id() -> StringName:
	return &"counter_last"


func choose_action(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig,
	rng: RandomNumberGenerator
) -> StringName:
	var available: Array[StringName] = CombatResolver.get_available_actions(state, actor_id, config)
	if available.is_empty():
		return &""
	if state == null or state.history.is_empty():
		return _pick_uniform(available, rng)
	var last_entry: RoundHistoryEntry = state.history[state.history.size() - 1]
	var opp_last: StringName = _get_opponent_action_from_entry(state, actor_id, last_entry)
	return _pick_preferred_or_fallback(available, _counter_order_for(opp_last))
