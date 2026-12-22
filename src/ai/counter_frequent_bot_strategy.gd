class_name CounterFrequentBotStrategy
extends BotStrategy
## Контрольная стратегия (GDD §7.1): наказывает наиболее частый предыдущий выбор соперника.
## При равенстве частот выбирает контрприём к последнему действию среди лидеров.


func get_strategy_id() -> StringName:
	return &"counter_frequent"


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

	var counts: Dictionary[StringName, int] = {
		CombatActions.STRIKE: 0,
		CombatActions.GUARD: 0,
		CombatActions.TAUNT: 0,
	}
	var last_seen_round: Dictionary[StringName, int] = {
		CombatActions.STRIKE: -1,
		CombatActions.GUARD: -1,
		CombatActions.TAUNT: -1,
	}

	var observed_any: bool = false
	for entry: RoundHistoryEntry in state.history:
		var opp_act: StringName = _get_opponent_action_from_entry(state, actor_id, entry)
		if counts.has(opp_act):
			counts[opp_act] = counts[opp_act] + 1
			last_seen_round[opp_act] = entry.round_index
			observed_any = true

	if not observed_any:
		return _pick_uniform(available, rng)

	var best_action: StringName = CombatActions.STRIKE
	var best_count: int = -1
	var best_last_round: int = -1
	for candidate: StringName in CombatActions.SELECTABLE_BASE:
		var c: int = counts[candidate]
		var r: int = last_seen_round[candidate]
		if c > best_count or (c == best_count and r > best_last_round):
			best_count = c
			best_last_round = r
			best_action = candidate

	return _pick_preferred_or_fallback(available, _counter_order_for(best_action))
