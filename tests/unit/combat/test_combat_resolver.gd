extends TestCase
## Юнит-тесты боевого ядра Core Lab (v0.2-core-lab, DEC-005).

const DUEL_ID: String = "test_duel_1"
const ACTOR_A: StringName = &"player"
const ACTOR_B: StringName = &"opponent"

var _config: BalanceConfig = null


func before_each() -> void:
	_config = BalanceConfig.new()


func _make_default_state() -> DuelState:
	var a: CombatantState = CombatResolver.create_fixed_fighter(ACTOR_A, "Torvald", _config)
	var b: CombatantState = CombatResolver.create_fixed_fighter(ACTOR_B, "Bryn", _config)
	return CombatResolver.create_initial_state(DUEL_ID, a, b, _config)


func _make_custom_state(
	hp_a: int,
	max_hp_a: int,
	str_a: int,
	cha_a: int,
	sp_a: int,
	max_sp_a: int,
	hp_b: int,
	max_hp_b: int,
	str_b: int,
	cha_b: int,
	sp_b: int,
	max_sp_b: int,
	round_idx: int = 1
) -> DuelState:
	var stats_a: DwarfStats = DwarfStats.new(max_hp_a, str_a, max_sp_a, cha_a)
	var stats_b: DwarfStats = DwarfStats.new(max_hp_b, str_b, max_sp_b, cha_b)
	var fa: CombatantState = CombatantState.new(ACTOR_A, "A", stats_a, hp_a, sp_a)
	var fb: CombatantState = CombatantState.new(ACTOR_B, "B", stats_b, hp_b, sp_b)
	var state: DuelState = CombatResolver.create_initial_state(DUEL_ID, fa, fb, _config)
	state.round_index = round_idx
	state.rage_bonus_damage = CombatResolver.get_rage_bonus(round_idx, _config)
	return state


func _cmd(actor_id: StringName, action_id: StringName, round_idx: int = 1, duel_id: String = DUEL_ID) -> ActionCommand:
	return ActionCommand.new(duel_id, round_idx, actor_id, action_id)


func _find_events(events: Array[DuelEvent], event_type: StringName) -> Array[DuelEvent]:
	var matched: Array[DuelEvent] = []
	for ev: DuelEvent in events:
		if ev.type == event_type:
			matched.append(ev)
	return matched


func test_initial_state_and_fixed_fighter_defaults() -> void:
	var state: DuelState = _make_default_state()
	assert_eq(state.ruleset_version, "0.2-core-lab", "Ruleset version must match DEC-005")
	assert_eq(state.round_index, 1, "Duel starts at round 1")
	assert_eq(state.rage_bonus_damage, 0, "Rage is 0 at round 1")
	assert_false(state.finished, "Initial state is not finished")
	assert_eq(state.outcome, DuelState.Outcome.NONE)
	assert_eq(state.end_reason, DuelState.EndReason.NONE)
	assert_eq(state.history.size(), 0)

	assert_eq(state.fighter_a.hp, 75)
	assert_eq(state.fighter_a.stats.max_hp, 75)
	assert_eq(state.fighter_a.stats.strength, 20)
	assert_eq(state.fighter_a.stats.charisma, 15)
	assert_eq(state.fighter_a.stats.max_stamina, 60)
	assert_eq(state.fighter_a.stamina, 40)
	assert_eq(state.get_fighter(ACTOR_A).actor_id, ACTOR_A)
	assert_eq(state.get_opponent(ACTOR_A).actor_id, ACTOR_B)
	assert_null(state.get_fighter(&"unknown"))

	# Проверка зажима starting_stamina в [0, fixed_max_stamina].
	_config.starting_stamina = 999
	var clamped_high: CombatantState = CombatResolver.create_fixed_fighter(ACTOR_A, "High", _config)
	assert_eq(clamped_high.stamina, 60, "Starting stamina clamps to max_stamina")
	_config.starting_stamina = -10
	var clamped_low: CombatantState = CombatResolver.create_fixed_fighter(ACTOR_A, "Low", _config)
	assert_eq(clamped_low.stamina, 0, "Starting stamina clamps to 0")


func test_starting_fixture_strike_vs_guard_dec_005() -> void:
	var state: DuelState = _make_default_state()
	var res: RoundResult = CombatResolver.resolve_round(
		state,
		_cmd(ACTOR_A, CombatActions.STRIKE),
		_cmd(ACTOR_B, CombatActions.GUARD),
		_config
	)
	assert_true(res.ok, "Round must succeed")
	assert_eq(res.error_code, RoundResult.ERR_NONE)
	assert_eq(res.resolved_round_index, 1)
	assert_not_null(res.next_state)
	if res.next_state == null:
		return

	assert_eq(res.next_state.fighter_a.hp, 67, "A takes 8 guard counter damage")
	assert_eq(res.next_state.fighter_a.stamina, 25, "A: 40 - 20 + 5 = 25 SP")
	assert_eq(res.next_state.fighter_b.hp, 75, "B blocks strike completely")
	assert_eq(res.next_state.fighter_b.stamina, 55, "B: 40 + 5 + 10 = 55 SP")
	assert_eq(res.next_state.round_index, 2)
	assert_false(res.duel_finished)
	assert_eq(res.next_state.history.size(), 1)
	assert_eq(res.next_state.history[0].summary_code, CombatResolver.SUMMARY_GUARD_COUNTER)

	var blocked: Array[DuelEvent] = _find_events(res.events, DuelEvent.TYPE_ATTACK_BLOCKED)
	assert_eq(blocked.size(), 1)
	assert_eq(blocked[0].actor_id, ACTOR_B)
	assert_eq(blocked[0].target_id, ACTOR_A)

	var dmg: Array[DuelEvent] = _find_events(res.events, DuelEvent.TYPE_DAMAGE_DEALT)
	assert_eq(dmg.size(), 1)
	assert_eq(dmg[0].actor_id, ACTOR_B)
	assert_eq(dmg[0].target_id, ACTOR_A)
	assert_eq(dmg[0].value, 8)
	assert_eq(dmg[0].damage_type, DuelEvent.DAMAGE_PHYSICAL)
	assert_eq(dmg[0].reason, DuelEvent.REASON_GUARD_COUNTER)


func test_matrix_3x3_all_combinations() -> void:
	# 1. Strike vs Strike (равные статы: floor(20/2) = 10 каждому)
	var s1: DuelState = _make_default_state()
	var r1: RoundResult = CombatResolver.resolve_round(
		s1, _cmd(ACTOR_A, CombatActions.STRIKE), _cmd(ACTOR_B, CombatActions.STRIKE), _config
	)
	assert_true(r1.ok)
	assert_eq(r1.next_state.fighter_a.hp, 65)
	assert_eq(r1.next_state.fighter_b.hp, 65)
	assert_eq(r1.next_state.fighter_a.stamina, 25)
	assert_eq(r1.next_state.fighter_b.stamina, 25)

	# 2. Guard vs Strike (зеркало Strike vs Guard)
	var s2: DuelState = _make_default_state()
	var r2: RoundResult = CombatResolver.resolve_round(
		s2, _cmd(ACTOR_A, CombatActions.GUARD), _cmd(ACTOR_B, CombatActions.STRIKE), _config
	)
	assert_true(r2.ok)
	assert_eq(r2.next_state.fighter_a.hp, 75)
	assert_eq(r2.next_state.fighter_a.stamina, 55)
	assert_eq(r2.next_state.fighter_b.hp, 67)
	assert_eq(r2.next_state.fighter_b.stamina, 25)

	# 3. Strike vs Taunt (A прерывает B, наносит 20 physical)
	var s3: DuelState = _make_default_state()
	var r3: RoundResult = CombatResolver.resolve_round(
		s3, _cmd(ACTOR_A, CombatActions.STRIKE), _cmd(ACTOR_B, CombatActions.TAUNT), _config
	)
	assert_true(r3.ok)
	assert_eq(r3.next_state.fighter_a.hp, 75)
	assert_eq(r3.next_state.fighter_a.stamina, 25)
	assert_eq(r3.next_state.fighter_b.hp, 55)
	assert_eq(r3.next_state.fighter_b.stamina, 45)
	var inter3: Array[DuelEvent] = _find_events(r3.events, DuelEvent.TYPE_ACTION_INTERRUPTED)
	assert_eq(inter3.size(), 1)
	assert_eq(inter3[0].actor_id, ACTOR_A)
	assert_eq(inter3[0].target_id, ACTOR_B)

	# 4. Taunt vs Strike (B прерывает A, наносит 20 physical)
	var s4: DuelState = _make_default_state()
	var r4: RoundResult = CombatResolver.resolve_round(
		s4, _cmd(ACTOR_A, CombatActions.TAUNT), _cmd(ACTOR_B, CombatActions.STRIKE), _config
	)
	assert_true(r4.ok)
	assert_eq(r4.next_state.fighter_a.hp, 55)
	assert_eq(r4.next_state.fighter_a.stamina, 45)
	assert_eq(r4.next_state.fighter_b.hp, 75)
	assert_eq(r4.next_state.fighter_b.stamina, 25)
	var inter4: Array[DuelEvent] = _find_events(r4.events, DuelEvent.TYPE_ACTION_INTERRUPTED)
	assert_eq(inter4.size(), 1)
	assert_eq(inter4[0].actor_id, ACTOR_B)
	assert_eq(inter4[0].target_id, ACTOR_A)

	# 5. Guard vs Guard (0 урона, нет контратаки, только базовый реген +5)
	var s5: DuelState = _make_default_state()
	var r5: RoundResult = CombatResolver.resolve_round(
		s5, _cmd(ACTOR_A, CombatActions.GUARD), _cmd(ACTOR_B, CombatActions.GUARD), _config
	)
	assert_true(r5.ok)
	assert_eq(r5.next_state.fighter_a.hp, 75)
	assert_eq(r5.next_state.fighter_b.hp, 75)
	assert_eq(r5.next_state.fighter_a.stamina, 45)
	assert_eq(r5.next_state.fighter_b.stamina, 45)
	assert_eq(_find_events(r5.events, DuelEvent.TYPE_DAMAGE_DEALT).size(), 0)
	assert_eq(_find_events(r5.events, DuelEvent.TYPE_ATTACK_BLOCKED).size(), 0)

	# 6. Guard vs Taunt (A получает 15 mental, нет контратаки и бонуса блока)
	var s6: DuelState = _make_default_state()
	var r6: RoundResult = CombatResolver.resolve_round(
		s6, _cmd(ACTOR_A, CombatActions.GUARD), _cmd(ACTOR_B, CombatActions.TAUNT), _config
	)
	assert_true(r6.ok)
	assert_eq(r6.next_state.fighter_a.hp, 60)
	assert_eq(r6.next_state.fighter_a.stamina, 45)
	assert_eq(r6.next_state.fighter_b.hp, 75)
	assert_eq(r6.next_state.fighter_b.stamina, 45)
	var dmg6: Array[DuelEvent] = _find_events(r6.events, DuelEvent.TYPE_DAMAGE_DEALT)
	assert_eq(dmg6.size(), 1)
	assert_eq(dmg6[0].damage_type, DuelEvent.DAMAGE_MENTAL)
	assert_eq(dmg6[0].value, 15)

	# 7. Taunt vs Guard (B получает 15 mental)
	var s7: DuelState = _make_default_state()
	var r7: RoundResult = CombatResolver.resolve_round(
		s7, _cmd(ACTOR_A, CombatActions.TAUNT), _cmd(ACTOR_B, CombatActions.GUARD), _config
	)
	assert_true(r7.ok)
	assert_eq(r7.next_state.fighter_a.hp, 75)
	assert_eq(r7.next_state.fighter_a.stamina, 45)
	assert_eq(r7.next_state.fighter_b.hp, 60)
	assert_eq(r7.next_state.fighter_b.stamina, 45)

	# 8. Taunt vs Taunt (floor(15/2) = 7 mental каждому)
	var s8: DuelState = _make_default_state()
	var r8: RoundResult = CombatResolver.resolve_round(
		s8, _cmd(ACTOR_A, CombatActions.TAUNT), _cmd(ACTOR_B, CombatActions.TAUNT), _config
	)
	assert_true(r8.ok)
	assert_eq(r8.next_state.fighter_a.hp, 68)
	assert_eq(r8.next_state.fighter_b.hp, 68)
	assert_eq(r8.next_state.fighter_a.stamina, 45)
	assert_eq(r8.next_state.fighter_b.stamina, 45)
	var dmg8: Array[DuelEvent] = _find_events(r8.events, DuelEvent.TYPE_DAMAGE_DEALT)
	assert_eq(dmg8.size(), 2)
	assert_eq(dmg8[0].damage_type, DuelEvent.DAMAGE_MENTAL)
	assert_eq(dmg8[1].damage_type, DuelEvent.DAMAGE_MENTAL)


func test_clashes_round_down_independently_for_asymmetric_stats() -> void:
	# Strike vs Strike: A.STR=21 -> B получает floor(21/2)=10; B.STR=15 -> A получает floor(15/2)=7
	var s_strike: DuelState = _make_custom_state(75, 75, 21, 19, 40, 60, 75, 75, 15, 13, 40, 60)
	var r_strike: RoundResult = CombatResolver.resolve_round(
		s_strike, _cmd(ACTOR_A, CombatActions.STRIKE), _cmd(ACTOR_B, CombatActions.STRIKE), _config
	)
	assert_true(r_strike.ok)
	assert_eq(r_strike.next_state.fighter_b.hp, 65, "B takes floor(21/2) = 10")
	assert_eq(r_strike.next_state.fighter_a.hp, 68, "A takes floor(15/2) = 7")

	# Taunt vs Taunt: A.CHA=19 -> B получает floor(19/2)=9; B.CHA=13 -> A получает floor(13/2)=6
	var r_taunt: RoundResult = CombatResolver.resolve_round(
		s_strike, _cmd(ACTOR_A, CombatActions.TAUNT), _cmd(ACTOR_B, CombatActions.TAUNT), _config
	)
	assert_true(r_taunt.ok)
	assert_eq(r_taunt.next_state.fighter_b.hp, 66, "B takes floor(19/2) = 9")
	assert_eq(r_taunt.next_state.fighter_a.hp, 69, "A takes floor(13/2) = 6")


func test_pass_interactions_and_no_guard_bonus_against_pass() -> void:
	var s: DuelState = _make_default_state()

	# Strike vs Pass -> полный физический урон по Pass
	var r_sp: RoundResult = CombatResolver.resolve_round(
		s, _cmd(ACTOR_A, CombatActions.STRIKE), _cmd(ACTOR_B, CombatActions.PASS), _config
	)
	assert_true(r_sp.ok)
	assert_eq(r_sp.next_state.fighter_b.hp, 55)
	assert_eq(r_sp.next_state.fighter_a.stamina, 25)
	assert_eq(r_sp.next_state.fighter_b.stamina, 45)
	assert_eq(_find_events(r_sp.events, DuelEvent.TYPE_TIMEOUT_PASS).size(), 1)

	# Taunt vs Pass -> полный ментальный урон по Pass
	var r_tp: RoundResult = CombatResolver.resolve_round(
		s, _cmd(ACTOR_A, CombatActions.TAUNT), _cmd(ACTOR_B, CombatActions.PASS), _config
	)
	assert_true(r_tp.ok)
	assert_eq(r_tp.next_state.fighter_b.hp, 60)
	assert_eq(r_tp.next_state.fighter_a.hp, 75)

	# Guard vs Pass -> 0 урона, НЕТ контратаки, НЕТ бонуса +10 SP (только базовый реген +5)
	var r_gp: RoundResult = CombatResolver.resolve_round(
		s, _cmd(ACTOR_A, CombatActions.GUARD), _cmd(ACTOR_B, CombatActions.PASS), _config
	)
	assert_true(r_gp.ok)
	assert_eq(r_gp.next_state.fighter_a.hp, 75)
	assert_eq(r_gp.next_state.fighter_b.hp, 75)
	assert_eq(r_gp.next_state.fighter_a.stamina, 45, "No guard SP bonus vs pass")
	assert_eq(r_gp.next_state.fighter_b.stamina, 45)
	assert_eq(_find_events(r_gp.events, DuelEvent.TYPE_DAMAGE_DEALT).size(), 0)
	assert_eq(_find_events(r_gp.events, DuelEvent.TYPE_ATTACK_BLOCKED).size(), 0)

	# Pass vs Pass -> пустой раунд, оба регенят +5 SP, 2 события timeout_pass
	var r_pp: RoundResult = CombatResolver.resolve_round(
		s, _cmd(ACTOR_A, CombatActions.PASS), _cmd(ACTOR_B, CombatActions.PASS), _config
	)
	assert_true(r_pp.ok)
	assert_eq(r_pp.next_state.fighter_a.hp, 75)
	assert_eq(r_pp.next_state.fighter_b.hp, 75)
	assert_eq(r_pp.next_state.fighter_a.stamina, 45)
	assert_eq(r_pp.next_state.fighter_b.stamina, 45)
	assert_eq(_find_events(r_pp.events, DuelEvent.TYPE_TIMEOUT_PASS).size(), 2)


func test_stamina_thresholds_20_19_and_cap_60() -> void:
	# SP = 20 позволяет Strike
	var s20: DuelState = _make_custom_state(75, 75, 20, 15, 20, 60, 75, 75, 20, 15, 40, 60)
	assert_true(CombatResolver.is_action_available(s20, ACTOR_A, CombatActions.STRIKE, _config))
	assert_false(CombatResolver.is_action_available(s20, ACTOR_A, CombatActions.PASS, _config), "PASS is never selectable")
	var avail20: Array[StringName] = CombatResolver.get_available_actions(s20, ACTOR_A, _config)
	assert_eq(avail20.size(), 3)
	assert_has(avail20, CombatActions.STRIKE)
	assert_not_has(avail20, CombatActions.PASS)
	var r20: RoundResult = CombatResolver.resolve_round(
		s20, _cmd(ACTOR_A, CombatActions.STRIKE), _cmd(ACTOR_B, CombatActions.TAUNT), _config
	)
	assert_true(r20.ok)
	assert_eq(r20.next_state.fighter_a.stamina, 5, "20 - 20 + 5 = 5 SP")

	# SP = 19 запрещает Strike (нельзя оплатить будущим регеном)
	var s19: DuelState = _make_custom_state(75, 75, 20, 15, 19, 60, 75, 75, 20, 15, 40, 60)
	assert_false(CombatResolver.is_action_available(s19, ACTOR_A, CombatActions.STRIKE, _config))
	var avail19: Array[StringName] = CombatResolver.get_available_actions(s19, ACTOR_A, _config)
	assert_eq(avail19.size(), 2)
	assert_not_has(avail19, CombatActions.STRIKE)
	assert_has(avail19, CombatActions.GUARD)
	assert_has(avail19, CombatActions.TAUNT)
	var r19: RoundResult = CombatResolver.resolve_round(
		s19, _cmd(ACTOR_A, CombatActions.STRIKE), _cmd(ACTOR_B, CombatActions.TAUNT), _config
	)
	assert_false(r19.ok)
	assert_eq(r19.error_code, RoundResult.ERR_INSUFFICIENT_STAMINA)
	assert_null(r19.next_state)

	# Восстановление не превышает max_stamina (60)
	var scap: DuelState = _make_custom_state(75, 75, 20, 15, 40, 60, 75, 75, 20, 15, 52, 60)
	var rcap: RoundResult = CombatResolver.resolve_round(
		scap, _cmd(ACTOR_A, CombatActions.STRIKE), _cmd(ACTOR_B, CombatActions.GUARD), _config
	)
	assert_true(rcap.ok)
	assert_eq(rcap.next_state.fighter_b.stamina, 60, "52 + 5 + 10 clamps to 60 SP")
	var restored_b: int = 0
	for ev: DuelEvent in _find_events(rcap.events, DuelEvent.TYPE_STAMINA_RESTORED):
		if ev.target_id == ACTOR_B:
			restored_b += ev.value
	assert_eq(restored_b, 8, "Restored SP events match actual clamped gain (5 + 3 = 8)")


func test_guard_counter_can_ko_attacker_and_dead_gets_no_regen() -> void:
	var s: DuelState = _make_custom_state(8, 75, 20, 15, 40, 60, 75, 75, 20, 15, 40, 60)
	var res: RoundResult = CombatResolver.resolve_round(
		s, _cmd(ACTOR_A, CombatActions.STRIKE), _cmd(ACTOR_B, CombatActions.GUARD), _config
	)
	assert_true(res.ok)
	assert_true(res.duel_finished)
	assert_eq(res.outcome, DuelState.Outcome.WINNER_B)
	assert_eq(res.end_reason, DuelState.EndReason.KO)
	assert_eq(res.next_state.fighter_a.hp, 0)
	assert_eq(res.next_state.fighter_a.stamina, 20, "Dead attacker spends 20 SP and receives NO +5 regen")
	assert_eq(res.next_state.fighter_b.hp, 75)
	assert_eq(res.next_state.fighter_b.stamina, 55, "Surviving defender receives +5 and +10 SP")

	var ended: Array[DuelEvent] = _find_events(res.events, DuelEvent.TYPE_DUEL_ENDED)
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].actor_id, ACTOR_B)
	assert_eq(ended[0].reason, DuelEvent.REASON_KO)


func test_rage_scaling_rounds_7_8_9_and_zero_damage_exclusion() -> void:
	assert_eq(CombatResolver.get_rage_bonus(1, _config), 0)
	assert_eq(CombatResolver.get_rage_bonus(7, _config), 0)
	assert_eq(CombatResolver.get_rage_bonus(8, _config), 5)
	assert_eq(CombatResolver.get_rage_bonus(9, _config), 10)
	assert_eq(CombatResolver.get_rage_bonus(15, _config), 40)

	# Раунд 7: rage = 0, next_state (раунд 8) уже показывает rage_bonus_damage = 5.
	var s7: DuelState = _make_custom_state(75, 75, 20, 15, 40, 60, 75, 75, 20, 15, 40, 60, 7)
	var r7: RoundResult = CombatResolver.resolve_round(
		s7, _cmd(ACTOR_A, CombatActions.STRIKE, 7), _cmd(ACTOR_B, CombatActions.GUARD, 7), _config
	)
	assert_true(r7.ok)
	assert_eq(r7.next_state.fighter_a.hp, 67, "Round 7: counter is still 8")
	assert_eq(r7.next_state.fighter_b.hp, 75)
	assert_eq(r7.next_state.round_index, 8)
	assert_eq(r7.next_state.rage_bonus_damage, 5, "Next round 8 carries rage_bonus_damage = 5")
	assert_eq(_find_events(r7.events, DuelEvent.TYPE_STATUS_APPLIED).size(), 0)

	# Раунд 8 (rage = +5): Strike vs Guard -> 0 урона B, 8+5=13 контратака A.
	var s8: DuelState = _make_custom_state(75, 75, 20, 15, 40, 60, 75, 75, 20, 15, 40, 60, 8)
	var r8_sg: RoundResult = CombatResolver.resolve_round(
		s8, _cmd(ACTOR_A, CombatActions.STRIKE, 8), _cmd(ACTOR_B, CombatActions.GUARD, 8), _config
	)
	assert_true(r8_sg.ok)
	assert_eq(r8_sg.next_state.fighter_b.hp, 75, "Blocked strike stays 0 damage under Rage")
	assert_eq(r8_sg.next_state.fighter_a.hp, 62, "Guard counter gets +5 Rage -> 13 damage")
	var rage_ev: Array[DuelEvent] = _find_events(r8_sg.events, DuelEvent.TYPE_STATUS_APPLIED)
	assert_eq(rage_ev.size(), 1)
	assert_eq(rage_ev[0].reason, DuelEvent.REASON_RAGE)
	assert_eq(rage_ev[0].value, 5)

	# Раунд 8: Guard vs Guard и Guard vs Pass -> 0 урона, Ярость не прибавляется!
	var r8_gg: RoundResult = CombatResolver.resolve_round(
		s8, _cmd(ACTOR_A, CombatActions.GUARD, 8), _cmd(ACTOR_B, CombatActions.GUARD, 8), _config
	)
	assert_eq(r8_gg.next_state.fighter_a.hp, 75)
	assert_eq(r8_gg.next_state.fighter_b.hp, 75)
	var r8_gp: RoundResult = CombatResolver.resolve_round(
		s8, _cmd(ACTOR_A, CombatActions.GUARD, 8), _cmd(ACTOR_B, CombatActions.PASS, 8), _config
	)
	assert_eq(r8_gp.next_state.fighter_a.hp, 75)
	assert_eq(r8_gp.next_state.fighter_b.hp, 75)

	# Раунд 8: размен Strike vs Strike (10+5=15) и Taunt vs Taunt (7+5=12)
	var r8_ss: RoundResult = CombatResolver.resolve_round(
		s8, _cmd(ACTOR_A, CombatActions.STRIKE, 8), _cmd(ACTOR_B, CombatActions.STRIKE, 8), _config
	)
	assert_eq(r8_ss.next_state.fighter_a.hp, 60)
	assert_eq(r8_ss.next_state.fighter_b.hp, 60)
	var r8_tt: RoundResult = CombatResolver.resolve_round(
		s8, _cmd(ACTOR_A, CombatActions.TAUNT, 8), _cmd(ACTOR_B, CombatActions.TAUNT, 8), _config
	)
	assert_eq(r8_tt.next_state.fighter_a.hp, 63)
	assert_eq(r8_tt.next_state.fighter_b.hp, 63)

	# Раунд 9 (rage = +10): Strike vs Guard -> 18; Strike vs Taunt -> 30.
	var s9: DuelState = _make_custom_state(75, 75, 20, 15, 40, 60, 75, 75, 20, 15, 40, 60, 9)
	var r9_sg: RoundResult = CombatResolver.resolve_round(
		s9, _cmd(ACTOR_A, CombatActions.STRIKE, 9), _cmd(ACTOR_B, CombatActions.GUARD, 9), _config
	)
	assert_eq(r9_sg.next_state.fighter_a.hp, 57, "Round 9 counter: 8 + 10 = 18")
	var r9_st: RoundResult = CombatResolver.resolve_round(
		s9, _cmd(ACTOR_A, CombatActions.STRIKE, 9), _cmd(ACTOR_B, CombatActions.TAUNT, 9), _config
	)
	assert_eq(r9_st.next_state.fighter_b.hp, 45, "Round 9 strike vs taunt: 20 + 10 = 30")

	# Отключение Ярости при rage_start_round = 0
	_config.rage_start_round = 0
	assert_eq(CombatResolver.get_rage_bonus(12, _config), 0)


func test_double_ko_and_finished_duel_rejects_further_rounds() -> void:
	var s: DuelState = _make_custom_state(10, 75, 20, 15, 40, 60, 10, 75, 20, 15, 40, 60)
	var res: RoundResult = CombatResolver.resolve_round(
		s, _cmd(ACTOR_A, CombatActions.STRIKE), _cmd(ACTOR_B, CombatActions.STRIKE), _config
	)
	assert_true(res.ok)
	assert_true(res.duel_finished)
	assert_eq(res.outcome, DuelState.Outcome.DRAW)
	assert_eq(res.end_reason, DuelState.EndReason.DOUBLE_KO)
	assert_eq(res.next_state.fighter_a.hp, 0)
	assert_eq(res.next_state.fighter_b.hp, 0)
	assert_eq(res.next_state.fighter_a.stamina, 20, "Dead fighter gets no regen")
	assert_eq(res.next_state.fighter_b.stamina, 20, "Dead fighter gets no regen")
	var ended: Array[DuelEvent] = _find_events(res.events, DuelEvent.TYPE_DUEL_ENDED)
	assert_eq(ended.size(), 1)
	assert_eq(ended[0].actor_id, &"")
	assert_eq(ended[0].reason, DuelEvent.REASON_DOUBLE_KO)

	# Повторный расчёт по завершённой дуэли запрещён.
	var retry: RoundResult = CombatResolver.resolve_round(
		res.next_state,
		_cmd(ACTOR_A, CombatActions.GUARD, res.next_state.round_index),
		_cmd(ACTOR_B, CombatActions.GUARD, res.next_state.round_index),
		_config
	)
	assert_false(retry.ok)
	assert_eq(retry.error_code, RoundResult.ERR_DUEL_FINISHED)


func test_round_limit_15_cross_multiplication_tiebreak_without_float() -> void:
	# 1/3 (A: 1/3) vs 33/100 (B: 33/100) -> 1*100 = 100 > 33*3 = 99 -> WINNER_A
	var s_a_wins: DuelState = _make_custom_state(1, 3, 20, 15, 40, 60, 33, 100, 20, 15, 40, 60, 15)
	var r_a: RoundResult = CombatResolver.resolve_round(
		s_a_wins, _cmd(ACTOR_A, CombatActions.GUARD, 15), _cmd(ACTOR_B, CombatActions.GUARD, 15), _config
	)
	assert_true(r_a.ok)
	assert_true(r_a.duel_finished)
	assert_eq(r_a.outcome, DuelState.Outcome.WINNER_A)
	assert_eq(r_a.end_reason, DuelState.EndReason.ROUND_LIMIT_HP_RATIO)

	# Обратное соотношение -> WINNER_B
	var s_b_wins: DuelState = _make_custom_state(33, 100, 20, 15, 40, 60, 1, 3, 20, 15, 40, 60, 15)
	var r_b: RoundResult = CombatResolver.resolve_round(
		s_b_wins, _cmd(ACTOR_A, CombatActions.GUARD, 15), _cmd(ACTOR_B, CombatActions.GUARD, 15), _config
	)
	assert_true(r_b.ok)
	assert_true(r_b.duel_finished)
	assert_eq(r_b.outcome, DuelState.Outcome.WINNER_B)
	assert_eq(r_b.end_reason, DuelState.EndReason.ROUND_LIMIT_HP_RATIO)

	# Равные доли при разных max_hp: 25/50 == 50/100 -> DRAW (ROUND_LIMIT_DRAW)
	var s_draw: DuelState = _make_custom_state(25, 50, 20, 15, 40, 60, 50, 100, 20, 15, 40, 60, 15)
	var r_d: RoundResult = CombatResolver.resolve_round(
		s_draw, _cmd(ACTOR_A, CombatActions.GUARD, 15), _cmd(ACTOR_B, CombatActions.GUARD, 15), _config
	)
	assert_true(r_d.ok)
	assert_true(r_d.duel_finished)
	assert_eq(r_d.outcome, DuelState.Outcome.DRAW)
	assert_eq(r_d.end_reason, DuelState.EndReason.ROUND_LIMIT_DRAW)


func test_immutability_determinism_and_command_order_invariance() -> void:
	var state: DuelState = _make_default_state()
	var cmd_a: ActionCommand = _cmd(ACTOR_A, CombatActions.STRIKE)
	var cmd_b: ActionCommand = _cmd(ACTOR_B, CombatActions.TAUNT)

	var res_ab: RoundResult = CombatResolver.resolve_round(state, cmd_a, cmd_b, _config)
	var res_ab_repeat: RoundResult = CombatResolver.resolve_round(state, cmd_a, cmd_b, _config)
	var res_ba_swapped_args: RoundResult = CombatResolver.resolve_round(state, cmd_b, cmd_a, _config)

	# Входной снимок не мутирован.
	assert_eq(state.round_index, 1)
	assert_eq(state.fighter_a.hp, 75)
	assert_eq(state.fighter_a.stamina, 40)
	assert_eq(state.fighter_b.hp, 75)
	assert_eq(state.fighter_b.stamina, 40)
	assert_eq(state.history.size(), 0)

	# Повтор и смена порядка аргументов дают идентичный результат и события.
	assert_true(res_ab.ok)
	assert_true(res_ab_repeat.ok)
	assert_true(res_ba_swapped_args.ok)
	assert_eq(res_ab.next_state.fighter_a.hp, res_ab_repeat.next_state.fighter_a.hp)
	assert_eq(res_ab.next_state.fighter_b.hp, res_ab_repeat.next_state.fighter_b.hp)
	assert_eq(res_ab.next_state.fighter_a.hp, res_ba_swapped_args.next_state.fighter_a.hp)
	assert_eq(res_ab.next_state.fighter_b.hp, res_ba_swapped_args.next_state.fighter_b.hp)
	assert_eq(res_ab.next_state.fighter_a.stamina, res_ba_swapped_args.next_state.fighter_a.stamina)
	assert_eq(res_ab.next_state.fighter_b.stamina, res_ba_swapped_args.next_state.fighter_b.stamina)
	assert_eq(res_ab.events.size(), res_ba_swapped_args.events.size())
	for i: int in range(res_ab.events.size()):
		assert_eq(res_ab.events[i].type, res_ba_swapped_args.events[i].type)
		assert_eq(res_ab.events[i].actor_id, res_ba_swapped_args.events[i].actor_id)
		assert_eq(res_ab.events[i].target_id, res_ba_swapped_args.events[i].target_id)
		assert_eq(res_ab.events[i].value, res_ba_swapped_args.events[i].value)
		assert_eq(res_ab.events[i].reason, res_ba_swapped_args.events[i].reason)


func test_full_mirror_symmetry_all_16_action_pairs() -> void:
	var all_actions: Array[StringName] = [
		CombatActions.STRIKE,
		CombatActions.GUARD,
		CombatActions.TAUNT,
		CombatActions.PASS,
	]
	for act_x: StringName in all_actions:
		for act_y: StringName in all_actions:
			# Боец X (HP 40/75, STR 21, CHA 13, SP 35/60) vs Боец Y (HP 50/80, STR 17, CHA 19, SP 45/60)
			var state_xy: DuelState = _make_custom_state(40, 75, 21, 13, 35, 60, 50, 80, 17, 19, 45, 60, 8)
			var state_yx: DuelState = _make_custom_state(50, 80, 17, 19, 45, 60, 40, 75, 21, 13, 35, 60, 8)

			var res_xy: RoundResult = CombatResolver.resolve_round(
				state_xy, _cmd(ACTOR_A, act_x, 8), _cmd(ACTOR_B, act_y, 8), _config
			)
			var res_yx: RoundResult = CombatResolver.resolve_round(
				state_yx, _cmd(ACTOR_A, act_y, 8), _cmd(ACTOR_B, act_x, 8), _config
			)
			var pair_msg: String = "Mirror symmetry for %s vs %s" % [String(act_x), String(act_y)]
			assert_true(res_xy.ok, pair_msg)
			assert_true(res_yx.ok, pair_msg)
			assert_eq(res_xy.next_state.fighter_a.hp, res_yx.next_state.fighter_b.hp, pair_msg + " X hp")
			assert_eq(res_xy.next_state.fighter_b.hp, res_yx.next_state.fighter_a.hp, pair_msg + " Y hp")
			assert_eq(res_xy.next_state.fighter_a.stamina, res_yx.next_state.fighter_b.stamina, pair_msg + " X sp")
			assert_eq(res_xy.next_state.fighter_b.stamina, res_yx.next_state.fighter_a.stamina, pair_msg + " Y sp")
			assert_eq(res_xy.next_state.history[0].summary_code, res_yx.next_state.history[0].summary_code, pair_msg + " summary")
			assert_eq(res_xy.end_reason, res_yx.end_reason, pair_msg + " end_reason")


func test_validation_error_codes() -> void:
	var s: DuelState = _make_default_state()

	# Неверный duel_id
	var r_id: RoundResult = CombatResolver.resolve_round(
		s, _cmd(ACTOR_A, CombatActions.GUARD, 1, "wrong_id"), _cmd(ACTOR_B, CombatActions.GUARD), _config
	)
	assert_false(r_id.ok)
	assert_eq(r_id.error_code, RoundResult.ERR_INVALID_DUEL_ID)

	# Неверный номер раунда
	var r_round: RoundResult = CombatResolver.resolve_round(
		s, _cmd(ACTOR_A, CombatActions.GUARD, 2), _cmd(ACTOR_B, CombatActions.GUARD, 1), _config
	)
	assert_false(r_round.ok)
	assert_eq(r_round.error_code, RoundResult.ERR_ROUND_MISMATCH)

	# Чужой actor_id и дубль actor_id
	var r_actor: RoundResult = CombatResolver.resolve_round(
		s, _cmd(&"stranger", CombatActions.GUARD), _cmd(ACTOR_B, CombatActions.GUARD), _config
	)
	assert_false(r_actor.ok)
	assert_eq(r_actor.error_code, RoundResult.ERR_INVALID_ACTOR)

	var r_dup: RoundResult = CombatResolver.resolve_round(
		s, _cmd(ACTOR_A, CombatActions.GUARD), _cmd(ACTOR_A, CombatActions.TAUNT), _config
	)
	assert_false(r_dup.ok)
	assert_eq(r_dup.error_code, RoundResult.ERR_INVALID_ACTOR)

	# Неизвестное действие
	var r_act: RoundResult = CombatResolver.resolve_round(
		s, _cmd(ACTOR_A, &"fireball"), _cmd(ACTOR_B, CombatActions.GUARD), _config
	)
	assert_false(r_act.ok)
	assert_eq(r_act.error_code, RoundResult.ERR_INVALID_ACTION)
