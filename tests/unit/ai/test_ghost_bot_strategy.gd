extends TestCase
## Юнит-тесты стратегии GhostBotStrategy (привычки, SP-экономика, адаптация, активки, детерминизм).

const DUEL_ID: String = "ghost_ai_duel"
const ACTOR_A: StringName = &"player"
const ACTOR_B: StringName = &"opponent"

var _config: BalanceConfig = null
var _catalog: DwarfPartCatalog = null


func before_each() -> void:
	_config = BalanceConfig.new()
	_config.ruleset_version = "0.3-variation"
	_catalog = DwarfPartCatalog.create_default_stage2_catalog(_config)


func _make_rng(seed_val: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val
	return rng


func _make_challenge(
	torso_id: StringName,
	s_pct: int,
	g_pct: int,
	t_pct: int,
	ab_pct: int = 35,
	blk_skill: int = 40,
	tnt_skill: int = 40
) -> GhostChallenge:
	var ch: GhostChallenge = GhostChallenge.new()
	ch.head_part_id = &"head_horned"
	ch.torso_part_id = torso_id
	ch.legs_part_id = &"legs_pegleg"
	ch.display_name = "Торвальд Костолом"
	ch.strike_pct = s_pct
	ch.guard_pct = g_pct
	ch.taunt_pct = t_pct
	ch.ability_pct = ab_pct
	ch.block_skill_pct = blk_skill
	ch.taunt_skill_pct = tnt_skill
	return ch


func _make_state(ghost_ch: GhostChallenge, player_torso: StringName = &"torso_blacksmith") -> DuelState:
	var player_prof: DwarfProfile = DwarfGenerator.build_profile(
		_catalog.find_part(&"head_horned"),
		_catalog.find_part(player_torso),
		_catalog.find_part(&"legs_pegleg"),
		_config,
		"Игрок",
		1
	)
	var ghost_prof: DwarfProfile = ghost_ch.build_dwarf_profile(_catalog, _config)
	var fa: CombatantState = CombatResolver.create_fighter_from_profile(ACTOR_A, player_prof, _config)
	var fb: CombatantState = CombatResolver.create_fighter_from_profile(ACTOR_B, ghost_prof, _config)
	return CombatResolver.create_initial_state(DUEL_ID, fa, fb, _config)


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
		assert_true(CombatResolver.is_action_available(state, actor_id, act, _config), "GhostBot action must always be legal")
		assert_ne(act, CombatActions.PASS, "GhostBot must never choose PASS")
		if counts.has(act):
			counts[act] = counts[act] + 1
	return counts


func test_identity_determinism_isolation_and_habit_reproduction() -> void:
	var ch_strike: GhostChallenge = _make_challenge(&"torso_blacksmith", 80, 10, 10)
	var ch_guard: GhostChallenge = _make_challenge(&"torso_blacksmith", 10, 80, 10)
	var ch_taunt: GhostChallenge = _make_challenge(&"torso_blacksmith", 10, 10, 80)

	var bot_s: GhostBotStrategy = GhostBotStrategy.new(ch_strike)
	assert_eq(bot_s.get_strategy_id(), GhostBotStrategy.STRATEGY_ID)
	# Внешняя мутация переданного challenge не должна менять внутренний профиль бота.
	ch_strike.strike_pct = 0
	assert_eq(bot_s.get_challenge().strike_pct, 80)

	var bot_g: GhostBotStrategy = GhostBotStrategy.new(ch_guard)
	var bot_t: GhostBotStrategy = GhostBotStrategy.new(ch_taunt)

	var st: DuelState = _make_state(ch_guard)
	st.fighter_b.ability_charges = 0 # изолируем базовые привычки

	# Детерминизм по seed
	var r1: RandomNumberGenerator = _make_rng(12345)
	var r2: RandomNumberGenerator = _make_rng(12345)
	for _i: int in range(60):
		assert_eq(bot_s.choose_action(st, ACTOR_B, _config, r1), bot_s.choose_action(st, ACTOR_B, _config, r2))

	var cs: Dictionary[StringName, int] = _count_actions(bot_s, st, ACTOR_B, 400, 101)
	var cg: Dictionary[StringName, int] = _count_actions(bot_g, st, ACTOR_B, 400, 102)
	var ct: Dictionary[StringName, int] = _count_actions(bot_t, st, ACTOR_B, 400, 103)

	assert_true(cs[CombatActions.STRIKE] > cg[CombatActions.STRIKE] + 100)
	assert_true(cs[CombatActions.STRIKE] > ct[CombatActions.STRIKE] + 100)
	assert_true(cg[CombatActions.GUARD] > cs[CombatActions.GUARD] + 100)
	assert_true(cg[CombatActions.GUARD] > ct[CombatActions.GUARD] + 100)
	assert_true(ct[CombatActions.TAUNT] > cs[CombatActions.TAUNT] + 100)
	assert_true(ct[CombatActions.TAUNT] > cg[CombatActions.TAUNT] + 100)

	# Защитный пол maxi(8, ...) предотвращает 100% спам одного хода даже при 100/0/0.
	var bot_spam: GhostBotStrategy = GhostBotStrategy.new(_make_challenge(&"torso_blacksmith", 100, 0, 0))
	var c_spam: Dictionary[StringName, int] = _count_actions(bot_spam, st, ACTOR_B, 400, 104)
	assert_true(c_spam[CombatActions.GUARD] > 0, "Safety floor prevents 0% guard")
	assert_true(c_spam[CombatActions.TAUNT] > 0, "Safety floor prevents 0% taunt")


func test_stamina_economy_and_one_round_adaptation() -> void:
	# При opp.sp < strike_cost и block_skill < 60 бот никогда не ставит guard.
	var ch_low_blk: GhostChallenge = _make_challenge(&"torso_blacksmith", 34, 50, 16, 35, 45, 50)
	var bot_low: GhostBotStrategy = GhostBotStrategy.new(ch_low_blk)
	var st_opp_low: DuelState = _make_state(ch_low_blk)
	st_opp_low.fighter_a.stamina = 10
	st_opp_low.fighter_b.ability_charges = 0
	var c_low: Dictionary[StringName, int] = _count_actions(bot_low, st_opp_low, ACTOR_B, 200, 201)
	assert_eq(c_low[CombatActions.GUARD], 0, "Does not guard against exhausted opponent when block_skill < 60")

	# При нехватке своего SP никогда не пытается выбрать strike.
	var st_self_low: DuelState = _make_state(ch_low_blk)
	st_self_low.fighter_b.stamina = 10
	st_self_low.fighter_b.ability_charges = 0
	var c_self: Dictionary[StringName, int] = _count_actions(bot_low, st_self_low, ACTOR_B, 200, 202)
	assert_eq(c_self[CombatActions.STRIKE], 0)

	# Адаптация после заблокированного своего STRIKE при taunt_skill >= 40 -> рост taunt.
	var st_base: DuelState = _make_state(ch_low_blk)
	st_base.fighter_b.ability_charges = 0
	var st_blocked: DuelState = st_base.clone()
	st_blocked.history.append(RoundHistoryEntry.new(1, CombatActions.GUARD, CombatActions.STRIKE, CombatResolver.SUMMARY_GUARD_COUNTER))
	var c_base: Dictionary[StringName, int] = _count_actions(bot_low, st_base, ACTOR_B, 400, 203)
	var c_adapt: Dictionary[StringName, int] = _count_actions(bot_low, st_blocked, ACTOR_B, 400, 203)
	assert_true(c_adapt[CombatActions.TAUNT] > c_base[CombatActions.TAUNT] + 30, "Adapts with more taunt after strike blocked")

	# Адаптация после STRIKE соперника при block_skill >= 40 -> рост guard.
	var st_opp_strike: DuelState = st_base.clone()
	st_opp_strike.history.append(RoundHistoryEntry.new(1, CombatActions.STRIKE, CombatActions.GUARD, CombatResolver.SUMMARY_GUARD_COUNTER))
	var c_blk_adapt: Dictionary[StringName, int] = _count_actions(bot_low, st_opp_strike, ACTOR_B, 400, 204)
	var c_blk_base: Dictionary[StringName, int] = _count_actions(bot_low, st_base, ACTOR_B, 400, 204)
	assert_true(c_blk_adapt[CombatActions.GUARD] > c_blk_base[CombatActions.GUARD] + 20, "Adapts with more guard after opponent strike")


func test_situational_abilities_ale_stone_and_axe() -> void:
	# 1. ale_gulp: 0 при полном HP и почти полном SP, но активно при низком HP/SP.
	var ch_ale: GhostChallenge = _make_challenge(&"torso_brewer", 34, 33, 33, 40)
	var bot_ale: GhostBotStrategy = GhostBotStrategy.new(ch_ale)
	var st_ale_full: DuelState = _make_state(ch_ale)
	st_ale_full.fighter_b.hp = st_ale_full.fighter_b.stats.max_hp
	st_ale_full.fighter_b.stamina = st_ale_full.fighter_b.stats.max_stamina
	assert_eq(_count_actions(bot_ale, st_ale_full, ACTOR_B, 200, 301)[CombatActions.ALE_GULP], 0)

	var st_ale_need: DuelState = _make_state(ch_ale)
	st_ale_need.fighter_b.hp = 25
	st_ale_need.fighter_b.stamina = 10
	assert_true(_count_actions(bot_ale, st_ale_need, ACTOR_B, 300, 302)[CombatActions.ALE_GULP] >= 60)

	# 2. stone_stance: 0 если соперник без SP и без зарядов топора; активно при HP <= 40% и угрозе.
	var ch_stone: GhostChallenge = _make_challenge(&"torso_bouncer", 34, 33, 33, 40)
	var bot_stone: GhostBotStrategy = GhostBotStrategy.new(ch_stone)
	var st_no_threat: DuelState = _make_state(ch_stone, &"torso_brewer")
	st_no_threat.fighter_a.stamina = 5
	assert_eq(_count_actions(bot_stone, st_no_threat, ACTOR_B, 200, 303)[CombatActions.STONE_STANCE], 0)

	var st_threat: DuelState = _make_state(ch_stone, &"torso_blacksmith")
	st_threat.fighter_b.hp = 25
	assert_true(_count_actions(bot_stone, st_threat, ACTOR_B, 300, 304)[CombatActions.STONE_STANCE] >= 60)

	# 3. throwing_axe: активно при низком HP соперника (<= 22).
	var ch_axe: GhostChallenge = _make_challenge(&"torso_blacksmith", 34, 33, 33, 45)
	var bot_axe: GhostBotStrategy = GhostBotStrategy.new(ch_axe)
	var st_axe: DuelState = _make_state(ch_axe)
	st_axe.fighter_a.hp = 18
	assert_true(_count_actions(bot_axe, st_axe, ACTOR_B, 300, 305)[CombatActions.THROWING_AXE] >= 60)


func test_full_duel_execution_zero_errors_and_reproducible() -> void:
	var ch: GhostChallenge = _make_challenge(&"torso_brewer", 45, 30, 25, 50, 60, 55)
	var code: String = GhostCodec.encode(ch)
	var decoded: GhostCodec.DecodeResult = GhostCodec.decode(code, _catalog, _config)
	assert_true(decoded.ok)

	var ghost_bot: GhostBotStrategy = GhostBotStrategy.new(decoded.challenge)
	var opp_bot: ProfileBotStrategy = ProfileBotStrategy.create_aggressor()

	# Прогоняем 15 полных дуэлей и проверяем 0 ошибок и 100% воспроизводимость по seed.
	for s: int in range(1, 16):
		var outcome_a: int = _run_duel_and_return_outcome(decoded.challenge, opp_bot, ghost_bot, s * 31)
		var outcome_b: int = _run_duel_and_return_outcome(decoded.challenge, opp_bot, ghost_bot, s * 31)
		assert_eq(outcome_a, outcome_b, "Ghost duel must be deterministic for seed %d" % s)


func _run_duel_and_return_outcome(
	ghost_ch: GhostChallenge,
	bot_a: BotStrategy,
	bot_b: BotStrategy,
	seed_val: int
) -> int:
	var state: DuelState = _make_state(ghost_ch)
	var rng_a: RandomNumberGenerator = _make_rng(seed_val)
	var rng_b: RandomNumberGenerator = _make_rng(seed_val + 999)
	var guard_cap: int = 0
	while not state.finished and guard_cap < 30:
		var act_a: StringName = bot_a.choose_action(state, ACTOR_A, _config, rng_a)
		var act_b: StringName = bot_b.choose_action(state, ACTOR_B, _config, rng_b)
		var res: RoundResult = CombatResolver.resolve_round(
			state,
			ActionCommand.new(DUEL_ID, state.round_index, ACTOR_A, act_a),
			ActionCommand.new(DUEL_ID, state.round_index, ACTOR_B, act_b),
			_config
		)
		assert_true(res.ok, "Every round in ghost duel must succeed")
		state = res.next_state
		guard_cap += 1
	assert_true(state.finished, "Ghost duel must finish within max_rounds")
	return int(state.outcome) * 100 + state.round_index


func test_stage5b_ghost_bot_headbutt_roast_and_stone_threat() -> void:
	var cfg5: BalanceConfig = BalanceConfig.new()
	cfg5.ruleset_version = "0.7-expansion"
	var cat5: DwarfPartCatalog = DwarfPartCatalog.create_default_5x5x5_catalog(cfg5)

	var make_state_5b: Callable = func(ghost_ch: GhostChallenge, player_torso: StringName) -> DuelState:
		var p_prof: DwarfProfile = DwarfGenerator.build_profile(
			cat5.find_part(&"head_horned"), cat5.find_part(player_torso), cat5.find_part(&"legs_pegleg"), cfg5, "P", 1
		)
		var g_prof: DwarfProfile = ghost_ch.build_dwarf_profile(cat5, cfg5)
		return CombatResolver.create_initial_state(
			DUEL_ID,
			CombatResolver.create_fighter_from_profile(ACTOR_A, p_prof, cfg5),
			CombatResolver.create_fighter_from_profile(ACTOR_B, g_prof, cfg5),
			cfg5
		)

	# 1. headbutt: 0 при hp <= 16 без летала, активно при низком SP + здоровом HP
	var ch_hb: GhostChallenge = _make_challenge(&"torso_berserker", 45, 25, 30, 45)
	var bot_hb: GhostBotStrategy = GhostBotStrategy.new(ch_hb)
	var st_hb: DuelState = make_state_5b.call(ch_hb, &"torso_bouncer")
	st_hb.round_index = 3
	st_hb.fighter_b.hp = 16
	st_hb.fighter_a.hp = 50
	assert_eq(_count_actions(bot_hb, st_hb, ACTOR_B, 200, 501)[CombatActions.HEADBUTT], 0, "Ghost avoids suicide headbutt at hp <= 16")

	st_hb.fighter_b.hp = 60
	st_hb.fighter_b.stamina = 10
	assert_true(_count_actions(bot_hb, st_hb, ACTOR_B, 300, 502)[CombatActions.HEADBUTT] >= 50, "Ghost uses headbutt at low SP + healthy HP")

	# 2. ancestral_roast: 0 на R1, активно на R2 против stone_stance / 25 SP
	var ch_roast: GhostChallenge = _make_challenge(&"torso_skald", 30, 25, 45, 45)
	var bot_roast: GhostBotStrategy = GhostBotStrategy.new(ch_roast)
	var st_roast: DuelState = make_state_5b.call(ch_roast, &"torso_bouncer")
	assert_eq(_count_actions(bot_roast, st_roast, ACTOR_B, 200, 503)[CombatActions.ANCESTRAL_ROAST], 0, "Ghost skips ancestral_roast on R1")

	st_roast.round_index = 2
	st_roast.fighter_a.stamina = 25
	assert_true(_count_actions(bot_roast, st_roast, ACTOR_B, 300, 504)[CombatActions.ANCESTRAL_ROAST] >= 50, "Ghost uses ancestral_roast on R2 vs stone_stance/25 SP")

	# 3. stone_stance распознаёт угрозу headbutt у соперника даже при opp.stamina = 5
	var ch_stone: GhostChallenge = _make_challenge(&"torso_bouncer", 34, 33, 33, 45)
	var bot_stone: GhostBotStrategy = GhostBotStrategy.new(ch_stone)
	var st_vs_hb: DuelState = make_state_5b.call(ch_stone, &"torso_berserker")
	st_vs_hb.fighter_a.stamina = 5
	st_vs_hb.fighter_b.hp = 25
	assert_true(_count_actions(bot_stone, st_vs_hb, ACTOR_B, 300, 505)[CombatActions.STONE_STANCE] >= 50, "Stone stance respects opponent headbutt threat at low SP")
