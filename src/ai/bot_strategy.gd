class_name BotStrategy
extends RefCounted
## Базовый интерфейс стратегии бота (Core Lab).
## Зависит только от src/domain/combat/ и переданного RandomNumberGenerator.


func get_strategy_id() -> StringName:
	return &"base_bot"


func choose_action(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig,
	rng: RandomNumberGenerator
) -> StringName:
	var available: Array[StringName] = CombatResolver.get_available_actions(state, actor_id, config)
	if available.is_empty():
		return &""
	if rng == null:
		return available[0]
	return available[rng.randi_range(0, available.size() - 1)]


static func _pick_preferred_or_fallback(
	available: Array[StringName],
	preferred_order: Array[StringName]
) -> StringName:
	if available.is_empty():
		return &""
	for candidate: StringName in preferred_order:
		if available.has(candidate):
			return candidate
	return available[0]


static func _pick_uniform(available: Array[StringName], rng: RandomNumberGenerator) -> StringName:
	if available.is_empty():
		return &""
	if rng == null:
		return available[0]
	return available[rng.randi_range(0, available.size() - 1)]


static func _pick_weighted(
	actions: Array[StringName],
	weights: Array[int],
	available: Array[StringName],
	rng: RandomNumberGenerator
) -> StringName:
	var filtered_actions: Array[StringName] = []
	var filtered_weights: Array[int] = []
	var total_weight: int = 0
	var count: int = mini(actions.size(), weights.size())
	for i: int in range(count):
		var act: StringName = actions[i]
		var weight: int = weights[i]
		if weight > 0 and available.has(act):
			filtered_actions.append(act)
			filtered_weights.append(weight)
			total_weight += weight
	if filtered_actions.is_empty():
		return _pick_uniform(available, rng)
	if rng == null or filtered_actions.size() == 1:
		return filtered_actions[0]
	var roll: int = rng.randi_range(1, total_weight)
	var acc: int = 0
	for i: int in range(filtered_actions.size()):
		acc += filtered_weights[i]
		if roll <= acc:
			return filtered_actions[i]
	return filtered_actions[filtered_actions.size() - 1]


static func _counter_order_for(opponent_action: StringName) -> Array[StringName]:
	match opponent_action:
		CombatActions.STRIKE:
			return [CombatActions.GUARD, CombatActions.STRIKE, CombatActions.TAUNT]
		CombatActions.GUARD:
			return [CombatActions.TAUNT, CombatActions.GUARD, CombatActions.STRIKE]
		CombatActions.TAUNT:
			return [CombatActions.STRIKE, CombatActions.TAUNT, CombatActions.GUARD]
		CombatActions.PASS:
			return [CombatActions.STRIKE, CombatActions.TAUNT, CombatActions.GUARD]
		_:
			return [CombatActions.GUARD, CombatActions.TAUNT, CombatActions.STRIKE]


static func _get_opponent_action_from_entry(
	state: DuelState,
	actor_id: StringName,
	entry: RoundHistoryEntry
) -> StringName:
	if state == null or entry == null:
		return &""
	if state.fighter_a != null and state.fighter_a.actor_id == actor_id:
		return entry.action_b
	if state.fighter_b != null and state.fighter_b.actor_id == actor_id:
		return entry.action_a
	return &""


static func _get_my_action_from_entry(
	state: DuelState,
	actor_id: StringName,
	entry: RoundHistoryEntry
) -> StringName:
	if state == null or entry == null:
		return &""
	if state.fighter_a != null and state.fighter_a.actor_id == actor_id:
		return entry.action_a
	if state.fighter_b != null and state.fighter_b.actor_id == actor_id:
		return entry.action_b
	return &""
