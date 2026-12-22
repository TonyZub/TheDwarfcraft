class_name RandomBotStrategy
extends BotStrategy
## Базовый бот Core Lab: равномерно выбирает действие из допустимых с помощью переданного rng.


func get_strategy_id() -> StringName:
	return &"random"


func choose_action(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig,
	rng: RandomNumberGenerator
) -> StringName:
	var available: Array[StringName] = CombatResolver.get_available_actions(state, actor_id, config)
	return _pick_uniform(available, rng)
