class_name FixedActionBotStrategy
extends BotStrategy
## Контрольная стратегия: всегда пытается выбрать заданное действие,
## а при его недоступности (напр. нехватке SP) использует заданный fallback.

var _strategy_id: StringName = &"fixed"
var _preferred_action: StringName = CombatActions.GUARD
var _fallback_action: StringName = CombatActions.GUARD


func _init(
	p_preferred_action: StringName = CombatActions.GUARD,
	p_fallback_action: StringName = CombatActions.GUARD,
	p_strategy_id: StringName = &""
) -> void:
	_preferred_action = p_preferred_action
	_fallback_action = p_fallback_action
	if p_strategy_id != &"":
		_strategy_id = p_strategy_id
	else:
		_strategy_id = StringName("always_%s" % String(p_preferred_action))


static func always_strike(fallback: StringName = CombatActions.GUARD) -> FixedActionBotStrategy:
	return FixedActionBotStrategy.new(CombatActions.STRIKE, fallback, &"always_strike")


static func always_guard() -> FixedActionBotStrategy:
	return FixedActionBotStrategy.new(CombatActions.GUARD, CombatActions.TAUNT, &"always_guard")


static func always_taunt() -> FixedActionBotStrategy:
	return FixedActionBotStrategy.new(CombatActions.TAUNT, CombatActions.GUARD, &"always_taunt")


func get_strategy_id() -> StringName:
	return _strategy_id


func choose_action(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig,
	_rng: RandomNumberGenerator
) -> StringName:
	var available: Array[StringName] = CombatResolver.get_available_actions(state, actor_id, config)
	return _pick_preferred_or_fallback(available, [_preferred_action, _fallback_action])
