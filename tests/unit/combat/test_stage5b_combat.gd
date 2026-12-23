extends TestCase
## Юнит-тесты Stage 5B (5x5x5, v0.7-expansion): матрица 9x9, headbutt, ancestral_roast, 4 пассива, 4 фикстуры.

const DUEL_ID: String = "stage5b_duel_1"
const ACTOR_A: StringName = &"player"
const ACTOR_B: StringName = &"opponent"

var _config: BalanceConfig = null
var _catalog: DwarfPartCatalog = null


func before_each() -> void:
	_config = BalanceConfig.new()
	_config.ruleset_version = "0.7-expansion"
	_catalog = DwarfPartCatalog.create_default_5x5x5_catalog(_config)


func _build_fighter(
	actor_id: StringName,
	head_id: StringName,
	torso_id: StringName,
	legs_id: StringName
) -> CombatantState:
	var head: DwarfPartDefinition = _catalog.find_part(head_id)
	var torso: DwarfPartDefinition = _catalog.find_part(torso_id)
	var legs: DwarfPartDefinition = _catalog.find_part(legs_id)
	var profile: DwarfProfile = DwarfGenerator.build_profile(head, torso, legs, _config, String(actor_id), 1)
	return CombatResolver.create_fighter_from_profile(actor_id, profile, _config)


func _make_duel(fa: CombatantState, fb: CombatantState, round_idx: int = 1) -> DuelState:
	var state: DuelState = CombatResolver.create_initial_state(DUEL_ID, fa, fb, _config)
	state.round_index = round_idx
	state.rage_bonus_damage = CombatResolver.get_rage_bonus(round_idx, _config)
	return state


func _cmd(actor_id: StringName, action_id: StringName, round_idx: int = 1) -> ActionCommand:
	return ActionCommand.new(DUEL_ID, round_idx, actor_id, action_id)


func _has_event(events: Array[DuelEvent], event_type: StringName, reason: StringName) -> bool:
	for ev: DuelEvent in events:
		if ev.type == event_type and ev.reason == reason:
			return true
	return false


func _has_actor_event(
	events: Array[DuelEvent],
	event_type: StringName,
	actor_id: StringName,
	reason: StringName
) -> bool:
	for ev: DuelEvent in events:
		if ev.type == event_type and ev.actor_id == actor_id and ev.reason == reason:
			return true
	return false


func test_fixture_1_headbutt_overpowers_strike_with_opening_lunge_and_low_hp_guard() -> void:
	# Фикстура 1 (§5 stage5b-content-expansion.md):
	# A(head_horned + torso_berserker + legs_spring_boots, 79 HP, 40 SP) играет headbutt
	# против B(head_horned + torso_blacksmith + legs_pegleg, 71 HP, STR=22, 40 SP) со strike на Раунде 1.
	var fa: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_berserker", &"legs_spring_boots")
	var fb: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_blacksmith", &"legs_pegleg")
	assert_eq(fa.stats.max_hp, 79)
	assert_eq(fb.stats.max_hp, 71)
	assert_eq(fb.stats.strength, 22)
	fa.stamina = 40
	fb.stamina = 40

	var state: DuelState = _make_duel(fa, fb, 1)
	var res: RoundResult = CombatResolver.resolve_round(
		state,
		_cmd(ACTOR_A, CombatActions.HEADBUTT, 1),
		_cmd(ACTOR_B, CombatActions.STRIKE, 1),
		_config
	)
	assert_true(res.ok, "headbutt vs strike must succeed")
	assert_eq(res.next_state.fighter_a.hp, 60, "A: 79 - 8 self - floor(22/2)=11 = 60 HP (NO ram_clash)")
	assert_eq(res.next_state.fighter_a.stamina, 45, "A: 40 - 0 + 5 = 45 SP")
	assert_eq(res.next_state.fighter_a.ability_charges, 0, "headbutt charge spent")
	assert_eq(res.next_state.fighter_b.hp, 42, "B: 71 - (24 + 5 opening_lunge) = 42 HP")
	assert_eq(res.next_state.fighter_b.stamina, 25, "B: 40 - 20 + 5 = 25 SP")
	assert_true(_has_event(res.events, DuelEvent.TYPE_ABILITY_USED, CombatActions.HEADBUTT))
	assert_true(_has_event(res.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_HEADBUTT_SELF_COST))
	assert_true(_has_event(res.events, DuelEvent.TYPE_DAMAGE_DEALT, DuelEvent.REASON_HEADBUTT_OVERPOWERS_STRIKE))
	assert_true(_has_event(res.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_PASSIVE_OPENING_LUNGE))
	assert_false(_has_event(res.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_PASSIVE_RAM_CLASH))

	# Доп. проверка Фикстуры 1: при A.hp == 8 кнопка headbutt недоступна (ERR_INSUFFICIENT_HP), при 9 — доступна.
	var low_hp_state: DuelState = _make_duel(fa.clone(), fb.clone(), 2)
	low_hp_state.fighter_a.hp = 8
	assert_false(CombatResolver.is_action_available(low_hp_state, ACTOR_A, CombatActions.HEADBUTT, _config))
	assert_eq(
		CombatResolver.get_ability_unavailable_reason(low_hp_state, ACTOR_A, _config),
		RoundResult.ERR_INSUFFICIENT_HP
	)
	var err_res: RoundResult = CombatResolver.resolve_round(
		low_hp_state,
		_cmd(ACTOR_A, CombatActions.HEADBUTT, 2),
		_cmd(ACTOR_B, CombatActions.PASS, 2),
		_config
	)
	assert_false(err_res.ok)
	assert_eq(err_res.error_code, RoundResult.ERR_INSUFFICIENT_HP)

	low_hp_state.fighter_a.hp = 9
	assert_true(CombatResolver.is_action_available(low_hp_state, ACTOR_A, CombatActions.HEADBUTT, _config))
	var ok_res: RoundResult = CombatResolver.resolve_round(
		low_hp_state,
		_cmd(ACTOR_A, CombatActions.HEADBUTT, 2),
		_cmd(ACTOR_B, CombatActions.PASS, 2),
		_config
	)
	assert_true(ok_res.ok)
	assert_eq(ok_res.next_state.fighter_a.hp, 1, "9 - 8 self cost = 1 HP, survives")


func test_fixture_2_headbutt_blocked_by_guard_with_iron_stance() -> void:
	# Фикстура 2 (§5): A(torso_berserker, 50 HP, 40 SP) играет headbutt против B(legs_iron_boots, 75 HP, 30 SP) с guard на Раунде 2.
	var fa: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_berserker", &"legs_pegleg")
	fa.hp = 50
	fa.stamina = 40
	var fb: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_bouncer", &"legs_iron_boots")
	fb.hp = 75
	fb.stamina = 30

	var state: DuelState = _make_duel(fa, fb, 2)
	var res: RoundResult = CombatResolver.resolve_round(
		state,
		_cmd(ACTOR_A, CombatActions.HEADBUTT, 2),
		_cmd(ACTOR_B, CombatActions.GUARD, 2),
		_config
	)
	assert_true(res.ok)
	assert_eq(res.next_state.fighter_a.hp, 32, "A: 50 - 8 self - (8 + 2 iron_stance) = 32 HP")
	assert_eq(res.next_state.fighter_a.stamina, 45, "A: 40 + 5 = 45 SP")
	assert_eq(res.next_state.fighter_a.ability_charges, 0)
	assert_eq(res.next_state.fighter_b.hp, 75, "B takes 0 damage")
	assert_eq(res.next_state.fighter_b.stamina, 45, "B: 30 + 5 + 10 = 45 SP")
	assert_true(_has_event(res.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_HEADBUTT_SELF_COST))
	assert_true(_has_event(res.events, DuelEvent.TYPE_ATTACK_BLOCKED, DuelEvent.REASON_GUARD_BLOCKS_HEADBUTT))
	assert_true(_has_event(res.events, DuelEvent.TYPE_DAMAGE_DEALT, DuelEvent.REASON_GUARD_COUNTER))
	assert_true(_has_event(res.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_PASSIVE_IRON_STANCE))


func test_fixture_3_ancestral_roast_pierces_stone_stance_with_rage_and_royal_boast() -> void:
	# Фикстура 3 (§5): Раунд 8 (rage = +5).
	# A(head_crown + torso_skald + legs_pegleg, 67 HP, 40 SP) играет ancestral_roast
	# против B(head_bucket + torso_bouncer + legs_pegleg, 83 HP, 25 SP) со stone_stance.
	var fa: CombatantState = _build_fighter(ACTOR_A, &"head_crown", &"torso_skald", &"legs_pegleg")
	var fb: CombatantState = _build_fighter(ACTOR_B, &"head_bucket", &"torso_bouncer", &"legs_pegleg")
	assert_eq(fa.stats.max_hp, 67)
	assert_eq(fb.stats.max_hp, 83)
	fa.stamina = 40
	fb.stamina = 25

	var state: DuelState = _make_duel(fa, fb, 8)
	var res: RoundResult = CombatResolver.resolve_round(
		state,
		_cmd(ACTOR_A, CombatActions.ANCESTRAL_ROAST, 8),
		_cmd(ACTOR_B, CombatActions.STONE_STANCE, 8),
		_config
	)
	assert_true(res.ok)
	assert_eq(res.next_state.fighter_a.hp, 67)
	assert_eq(res.next_state.fighter_a.stamina, 35, "A: 40 - 10 + 5 = 35 SP")
	assert_eq(res.next_state.fighter_a.ability_charges, 0)
	assert_eq(res.next_state.fighter_b.hp, 60, "B: 83 - (18 - 2 thick_skull + 5 rage + 2 royal_boast) = 60 HP")
	assert_eq(res.next_state.fighter_b.stamina, 15, "B: 25 - 15 drain + 5 base = 15 SP (no guard bonus)")
	assert_eq(res.next_state.fighter_b.ability_charges, 0)
	assert_true(_has_event(res.events, DuelEvent.TYPE_DAMAGE_DEALT, DuelEvent.REASON_ROAST_PIERCES_STONE_STANCE))
	assert_true(_has_event(res.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_PASSIVE_THICK_SKULL))
	assert_true(_has_event(res.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_PASSIVE_ROYAL_BOAST))
	assert_true(_has_event(res.events, DuelEvent.TYPE_STAMINA_SPENT, DuelEvent.REASON_ANCESTRAL_ROAST_DRAIN))
	assert_false(_has_event(res.events, DuelEvent.TYPE_ATTACK_BLOCKED, DuelEvent.REASON_STONE_STANCE_BLOCKS_TAUNT))


func test_fixture_4_strike_grit_guard_interrupts_roast_and_candle_focus_triggers() -> void:
	# Фикстура 4 (§5): Раунд 2.
	# A(head_miner + torso_bouncer + legs_kilt, 83 HP, STR=20, 20 SP) играет strike
	# против B(head_miner + torso_skald + legs_pegleg, 71 HP, 15 SP) с ancestral_roast.
	var fa: CombatantState = _build_fighter(ACTOR_A, &"head_miner", &"torso_bouncer", &"legs_kilt")
	var fb: CombatantState = _build_fighter(ACTOR_B, &"head_miner", &"torso_skald", &"legs_pegleg")
	assert_eq(fa.stats.max_hp, 83)
	assert_eq(fa.stats.strength, 20)
	assert_eq(fb.stats.max_hp, 71)
	fa.stamina = 20
	fb.stamina = 15

	var state: DuelState = _make_duel(fa, fb, 2)
	var res: RoundResult = CombatResolver.resolve_round(
		state,
		_cmd(ACTOR_A, CombatActions.STRIKE, 2),
		_cmd(ACTOR_B, CombatActions.ANCESTRAL_ROAST, 2),
		_config
	)
	assert_true(res.ok)
	assert_eq(res.next_state.fighter_a.hp, 83)
	assert_eq(res.next_state.fighter_a.stamina, 5, "A started at 20 SP (>= 20): 20 - 20 + 5 = 5 SP (NO candle_focus)")
	assert_eq(res.next_state.fighter_b.hp, 48, "B: 71 - (20 + 3 grit_guard) = 48 HP")
	assert_eq(res.next_state.fighter_b.stamina, 13, "B started at 15 SP (< 20): 15 - 10 + 5 + 3 candle_focus = 13 SP")
	assert_eq(res.next_state.fighter_b.ability_charges, 0)
	assert_true(_has_event(res.events, DuelEvent.TYPE_DAMAGE_DEALT, DuelEvent.REASON_STRIKE_INTERRUPTS_ROAST))
	assert_true(_has_event(res.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_PASSIVE_GRIT_GUARD))
	assert_true(_has_actor_event(res.events, DuelEvent.TYPE_STAMINA_RESTORED, ACTOR_B, DuelEvent.REASON_PASSIVE_CANDLE_FOCUS))
	assert_false(_has_actor_event(res.events, DuelEvent.TYPE_STAMINA_RESTORED, ACTOR_A, DuelEvent.REASON_PASSIVE_CANDLE_FOCUS))


func test_headbutt_matrix_cells_and_rage_does_not_boost_self_cost() -> void:
	# 1. headbutt vs headbutt (clash = 12 phys each + 8 HP self-cost; Rage +5 на Раунде 8 бустит только урон 12 -> 17, НЕ self-cost)
	var fa: CombatantState = _build_fighter(ACTOR_A, &"head_bucket", &"torso_berserker", &"legs_pegleg")
	var fb: CombatantState = _build_fighter(ACTOR_B, &"head_bucket", &"torso_berserker", &"legs_pegleg")
	fa.hp = 60
	fb.hp = 60
	var r_clash: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa, fb, 8),
		_cmd(ACTOR_A, CombatActions.HEADBUTT, 8),
		_cmd(ACTOR_B, CombatActions.HEADBUTT, 8),
		_config
	)
	assert_true(r_clash.ok)
	assert_eq(r_clash.next_state.fighter_a.hp, 35, "60 - 8 self - (12 + 5 rage) = 35 HP")
	assert_eq(r_clash.next_state.fighter_b.hp, 35)
	assert_true(_has_event(r_clash.events, DuelEvent.TYPE_DAMAGE_DEALT, DuelEvent.REASON_HEADBUTT_CLASH))

	# 2. headbutt vs stone_stance -> полностью блокируется, контратака 8 + 10 SP бонус, self-cost 8 HP уплачен
	var fa2: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_berserker", &"legs_pegleg")
	var fb2: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_bouncer", &"legs_pegleg")
	fa2.hp = 50
	fb2.hp = 70
	fb2.stamina = 20
	var r_stone: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa2, fb2, 2),
		_cmd(ACTOR_A, CombatActions.HEADBUTT, 2),
		_cmd(ACTOR_B, CombatActions.STONE_STANCE, 2),
		_config
	)
	assert_true(r_stone.ok)
	assert_eq(r_stone.next_state.fighter_a.hp, 34, "50 - 8 self - 8 counter = 34 HP")
	assert_eq(r_stone.next_state.fighter_b.hp, 70)
	assert_eq(r_stone.next_state.fighter_b.stamina, 39, "20 + 5 base + 10 guard + 4 steady_peg = 39 SP")
	assert_true(_has_event(r_stone.events, DuelEvent.TYPE_ATTACK_BLOCKED, DuelEvent.REASON_STONE_STANCE_BLOCKS_HEADBUTT))

	# 3. headbutt прерывает taunt / throwing_axe / ale_gulp / ancestral_roast и бьёт 24 по pass
	var targets: Array[Dictionary] = [
		{"torso": &"torso_blacksmith", "action": CombatActions.TAUNT, "reason": DuelEvent.REASON_HEADBUTT_INTERRUPTS_TAUNT},
		{"torso": &"torso_blacksmith", "action": CombatActions.THROWING_AXE, "reason": DuelEvent.REASON_HEADBUTT_INTERRUPTS_AXE},
		{"torso": &"torso_brewer", "action": CombatActions.ALE_GULP, "reason": DuelEvent.REASON_HEADBUTT_INTERRUPTS_ALE},
		{"torso": &"torso_skald", "action": CombatActions.ANCESTRAL_ROAST, "reason": DuelEvent.REASON_HEADBUTT_INTERRUPTS_ROAST},
		{"torso": &"torso_blacksmith", "action": CombatActions.PASS, "reason": DuelEvent.REASON_HEADBUTT_HIT},
	]
	for entry: Dictionary in targets:
		var t_a: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_berserker", &"legs_pegleg")
		var t_b: CombatantState = _build_fighter(ACTOR_B, &"head_horned", entry["torso"] as StringName, &"legs_pegleg")
		t_a.hp = 60
		t_b.hp = 60
		var r_t: RoundResult = CombatResolver.resolve_round(
			_make_duel(t_a, t_b, 2),
			_cmd(ACTOR_A, CombatActions.HEADBUTT, 2),
			_cmd(ACTOR_B, entry["action"] as StringName, 2),
			_config
		)
		assert_true(r_t.ok)
		assert_eq(r_t.next_state.fighter_a.hp, 52, "Only 8 self-cost paid")
		assert_eq(r_t.next_state.fighter_b.hp, 36, "60 - 24 = 36 HP")
		assert_true(_has_event(r_t.events, DuelEvent.TYPE_DAMAGE_DEALT, entry["reason"] as StringName))


func test_ancestral_roast_matrix_cells_and_career_block_exclusion() -> void:
	# 1. ancestral_roast vs guard -> 18 mental + 15 SP drain, без бонуса блока
	var fa: CombatantState = _build_fighter(ACTOR_A, &"head_bard", &"torso_skald", &"legs_pegleg")
	var fb: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_blacksmith", &"legs_pegleg")
	fa.stamina = 40
	fb.hp = 70
	fb.stamina = 30
	var r_grd: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa, fb, 2),
		_cmd(ACTOR_A, CombatActions.ANCESTRAL_ROAST, 2),
		_cmd(ACTOR_B, CombatActions.GUARD, 2),
		_config
	)
	assert_true(r_grd.ok)
	assert_eq(r_grd.next_state.fighter_b.hp, 52, "70 - 18 = 52 HP")
	assert_eq(r_grd.next_state.fighter_b.stamina, 20, "30 - 15 drain + 5 base = 20 SP")
	# Важно: heckler_momentum (от head_bard) НЕ срабатывает на ancestral_roast!
	assert_eq(r_grd.next_state.fighter_a.stamina, 35, "40 - 10 + 5 = 35 SP (no heckler_momentum)")
	assert_false(_has_event(r_grd.events, DuelEvent.TYPE_STAMINA_RESTORED, DuelEvent.REASON_PASSIVE_HECKLER_SP))
	assert_true(_has_event(r_grd.events, DuelEvent.TYPE_DAMAGE_DEALT, DuelEvent.REASON_ROAST_PIERCES_GUARD))

	# 2. ancestral_roast vs taunt -> прерывает taunt, 18 mental + 15 SP drain
	var r_tnt: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa.clone(), fb.clone(), 2),
		_cmd(ACTOR_A, CombatActions.ANCESTRAL_ROAST, 2),
		_cmd(ACTOR_B, CombatActions.TAUNT, 2),
		_config
	)
	assert_true(r_tnt.ok)
	assert_eq(r_tnt.next_state.fighter_a.hp, fa.hp, "Taunt interrupted")
	assert_eq(r_tnt.next_state.fighter_b.hp, 52)
	assert_eq(r_tnt.next_state.fighter_b.stamina, 20)
	assert_true(_has_event(r_tnt.events, DuelEvent.TYPE_DAMAGE_DEALT, DuelEvent.REASON_ROAST_INTERRUPTS_TAUNT))

	# 3. ancestral_roast vs throwing_axe -> топор прерывает разнос (12 phys), нет выжигания SP
	var r_axe: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa.clone(), fb.clone(), 2),
		_cmd(ACTOR_A, CombatActions.ANCESTRAL_ROAST, 2),
		_cmd(ACTOR_B, CombatActions.THROWING_AXE, 2),
		_config
	)
	assert_true(r_axe.ok)
	assert_eq(r_axe.next_state.fighter_a.hp, fa.hp - 12)
	assert_eq(r_axe.next_state.fighter_b.hp, 70)
	assert_eq(r_axe.next_state.fighter_b.stamina, 25, "30 - 10 axe + 5 base = 25 SP (no drain)")
	assert_true(_has_event(r_axe.events, DuelEvent.TYPE_DAMAGE_DEALT, DuelEvent.REASON_THROWING_AXE_INTERRUPTS_ROAST))

	# 4. ancestral_roast vs ancestral_roast -> clash 9 mental каждому, БЕЗ выжигания SP
	var fa_r: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_skald", &"legs_pegleg")
	var fb_r: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_skald", &"legs_pegleg")
	fa_r.hp = 60
	fb_r.hp = 60
	fa_r.stamina = 30
	fb_r.stamina = 30
	var r_cl: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa_r, fb_r, 2),
		_cmd(ACTOR_A, CombatActions.ANCESTRAL_ROAST, 2),
		_cmd(ACTOR_B, CombatActions.ANCESTRAL_ROAST, 2),
		_config
	)
	assert_true(r_cl.ok)
	assert_eq(r_cl.next_state.fighter_a.hp, 51, "60 - 9 = 51")
	assert_eq(r_cl.next_state.fighter_b.hp, 51)
	assert_eq(r_cl.next_state.fighter_a.stamina, 25, "30 - 10 + 5 = 25 (no drain on clash)")
	assert_eq(r_cl.next_state.fighter_b.stamina, 25)
	assert_false(_has_event(r_cl.events, DuelEvent.TYPE_STAMINA_SPENT, DuelEvent.REASON_ANCESTRAL_ROAST_DRAIN))

	# 5. ancestral_roast vs ale_gulp -> эль игнорирует разнос, нет выжигания, и CareerService НЕ считает это successful_blocks
	var fb_ale: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_brewer", &"legs_pegleg")
	fb_ale.hp = 50
	fb_ale.stamina = 20
	var r_ale: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa.clone(), fb_ale, 2),
		_cmd(ACTOR_A, CombatActions.ANCESTRAL_ROAST, 2),
		_cmd(ACTOR_B, CombatActions.ALE_GULP, 2),
		_config
	)
	assert_true(r_ale.ok)
	assert_eq(r_ale.next_state.fighter_b.hp, 58, "50 + 8 heal = 58 HP")
	assert_eq(r_ale.next_state.fighter_b.stamina, 50, "20 + 5 base + 25 ale = 50 SP (no drain)")
	assert_true(_has_event(r_ale.events, DuelEvent.TYPE_ATTACK_BLOCKED, DuelEvent.REASON_ALE_IGNORES_ROAST))

	# Проверка CareerService: REASON_ALE_IGNORES_ROAST у игрока (fighter_a) не должен увеличивать successful_blocks.
	var fa_ale: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_brewer", &"legs_pegleg")
	var fb_roast: CombatantState = _build_fighter(ACTOR_B, &"head_bard", &"torso_skald", &"legs_pegleg")
	var init_ale_state: DuelState = _make_duel(fa_ale, fb_roast, 2)
	var r_ale_player: RoundResult = CombatResolver.resolve_round(
		init_ale_state,
		_cmd(ACTOR_A, CombatActions.ALE_GULP, 2),
		_cmd(ACTOR_B, CombatActions.ANCESTRAL_ROAST, 2),
		_config
	)
	assert_true(r_ale_player.ok)
	var prof_a: DwarfProfile = DwarfGenerator.build_profile(
		_catalog.find_part(&"head_horned"),
		_catalog.find_part(&"torso_brewer"),
		_catalog.find_part(&"legs_pegleg"),
		_config,
		"A",
		1
	)
	var career: CareerState = CareerService.create_career(prof_a, "career_roast_ale")
	var finished_state: DuelState = r_ale_player.next_state.clone()
	finished_state.finished = true
	finished_state.outcome = DuelState.Outcome.WINNER_A
	var round_results: Array[RoundResult] = [r_ale_player]
	var rec_res: CareerRecordResult = CareerService.record_duel(career, init_ale_state, finished_state, round_results, _config)
	assert_true(rec_res.ok)
	assert_eq(rec_res.career.stats.successful_blocks, 0, "REASON_ALE_IGNORES_ROAST must not count as successful_blocks")


func test_four_new_passives_conditions_and_boundaries() -> void:
	# 1. candle_focus: срабатывает при старте < 20 SP (19 -> +3), НЕ срабатывает при старте == 20 SP
	var fa_cf: CombatantState = _build_fighter(ACTOR_A, &"head_miner", &"torso_blacksmith", &"legs_pegleg")
	var fb_cf: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_blacksmith", &"legs_pegleg")
	fa_cf.stamina = 19
	var r_cf_on: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa_cf, fb_cf, 2),
		_cmd(ACTOR_A, CombatActions.PASS, 2),
		_cmd(ACTOR_B, CombatActions.PASS, 2),
		_config
	)
	assert_eq(r_cf_on.next_state.fighter_a.stamina, 27, "19 + 5 base + 3 candle_focus = 27 SP")
	assert_true(_has_actor_event(r_cf_on.events, DuelEvent.TYPE_STAMINA_RESTORED, ACTOR_A, DuelEvent.REASON_PASSIVE_CANDLE_FOCUS))

	fa_cf.stamina = 20
	var r_cf_off: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa_cf, fb_cf, 2),
		_cmd(ACTOR_A, CombatActions.STRIKE, 2),
		_cmd(ACTOR_B, CombatActions.PASS, 2),
		_config
	)
	assert_eq(r_cf_off.next_state.fighter_a.stamina, 5, "Started at 20 SP -> 20 - 20 + 5 = 5 (NO candle_focus)")
	assert_false(_has_actor_event(r_cf_off.events, DuelEvent.TYPE_STAMINA_RESTORED, ACTOR_A, DuelEvent.REASON_PASSIVE_CANDLE_FOCUS))

	# 2. royal_boast: +0 на R7, +2 на R8 для physical и mental, +0 при нулевом уроне
	var fa_rb: CombatantState = _build_fighter(ACTOR_A, &"head_crown", &"torso_blacksmith", &"legs_pegleg")
	var fb_rb: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_blacksmith", &"legs_pegleg")
	fb_rb.hp = 70
	var r_rb_r7: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa_rb.clone(), fb_rb.clone(), 7),
		_cmd(ACTOR_A, CombatActions.STRIKE, 7),
		_cmd(ACTOR_B, CombatActions.PASS, 7),
		_config
	)
	assert_eq(r_rb_r7.next_state.fighter_b.hp, 70 - fa_rb.stats.strength, "No royal_boast on R7")
	assert_false(_has_event(r_rb_r7.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_PASSIVE_ROYAL_BOAST))

	var r_rb_r8_phys: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa_rb.clone(), fb_rb.clone(), 8),
		_cmd(ACTOR_A, CombatActions.STRIKE, 8),
		_cmd(ACTOR_B, CombatActions.PASS, 8),
		_config
	)
	assert_eq(r_rb_r8_phys.next_state.fighter_b.hp, 70 - (fa_rb.stats.strength + 5 + 2), "R8 phys: STR + 5 rage + 2 royal_boast")

	var r_rb_r8_ment: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa_rb.clone(), fb_rb.clone(), 8),
		_cmd(ACTOR_A, CombatActions.TAUNT, 8),
		_cmd(ACTOR_B, CombatActions.GUARD, 8),
		_config
	)
	assert_eq(r_rb_r8_ment.next_state.fighter_b.hp, 70 - (fa_rb.stats.charisma + 5 + 2), "R8 mental: CHA + 5 rage + 2 royal_boast")

	# 3. opening_lunge: +5 на R1 для physical (strike и guard_counter), +0 для mental на R1, +0 на R2
	var fa_ol: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_blacksmith", &"legs_spring_boots")
	var fb_ol: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_blacksmith", &"legs_pegleg")
	fb_ol.hp = 70
	var r_ol_cnt: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa_ol.clone(), fb_ol.clone(), 1),
		_cmd(ACTOR_A, CombatActions.GUARD, 1),
		_cmd(ACTOR_B, CombatActions.STRIKE, 1),
		_config
	)
	assert_eq(r_ol_cnt.next_state.fighter_b.hp, 70 - (8 + 5), "opening_lunge boosts R1 guard_counter: 8 + 5 = 13")

	var r_ol_ment: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa_ol.clone(), fb_ol.clone(), 1),
		_cmd(ACTOR_A, CombatActions.TAUNT, 1),
		_cmd(ACTOR_B, CombatActions.GUARD, 1),
		_config
	)
	assert_eq(r_ol_ment.next_state.fighter_b.hp, 70 - fa_ol.stats.charisma, "opening_lunge does NOT boost R1 mental taunt")

	var r_ol_r2: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa_ol.clone(), fb_ol.clone(), 2),
		_cmd(ACTOR_A, CombatActions.STRIKE, 2),
		_cmd(ACTOR_B, CombatActions.PASS, 2),
		_config
	)
	assert_eq(r_ol_r2.next_state.fighter_b.hp, 70 - fa_ol.stats.strength, "opening_lunge does NOT trigger on R2")

	# 4. grit_guard: +3 при прерывании strike-ом taunt / throwing_axe / ale_gulp / ancestral_roast; +0 на strike vs pass и clash
	var fa_gg: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_blacksmith", &"legs_kilt")
	var fb_gg: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_brewer", &"legs_pegleg")
	fb_gg.hp = 70
	var r_gg_int: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa_gg.clone(), fb_gg.clone(), 2),
		_cmd(ACTOR_A, CombatActions.STRIKE, 2),
		_cmd(ACTOR_B, CombatActions.ALE_GULP, 2),
		_config
	)
	assert_eq(r_gg_int.next_state.fighter_b.hp, 70 - (fa_gg.stats.strength + 3), "grit_guard +3 on strike interrupting ale_gulp")
	assert_true(_has_event(r_gg_int.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_PASSIVE_GRIT_GUARD))

	var r_gg_pass: RoundResult = CombatResolver.resolve_round(
		_make_duel(fa_gg.clone(), fb_gg.clone(), 2),
		_cmd(ACTOR_A, CombatActions.STRIKE, 2),
		_cmd(ACTOR_B, CombatActions.PASS, 2),
		_config
	)
	assert_eq(r_gg_pass.next_state.fighter_b.hp, 70 - fa_gg.stats.strength, "grit_guard does NOT trigger on strike vs pass")
	assert_false(_has_event(r_gg_pass.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_PASSIVE_GRIT_GUARD))


func _torso_for_action(action_id: StringName) -> StringName:
	match action_id:
		CombatActions.THROWING_AXE:
			return &"torso_blacksmith"
		CombatActions.ALE_GULP:
			return &"torso_brewer"
		CombatActions.STONE_STANCE:
			return &"torso_bouncer"
		CombatActions.HEADBUTT:
			return &"torso_berserker"
		CombatActions.ANCESTRAL_ROAST:
			return &"torso_skald"
		_:
			return &"torso_blacksmith"


func test_full_9x9_matrix_mirror_symmetry_and_zero_errors() -> void:
	var all_actions: Array[StringName] = [
		CombatActions.STRIKE,
		CombatActions.GUARD,
		CombatActions.TAUNT,
		CombatActions.THROWING_AXE,
		CombatActions.ALE_GULP,
		CombatActions.STONE_STANCE,
		CombatActions.HEADBUTT,
		CombatActions.ANCESTRAL_ROAST,
		CombatActions.PASS,
	]
	assert_eq(all_actions.size(), 9, "Stage 5B matrix must cover all 9 actions")

	var checked_pairs: int = 0
	for round_idx: int in [1, 8]:
		for act_a: StringName in all_actions:
			for act_b: StringName in all_actions:
				var fa: CombatantState = _build_fighter(ACTOR_A, &"head_miner", _torso_for_action(act_a), &"legs_kilt")
				var fb: CombatantState = _build_fighter(ACTOR_B, &"head_crown", _torso_for_action(act_b), &"legs_spring_boots")
				fa.hp = 55
				fb.hp = 48
				fa.stamina = 25 if act_a == CombatActions.STRIKE else 18
				fb.stamina = 35

				var s_ab: DuelState = _make_duel(fa.clone(), fb.clone(), round_idx)
				var r_ab: RoundResult = CombatResolver.resolve_round(
					s_ab, _cmd(ACTOR_A, act_a, round_idx), _cmd(ACTOR_B, act_b, round_idx), _config
				)
				assert_true(r_ab.ok, "9x9 pair %s vs %s (R%d) must succeed" % [String(act_a), String(act_b), round_idx])

				# Зеркальный запуск: меняем бойцов и действия местами
				var fa_swap: CombatantState = fb.clone()
				fa_swap.actor_id = ACTOR_A
				var fb_swap: CombatantState = fa.clone()
				fb_swap.actor_id = ACTOR_B
				var s_ba: DuelState = _make_duel(fa_swap, fb_swap, round_idx)
				var r_ba: RoundResult = CombatResolver.resolve_round(
					s_ba, _cmd(ACTOR_A, act_b, round_idx), _cmd(ACTOR_B, act_a, round_idx), _config
				)
				assert_true(r_ba.ok, "Mirrored pair %s vs %s (R%d) must succeed" % [String(act_b), String(act_a), round_idx])

				assert_eq(r_ab.next_state.fighter_a.hp, r_ba.next_state.fighter_b.hp, "Mirror HP A==B for %s vs %s" % [String(act_a), String(act_b)])
				assert_eq(r_ab.next_state.fighter_b.hp, r_ba.next_state.fighter_a.hp, "Mirror HP B==A for %s vs %s" % [String(act_a), String(act_b)])
				assert_eq(r_ab.next_state.fighter_a.stamina, r_ba.next_state.fighter_b.stamina, "Mirror SP A==B for %s vs %s" % [String(act_a), String(act_b)])
				assert_eq(r_ab.next_state.fighter_b.stamina, r_ba.next_state.fighter_a.stamina, "Mirror SP B==A for %s vs %s" % [String(act_a), String(act_b)])
				assert_eq(r_ab.next_state.fighter_a.ability_charges, r_ba.next_state.fighter_b.ability_charges)
				assert_eq(r_ab.next_state.fighter_b.ability_charges, r_ba.next_state.fighter_a.ability_charges)
				checked_pairs += 1

	assert_eq(checked_pairs, 162, "81 pairs checked on both Round 1 (opening_lunge) and Round 8 (rage + royal_boast)")
