class_name CombatResolver
extends RefCounted
## Чистый детерминированный resolver боевой системы Core Lab (v0.2-core-lab, DEC-005).
## Не мутирует входной DuelState, не использует RNG, Node, Timer, OS и I/O.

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
		_:
			return -1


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
	return actions


static func resolve_round(
	state: DuelState,
	action_a: ActionCommand,
	action_b: ActionCommand,
	config: BalanceConfig
) -> RoundResult:
	# 1. Валидация состояния и команд (без мутации и без молчаливых исправлений).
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

	# Нормализация команд к (fighter_a, fighter_b) независимо от порядка передачи аргументов.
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

	if not CombatActions.is_valid_command_action(cmd_a.action_id) or not CombatActions.is_valid_command_action(cmd_b.action_id):
		return RoundResult.make_error(RoundResult.ERR_INVALID_ACTION, round_idx, cmd_a, cmd_b)

	var cost_a: int = get_action_cost(cmd_a.action_id, config)
	var cost_b: int = get_action_cost(cmd_b.action_id, config)
	if cost_a < 0 or cost_b < 0:
		return RoundResult.make_error(RoundResult.ERR_INVALID_ACTION, round_idx, cmd_a, cmd_b)
	if state.fighter_a.stamina < cost_a or state.fighter_b.stamina < cost_b:
		return RoundResult.make_error(RoundResult.ERR_INSUFFICIENT_STAMINA, round_idx, cmd_a, cmd_b)

	# 2. Создаём новый снимок состояния (входной state остаётся неизменным).
	var next_state: DuelState = state.clone()
	var fighter_a: CombatantState = next_state.fighter_a
	var fighter_b: CombatantState = next_state.fighter_b
	var act_a: StringName = cmd_a.action_id
	var act_b: StringName = cmd_b.action_id
	var events: Array[DuelEvent] = []

	# 3. Раскрытие выбранных действий и фиксация таймаутов.
	events.append(DuelEvent.new(DuelEvent.TYPE_ACTION_REVEALED, fighter_a.actor_id, &"", 0, DuelEvent.DAMAGE_NONE, act_a))
	events.append(DuelEvent.new(DuelEvent.TYPE_ACTION_REVEALED, fighter_b.actor_id, &"", 0, DuelEvent.DAMAGE_NONE, act_b))
	if act_a == CombatActions.PASS:
		events.append(DuelEvent.new(DuelEvent.TYPE_TIMEOUT_PASS, fighter_a.actor_id, &"", 0, DuelEvent.DAMAGE_NONE, DuelEvent.REASON_TIMEOUT))
	if act_b == CombatActions.PASS:
		events.append(DuelEvent.new(DuelEvent.TYPE_TIMEOUT_PASS, fighter_b.actor_id, &"", 0, DuelEvent.DAMAGE_NONE, DuelEvent.REASON_TIMEOUT))

	# 4. Расчёт активного бонуса «Ярости» для текущего раунда.
	var rage_bonus: int = get_rage_bonus(round_idx, config)
	if rage_bonus > 0:
		events.append(DuelEvent.new(DuelEvent.TYPE_STATUS_APPLIED, &"", &"", rage_bonus, DuelEvent.DAMAGE_NONE, DuelEvent.REASON_RAGE))

	# 5. Списание стоимости действий (единожды, до применения урона).
	if cost_a > 0:
		fighter_a.stamina = _clamp_stamina(fighter_a.stamina - cost_a, fighter_a.stats.max_stamina)
		events.append(DuelEvent.new(DuelEvent.TYPE_STAMINA_SPENT, fighter_a.actor_id, fighter_a.actor_id, cost_a, DuelEvent.DAMAGE_NONE, act_a))
	if cost_b > 0:
		fighter_b.stamina = _clamp_stamina(fighter_b.stamina - cost_b, fighter_b.stats.max_stamina)
		events.append(DuelEvent.new(DuelEvent.TYPE_STAMINA_SPENT, fighter_b.actor_id, fighter_b.actor_id, cost_b, DuelEvent.DAMAGE_NONE, act_b))

	# 6. Явная матрица 4x4 (strike / guard / taunt / pass) без скрытых fallback-веток.
	var base_dmg_to_b: int = 0
	var dmg_type_to_b: StringName = DuelEvent.DAMAGE_NONE
	var dmg_reason_to_b: StringName = &""

	var base_dmg_to_a: int = 0
	var dmg_type_to_a: StringName = DuelEvent.DAMAGE_NONE
	var dmg_reason_to_a: StringName = &""

	var guard_bonus_a: bool = false
	var guard_bonus_b: bool = false
	var summary_code: StringName = &""

	var counter_dmg: int = maxi(0, config.guard_counter_damage)
	var str_a: int = maxi(0, fighter_a.stats.strength)
	var str_b: int = maxi(0, fighter_b.stats.strength)
	var cha_a: int = maxi(0, fighter_a.stats.charisma)
	var cha_b: int = maxi(0, fighter_b.stats.charisma)

	match act_a:
		CombatActions.STRIKE:
			match act_b:
				CombatActions.STRIKE:
					base_dmg_to_b = _half_floor(str_a)
					dmg_type_to_b = DuelEvent.DAMAGE_PHYSICAL
					dmg_reason_to_b = DuelEvent.REASON_STRIKE_CLASH
					base_dmg_to_a = _half_floor(str_b)
					dmg_type_to_a = DuelEvent.DAMAGE_PHYSICAL
					dmg_reason_to_a = DuelEvent.REASON_STRIKE_CLASH
					summary_code = SUMMARY_STRIKE_CLASH
				CombatActions.GUARD:
					events.append(DuelEvent.new(
						DuelEvent.TYPE_ATTACK_BLOCKED,
						fighter_b.actor_id,
						fighter_a.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_GUARD_BLOCKS_STRIKE
					))
					base_dmg_to_a = counter_dmg
					dmg_type_to_a = DuelEvent.DAMAGE_PHYSICAL
					dmg_reason_to_a = DuelEvent.REASON_GUARD_COUNTER
					guard_bonus_b = true
					summary_code = SUMMARY_GUARD_COUNTER
				CombatActions.TAUNT:
					events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						fighter_a.actor_id,
						fighter_b.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_STRIKE_INTERRUPTS_TAUNT
					))
					base_dmg_to_b = str_a
					dmg_type_to_b = DuelEvent.DAMAGE_PHYSICAL
					dmg_reason_to_b = DuelEvent.REASON_STRIKE_INTERRUPTS_TAUNT
					summary_code = SUMMARY_STRIKE_INTERRUPTS_TAUNT
				CombatActions.PASS:
					base_dmg_to_b = str_a
					dmg_type_to_b = DuelEvent.DAMAGE_PHYSICAL
					dmg_reason_to_b = DuelEvent.REASON_STRIKE_HIT
					summary_code = SUMMARY_STRIKE_VS_PASS
		CombatActions.GUARD:
			match act_b:
				CombatActions.STRIKE:
					events.append(DuelEvent.new(
						DuelEvent.TYPE_ATTACK_BLOCKED,
						fighter_a.actor_id,
						fighter_b.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_GUARD_BLOCKS_STRIKE
					))
					base_dmg_to_b = counter_dmg
					dmg_type_to_b = DuelEvent.DAMAGE_PHYSICAL
					dmg_reason_to_b = DuelEvent.REASON_GUARD_COUNTER
					guard_bonus_a = true
					summary_code = SUMMARY_GUARD_COUNTER
				CombatActions.GUARD:
					summary_code = SUMMARY_GUARD_STALEMATE
				CombatActions.TAUNT:
					base_dmg_to_a = cha_b
					dmg_type_to_a = DuelEvent.DAMAGE_MENTAL
					dmg_reason_to_a = DuelEvent.REASON_TAUNT_HIT
					summary_code = SUMMARY_TAUNT_HIT
				CombatActions.PASS:
					summary_code = SUMMARY_GUARD_VS_PASS
		CombatActions.TAUNT:
			match act_b:
				CombatActions.STRIKE:
					events.append(DuelEvent.new(
						DuelEvent.TYPE_ACTION_INTERRUPTED,
						fighter_b.actor_id,
						fighter_a.actor_id,
						0,
						DuelEvent.DAMAGE_NONE,
						DuelEvent.REASON_STRIKE_INTERRUPTS_TAUNT
					))
					base_dmg_to_a = str_b
					dmg_type_to_a = DuelEvent.DAMAGE_PHYSICAL
					dmg_reason_to_a = DuelEvent.REASON_STRIKE_INTERRUPTS_TAUNT
					summary_code = SUMMARY_STRIKE_INTERRUPTS_TAUNT
				CombatActions.GUARD:
					base_dmg_to_b = cha_a
					dmg_type_to_b = DuelEvent.DAMAGE_MENTAL
					dmg_reason_to_b = DuelEvent.REASON_TAUNT_HIT
					summary_code = SUMMARY_TAUNT_HIT
				CombatActions.TAUNT:
					base_dmg_to_b = _half_floor(cha_a)
					dmg_type_to_b = DuelEvent.DAMAGE_MENTAL
					dmg_reason_to_b = DuelEvent.REASON_TAUNT_CLASH
					base_dmg_to_a = _half_floor(cha_b)
					dmg_type_to_a = DuelEvent.DAMAGE_MENTAL
					dmg_reason_to_a = DuelEvent.REASON_TAUNT_CLASH
					summary_code = SUMMARY_TAUNT_CLASH
				CombatActions.PASS:
					base_dmg_to_b = cha_a
					dmg_type_to_b = DuelEvent.DAMAGE_MENTAL
					dmg_reason_to_b = DuelEvent.REASON_TAUNT_HIT
					summary_code = SUMMARY_TAUNT_VS_PASS
		CombatActions.PASS:
			match act_b:
				CombatActions.STRIKE:
					base_dmg_to_a = str_b
					dmg_type_to_a = DuelEvent.DAMAGE_PHYSICAL
					dmg_reason_to_a = DuelEvent.REASON_STRIKE_HIT
					summary_code = SUMMARY_STRIKE_VS_PASS
				CombatActions.GUARD:
					summary_code = SUMMARY_GUARD_VS_PASS
				CombatActions.TAUNT:
					base_dmg_to_a = cha_b
					dmg_type_to_a = DuelEvent.DAMAGE_MENTAL
					dmg_reason_to_a = DuelEvent.REASON_TAUNT_HIT
					summary_code = SUMMARY_TAUNT_VS_PASS
				CombatActions.PASS:
					summary_code = SUMMARY_DOUBLE_PASS

	# 7. Применение бонуса «Ярости» только к ненулевому урону и одновременный расчёт HP.
	var final_dmg_to_b: int = (base_dmg_to_b + rage_bonus) if base_dmg_to_b > 0 else 0
	var final_dmg_to_a: int = (base_dmg_to_a + rage_bonus) if base_dmg_to_a > 0 else 0

	if final_dmg_to_b > 0:
		fighter_b.hp = _clamp_hp(fighter_b.hp - final_dmg_to_b, fighter_b.stats.max_hp)
		events.append(DuelEvent.new(
			DuelEvent.TYPE_DAMAGE_DEALT,
			fighter_a.actor_id,
			fighter_b.actor_id,
			final_dmg_to_b,
			dmg_type_to_b,
			dmg_reason_to_b
		))
	if final_dmg_to_a > 0:
		fighter_a.hp = _clamp_hp(fighter_a.hp - final_dmg_to_a, fighter_a.stats.max_hp)
		events.append(DuelEvent.new(
			DuelEvent.TYPE_DAMAGE_DEALT,
			fighter_b.actor_id,
			fighter_a.actor_id,
			final_dmg_to_a,
			dmg_type_to_a,
			dmg_reason_to_a
		))

	# 8. Восстановление SP только выжившим (hp > 0) с ограничением max_stamina.
	var base_regen: int = maxi(0, config.base_stamina_regen)
	var guard_bonus_sp: int = maxi(0, config.guard_block_stamina_bonus)
	_apply_stamina_recovery(fighter_a, base_regen, guard_bonus_a, guard_bonus_sp, events)
	_apply_stamina_recovery(fighter_b, base_regen, guard_bonus_b, guard_bonus_sp, events)

	# 9. Запись в публичную историю раундов.
	next_state.history.append(RoundHistoryEntry.new(round_idx, act_a, act_b, summary_code))

	# 10. Проверка завершения дуэли (KO / Double KO / лимит раундов с тайбрейком без float).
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


static func _apply_stamina_recovery(
	fighter: CombatantState,
	base_regen: int,
	has_guard_bonus: bool,
	guard_bonus_sp: int,
	events: Array[DuelEvent]
) -> void:
	if not fighter.is_alive():
		return
	if base_regen > 0:
		var before_base: int = fighter.stamina
		fighter.stamina = _clamp_stamina(fighter.stamina + base_regen, fighter.stats.max_stamina)
		var restored_base: int = fighter.stamina - before_base
		if restored_base > 0:
			events.append(DuelEvent.new(
				DuelEvent.TYPE_STAMINA_RESTORED,
				fighter.actor_id,
				fighter.actor_id,
				restored_base,
				DuelEvent.DAMAGE_NONE,
				DuelEvent.REASON_BASE_REGEN
			))
	if has_guard_bonus and guard_bonus_sp > 0:
		var before_bonus: int = fighter.stamina
		fighter.stamina = _clamp_stamina(fighter.stamina + guard_bonus_sp, fighter.stats.max_stamina)
		var restored_bonus: int = fighter.stamina - before_bonus
		if restored_bonus > 0:
			events.append(DuelEvent.new(
				DuelEvent.TYPE_STAMINA_RESTORED,
				fighter.actor_id,
				fighter.actor_id,
				restored_bonus,
				DuelEvent.DAMAGE_NONE,
				DuelEvent.REASON_GUARD_BONUS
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
