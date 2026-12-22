extends TestCase
## Юнит-тесты CareerService: 3W/3L, идемпотентность, 19 счётчиков, 3 ступени тайбрейка, 11 титулов.

const ACTOR_A: StringName = &"player"
const ACTOR_B: StringName = &"opponent"

var _config: BalanceConfig = null
var _catalog: DwarfPartCatalog = null


func before_each() -> void:
	_config = BalanceConfig.new()
	_config.ruleset_version = "0.3-variation"
	_catalog = DwarfPartCatalog.create_default_stage2_catalog(_config)


func _make_finished_duel(duel_id: String, outcome: DuelState.Outcome, player_hp: int = 30) -> DuelState:
	var fa: CombatantState = CombatResolver.create_fixed_fighter(ACTOR_A, "Torvald", _config)
	var fb: CombatantState = CombatResolver.create_fixed_fighter(ACTOR_B, "Bryn", _config)
	var state: DuelState = CombatResolver.create_initial_state(duel_id, fa, fb, _config)
	state.finished = true
	state.outcome = outcome
	state.fighter_a.hp = player_hp
	if outcome == DuelState.Outcome.WINNER_A:
		state.fighter_b.hp = 0
		state.end_reason = DuelState.EndReason.KO
	elif outcome == DuelState.Outcome.WINNER_B:
		state.fighter_a.hp = 0
		state.end_reason = DuelState.EndReason.KO
	else:
		state.end_reason = DuelState.EndReason.DOUBLE_KO
	return state


func _make_active_career(seed_val: int = 1001) -> CareerState:
	var prof: DwarfProfile = DwarfGenerator.generate(_catalog, _config, seed_val)
	return CareerService.create_career(prof, "career_test_1")


func test_fixture_1_transitions_draws_and_duel_id_idempotency() -> void:
	# Фикстура 1 (stage3-career.md §7):
	# d1=WIN, d2=DRAW, d2=DRAW (дубль), d3=LOSS, d4=WIN, d5=WIN -> CHAMPION (3-1, 1N, 5 duels); d6 rejected.
	var career: CareerState = _make_active_career()
	var empty_rounds: Array[RoundResult] = []

	var r1: CareerRecordResult = CareerService.record_duel(
		career, null, _make_finished_duel("d1", DuelState.Outcome.WINNER_A, 42), empty_rounds, _config
	)
	assert_true(r1.ok)
	assert_false(r1.just_finished)
	assert_eq(career.stats.duels_played, 0, "Input career must not be mutated")
	career = r1.career
	assert_eq(career.stats.wins, 1)
	assert_eq(career.stats.min_win_hp, 42)

	var r2: CareerRecordResult = CareerService.record_duel(
		career, null, _make_finished_duel("d2", DuelState.Outcome.DRAW, 0), empty_rounds, _config
	)
	assert_true(r2.ok)
	assert_false(r2.just_finished)
	career = r2.career
	assert_eq(career.stats.draws, 1)
	assert_eq(career.stats.min_win_hp, 42, "Draw does not change min_win_hp")

	# Дубль d2 -> отклоняется без изменения состояния.
	var r2_dup: CareerRecordResult = CareerService.record_duel(
		career, null, _make_finished_duel("d2", DuelState.Outcome.DRAW, 0), empty_rounds, _config
	)
	assert_false(r2_dup.ok)
	assert_eq(r2_dup.error_code, CareerRecordResult.ERR_DUPLICATE_DUEL_ID)
	assert_null(r2_dup.career)
	assert_eq(career.stats.draws, 1)
	assert_eq(career.stats.duels_played, 2)

	var r3: CareerRecordResult = CareerService.record_duel(
		career, null, _make_finished_duel("d3", DuelState.Outcome.WINNER_B, 0), empty_rounds, _config
	)
	assert_true(r3.ok)
	assert_false(r3.just_finished)
	career = r3.career
	assert_eq(career.stats.losses, 1)
	assert_eq(career.stats.min_win_hp, 42, "Loss does not change min_win_hp")

	var r4: CareerRecordResult = CareerService.record_duel(
		career, null, _make_finished_duel("d4", DuelState.Outcome.WINNER_A, 19), empty_rounds, _config
	)
	assert_true(r4.ok)
	assert_false(r4.just_finished)
	career = r4.career
	assert_eq(career.stats.wins, 2)
	assert_eq(career.stats.min_win_hp, 19)

	var r5: CareerRecordResult = CareerService.record_duel(
		career, null, _make_finished_duel("d5", DuelState.Outcome.WINNER_A, 28), empty_rounds, _config
	)
	assert_true(r5.ok)
	assert_true(r5.just_finished)
	career = r5.career
	assert_eq(career.stats.wins, 3)
	assert_eq(career.stats.losses, 1)
	assert_eq(career.stats.draws, 1)
	assert_eq(career.stats.duels_played, 5)
	assert_eq(career.stats.min_win_hp, 19)
	assert_eq(career.outcome, CareerState.Outcome.CHAMPION)
	assert_true(career.is_finished())
	assert_true(career.is_champion())
	assert_ne(career.title_id, &"")

	# Попытка записать d6 после завершения карьеры -> ERR_CAREER_ALREADY_FINISHED.
	var r6: CareerRecordResult = CareerService.record_duel(
		career, null, _make_finished_duel("d6", DuelState.Outcome.WINNER_B, 0), empty_rounds, _config
	)
	assert_false(r6.ok)
	assert_eq(r6.error_code, CareerRecordResult.ERR_CAREER_ALREADY_FINISHED)
	assert_eq(career.stats.losses, 1)
	assert_eq(career.outcome, CareerState.Outcome.CHAMPION)


func test_all_career_end_scores_3_0_3_2_0_3_2_3_and_draws_never_finish() -> void:
	var empty_rounds: Array[RoundResult] = []

	# 3-0 -> CHAMPION
	var c30: CareerState = _make_active_career(1)
	for i: int in range(3):
		c30 = CareerService.record_duel(c30, null, _make_finished_duel("w%d" % i, DuelState.Outcome.WINNER_A, 30), empty_rounds, _config).career
	assert_eq(c30.outcome, CareerState.Outcome.CHAMPION)
	assert_eq(c30.title_id, CareerService.TITLE_UNDEFEATED_CHAMPION)

	# 3-2 -> CHAMPION
	var c32: CareerState = _make_active_career(2)
	c32 = CareerService.record_duel(c32, null, _make_finished_duel("a1", DuelState.Outcome.WINNER_B, 0), empty_rounds, _config).career
	c32 = CareerService.record_duel(c32, null, _make_finished_duel("a2", DuelState.Outcome.WINNER_A, 25), empty_rounds, _config).career
	c32 = CareerService.record_duel(c32, null, _make_finished_duel("a3", DuelState.Outcome.WINNER_B, 0), empty_rounds, _config).career
	c32 = CareerService.record_duel(c32, null, _make_finished_duel("a4", DuelState.Outcome.WINNER_A, 25), empty_rounds, _config).career
	assert_false(c32.is_finished())
	c32 = CareerService.record_duel(c32, null, _make_finished_duel("a5", DuelState.Outcome.WINNER_A, 25), empty_rounds, _config).career
	assert_eq(c32.outcome, CareerState.Outcome.CHAMPION)

	# 0-3 -> RETIRED
	var c03: CareerState = _make_active_career(3)
	for i: int in range(3):
		c03 = CareerService.record_duel(c03, null, _make_finished_duel("l%d" % i, DuelState.Outcome.WINNER_B, 0), empty_rounds, _config).career
	assert_eq(c03.outcome, CareerState.Outcome.RETIRED)
	assert_eq(c03.stats.min_win_hp, -1)
	assert_eq(c03.title_id, CareerService.TITLE_BITTER_ZERO)

	# 2-3 -> RETIRED
	var c23: CareerState = _make_active_career(4)
	c23 = CareerService.record_duel(c23, null, _make_finished_duel("b1", DuelState.Outcome.WINNER_A, 30), empty_rounds, _config).career
	c23 = CareerService.record_duel(c23, null, _make_finished_duel("b2", DuelState.Outcome.WINNER_A, 30), empty_rounds, _config).career
	c23 = CareerService.record_duel(c23, null, _make_finished_duel("b3", DuelState.Outcome.WINNER_B, 0), empty_rounds, _config).career
	c23 = CareerService.record_duel(c23, null, _make_finished_duel("b4", DuelState.Outcome.WINNER_B, 0), empty_rounds, _config).career
	assert_false(c23.is_finished())
	c23 = CareerService.record_duel(c23, null, _make_finished_duel("b5", DuelState.Outcome.WINNER_B, 0), empty_rounds, _config).career
	assert_eq(c23.outcome, CareerState.Outcome.RETIRED)
	assert_eq(c23.title_id, CareerService.TITLE_CLOSE_RETIREMENT)

	# 5 ничьих подряд не завершают карьеру.
	var cd: CareerState = _make_active_career(5)
	for i: int in range(5):
		var rd: CareerRecordResult = CareerService.record_duel(
			cd, null, _make_finished_duel("dr%d" % i, DuelState.Outcome.DRAW, 0), empty_rounds, _config
		)
		assert_true(rd.ok)
		assert_false(rd.just_finished)
		cd = rd.career
	assert_false(cd.is_finished())
	assert_eq(cd.stats.draws, 5)
	assert_eq(cd.stats.duels_played, 5)


func test_record_duel_validation_errors() -> void:
	var career: CareerState = _make_active_career()
	var empty_rounds: Array[RoundResult] = []

	var r_null: CareerRecordResult = CareerService.record_duel(null, null, null, empty_rounds, _config)
	assert_false(r_null.ok)
	assert_eq(r_null.error_code, CareerRecordResult.ERR_INVALID_INPUT)

	var unfinished: DuelState = _make_finished_duel("u1", DuelState.Outcome.NONE, 75)
	unfinished.finished = false
	var r_unfin: CareerRecordResult = CareerService.record_duel(career, null, unfinished, empty_rounds, _config)
	assert_false(r_unfin.ok)
	assert_eq(r_unfin.error_code, CareerRecordResult.ERR_DUEL_NOT_FINISHED)

	var empty_id: DuelState = _make_finished_duel("", DuelState.Outcome.WINNER_A, 40)
	var r_empty_id: CareerRecordResult = CareerService.record_duel(career, null, empty_id, empty_rounds, _config)
	assert_false(r_empty_id.ok)
	assert_eq(r_empty_id.error_code, CareerRecordResult.ERR_EMPTY_DUEL_ID)


func test_all_19_career_stats_counters_from_real_combat_rounds() -> void:
	# Собираем реальную дуэль (torso_brewer для ale_gulp + head_horned + legs_pegleg),
	# чтобы проверить ВСЕ 19 счётчиков, включая low_sp_rounds, ale_ignores_taunt != block, taunt_clash != successful_taunts.
	var prof_a: DwarfProfile = DwarfGenerator.build_profile(
		_catalog.find_part(&"head_horned"),
		_catalog.find_part(&"torso_brewer"),
		_catalog.find_part(&"legs_pegleg"),
		_config,
		"Борин Хмельной",
		11
	)
	var prof_b: DwarfProfile = DwarfGenerator.build_profile(
		_catalog.find_part(&"head_horned"),
		_catalog.find_part(&"torso_blacksmith"),
		_catalog.find_part(&"legs_pegleg"),
		_config,
		"Брин Костолом",
		12
	)
	var fa: CombatantState = CombatResolver.create_fighter_from_profile(ACTOR_A, prof_a, _config)
	var fb: CombatantState = CombatResolver.create_fighter_from_profile(ACTOR_B, prof_b, _config)
	fa.stamina = 15 # стартовый раунд 1 с SP < 20 -> low_sp_rounds += 1
	fb.hp = 47 # чтобы бой закончился KO на 6-м раунде

	var duel_id: String = "real_stats_duel"
	var initial_state: DuelState = CombatResolver.create_initial_state(duel_id, fa, fb, _config)
	var state: DuelState = initial_state
	var rounds: Array[RoundResult] = []

	# Р1 (A SP=15 -> low_sp=1): A=guard vs B=strike -> A blocks (+1 block, +1 counter, 8 phys dealt), A SP=15+5+10+4=34
	var rr1: RoundResult = CombatResolver.resolve_round(
		state, ActionCommand.new(duel_id, 1, ACTOR_A, CombatActions.GUARD), ActionCommand.new(duel_id, 1, ACTOR_B, CombatActions.STRIKE), _config
	)
	assert_true(rr1.ok)
	rounds.append(rr1)
	state = rr1.next_state # B hp=39

	# Р2 (A SP=34): A=pass vs B=taunt -> A takes 15 mental (damage_taken=15), pass_uses=1, A hp=71-15=56, A SP=39
	var rr2: RoundResult = CombatResolver.resolve_round(
		state, ActionCommand.new(duel_id, 2, ACTOR_A, CombatActions.PASS), ActionCommand.new(duel_id, 2, ACTOR_B, CombatActions.TAUNT), _config
	)
	assert_true(rr2.ok)
	rounds.append(rr2)
	state = rr2.next_state

	# Р3 (A SP=39): A=ale_gulp vs B=taunt -> ale_ignores_taunt (НЕ block!), hp_restored=8 (56->64), ability_uses=1, A SP=39+5+25=69
	var rr3: RoundResult = CombatResolver.resolve_round(
		state, ActionCommand.new(duel_id, 3, ACTOR_A, CombatActions.ALE_GULP), ActionCommand.new(duel_id, 3, ACTOR_B, CombatActions.TAUNT), _config
	)
	assert_true(rr3.ok)
	rounds.append(rr3)
	state = rr3.next_state

	# Р4: A=taunt vs B=taunt -> taunt_clash (7 mental dealt, 7 taken; НЕ successful_taunts!), A hp=57, B hp=32
	var rr4: RoundResult = CombatResolver.resolve_round(
		state, ActionCommand.new(duel_id, 4, ACTOR_A, CombatActions.TAUNT), ActionCommand.new(duel_id, 4, ACTOR_B, CombatActions.TAUNT), _config
	)
	assert_true(rr4.ok)
	rounds.append(rr4)
	state = rr4.next_state

	# Р5: A=taunt vs B=guard -> taunt_hit (15 mental dealt, successful_taunts=1!), B hp=17
	var rr5: RoundResult = CombatResolver.resolve_round(
		state, ActionCommand.new(duel_id, 5, ACTOR_A, CombatActions.TAUNT), ActionCommand.new(duel_id, 5, ACTOR_B, CombatActions.GUARD), _config
	)
	assert_true(rr5.ok)
	rounds.append(rr5)
	state = rr5.next_state

	# Р6: A=strike vs B=taunt -> 20 phys dealt -> B KO (0 HP), A wins with 57 HP!
	var rr6: RoundResult = CombatResolver.resolve_round(
		state, ActionCommand.new(duel_id, 6, ACTOR_A, CombatActions.STRIKE), ActionCommand.new(duel_id, 6, ACTOR_B, CombatActions.TAUNT), _config
	)
	assert_true(rr6.ok)
	assert_true(rr6.duel_finished)
	rounds.append(rr6)
	state = rr6.next_state

	var career: CareerState = CareerService.create_career(prof_a, "career_stats_check")
	var rec_res: CareerRecordResult = CareerService.record_duel(career, initial_state, state, rounds, _config)
	assert_true(rec_res.ok)
	var st: CareerStats = rec_res.career.stats

	assert_eq(st.duels_played, 1)
	assert_eq(st.wins, 1)
	assert_eq(st.losses, 0)
	assert_eq(st.draws, 0)
	assert_eq(st.total_rounds, 6)
	assert_eq(st.strike_uses, 1)
	assert_eq(st.guard_uses, 1)
	assert_eq(st.taunt_uses, 2)
	assert_eq(st.ability_uses, 1)
	assert_eq(st.pass_uses, 1)
	assert_eq(st.successful_blocks, 1, "ale_ignores_taunt must NOT count as successful_blocks")
	assert_eq(st.successful_counters, 1)
	assert_eq(st.successful_taunts, 1, "taunt_clash must NOT count as successful_taunts")
	assert_eq(st.physical_damage_dealt, 28, "8 counter + 20 strike = 28")
	assert_eq(st.mental_damage_dealt, 22, "7 clash + 15 hit = 22")
	assert_eq(st.damage_taken, 22, "15 taunt + 7 clash = 22")
	assert_eq(st.hp_restored, 8)
	assert_eq(st.low_sp_rounds, 1)
	assert_eq(st.min_win_hp, 57)


func test_fixture_2_recommended_slot_all_three_tiebreak_tiers_and_favorite_action() -> void:
	# 2a: явный лидер head (torso=11, head=14, legs=12)
	var s2a: CareerStats = CareerStats.new()
	s2a.strike_uses = 4
	s2a.ability_uses = 1
	s2a.taunt_uses = 5
	s2a.successful_taunts = 2
	s2a.guard_uses = 3
	s2a.successful_blocks = 2
	var slot_2a: StringName = CareerService.compute_recommended_slot(s2a)
	assert_eq(slot_2a, DwarfSlots.HEAD)
	assert_eq(CareerService.compute_recommended_reason_code(s2a, slot_2a), CareerService.REASON_STYLE_HEAD)
	assert_eq(CareerService.compute_favorite_action(s2a), CombatActions.TAUNT)

	# 2b: равенство ступени 1 (12/12/12), победа на ступени 2 (head tie2=3 > torso=2, legs=2)
	var s2b: CareerStats = CareerStats.new()
	s2b.strike_uses = 3
	s2b.ability_uses = 2
	s2b.guard_uses = 3
	s2b.successful_blocks = 2
	s2b.taunt_uses = 3
	s2b.successful_taunts = 3
	assert_eq(CareerService.compute_recommended_slot(s2b), DwarfSlots.HEAD)
	# Равенство favorite_action (strike=3, taunt=3, guard=3) -> strike > taunt > guard > ability
	assert_eq(CareerService.compute_favorite_action(s2b), CombatActions.STRIKE)

	# 2c: полное равенство ступеней 1 и 2 между torso (12/2) и legs (12/2) -> ступень 3: torso > head > legs
	var s2c: CareerStats = CareerStats.new()
	s2c.strike_uses = 3
	s2c.ability_uses = 2
	s2c.guard_uses = 3
	s2c.successful_blocks = 2
	var slot_2c: StringName = CareerService.compute_recommended_slot(s2c)
	assert_eq(slot_2c, DwarfSlots.TORSO)
	assert_eq(CareerService.compute_recommended_reason_code(s2c, slot_2c), CareerService.REASON_STYLE_TORSO)

	# Дополнительно: равенство ступеней 1 и 2 между head (12/2) и legs (12/2) -> head > legs
	var s_hl: CareerStats = CareerStats.new()
	s_hl.taunt_uses = 4
	s_hl.successful_taunts = 2
	s_hl.guard_uses = 3
	s_hl.successful_blocks = 2
	assert_eq(CareerService.compute_recommended_slot(s_hl), DwarfSlots.HEAD)

	# 2d: все раунды pass -> 0/0/0 -> torso, style_default, favorite_action = pass
	var s2d: CareerStats = CareerStats.new()
	s2d.pass_uses = 10
	var slot_2d: StringName = CareerService.compute_recommended_slot(s2d)
	assert_eq(slot_2d, DwarfSlots.TORSO)
	assert_eq(CareerService.compute_recommended_reason_code(s2d, slot_2d), CareerService.REASON_STYLE_DEFAULT)
	assert_eq(CareerService.compute_favorite_action(s2d), CombatActions.PASS)

	# Проверка legs лидера и favorite_action = ability
	var s_legs: CareerStats = CareerStats.new()
	s_legs.guard_uses = 2
	s_legs.successful_blocks = 3
	var slot_legs: StringName = CareerService.compute_recommended_slot(s_legs)
	assert_eq(slot_legs, DwarfSlots.LEGS)
	assert_eq(CareerService.compute_recommended_reason_code(s_legs, slot_legs), CareerService.REASON_STYLE_LEGS)
	var s_ab: CareerStats = CareerStats.new()
	s_ab.ability_uses = 4
	assert_eq(CareerService.compute_favorite_action(s_ab), &"ability")


func test_fixture_3_and_all_11_titles_priority_order() -> void:
	# Приоритет 1 > 2: wins=3, losses=0, draws=0, min_win_hp=5 -> title_undefeated_champion
	var s1: CareerStats = CareerStats.new()
	s1.wins = 3
	s1.losses = 0
	s1.draws = 0
	s1.min_win_hp = 5
	var t1: Dictionary = CareerService.evaluate_title(CareerState.Outcome.CHAMPION, s1, DwarfSlots.TORSO)
	assert_eq(t1["title_id"], CareerService.TITLE_UNDEFEATED_CHAMPION)
	assert_eq(t1["career_title"], "Непобедимый Чемпион Таверны")

	# Приоритет 2: wins=3, losses=1, draws=0, min_win_hp=8 -> title_last_stand
	var s2: CareerStats = CareerStats.new()
	s2.wins = 3
	s2.losses = 1
	s2.draws = 0
	s2.min_win_hp = 8
	var t2: Dictionary = CareerService.evaluate_title(CareerState.Outcome.CHAMPION, s2, DwarfSlots.HEAD)
	assert_eq(t2["title_id"], CareerService.TITLE_LAST_STAND)
	assert_eq(t2["career_title"], "Чудом Уцелевший")

	# Приоритет 3 > 7: wins=0, losses=3, draws=2 -> title_stubborn_duelist
	var s3: CareerStats = CareerStats.new()
	s3.wins = 0
	s3.losses = 3
	s3.draws = 2
	var t3: Dictionary = CareerService.evaluate_title(CareerState.Outcome.RETIRED, s3, DwarfSlots.LEGS)
	assert_eq(t3["title_id"], CareerService.TITLE_STUBBORN_DUELIST)
	assert_eq(t3["career_title"], "Мастер Вечных Ничьих")

	# Приоритеты 4, 5, 6: чемпион по слотам (wins=3, losses=1, draws=0, min_win_hp=25)
	var sc: CareerStats = CareerStats.new()
	sc.wins = 3
	sc.losses = 1
	sc.draws = 0
	sc.min_win_hp = 25
	assert_eq(CareerService.evaluate_title(CareerState.Outcome.CHAMPION, sc, DwarfSlots.TORSO)["title_id"], CareerService.TITLE_CHAMPION_TORSO)
	assert_eq(CareerService.evaluate_title(CareerState.Outcome.CHAMPION, sc, DwarfSlots.HEAD)["title_id"], CareerService.TITLE_CHAMPION_HEAD)
	assert_eq(CareerService.evaluate_title(CareerState.Outcome.CHAMPION, sc, DwarfSlots.LEGS)["title_id"], CareerService.TITLE_CHAMPION_LEGS)

	# Приоритет 7: losses=3, wins=0, draws=0 -> title_bitter_zero
	var s7: CareerStats = CareerStats.new()
	s7.wins = 0
	s7.losses = 3
	s7.draws = 0
	var t7: Dictionary = CareerService.evaluate_title(CareerState.Outcome.RETIRED, s7, DwarfSlots.HEAD)
	assert_eq(t7["title_id"], CareerService.TITLE_BITTER_ZERO)
	assert_eq(t7["career_title"], "Озлобленный Завсегдатай")

	# Приоритет 8: losses=3, wins=2, draws=0 -> title_close_retirement
	var s8: CareerStats = CareerStats.new()
	s8.wins = 2
	s8.losses = 3
	s8.draws = 0
	assert_eq(CareerService.evaluate_title(CareerState.Outcome.RETIRED, s8, DwarfSlots.TORSO)["title_id"], CareerService.TITLE_CLOSE_RETIREMENT)

	# Приоритеты 9, 10, 11: пенсия 1-3 по слотам
	var sr: CareerStats = CareerStats.new()
	sr.wins = 1
	sr.losses = 3
	sr.draws = 0
	assert_eq(CareerService.evaluate_title(CareerState.Outcome.RETIRED, sr, DwarfSlots.TORSO)["title_id"], CareerService.TITLE_RETIRED_TORSO)
	assert_eq(CareerService.evaluate_title(CareerState.Outcome.RETIRED, sr, DwarfSlots.HEAD)["title_id"], CareerService.TITLE_RETIRED_HEAD)
	assert_eq(CareerService.evaluate_title(CareerState.Outcome.RETIRED, sr, DwarfSlots.LEGS)["title_id"], CareerService.TITLE_RETIRED_LEGS)

	# ACTIVE карьера -> пустой титул
	var t_act: Dictionary = CareerService.evaluate_title(CareerState.Outcome.ACTIVE, sc, DwarfSlots.TORSO)
	assert_eq(t_act["title_id"], &"")
	assert_eq(t_act["career_title"], "")
