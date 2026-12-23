class_name ProfileBotStrategy
extends BotStrategy
## Профильный бот Этапа 2 (Агрессор / Защитник / Провокатор).
## Использует только публичный DuelState, историю завершённых раундов и переданный rng.

var _profile: BotProfile = null


func _init(p_profile: BotProfile = null) -> void:
	_profile = p_profile if p_profile != null else BotProfile.make_aggressor()


static func create_aggressor() -> ProfileBotStrategy:
	return ProfileBotStrategy.new(BotProfile.make_aggressor())


static func create_defender() -> ProfileBotStrategy:
	return ProfileBotStrategy.new(BotProfile.make_defender())


static func create_provoker() -> ProfileBotStrategy:
	return ProfileBotStrategy.new(BotProfile.make_provoker())


func get_strategy_id() -> StringName:
	return _profile.profile_id if _profile != null and _profile.profile_id != &"" else &"profile_bot"


func get_profile() -> BotProfile:
	return _profile


func choose_action(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig,
	rng: RandomNumberGenerator
) -> StringName:
	var available: Array[StringName] = CombatResolver.get_available_actions(state, actor_id, config)
	if available.is_empty():
		return &""
	if state == null or config == null or _profile == null:
		return _pick_uniform(available, rng)

	var me: CombatantState = state.get_fighter(actor_id)
	var opp: CombatantState = state.get_opponent(actor_id)
	if me == null or opp == null:
		return _pick_uniform(available, rng)

	var strike_cost: int = CombatResolver.get_action_cost(CombatActions.STRIKE, config)
	var base_weights: PackedInt32Array = _select_base_weights(state, actor_id, me, opp, strike_cost)

	var actions: Array[StringName] = [
		CombatActions.STRIKE,
		CombatActions.GUARD,
		CombatActions.TAUNT,
	]
	var weights: Array[int] = [
		maxi(0, base_weights[0]) if base_weights.size() > 0 else 0,
		maxi(0, base_weights[1]) if base_weights.size() > 1 else 0,
		maxi(0, base_weights[2]) if base_weights.size() > 2 else 0,
	]

	if me.has_ability() and available.has(me.ability_id):
		var ability_weight: int = _compute_ability_weight(state, actor_id, me, opp, strike_cost, config)
		if ability_weight > 0:
			actions.append(me.ability_id)
			weights.append(ability_weight)

	return _pick_weighted(actions, weights, available, rng)


func _select_base_weights(
	state: DuelState,
	actor_id: StringName,
	me: CombatantState,
	opp: CombatantState,
	strike_cost: int
) -> PackedInt32Array:
	if _is_adaptation_triggered(state, actor_id) and _profile.adapt_weights.size() >= 3:
		return _profile.adapt_weights
	if me.stamina < strike_cost and _profile.weights_self_low_sp.size() >= 3:
		return _profile.weights_self_low_sp
	if opp.stamina < strike_cost and _profile.weights_opp_low_sp.size() >= 3:
		return _profile.weights_opp_low_sp
	if _profile.weights_both_can_strike.size() >= 3:
		return _profile.weights_both_can_strike
	return PackedInt32Array([34, 33, 33])


func _is_adaptation_triggered(state: DuelState, actor_id: StringName) -> bool:
	if _profile.adapt_trigger == BotProfile.TRIGGER_NONE or state.history.is_empty():
		return false
	var last_entry: RoundHistoryEntry = state.history[state.history.size() - 1]
	var my_last: StringName = _get_my_action_from_entry(state, actor_id, last_entry)
	var opp_last: StringName = _get_opponent_action_from_entry(state, actor_id, last_entry)

	match _profile.adapt_trigger:
		BotProfile.TRIGGER_MY_STRIKE_BLOCKED:
			return my_last == CombatActions.STRIKE and (
				opp_last == CombatActions.GUARD or opp_last == CombatActions.STONE_STANCE
			)
		BotProfile.TRIGGER_MY_GUARD_TAUNTED:
			return my_last == CombatActions.GUARD and opp_last == CombatActions.TAUNT
		BotProfile.TRIGGER_MY_TAUNT_INTERRUPTED:
			return my_last == CombatActions.TAUNT and (
				opp_last == CombatActions.STRIKE
				or opp_last == CombatActions.THROWING_AXE
				or opp_last == CombatActions.HEADBUTT
				or opp_last == CombatActions.ANCESTRAL_ROAST
			)
		_:
			return false


func _compute_ability_weight(
	state: DuelState,
	actor_id: StringName,
	me: CombatantState,
	opp: CombatantState,
	strike_cost: int,
	config: BalanceConfig
) -> int:
	var rage_bonus: int = CombatResolver.get_rage_bonus(state.round_index, config)
	var opp_last: StringName = &""
	if not state.history.is_empty():
		opp_last = _get_opponent_action_from_entry(state, actor_id, state.history[state.history.size() - 1])

	match me.ability_id:
		CombatActions.THROWING_AXE:
			if state.round_index <= 1:
				return 0
			var axe_def: AbilityDefinition = config.get_ability_definition(CombatActions.THROWING_AXE)
			var axe_dmg: int = axe_def.damage if axe_def != null else config.throwing_axe_damage
			if opp.hp <= axe_dmg + rage_bonus or opp_last == CombatActions.GUARD or opp_last == CombatActions.ALE_GULP:
				return maxi(0, _profile.axe_high_weight)
			if opp.stamina < strike_cost or me.stamina < strike_cost:
				return maxi(0, _profile.axe_mid_weight)
			return maxi(0, _profile.axe_base_weight)

		CombatActions.ALE_GULP:
			if me.hp >= me.stats.max_hp - 4 and me.stamina >= me.stats.max_stamina - 15:
				return 0
			if opp.stamina < strike_cost and (me.stamina < strike_cost or me.hp <= me.stats.max_hp - 12):
				return maxi(0, _profile.ale_safe_weight)
			if me.stamina < strike_cost or me.hp <= me.stats.max_hp - 20:
				return maxi(0, _profile.ale_need_weight)
			return maxi(0, _profile.ale_base_weight)

		CombatActions.STONE_STANCE:
			if state.round_index <= 1 and me.hp == me.stats.max_hp:
				return 0
			var in_rage: bool = config.rage_start_round > 0 and state.round_index >= config.rage_start_round
			var opp_axe_threat: bool = (
				opp.ability_id == CombatActions.THROWING_AXE
				and CombatResolver.is_action_available(state, opp.actor_id, CombatActions.THROWING_AXE, config)
				and me.hp <= 45
			)
			if me.hp <= 25 + rage_bonus or in_rage or opp_axe_threat:
				return maxi(0, _profile.stone_critical_weight)
			if me.stamina < strike_cost and opp.stamina >= strike_cost:
				return maxi(0, _profile.stone_low_sp_weight)
			return maxi(0, _profile.stone_base_weight)

		CombatActions.HEADBUTT:
			var hb_def: AbilityDefinition = config.get_ability_definition(CombatActions.HEADBUTT)
			var hb_dmg: int = hb_def.damage if hb_def != null else config.headbutt_damage
			var hb_self: int = hb_def.self_damage_hp if hb_def != null else config.headbutt_self_damage_hp
			if me.hp <= hb_self:
				return 0
			if me.hp <= hb_self * 2 and opp.hp > hb_dmg + rage_bonus:
				return 0
			if opp.hp <= hb_dmg + rage_bonus or (me.stamina < strike_cost and me.hp >= 30):
				return maxi(0, _profile.headbutt_high_weight)
			if opp_last == CombatActions.STRIKE or opp_last == CombatActions.TAUNT or opp_last == CombatActions.ALE_GULP:
				return maxi(0, _profile.headbutt_mid_weight)
			if state.round_index <= 1 and _profile.profile_id == &"bot_defender":
				return 0
			return maxi(0, _profile.headbutt_base_weight)

		CombatActions.ANCESTRAL_ROAST:
			if state.round_index <= 1:
				return 0
			var roast_def: AbilityDefinition = config.get_ability_definition(CombatActions.ANCESTRAL_ROAST)
			var roast_dmg: int = roast_def.damage if roast_def != null else config.ancestral_roast_damage
			var opp_has_stone: bool = (
				opp.ability_id == CombatActions.STONE_STANCE
				and CombatResolver.is_action_available(state, opp.actor_id, CombatActions.STONE_STANCE, config)
			)
			if opp_last == CombatActions.GUARD or opp_has_stone or (opp.stamina >= strike_cost and opp.stamina <= strike_cost + 10):
				return maxi(0, _profile.roast_high_weight)
			if opp.hp <= roast_dmg + rage_bonus or opp.stamina < strike_cost:
				return maxi(0, _profile.roast_mid_weight)
			return maxi(0, _profile.roast_base_weight)

		_:
			return 0
