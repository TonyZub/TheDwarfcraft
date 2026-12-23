extends TestCase
## Юнит-тесты профильных ботов Этапа 2 (Агрессор, Защитник, Провокатор) и симулятора 27 сборок.

const DUEL_ID: String = "stage2_ai_duel"
const ACTOR_A: StringName = &"player"
const ACTOR_B: StringName = &"opponent"

var _config: BalanceConfig = null
var _catalog: DwarfPartCatalog = null


func before_each() -> void:
	_config = BalanceConfig.new()
	_config.ruleset_version = "0.3-variation"
	_catalog = DwarfPartCatalog.create_default_stage2_catalog(_config)


func _make_rng(seed_value: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _make_stage2_state(
	torso_a: StringName,
	torso_b: StringName,
	round_idx: int = 1
) -> DuelState:
	var prof_a: DwarfProfile = DwarfGenerator.build_profile(
		_catalog.find_part(&"head_horned"),
		_catalog.find_part(torso_a),
		_catalog.find_part(&"legs_pegleg"),
		_config,
		"Player",
		1
	)
	var prof_b: DwarfProfile = DwarfGenerator.build_profile(
		_catalog.find_part(&"head_horned"),
		_catalog.find_part(torso_b),
		_catalog.find_part(&"legs_pegleg"),
		_config,
		"Bot",
		2
	)
	var fa: CombatantState = CombatResolver.create_fighter_from_profile(ACTOR_A, prof_a, _config)
	var fb: CombatantState = CombatResolver.create_fighter_from_profile(ACTOR_B, prof_b, _config)
	var state: DuelState = CombatResolver.create_initial_state(DUEL_ID, fa, fb, _config)
	state.round_index = round_idx
	state.rage_bonus_damage = CombatResolver.get_rage_bonus(round_idx, _config)
	return state


func _count_actions(bot: BotStrategy, state: DuelState, actor_id: StringName, draws: int, seed_val: int) -> Dictionary[StringName, int]:
	var counts: Dictionary[StringName, int] = {
		CombatActions.STRIKE: 0,
		CombatActions.GUARD: 0,
		CombatActions.TAUNT: 0,
		CombatActions.THROWING_AXE: 0,
		CombatActions.ALE_GULP: 0,
		CombatActions.STONE_STANCE: 0,
		CombatActions.HEADBUTT: 0,
		CombatActions.ANCESTRAL_ROAST: 0,
	}
	var rng: RandomNumberGenerator = _make_rng(seed_val)
	for _i: int in range(draws):
		var act: StringName = bot.choose_action(state, actor_id, _config, rng)
		assert_true(CombatResolver.is_action_available(state, actor_id, act, _config), "Bot action must always be legal")
		assert_ne(act, CombatActions.PASS, "Bot must never choose PASS")
		if counts.has(act):
			counts[act] = counts[act] + 1
	return counts


func test_three_profiles_identity_determinism_and_distinct_personalities() -> void:
	var agg: ProfileBotStrategy = ProfileBotStrategy.create_aggressor()
	var def: ProfileBotStrategy = ProfileBotStrategy.create_defender()
	var prv: ProfileBotStrategy = ProfileBotStrategy.create_provoker()

	assert_eq(agg.get_strategy_id(), &"bot_aggressor")
	assert_eq(def.get_strategy_id(), &"bot_defender")
	assert_eq(prv.get_strategy_id(), &"bot_provoker")
	assert_eq(agg.get_profile().display_name, "Агрессор")
	assert_eq(def.get_profile().display_name, "Защитник")
	assert_eq(prv.get_profile().display_name, "Провокатор")

	# Детерминизм по seed
	var state: DuelState = _make_stage2_state(&"torso_blacksmith", &"torso_blacksmith", 1)
	var r1: RandomNumberGenerator = _make_rng(9001)
	var r2: RandomNumberGenerator = _make_rng(9001)
	for _i: int in range(50):
		assert_eq(agg.choose_action(state, ACTOR_B, _config, r1), agg.choose_action(state, ACTOR_B, _config, r2))

	# Раунд 1: throwing_axe имеет вес 0, поэтому сравниваем чистые базовые веса [55/20/25], [25/50/25], [25/20/55].
	var c_agg: Dictionary[StringName, int] = _count_actions(agg, state, ACTOR_B, 400, 101)
	var c_def: Dictionary[StringName, int] = _count_actions(def, state, ACTOR_B, 400, 102)
	var c_prv: Dictionary[StringName, int] = _count_actions(prv, state, ACTOR_B, 400, 103)

	assert_true(c_agg[CombatActions.STRIKE] > c_def[CombatActions.STRIKE], "Aggressor strikes more than Defender")
	assert_true(c_agg[CombatActions.STRIKE] > c_prv[CombatActions.STRIKE], "Aggressor strikes more than Provoker")
	assert_true(c_def[CombatActions.GUARD] > c_agg[CombatActions.GUARD], "Defender guards more than Aggressor")
	assert_true(c_def[CombatActions.GUARD] > c_prv[CombatActions.GUARD], "Defender guards more than Provoker")
	assert_true(c_prv[CombatActions.TAUNT] > c_agg[CombatActions.TAUNT], "Provoker taunts more than Aggressor")
	assert_true(c_prv[CombatActions.TAUNT] > c_def[CombatActions.TAUNT], "Provoker taunts more than Defender")


func test_one_round_adaptation_triggers_for_all_three_profiles() -> void:
	# 1. Aggressor: после my_strike_blocked (B=strike, A=guard) смещается в taunt (50 vs 25 базовых)
	var agg: ProfileBotStrategy = ProfileBotStrategy.create_aggressor()
	var s_agg_base: DuelState = _make_stage2_state(&"torso_bouncer", &"torso_blacksmith", 2)
	s_agg_base.fighter_b.ability_charges = 0 # изолируем базовые веса
	var s_agg_adapt: DuelState = s_agg_base.clone()
	s_agg_adapt.history.append(RoundHistoryEntry.new(1, CombatActions.GUARD, CombatActions.STRIKE, CombatResolver.SUMMARY_GUARD_COUNTER))
	var base_agg: Dictionary[StringName, int] = _count_actions(agg, s_agg_base, ACTOR_B, 400, 201)
	var adapt_agg: Dictionary[StringName, int] = _count_actions(agg, s_agg_adapt, ACTOR_B, 400, 201)
	assert_true(adapt_agg[CombatActions.TAUNT] > base_agg[CombatActions.TAUNT] + 40, "Aggressor adapts toward taunt after block")

	# 2. Defender: после my_guard_taunted (B=guard, A=taunt) смещается в strike (50 vs 25 базовых)
	var def: ProfileBotStrategy = ProfileBotStrategy.create_defender()
	var s_def_base: DuelState = _make_stage2_state(&"torso_brewer", &"torso_bouncer", 2)
	s_def_base.fighter_b.ability_charges = 0
	var s_def_adapt: DuelState = s_def_base.clone()
	s_def_adapt.history.append(RoundHistoryEntry.new(1, CombatActions.TAUNT, CombatActions.GUARD, CombatResolver.SUMMARY_TAUNT_HIT))
	var base_def: Dictionary[StringName, int] = _count_actions(def, s_def_base, ACTOR_B, 400, 202)
	var adapt_def: Dictionary[StringName, int] = _count_actions(def, s_def_adapt, ACTOR_B, 400, 202)
	assert_true(adapt_def[CombatActions.STRIKE] > base_def[CombatActions.STRIKE] + 40, "Defender adapts toward strike after taunt_hit")

	# 3. Provoker: после my_taunt_interrupted (B=taunt, A=strike) смещается в guard (55 vs 20 базовых)
	var prv: ProfileBotStrategy = ProfileBotStrategy.create_provoker()
	var s_prv_base: DuelState = _make_stage2_state(&"torso_blacksmith", &"torso_brewer", 2)
	s_prv_base.fighter_b.ability_charges = 0
	var s_prv_adapt: DuelState = s_prv_base.clone()
	s_prv_adapt.history.append(RoundHistoryEntry.new(1, CombatActions.STRIKE, CombatActions.TAUNT, CombatResolver.SUMMARY_STRIKE_INTERRUPTS_TAUNT))
	var base_prv: Dictionary[StringName, int] = _count_actions(prv, s_prv_base, ACTOR_B, 400, 203)
	var adapt_prv: Dictionary[StringName, int] = _count_actions(prv, s_prv_adapt, ACTOR_B, 400, 203)
	assert_true(adapt_prv[CombatActions.GUARD] > base_prv[CombatActions.GUARD] + 60, "Provoker adapts toward guard after interruption")


func test_situational_ability_weights_and_round1_guards() -> void:
	var agg: ProfileBotStrategy = ProfileBotStrategy.create_aggressor()
	var def: ProfileBotStrategy = ProfileBotStrategy.create_defender()

	# 1. throwing_axe: 0% в раунде 1, но активно выбирается в раунде 2 при opp.hp <= 12
	var s_axe_r1: DuelState = _make_stage2_state(&"torso_bouncer", &"torso_blacksmith", 1)
	var c_axe_r1: Dictionary[StringName, int] = _count_actions(agg, s_axe_r1, ACTOR_B, 200, 301)
	assert_eq(c_axe_r1[CombatActions.THROWING_AXE], 0, "Never wastes throwing_axe on round 1")

	var s_axe_fin: DuelState = _make_stage2_state(&"torso_bouncer", &"torso_blacksmith", 2)
	s_axe_fin.fighter_a.hp = 12
	var c_axe_fin: Dictionary[StringName, int] = _count_actions(agg, s_axe_fin, ACTOR_B, 300, 302)
	assert_true(c_axe_fin[CombatActions.THROWING_AXE] >= 60, "Aggressor actively uses throwing_axe to finish low HP")

	# 2. ale_gulp: 0% при почти полных HP и SP, но активно выбирается при низком SP и безопасном окне
	var s_ale_full: DuelState = _make_stage2_state(&"torso_blacksmith", &"torso_brewer", 2)
	s_ale_full.fighter_b.hp = s_ale_full.fighter_b.stats.max_hp
	s_ale_full.fighter_b.stamina = s_ale_full.fighter_b.stats.max_stamina
	var c_ale_full: Dictionary[StringName, int] = _count_actions(def, s_ale_full, ACTOR_B, 200, 303)
	assert_eq(c_ale_full[CombatActions.ALE_GULP], 0, "Never wastes ale_gulp at full HP/SP")

	var s_ale_safe: DuelState = _make_stage2_state(&"torso_blacksmith", &"torso_brewer", 2)
	s_ale_safe.fighter_a.stamina = 10 # враг не может бить
	s_ale_safe.fighter_b.stamina = 10
	s_ale_safe.fighter_b.hp = 45
	var c_ale_safe: Dictionary[StringName, int] = _count_actions(def, s_ale_safe, ACTOR_B, 300, 304)
	assert_true(c_ale_safe[CombatActions.ALE_GULP] >= 60, "Defender uses ale_gulp in safe low-SP window")

	# 3. stone_stance: 0% в раунде 1 при полном HP, но активно выбирается при критическом HP
	var s_st_r1: DuelState = _make_stage2_state(&"torso_blacksmith", &"torso_bouncer", 1)
	var c_st_r1: Dictionary[StringName, int] = _count_actions(def, s_st_r1, ACTOR_B, 200, 305)
	assert_eq(c_st_r1[CombatActions.STONE_STANCE], 0, "Never wastes stone_stance on round 1 at full HP")

	var s_st_crit: DuelState = _make_stage2_state(&"torso_blacksmith", &"torso_bouncer", 4)
	s_st_crit.fighter_b.hp = 20
	var c_st_crit: Dictionary[StringName, int] = _count_actions(def, s_st_crit, ACTOR_B, 300, 306)
	assert_true(c_st_crit[CombatActions.STONE_STANCE] >= 60, "Defender uses stone_stance at critical HP")


func test_variation_simulator_subset_reproducibility_and_zero_errors() -> void:
	# Быстрая проверка воспроизводимости и 0 ошибок Variation-симулятора на подмножестве 2x2x2 x 2 бота.
	var mini_catalog: DwarfPartCatalog = DwarfPartCatalog.new()
	mini_catalog.heads = [_catalog.heads[0], _catalog.heads[1]]
	mini_catalog.torsos = [_catalog.torsos[0], _catalog.torsos[1]]
	mini_catalog.legs = [_catalog.legs[0], _catalog.legs[1]]
	var bots: Array[BotStrategy] = [
		ProfileBotStrategy.create_aggressor(),
		ProfileBotStrategy.create_defender(),
	]

	var rep1: BattleSimulator.VariationReport = BattleSimulator.run_variation_simulation(mini_catalog, bots, _config, 1, 777)
	var rep2: BattleSimulator.VariationReport = BattleSimulator.run_variation_simulation(mini_catalog, bots, _config, 1, 777)

	assert_eq(rep1.errors, 0, "No resolver/bot errors in variation simulator")
	assert_eq(rep1.total_duels, 8 * 8 * 2 * 2, "8 builds x 8 builds x 2 bots x 2 bots = 256 duels")
	assert_eq(rep1.total_duels, rep2.total_duels)
	assert_eq(rep1.wins_a, rep2.wins_a, "Variation simulator must be 100% deterministic")
	assert_eq(rep1.wins_b, rep2.wins_b)
	assert_eq(rep1.draws, rep2.draws)
	assert_eq(rep1.total_rounds, rep2.total_rounds)


func test_stage5b_headbutt_and_ancestral_roast_weights_and_safety() -> void:
	var cfg5: BalanceConfig = BalanceConfig.new()
	cfg5.ruleset_version = "0.7-expansion"
	var cat5: DwarfPartCatalog = DwarfPartCatalog.create_default_5x5x5_catalog(cfg5)
	var agg: ProfileBotStrategy = ProfileBotStrategy.create_aggressor()
	var def: ProfileBotStrategy = ProfileBotStrategy.create_defender()
	var prv: ProfileBotStrategy = ProfileBotStrategy.create_provoker()

	var prof_a: DwarfProfile = DwarfGenerator.build_profile(
		cat5.find_part(&"head_horned"), cat5.find_part(&"torso_bouncer"), cat5.find_part(&"legs_pegleg"), cfg5, "A", 1
	)
	var prof_hb: DwarfProfile = DwarfGenerator.build_profile(
		cat5.find_part(&"head_horned"), cat5.find_part(&"torso_berserker"), cat5.find_part(&"legs_pegleg"), cfg5, "HB", 2
	)
	var prof_roast: DwarfProfile = DwarfGenerator.build_profile(
		cat5.find_part(&"head_horned"), cat5.find_part(&"torso_skald"), cat5.find_part(&"legs_pegleg"), cfg5, "Roast", 3
	)

	# 1. headbutt: 0 при hp <= 16 без летала; 0 у Защитника на R1; активно у Агрессора при низком SP и высоком HP
	var s_hb_low: DuelState = CombatResolver.create_initial_state(
		DUEL_ID,
		CombatResolver.create_fighter_from_profile(ACTOR_A, prof_a, cfg5),
		CombatResolver.create_fighter_from_profile(ACTOR_B, prof_hb, cfg5),
		cfg5
	)
	s_hb_low.round_index = 3
	s_hb_low.fighter_b.hp = 16
	s_hb_low.fighter_a.hp = 50
	assert_eq(_count_actions(agg, s_hb_low, ACTOR_B, 200, 401)[CombatActions.HEADBUTT], 0, "No suicide headbutt at hp <= 16")

	s_hb_low.fighter_b.hp = 8
	assert_eq(_count_actions(agg, s_hb_low, ACTOR_B, 100, 402)[CombatActions.HEADBUTT], 0, "Illegal headbutt at hp == 8")

	var s_hb_r1: DuelState = CombatResolver.create_initial_state(
		DUEL_ID,
		CombatResolver.create_fighter_from_profile(ACTOR_A, prof_a, cfg5),
		CombatResolver.create_fighter_from_profile(ACTOR_B, prof_hb, cfg5),
		cfg5
	)
	assert_eq(_count_actions(def, s_hb_r1, ACTOR_B, 200, 403)[CombatActions.HEADBUTT], 0, "Defender never uses headbutt on R1")

	var s_hb_good: DuelState = s_hb_r1.clone()
	s_hb_good.round_index = 2
	s_hb_good.fighter_b.hp = 60
	s_hb_good.fighter_b.stamina = 10
	assert_true(_count_actions(agg, s_hb_good, ACTOR_B, 300, 404)[CombatActions.HEADBUTT] >= 60, "Aggressor uses headbutt at low SP + healthy HP")

	# 2. ancestral_roast: 0 на R1, но активно у Провокатора на R2 против stone_stance / 20..30 SP
	var s_roast_r1: DuelState = CombatResolver.create_initial_state(
		DUEL_ID,
		CombatResolver.create_fighter_from_profile(ACTOR_A, prof_a, cfg5),
		CombatResolver.create_fighter_from_profile(ACTOR_B, prof_roast, cfg5),
		cfg5
	)
	assert_eq(_count_actions(prv, s_roast_r1, ACTOR_B, 200, 405)[CombatActions.ANCESTRAL_ROAST], 0, "Never uses ancestral_roast on R1")

	var s_roast_r2: DuelState = s_roast_r1.clone()
	s_roast_r2.round_index = 2
	s_roast_r2.fighter_a.stamina = 25
	assert_true(_count_actions(prv, s_roast_r2, ACTOR_B, 300, 406)[CombatActions.ANCESTRAL_ROAST] >= 60, "Provoker uses ancestral_roast vs stone_stance/25 SP")


func test_expansion_simulator_5x5x5_reproducibility_and_zero_errors() -> void:
	var cfg5: BalanceConfig = BalanceConfig.new()
	cfg5.ruleset_version = "0.7-expansion"
	var cat5: DwarfPartCatalog = DwarfPartCatalog.create_default_5x5x5_catalog(cfg5)
	var bots: Array[BotStrategy] = BattleSimulator.build_stage2_bots()

	var rep1: BattleSimulator.VariationReport = BattleSimulator.run_expansion_simulation(cat5, bots, cfg5, 1, 2026)
	var rep2: BattleSimulator.VariationReport = BattleSimulator.run_expansion_simulation(cat5, bots, cfg5, 1, 2026)

	assert_eq(rep1.errors, 0, "Zero resolver/bot errors in 5x5x5 expansion simulator")
	assert_eq(rep1.total_duels, 125, "125 builds x 1 duel/build = 125 duels")
	assert_eq(rep1.by_head.size(), 5)
	assert_eq(rep1.by_torso.size(), 5)
	assert_eq(rep1.by_legs.size(), 5)
	assert_eq(rep1.by_ability.size(), 5)
	assert_eq(rep1.by_passive.size(), 10)
	assert_eq(rep1.by_build.size(), 125)
	for b: BattleSimulator.BucketStats in rep1.by_build:
		assert_eq(b.duels, 2, "Stratified schedule gives every build exact 1 A + 1 B = 2 duels")
	assert_eq(rep1.wins_a, rep2.wins_a, "Expansion simulator must be 100% deterministic")
	assert_eq(rep1.wins_b, rep2.wins_b)
	assert_eq(rep1.draws, rep2.draws)
	assert_eq(rep1.total_rounds, rep2.total_rounds)
