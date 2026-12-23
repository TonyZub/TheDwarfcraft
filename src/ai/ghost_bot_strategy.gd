class_name GhostBotStrategy
extends BotStrategy
## ИИ-стратегия «призрака» друга (Этап 5A + Stage 5B 5x5x5).
## Воспроизводит квантованный профиль привычек из GhostChallenge.
## Детерминирована по переданному rng, читает только публичный DuelState.

const STRATEGY_ID: StringName = &"ghost_bot"

var _challenge: GhostChallenge = null


func _init(p_challenge: GhostChallenge = null) -> void:
	_challenge = p_challenge.clone() if p_challenge != null else GhostChallenge.new()


func get_strategy_id() -> StringName:
	return STRATEGY_ID


func get_challenge() -> GhostChallenge:
	return _challenge


func choose_action(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig,
	rng: RandomNumberGenerator
) -> StringName:
	var available: Array[StringName] = CombatResolver.get_available_actions(state, actor_id, config)
	if available.is_empty():
		return &""
	if state == null or config == null or _challenge == null:
		return _pick_uniform(available, rng)

	var me: CombatantState = state.get_fighter(actor_id)
	var opp: CombatantState = state.get_opponent(actor_id)
	if me == null or opp == null:
		return _pick_uniform(available, rng)

	var strike_cost: int = CombatResolver.get_action_cost(CombatActions.STRIKE, config)
	var opp_can_strike: bool = opp.stamina >= strike_cost

	# 1. Базовые веса от привычек друга с защитным полом от тривиального спама.
	var w_strike: int = maxi(8, _challenge.strike_pct)
	var w_guard: int = maxi(8, _challenge.guard_pct)
	var w_taunt: int = maxi(8, _challenge.taunt_pct)

	# 2. Экономика SP: против истощённого соперника защита почти не имеет смысла.
	if not opp_can_strike:
		w_guard = 5 if _challenge.block_skill_pct >= 60 else 0

	# 3. Лёгкая 1-раундовая адаптация по стилю друга.
	var my_last: StringName = &""
	var opp_last: StringName = &""
	if not state.history.is_empty():
		var last_entry: RoundHistoryEntry = state.history[state.history.size() - 1]
		my_last = _get_my_action_from_entry(state, actor_id, last_entry)
		opp_last = _get_opponent_action_from_entry(state, actor_id, last_entry)

		if opp_last == CombatActions.STRIKE and _challenge.block_skill_pct >= 40 and opp_can_strike:
			w_guard += 20
		if my_last == CombatActions.STRIKE and (
			opp_last == CombatActions.GUARD or opp_last == CombatActions.STONE_STANCE
		) and _challenge.taunt_skill_pct >= 40:
			w_taunt += 20
		if my_last == CombatActions.TAUNT and (
			opp_last == CombatActions.STRIKE
			or opp_last == CombatActions.THROWING_AXE
			or opp_last == CombatActions.HEADBUTT
			or opp_last == CombatActions.ANCESTRAL_ROAST
		):
			if _challenge.block_skill_pct >= 35 and opp_can_strike:
				w_guard += 15
			else:
				w_strike += 15

	var actions: Array[StringName] = [
		CombatActions.STRIKE,
		CombatActions.GUARD,
		CombatActions.TAUNT,
	]
	var weights: Array[int] = [w_strike, w_guard, w_taunt]

	# 4. Ситуативный вес активной способности (если она доступна в текущем раунде).
	if me.has_ability() and available.has(me.ability_id):
		var w_ab: int = _compute_ability_weight(state, me, opp, opp_last, opp_can_strike, strike_cost, config)
		if w_ab > 0:
			actions.append(me.ability_id)
			weights.append(w_ab)

	return _pick_weighted(actions, weights, available, rng)


func _compute_ability_weight(
	state: DuelState,
	me: CombatantState,
	opp: CombatantState,
	opp_last: StringName,
	opp_can_strike: bool,
	strike_cost: int,
	config: BalanceConfig
) -> int:
	var rage_bonus: int = CombatResolver.get_rage_bonus(state.round_index, config)

	match me.ability_id:
		CombatActions.THROWING_AXE:
			var w_axe: int = maxi(10, _challenge.ability_pct)
			if opp_last == CombatActions.GUARD or opp_last == CombatActions.STONE_STANCE or opp.hp <= 22:
				w_axe += 20
			return w_axe

		CombatActions.ALE_GULP:
			if me.hp >= me.stats.max_hp and me.stamina >= me.stats.max_stamina - 5:
				return 0
			var w_ale: int = maxi(10, _challenge.ability_pct)
			if me.hp * 2 <= me.stats.max_hp or me.stamina < strike_cost:
				w_ale += 25
			return w_ale

		CombatActions.STONE_STANCE:
			var opp_has_axe: bool = (
				opp.ability_id == CombatActions.THROWING_AXE
				and opp.ability_charges > 0
			)
			var opp_has_headbutt: bool = (
				opp.ability_id == CombatActions.HEADBUTT
				and CombatResolver.is_action_available(state, opp.actor_id, CombatActions.HEADBUTT, config)
			)
			if not opp_can_strike and not opp_has_axe and not opp_has_headbutt:
				return 0
			var w_stone: int = maxi(10, _challenge.ability_pct)
			if me.hp * 5 <= me.stats.max_hp * 2:
				w_stone += 25
			return w_stone

		CombatActions.HEADBUTT:
			var hb_def: AbilityDefinition = config.get_ability_definition(CombatActions.HEADBUTT)
			var hb_dmg: int = hb_def.damage if hb_def != null else config.headbutt_damage
			var hb_self: int = hb_def.self_damage_hp if hb_def != null else config.headbutt_self_damage_hp
			if me.hp <= hb_self:
				return 0
			if me.hp <= hb_self * 2 and opp.hp > hb_dmg + rage_bonus:
				return 0
			var w_hb: int = maxi(10, _challenge.ability_pct)
			if (me.stamina < strike_cost and me.hp >= 28) or opp.hp <= hb_dmg + rage_bonus:
				w_hb += 25
			return w_hb

		CombatActions.ANCESTRAL_ROAST:
			if state.round_index <= 1:
				return 0
			var opp_has_stone: bool = (
				opp.ability_id == CombatActions.STONE_STANCE
				and CombatResolver.is_action_available(state, opp.actor_id, CombatActions.STONE_STANCE, config)
			)
			var w_roast: int = maxi(10, _challenge.ability_pct)
			if opp_last == CombatActions.GUARD or (opp.stamina >= strike_cost and opp.stamina <= strike_cost + 10) or opp_has_stone:
				w_roast += 25
			return w_roast

		_:
			return 0
