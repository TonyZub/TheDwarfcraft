extends TestCase
## Юнит-тесты Этапа 2 (Variation, v0.3-variation): матрица 7x7, 3 активки, 6 пассивов, КД/заряды, 5 фикстур.

const DUEL_ID: String = "stage2_duel_1"
const ACTOR_A: StringName = &"player"
const ACTOR_B: StringName = &"opponent"

var _config: BalanceConfig = null
var _catalog: DwarfPartCatalog = null


func before_each() -> void:
	_config = BalanceConfig.new()
	_config.ruleset_version = "0.3-variation"
	_catalog = DwarfPartCatalog.create_default_stage2_catalog(_config)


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


func _find_events(events: Array[DuelEvent], event_type: StringName) -> Array[DuelEvent]:
	var matched: Array[DuelEvent] = []
	for ev: DuelEvent in events:
		if ev.type == event_type:
			matched.append(ev)
	return matched


func _has_event(events: Array[DuelEvent], event_type: StringName, reason: StringName) -> bool:
	for ev: DuelEvent in events:
		if ev.type == event_type and ev.reason == reason:
			return true
	return false


func test_fixture_1_throwing_axe_pierces_guard_on_round_8() -> void:
	# Фикстура 1 (§5.4): A(torso_blacksmith, 40 SP, 1 заряд) играет throwing_axe
	# против B(75 HP, legs_iron_boots, 40 SP) с guard на Раунде 8 (rage = +5).
	var fa: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_blacksmith", &"legs_pegleg")
	fa.stats.max_hp = 75
	fa.hp = 75
	fa.stamina = 40
	var fb: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_bouncer", &"legs_iron_boots")
	fb.stats.max_hp = 75
	fb.hp = 75
	fb.stamina = 40

	var state: DuelState = _make_duel(fa, fb, 8)
	var res: RoundResult = CombatResolver.resolve_round(
		state,
		_cmd(ACTOR_A, CombatActions.THROWING_AXE, 8),
		_cmd(ACTOR_B, CombatActions.GUARD, 8),
		_config
	)
	assert_true(res.ok, "throwing_axe vs guard must succeed")
	assert_eq(res.next_state.fighter_a.hp, 75, "No guard counter against throwing_axe")
	assert_eq(res.next_state.fighter_a.stamina, 35, "A: 40 - 10 + 5 = 35 SP")
	assert_eq(res.next_state.fighter_a.ability_charges, 0, "Axe charge spent")
	assert_eq(res.next_state.fighter_b.hp, 58, "B: 75 - (12 + 5) = 58 HP")
	assert_eq(res.next_state.fighter_b.stamina, 45, "B: 40 + 5 = 45 SP (no guard bonus)")
	assert_true(_has_event(res.events, DuelEvent.TYPE_ABILITY_USED, CombatActions.THROWING_AXE))
	assert_true(_has_event(res.events, DuelEvent.TYPE_DAMAGE_DEALT, DuelEvent.REASON_THROWING_AXE_PIERCES_GUARD))
	assert_false(_has_event(res.events, DuelEvent.TYPE_ATTACK_BLOCKED, DuelEvent.REASON_GUARD_BLOCKS_STRIKE))


func test_fixture_2_ale_gulp_ignores_taunt_and_sets_cooldown() -> void:
	# Фикстура 2 (§5.4): A(torso_brewer, 60/71 HP, 15/70 SP, 2 заряда, Раунд 2) играет ale_gulp
	# против B(head_bard, CHA=17, 40 SP) с taunt.
	var fa: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_brewer", &"legs_pegleg")
	assert_eq(fa.stats.max_hp, 71)
	assert_eq(fa.stats.max_stamina, 70)
	fa.hp = 60
	fa.stamina = 15
	var fb: CombatantState = _build_fighter(ACTOR_B, &"head_bard", &"torso_blacksmith", &"legs_pegleg")
	assert_eq(fb.stats.charisma, 17)
	fb.stamina = 40

	var state: DuelState = _make_duel(fa, fb, 2)
	var res: RoundResult = CombatResolver.resolve_round(
		state,
		_cmd(ACTOR_A, CombatActions.ALE_GULP, 2),
		_cmd(ACTOR_B, CombatActions.TAUNT, 2),
		_config
	)
	assert_true(res.ok)
	assert_eq(res.next_state.fighter_a.hp, 68, "A: 60 + 8 = 68 HP (ignores taunt)")
	assert_eq(res.next_state.fighter_a.stamina, 45, "A: 15 + 5 base + 25 ale = 45 SP")
	assert_eq(res.next_state.fighter_a.ability_charges, 1, "1 charge left")
	assert_eq(res.next_state.fighter_a.next_available_round, 5, "Cooldown 2 from round 2 -> round 5")
	assert_eq(res.next_state.fighter_b.stamina, 45, "B: 40 + 5 base only (heckler_momentum must NOT trigger)")
	assert_true(_has_event(res.events, DuelEvent.TYPE_ATTACK_BLOCKED, DuelEvent.REASON_ALE_IGNORES_TAUNT))
	assert_true(_has_event(res.events, DuelEvent.TYPE_HP_RESTORED, DuelEvent.REASON_ALE_GULP_HEAL))
	assert_true(_has_event(res.events, DuelEvent.TYPE_STAMINA_RESTORED, DuelEvent.REASON_ALE_GULP_SP))
	assert_false(_has_event(res.events, DuelEvent.TYPE_STAMINA_RESTORED, DuelEvent.REASON_PASSIVE_HECKLER_SP))


func test_fixture_3a_and_3b_stone_stance_with_iron_stance_and_steady_peg() -> void:
	# Вариант 3a: head_horned + torso_bouncer + legs_iron_boots (83 HP, 20/55 SP) vs strike (40 SP)
	var fa1: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_bouncer", &"legs_iron_boots")
	assert_eq(fa1.stats.max_hp, 83)
	assert_eq(fa1.stats.max_stamina, 55)
	fa1.stamina = 20
	var fb1: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_blacksmith", &"legs_pegleg")
	fb1.stamina = 40

	var s1: DuelState = _make_duel(fa1, fb1, 1)
	var r1: RoundResult = CombatResolver.resolve_round(
		s1, _cmd(ACTOR_A, CombatActions.STONE_STANCE, 1), _cmd(ACTOR_B, CombatActions.STRIKE, 1), _config
	)
	assert_true(r1.ok)
	assert_eq(r1.next_state.fighter_a.hp, 83, "Blocks strike completely")
	assert_eq(r1.next_state.fighter_a.stamina, 35, "20 + 5 + 10 = 35 SP")
	assert_eq(r1.next_state.fighter_a.ability_charges, 0)
	assert_eq(r1.next_state.fighter_b.hp, fb1.stats.max_hp - 10, "B takes 8 + 2 iron_stance = 10 counter")
	assert_eq(r1.next_state.fighter_b.stamina, 25, "40 - 20 + 5 = 25 SP")
	assert_true(_has_event(r1.events, DuelEvent.TYPE_ATTACK_BLOCKED, DuelEvent.REASON_STONE_STANCE_BLOCKS_STRIKE))
	assert_true(_has_event(r1.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_PASSIVE_IRON_STANCE))

	# Вариант 3b: head_horned + torso_bouncer + legs_pegleg (79 HP, 20/60 SP) vs throwing_axe (40 SP)
	var fa2: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_bouncer", &"legs_pegleg")
	assert_eq(fa2.stats.max_hp, 79)
	assert_eq(fa2.stats.max_stamina, 60)
	fa2.stamina = 20
	var fb2: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_blacksmith", &"legs_pegleg")
	fb2.stamina = 40

	var s2: DuelState = _make_duel(fa2, fb2, 1)
	var r2: RoundResult = CombatResolver.resolve_round(
		s2, _cmd(ACTOR_A, CombatActions.STONE_STANCE, 1), _cmd(ACTOR_B, CombatActions.THROWING_AXE, 1), _config
	)
	assert_true(r2.ok)
	assert_eq(r2.next_state.fighter_a.hp, 79, "Blocks axe completely")
	assert_eq(r2.next_state.fighter_a.stamina, 39, "20 + 5 + 10 + 4 steady_peg = 39 SP")
	assert_eq(r2.next_state.fighter_a.ability_charges, 0)
	assert_eq(r2.next_state.fighter_b.hp, fb2.stats.max_hp, "No counter against axe")
	assert_eq(r2.next_state.fighter_b.stamina, 35, "40 - 10 + 5 = 35 SP")
	assert_eq(r2.next_state.fighter_b.ability_charges, 0)
	assert_true(_has_event(r2.events, DuelEvent.TYPE_ATTACK_BLOCKED, DuelEvent.REASON_STONE_STANCE_BLOCKS_AXE))
	assert_true(_has_event(r2.events, DuelEvent.TYPE_STAMINA_RESTORED, DuelEvent.REASON_PASSIVE_STEADY_PEG))


func test_fixture_4_taunt_clash_thick_skull_vs_heckler_on_round_8() -> void:
	# Фикстура 4 (§5.4): A(head_bucket, CHA=13) vs B(head_bard, CHA=17), taunt vs taunt, Раунд 8 (rage +5).
	var fa: CombatantState = _build_fighter(ACTOR_A, &"head_bucket", &"torso_brewer", &"legs_pegleg")
	var fb: CombatantState = _build_fighter(ACTOR_B, &"head_bard", &"torso_brewer", &"legs_pegleg")
	assert_eq(fa.stats.charisma, 13)
	assert_eq(fb.stats.charisma, 17)
	var start_hp_a: int = fa.hp
	var start_hp_b: int = fb.hp

	var state: DuelState = _make_duel(fa, fb, 8)
	var res: RoundResult = CombatResolver.resolve_round(
		state, _cmd(ACTOR_A, CombatActions.TAUNT, 8), _cmd(ACTOR_B, CombatActions.TAUNT, 8), _config
	)
	assert_true(res.ok)
	# A получает floor(17/2)=8 -> thick_skull -2 = 6 -> +5 rage = 11
	assert_eq(res.next_state.fighter_a.hp, start_hp_a - 11)
	# B получает floor(13/2)=6 -> +5 rage = 11; heckler_momentum НЕ срабатывает
	assert_eq(res.next_state.fighter_b.hp, start_hp_b - 11)
	assert_eq(res.next_state.fighter_b.stamina, 45, "No heckler SP bonus on taunt_clash")
	assert_true(_has_event(res.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_PASSIVE_THICK_SKULL))
	assert_false(_has_event(res.events, DuelEvent.TYPE_STAMINA_RESTORED, DuelEvent.REASON_PASSIVE_HECKLER_SP))


func test_fixture_5_strike_clash_ram_clash_bonus() -> void:
	# Фикстура 5 (§5.4): A(head_horned, STR=20) vs B(STR=20), strike vs strike, Раунд 1.
	var fa: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_brewer", &"legs_pegleg")
	var fb: CombatantState = _build_fighter(ACTOR_B, &"head_bucket", &"torso_brewer", &"legs_pegleg")
	assert_eq(fa.stats.strength, 20)
	assert_eq(fb.stats.strength, 20)
	var start_hp_a: int = fa.hp
	var start_hp_b: int = fb.hp

	var state: DuelState = _make_duel(fa, fb, 1)
	var res: RoundResult = CombatResolver.resolve_round(
		state, _cmd(ACTOR_A, CombatActions.STRIKE, 1), _cmd(ACTOR_B, CombatActions.STRIKE, 1), _config
	)
	assert_true(res.ok)
	assert_eq(res.next_state.fighter_b.hp, start_hp_b - 13, "B takes floor(20/2) + 3 = 13")
	assert_eq(res.next_state.fighter_a.hp, start_hp_a - 10, "A takes floor(20/2) = 10")
	assert_true(_has_event(res.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_PASSIVE_RAM_CLASH))


func test_all_new_ability_interactions_in_7x7_matrix() -> void:
	# 1. strike vs throwing_axe -> strike прерывает топор, B теряет 10 SP и 1 заряд, получает полный STR
	var s1: DuelState = _make_duel(
		_build_fighter(ACTOR_A, &"head_bucket", &"torso_brewer", &"legs_pegleg"),
		_build_fighter(ACTOR_B, &"head_bucket", &"torso_blacksmith", &"legs_pegleg")
	)
	var r1: RoundResult = CombatResolver.resolve_round(
		s1, _cmd(ACTOR_A, CombatActions.STRIKE), _cmd(ACTOR_B, CombatActions.THROWING_AXE), _config
	)
	assert_true(r1.ok)
	assert_eq(r1.next_state.fighter_a.hp, s1.fighter_a.hp, "Axe was interrupted")
	assert_eq(r1.next_state.fighter_b.hp, s1.fighter_b.hp - s1.fighter_a.stats.strength)
	assert_eq(r1.next_state.fighter_b.stamina, 35, "B still spends 10 SP + 5 regen")
	assert_eq(r1.next_state.fighter_b.ability_charges, 0, "B still spends charge")
	assert_true(_has_event(r1.events, DuelEvent.TYPE_ACTION_INTERRUPTED, DuelEvent.REASON_STRIKE_INTERRUPTS_AXE))

	# 2. strike vs ale_gulp -> strike прерывает эль, B не лечится, теряет 1 заряд и получает КД 2
	var s2: DuelState = _make_duel(
		_build_fighter(ACTOR_A, &"head_bucket", &"torso_blacksmith", &"legs_pegleg"),
		_build_fighter(ACTOR_B, &"head_bucket", &"torso_brewer", &"legs_pegleg")
	)
	s2.fighter_b.hp = 50
	s2.fighter_b.stamina = 20
	var r2: RoundResult = CombatResolver.resolve_round(
		s2, _cmd(ACTOR_A, CombatActions.STRIKE), _cmd(ACTOR_B, CombatActions.ALE_GULP), _config
	)
	assert_true(r2.ok)
	assert_eq(r2.next_state.fighter_b.hp, 50 - s2.fighter_a.stats.strength, "No heal when interrupted")
	assert_eq(r2.next_state.fighter_b.stamina, 25, "Only +5 base regen, no +25 ale SP")
	assert_eq(r2.next_state.fighter_b.ability_charges, 1, "Charge still spent")
	assert_eq(r2.next_state.fighter_b.next_available_round, 4, "Round 1 + cd 2 + 1 = 4")
	assert_true(_has_event(r2.events, DuelEvent.TYPE_ACTION_INTERRUPTED, DuelEvent.REASON_STRIKE_INTERRUPTS_ALE))

	# 3. throwing_axe vs throwing_axe -> оба получают 12 физ. урона и тратят 10 SP и заряд
	var s3: DuelState = _make_duel(
		_build_fighter(ACTOR_A, &"head_horned", &"torso_blacksmith", &"legs_pegleg"),
		_build_fighter(ACTOR_B, &"head_horned", &"torso_blacksmith", &"legs_pegleg")
	)
	var r3: RoundResult = CombatResolver.resolve_round(
		s3, _cmd(ACTOR_A, CombatActions.THROWING_AXE), _cmd(ACTOR_B, CombatActions.THROWING_AXE), _config
	)
	assert_true(r3.ok)
	assert_eq(r3.next_state.fighter_a.hp, s3.fighter_a.hp - 12)
	assert_eq(r3.next_state.fighter_b.hp, s3.fighter_b.hp - 12)
	assert_eq(r3.next_state.fighter_a.ability_charges, 0)
	assert_eq(r3.next_state.fighter_b.ability_charges, 0)

	# 4. throwing_axe vs taunt -> топор прерывает насмешку, наносит 12
	var s4: DuelState = _make_duel(
		_build_fighter(ACTOR_A, &"head_horned", &"torso_blacksmith", &"legs_pegleg"),
		_build_fighter(ACTOR_B, &"head_bard", &"torso_brewer", &"legs_pegleg")
	)
	var r4: RoundResult = CombatResolver.resolve_round(
		s4, _cmd(ACTOR_A, CombatActions.THROWING_AXE), _cmd(ACTOR_B, CombatActions.TAUNT), _config
	)
	assert_true(r4.ok)
	assert_eq(r4.next_state.fighter_a.hp, s4.fighter_a.hp)
	assert_eq(r4.next_state.fighter_b.hp, s4.fighter_b.hp - 12)
	assert_true(_has_event(r4.events, DuelEvent.TYPE_ACTION_INTERRUPTED, DuelEvent.REASON_THROWING_AXE_INTERRUPTS_TAUNT))

	# 5. throwing_axe vs ale_gulp -> топор прерывает эль, наносит 12, B теряет заряд и КД
	var s5: DuelState = _make_duel(
		_build_fighter(ACTOR_A, &"head_horned", &"torso_blacksmith", &"legs_pegleg"),
		_build_fighter(ACTOR_B, &"head_horned", &"torso_brewer", &"legs_pegleg")
	)
	s5.fighter_b.hp = 50
	var r5: RoundResult = CombatResolver.resolve_round(
		s5, _cmd(ACTOR_A, CombatActions.THROWING_AXE), _cmd(ACTOR_B, CombatActions.ALE_GULP), _config
	)
	assert_true(r5.ok)
	assert_eq(r5.next_state.fighter_b.hp, 38)
	assert_eq(r5.next_state.fighter_b.ability_charges, 1)
	assert_eq(r5.next_state.fighter_b.next_available_round, 4)
	assert_true(_has_event(r5.events, DuelEvent.TYPE_ACTION_INTERRUPTED, DuelEvent.REASON_THROWING_AXE_INTERRUPTS_ALE))

	# 6. ale_gulp vs ale_gulp -> оба лечатся +8 HP и +30 SP (5+25), Rage НЕ усиливает лечение!
	var s6: DuelState = _make_duel(
		_build_fighter(ACTOR_A, &"head_horned", &"torso_brewer", &"legs_pegleg"),
		_build_fighter(ACTOR_B, &"head_horned", &"torso_brewer", &"legs_pegleg"),
		8
	)
	s6.fighter_a.hp = 40
	s6.fighter_b.hp = 40
	s6.fighter_a.stamina = 10
	s6.fighter_b.stamina = 10
	var r6: RoundResult = CombatResolver.resolve_round(
		s6, _cmd(ACTOR_A, CombatActions.ALE_GULP, 8), _cmd(ACTOR_B, CombatActions.ALE_GULP, 8), _config
	)
	assert_true(r6.ok)
	assert_eq(r6.next_state.fighter_a.hp, 48, "Rage does not boost heal")
	assert_eq(r6.next_state.fighter_b.hp, 48)
	assert_eq(r6.next_state.fighter_a.stamina, 40, "10 + 5 + 25 = 40 SP")
	assert_eq(r6.next_state.fighter_b.stamina, 40)

	# 7. stone_stance vs taunt -> 0 урона, без контры, +10 SP (+4 steady_peg)
	var s7: DuelState = _make_duel(
		_build_fighter(ACTOR_A, &"head_horned", &"torso_bouncer", &"legs_pegleg"),
		_build_fighter(ACTOR_B, &"head_bard", &"torso_brewer", &"legs_pegleg")
	)
	s7.fighter_a.stamina = 20
	var r7: RoundResult = CombatResolver.resolve_round(
		s7, _cmd(ACTOR_A, CombatActions.STONE_STANCE), _cmd(ACTOR_B, CombatActions.TAUNT), _config
	)
	assert_true(r7.ok)
	assert_eq(r7.next_state.fighter_a.hp, s7.fighter_a.hp)
	assert_eq(r7.next_state.fighter_b.hp, s7.fighter_b.hp, "No counter against taunt")
	assert_eq(r7.next_state.fighter_a.stamina, 39, "20 + 5 + 10 + 4 = 39 SP")
	assert_eq(r7.next_state.fighter_b.stamina, 45, "No heckler bonus when taunt blocked")
	assert_true(_has_event(r7.events, DuelEvent.TYPE_ATTACK_BLOCKED, DuelEvent.REASON_STONE_STANCE_BLOCKS_TAUNT))

	# 8. stone_stance vs guard / pass / ale_gulp / stone_stance -> заряд впустую, без бонуса SP
	var s8: DuelState = _make_duel(
		_build_fighter(ACTOR_A, &"head_horned", &"torso_bouncer", &"legs_pegleg"),
		_build_fighter(ACTOR_B, &"head_horned", &"torso_bouncer", &"legs_pegleg")
	)
	s8.fighter_a.stamina = 20
	var r8: RoundResult = CombatResolver.resolve_round(
		s8, _cmd(ACTOR_A, CombatActions.STONE_STANCE), _cmd(ACTOR_B, CombatActions.GUARD), _config
	)
	assert_true(r8.ok)
	assert_eq(r8.next_state.fighter_a.stamina, 25, "Only +5 base regen when wasted")
	assert_eq(r8.next_state.fighter_a.ability_charges, 0)
	assert_true(_has_event(r8.events, DuelEvent.TYPE_STATUS_APPLIED, DuelEvent.REASON_STONE_STANCE_WASTED))


func test_full_mirror_symmetry_all_49_pairs_with_passives_and_rage() -> void:
	var all_actions: Array[StringName] = [
		CombatActions.STRIKE,
		CombatActions.GUARD,
		CombatActions.TAUNT,
		CombatActions.PASS,
		CombatActions.THROWING_AXE,
		CombatActions.ALE_GULP,
		CombatActions.STONE_STANCE,
	]
	for act_x: StringName in all_actions:
		for act_y: StringName in all_actions:
			var torso_x: StringName = _torso_for_action(act_x)
			var torso_y: StringName = _torso_for_action(act_y)

			var fx1: CombatantState = _build_fighter(ACTOR_A, &"head_horned", torso_x, &"legs_iron_boots")
			var fy1: CombatantState = _build_fighter(ACTOR_B, &"head_bucket", torso_y, &"legs_pegleg")
			fx1.hp = 45
			fy1.hp = 52
			fx1.stamina = 30
			fy1.stamina = 35

			var fy2: CombatantState = _build_fighter(ACTOR_A, &"head_bucket", torso_y, &"legs_pegleg")
			var fx2: CombatantState = _build_fighter(ACTOR_B, &"head_horned", torso_x, &"legs_iron_boots")
			fy2.hp = 52
			fx2.hp = 45
			fy2.stamina = 35
			fx2.stamina = 30

			var state_xy: DuelState = _make_duel(fx1, fy1, 8)
			var state_yx: DuelState = _make_duel(fy2, fx2, 8)

			var r_xy: RoundResult = CombatResolver.resolve_round(
				state_xy, _cmd(ACTOR_A, act_x, 8), _cmd(ACTOR_B, act_y, 8), _config
			)
			var r_yx: RoundResult = CombatResolver.resolve_round(
				state_yx, _cmd(ACTOR_A, act_y, 8), _cmd(ACTOR_B, act_x, 8), _config
			)

			var msg: String = "7x7 mirror %s vs %s" % [String(act_x), String(act_y)]
			assert_true(r_xy.ok, msg + " xy ok")
			assert_true(r_yx.ok, msg + " yx ok")
			assert_eq(r_xy.next_state.fighter_a.hp, r_yx.next_state.fighter_b.hp, msg + " X hp")
			assert_eq(r_xy.next_state.fighter_b.hp, r_yx.next_state.fighter_a.hp, msg + " Y hp")
			assert_eq(r_xy.next_state.fighter_a.stamina, r_yx.next_state.fighter_b.stamina, msg + " X sp")
			assert_eq(r_xy.next_state.fighter_b.stamina, r_yx.next_state.fighter_a.stamina, msg + " Y sp")
			assert_eq(r_xy.next_state.fighter_a.ability_charges, r_yx.next_state.fighter_b.ability_charges, msg + " X charges")
			assert_eq(r_xy.next_state.fighter_b.ability_charges, r_yx.next_state.fighter_a.ability_charges, msg + " Y charges")
			assert_eq(r_xy.next_state.history[0].summary_code, r_yx.next_state.history[0].summary_code, msg + " summary")


func test_remaining_passives_heckler_second_wind_and_thick_skull_min_1() -> void:
	# second_wind: +10 starting SP -> 50 SP (и clamp в max_stamina)
	var fa_sw: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_blacksmith", &"legs_slippers")
	assert_eq(fa_sw.stamina, 50, "second_wind grants 40 + 10 = 50 starting SP")

	# heckler_momentum: +5 SP за чистую насмешку по guard и pass
	var fa_bard: CombatantState = _build_fighter(ACTOR_A, &"head_bard", &"torso_blacksmith", &"legs_pegleg")
	var fb_def: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_bouncer", &"legs_pegleg")
	fa_bard.stamina = 30
	var s_hk: DuelState = _make_duel(fa_bard, fb_def, 1)
	var r_hk: RoundResult = CombatResolver.resolve_round(
		s_hk, _cmd(ACTOR_A, CombatActions.TAUNT), _cmd(ACTOR_B, CombatActions.GUARD), _config
	)
	assert_true(r_hk.ok)
	assert_eq(r_hk.next_state.fighter_a.stamina, 40, "30 + 5 base + 5 heckler = 40 SP")
	assert_true(_has_event(r_hk.events, DuelEvent.TYPE_STAMINA_RESTORED, DuelEvent.REASON_PASSIVE_HECKLER_SP))

	# thick_skull не опускает ненулевой ментальный урон ниже 1 HP
	var fa_low_cha: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_brewer", &"legs_pegleg")
	fa_low_cha.stats.charisma = 2
	var fb_bucket: CombatantState = _build_fighter(ACTOR_B, &"head_bucket", &"torso_brewer", &"legs_pegleg")
	var start_hp: int = fb_bucket.hp
	var s_min: DuelState = _make_duel(fa_low_cha, fb_bucket, 1)
	var r_min: RoundResult = CombatResolver.resolve_round(
		s_min, _cmd(ACTOR_A, CombatActions.TAUNT), _cmd(ACTOR_B, CombatActions.GUARD), _config
	)
	assert_true(r_min.ok)
	assert_eq(r_min.next_state.fighter_b.hp, start_hp - 1, "thick_skull clamps mental damage to min 1")


func test_ability_cooldown_charges_and_validation_errors() -> void:
	# 1. Фиксированный боец без активки -> ERR_ABILITY_NOT_OWNED
	var fixed_a: CombatantState = CombatResolver.create_fixed_fighter(ACTOR_A, "FixedA", _config)
	var fixed_b: CombatantState = CombatResolver.create_fixed_fighter(ACTOR_B, "FixedB", _config)
	var s_fixed: DuelState = _make_duel(fixed_a, fixed_b, 1)
	assert_eq(
		CombatResolver.get_ability_unavailable_reason(s_fixed, ACTOR_A, _config),
		RoundResult.ERR_ABILITY_NOT_OWNED
	)
	var r_unowned: RoundResult = CombatResolver.resolve_round(
		s_fixed, _cmd(ACTOR_A, CombatActions.THROWING_AXE), _cmd(ACTOR_B, CombatActions.GUARD), _config
	)
	assert_false(r_unowned.ok)
	assert_eq(r_unowned.error_code, RoundResult.ERR_ABILITY_NOT_OWNED)

	# 2. Боец с ale_gulp пытается кинуть чужой throwing_axe -> ERR_ABILITY_NOT_OWNED
	var fa: CombatantState = _build_fighter(ACTOR_A, &"head_horned", &"torso_brewer", &"legs_pegleg")
	var fb: CombatantState = _build_fighter(ACTOR_B, &"head_horned", &"torso_blacksmith", &"legs_pegleg")
	var s: DuelState = _make_duel(fa, fb, 1)
	var r_wrong_ab: RoundResult = CombatResolver.resolve_round(
		s, _cmd(ACTOR_A, CombatActions.THROWING_AXE), _cmd(ACTOR_B, CombatActions.GUARD), _config
	)
	assert_false(r_wrong_ab.ok)
	assert_eq(r_wrong_ab.error_code, RoundResult.ERR_ABILITY_NOT_OWNED)

	# 3. ale_gulp: применение в раунде 1 -> раунды 2 и 3 КД, раунд 4 доступно, раунд 5 нет зарядов
	var r_r1: RoundResult = CombatResolver.resolve_round(
		s, _cmd(ACTOR_A, CombatActions.ALE_GULP, 1), _cmd(ACTOR_B, CombatActions.GUARD, 1), _config
	)
	assert_true(r_r1.ok)
	var s_r2: DuelState = r_r1.next_state
	assert_eq(s_r2.round_index, 2)
	assert_eq(s_r2.fighter_a.get_cooldown_remaining(2), 2)
	assert_eq(CombatResolver.get_ability_unavailable_reason(s_r2, ACTOR_A, _config), RoundResult.ERR_ABILITY_ON_COOLDOWN)
	assert_false(CombatResolver.is_action_available(s_r2, ACTOR_A, CombatActions.ALE_GULP, _config))
	var r_cd: RoundResult = CombatResolver.resolve_round(
		s_r2, _cmd(ACTOR_A, CombatActions.ALE_GULP, 2), _cmd(ACTOR_B, CombatActions.GUARD, 2), _config
	)
	assert_false(r_cd.ok)
	assert_eq(r_cd.error_code, RoundResult.ERR_ABILITY_ON_COOLDOWN)

	# Прокручиваем раунды 2 и 3 на guard vs guard -> в раунде 4 ale_gulp снова доступен
	var s_r3: DuelState = CombatResolver.resolve_round(
		s_r2, _cmd(ACTOR_A, CombatActions.GUARD, 2), _cmd(ACTOR_B, CombatActions.GUARD, 2), _config
	).next_state
	assert_eq(s_r3.fighter_a.get_cooldown_remaining(3), 1)
	assert_eq(CombatResolver.get_ability_unavailable_reason(s_r3, ACTOR_A, _config), RoundResult.ERR_ABILITY_ON_COOLDOWN)

	var s_r4: DuelState = CombatResolver.resolve_round(
		s_r3, _cmd(ACTOR_A, CombatActions.GUARD, 3), _cmd(ACTOR_B, CombatActions.GUARD, 3), _config
	).next_state
	assert_eq(s_r4.fighter_a.get_cooldown_remaining(4), 0)
	assert_eq(CombatResolver.get_ability_unavailable_reason(s_r4, ACTOR_A, _config), RoundResult.ERR_NONE)
	assert_true(CombatResolver.is_action_available(s_r4, ACTOR_A, CombatActions.ALE_GULP, _config))

	# 2-й заряд тратится в раунде 4 -> в раунде 5 ошибка ERR_NO_ABILITY_CHARGES (приоритетнее КД)
	var s_r5: DuelState = CombatResolver.resolve_round(
		s_r4, _cmd(ACTOR_A, CombatActions.ALE_GULP, 4), _cmd(ACTOR_B, CombatActions.GUARD, 4), _config
	).next_state
	assert_eq(s_r5.fighter_a.ability_charges, 0)
	assert_eq(CombatResolver.get_ability_unavailable_reason(s_r5, ACTOR_A, _config), RoundResult.ERR_NO_ABILITY_CHARGES)
	var r_no_chg: RoundResult = CombatResolver.resolve_round(
		s_r5, _cmd(ACTOR_A, CombatActions.ALE_GULP, 5), _cmd(ACTOR_B, CombatActions.GUARD, 5), _config
	)
	assert_false(r_no_chg.ok)
	assert_eq(r_no_chg.error_code, RoundResult.ERR_NO_ABILITY_CHARGES)

	# 4. throwing_axe: 9 SP -> ERR_INSUFFICIENT_STAMINA; 10 SP -> ERR_NONE
	var s_axe: DuelState = _make_duel(fb, fa, 1)
	s_axe.fighter_a.stamina = 9
	assert_eq(CombatResolver.get_ability_unavailable_reason(s_axe, ACTOR_B, _config), RoundResult.ERR_INSUFFICIENT_STAMINA)
	s_axe.fighter_a.stamina = 10
	assert_eq(CombatResolver.get_ability_unavailable_reason(s_axe, ACTOR_B, _config), RoundResult.ERR_NONE)


func _torso_for_action(action_id: StringName) -> StringName:
	match action_id:
		CombatActions.THROWING_AXE:
			return &"torso_blacksmith"
		CombatActions.ALE_GULP:
			return &"torso_brewer"
		CombatActions.STONE_STANCE:
			return &"torso_bouncer"
		_:
			return &"torso_blacksmith"
