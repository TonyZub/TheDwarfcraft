class_name CombatResolver
extends RefCounted
## Чистый детерминированный resolver боевой системы (Core Lab v0.2 + Stage 2 v0.3 + Stage 5B v0.7 9x9).
## Не мутирует входной DuelState, не использует RNG, Node, Timer, OS и I/O.

# Core Lab summary codes
const SUMMARY_STRIKE_CLASH: StringName = &"strike_clash"
const SUMMARY_TAUNT_CLASH: StringName = &"taunt_clash"
const SUMMARY_GUARD_STALEMATE: StringName = &"guard_stalemate"
const SUMMARY_DOUBLE_PASS: StringName = &"double_pass"
const SUMMARY_GUARD_COUNTER: StringName = &"guard_counter"
const SUMMARY_STRIKE_INTERRUPTS_TAUNT: StringName = &"strike_interrupts_taunt"
const SUMMARY_TAUNT_HIT: StringName = &"taunt_hit"
const SUMMARY_STRIKE_VS_PASS: StringName = &"strike_vs_pass"
const SUMMARY_TAUNT_VS_PASS: StringName = &"taunt_vs_pass"
const SUMMARY_GUARD_VS_PASS: StringName = &"guard_vs_pass"

# Stage 2 summary codes
const SUMMARY_THROWING_AXE_PIERCE: StringName = &"throwing_axe_pierce"
const SUMMARY_THROWING_AXE_HIT: StringName = &"throwing_axe_hit"
const SUMMARY_THROWING_AXE_CLASH: StringName = &"throwing_axe_clash"
const SUMMARY_STRIKE_INTERRUPTS_AXE: StringName = &"strike_interrupts_axe"
const SUMMARY_ALE_GULP_SUCCESS: StringName = &"ale_gulp_success"
const SUMMARY_ALE_DOUBLE_GULP: StringName = &"ale_double_gulp"
const SUMMARY_ALE_INTERRUPTED: StringName = &"ale_interrupted"
const SUMMARY_STONE_STANCE_COUNTER: StringName = &"stone_stance_counter"
const SUMMARY_STONE_STANCE_BLOCK: StringName = &"stone_stance_block"
const SUMMARY_STONE_STANCE_WASTED: StringName = &"stone_stance_wasted"

# Stage 5B summary codes
const SUMMARY_HEADBUTT_OVERPOWER: StringName = &"headbutt_overpower"
const SUMMARY_HEADBUTT_HIT: StringName = &"headbutt_hit"
const SUMMARY_HEADBUTT_CLASH: StringName = &"headbutt_clash"
const SUMMARY_HEADBUTT_BLOCKED: StringName = &"headbutt_blocked"
const SUMMARY_ROAST_PIERCES_STONE: StringName = &"roast_pierces_stone"
const SUMMARY_ROAST_HIT: StringName = &"roast_hit"
const SUMMARY_ROAST_CLASH: StringName = &"roast_clash"
const SUMMARY_ROAST_INTERRUPTED: StringName = &"roast_interrupted"


class _SideOutcome extends RefCounted:
	var base_dmg: int = 0
	var dmg_type: StringName = DuelEvent.DAMAGE_NONE
	var dmg_reason: StringName = &""
	var guard_bonus: bool = false
	var clean_taunt: bool = false
	var ale_success: bool = false
	var is_strike_clash: bool = false
	var is_strike_interrupt: bool = false
	var drain_sp: int = 0
	var interaction_events: Array[DuelEvent] = []


static func create_fixed_fighter(
	actor_id: StringName,
	display_name: String,
	config: BalanceConfig
) -> CombatantState:
	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var max_hp: int = maxi(0, cfg.fixed_max_hp)
	var strength: int = maxi(0, cfg.fixed_strength)
	var max_stamina: int = maxi(0, cfg.fixed_max_stamina)
	var charisma: int = maxi(0, cfg.fixed_charisma)
	var start_sp: int = _clamp_stamina(cfg.starting_stamina, max_stamina)
	var stats: DwarfStats = DwarfStats.new(max_hp, strength, max_stamina, charisma)
	return CombatantState.new(actor_id, display_name, stats, max_hp, start_sp)


static func create_fighter_from_profile(
	actor_id: StringName,
	profile: DwarfProfile,
	config: BalanceConfig
) -> CombatantState:
	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	if profile == null:
		return create_fixed_fighter(actor_id, String(actor_id), cfg)

	var stats: DwarfStats = profile.stats.clone() if profile.stats != null else DwarfStats.new(
		maxi(0, cfg.fixed_max_hp),
		maxi(0, cfg.fixed_strength),
		maxi(0, cfg.fixed_max_stamina),
		maxi(0, cfg.fixed_charisma)
	)
	var start_hp: int = _clamp_hp(stats.max_hp, stats.max_hp)
	var start_sp: int = cfg.starting_stamina
	if profile.has_passive(CombatPassives.SECOND_WIND):
		start_sp += maxi(0, cfg.get_passive_value(CombatPassives.SECOND_WIND))
	start_sp = _clamp_stamina(start_sp, stats.max_stamina)

	var ab_id: StringName = profile.ability_id
	if ab_id == &"" and profile.ability != null:
		ab_id = profile.ability.ability_id

	var ab_def: AbilityDefinition = _resolve_ability_def_from_parts(ab_id, profile.ability, cfg)
	var max_charges: int = maxi(0, ab_def.max_charges) if ab_def != null and ab_id != &"" else 0

	return CombatantState.new(
		actor_id,
		profile.display_name,
		stats,
		start_hp,
		start_sp,
		ab_id,
		max_charges,
		max_charges,
		1,
		profile.passive_ids.duplicate(),
		profile.clone()
	)


static func create_initial_state(
	duel_id: String,
	fighter_a: CombatantState,
	fighter_b: CombatantState,
	config: BalanceConfig
) -> DuelState:
	var cfg: BalanceConfig = config if config != null else BalanceConfig.new()
	var state: DuelState = DuelState.new()
	state.duel_id = duel_id
	state.round_index = 1
	state.fighter_a = fighter_a.clone() if fighter_a != null else null
	state.fighter_b = fighter_b.clone() if fighter_b != null else null
	if state.fighter_a != null:
		state.fighter_a.hp = _clamp_hp(state.fighter_a.hp, state.fighter_a.stats.max_hp)
		state.fighter_a.stamina = _clamp_stamina(state.fighter_a.stamina, state.fighter_a.stats.max_stamina)
	if state.fighter_b != null:
		state.fighter_b.hp = _clamp_hp(state.fighter_b.hp, state.fighter_b.stats.max_hp)
		state.fighter_b.stamina = _clamp_stamina(state.fighter_b.stamina, state.fighter_b.stats.max_stamina)
	state.finished = false
	state.outcome = DuelState.Outcome.NONE
	state.end_reason = DuelState.EndReason.NONE
	state.ruleset_version = cfg.ruleset_version
	state.rage_bonus_damage = get_rage_bonus(1, cfg)
	state.history = []
	return state


static func get_rage_bonus(round_index: int, config: BalanceConfig) -> int:
	if config == null:
		return 0
	if config.rage_start_round <= 0 or config.rage_damage_per_round <= 0:
		return 0
	if round_index < config.rage_start_round:
		return 0
	return (round_index - config.rage_start_round + 1) * config.rage_damage_per_round


static func get_action_cost(action_id: StringName, config: BalanceConfig) -> int:
	if config == null:
		return -1
	match action_id:
		CombatActions.STRIKE:
			return maxi(0, config.strike_cost)
		CombatActions.TAUNT:
			return maxi(0, config.taunt_cost)
		CombatActions.GUARD:
			return 0
		CombatActions.PASS:
			return 0
		CombatActions.THROWING_AXE, CombatActions.ALE_GULP, CombatActions.STONE_STANCE, CombatActions.HEADBUTT, CombatActions.ANCESTRAL_ROAST:
			var def: AbilityDefinition = config.get_ability_definition(action_id)
			return maxi(0, def.stamina_cost) if def != null else -1
		_:
			return -1


static func get_ability_unavailable_reason(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig
) -> StringName:
	if state == null or config == null:
		return RoundResult.ERR_INVALID_ACTOR
	if state.finished:
		return RoundResult.ERR_DUEL_FINISHED
	var fighter: CombatantState = state.get_fighter(actor_id)
	if fighter == null:
		return RoundResult.ERR_INVALID_ACTOR
	if not fighter.is_alive():
		return RoundResult.ERR_DUEL_FINISHED
	if not fighter.has_ability() or not CombatActions.is_ability_action(fighter.ability_id):
		return RoundResult.ERR_ABILITY_NOT_OWNED
	if fighter.ability_charges <= 0:
		return RoundResult.ERR_NO_ABILITY_CHARGES
	if state.round_index < fighter.next_available_round:
		return RoundResult.ERR_ABILITY_ON_COOLDOWN
	var cost: int = _get_fighter_action_cost(fighter, fighter.ability_id, config)
	if cost < 0:
		return RoundResult.ERR_INVALID_ACTION
	if fighter.stamina < cost:
		return RoundResult.ERR_INSUFFICIENT_STAMINA
	var ab_def: AbilityDefinition = _resolve_ability_def(fighter, fighter.ability_id, config)
	if ab_def != null and ab_def.self_damage_hp > 0 and fighter.hp <= ab_def.self_damage_hp:
		return RoundResult.ERR_INSUFFICIENT_HP
	return RoundResult.ERR_NONE


static func is_action_available(
	state: DuelState,
	actor_id: StringName,
	action_id: StringName,
	config: BalanceConfig
) -> bool:
	if state == null or config == null or state.finished:
		return false
	if not CombatActions.is_selectable(action_id):
		return false
	var fighter: CombatantState = state.get_fighter(actor_id)
	if fighter == null or not fighter.is_alive():
		return false
	if CombatActions.is_ability_action(action_id):
		if fighter.ability_id != action_id:
			return false
		return get_ability_unavailable_reason(state, actor_id, config) == RoundResult.ERR_NONE
	var cost: int = get_action_cost(action_id, config)
	if cost < 0:
		return false
	return fighter.stamina >= cost


static func get_available_actions(
	state: DuelState,
	actor_id: StringName,
	config: BalanceConfig
) -> Array[StringName]:
	var actions: Array[StringName] = []
	for action_id: StringName in CombatActions.SELECTABLE_BASE:
		if is_action_available(state, actor_id, action_id, config):
			actions.append(action_id)
	if state != null and config != null:
		var fighter: CombatantState = state.get_fighter(actor_id)
		if fighter != null and fighter.has_ability():
			if is_action_available(state, actor_id, fighter.ability_id, config):
				actions.append(fighter.ability_id)
	return actions


static func resolve_round(
	state: DuelState,
	action_a: ActionCommand,
	action_b: ActionCommand,
	config: BalanceConfig
) -> RoundResult:
	# 1. Валидация состояния, команд, владения активкой, зарядов, КД, SP и HP-цены.
	if state == null or config == null or state.fighter_a == null or state.fighter_b == null:
		return RoundResult.make_error(RoundResult.ERR_INVALID_ACTOR, 0, action_a, action_b)

	var round_idx: int = state.round_index
	if state.finished or not state.fighter_a.is_alive() or not state.fighter_b.is_alive():
		return RoundResult.make_error(RoundResult.ERR_DUEL_FINISHED, round_idx, action_a, action_b)

	if action_a == null or action_b == null:
		return RoundResult.make_error(RoundResult.ERR_INVALID_ACTOR, round_idx, action_a, action_b)

	if action_a.duel_id != state.duel_id or action_b.duel_id != state.duel_id:
		return RoundResult.make_error(RoundResult.ERR_INVALID_DUEL_ID, round_idx, action_a, action_b)

	if action_a.round_index != round_idx or action_b.round_index != round_idx:
		return RoundResult.make_error(RoundResult.ERR_ROUND_MISMATCH, round_idx, action_a, action_b)

	var id_a: StringName = state.fighter_a.actor_id
	var id_b: StringName = state.fighter_b.actor_id
	if id_a == &"" or id_b == &"" or id_a == id_b:
		return RoundResult.make_error(RoundResult.ERR_INVALID_ACTOR, round_idx, action_a, action_b)

	# Нормализация команд к (fighter_a, fighter_b) независимо от порядка аргументов.
	var cmd_a: ActionCommand = null
	var cmd_b: ActionCommand = null
	if action_a.actor_id == id_a and action_b.actor_id == id_b:
		cmd_a = action_a
		cmd_b = action_b
	elif action_a.actor_id == id_b and action_b.actor_id == id_a:
		cmd_a = action_b
		cmd_b = action_a
	else:
		return RoundResult.make_error(RoundResult.ERR_INVALID_ACTOR, round_idx, action_a, action_b)

	var err_a: StringName = _validate_fighter_command(state, state.fighter_a, cmd_a.action_id, config)
	if err_a != RoundResult.ERR_NONE:
		return RoundResult.make_error(err_a, round_idx, cmd_a, cmd_b)
	var err_b: StringName = _validate_fighter_command(state, state.fighter_b, cmd_b.action_id, config)
	if err_b != RoundResult.ERR_NONE:
		return RoundResult.make_error(err_b, round_idx, cmd_a, cmd_b)

	var strike_cost: int = get_action_cost(CombatActions.STRIKE, config)
	var started_low_sp_a: bool = state.fighter_a.stamina < strike_cost
	var started_low_sp_b: bool = state.fighter_b.stamina < strike_cost

	var cost_a: int = _get_fighter_action_cost(state.fighter_a, cmd_a.action_id, config)
	var cost_b: int = _get_fighter_action_cost(state.fighter_b, cmd_b.action_id, config)

	# 2. Создаём новый снимок состояния (входной state не мутируется).
	var next_state: DuelState = state.clone()
	var fighter_a: CombatantState = next_state.fighter_a
	var fighter_b: CombatantState = next_state.fighter_b
	var act_a: StringName = cmd_a.action_id
	var act_b: StringName = cmd_b.action_id
	var events: Array[DuelEvent] = []

	# 2a. Раскрытие действий, таймаут и Ярость.
	events.append(DuelEvent.new(DuelEvent.TYPE_ACTION_REVEALED, fighter_a.actor_id, &"", 0, DuelEvent.DAMAGE_NONE, act_a))
	events.append(DuelEvent.new(DuelEvent.TYPE_ACTION_REVEALED, fighter_b.actor_id, &"", 0, DuelEvent.DAMAGE_NONE, act_b))
	if act_a == CombatActions.PASS:
		events.append(DuelEvent.new(DuelEvent.TYPE_TIMEOUT_PASS, fighter_a.actor_id, &"", 0, DuelEvent.DAMAGE_NONE, DuelEvent.REASON_TIMEOUT))
	if act_b == CombatActions.PASS:
		events.append(DuelEvent.new(DuelEvent.TYPE_TIMEOUT_PASS, fighter_b.actor_id, &"", 0, DuelEvent.DAMAGE_NONE, DuelEvent.REASON_TIMEOUT))

	var rage_bonus: int = get_rage_bonus(round_idx, config)
	if rage_bonus > 0:
		events.append(DuelEvent.new(DuelEvent.TYPE_STATUS_APPLIED, &"", &"", rage_bonus, DuelEvent.DAMAGE_NONE, DuelEvent.REASON_RAGE))

	# 3. Списание стоимости SP, самоурона HP (headbutt), зарядов и установка КД (всегда, даже при прерывании).
	if cost_a > 0:
		fighter_a.stamina = _clamp_stamina(fighter_a.stamina - cost_a, fighter_a.stats.max_stamina)
		events.append(DuelEvent.new(DuelEvent.TYPE_STAMINA_SPENT, fighter_a.actor_id, fighter_a.actor_id, cost_a, DuelEvent.DAMAGE_NONE, act_a))
	if cost_b > 0:
		fighter_b.stamina = _clamp_stamina(fighter_b.stamina - cost_b, fighter_b.stats.max_stamina)
		events.append(DuelEvent.new(DuelEvent.TYPE_STAMINA_SPENT, fighter_b.actor_id, fighter_b.actor_id, cost_b, DuelEvent.DAMAGE_NONE, act_b))

	var ability_def_a: AbilityDefinition = null
	if CombatActions.is_ability_action(act_a):
		ability_def_a = _resolve_ability_def(fighter_a, act_a, config)
		_consume_ability_usage(fighter_a, act_a, ability_def_a, round_idx, events)

	var ability_def_b: AbilityDefinition = null
	if CombatActions.is_ability_action(act_b):
		ability_def_b = _resolve_ability_def(fighter_b, act_b, config)
		_consume_ability_usage(fighter_b, act_b, ability_def_b, round_idx, events)

	# 4. Явная симметричная матрица 9x9.
	var side_a: _SideOutcome = _evaluate_side_outcome(fighter_a, fighter_b, act_a, act_b, ability_def_a, config)
	var side_b: _SideOutcome = _evaluate_side_outcome(fighter_b, fighter_a, act_b, act_a, ability_def_b, config)
	var summary_code: StringName = _resolve_summary_code(act_a, act_b)

	for ev: DuelEvent in side_a.interaction_events:
		events.append(ev)
	for ev: DuelEvent in side_b.interaction_events:
		events.append(ev)

	# 5. Пассивы модификации базового урона (только при base_dmg > 0, ДО Ярости).
	var dmg_to_b: int = _apply_damage_passives(fighter_a, fighter_b, side_a, round_idx, config, events)
	var dmg_to_a: int = _apply_damage_passives(fighter_b, fighter_a, side_b, round_idx, config, events)

	# 6. Применение Ярости и royal_boast (только к ненулевому урону).
	var final_dmg_to_b: int = _apply_rage_and_royal_boast(fighter_a, fighter_b, dmg_to_b, rage_bonus, config, events)
	var final_dmg_to_a: int = _apply_rage_and_royal_boast(fighter_b, fighter_a, dmg_to_a, rage_bonus, config, events)

	# 7. Одновременное применение урона и лечения к HP.
	if final_dmg_to_b > 0:
		fighter_b.hp = _clamp_hp(fighter_b.hp - final_dmg_to_b, fighter_b.stats.max_hp)
		events.append(DuelEvent.new(
			DuelEvent.TYPE_DAMAGE_DEALT,
			fighter_a.actor_id,
			fighter_b.actor_id,
			final_dmg_to_b,
			side_a.dmg_type,
			side_a.dmg_reason
		))
	if final_dmg_to_a > 0:
		fighter_a.hp = _clamp_hp(fighter_a.hp - final_dmg_to_a, fighter_a.stats.max_hp)
		events.append(DuelEvent.new(
			DuelEvent.TYPE_DAMAGE_DEALT,
			fighter_b.actor_id,
			fighter_a.actor_id,
			final_dmg_to_a,
			side_b.dmg_type,
			side_b.dmg_reason
		))

	if side_a.ale_success and fighter_a.is_alive():
		var heal_a: int = maxi(0, ability_def_a.heal_hp) if ability_def_a != null else 0
		_apply_hp_heal(fighter_a, heal_a, DuelEvent.REASON_ALE_GULP_HEAL, events)
	if side_b.ale_success and fighter_b.is_alive():
		var heal_b: int = maxi(0, ability_def_b.heal_hp) if ability_def_b != null else 0
		_apply_hp_heal(fighter_b, heal_b, DuelEvent.REASON_ALE_GULP_HEAL, events)

	# 7b. Сжигание SP от ancestral_roast выжившей цели (ДО Шага 8 регена SP).
	if side_a.drain_sp > 0 and fighter_b.is_alive():
		_apply_stamina_drain(fighter_a, fighter_b, side_a.drain_sp, DuelEvent.REASON_ANCESTRAL_ROAST_DRAIN, events)
	if side_b.drain_sp > 0 and fighter_a.is_alive():
		_apply_stamina_drain(fighter_b, fighter_a, side_b.drain_sp, DuelEvent.REASON_ANCESTRAL_ROAST_DRAIN, events)

	# 8. Восстановление SP только выжившим в фиксированном порядке §4.3.
	var ale_sp_a: int = (maxi(0, ability_def_a.restore_stamina) if ability_def_a != null else 0) if side_a.ale_success else 0
	var ale_sp_b: int = (maxi(0, ability_def_b.restore_stamina) if ability_def_b != null else 0) if side_b.ale_success else 0
	var clean_taunt_a: bool = side_a.clean_taunt and final_dmg_to_b > 0
	var clean_taunt_b: bool = side_b.clean_taunt and final_dmg_to_a > 0

	_apply_stamina_recovery(fighter_a, config, started_low_sp_a, side_a.guard_bonus, clean_taunt_a, ale_sp_a, events)
	_apply_stamina_recovery(fighter_b, config, started_low_sp_b, side_b.guard_bonus, clean_taunt_b, ale_sp_b, events)

	# 9. Запись в публичную историю и проверка завершения дуэли.
	next_state.history.append(RoundHistoryEntry.new(round_idx, act_a, act_b, summary_code))

	var alive_a: bool = fighter_a.is_alive()
	var alive_b: bool = fighter_b.is_alive()

	if not alive_a and not alive_b:
		next_state.finished = true
		next_state.outcome = DuelState.Outcome.DRAW
		next_state.end_reason = DuelState.EndReason.DOUBLE_KO
	elif alive_a and not alive_b:
		next_state.finished = true
		next_state.outcome = DuelState.Outcome.WINNER_A
		next_state.end_reason = DuelState.EndReason.KO
	elif not alive_a and alive_b:
		next_state.finished = true
		next_state.outcome = DuelState.Outcome.WINNER_B
		next_state.end_reason = DuelState.EndReason.KO
	elif config.max_rounds > 0 and round_idx >= config.max_rounds:
		next_state.finished = true
		var ratio_a: int = fighter_a.hp * fighter_b.stats.max_hp
		var ratio_b: int = fighter_b.hp * fighter_a.stats.max_hp
		if ratio_a > ratio_b:
			next_state.outcome = DuelState.Outcome.WINNER_A
			next_state.end_reason = DuelState.EndReason.ROUND_LIMIT_HP_RATIO
		elif ratio_b > ratio_a:
			next_state.outcome = DuelState.Outcome.WINNER_B
			next_state.end_reason = DuelState.EndReason.ROUND_LIMIT_HP_RATIO
		else:
			next_state.outcome = DuelState.Outcome.DRAW
			next_state.end_reason = DuelState.EndReason.ROUND_LIMIT_DRAW
	else:
		next_state.finished = false
		next_state.outcome = DuelState.Outcome.NONE
		next_state.end_reason = DuelState.EndReason.NONE
		next_state.round_index = round_idx + 1
		next_state.rage_bonus_damage = get_rage_bonus(next_state.round_index, config)

	if next_state.finished:
		next_state.round_index = round_idx
		next_state.rage_bonus_damage = rage_bonus
		var winner_id: StringName = &""
		if next_state.outcome == DuelState.Outcome.WINNER_A:
			winner_id = fighter_a.actor_id
		elif next_state.outcome == DuelState.Outcome.WINNER_B:
			winner_id = fighter_b.actor_id
		events.append(DuelEvent.new(
			DuelEvent.TYPE_DUEL_ENDED,
			winner_id,
			&"",
			0,
			DuelEvent.DAMAGE_NONE,
			_end_reason_to_code(next_state.end_reason)
		))

	var result: RoundResult = RoundResult.new()
	result.ok = true
	result.error_code = RoundResult.ERR_NONE
	result.resolved_round_index = round_idx
	result.action_a = cmd_a.clone()
	result.action_b = cmd_b.clone()
	result.next_state = next_state
	result.events = events
	result.duel_finished = next_state.finished
	result.outcome = next_state.outcome
	result.end_reason = next_state.end_reason
	return result


static func _validate_fighter_command(
	state: DuelState,
	fighter: CombatantState,
	action_id: StringName,
	config: BalanceConfig
) -> StringName:
	if not CombatActions.is_valid_command_action(action_id):
		return RoundResult.ERR_INVALID_ACTION
	if CombatActions.is_ability_action(action_id):
		if fighter.ability_id != action_id:
			return RoundResult.ERR_ABILITY_NOT_OWNED
		return get_ability_unavailable_reason(state, fighter.actor_id, config)
	var cost: int = _get_fighter_action_cost(fighter, action_id, config)
	if cost < 0:
		return RoundResult.ERR_INVALID_ACTION
	if fighter.stamina < cost:
		return RoundResult.ERR_INSUFFICIENT_STAMINA
	return RoundResult.ERR_NONE


static func _get_fighter_action_cost(
	fighter: CombatantState,
	action_id: StringName,
	config: BalanceConfig
) -> int:
	if CombatActions.is_ability_action(action_id):
		var def: AbilityDefinition = _resolve_ability_def(fighter, action_id, config)
		return maxi(0, def.stamina_cost) if def != null else -1
	return get_action_cost(action_id, config)


static func _resolve_ability_def(
	fighter: CombatantState,
	ability_id: StringName,
	config: BalanceConfig
) -> AbilityDefinition:
	var profile_ability: AbilityDefinition = null
	if fighter != null and fighter.profile != null:
		profile_ability = fighter.profile.ability
	return _resolve_ability_def_from_parts(ability_id, profile_ability, config)


static func _resolve_ability_def_from_parts(
	ability_id: StringName,
	profile_ability: AbilityDefinition,
	config: BalanceConfig
) -> AbilityDefinition:
	if ability_id == &"":
		return null
	# Приоритет: .tres из BalanceConfig.abilities -> AbilityDefinition из профиля -> fallback в BalanceConfig.
	if config != null:
		var registered: AbilityDefinition = config.find_registered_ability(ability_id)
		if registered != null:
			return registered
	if profile_ability != null and profile_ability.ability_id == ability_id:
		return profile_ability
	if config != null:
		return config.get_ability_definition(ability_id)
	return null


static func _consume_ability_usage(
	fighter: CombatantState,
	ability_id: StringName,
	ability_def: AbilityDefinition,
	round_idx: int,
	events: Array[DuelEvent]
) -> void:
	fighter.ability_charges = maxi(0, fighter.ability_charges - 1)
	if ability_def != null and ability_def.cooldown_rounds > 0:
		fighter.next_available_round = round_idx + ability_def.cooldown_rounds + 1
	events.append(DuelEvent.new(
		DuelEvent.TYPE_ABILITY_USED,
		fighter.actor_id,
		&"",
		fighter.ability_charges,
		DuelEvent.DAMAGE_NONE,
		ability_id
	))
	if ability_def != null and ability_def.self_damage_hp > 0:
		var self_cost: int = ability_def.self_damage_hp
		fighter.hp = maxi(1, fighter.hp - self_cost)
		events.append(DuelEvent.new(
			DuelEvent.TYPE_STATUS_APPLIED,
			fighter.actor_id,
			fighter.actor_id,
			self_cost,
			DuelEvent.DAMAGE_NONE,
			DuelEvent.REASON_HEADBUTT_SELF_COST
		))


static func _evaluate_side_outcome(
	me: CombatantState,
	opp: CombatantState,
	my_act: StringName,
	opp_act: StringName,
	my_ability_def: AbilityDefinition,
	config: BalanceConfig
) -> _SideOutcome:
	var out: _SideOutcome = _SideOutcome.new()
	var str_me: int = maxi(0, me.stats.strength)
	var cha_me: int = maxi(0, me.stats.charisma)
	var counter_dmg: int = maxi(0, config.guard_counter_damage)

	match my_act:
		CombatActions.STRIKE:
			match opp_act:
				CombatActions.STRIKE:
					out.base_dmg = _half_floor(str_me)
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_STRIKE_CLASH
					out.is_strike_clash = true
				CombatActions.GUARD, CombatActions.STONE_STANCE:
					pass
				CombatActions.TAUNT:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_STRIKE_INTERRUPTS_TAUNT
					))
					out.base_dmg = str_me
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_STRIKE_INTERRUPTS_TAUNT
					out.is_strike_interrupt = true
				CombatActions.PASS:
					out.base_dmg = str_me
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_STRIKE_HIT
				CombatActions.THROWING_AXE:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_STRIKE_INTERRUPTS_AXE
					))
					out.base_dmg = str_me
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_STRIKE_INTERRUPTS_AXE
					out.is_strike_interrupt = true
				CombatActions.ALE_GULP:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_STRIKE_INTERRUPTS_ALE
					))
					out.base_dmg = str_me
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_STRIKE_INTERRUPTS_ALE
					out.is_strike_interrupt = true
				CombatActions.HEADBUTT:
					# Половинный физ. отпор против headbutt (ram_clash НЕ срабатывает!).
					out.base_dmg = _half_floor(str_me)
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_STRIKE_CLASH
				CombatActions.ANCESTRAL_ROAST:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_STRIKE_INTERRUPTS_ROAST
					))
					out.base_dmg = str_me
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_STRIKE_INTERRUPTS_ROAST
					out.is_strike_interrupt = true
		CombatActions.GUARD:
			match opp_act:
				CombatActions.STRIKE:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ATTACK_BLOCKED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_GUARD_BLOCKS_STRIKE
					))
					out.base_dmg = counter_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_GUARD_COUNTER
					out.guard_bonus = true
				CombatActions.HEADBUTT:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ATTACK_BLOCKED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_GUARD_BLOCKS_HEADBUTT
					))
					out.base_dmg = counter_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_GUARD_COUNTER
					out.guard_bonus = true
				CombatActions.GUARD, CombatActions.TAUNT, CombatActions.PASS, CombatActions.THROWING_AXE, CombatActions.ALE_GULP, CombatActions.STONE_STANCE, CombatActions.ANCESTRAL_ROAST:
					pass
		CombatActions.TAUNT:
			match opp_act:
				CombatActions.GUARD, CombatActions.PASS:
					out.base_dmg = cha_me
					out.dmg_type = DuelEvent.DAMAGE_MENTAL
					out.dmg_reason = DuelEvent.REASON_TAUNT_HIT
					out.clean_taunt = true
				CombatActions.TAUNT:
					out.base_dmg = _half_floor(cha_me)
					out.dmg_type = DuelEvent.DAMAGE_MENTAL
					out.dmg_reason = DuelEvent.REASON_TAUNT_CLASH
				CombatActions.STRIKE, CombatActions.THROWING_AXE, CombatActions.ALE_GULP, CombatActions.STONE_STANCE, CombatActions.HEADBUTT, CombatActions.ANCESTRAL_ROAST:
					pass
		CombatActions.PASS:
			pass
		CombatActions.THROWING_AXE:
			var axe_dmg: int = maxi(0, my_ability_def.damage) if my_ability_def != null else maxi(0, config.throwing_axe_damage)
			match opp_act:
				CombatActions.STRIKE, CombatActions.STONE_STANCE, CombatActions.HEADBUTT:
					pass
				CombatActions.GUARD:
					out.base_dmg = axe_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_THROWING_AXE_PIERCES_GUARD
				CombatActions.TAUNT:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_THROWING_AXE_INTERRUPTS_TAUNT
					))
					out.base_dmg = axe_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_THROWING_AXE_INTERRUPTS_TAUNT
				CombatActions.PASS:
					out.base_dmg = axe_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_THROWING_AXE_HIT
				CombatActions.THROWING_AXE:
					out.base_dmg = axe_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_THROWING_AXE_CLASH
				CombatActions.ALE_GULP:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_THROWING_AXE_INTERRUPTS_ALE
					))
					out.base_dmg = axe_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_THROWING_AXE_INTERRUPTS_ALE
				CombatActions.ANCESTRAL_ROAST:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_THROWING_AXE_INTERRUPTS_ROAST
					))
					out.base_dmg = axe_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_THROWING_AXE_INTERRUPTS_ROAST
		CombatActions.ALE_GULP:
			match opp_act:
				CombatActions.STRIKE, CombatActions.THROWING_AXE, CombatActions.HEADBUTT:
					out.ale_success = false
				CombatActions.TAUNT:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ATTACK_BLOCKED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_ALE_IGNORES_TAUNT
					))
					out.ale_success = true
				CombatActions.ANCESTRAL_ROAST:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ATTACK_BLOCKED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_ALE_IGNORES_ROAST
					))
					out.ale_success = true
				CombatActions.GUARD, CombatActions.PASS, CombatActions.ALE_GULP, CombatActions.STONE_STANCE:
					out.ale_success = true
		CombatActions.STONE_STANCE:
			match opp_act:
				CombatActions.STRIKE:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ATTACK_BLOCKED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_STONE_STANCE_BLOCKS_STRIKE
					))
					out.base_dmg = counter_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_GUARD_COUNTER
					out.guard_bonus = true
				CombatActions.HEADBUTT:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ATTACK_BLOCKED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_STONE_STANCE_BLOCKS_HEADBUTT
					))
					out.base_dmg = counter_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_GUARD_COUNTER
					out.guard_bonus = true
				CombatActions.TAUNT:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ATTACK_BLOCKED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_STONE_STANCE_BLOCKS_TAUNT
					))
					out.guard_bonus = true
				CombatActions.THROWING_AXE:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ATTACK_BLOCKED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_STONE_STANCE_BLOCKS_AXE
					))
					out.guard_bonus = true
				CombatActions.ANCESTRAL_ROAST:
					# Пробивается Проклятием предков: без контры, без бонуса SP, без wasted-события.
					pass
				CombatActions.GUARD, CombatActions.PASS, CombatActions.ALE_GULP, CombatActions.STONE_STANCE:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_STATUS_APPLIED,
						me.actor_id,
						me.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_STONE_STANCE_WASTED
					))
		CombatActions.HEADBUTT:
			var hb_dmg: int = maxi(0, my_ability_def.damage) if my_ability_def != null else maxi(0, config.headbutt_damage)
			match opp_act:
				CombatActions.STRIKE:
					out.base_dmg = hb_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_HEADBUTT_OVERPOWERS_STRIKE
				CombatActions.GUARD, CombatActions.STONE_STANCE:
					pass
				CombatActions.TAUNT:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_HEADBUTT_INTERRUPTS_TAUNT
					))
					out.base_dmg = hb_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_HEADBUTT_INTERRUPTS_TAUNT
				CombatActions.PASS:
					out.base_dmg = hb_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_HEADBUTT_HIT
				CombatActions.THROWING_AXE:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_HEADBUTT_INTERRUPTS_AXE
					))
					out.base_dmg = hb_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_HEADBUTT_INTERRUPTS_AXE
				CombatActions.ALE_GULP:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_HEADBUTT_INTERRUPTS_ALE
					))
					out.base_dmg = hb_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_HEADBUTT_INTERRUPTS_ALE
				CombatActions.HEADBUTT:
					out.base_dmg = _half_floor(hb_dmg)
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_HEADBUTT_CLASH
				CombatActions.ANCESTRAL_ROAST:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_HEADBUTT_INTERRUPTS_ROAST
					))
					out.base_dmg = hb_dmg
					out.dmg_type = DuelEvent.DAMAGE_PHYSICAL
					out.dmg_reason = DuelEvent.REASON_HEADBUTT_INTERRUPTS_ROAST
		CombatActions.ANCESTRAL_ROAST:
			var roast_dmg: int = maxi(0, my_ability_def.damage) if my_ability_def != null else maxi(0, config.ancestral_roast_damage)
			var drain_sp_val: int = maxi(0, my_ability_def.drain_stamina) if my_ability_def != null else maxi(0, config.ancestral_roast_drain_sp)
			match opp_act:
				CombatActions.STRIKE, CombatActions.THROWING_AXE, CombatActions.ALE_GULP, CombatActions.HEADBUTT:
					pass
				CombatActions.GUARD:
					out.base_dmg = roast_dmg
					out.dmg_type = DuelEvent.DAMAGE_MENTAL
					out.dmg_reason = DuelEvent.REASON_ROAST_PIERCES_GUARD
					out.drain_sp = drain_sp_val
				CombatActions.TAUNT:
					out.interaction_events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						me.actor_id,
						opp.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_ROAST_INTERRUPTS_TAUNT
					))
					out.base_dmg = roast_dmg
					out.dmg_type = DuelEvent.DAMAGE_MENTAL
					out.dmg_reason = DuelEvent.REASON_ROAST_INTERRUPTS_TAUNT
					out.drain_sp = drain_sp_val
				CombatActions.PASS:
					out.base_dmg = roast_dmg
					out.dmg_type = DuelEvent.DAMAGE_MENTAL
					out.dmg_reason = DuelEvent.REASON_ROAST_HIT
					out.drain_sp = drain_sp_val
				CombatActions.STONE_STANCE:
					out.base_dmg = roast_dmg
					out.dmg_type = DuelEvent.DAMAGE_MENTAL
					out.dmg_reason = DuelEvent.REASON_ROAST_PIERCES_STONE_STANCE
					out.drain_sp = drain_sp_val
				CombatActions.ANCESTRAL_ROAST:
					out.base_dmg = _half_floor(roast_dmg)
					out.dmg_type = DuelEvent.DAMAGE_MENTAL
					out.dmg_reason = DuelEvent.REASON_ROAST_CLASH

	return out


static func _resolve_summary_code(act_a: StringName, act_b: StringName) -> StringName:
	if act_a == act_b:
		match act_a:
			CombatActions.STRIKE:
				return SUMMARY_STRIKE_CLASH
			CombatActions.GUARD:
				return SUMMARY_GUARD_STALEMATE
			CombatActions.TAUNT:
				return SUMMARY_TAUNT_CLASH
			CombatActions.PASS:
				return SUMMARY_DOUBLE_PASS
			CombatActions.THROWING_AXE:
				return SUMMARY_THROWING_AXE_CLASH
			CombatActions.ALE_GULP:
				return SUMMARY_ALE_DOUBLE_GULP
			CombatActions.STONE_STANCE:
				return SUMMARY_STONE_STANCE_WASTED
			CombatActions.HEADBUTT:
				return SUMMARY_HEADBUTT_CLASH
			CombatActions.ANCESTRAL_ROAST:
				return SUMMARY_ROAST_CLASH

	# Упорядочиваем несимметричную пару по фиксированному рангу для 100% симметрии summary_code.
	var first: StringName = act_a
	var second: StringName = act_b
	if _action_sort_rank(act_a) > _action_sort_rank(act_b):
		first = act_b
		second = act_a

	match first:
		CombatActions.STRIKE:
			match second:
				CombatActions.GUARD:
					return SUMMARY_GUARD_COUNTER
				CombatActions.TAUNT:
					return SUMMARY_STRIKE_INTERRUPTS_TAUNT
				CombatActions.PASS:
					return SUMMARY_STRIKE_VS_PASS
				CombatActions.THROWING_AXE:
					return SUMMARY_STRIKE_INTERRUPTS_AXE
				CombatActions.ALE_GULP:
					return SUMMARY_ALE_INTERRUPTED
				CombatActions.STONE_STANCE:
					return SUMMARY_STONE_STANCE_COUNTER
				CombatActions.HEADBUTT:
					return SUMMARY_HEADBUTT_OVERPOWER
				CombatActions.ANCESTRAL_ROAST:
					return SUMMARY_ROAST_INTERRUPTED
		CombatActions.GUARD:
			match second:
				CombatActions.TAUNT:
					return SUMMARY_TAUNT_HIT
				CombatActions.PASS:
					return SUMMARY_GUARD_VS_PASS
				CombatActions.THROWING_AXE:
					return SUMMARY_THROWING_AXE_PIERCE
				CombatActions.ALE_GULP:
					return SUMMARY_ALE_GULP_SUCCESS
				CombatActions.STONE_STANCE:
					return SUMMARY_STONE_STANCE_WASTED
				CombatActions.HEADBUTT:
					return SUMMARY_HEADBUTT_BLOCKED
				CombatActions.ANCESTRAL_ROAST:
					return SUMMARY_ROAST_HIT
		CombatActions.TAUNT:
			match second:
				CombatActions.PASS:
					return SUMMARY_TAUNT_VS_PASS
				CombatActions.THROWING_AXE:
					return SUMMARY_THROWING_AXE_HIT
				CombatActions.ALE_GULP:
					return SUMMARY_ALE_GULP_SUCCESS
				CombatActions.STONE_STANCE:
					return SUMMARY_STONE_STANCE_BLOCK
				CombatActions.HEADBUTT:
					return SUMMARY_HEADBUTT_HIT
				CombatActions.ANCESTRAL_ROAST:
					return SUMMARY_ROAST_HIT
		CombatActions.PASS:
			match second:
				CombatActions.THROWING_AXE:
					return SUMMARY_THROWING_AXE_HIT
				CombatActions.ALE_GULP:
					return SUMMARY_ALE_GULP_SUCCESS
				CombatActions.STONE_STANCE:
					return SUMMARY_STONE_STANCE_WASTED
				CombatActions.HEADBUTT:
					return SUMMARY_HEADBUTT_HIT
				CombatActions.ANCESTRAL_ROAST:
					return SUMMARY_ROAST_HIT
		CombatActions.THROWING_AXE:
			match second:
				CombatActions.ALE_GULP:
					return SUMMARY_ALE_INTERRUPTED
				CombatActions.STONE_STANCE:
					return SUMMARY_STONE_STANCE_BLOCK
				CombatActions.HEADBUTT:
					return SUMMARY_HEADBUTT_HIT
				CombatActions.ANCESTRAL_ROAST:
					return SUMMARY_ROAST_INTERRUPTED
		CombatActions.ALE_GULP:
			match second:
				CombatActions.STONE_STANCE:
					return SUMMARY_ALE_GULP_SUCCESS
				CombatActions.HEADBUTT:
					return SUMMARY_HEADBUTT_HIT
				CombatActions.ANCESTRAL_ROAST:
					return SUMMARY_ALE_GULP_SUCCESS
		CombatActions.STONE_STANCE:
			match second:
				CombatActions.HEADBUTT:
					return SUMMARY_STONE_STANCE_COUNTER
				CombatActions.ANCESTRAL_ROAST:
					return SUMMARY_ROAST_PIERCES_STONE
		CombatActions.HEADBUTT:
			match second:
				CombatActions.ANCESTRAL_ROAST:
					return SUMMARY_HEADBUTT_HIT

	return &""


static func _action_sort_rank(action_id: StringName) -> int:
	match action_id:
		CombatActions.STRIKE:
			return 0
		CombatActions.GUARD:
			return 1
		CombatActions.TAUNT:
			return 2
		CombatActions.PASS:
			return 3
		CombatActions.THROWING_AXE:
			return 4
		CombatActions.ALE_GULP:
			return 5
		CombatActions.STONE_STANCE:
			return 6
		CombatActions.HEADBUTT:
			return 7
		CombatActions.ANCESTRAL_ROAST:
			return 8
		_:
			return 99


static func _apply_damage_passives(
	attacker: CombatantState,
	defender: CombatantState,
	outcome: _SideOutcome,
	round_idx: int,
	config: BalanceConfig,
	events: Array[DuelEvent]
) -> int:
	var dmg: int = outcome.base_dmg
	if dmg <= 0:
		return 0

	# Атакующие пассивы (до Ярости)
	if outcome.is_strike_clash and attacker.has_passive(CombatPassives.RAM_CLASH):
		var ram_bonus: int = maxi(0, config.get_passive_value(CombatPassives.RAM_CLASH))
		if ram_bonus > 0:
			dmg += ram_bonus
			events.append(DuelEvent.new(
				DuelEvent.TYPE_STATUS_APPLIED,
				attacker.actor_id,
				defender.actor_id,
				ram_bonus,
				DuelEvent.DAMAGE_NONE,
				DuelEvent.REASON_PASSIVE_RAM_CLASH
			))

	if outcome.dmg_reason == DuelEvent.REASON_GUARD_COUNTER and attacker.has_passive(CombatPassives.IRON_STANCE):
		var iron_bonus: int = maxi(0, config.get_passive_value(CombatPassives.IRON_STANCE))
		if iron_bonus > 0:
			dmg += iron_bonus
			events.append(DuelEvent.new(
				DuelEvent.TYPE_STATUS_APPLIED,
				attacker.actor_id,
				defender.actor_id,
				iron_bonus,
				DuelEvent.DAMAGE_NONE,
				DuelEvent.REASON_PASSIVE_IRON_STANCE
			))

	if round_idx == 1 and outcome.dmg_type == DuelEvent.DAMAGE_PHYSICAL and attacker.has_passive(CombatPassives.OPENING_LUNGE):
		var lunge_bonus: int = maxi(0, config.get_passive_value(CombatPassives.OPENING_LUNGE))
		if lunge_bonus > 0:
			dmg += lunge_bonus
			events.append(DuelEvent.new(
				DuelEvent.TYPE_STATUS_APPLIED,
				attacker.actor_id,
				defender.actor_id,
				lunge_bonus,
				DuelEvent.DAMAGE_NONE,
				DuelEvent.REASON_PASSIVE_OPENING_LUNGE
			))

	if outcome.is_strike_interrupt and attacker.has_passive(CombatPassives.GRIT_GUARD):
		var grit_bonus: int = maxi(0, config.get_passive_value(CombatPassives.GRIT_GUARD))
		if grit_bonus > 0:
			dmg += grit_bonus
			events.append(DuelEvent.new(
				DuelEvent.TYPE_STATUS_APPLIED,
				attacker.actor_id,
				defender.actor_id,
				grit_bonus,
				DuelEvent.DAMAGE_NONE,
				DuelEvent.REASON_PASSIVE_GRIT_GUARD
			))

	# Защитные пассивы (до Ярости)
	if outcome.dmg_type == DuelEvent.DAMAGE_MENTAL and defender.has_passive(CombatPassives.THICK_SKULL):
		var reduction: int = maxi(0, config.get_passive_value(CombatPassives.THICK_SKULL))
		if reduction > 0:
			var reduced: int = maxi(1, dmg - reduction)
			var actual_reduction: int = dmg - reduced
			dmg = reduced
			if actual_reduction > 0:
				events.append(DuelEvent.new(
					DuelEvent.TYPE_STATUS_APPLIED,
					defender.actor_id,
					defender.actor_id,
					actual_reduction,
					DuelEvent.DAMAGE_NONE,
					DuelEvent.REASON_PASSIVE_THICK_SKULL
				))

	return dmg


static func _apply_rage_and_royal_boast(
	attacker: CombatantState,
	defender: CombatantState,
	base_after_passives: int,
	rage_bonus: int,
	config: BalanceConfig,
	events: Array[DuelEvent]
) -> int:
	if base_after_passives <= 0:
		return 0
	var final_dmg: int = base_after_passives + rage_bonus
	if rage_bonus > 0 and attacker.has_passive(CombatPassives.ROYAL_BOAST):
		var royal_bonus: int = maxi(0, config.get_passive_value(CombatPassives.ROYAL_BOAST))
		if royal_bonus > 0:
			final_dmg += royal_bonus
			events.append(DuelEvent.new(
				DuelEvent.TYPE_STATUS_APPLIED,
				attacker.actor_id,
				defender.actor_id,
				royal_bonus,
				DuelEvent.DAMAGE_NONE,
				DuelEvent.REASON_PASSIVE_ROYAL_BOAST
			))
	return final_dmg


static func _apply_hp_heal(
	fighter: CombatantState,
	amount: int,
	reason: StringName,
	events: Array[DuelEvent]
) -> void:
	if amount <= 0 or not fighter.is_alive():
		return
	var before: int = fighter.hp
	fighter.hp = _clamp_hp(fighter.hp + amount, fighter.stats.max_hp)
	var restored: int = fighter.hp - before
	if restored > 0:
		events.append(DuelEvent.new(
			DuelEvent.TYPE_HP_RESTORED,
			fighter.actor_id,
			fighter.actor_id,
			restored,
			DuelEvent.DAMAGE_NONE,
			reason
		))


static func _apply_stamina_drain(
	attacker: CombatantState,
	victim: CombatantState,
	amount: int,
	reason: StringName,
	events: Array[DuelEvent]
) -> void:
	if amount <= 0 or not victim.is_alive():
		return
	var before: int = victim.stamina
	victim.stamina = _clamp_stamina(victim.stamina - amount, victim.stats.max_stamina)
	var drained: int = before - victim.stamina
	if drained > 0:
		events.append(DuelEvent.new(
			DuelEvent.TYPE_STAMINA_SPENT,
			attacker.actor_id,
			victim.actor_id,
			drained,
			DuelEvent.DAMAGE_NONE,
			reason
		))


static func _apply_stamina_recovery(
	fighter: CombatantState,
	config: BalanceConfig,
	started_low_sp: bool,
	has_guard_bonus: bool,
	has_clean_taunt: bool,
	ale_sp_amount: int,
	events: Array[DuelEvent]
) -> void:
	if not fighter.is_alive():
		return

	# 1. base_regen (+5 SP)
	_grant_stamina(fighter, maxi(0, config.base_stamina_regen), DuelEvent.REASON_BASE_REGEN, events)

	# 2. passive_candle_focus (+3 SP после раунда, начатого с SP < strike_cost)
	if started_low_sp and fighter.has_passive(CombatPassives.CANDLE_FOCUS):
		var candle_bonus: int = maxi(0, config.get_passive_value(CombatPassives.CANDLE_FOCUS))
		_grant_stamina(fighter, candle_bonus, DuelEvent.REASON_PASSIVE_CANDLE_FOCUS, events)

	# 3. guard_bonus (+10 SP)
	if has_guard_bonus:
		_grant_stamina(fighter, maxi(0, config.guard_block_stamina_bonus), DuelEvent.REASON_GUARD_BONUS, events)

	# 4. passive_steady_peg (+4 SP сверх бонуса блока)
	if has_guard_bonus and fighter.has_passive(CombatPassives.STEADY_PEG):
		var peg_bonus: int = maxi(0, config.get_passive_value(CombatPassives.STEADY_PEG))
		_grant_stamina(fighter, peg_bonus, DuelEvent.REASON_PASSIVE_STEADY_PEG, events)

	# 5. passive_heckler_sp (+5 SP за чистую насмешку)
	if has_clean_taunt and fighter.has_passive(CombatPassives.HECKLER_MOMENTUM):
		var heckler_bonus: int = maxi(0, config.get_passive_value(CombatPassives.HECKLER_MOMENTUM))
		_grant_stamina(fighter, heckler_bonus, DuelEvent.REASON_PASSIVE_HECKLER_SP, events)

	# 6. ale_gulp_sp (+25 SP за успешный глоток эля)
	if ale_sp_amount > 0:
		_grant_stamina(fighter, ale_sp_amount, DuelEvent.REASON_ALE_GULP_SP, events)


static func _grant_stamina(
	fighter: CombatantState,
	amount: int,
	reason: StringName,
	events: Array[DuelEvent]
) -> void:
	if amount <= 0:
		return
	var before: int = fighter.stamina
	fighter.stamina = _clamp_stamina(fighter.stamina + amount, fighter.stats.max_stamina)
	var restored: int = fighter.stamina - before
	if restored > 0:
		events.append(DuelEvent.new(
			DuelEvent.TYPE_STAMINA_RESTORED,
			fighter.actor_id,
			fighter.actor_id,
			restored,
			DuelEvent.DAMAGE_NONE,
			reason
		))


static func _half_floor(value: int) -> int:
	# Для неотрицательных int сдвиг вправо на 1 равен точному floor(value / 2) без float.
	return maxi(0, value) >> 1


static func _clamp_hp(value: int, max_hp: int) -> int:
	return clampi(value, 0, maxi(0, max_hp))


static func _clamp_stamina(value: int, max_stamina: int) -> int:
	return clampi(value, 0, maxi(0, max_stamina))


static func _end_reason_to_code(reason: DuelState.EndReason) -> StringName:
	match reason:
		DuelState.EndReason.KO:
			return DuelEvent.REASON_KO
		DuelState.EndReason.DOUBLE_KO:
			return DuelEvent.REASON_DOUBLE_KO
		DuelState.EndReason.ROUND_LIMIT_HP_RATIO:
			return DuelEvent.REASON_ROUND_LIMIT_HP_RATIO
		DuelState.EndReason.ROUND_LIMIT_DRAW:
			return DuelEvent.REASON_ROUND_LIMIT_DRAW
		_:
			return &""
