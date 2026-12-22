class_name StaminaAwareBotStrategy
extends BotStrategy
## Контрольная стратегия с учётом открытого SP обоих бойцов.
## Не ставит Защиту, когда соперник не может нанести Удар, и адаптирует вероятности по ресурсам.


func get_strategy_id() -> StringName:
	return &"stamina_aware"


func choose_action(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig,
	rng: RandomNumberGenerator
) -> StringName:
	var available: Array[StringName] = CombatResolver.get_available_actions(state, actor_id, config)
	if available.is_empty():
		return &""
	if state == null or config == null:
		return _pick_uniform(available, rng)

	var me: CombatantState = state.get_fighter(actor_id)
	var opp: CombatantState = state.get_opponent(actor_id)
	if me == null or opp == null:
		return _pick_uniform(available, rng)

	var strike_cost: int = CombatResolver.get_action_cost(CombatActions.STRIKE, config)
	var opp_can_strike: bool = opp.stamina >= strike_cost
	var me_can_strike: bool = available.has(CombatActions.STRIKE)

	# 1. Соперник не может бить -> Защита не поймает Удар; давим Насмешкой и редким Ударом.
	if not opp_can_strike:
		if me_can_strike:
			return _pick_weighted(
				[CombatActions.TAUNT, CombatActions.STRIKE],
				[65, 35],
				available,
				rng
			)
		return _pick_preferred_or_fallback(available, [CombatActions.TAUNT, CombatActions.GUARD])

	# 2. Сам бот не может бить -> смешиваем Насмешку и Защиту (чтобы не быть читаемым).
	if not me_can_strike:
		return _pick_weighted(
			[CombatActions.TAUNT, CombatActions.GUARD],
			[60, 40],
			available,
			rng
		)

	# 3. Оба могут бить: если у нас мало SP или у врага много SP, чаще ловим Удар Защитой.
	if me.stamina < strike_cost * 2 or opp.stamina >= strike_cost * 2:
		return _pick_weighted(
			[CombatActions.STRIKE, CombatActions.GUARD, CombatActions.TAUNT],
			[35, 40, 25],
			available,
			rng
		)

	return _pick_weighted(
		[CombatActions.STRIKE, CombatActions.GUARD, CombatActions.TAUNT],
		[40, 30, 30],
		available,
		rng
	)
